class_name GameScreen
extends Control
## The game screen: board on the left; HUD, number pad and the Hint / Erase /
## Undo row on the right. Routes mouse and keyboard input (PLAN.md
## "Controls") to GameState intents, keeps the HUD in step with the state,
## runs the play clock, the pause overlay and the completion celebration, and
## tells the owner when to save. Holds no rules itself.
##
## Modes (bind()): PLAY is a game in progress. REVIEW is the read-only view of
## a solved daily: no clock, no Solved panel, no saves, no Continue; the HUD
## shows "Solved · mm:ss", and the only intents are highlight toggles (cell
## clicks, pad, digit keys) and Esc = back.
##
## Input routing: every button here has focus_mode NONE, so no control ever
## holds keyboard focus on this screen; keys therefore always reach
## _unhandled_input, and Space / Enter / arrows can never re-trigger a button
## that was just clicked. Clicks that land on the screen background (not the
## board, pad or buttons) deselect. A hidden screen ignores keys and focus
## loss.
##
## Timekeeping: a wall-clock TimerClock is sampled every frame (tick()) and
## also at the instant the run state is about to flip (GameState
## timing_will_change), so each interval is charged to the state in force
## during it: a stall with the board showing is charged in full, even when a
## focus-out pause is processed before the next frame. Time counts only in
## PLAY, while the screen is visible and the game is neither paused nor
## complete; the first interval after bind() is skipped (the board isn't on
## screen yet). Losing application focus pauses (also sent on minimise); as a
## backup, tick() pauses on a focused -> unfocused/minimised edge. Pausing
## hides the board behind PauseOverlay (BoardView also stops drawing digits,
## NumberPad hides its counts).
##
## Keys while paused: P / Space resume; every other key (Esc included) is
## swallowed and does nothing, so nothing can act on, or reveal, the hidden
## board.
##
## Back (Esc with nothing selected, or the Back button): while the game is
## being timed (PLAY, not complete) it first pauses (which saves and hides the
## board), then opens an in-scene ConfirmPanel ("Leave puzzle?", Stay
## selected by default). Stay resumes, unless the game was already paused
## before Back; Leave saves and emits back_requested. While the panel is
## open it takes every key. A REVIEW goes back at once. On a solved game
## (PLAY) the Back button goes back at once, while Esc and the Android back
## button act as Continue (see go_back()).
##
## Saving: save_requested is the single save hook (PLAY only). It fires after
## every move (move_made; the completing move's move_made comes after
## completed, so it also covers completion), on pause, before back_requested,
## on the window close request, and every CHECKPOINT_SECONDS of play. Each
## emission first charges the time so far, so the saved elapsed is current.
##
## Layout: apply_layout() takes the ScreenLayout (orientation, touch, safe
## area) and GameLayout places the parts inside the Frame, again whenever the
## screen is resized. Landscape is the 1280x720 design centred in the safe
## area: the "<" Back button top left, BoardArea (612 px square at x 138)
## holding the board, PauseOverlay (full rect) and the Solved panel (centred);
## a right column at x 818, 324 px wide: the title, the HUD box (time +
## penalty / review line, mistakes and hints), the pad, and the Actions row
## (Hint, Erase, Undo, one pad column each); the Pause / Play button just
## right of the column. Back, the title and Pause share the top row.
## Portrait: a top bar (Back, centred title, Pause / Play), the HUD, the board
## at full width, and the pad with Hint / Erase / Undo as a column beside it.
## Back and Pause are IconButtons (drawn symbols); Pause shows two bars while
## the clock runs and a play triangle while paused, and is hidden in REVIEW. Relayouts never touch
## the game, its selection or its clock.
##
## Phones: go_back() is the Android back button (Main routes it): the Back
## flow, or Stay while the Back dialog is open. Going to the background
## (NOTIFICATION_APPLICATION_PAUSED) or losing focus pauses and saves at once.
##
## Feel (Stage 10; PLAY only, never touches the game or its clock): sounds
## and haptics through Feedback, from the game's own signals: a placed
## correct digit (a soft pluck, a light pulse), a penalised mistake (a low
## tone, a stronger pulse; re-entering a known wrong digit gets the tone
## only), a hint (a chime), erase and undo (a soft blip), and the solve
## (fanfare and a pulse pattern). A pad press that makes no move (a
## highlight toggle) plays the plain tap. After a live solve the wave leads
## into the Solved panel with a confetti burst over the board (SolveBurst)
## and the time counting up (SolvedPanel.count_up(); the HUD fades to
## HUD_DIM_ALPHA meanwhile, so its elapsed time doesn't argue with the
## counting total; restored when the count ends or on any rebind); any key or click
## finishes both at once (the input still acts). Settings: the pause cover's
## Settings button asks Main (settings_requested); set_covered() hides the
## cover's content while the panel is over it.

