extends RefCounted
## Stage 3 game screen tests: HUD, wall-clock timekeeping, pause (keys,
## buttons, overlay, focus loss), hint (key, button), save hook, review mode,
## completion celebration and Solved panel. A fresh scenes/game.tscn on the
## fixed test puzzle, driven by real input events through
## Input.parse_input_event (every press paired with a release; see TestUtil).
## The screen's own _process is off and its clock reads a FakeTime, so no
## test depends on real time: tests move the fake time and call tick().

const U := preload("res://tests/test_util.gd")
const GameScene: PackedScene = preload("res://scenes/game.tscn")


## A settable microsecond clock for GameScreen.time_source.
class FakeTime extends RefCounted:
	var usec: int = 1000000

	func now() -> int:
		return usec

	func advance(seconds: float) -> void:
		usec += roundi(seconds * 1000000.0)


## Counts a screen's save / back / continue signals, in order.
class Recorder extends RefCounted:
	var order: Array[String] = []
	## GameState.elapsed at each save_requested.
	var saved_elapsed: Array[float] = []
	var _screen: GameScreen

	func _init(screen: GameScreen) -> void:
		_screen = screen
		screen.save_requested.connect(_on_save)
		screen.back_requested.connect(func() -> void: order.append("back"))
		screen.continue_requested.connect(func() -> void: order.append("continue"))

	func _on_save() -> void:
		order.append("save")
		saved_elapsed.append(_screen.state.elapsed)

	func saves() -> int:
		return order.count("save")


var ft: FakeTime


func run(t: TestRunner) -> void:
	await _test_hud(t)
	await _test_clock(t)
	await _test_stall_charged(t)
	await _test_pause_keys(t)
	await _test_pause_hides_board(t)
	await _test_paused_input(t)
	await _test_focus_loss(t)
	await _test_hint_input(t)
	await _test_save_hook(t)
	await _test_start_paused(t)
	await _test_review(t)
	await _test_completion(t)
	await _test_hint_completes(t)
	await _test_rebind_complete(t)
	await _test_bind_before_ready(t)
	await _test_back_confirm(t)
	_test_palette(t)


# --- Helpers -----------------------------------------------------------------

## A fresh game screen in the tree on `game` (default: the fixed puzzle),
## with real-time ticking off, a fresh FakeTime, and one tick() already done
## (it sets the clock's reference; the first interval is never charged).
func _spawn(t: TestRunner, game: GameState = null, mode: GameScreen.Mode = GameScreen.Mode.PLAY,
		start_paused: bool = false) -> GameScreen:
	var screen: GameScreen = GameScene.instantiate()
	t.root.add_child(screen)
	screen.set_process(false)
	ft = FakeTime.new()
	screen.time_source = ft.now
	screen.bind(game if game != null else U.fixed_game(), mode, start_paused)
	screen.tick()
	await t.process_frame
	return screen


## Let `seconds` of wall time pass, then run one frame of timekeeping.
func _play(screen: GameScreen, seconds: float) -> void:
	ft.advance(seconds)
	screen.tick()


func _free(t: TestRunner, screen: GameScreen) -> void:
	screen.queue_free()
	await t.process_frame


func _click_cell(t: TestRunner, screen: GameScreen, cell: int) -> void:
	U.click(t, screen.board.global_position + screen.board.cell_rect(cell).get_center())


## Fill every open cell but `keep` (or all, with -1) correctly via the state.
func _fill_except(s: GameState, keep: int) -> void:
	for i in 81:
		if not s.is_locked(i) and i != keep and s.entries[i] != s.puzzle.solution[i]:
			s.click_cell(i)
			s.press_digit(s.puzzle.solution[i])


func _last_open(s: GameState) -> int:
	var last: int = -1
	for i in 81:
		if not s.is_locked(i):
			last = i
	return last


## A solved fixed game with one mistake and one hint.
func _solved_game() -> GameState:
	var g: GameState = U.fixed_game()
	g.click_cell(2)
	g.press_digit(U.wrong_digit(g, 2))
	g.hint()
	g.add_elapsed(200.4)
	_fill_except(g, -1)
	return g


# --- Scenarios ---------------------------------------------------------------

