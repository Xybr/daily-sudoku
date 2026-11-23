class_name GameScreen
extends Control
## The game screen: board on the left, HUD, number pad and Erase / Undo on the
## right. Routes mouse and keyboard input (PLAN.md "Controls") to GameState
## intents and keeps the HUD in step with the state. Holds no rules itself.
##
## Input routing: every button here has focus_mode NONE, so no control ever
## holds keyboard focus on this screen; keys therefore always reach
## _unhandled_input, and Space / Enter / arrows can never re-trigger a button
## that was just clicked. Clicks that land on the screen background (not the
## board, pad or buttons) deselect.
##
## Layout (1280x720): board 612 px square at x 138; right column (a
## VBoxContainer) at x 818, 324 px wide: the HUD box (expands; Stage 3 adds
## time, penalties and hints there), the pad, and the Actions row (Stage 3
## adds Pause / Hint next to Erase / Undo).

## Esc with nothing selected. Stage 4 connects this to "back to title".
signal back_requested

var state: GameState

@onready var background: ColorRect = %Background
@onready var board: BoardView = %Board
@onready var pad: NumberPad = %Pad
@onready var erase_button: Button = %EraseButton
@onready var undo_button: Button = %UndoButton
@onready var title_label: Label = %TitleLabel
@onready var mistakes_label: Label = %MistakesLabel
@onready var status_label: Label = %StatusLabel


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	for b: Button in [erase_button, undo_button]:
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size.y = UiTheme.ACTION_BUTTON_HEIGHT
		b.add_theme_font_size_override(&"font_size", UiTheme.ACTION_FONT_SIZE)
	title_label.add_theme_font_size_override(&"font_size", UiTheme.TITLE_FONT_SIZE)
	mistakes_label.add_theme_font_size_override(&"font_size", UiTheme.HUD_FONT_SIZE)
	status_label.add_theme_font_size_override(&"font_size", UiTheme.STATUS_FONT_SIZE)
	status_label.visible = false
	board.cell_clicked.connect(_on_cell_clicked)
	pad.digit_pressed.connect(_on_digit_pressed)
	erase_button.pressed.connect(_on_erase_pressed)
	undo_button.pressed.connect(_on_undo_pressed)
	UiTheme.notifier.palette_changed.connect(_apply_theme)
	_apply_theme()


## Colours from the active palette (on _ready and on every palette change).
func _apply_theme() -> void:
	var p: Palette = UiTheme.palette
	background.color = p.background
	for b: Button in [erase_button, undo_button]:
		UiTheme.style_button(b)
	title_label.add_theme_color_override(&"font_color", p.text)
	mistakes_label.add_theme_color_override(&"font_color", p.text_muted)
	status_label.add_theme_color_override(&"font_color", p.solved)


## Play `game` (null clears the screen). May be called again with another
## game: the previous one is disconnected first.
func bind(game: GameState) -> void:
	if state != null:
		if state.changed.is_connected(_refresh_hud):
			state.changed.disconnect(_refresh_hud)
		if state.completed.is_connected(_on_completed):
			state.completed.disconnect(_on_completed)
	state = game
	board.bind(game)
	pad.bind(game)
	status_label.visible = false
	if game == null:
		title_label.text = ""
		mistakes_label.text = ""
		erase_button.disabled = true
		undo_button.disabled = true
		return
	game.changed.connect(_refresh_hud)
	game.completed.connect(_on_completed)
	var p: Puzzle = game.puzzle
	var grade: int = p.grade if Daily.is_valid_difficulty(p.grade) else p.difficulty
	title_label.text = Daily.display_name(grade) + ("" if p.date == "" else "  ·  " + p.date)
	_refresh_hud()
	if game.is_complete():
		_on_completed()


func _on_cell_clicked(cell: int) -> void:
	if state != null:
		state.click_cell(cell)


func _on_digit_pressed(d: int) -> void:
	if state != null:
		state.press_digit(d)


func _on_erase_pressed() -> void:
	if state != null:
		state.erase()


func _on_undo_pressed() -> void:
	if state != null:
		state.undo()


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
	if key == null or not key.pressed or state == null:
		return
	if handle_key(key):
		get_viewport().set_input_as_handled()


## Apply one key press to the state. Returns true if the key is a game key.
## Digits and erase use the logical keycode (what the key types), falling back
## to the physical top-row key when the logical one isn't a game key (AZERTY,
## where the top row types symbols). WASD uses the physical position so it
## works on any layout; Ctrl+Z uses the logical Z. Arrows, WASD and Ctrl+Z
## repeat when held; digits, erase and Esc don't.
## Numpad with NumLock off sends navigation keys (KEY_HOME, KEY_END, ...) on
## most platforms, not KEY_KP_*; those are not game keys.
func handle_key(key: InputEventKey) -> bool:
	var code: Key = key.keycode
	var command: bool = key.ctrl_pressed or key.meta_pressed
	if command:
		if code == KEY_Z and not key.shift_pressed and not key.alt_pressed:
			state.undo()
			return true
		return false
	if key.alt_pressed:
		return false
	var dir: Vector2i = _direction(key)
	if dir != Vector2i.ZERO:
		state.move_selection(dir.y, dir.x)
		return true
	if key.echo:
		return false
	var digit: int = _digit(code)
	if digit < 0:
		digit = _digit(key.physical_keycode)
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
			back_requested.emit()
		return true
	return false


## 0-9 for a top-row or numpad digit key, else -1.
static func _digit(code: Key) -> int:
	if code >= KEY_0 and code <= KEY_9:
		return code - KEY_0
	if code >= KEY_KP_0 and code <= KEY_KP_9:
		return code - KEY_KP_0
	return -1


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


func _refresh_hud() -> void:
	erase_button.disabled = not state.can_erase()
	undo_button.disabled = not state.can_undo()
	var text: String = "Mistakes: %d" % state.mistakes
	var penalty: int = state.penalty_seconds()
	if penalty > 0:
		text += "   (+%s)" % TimeFormat.format_time(penalty, true)
	mistakes_label.text = text


func _on_completed() -> void:
	status_label.text = "Solved!"
	status_label.visible = true
