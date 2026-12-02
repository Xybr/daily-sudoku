extends RefCounted
## Game screen input tests: a fresh scenes/game.tscn on the fixed test puzzle,
## driven by real InputEventMouseButton / InputEventKey events fed through
## Input.parse_input_event (every press paired with a release; see TestUtil).
## Checks the state the events produce, and that the views (pad looks and
## counts, HUD, board tints) stay in step with it.

const U := preload("res://tests/test_util.gd")
const GameScene: PackedScene = preload("res://scenes/game.tscn")


func run(t: TestRunner) -> void:
	await _test_mouse_selection(t)
	await _test_given_click(t)
	await _test_pad(t)
	await _test_keyboard_digits(t)
	await _test_keyboard_moves(t)
	await _test_escape(t)
	await _test_erase_undo(t)
	await _test_mistake_view(t)
	await _test_focus(t)
	await _test_layout_keys(t)
	await _test_rebind(t)
	await _test_theme_switch(t)
	await _test_completion(t)


# --- Helpers -----------------------------------------------------------------

## A fresh game screen on the fixed puzzle, in the tree, after one frame.
func _spawn(t: TestRunner) -> GameScreen:
	var screen: GameScreen = GameScene.instantiate()
	t.root.add_child(screen)
	screen.bind(U.fixed_game())
	await t.process_frame
	return screen


func _free(t: TestRunner, screen: GameScreen) -> void:
	screen.queue_free()
	await t.process_frame


func _click_cell(t: TestRunner, screen: GameScreen, cell: int) -> void:
	U.click(t, screen.board.global_position + screen.board.cell_rect(cell).get_center())


## Click `cell` unless it is already selected (a second click would deselect).
func _select(t: TestRunner, screen: GameScreen, cell: int) -> void:
	if screen.state.selected != cell:
		_click_cell(t, screen, cell)


func _click_pad(t: TestRunner, screen: GameScreen, d: int) -> void:
	U.click_control(t, screen.pad.buttons[d - 1])


## Pad looks and counts, button enabled states and the HUD agree with the
## state. (Board tints are checked cell by cell in the scenarios.)
func _check_sync(t: TestRunner, screen: GameScreen, label: String) -> void:
	var s: GameState = screen.state
	var ok: bool = true
	var detail: String = ""
	for d in range(1, 10):
		if screen.pad.is_active(d) != (s.highlight == d):
			ok = false
			detail = "pad %d active look" % d
		if screen.pad.count_text(d) != str(s.remaining(d)):
			ok = false
			detail = "pad %d count" % d
		if screen.pad.is_done(d) != (s.remaining(d) == 0) or screen.pad.looks_disabled(d):
			ok = false
			detail = "pad %d done check / enabled look" % d
	if screen.undo_button.disabled == s.can_undo() or screen.erase_button.disabled == s.can_erase():
		ok = false
		detail = "button enabled state"
	if screen.mistakes_label.text != "Mistakes: %d" % s.mistakes:
		ok = false
		detail = "mistakes label"
	if screen.hints_label.text != "Hints: %d" % s.hints():
		ok = false
		detail = "hints label"
	var pen: int = s.penalty_seconds()
	if screen.penalty_label.text != ("" if pen == 0 else "+" + TimeFormat.format_time(pen, true)):
		ok = false
		detail = "penalty label"
	if screen.time_label.text != TimeFormat.format_time(floori(s.elapsed)):
		ok = false
		detail = "time label"
	if screen.hint_button.disabled == s.can_hint() or screen.pause_button.disabled == s.can_pause():
		ok = false
		detail = "hint / pause enabled state"
	t.check("sync (%s): views match state" % label, ok, detail)


# --- Scenarios ---------------------------------------------------------------