func _test_hud(t: TestRunner) -> void:
	var screen: GameScreen = await _spawn(t)
	var s: GameState = screen.state
	# Stage 9: the header is a chip (pips, the name in its accent, the muted date).
	t.check("hud: title shows difficulty and date", screen.title_label.text == "Medium"
		and screen.title_date.text == "·  2 Jan 2026" and screen.title_pips.visible
		and screen.title_label.get_theme_color(&"font_color") == UiTheme.palette.difficulty_medium,
		screen.title_label.text + screen.title_date.text)
	t.check("hud: fresh time, no penalty, counts at 0", screen.time_label.text == "00:00"
		and screen.penalty_label.text == "" and screen.mistakes_label.text == "Mistakes: 0"
		and screen.hints_label.text == "Hints: 0" and not screen.review_label.visible)
	t.check("hud: Hint and Pause enabled, Undo / Erase disabled", not screen.hint_button.disabled
		and not screen.pause_button.disabled and screen.pause_button.icon_kind == IconButton.Icon.PAUSE
		and screen.pause_button.tooltip_text == "Pause" and screen.pause_button.text == ""
		and screen.undo_button.disabled and screen.erase_button.disabled)
	var buttons: Array[Button] = [screen.hint_button, screen.erase_button, screen.undo_button,
		screen.pause_button, screen.pause_overlay.resume_button, screen.solved_panel.continue_button]
	var no_focus: bool = true
	for b in buttons:
		if b.focus_mode != Control.FOCUS_NONE:
			no_focus = false
	t.check("hud: every new button has focus_mode NONE", no_focus)
	s.click_cell(2)
	s.press_digit(U.wrong_digit(s, 2))
	s.click_cell(3)
	s.press_digit(U.wrong_digit(s, 3))
	s.click_cell(5)
	s.press_digit(U.wrong_digit(s, 5))
	t.check("hud: penalty shown separately as +m:ss", screen.penalty_label.text == "+1:30"
		and screen.mistakes_label.text == "Mistakes: 3")
	s.hint()
	t.check("hud: hint adds to count and penalty", screen.hints_label.text == "Hints: 1"
		and screen.penalty_label.text == "+2:30")
	s.add_elapsed(3725.0)
	screen.tick()
	t.check("hud: h:mm:ss from one hour", screen.time_label.text == "1:02:05", screen.time_label.text)
	var col: Rect2 = Rect2(818, 54, 324, 612)
	var inside: bool = true
	for c: Control in [screen.title_chip, screen.time_label, screen.penalty_label,
			screen.mistakes_label, screen.hints_label, screen.pad, screen.hint_button, screen.undo_button]:
		if not col.encloses(c.get_global_rect()):
			inside = false
	t.check("hud: everything fits in the right column", inside)
	var title_r: Rect2 = screen.title_chip.get_global_rect()
	var back_r: Rect2 = screen.back_button.get_global_rect()
	var pause_r: Rect2 = screen.pause_button.get_global_rect()
	t.check("hud: Back, the title and Pause share the top row (Back left of the board, Pause right of the column)",
		back_r.position.y == title_r.position.y and pause_r.position.y == title_r.position.y
		and absf(back_r.get_center().y - title_r.get_center().y) <= 1.0
		and pause_r.position.x >= col.end.x and back_r.end.x <= screen.board.get_global_rect().position.x
		and back_r.size.x == back_r.size.y and pause_r.size.x == pause_r.size.y,
		"back %s title %s pause %s" % [back_r, title_r, pause_r])
	var pad_bottom: float = screen.pad.get_global_rect().end.y
	t.check("hud: HUD sits above the pad, actions below", screen.hints_label.get_global_rect().end.y
		<= screen.pad.get_global_rect().position.y and screen.hint_button.get_global_rect().position.y >= pad_bottom)
	await _free(t, screen)


func _test_clock(t: TestRunner) -> void:
	# The first interval after bind isn't charged: the board wasn't on screen.
	var screen: GameScreen = GameScene.instantiate()
	t.root.add_child(screen)
	screen.set_process(false)
	ft = FakeTime.new()
	screen.time_source = ft.now
	screen.bind(U.fixed_game())
	var s: GameState = screen.state
	_play(screen, 5.0)
	t.check("clock: the interval before the first frame isn't charged", s.elapsed == 0.0)
	for _i in 3:
		_play(screen, 0.5)
	t.check("clock: wall time between frames counts", is_equal_approx(s.elapsed, 1.5)
		and screen.clock.is_running() and screen.time_label.text == "00:01")
	_play(screen, 25.0)
	t.check("clock: a 25 s stall with the board showing is charged in full", is_equal_approx(s.elapsed, 26.5))
	_play(screen, 4000.0)
	t.check("clock: a gap over a minute is charged the 60 s cap", is_equal_approx(s.elapsed, 86.5))
	screen.visible = false
	_play(screen, 5.0)
	t.check("clock: hidden screen doesn't count", is_equal_approx(s.elapsed, 86.5) and not screen.clock.is_running())
	ft.advance(3.0)
	screen.visible = true
	_play(screen, 1.0)
	t.check("clock: visible again counts from when it was shown", is_equal_approx(s.elapsed, 87.5))
	# Real _process feeds tick() too.
	screen.set_process(true)
	ft.advance(2.0)
	await t.process_frame  # resumes before this frame's _process
	await t.process_frame
	screen.set_process(false)
	t.check("clock: _process advances the clock", is_equal_approx(s.elapsed, 89.5))
	await _free(t, screen)


