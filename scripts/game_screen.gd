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
## area: Back top left, the theme button bottom left, BoardArea (612 px square
## at x 138) holding the board, PauseOverlay (full rect) and the Solved panel
## (centred); a right column at x 818, 324 px wide: the title, the HUD box
## (time + penalty + Pause button / review line, mistakes and hints), the
## pad, and the Actions row (Hint, Erase, Undo, one pad column each). Portrait:
## a top bar (Back, title, theme), the HUD, the board at full width, and the
## pad with Hint / Erase / Undo as a column beside it. Relayouts never touch
## the game, its selection or its clock.
##
## Phones: go_back() is the Android back button (Main routes it): the Back
## flow, or Stay while the Back dialog is open. Going to the background
## (NOTIFICATION_APPLICATION_PAUSED) or losing focus pauses and saves at once.

## Leave for the title (after the confirmation while timing; see "Back").
signal back_requested
## Continue on the Solved panel (PLAY only). Main opens the results screen.
signal continue_requested
## The theme button or T (any mode, also while paused; not while the Back
## confirmation is open). Main switches the palette and saves the setting.
signal theme_toggle_requested
## Persist the bound game now (PLAY only). See "Saving" above.
signal save_requested

enum Mode { PLAY, REVIEW }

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
@onready var pause_button: Button = %PauseButton
@onready var title_label: Label = %TitleLabel
@onready var time_row: HBoxContainer = %TimeRow
@onready var time_label: Label = %TimeLabel
@onready var penalty_label: Label = %PenaltyLabel
@onready var review_label: Label = %ReviewLabel
@onready var mistakes_label: Label = %MistakesLabel
@onready var hints_label: Label = %HintsLabel
@onready var back_button: Button = %BackButton
@onready var theme_button: Button = %ThemeButton


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	for b: Button in [hint_button, erase_button, undo_button, pause_button, back_button, theme_button]:
		b.focus_mode = Control.FOCUS_NONE
	pause_overlay.visible = false
	solved_panel.visible = false
	board.cell_clicked.connect(_on_cell_clicked)
	pad.digit_pressed.connect(_on_digit_pressed)
	hint_button.pressed.connect(_on_hint_pressed)
	erase_button.pressed.connect(_on_erase_pressed)
	undo_button.pressed.connect(_on_undo_pressed)
	pause_button.pressed.connect(_on_pause_pressed)
	pause_overlay.resume_requested.connect(_on_resume_pressed)
	solved_panel.continue_requested.connect(_on_continue_pressed)
	back_button.pressed.connect(request_back)
	theme_button.pressed.connect(theme_toggle_requested.emit)
	confirm = ConfirmPanel.new()
	confirm.name = "BackConfirm"
	add_child(confirm)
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