func _test_mouse_selection(t: TestRunner) -> void:
	var screen: GameScreen = await _spawn(t)
	var s: GameState = screen.state
	_click_cell(t, screen, 2)
	t.check("mouse: click empty cell selects", s.selected == 2)
	_check_sync(t, screen, "selected")
	var p: Palette = UiTheme.palette
	var b: BoardView = screen.board
	t.check("tint: selected cell, its row / column / box, and an unrelated cell",
		b.cell_fill(2) == p.tint_selected and b.cell_fill(8) == p.tint_peer and b.cell_fill(74) == p.tint_peer
		and b.cell_fill(20) == p.tint_peer and b.cell_fill(40) == p.board_bg)
	_click_cell(t, screen, 78)  # r9c7, empty
	t.check("mouse: click another cell moves selection", s.selected == 78)
	_click_cell(t, screen, 78)
	t.check("mouse: click selected cell deselects", s.selected == GameState.NO_CELL)
	_click_cell(t, screen, 2)
	U.click(t, Vector2(40, 360))  # left margin
	t.check("mouse: click off board deselects", s.selected == GameState.NO_CELL)
	_click_cell(t, screen, 2)
	U.click(t, Vector2(1000, 160))  # HUD area of the right column
	t.check("mouse: click on HUD area deselects", s.selected == GameState.NO_CELL)
	_click_cell(t, screen, 2)
	var gap: Vector2 = screen.pad.buttons[0].get_global_rect().end + Vector2(UiTheme.PAD_GAP * 0.5, -10)
	U.click(t, gap)
	t.check("mouse: click in a pad gap keeps selection", s.selected == 2)
	var right_click := InputEventMouseButton.new()
	right_click.button_index = MOUSE_BUTTON_RIGHT
	right_click.position = U.window_pos(t, screen.board.global_position + screen.board.cell_rect(10).get_center())
	right_click.global_position = right_click.position
	for pressed: bool in [true, false]:
		right_click.pressed = pressed
		Input.parse_input_event(right_click.duplicate() as InputEvent)
		Input.flush_buffered_events()
	t.check("mouse: right click ignored", s.selected == 2)
	await _free(t, screen)


func _test_given_click(t: TestRunner) -> void:
	var screen: GameScreen = await _spawn(t)
	var s: GameState = screen.state
	_click_cell(t, screen, 2)
	_click_cell(t, screen, 0)  # given 5
	t.check("mouse: click given highlights its digit and deselects", s.highlight == 5 and s.selected == -1)
	_check_sync(t, screen, "given highlight")
	var p: Palette = UiTheme.palette
	t.check("tint: every 5 highlighted, other cells plain", screen.board.cell_fill(0) == p.tint_highlight
		and screen.board.cell_fill(14) == p.tint_highlight and screen.board.cell_fill(1) == p.board_bg
		and screen.board.cell_fill(2) == p.board_bg)
	_click_cell(t, screen, 0)
	t.check("mouse: click given again clears highlight", s.highlight == 0)
	_click_cell(t, screen, 0)
	_click_cell(t, screen, 1)  # given 3
	t.check("mouse: click other given switches highlight", s.highlight == 3)
	_check_sync(t, screen, "switched highlight")
	await _free(t, screen)


func _test_pad(t: TestRunner) -> void:
	var screen: GameScreen = await _spawn(t)
	var s: GameState = screen.state
	_click_pad(t, screen, 6)
	t.check("pad click: toggles highlight on", s.highlight == 6 and screen.pad.is_active(6))
	_click_pad(t, screen, 6)
	t.check("pad click: toggles highlight off", s.highlight == 0 and not screen.pad.is_active(6))
	_click_pad(t, screen, 6)
	_click_pad(t, screen, 2)
	t.check("pad click: switches highlight", s.highlight == 2 and screen.pad.is_active(2)
		and not screen.pad.is_active(6))
	var cell: int = U.empty_cell_for(s, 4)
	var before: int = s.remaining(4)
	_click_cell(t, screen, cell)
	_click_pad(t, screen, 4)
	t.check("pad click: fills selected cell, deselects, highlights",
		s.entries[cell] == 4 and s.selected == -1 and s.highlight == 4)
	t.check("pad click: count drops", s.remaining(4) == before - 1 and screen.pad.count_text(4) == str(before - 1))
	_check_sync(t, screen, "after pad fill")
	_click_pad(t, screen, 4)
	t.check("pad click: next press is a toggle", s.highlight == 0 and s.entries[cell] == 4)
	await _free(t, screen)