## A stall with the board showing is charged to the running state even when
## the pause (focus-out, P, completion) is handled before the next frame.
func _test_stall_charged(t: TestRunner) -> void:
	var screen: GameScreen = await _spawn(t)
	var s: GameState = screen.state
	ft.advance(8.0)  # stall: no frame
	t.root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	t.check("stall: focus-out after a stall charges the stall first", s.paused and is_equal_approx(s.elapsed, 8.0))
	_play(screen, 100.0)
	t.check("stall: nothing while paused", is_equal_approx(s.elapsed, 8.0))
	ft.advance(50.0)
	U.tap_key(KEY_P)
	t.check("stall: resume charges nothing for the paused time", not s.paused and is_equal_approx(s.elapsed, 8.0))
	ft.advance(3.0)
	U.tap_key(KEY_P)
	t.check("stall: P after 3 s charges the 3 s", is_equal_approx(s.elapsed, 11.0))
	U.tap_key(KEY_P)
	_fill_except(s, _last_open(s))
	var last: int = _last_open(s)
	_click_cell(t, screen, last)
	ft.advance(4.0)
	U.tap_key((KEY_0 + s.puzzle.solution[last]) as Key)
	t.check("stall: the completing move charges time up to it", s.is_complete() and is_equal_approx(s.elapsed, 15.0))
	_play(screen, 10.0)
	t.check("stall: nothing after completion", is_equal_approx(s.elapsed, 15.0))
	await _free(t, screen)


func _test_pause_keys(t: TestRunner) -> void:
	var screen: GameScreen = await _spawn(t)
	var s: GameState = screen.state
	U.tap_key(KEY_P)
	t.check("pause key: P pauses, the button shows Play", s.paused and screen.pause_overlay.visible
		and screen.pause_button.icon_kind == IconButton.Icon.PLAY and screen.pause_button.tooltip_text == "Resume")
	U.send_key(KEY_P, true, true)
	U.send_key(KEY_P, false)
	t.check("pause key: held P (echo) doesn't toggle", s.paused)
	U.tap_key(KEY_P)
	t.check("pause key: P resumes", not s.paused and not screen.pause_overlay.visible
		and screen.pause_button.icon_kind == IconButton.Icon.PAUSE)
	U.tap_key(KEY_SPACE)
	t.check("pause key: Space pauses", s.paused)
	U.tap_key(KEY_SPACE)
	t.check("pause key: Space resumes", not s.paused)
	U.click_control(t, screen.pause_button)
	t.check("pause button: pauses", s.paused and screen.pause_overlay.visible)
	U.click_control(t, screen.pause_button)
	t.check("pause button: Resume in the HUD resumes", not s.paused)
	U.click_control(t, screen.pause_button)
	U.click_control(t, screen.pause_overlay.resume_button)
	t.check("pause overlay: Resume button resumes", not s.paused and not screen.pause_overlay.visible)
	await _free(t, screen)


func _test_pause_hides_board(t: TestRunner) -> void:
	var screen: GameScreen = await _spawn(t)
	var s: GameState = screen.state
	s.click_cell(2)
	s.press_digit(4)
	s.click_cell(3)
	await t.process_frame
	t.check("hide: board draws digits while playing", screen.board.digits_drawn == 30 + 1,
		str(screen.board.digits_drawn))
	U.tap_key(KEY_P)
	await t.process_frame
	t.check("hide: paused board draws no digits", screen.board.digits_drawn == 0)
	var overlay: PauseOverlay = screen.pause_overlay
	t.check("hide: overlay visible and covering the whole board", overlay.is_visible_in_tree()
		and overlay.get_global_rect().encloses(screen.board.get_global_rect()))
	t.check("hide: overlay drawn above the board", overlay.get_index() > screen.board.get_index()
		and overlay.get_parent() == screen.board.get_parent())
	var counts_hidden: bool = true
	var looks_hidden: bool = true
	for d in range(1, 10):
		if screen.pad.count_text(d) != "":
			counts_hidden = false
		if screen.pad.is_active(d) or screen.pad.is_done(d) or not screen.pad.looks_disabled(d):
			looks_hidden = false
	t.check("hide: pad counts blanked", counts_hidden)
	t.check("hide: no pressed or done pad buttons, all disabled and looking it", looks_hidden)
	t.check("hide: Hint / Erase / Undo disabled", screen.hint_button.disabled and screen.erase_button.disabled
		and screen.undo_button.disabled and not screen.pause_button.disabled)
	var p: Palette = UiTheme.palette
	t.check("hide: selection and highlight state kept for after resume", s.selected == 3 and s.highlight == 4)
	U.tap_key(KEY_P)
	await t.process_frame
	t.check("hide: resumed board draws again, pad counts back", screen.board.digits_drawn == 31
		and screen.pad.count_text(4) == str(s.remaining(4)) and screen.board.cell_fill(3) == p.tint_selected)
	await _free(t, screen)