## Leave for the title (after the confirmation while timing; see "Back").
signal back_requested
## Continue on the Solved panel (PLAY only). Main opens the results screen.
signal continue_requested
## Persist the bound game now (PLAY only). See "Saving" above.
signal save_requested
## The pause cover's Settings button (Main opens the Settings panel).
signal settings_requested

enum Mode { PLAY, REVIEW }

## Space between the header chip's pips, name and date; the date is this
## much smaller than the name.
const TITLE_CHIP_GAP: int = 10
const TITLE_DATE_SMALLER: int = 4
## The HUD's opacity while the Solved panel's time counts up.
const HUD_DIM_ALPHA: float = 0.35
## A periodic save every this many seconds of play.
const CHECKPOINT_SECONDS: int = 2

var state: GameState
var mode: Mode = Mode.PLAY
## The play clock of the bound game (replaced on every bind).
var clock: TimerClock = TimerClock.new()
## Microsecond time source for the clock (tests inject a fake one).
var time_source: Callable = Callable(Time, &"get_ticks_usec"):
	set(value):
		time_source = value
		clock.time_source = value
## Returns whether the window currently has focus and isn't minimised.
## Replaceable so tests can simulate focus changes headless.
var window_active: Callable = _real_window_active

## Window focus at the previous tick (for the focus-loss edge).
var _was_active: bool = false
## floori(elapsed / CHECKPOINT_SECONDS) at the last checkpoint.
var _checkpoint: int = 0
var _celebration: Tween
## bind() arguments received before _ready, applied there.
var _pending_bind: Array = []
## Back paused the game to show the confirmation (so Stay resumes it).
var _paused_for_confirm: bool = false
## Nothing (move, time, pause) changed since the last save_requested.
var _saved_clean: bool = false
## The Back confirmation (created in _ready, drawn above everything).
var confirm: ConfirmPanel
## Orientation, touch and safe area (see apply_layout()).
var layout: ScreenLayout = ScreenLayout.new()
## Where the parts were placed by the last relayout.
var placed: GameLayout
## Veils the board behind the Solved panel (shown with it; never takes
## clicks).
var solved_scrim: Control
## The header's difficulty chip: pips, the difficulty name (title_label, in
## its accent) and the muted date (title_date).
var title_chip: HBoxContainer
var title_pips: DifficultyPips
var title_date: Label
## Difficulty of the bound game (the chip's accent), or -1.
var _title_difficulty: int = -1
## Confetti over the board after a live solve.
var burst: SolveBurst
## The bound game was solved while shown (the next Solved panel gets the
## burst and the count-up; a re-opened solved game doesn't).
var _live_solve: bool = false
## Feel bookkeeping: the history size after the last move seen, whether
## this intent already made its sound (mistake / hint), and a count of moves
## (a pad press that adds none plays the tap).
var _feel_history: int = 0
var _feel_handled: bool = false
var _feel_moves: int = 0
## The Settings panel is over this screen (the cover's content hides).
var _covered: bool = false