func _test_keyboard_digits(t: TestRunner) -> void:
	var screen: GameScreen = await _spawn(t)
	var s: GameState = screen.state
	U.tap_key(KEY_7)
	t.check("key: digit with no selection toggles highlight", s.highlight == 7)
	U.tap_key(KEY_KP_7)
	t.check("key: numpad digit toggles off", s.highlight == 0)
	U.tap_key(KEY_KP_3)
	t.check("key: numpad digit toggles on", s.highlight == 3)
	var cell: int = U.empty_cell_for(s, 6)
	_click_cell(t, screen, cell)
	U.tap_key(KEY_6)
	t.check("key: digit fills selected cell, deselects, highlights", s.entries[cell] == 6 and s.selected == -1
		and s.highlight == 6)
	var cell2: int = U.empty_cell_for(s, 9)
	_click_cell(t, screen, cell2)
	U.tap_key(KEY_KP_9)
	t.check("key: numpad digit fills", s.entries[cell2] == 9 and s.highlight == 9)
	_check_sync(t, screen, "keyboard fill")
	# An echo (key held) doesn't repeat a digit.
	U.send_key(KEY_9, true, true)
	U.send_key(KEY_9, false)
	t.check("key: digit echo ignored", s.highlight == 9)
	# Ctrl+digit isn't a game key.
	U.send_key(KEY_CTRL, true, false, true)
	U.send_key(KEY_5, true, false, true)
	U.send_key(KEY_5, false, false, true)
	U.send_key(KEY_CTRL, false)
	t.check("key: ctrl+digit ignored", s.highlight == 9)
	await _free(t, screen)


func _test_keyboard_moves(t: TestRunner) -> void:
	var screen: GameScreen = await _spawn(t)
	var s: GameState = screen.state
	U.tap_key(KEY_RIGHT)
	t.check("key: arrow with no selection selects r5c5", s.selected == 40)
	U.tap_key(KEY_UP)
	U.tap_key(KEY_LEFT)
	t.check("key: up / left", s.selected == 30)
	U.tap_key(KEY_DOWN)
	U.tap_key(KEY_RIGHT)
	t.check("key: down / right", s.selected == 40)
	U.tap_key(KEY_W)
	U.tap_key(KEY_A)
	t.check("key: W / A", s.selected == 30)
	U.tap_key(KEY_S)
	U.tap_key(KEY_D)
	t.check("key: S / D", s.selected == 40)
	for _i in 6:
		U.tap_key(KEY_UP)
		U.tap_key(KEY_LEFT)
	t.check("key: clamps at top-left", s.selected == 0)
	_check_sync(t, screen, "cursor on given")
	for _i in 10:
		U.tap_key(KEY_S)
		U.tap_key(KEY_D)
	t.check("key: clamps at bottom-right", s.selected == 80)
	U.send_key(KEY_LEFT, true)
	U.send_key(KEY_LEFT, true, true)
	U.send_key(KEY_LEFT, false)
	t.check("key: held arrow repeats", s.selected == 78)
	# Arrow then digit fills the cursor's cell.
	var cell: int = U.empty_cell_for(s, 8)
	_click_cell(t, screen, cell)
	U.tap_key(KEY_8)
	t.check("key: fill after mouse select", s.entries[cell] == 8 and s.selected == -1)
	U.tap_key(KEY_DOWN)
	t.check("key: arrow after a fill moves on from that cell", s.selected == cell + 9)
	U.tap_key(KEY_ESCAPE)
	U.tap_key(KEY_UP)
	t.check("key: arrow after Esc moves on from the last cell", s.selected == cell)
	await _free(t, screen)