func _test_paused_input(t: TestRunner) -> void:
	var screen: GameScreen = await _spawn(t)
	var s: GameState = screen.state
	var rec := Recorder.new(screen)
	s.click_cell(2)
	s.press_digit(4)
	s.click_cell(2)
	U.tap_key(KEY_P)
	var centre: Vector2 = screen.board.get_global_rect().get_center()
	var resume: Rect2 = screen.pause_overlay.resume_button.get_global_rect()
	t.check("paused: Resume button laid out in the board's middle at once (same frame)",
		absf(resume.get_center().x - centre.x) < 1.0 and absf(resume.get_center().y - centre.y) < 80.0, str(resume))
	var snap: String = JSON.stringify(s.to_dict())
	for k: Key in [KEY_5, KEY_KP_6, KEY_UP, KEY_W, KEY_DELETE, KEY_BACKSPACE, KEY_0, KEY_H, KEY_ESCAPE]:
		U.tap_key(k)
	U.tap_ctrl_key(KEY_Z)
	t.check("paused: digits, arrows, erase, H, Ctrl+Z do nothing", JSON.stringify(s.to_dict()) == snap
		and s.selected == 2 and s.highlight == 4 and s.paused)
	t.check("paused: Esc neither resumes nor goes back", s.paused and not rec.order.has("back"))
	_click_cell(t, screen, 3)
	_click_cell(t, screen, 0)
	U.click_control(t, screen.pad.buttons[6])
	U.click_control(t, screen.hint_button)
	U.click_control(t, screen.undo_button)
	U.click(t, Vector2(40, 360))  # background
	t.check("paused: board, pad, action and background clicks do nothing", JSON.stringify(s.to_dict()) == snap
		and s.selected == 2 and s.highlight == 4 and s.paused)
	_play(screen, 1.0)
	t.check("paused: the clock doesn't run", s.elapsed == 0.0 and not screen.clock.is_running())
	U.tap_key(KEY_SPACE)
	_play(screen, 1.0)
	t.check("paused: resumed clock runs", is_equal_approx(s.elapsed, 1.0))
	await _free(t, screen)


func _test_focus_loss(t: TestRunner) -> void:
	var screen: GameScreen = await _spawn(t)
	var s: GameState = screen.state
	_play(screen, 1.0)
	# The way the engine delivers it: propagated from the root to every node.
	t.root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	t.check("focus: application focus-out pauses", s.paused and screen.pause_overlay.visible)
	_play(screen, 1.0)
	t.check("focus: no time while unfocused", is_equal_approx(s.elapsed, 1.0))
	t.root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	t.check("focus: regaining focus stays paused (player resumes)", s.paused)
	U.tap_key(KEY_P)

	# Backup poll: pauses on the focused -> unfocused edge only.
	var active: Array[bool] = [true]
	screen.window_active = func() -> bool: return active[0]
	_play(screen, 1.0)
	t.check("focus poll: focused window counts", not s.paused and is_equal_approx(s.elapsed, 2.0))
	active[0] = false
	_play(screen, 1.0)
	t.check("focus poll: focus lost -> paused (the frame before it is still charged)", s.paused
		and is_equal_approx(s.elapsed, 3.0))
	U.tap_key(KEY_P)
	_play(screen, 1.0)
	_play(screen, 1.0)
	t.check("focus poll: resuming while still unfocused isn't undone (edge, not level)", not s.paused
		and is_equal_approx(s.elapsed, 5.0))
	active[0] = true
	_play(screen, 0.5)
	active[0] = false
	_play(screen, 0.5)
	t.check("focus poll: a new focus loss pauses again", s.paused)
	U.tap_key(KEY_P)

	# A hidden screen ignores focus loss (another screen is showing).
	screen.visible = false
	t.root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	t.check("focus: hidden screen isn't paused by focus-out", not s.paused)
	U.tap_key(KEY_P)
	t.check("keys: hidden screen ignores keys", not s.paused)
	screen.visible = true
	await _free(t, screen)

	# A window that never had focus (e.g. headless) is not auto-paused.
	var fresh: GameScreen = await _spawn(t)
	fresh.window_active = func() -> bool: return false
	_play(fresh, 0.5)
	t.check("focus poll: never-focused window isn't paused, time still counts", not fresh.state.paused
		and is_equal_approx(fresh.state.elapsed, 0.5))
	await _free(t, fresh)