## Colours from the active palette (on _ready and on every palette change).
func _apply_theme() -> void:
	var p: Palette = UiTheme.palette
	background.color = p.background
	for b: Button in [hint_button, erase_button, undo_button, pause_button, back_button, theme_button]:
		UiTheme.style_button(b)
	# Names the theme it switches to.
	theme_button.text = "Light" if p.is_dark else "Dark"
	title_label.add_theme_color_override(&"font_color", p.text)
	time_label.add_theme_color_override(&"font_color", p.text)
	penalty_label.add_theme_color_override(&"font_color", p.text_penalty)
	review_label.add_theme_color_override(&"font_color", p.solved)
	mistakes_label.add_theme_color_override(&"font_color", p.text_muted)
	hints_label.add_theme_color_override(&"font_color", p.text_muted)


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
	for b: Button in [hint_button, erase_button, undo_button, pause_button, back_button, theme_button]:
		b.add_theme_font_size_override(&"font_size", layout.font(UiTheme.ACTION_FONT_SIZE))
	for b: Button in [hint_button, erase_button, undo_button]:
		b.custom_minimum_size.y = layout.target(UiTheme.ACTION_BUTTON_HEIGHT)
	# Pause / Resume gets a little wider on phones (both words fit with room).
	var pause_w: float = UiTheme.TOUCH_PAUSE_WIDTH if portrait or layout.touch else UiTheme.HUD_BUTTON_SIZE.x
	pause_button.custom_minimum_size = layout.target_size(Vector2(pause_w, UiTheme.HUD_BUTTON_SIZE.y))
	title_label.add_theme_font_size_override(&"font_size",
		layout.font(UiTheme.PORTRAIT_TITLE_FONT_SIZE if portrait else UiTheme.TITLE_FONT_SIZE))
	time_label.add_theme_font_size_override(&"font_size",
		layout.font(UiTheme.PORTRAIT_TIME_FONT_SIZE if portrait else UiTheme.TIME_FONT_SIZE))
	penalty_label.add_theme_font_size_override(&"font_size", layout.font(UiTheme.PENALTY_FONT_SIZE))
	review_label.add_theme_font_size_override(&"font_size",
		layout.font(UiTheme.PORTRAIT_REVIEW_FONT_SIZE if portrait else UiTheme.REVIEW_FONT_SIZE))
	for l: Label in [mistakes_label, hints_label]:
		l.add_theme_font_size_override(&"font_size", layout.font(UiTheme.HUD_FONT_SIZE))
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if portrait else HORIZONTAL_ALIGNMENT_LEFT
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER if portrait else VERTICAL_ALIGNMENT_TOP
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if portrait \
			else TextServer.OVERRUN_NO_TRIMMING

	var g: GameLayout = GameLayout.compute(Rect2(Vector2.ZERO, size), layout,
		title_label.get_combined_minimum_size().y, hud.get_combined_minimum_size(),
		actions.visible)
	placed = g
	_place(frame, g.frame)
	frame.scale = Vector2.ONE * g.frame_scale
	_place(back_button, g.back)
	_place(theme_button, g.theme)
	_place(title_label, g.title)
	_place(hud, g.hud)
	_place(board_area, g.board)
	board.set_side(g.board.size.x)
	pad.configure(g.pad_button, g.pad_gap, layout.font(UiTheme.PAD_COUNT_FONT_SIZE))
	pad.position = g.pad.position
	actions.vertical = g.actions_vertical
	actions.add_theme_constant_override(&"separation", int(g.actions_gap))
	_place(actions, g.actions)
	pause_overlay.apply_layout(layout)
	solved_panel.apply_layout(layout)
	confirm.apply_layout(layout)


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
	var p: Puzzle = game.puzzle
	title_label.text = Daily.display_name(p.display_difficulty()) + ("" if p.date == "" else "  ·  " + Daily.medium_date(p.date))
	_checkpoint = _checkpoint_index()
	_refresh_hud()
	_relayout()  # the HUD's height depends on the mode
	if mode == Mode.PLAY and game.is_complete():
		_show_solved_panel()


## [signal, handler] pairs this screen keeps on the bound game.
func _connections() -> Array[Array]:
	return [
		[state.changed, _on_changed],
		[state.completed, _on_completed],
		[state.move_made, _request_save],
		[state.paused_changed, _on_paused_changed],
		[state.timing_will_change, _close_interval],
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
	if mode == Mode.REVIEW:
		state.toggle_highlight(d)
	else:
		state.press_digit(d)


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
	if key.keycode == KEY_T and not (key.ctrl_pressed or key.meta_pressed or key.alt_pressed):
		if not key.echo:
			theme_toggle_requested.emit()
		return true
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
	pause_button.disabled = not (play and state.can_pause())
	pause_button.text = "Resume" if state.paused else "Pause"
	pause_overlay.visible = play and state.paused
	back_button.disabled = false
	mistakes_label.text = "Mistakes: %d" % state.mistakes
	hints_label.text = "Hints: %d" % state.hints()
	_refresh_time()


func _refresh_hud_empty() -> void:
	title_label.text = ""
	time_row.visible = true
	actions.visible = true
	review_label.visible = false
	_relayout()
	for b: Button in [hint_button, erase_button, undo_button, pause_button, back_button]:
		b.disabled = true
	pause_button.text = "Pause"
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


func _show_solved_panel() -> void:
	solved_panel.show_result(state)
	solved_panel.visible = true