@onready var background: ColorRect = %Background
@onready var board: BoardView = %Board
@onready var pause_overlay: PauseOverlay = %PauseOverlay
@onready var solved_panel: SolvedPanel = %SolvedPanel
@onready var pad: NumberPad = %Pad
@onready var frame: Control = %Frame
@onready var board_area: Control = %BoardArea
@onready var hud: VBoxContainer = %Hud
@onready var actions: BoxContainer = %Actions
@onready var hint_button: Button = %HintButton
@onready var erase_button: Button = %EraseButton
@onready var undo_button: Button = %UndoButton
@onready var pause_button: IconButton = %PauseButton
@onready var title_label: Label = %TitleLabel
@onready var time_row: HBoxContainer = %TimeRow
@onready var time_label: Label = %TimeLabel
@onready var penalty_label: Label = %PenaltyLabel
@onready var review_label: Label = %ReviewLabel
@onready var stats_row: HBoxContainer = %StatsRow
@onready var mistakes_label: Label = %MistakesLabel
@onready var hints_label: Label = %HintsLabel
@onready var back_button: IconButton = %BackButton


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	for b: Button in [hint_button, erase_button, undo_button]:
		UiTheme.wire_button(b, false)  # their moves make their own sounds
	for b: Button in [pause_button, back_button]:
		UiTheme.wire_button(b)
	_build_title_chip()
	pause_overlay.visible = false
	solved_panel.visible = false
	board.cell_clicked.connect(_on_cell_clicked)
	pad.digit_pressed.connect(_on_digit_pressed)
	hint_button.pressed.connect(_on_hint_pressed)
	erase_button.pressed.connect(_on_erase_pressed)
	undo_button.pressed.connect(_on_undo_pressed)
	pause_button.pressed.connect(_on_pause_pressed)
	pause_overlay.resume_requested.connect(_on_resume_pressed)
	pause_overlay.settings_requested.connect(settings_requested.emit)
	solved_panel.continue_requested.connect(_on_continue_pressed)
	solved_panel.count_finished.connect(_restore_hud)
	back_button.pressed.connect(request_back)
	solved_scrim = Control.new()
	solved_scrim.name = "SolvedScrim"
	solved_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	solved_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	solved_scrim.visible = false
	solved_scrim.draw.connect(_draw_scrim)
	board_area.add_child(solved_scrim)
	board_area.move_child(solved_scrim, solved_panel.get_parent().get_index())
	solved_panel.visibility_changed.connect(func() -> void: solved_scrim.visible = solved_panel.visible)
	burst = SolveBurst.new()
	burst.name = "SolveBurst"
	burst.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board_area.add_child(burst)
	board_area.move_child(burst, solved_panel.get_parent().get_index())  # over the veil, under the panel
	time_label.add_theme_font_override(&"font", UiTheme.display_numeric_font())
	penalty_label.add_theme_font_override(&"font", UiTheme.numeric_font())
	review_label.add_theme_font_override(&"font", UiTheme.display_numeric_font())
	confirm = ConfirmPanel.new()
	confirm.name = "BackConfirm"
	add_child(confirm)
	# Only the plain cover shows around the Back dialog (no clipped "Paused").
	confirm.visibility_changed.connect(_show_cover_content)
	confirm.cancelled.connect(_on_confirm_stay)
	confirm.confirmed.connect(_on_confirm_leave)
	UiTheme.notifier.palette_changed.connect(_apply_theme)
	_apply_theme()
	resized.connect(_relayout)
	_relayout()
	if _pending_bind.is_empty():
		_refresh_hud_empty()
	else:
		var args: Array = _pending_bind
		_pending_bind = []
		bind(args[0], args[1], args[2])


## The header chip: TitleLabel (from the scene) moves into an HBox with the
## pip meter before it and the date after it.
func _build_title_chip() -> void:
	title_chip = HBoxContainer.new()
	title_chip.name = "TitleChip"
	title_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_chip.add_theme_constant_override(&"separation", TITLE_CHIP_GAP)
	frame.add_child(title_chip)
	title_pips = DifficultyPips.new()
	title_pips.name = "TitlePips"
	title_pips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_chip.add_child(title_pips)
	title_label.reparent(title_chip)
	title_label.clip_text = false
	title_label.add_theme_font_override(&"font", UiTheme.display_font())
	title_date = Label.new()
	title_date.name = "TitleDate"
	title_date.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_chip.add_child(title_date)


## Colours from the active palette (on _ready and on every palette change).
func _apply_theme() -> void:
	var p: Palette = UiTheme.palette
	background.color = p.background
	for b: Button in [hint_button, erase_button, undo_button, pause_button, back_button]:
		UiTheme.style_button(b)
	title_label.add_theme_color_override(&"font_color",
		p.difficulty_accent(_title_difficulty) if _title_difficulty >= 0 else p.text)
	title_date.add_theme_color_override(&"font_color", p.text_muted)
	time_label.add_theme_color_override(&"font_color", p.text)
	penalty_label.add_theme_color_override(&"font_color", p.text_penalty)
	review_label.add_theme_color_override(&"font_color", p.solved)
	mistakes_label.add_theme_color_override(&"font_color", p.text_muted)
	hints_label.add_theme_color_override(&"font_color", p.text_muted)
	solved_scrim.queue_redraw()


## The pause cover shows its title and buttons unless a dialog is over it
## (the Back dialog or the Settings panel).
func _show_cover_content() -> void:
	pause_overlay.set_content_shown(not confirm.visible and not _covered)


## The Settings panel is (or no longer is) over this screen (Main).
func set_covered(covered: bool) -> void:
	_covered = covered
	_show_cover_content()


## Pause a game being timed (PLAY, not complete) so a panel can cover it.
## Returns whether this call paused it (the caller resumes it afterwards).
func pause_for_panel() -> bool:
	if state == null or mode != Mode.PLAY or state.is_complete() or state.paused:
		return false
	state.set_paused(true)  # hides the board, stops the clock, saves
	return state.paused


## Resume a game pause_for_panel() paused, now the panel is gone (no-op if
## it is no longer the bound, paused, playable game).
func resume_from_panel() -> void:
	if state != null and mode == Mode.PLAY and state.paused and not state.is_complete():
		state.set_paused(false)