func _test_hint_input(t: TestRunner) -> void:
	var screen: GameScreen = await _spawn(t)
	var s: GameState = screen.state
	_click_cell(t, screen, 2)
	U.tap_key(KEY_H)
	var p: Palette = UiTheme.palette
	t.check("hint key: H fills the selected cell", s.is_hinted(2) and s.entries[2] == 4 and s.hints() == 1)
	t.check("hint key: hinted digit drawn in the hint colour", screen.board.digit_color(2) == p.digit_hint)
	t.check("hint key: deselects and highlights the digit, pad agrees", s.selected == -1 and s.highlight == 4
		and screen.pad.is_active(4) and screen.board.cell_fill(2) == p.tint_highlight)
	t.check("hint key: HUD shows it", screen.hints_label.text == "Hints: 1" and screen.penalty_label.text == "+1:00")
	U.send_key(KEY_H, true, true)
	U.send_key(KEY_H, false)
	t.check("hint key: held H (echo) doesn't hint again", s.hints() == 1)
	var expected: int = s.hint_target()
	U.click_control(t, screen.hint_button)
	t.check("hint button: hints the fallback cell", s.hints() == 2 and s.is_hinted(expected))
	t.check("hint button: undo can't cross a hint", screen.undo_button.disabled)
	# The hint highlighted its digit; clicking the (locked) cell toggles it off.
	_click_cell(t, screen, expected)
	t.check("hint: clicking a hinted cell toggles its digit, no selection", s.selected == -1 and s.highlight == 0)
	await _free(t, screen)


func _test_save_hook(t: TestRunner) -> void:
	var screen: GameScreen = await _spawn(t)
	var s: GameState = screen.state
	var rec := Recorder.new(screen)
	_click_cell(t, screen, 2)
	U.tap_key(KEY_9)  # fills cell 2 (wrongly)
	t.check("save: a selection doesn't save, a move does", rec.saves() == 1)
	U.tap_key(KEY_3)
	t.check("save: a highlight toggle doesn't save", rec.saves() == 1)
	_click_cell(t, screen, 2)
	U.tap_key(KEY_DELETE)
	U.tap_ctrl_key(KEY_Z)
	U.tap_key(KEY_H)
	t.check("save: erase, undo and hint each save", rec.saves() == 4)
	ft.advance(3.0)
	U.tap_key(KEY_P)
	t.check("save: pausing saves, with the time up to the pause", rec.saves() == 5
		and is_equal_approx(rec.saved_elapsed[4], 3.0))
	U.tap_key(KEY_P)
	t.check("save: resuming doesn't", rec.saves() == 5)
	ft.advance(2.0)
	_click_cell(t, screen, 3)
	U.tap_key((KEY_0 + U.wrong_digit(s, 3)) as Key)
	t.check("save: a move saves the time up to the move", rec.saves() == 6 and is_equal_approx(rec.saved_elapsed[5], 5.0))
	_play(screen, 0.5)
	t.check("save: no checkpoint before 6 s", rec.saves() == 6)
	_play(screen, 0.6)
	t.check("save: checkpoint when the time crosses 6 s (every 2 s)", rec.saves() == 7
		and is_equal_approx(s.elapsed, 6.1))
	_play(screen, 1.8)
	t.check("save: none until 8 s", rec.saves() == 7)
	_play(screen, 0.2)
	t.check("save: checkpoint at 8 s", rec.saves() == 8)
	t.root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	t.check("save: window close request saves", rec.saves() == 9)
	rec.order.clear()
	U.tap_key(KEY_ESCAPE)
	t.check("save: Esc pauses (which saves) and asks to confirm", rec.order == ["save"] and s.paused
		and screen.confirm.is_open(), str(rec.order))
	U.tap_key(KEY_RIGHT)
	U.tap_key(KEY_ENTER)
	t.check("save: Leave saves, then asks to go back", rec.order == ["save", "save", "back"], str(rec.order))
	s.set_paused(true)
	rec.order.clear()
	s.set_paused(false)
	_fill_except(s, _last_open(s))
	rec.order.clear()
	s.click_cell(_last_open(s))
	s.press_digit(s.puzzle.solution[_last_open(s)])
	t.check("save: the completing move saves (after completion)", s.is_complete() and rec.order == ["save"])
	await _free(t, screen)