func _test_escape(t: TestRunner) -> void:
	var screen: GameScreen = await _spawn(t)
	var s: GameState = screen.state
	var backs: Array[int] = [0]
	screen.back_requested.connect(func() -> void: backs[0] += 1)
	_click_cell(t, screen, 2)
	U.tap_key(KEY_ESCAPE)
	t.check("key: Esc deselects", s.selected == -1 and backs[0] == 0)
	U.tap_key(KEY_ESCAPE)
	t.check("key: Esc with nothing selected asks to confirm (pauses first)", backs[0] == 0
		and screen.confirm.is_open() and s.paused and s.selected == -1)
	U.tap_key(KEY_ESCAPE)
	t.check("key: Esc in the confirmation stays (and resumes)", backs[0] == 0 and not screen.confirm.is_open()
		and not s.paused)
	U.tap_key(KEY_ESCAPE)
	U.tap_key(KEY_RIGHT)
	U.tap_key(KEY_ENTER)
	t.check("key: Right + Enter in the confirmation leaves", backs[0] == 1 and not screen.confirm.is_open())
	await _free(t, screen)


func _test_erase_undo(t: TestRunner) -> void:
	var screen: GameScreen = await _spawn(t)
	var s: GameState = screen.state
	t.check("buttons: undo and erase start disabled", screen.undo_button.disabled and screen.erase_button.disabled)
	var cell: int = U.empty_cell_for(s, 4)
	_click_cell(t, screen, cell)
	U.tap_key(KEY_4)
	_click_cell(t, screen, cell)
	_check_sync(t, screen, "erasable")
	U.click_control(t, screen.erase_button)
	t.check("erase button: clears selected cell, keeps selection", s.entries[cell] == 0 and s.selected == cell)
	U.click_control(t, screen.undo_button)
	t.check("undo button: restores the erased digit", s.entries[cell] == 4)
	for erase_key: Key in [KEY_DELETE, KEY_BACKSPACE, KEY_0, KEY_KP_0]:
		_select(t, screen, cell)
		U.tap_key(erase_key)
		t.check("key: %s erases" % OS.get_keycode_string(erase_key), s.entries[cell] == 0)
		U.tap_ctrl_key(KEY_Z)
		t.check("key: Ctrl+Z after %s restores" % OS.get_keycode_string(erase_key), s.entries[cell] == 4)
	# Overwrite with a wrong digit, then undo: digit restored, penalty kept.
	_select(t, screen, cell)
	U.tap_key(KEY_9 if s.puzzle.solution[cell] != 9 else KEY_8)
	t.check("overwrite: wrong digit replaces correct one", s.is_wrong(cell) and s.mistakes == 1)
	U.tap_ctrl_key(KEY_Z)
	t.check("Ctrl+Z: undo after overwrite restores, keeps penalty", s.entries[cell] == 4 and s.mistakes == 1
		and s.penalty_seconds() == 30)
	_check_sync(t, screen, "after undo")
	U.tap_ctrl_key(KEY_Z)
	U.tap_ctrl_key(KEY_Z)
	t.check("Ctrl+Z: undo down to an empty stack", s.entries[cell] == 0 and not s.can_undo()
		and screen.undo_button.disabled)
	U.tap_key(KEY_Z)
	t.check("key: Z without Ctrl isn't undo", s.entries[cell] == 0)
	await _free(t, screen)