## The veil behind the Solved panel (the shared scrim helper, in the
## background colour, rounded like the board): the finished board reads
## faded under the panel.
func _draw_scrim() -> void:
	UiTheme.draw_scrim(solved_scrim, Rect2(Vector2.ZERO, solved_scrim.size), UiTheme.palette.solved_veil,
		UiTheme.CORNER_RADIUS)


## Use `p_layout` (orientation, touch sizes, safe area) from now on and
## place everything for it. Nothing about the game changes.
func apply_layout(p_layout: ScreenLayout) -> void:
	layout = p_layout
	_relayout()


## Sizes for the layout, then the parts where GameLayout puts them.
func _relayout() -> void:
	if not is_node_ready():
		return
	var portrait: bool = layout.is_portrait()
	for b: Button in [hint_button, erase_button, undo_button, pause_button, back_button]:
		b.add_theme_font_size_override(&"font_size", layout.font(UiTheme.ACTION_FONT_SIZE))
	for b: Button in [hint_button, erase_button, undo_button]:
		b.custom_minimum_size.y = layout.target(UiTheme.ACTION_BUTTON_HEIGHT)
	var title_font: int = layout.font(UiTheme.PORTRAIT_TITLE_FONT_SIZE if portrait else UiTheme.TITLE_FONT_SIZE)
	title_label.add_theme_font_size_override(&"font_size", title_font)
	title_date.add_theme_font_size_override(&"font_size", layout.font(title_font - TITLE_DATE_SMALLER))
	penalty_label.add_theme_font_size_override(&"font_size", layout.font(UiTheme.PENALTY_FONT_SIZE))
	review_label.add_theme_font_size_override(&"font_size",
		layout.font(UiTheme.PORTRAIT_REVIEW_FONT_SIZE if portrait else UiTheme.REVIEW_FONT_SIZE))
	for l: Label in [mistakes_label, hints_label]:
		l.add_theme_font_size_override(&"font_size", layout.font(UiTheme.HUD_FONT_SIZE))
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_chip.alignment = BoxContainer.ALIGNMENT_CENTER if portrait else BoxContainer.ALIGNMENT_BEGIN
	# Portrait: the HUD is a centred stack at the bottom of its band, just
	# above the board.
	var centred: BoxContainer.AlignmentMode = BoxContainer.ALIGNMENT_CENTER if portrait \
			else BoxContainer.ALIGNMENT_BEGIN
	hud.alignment = BoxContainer.ALIGNMENT_END if portrait else BoxContainer.ALIGNMENT_BEGIN
	time_row.alignment = centred
	stats_row.alignment = centred
	review_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if portrait else HORIZONTAL_ALIGNMENT_LEFT
	penalty_label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if portrait else Control.SIZE_EXPAND_FILL

	# The HUD's size with the large and the normal portrait timer; GameLayout
	# picks the large one when the board keeps its full width with it.
	var full := Rect2(Vector2.ZERO, size)
	var normal_font: int = layout.font(UiTheme.PORTRAIT_TIME_FONT_SIZE if portrait else UiTheme.TIME_FONT_SIZE)
	var hud_large := Vector2.ZERO
	if portrait:
		time_label.add_theme_font_size_override(&"font_size", layout.font(UiTheme.PORTRAIT_TIME_FONT_SIZE_LARGE))
		hud_large = hud.get_combined_minimum_size()
	time_label.add_theme_font_size_override(&"font_size", normal_font)
	var g: GameLayout = GameLayout.compute(full, layout, title_chip.get_combined_minimum_size().y,
		hud.get_combined_minimum_size(), actions.visible, hud_large)
	if g.large_timer:
		time_label.add_theme_font_size_override(&"font_size", layout.font(UiTheme.PORTRAIT_TIME_FONT_SIZE_LARGE))
	# A long chip ("Grandmaster · 23 Nov 2026") drops its date rather than
	# run under the Pause button.
	title_date.visible = title_date.text != ""
	if title_chip.get_combined_minimum_size().x > g.title.size.x + 0.5:
		title_date.visible = false
	_align_penalty_baseline()
	placed = g
	_place(frame, g.frame)
	frame.scale = Vector2.ONE * g.frame_scale
	_place(back_button, g.back)
	_place(pause_button, g.pause)
	_place(title_chip, g.title)
	_place(hud, g.hud)
	_place(board_area, g.board)
	board.set_side(g.board.size.x)
	pad.configure(g.pad_button, g.pad_gap)
	pad.position = g.pad.position
	actions.vertical = g.actions_vertical
	actions.add_theme_constant_override(&"separation", int(g.actions_gap))
	_place(actions, g.actions)
	pause_overlay.apply_layout(layout)
	solved_panel.apply_layout(layout)
	confirm.apply_layout(layout)