## bind(..., start_paused = true): paused before the first draw, no save.
func _test_start_paused(t: TestRunner) -> void:
	var screen: GameScreen = GameScene.instantiate()
	t.root.add_child(screen)
	screen.set_process(false)
	var rec := Recorder.new(screen)
	var g: GameState = U.fixed_game()
	g.click_cell(2)
	g.press_digit(4)
	screen.bind(g, GameScreen.Mode.PLAY, true)
	await t.process_frame
	t.check("start paused: game paused, overlay up, nothing drawn", g.paused and screen.pause_overlay.visible
		and screen.board.digits_drawn == 0 and screen.pad.count_text(1) == "")
	t.check("start paused: no save requested", rec.saves() == 0)
	U.tap_key(KEY_P)
	t.check("start paused: P resumes", not g.paused and rec.saves() == 0)
	await _free(t, screen)


## REVIEW: the read-only view of a solved game.
func _test_review(t: TestRunner) -> void:
	var g: GameState = _solved_game()
	var screen: GameScreen = await _spawn(t, g, GameScreen.Mode.REVIEW)
	var rec := Recorder.new(screen)
	t.check("review: no Solved panel, no celebration", not screen.solved_panel.visible and not screen.is_celebrating())
	t.check("review: HUD shows Solved and the final time", screen.review_label.visible
		and screen.review_label.text == "Solved  ·  " + TimeFormat.format_time(g.score_seconds())
		and not screen.time_row.visible and not screen.actions.visible and not screen.pause_button.visible)
	t.check("review: mistakes and hints still shown", screen.mistakes_label.text == "Mistakes: 1"
		and screen.hints_label.text == "Hints: 1")
	_click_cell(t, screen, 0)  # given 5
	t.check("review: clicking a cell toggles its digit", g.highlight == 5 and g.selected == -1)
	U.click_control(t, screen.pad.buttons[2])
	t.check("review: pad toggles the highlight", g.highlight == 3)
	U.tap_key(KEY_7)
	t.check("review: digit keys toggle the highlight", g.highlight == 7)
	var snap: String = JSON.stringify(g.to_dict())
	for k: Key in [KEY_P, KEY_SPACE, KEY_H, KEY_UP, KEY_DELETE, KEY_0]:
		U.tap_key(k)
	U.tap_ctrl_key(KEY_Z)
	t.check("review: no other intents", JSON.stringify(g.to_dict()) == snap and not g.paused
		and g.selected == -1 and g.highlight == 7)
	var before: float = g.elapsed
	_play(screen, 30.0)
	t.root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	t.root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	t.check("review: no clock, no pause, no saves", g.elapsed == before and not g.paused and rec.saves() == 0)
	U.tap_key(KEY_ESCAPE)
	t.check("review: Esc goes back without saving, never continues", rec.order == ["back"], str(rec.order))
	screen.finish_celebration()
	t.check("review: finishing a celebration still shows no panel", not screen.solved_panel.visible)
	await _free(t, screen)


