class_name NumberPad
extends Control
## The 1-9 pad (3x3). Each button shows its digit and how many are still
## missing; the highlighted digit's button looks pressed, and a fully placed
## digit's button is dimmed but stays clickable. Reads the state only; clicks
## become digit_pressed intents. Buttons never take keyboard focus, so the
## game's keyboard shortcuts (Space, Enter, arrows) can't trigger them.

signal digit_pressed(digit: int)

var state: GameState
## Index d-1 -> button for digit d.
var buttons: Array[Button] = []
var _count_labels: Array[Label] = []
var _digit_labels: Array[Label] = []
## Look applied per button (true = active / pressed look).
var _active: Array[bool] = []
## Layout (see configure()).
var button_size: Vector2 = Vector2(UiTheme.PAD_BUTTON_SIZE, UiTheme.PAD_BUTTON_SIZE)
var gap: float = UiTheme.PAD_GAP
var count_font: int = UiTheme.PAD_COUNT_FONT_SIZE


func _ready() -> void:
	# Swallow clicks in the gaps between buttons, so a near miss doesn't reach
	# the screen background (which would deselect the cell).
	mouse_filter = Control.MOUSE_FILTER_STOP
	for d in range(1, 10):
		var b := Button.new()
		b.name = "Digit%d" % d
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_on_button_pressed.bind(d))
		add_child(b)

		# Digit in the top band, count in the rest (placed by _place()).
		var digit := Label.new()
		digit.text = str(d)
		digit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		digit.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		digit.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(digit)

		var count := Label.new()
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		count.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		count.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(count)

		buttons.append(b)
		_digit_labels.append(digit)
		_count_labels.append(count)
		_active.append(false)
	_place()
	UiTheme.notifier.palette_changed.connect(_apply_theme)
	_apply_theme()


## Button size, gap and count text size (the layout calls this; the
## defaults are the landscape design: 100 px squares, 12 apart, count 16).
## The digit band and the digit size scale with the button height.
func configure(p_button_size: Vector2, p_gap: float, p_count_font: int) -> void:
	button_size = p_button_size
	gap = p_gap
	count_font = p_count_font
	if not buttons.is_empty():
		_place()


func _place() -> void:
	var step := button_size + Vector2(gap, gap)
	var side := Vector2(button_size.x * 3.0 + gap * 2.0, button_size.y * 3.0 + gap * 2.0)
	custom_minimum_size = side
	size = side
	var k: float = button_size.y / UiTheme.PAD_BUTTON_SIZE
	var band: float = roundf(UiTheme.PAD_DIGIT_BAND * k)
	var digit_font: int = roundi(UiTheme.PAD_DIGIT_FONT_SIZE * minf(k, 1.0))
	for i in buttons.size():
		var b: Button = buttons[i]
		b.position = Vector2((i % 3) * step.x, floorf(i / 3.0) * step.y)
		b.size = button_size
		var digit: Label = _digit_labels[i]
		digit.add_theme_font_size_override(&"font_size", digit_font)
		digit.position = Vector2.ZERO
		digit.size = Vector2(button_size.x, band)
		var count: Label = _count_labels[i]
		count.add_theme_font_size_override(&"font_size", count_font)
		count.position = Vector2(0, band)
		count.size = Vector2(button_size.x, button_size.y - band)


## Show `game` (refreshes whenever it changes); null shows a blank pad.
## Rebinding disconnects the previous game.
func bind(game: GameState) -> void:
	if state != null and state.changed.is_connected(_refresh):
		state.changed.disconnect(_refresh)
	state = game
	if state != null:
		state.changed.connect(_refresh)
	_refresh()


## The count text shown on digit `d`'s button.
func count_text(d: int) -> String:
	return _count_labels[d - 1].text


## True if digit `d`'s button has the pressed (highlighted) look.
func is_active(d: int) -> bool:
	return _active[d - 1]


## True if digit `d`'s button is dimmed (all nine placed).
func is_dimmed(d: int) -> bool:
	return buttons[d - 1].modulate.a < 1.0


func _on_button_pressed(d: int) -> void:
	digit_pressed.emit(d)


## Re-style every button from the active palette, then refresh.
func _apply_theme() -> void:
	for d in range(1, 10):
		_style(d)
	_refresh()


## Apply digit `d`'s look (active or not) from the active palette.
func _style(d: int) -> void:
	var p: Palette = UiTheme.palette
	var active: bool = _active[d - 1]
	UiTheme.style_button(buttons[d - 1], active)
	_digit_labels[d - 1].add_theme_color_override(&"font_color", p.pad_digit_active if active else p.pad_digit)
	_count_labels[d - 1].add_theme_color_override(&"font_color", p.pad_count_active if active else p.pad_count)


## Counts, pressed looks and dimming from the state. With no game, or while
## it is paused, the pad gives nothing away: no counts (they would reveal
## progress), no pressed or dimmed buttons, and the buttons are disabled.
func _refresh() -> void:
	if buttons.is_empty():
		return
	var shown: bool = state != null and not state.paused
	var counts := PackedInt32Array()
	if shown:
		counts = state.remaining_counts()
	for d in range(1, 10):
		var active: bool = shown and state.highlight == d
		if active != _active[d - 1]:
			_active[d - 1] = active
			_style(d)
		var left: int = counts[d] if shown else 9
		_count_labels[d - 1].text = str(left) if shown else ""
		buttons[d - 1].modulate = UiTheme.palette.pad_done_modulate if left == 0 else Color.WHITE
		buttons[d - 1].disabled = not shown