## The penalty ("+1:30") sits on the big timer's baseline: bottom-aligned,
## lifted by the difference of the two fonts' descents.
func _align_penalty_baseline() -> void:
	var tf: Font = time_label.get_theme_font(&"font")
	var pf: Font = penalty_label.get_theme_font(&"font")
	var lift: float = tf.get_descent(time_label.get_theme_font_size(&"font_size")) \
			- pf.get_descent(penalty_label.get_theme_font_size(&"font_size"))
	var sb := StyleBoxEmpty.new()
	sb.content_margin_bottom = maxf(0.0, lift)
	penalty_label.add_theme_stylebox_override(&"normal", sb)
	penalty_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	penalty_label.size_flags_vertical = Control.SIZE_FILL


static func _place(c: Control, r: Rect2) -> void:
	c.position = r.position
	c.size = r.size


## Show `game` (null clears the screen) in `p_mode`. With `start_paused`
## (PLAY only) the game is paused before anything is drawn or connected, so
## the board never flashes and no save is requested. May be called again with
## another game: the previous one is disconnected first, and the clock and any
## celebration start over. Called before _ready, it is applied in _ready.
func bind(game: GameState, p_mode: Mode = Mode.PLAY, start_paused: bool = false) -> void:
	if not is_node_ready():
		_pending_bind = [game, p_mode, start_paused]
		return
	# Charge the outgoing game up to now before its clock is replaced.
	_close_interval()
	confirm.visible = false
	_paused_for_confirm = false
	if state != null:
		for pair: Array in _connections():
			var sig: Signal = pair[0]
			if sig.is_connected(pair[1]):
				sig.disconnect(pair[1])
	_end_celebration()
	_restore_hud()
	_live_solve = false
	state = game
	_saved_clean = false
	mode = p_mode if game != null else Mode.PLAY
	clock = TimerClock.new()
	clock.time_source = time_source
	if game != null and mode == Mode.PLAY and start_paused:
		game.set_paused(true)
	elif game != null and mode == Mode.REVIEW and game.paused:
		game.set_paused(false)  # review never hides the board
	board.bind(game, mode == Mode.PLAY)
	pad.bind(game)
	solved_panel.visible = false
	if game == null:
		_refresh_hud_empty()
		return
	for pair: Array in _connections():
		var sig: Signal = pair[0]
		sig.connect(pair[1])
	_feel_history = game.history.size()
	_feel_handled = false
	var p: Puzzle = game.puzzle
	_set_title(p.display_difficulty(), "" if p.date == "" else Daily.medium_date(p.date))
	_checkpoint = _checkpoint_index()
	_refresh_hud()
	_relayout()  # the HUD's height depends on the mode
	if mode == Mode.PLAY and game.is_complete():
		_show_solved_panel()


## The header chip for `difficulty` (-1 = none: empty) and `date` text.
func _set_title(difficulty: int, date: String) -> void:
	_title_difficulty = difficulty
	title_label.text = Daily.display_name(difficulty) if difficulty >= 0 else ""
	title_date.text = ("·  " + date) if date != "" else ""
	title_pips.visible = difficulty >= 0
	if difficulty >= 0:
		title_pips.difficulty = difficulty
	title_label.add_theme_color_override(&"font_color",
		UiTheme.palette.difficulty_accent(difficulty) if difficulty >= 0 else UiTheme.palette.text)


## [signal, handler] pairs this screen keeps on the bound game.
func _connections() -> Array[Array]:
	return [
		[state.changed, _on_changed],
		[state.completed, _on_completed],
		[state.move_made, _request_save],
		[state.paused_changed, _on_paused_changed],
		[state.timing_will_change, _close_interval],
		[state.mistake_made, _feel_mistake],
		[state.hinted, _feel_hint],
		[state.move_made, _feel_move],
	]


func _on_changed() -> void:
	_saved_clean = false
	_refresh_hud()


func _process(_delta: float) -> void:
	tick()


## One frame: pause on a focus-loss edge, charge the interval since the last
## sample, save at checkpoints, update the time label. _process calls it every
## frame; tests call it after moving their fake time source.
func tick() -> void:
	if state == null:
		return
	var active: bool = window_active.call()
	if _was_active and not active and mode == Mode.PLAY and is_visible_in_tree():
		# Backup for a missed focus-out notification (and minimising). Only
		# the edge pauses, so resuming while still unfocused (e.g. the
		# editor's embedded Game tab) isn't immediately undone.
		state.set_paused(true)
	_was_active = active
	_close_interval()
	if mode == Mode.PLAY and _checkpoint_index() > _checkpoint:
		_request_save()
	_refresh_time()


## Charge the interval since the last clock sample to the run state in force
## during it, and start the next one with the current state.
func _close_interval() -> void:
	if state != null:
		var before: float = state.elapsed
		state.add_elapsed(clock.sample(_should_run()))
		if state.elapsed != before:
			_saved_clean = false