func _test_completion(t: TestRunner) -> void:
	var game: GameState = U.fixed_game()
	game.click_cell(2)
	game.press_digit(U.wrong_digit(game, 2))
	game.hint()
	game.add_elapsed(200.4)
	var screen: GameScreen = await _spawn(t, game)
	var s: GameState = screen.state
	var rec := Recorder.new(screen)
	var last: int = _last_open(s)
	_fill_except(s, last)
	_play(screen, 1.0)
	_click_cell(t, screen, last)
	U.tap_key((KEY_0 + s.puzzle.solution[last]) as Key)
	t.check("complete: solved by a real key press", s.is_complete())
	t.check("complete: highlight cleared, no pressed pad key", s.highlight == 0 and not screen.pad.is_active(
		s.puzzle.solution[last]))
	var before: float = s.elapsed
	_play(screen, 1.0)
	t.check("complete: no time after completion", s.elapsed == before and not screen.clock.is_running())
	t.check("complete: Pause, Hint, Erase, Undo disabled", screen.pause_button.disabled
		and screen.hint_button.disabled and screen.erase_button.disabled and screen.undo_button.disabled)
	U.tap_key(KEY_P)
	t.check("complete: P can't pause a solved game", not s.paused and not screen.pause_overlay.visible)
	t.check("complete: celebration starts, panel waits", screen.is_celebrating() and not screen.solved_panel.visible)

	# Step the wave directly (the tween drives the same property).
	var b: BoardView = screen.board
	b.celebration = 0.4
	var tinted: int = 0
	var plain: int = 0
	var blended: bool = true
	for i in 81:
		if b.wave_strength(i) > 0.0:
			tinted += 1
			if b.cell_fill(i) == b.base_fill(i):
				blended = false
		else:
			plain += 1
			if b.cell_fill(i) != b.base_fill(i):
				blended = false
	t.check("complete: mid-wave some cells tinted, some not", tinted > 0 and plain > 0, "tinted %d" % tinted)
	t.check("complete: the wave tints exactly the cells it covers", blended)
	t.check("complete: wave starts top-left, ends bottom-right", _strength_at(b, 0.05, 0) > 0.0
		and _strength_at(b, 0.05, 80) == 0.0 and _strength_at(b, 0.95, 80) > 0.0 and _strength_at(b, 0.95, 0) == 0.0)
	b.celebration = 0.4

	# Smoke check: the real tween finishes by itself and shows the panel.
	var waited: int = 0
	while screen.is_celebrating() and waited < 600:
		await t.process_frame
		waited += 1
	t.check("complete: celebration ends by itself", not screen.is_celebrating()
		and b.celebration == BoardView.NO_CELEBRATION)
	await t.process_frame
	var panel: SolvedPanel = screen.solved_panel
	t.check("complete: Solved panel shown over the board", panel.visible
		and screen.board.get_global_rect().encloses(panel.get_global_rect()))
	var bd: ResultBreakdown = panel.breakdown
	var score: int = s.score_seconds()
	t.check("complete: panel breakdown", bd.time_value.text == TimeFormat.format_time(s.elapsed_seconds())
		and bd.mistakes_name.text == "Mistakes  1 × 30 s" and bd.mistakes_value.text == "+0:30"
		and bd.hints_name.text == "Hints  1 × 60 s" and bd.hints_value.text == "+1:00"
		and bd.total_value.text == TimeFormat.format_time(score), bd.total_value.text)
	t.check("complete: total = elapsed + 30 x mistakes + 60 x hints", score == s.elapsed_seconds() + 30 + 60
		and bd.time_value.text == "03:21")
	U.click_control(t, panel.continue_button)
	t.check("complete: Continue hides the panel and asks to continue", not panel.visible
		and rec.order.count("continue") == 1)
	await _free(t, screen)


func _strength_at(b: BoardView, progress: float, cell: int) -> float:
	b.celebration = progress
	return b.wave_strength(cell)


func _test_hint_completes(t: TestRunner) -> void:
	var screen: GameScreen = await _spawn(t)
	var s: GameState = screen.state
	_fill_except(s, _last_open(s))
	U.tap_key(KEY_H)
	t.check("hint completes: H on the last cell completes the puzzle", s.is_complete() and s.hints() == 1
		and screen.is_celebrating() and not screen.clock.is_running())
	screen.finish_celebration()
	t.check("hint completes: Solved panel counts the hint", screen.solved_panel.visible
		and screen.solved_panel.breakdown.hints_value.text == "+1:00")
	await _free(t, screen)


## Binding a game that is already complete shows the panel at once, with no
## celebration and no clock.
func _test_rebind_complete(t: TestRunner) -> void:
	var done: GameState = U.fixed_game()
	_fill_except(done, -1)
	var screen: GameScreen = await _spawn(t, done)
	t.check("rebind: complete game shows the Solved panel, no wave", screen.solved_panel.visible
		and not screen.is_celebrating() and not screen.clock.is_running())
	var fresh: GameState = U.fixed_game()
	screen.bind(fresh)
	screen.tick()
	t.check("rebind: a fresh game hides the panel and gets a new clock", not screen.solved_panel.visible
		and screen.clock.is_running())
	_fill_except(fresh, -1)
	t.check("rebind: its completion celebrates", screen.is_celebrating())
	screen.bind(U.fixed_game())
	t.check("rebind: rebinding mid-wave ends the wave", not screen.is_celebrating()
		and screen.board.celebration == BoardView.NO_CELEBRATION and not screen.solved_panel.visible)
	screen.bind(null)
	var pad_off: bool = true
	for b in screen.pad.buttons:
		if not b.disabled:
			pad_off = false
	t.check("rebind: null game clears the HUD and disables every button", screen.time_label.text == ""
		and screen.pause_button.disabled and screen.hint_button.disabled and not screen.pause_overlay.visible
		and pad_off)
	screen.tick()
	await _free(t, screen)