func _test_mistake_view(t: TestRunner) -> void:
	var screen: GameScreen = await _spawn(t)
	var s: GameState = screen.state
	var cell: int = 2
	var wrong: int = U.wrong_digit(s, cell)
	_click_cell(t, screen, cell)
	_click_pad(t, screen, wrong)
	var p: Palette = UiTheme.palette
	t.check("mistake: red digit, HUD count and penalty", screen.board.digit_color(cell) == p.digit_wrong
		and screen.mistakes_label.text == "Mistakes: 1" and screen.penalty_label.text == "+0:30")
	t.check("mistake: wrong entry shows on its digit's highlight",
		s.highlight == wrong and screen.board.cell_fill(cell) == p.tint_highlight)
	_check_sync(t, screen, "mistake")
	_click_pad(t, screen, wrong)  # highlight off
	t.check("mistake: pink cell without highlight", screen.board.cell_fill(cell) == p.tint_wrong)
	_click_cell(t, screen, 3)  # same row
	t.check("mistake: stays pink inside the selection's row", screen.board.cell_fill(cell) == p.tint_wrong
		and screen.board.cell_fill(3) == p.tint_selected)
	await _free(t, screen)


## After clicking a pad button, keys that would activate or move focus to a
## focused Button (Space, Enter, arrows) must not re-trigger it. (Space is the
## pause key, so it pauses instead.)
func _test_focus(t: TestRunner) -> void:
	var screen: GameScreen = await _spawn(t)
	var s: GameState = screen.state
	_click_pad(t, screen, 5)
	t.check("focus: pad click took no focus", t.root.gui_get_focus_owner() == null and s.highlight == 5)
	for k: Key in [KEY_ENTER, KEY_KP_ENTER, KEY_TAB]:
		U.tap_key(k)
	t.check("focus: Enter / Tab don't re-trigger the pad button", s.highlight == 5)
	U.tap_key(KEY_SPACE)
	t.check("focus: Space pauses rather than pressing the pad button", s.paused and s.highlight == 5)
	U.tap_key(KEY_SPACE)
	t.check("focus: Space again resumes", not s.paused and s.highlight == 5)
	U.tap_key(KEY_DOWN)
	t.check("focus: arrow moves the board cursor, not button focus", s.selected == 40 and s.highlight == 5
		and t.root.gui_get_focus_owner() == null)
	U.click_control(t, screen.undo_button)
	U.click_control(t, screen.pause_button)
	U.click_control(t, screen.pause_overlay.resume_button)
	U.tap_key(KEY_ENTER)
	t.check("focus: action, pause and resume buttons take no focus either",
		t.root.gui_get_focus_owner() == null and s.history.is_empty() and s.selected == 40 and not s.paused)
	await _free(t, screen)


func _test_completion(t: TestRunner) -> void:
	var screen: GameScreen = await _spawn(t)
	var s: GameState = screen.state
	var done: Array[int] = [0]
	s.completed.connect(func() -> void: done[0] += 1)
	for i in 81:
		if not s.is_locked(i):
			_click_cell(t, screen, i)
			var k: Key = (KEY_0 + s.puzzle.solution[i]) as Key
			U.tap_key(k)
	t.check("complete: solved by real input", s.is_complete() and done[0] == 1)
	t.check("complete: celebration plays, Solved panel waits for it", screen.is_celebrating()
		and not screen.solved_panel.visible)
	screen.finish_celebration()
	t.check("complete: Solved panel shown", screen.solved_panel.visible and not screen.is_celebrating())
	_check_sync(t, screen, "complete")
	var all_done: bool = true
	for d in range(1, 10):
		if not screen.pad.is_done(d) or screen.pad.looks_disabled(d) or screen.pad.buttons[d - 1].disabled:
			all_done = false
	t.check("complete: every pad button shows the done check and stays enabled (it toggles the highlight)", all_done)
	_click_cell(t, screen, 2)
	t.check("complete: board no longer selects", s.selected == -1)
	await _free(t, screen)