func _should_run() -> bool:
	return state != null and mode == Mode.PLAY and is_visible_in_tree() and not state.paused \
			and not state.is_complete()


func _checkpoint_index() -> int:
	return floori(state.elapsed / CHECKPOINT_SECONDS)


## Bring elapsed up to now, then ask the owner to save (PLAY only).
func _request_save() -> void:
	if state == null or mode != Mode.PLAY:
		return
	_close_interval()
	_checkpoint = _checkpoint_index()
	save_requested.emit()
	_saved_clean = true


func _real_window_active() -> bool:
	var w: Window = get_window()
	return w != null and w.has_focus() and w.mode != Window.MODE_MINIMIZED


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED:
			pause_and_save()
		NOTIFICATION_WM_CLOSE_REQUEST:
			_request_save()
		NOTIFICATION_VISIBILITY_CHANGED:
			# Charge the time while shown; nothing while hidden.
			if is_node_ready():
				_close_interval()


## The app lost focus or went to the background (Android may then kill it
## without a close request): pause and save at once (PLAY, while shown).
## Saves once: a pause that flips saves through paused_changed; an already
## paused or complete game is saved unless nothing changed since the last
## save (Android sends focus-out, then paused). Coming back never resumes.
func pause_and_save() -> void:
	if state == null or mode != Mode.PLAY or not is_visible_in_tree():
		return
	var was_paused: bool = state.paused
	state.set_paused(true)
	if state.paused == was_paused and not _saved_clean:
		_request_save()


func _on_paused_changed(is_paused: bool) -> void:
	# The interval up to the flip was closed on timing_will_change.
	clock.set_running(_should_run())
	if is_paused:
		_request_save()


func _on_cell_clicked(cell: int) -> void:
	if state == null:
		return
	if mode == Mode.REVIEW:
		var v: int = state.value_at(cell)
		if v != 0:
			state.toggle_highlight(v)
		return
	state.click_cell(cell)


func _on_digit_pressed(d: int) -> void:
	if state == null:
		return
	var moves: int = _feel_moves
	if mode == Mode.REVIEW:
		state.toggle_highlight(d)
	else:
		state.press_digit(d)
	if _feel_moves == moves:
		Feedback.cue_tap()  # a highlight toggle: no move, no move sound


# --- Feel (sounds, haptics; PLAY only) ------------------------------------------

func _feel_mistake(_cell: int) -> void:
	if mode != Mode.PLAY:
		return
	_feel_handled = true
	Feedback.cue_sound(Synth.Sound.MISTAKE)
	Feedback.cue_haptic(Feedback.Haptic.MISTAKE)


func _feel_hint(_cell: int) -> void:
	if mode != Mode.PLAY:
		return
	_feel_handled = true
	Feedback.cue_sound(Synth.Sound.HINT)
	Feedback.cue_haptic(Feedback.Haptic.PLACE)


## move_made: the sound of the move, unless this intent already made one
## (mistake, hint) or completed the puzzle (the fanfare plays).
func _feel_move() -> void:
	var handled: bool = _feel_handled
	_feel_handled = false
	var n: int = state.history.size()
	var grew: bool = n > _feel_history
	_feel_history = n
	_feel_moves += 1
	if mode != Mode.PLAY or handled or state.is_complete():
		return
	if not grew:
		Feedback.cue_sound(Synth.Sound.ERASE)  # undo
		return
	var m: GameState.Move = state.history[n - 1]
	if m.after == 0:
		Feedback.cue_sound(Synth.Sound.ERASE)
	elif state.is_wrong(m.cell):
		Feedback.cue_sound(Synth.Sound.MISTAKE)  # a known wrong digit again: no new penalty
	else:
		Feedback.cue_sound(Synth.Sound.PLACE, Synth.place_pitch(m.after))
		Feedback.cue_haptic(Feedback.Haptic.PLACE)


func _on_hint_pressed() -> void:
	if state != null and mode == Mode.PLAY:
		state.hint()


func _on_erase_pressed() -> void:
	if state != null and mode == Mode.PLAY:
		state.erase()


func _on_undo_pressed() -> void:
	if state != null and mode == Mode.PLAY:
		state.undo()


func _on_pause_pressed() -> void:
	if state != null and mode == Mode.PLAY:
		state.toggle_pause()


func _on_resume_pressed() -> void:
	if state != null:
		state.set_paused(false)