## bind() before the screen is ready is applied in _ready.
func _test_bind_before_ready(t: TestRunner) -> void:
	var screen: GameScreen = GameScene.instantiate()
	var g: GameState = U.fixed_game()
	screen.bind(g)
	t.root.add_child(screen)
	screen.set_process(false)
	t.check("early bind: applied on _ready", screen.state == g and screen.board.state == g and screen.pad.state == g
		and screen.time_label.text == "00:00" and screen.title_label.text.begins_with("Medium"))
	await _free(t, screen)


## Back while timing: pause first, then the in-scene confirmation.
func _test_back_confirm(t: TestRunner) -> void:
	var screen: GameScreen = await _spawn(t)
	var s: GameState = screen.state
	var rec := Recorder.new(screen)
	t.check("back: Back button never takes focus, enabled", screen.back_button.focus_mode == Control.FOCUS_NONE
		and not screen.back_button.disabled)
	_play(screen, 1.5)
	U.click_control(t, screen.back_button)
	t.check("back: paused (board hidden, saved) before the dialog shows", s.paused and screen.pause_overlay.visible
		and screen.confirm.is_open() and rec.order == ["save"] and is_equal_approx(rec.saved_elapsed[0], 1.5))
	t.check("back: Stay is selected by default", screen.confirm.selected == 0
		and screen.confirm.cancel_button.text == "Stay" and screen.confirm.confirm_button.text == "Leave")
	var panel: Rect2 = screen.confirm.get_global_rect()
	t.check("back: the dialog covers the whole screen, drawn last", panel.encloses(screen.get_global_rect())
		and screen.confirm.get_index() == screen.get_child_count() - 1, "%s %s %d/%d" % [panel, screen.get_global_rect(), screen.confirm.get_index(), screen.get_child_count()])
	U.click_control(t, screen.pad.buttons[0])
	U.click_control(t, screen.pause_button)
	t.check("back: clicks behind the dialog do nothing", s.paused and screen.confirm.is_open() and s.highlight == 0, "%s %s %d" % [s.paused, screen.confirm.is_open(), s.highlight])
	U.tap_key(KEY_ENTER)
	t.check("back: Enter takes the default (Stay), which resumes", not s.paused and not screen.confirm.is_open()
		and not rec.order.has("back"))
	# Back while already paused: Stay keeps it paused.
	U.tap_key(KEY_P)
	U.click_control(t, screen.back_button)
	U.click_control(t, screen.confirm.cancel_button)
	t.check("back: Stay after a manual pause stays paused", s.paused and not screen.confirm.is_open(), "%s %s" % [s.paused, screen.confirm.is_open()])
	U.tap_key(KEY_ESCAPE)
	t.check("back: Esc while paused still does nothing", s.paused and not screen.confirm.is_open())
	U.click_control(t, screen.back_button)
	U.tap_key(KEY_TAB)
	U.tap_key(KEY_SPACE)
	t.check("back: Tab + Space chooses Leave (save, then back)", rec.order.slice(-2) == ["save", "back"]
		and not screen.confirm.is_open(), str(rec.order))
	# Rebinding closes an open dialog.
	screen.request_back()
	screen.bind(U.fixed_game())
	t.check("back: rebinding closes the dialog", not screen.confirm.is_open())
	screen.bind(null)
	t.check("back: no game -> Back disabled", screen.back_button.disabled)
	await _free(t, screen)

	var g: GameState = _solved_game()
	var review: GameScreen = await _spawn(t, g, GameScreen.Mode.REVIEW)
	var rrec := Recorder.new(review)
	U.click_control(t, review.back_button)
	t.check("back: review leaves at once, no dialog, no save", rrec.order == ["back"] and not review.confirm.is_open())
	await _free(t, review)


## Every palette colour is set, and the pause cover is fully opaque.
func _test_palette(t: TestRunner) -> void:
	var p: Palette = Palette.light()
	var unset: Array[String] = []
	for prop: Dictionary in p.get_property_list():
		if prop["type"] == TYPE_COLOR and prop["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			if p.get(prop["name"]) == Color():
				unset.append(prop["name"])
	t.check("palette: every colour of light() is set", unset.is_empty(), str(unset))
	t.check("palette: pause cover is opaque", p.pause_bg.a == 1.0)