## Keys whose logical and physical codes differ (non-QWERTY layouts).
func _test_layout_keys(t: TestRunner) -> void:
	var screen: GameScreen = await _spawn(t)
	var s: GameState = screen.state
	# AZERTY top row: logical '&', physical 1.
	U.tap_key_codes(KEY_AMPERSAND, KEY_1)
	t.check("layout: top-row digit falls back to the physical key", s.highlight == 1)
	var cell: int = 40  # r5c5, empty, solution 5
	_click_cell(t, screen, cell)
	U.tap_key_codes(KEY_PARENLEFT, KEY_5)
	t.check("layout: physical digit fills", s.entries[cell] == 5)
	# Logical Z on the physical W key: Ctrl+it undoes, alone it moves up.
	U.send_key(KEY_CTRL, true, false, true)
	U.send_key_codes(KEY_Z, KEY_W, true, true)
	U.send_key_codes(KEY_Z, KEY_W, false, true)
	U.send_key(KEY_CTRL, false)
	t.check("layout: Ctrl + logical Z undoes", s.entries[cell] == 0)
	U.tap_key_codes(KEY_Z, KEY_W)
	t.check("layout: physical W alone moves up", s.selected == cell - 9 and s.entries[cell] == 0)
	await _free(t, screen)


## Binding another game (or null) drops the old game's connections.
func _test_rebind(t: TestRunner) -> void:
	var screen: GameScreen = await _spawn(t)
	var old: GameState = screen.state
	var fresh: GameState = U.fixed_game()
	screen.bind(fresh)
	t.check("rebind: old game has no listeners left", old.changed.get_connections().is_empty()
		and old.completed.get_connections().is_empty())
	t.check("rebind: new game has one board, pad and HUD listener each",
		fresh.changed.get_connections().size() == 3 and fresh.completed.get_connections().size() == 1)
	old.click_cell(2)
	old.press_digit(U.wrong_digit(old, 2))
	t.check("rebind: old game's moves don't reach the HUD", screen.mistakes_label.text == "Mistakes: 0"
		and screen.penalty_label.text == "")
	_click_cell(t, screen, 2)
	t.check("rebind: input goes to the new game", fresh.selected == 2 and old.selected == -1)
	screen.bind(fresh)
	t.check("rebind: same game twice doesn't double-connect", fresh.changed.get_connections().size() == 3)
	screen.bind(null)
	t.check("rebind: null unbinds everything", fresh.changed.get_connections().is_empty()
		and screen.board.state == null and screen.pad.state == null)
	U.tap_key(KEY_5)
	_click_cell(t, screen, 2)
	await t.process_frame
	t.check("rebind: input with no game is ignored", fresh.selected == 2 and fresh.highlight == 0)
	await _free(t, screen)


## Swapping the palette restyles the screen, board and pad at runtime.
func _test_theme_switch(t: TestRunner) -> void:
	var screen: GameScreen = await _spawn(t)
	var light: Palette = UiTheme.palette
	var other: Palette = Palette.light()
	other.background = Color("#101010")
	other.button_bg = Color("#202020")
	other.board_bg = Color("#303030")
	other.button_bg_active = Color("#404040")
	screen.state.toggle_highlight(3)
	UiTheme.set_palette(other)
	var normal := screen.pad.buttons[0].get_theme_stylebox(&"normal") as StyleBoxFlat
	var active := screen.pad.buttons[2].get_theme_stylebox(&"normal") as StyleBoxFlat
	var erase := screen.erase_button.get_theme_stylebox(&"normal") as StyleBoxFlat
	t.check("theme: background, pad and action buttons restyled", screen.background.color == other.background
		and normal.bg_color == other.button_bg and active.bg_color == other.button_bg_active
		and erase.bg_color == other.button_bg)
	t.check("theme: board reads the new palette", screen.board.cell_fill(40) == other.board_bg)
	UiTheme.set_palette(light)
	normal = screen.pad.buttons[0].get_theme_stylebox(&"normal") as StyleBoxFlat
	t.check("theme: restored", screen.background.color == light.background and normal.bg_color == light.button_bg)
	await _free(t, screen)