## Back to the title: Esc with nothing selected, or the Back button. See
## "Back" in the class docs.
func request_back() -> void:
	if state == null or confirm.is_open():
		return
	if mode == Mode.PLAY and not state.is_complete():
		_paused_for_confirm = not state.paused
		state.set_paused(true)  # hides the board, stops the clock, saves
		confirm.open("Leave puzzle?", "Your progress and time are saved.", "Stay", "Leave")
		return
	_request_save()
	back_requested.emit()


## The Android back button, and Esc with nothing selected (not while
## paused: Esc does nothing then): Stay while the Back dialog is open;
## Continue (to the results) on a solved game; otherwise the Back flow
## (pause, save, confirm; a REVIEW leaves at once). The HUD Back button
## calls request_back() directly, so it still leaves a solved game.
func go_back() -> void:
	if state == null:
		return
	if confirm.is_open():
		confirm.cancel()
	elif mode == Mode.PLAY and state.is_complete():
		_end_celebration()
		_on_continue_pressed()
	else:
		request_back()


func _on_confirm_stay() -> void:
	if _paused_for_confirm and state != null:
		state.set_paused(false)
	_paused_for_confirm = false


func _on_confirm_leave() -> void:
	_paused_for_confirm = false
	_request_save()
	back_requested.emit()


func _on_continue_pressed() -> void:
	solved_panel.visible = false
	if mode == Mode.PLAY:
		continue_requested.emit()


## Clicks that reach the screen itself missed the board and every button.
func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	accept_event()
	if mb.pressed and state != null:
		state.deselect()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or state == null or not is_visible_in_tree():
		return
	if handle_key(key):
		get_viewport().set_input_as_handled()


## Apply one key press to the state. Returns true if the key is a game key.
## Digits and erase use the logical keycode (what the key types), falling back
## to the physical top-row key when the logical one isn't a game key (AZERTY,
## where the top row types symbols). WASD uses the physical position so it
## works on any layout; Ctrl+Z, P and H use the logical letter. Arrows, WASD
## and Ctrl+Z repeat when held; digits, erase, Esc, P, Space and H don't.
## Numpad with NumLock off sends navigation keys (KEY_HOME, KEY_END, ...) on
## most platforms, not KEY_KP_*; those are not game keys.
func handle_key(key: InputEventKey) -> bool:
	if confirm.is_open():
		return confirm.handle_key(key)
	if mode == Mode.REVIEW:
		return _handle_review_key(key)
	var code: Key = key.keycode
	var command: bool = key.ctrl_pressed or key.meta_pressed
	if command:
		if code == KEY_Z and not key.shift_pressed and not key.alt_pressed:
			state.undo()
			return true
		return false
	if key.alt_pressed:
		return false
	if code == KEY_P or code == KEY_SPACE:
		if not key.echo:
			state.toggle_pause()
		return true
	if state.paused:
		# Nothing else acts while paused (the state ignores it anyway); Esc
		# neither resumes nor leaves.
		return true
	if code == KEY_H:
		if not key.echo:
			state.hint()
		return true
	var dir: Vector2i = _direction(key)
	if dir != Vector2i.ZERO:
		state.move_selection(dir.y, dir.x)
		return true
	if key.echo:
		return false
	var digit: int = KeyInput.digit(key)
	if digit > 0:
		state.press_digit(digit)
		return true
	if digit == 0 or code == KEY_DELETE or code == KEY_BACKSPACE:
		state.erase()
		return true
	if code == KEY_ESCAPE:
		if state.selected != GameState.NO_CELL:
			state.deselect()
		else:
			go_back()
		return true
	return false


## REVIEW: digits toggle the highlight, Esc goes back; nothing else.
func _handle_review_key(key: InputEventKey) -> bool:
	if key.echo or key.ctrl_pressed or key.meta_pressed or key.alt_pressed:
		return false
	var digit: int = KeyInput.digit(key)
	if digit > 0:
		state.toggle_highlight(digit)
		return true
	if key.keycode == KEY_ESCAPE:
		go_back()
		return true
	return false


## (col, row) step for an arrow or WASD key, else ZERO.
static func _direction(key: InputEventKey) -> Vector2i:
	match key.keycode:
		KEY_UP:
			return Vector2i(0, -1)
		KEY_DOWN:
			return Vector2i(0, 1)
		KEY_LEFT:
			return Vector2i(-1, 0)
		KEY_RIGHT:
			return Vector2i(1, 0)
	match key.physical_keycode:
		KEY_W:
			return Vector2i(0, -1)
		KEY_S:
			return Vector2i(0, 1)
		KEY_A:
			return Vector2i(-1, 0)
		KEY_D:
			return Vector2i(1, 0)
	return Vector2i.ZERO


# --- HUD ---------------------------------------------------------------------

func _refresh_hud() -> void:
	var play: bool = mode == Mode.PLAY
	time_row.visible = play
	actions.visible = play
	review_label.visible = not play
	if not play:
		review_label.text = "Solved  ·  " + TimeFormat.format_time(state.score_seconds())
	hint_button.disabled = not (play and state.can_hint())
	erase_button.disabled = not (play and state.can_erase())
	undo_button.disabled = not (play and state.can_undo())
	pause_button.visible = play
	pause_button.disabled = not (play and state.can_pause())
	if state.paused:
		pause_button.set_symbol(IconButton.Icon.PLAY, "Resume")
	else:
		pause_button.set_symbol(IconButton.Icon.PAUSE, "Pause")
	pause_overlay.visible = play and state.paused
	back_button.disabled = false
	mistakes_label.text = "Mistakes: %d" % state.mistakes
	hints_label.text = "Hints: %d" % state.hints()
	_refresh_time()


func _refresh_hud_empty() -> void:
	_set_title(-1, "")
	time_row.visible = true
	actions.visible = true
	review_label.visible = false
	_relayout()
	for b: Button in [hint_button, erase_button, undo_button, pause_button, back_button]:
		b.disabled = true
	pause_button.visible = true
	pause_button.set_symbol(IconButton.Icon.PAUSE, "Pause")
	pause_overlay.visible = false
	time_label.text = ""
	penalty_label.text = ""
	mistakes_label.text = ""
	hints_label.text = ""


## Time as mm:ss (h:mm:ss from an hour) and the penalty as "+m:ss" (blank
## while there is none).
func _refresh_time() -> void:
	if state == null:
		return
	var t: String = TimeFormat.format_time(state.elapsed_seconds())
	if time_label.text != t:
		time_label.text = t
	var p: String = TimeFormat.format_penalty(state.penalty_seconds())
	if penalty_label.text != p:
		penalty_label.text = p


# --- Completion ----------------------------------------------------------------

## The clock was charged up to the completing move (timing_will_change); now
## hold it, sweep the celebration wave across the board, then show the Solved
## panel (PLAY only).
func _on_completed() -> void:
	clock.set_running(false)
	_refresh_time()
	if mode != Mode.PLAY:
		return
	_end_celebration()
	_live_solve = true
	Feedback.cue_sound(Synth.Sound.FANFARE)
	Feedback.cue_haptic(Feedback.Haptic.SOLVE)
	_celebration = create_tween()
	_celebration.tween_property(board, ^"celebration", 1.0, UiTheme.CELEBRATION_SECONDS).from(0.0)
	_celebration.tween_callback(finish_celebration)


## True while the completion wave is playing.
func is_celebrating() -> bool:
	return _celebration != null and _celebration.is_valid() and _celebration.is_running()


## End the wave now (if playing) and show the Solved panel.
func finish_celebration() -> void:
	_end_celebration()
	if state != null and mode == Mode.PLAY and state.is_complete():
		_show_solved_panel()


func _end_celebration() -> void:
	if _celebration != null and _celebration.is_valid():
		_celebration.kill()
	_celebration = null
	board.celebration = BoardView.NO_CELEBRATION
	finish_solve_moment()


func _show_solved_panel() -> void:
	solved_panel.show_result(state)
	solved_panel.visible = true
	if _live_solve:
		# The live solve's moment: confetti and the time counting up.
		_live_solve = false
		var p: Palette = UiTheme.palette
		var colors: Array[Color] = [p.difficulty_accent(state.puzzle.difficulty), p.accent]
		for d in Daily.DIFFICULTIES.size():
			colors.append(p.difficulty_accent(d))
		burst.start(state.puzzle.seed_value, colors)
		solved_panel.count_up()
		if solved_panel.is_counting():
			# The HUD's time (elapsed only) would disagree with the
			# counting total beside it: faded until the count is done.
			hud.modulate.a = HUD_DIM_ALPHA


## The HUD at full strength again (the count-up ended, or a rebind).
func _restore_hud() -> void:
	hud.modulate.a = 1.0


## True while the burst or the count-up is running.
func is_solve_moment_running() -> bool:
	return burst.is_running() or solved_panel.is_counting()


## End the burst and the count-up now (the final time shows).
func finish_solve_moment() -> void:
	if burst != null:
		burst.finish()
	if solved_panel != null and solved_panel.is_counting():
		solved_panel.finish_count_up()


## Any key or click finishes the solve moment's burst and count-up (the
## input itself still acts).
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not is_solve_moment_running():
		return
	var press: bool = event.is_pressed() and (event is InputEventKey or event is InputEventMouseButton
			or event is InputEventScreenTouch)
	if press:
		finish_solve_moment()

## Main draws one shared Backdrop behind every screen (Stage 10): it hides
## this screen's own opaque base colour (kept, and still themed, for the
## screen used on its own).
func show_own_background(on: bool) -> void:
	background.visible = on
