class_name NumberPad
extends Control
## The 1-9 pad (3x3). Each button shows its digit and a progress cue a
## fixed gap under it: nine small dots in three groups of three, one filled
## per copy of the digit already placed (the rest faint), so the row fills
## up towards done and ends in a check mark once all nine are placed. The
## highlighted digit's button looks pressed. A fully placed digit stays
## clickable (it toggles the highlight), so its button keeps the enabled look
## and its digit the normal colour; the check says done. Reads the state
## only; clicks become digit_pressed intents. Buttons never take keyboard
## focus, so the game's keyboard shortcuts (Space, Enter, arrows) can't
## trigger them.

signal digit_pressed(digit: int)

## Space between the digit's band and the cue.
const CUE_GAP: float = 6.0
## Dot diameter: DOT_SHARE of the button width, DOT_MIN .. DOT_MAX; smaller
## only if the row wouldn't fit the button (CUE_INSET from each side).
const DOT_SHARE: float = 0.058
const DOT_MIN: float = 6.0
const DOT_MAX: float = 7.0
const CUE_INSET: float = 6.0


## The progress cue of one button: dots, a check, or nothing (blank).
class Cue extends Control:
	## -1 = blank (paused / no game); 0 = all placed (check); 1-9 = dots.
	var remaining: int = -1
	var active: bool = false

	## Dot diameter, gap inside a group and gap between groups, fitted to
	## this cue's size.
	func _metrics() -> Vector3:
		var dot: float = clampf(size.x * DOT_SHARE, DOT_MIN, DOT_MAX)
		var k: float = 1.0
		var w: float = dot * (9.0 + 0.55 * 6.0 + 1.5 * 2.0)
		k = minf(k, (size.x - CUE_INSET * 2.0) / w)
		k = minf(k, (size.y - CUE_GAP) / dot)
		dot = maxf(1.0, dot * k)
		return Vector3(dot, dot * 0.55, dot * 1.5)

	## Where the dots (or the check) are drawn, in this cue's coordinates.
	func dots_rect() -> Rect2:
		var m: Vector3 = _metrics()
		var w: float = m.x * 9.0 + m.y * 6.0 + m.z * 2.0
		return Rect2(roundf((size.x - w) * 0.5), CUE_GAP, w, m.x)

	func _draw() -> void:
		if remaining < 0:
			return
		var p: Palette = UiTheme.palette
		var r: Rect2 = dots_rect()
		if remaining == 0:
			_draw_check(p.text_on_active if active else p.solved, r)
			return
		var on: Color = p.pad_cue_active if active else p.pad_cue
		var off: Color = UiTheme.faint(p.pad_cue_active) if active else p.pip_off
		var m: Vector3 = _metrics()
		var x: float = r.position.x + m.x * 0.5
		var y: float = r.get_center().y
		var placed: int = 9 - remaining
		for i in 9:
			draw_circle(Vector2(x, y), m.x * 0.5, on if i < placed else off, true, -1.0, true)
			x += m.x + (m.z if i % 3 == 2 else m.y)

	func _draw_check(color: Color, r: Rect2) -> void:
		var s: float = clampf(size.x * 0.13, 10.0, 18.0)
		s = minf(s, (size.y - CUE_GAP) * 1.2)
		var c := Vector2(size.x * 0.5, r.position.y + s * 0.4)
		var w: float = maxf(2.0, s * 0.2)
		var pts := PackedVector2Array([c + Vector2(-s * 0.5, 0.0), c + Vector2(-s * 0.12, s * 0.38),
			c + Vector2(s * 0.55, -s * 0.42)])
		draw_polyline(pts, color, w, true)
		for q: Vector2 in pts:
			draw_circle(q, w * 0.5, color, true, -1.0, true)


var state: GameState
## Index d-1 -> button for digit d.
var buttons: Array[Button] = []
var _cues: Array[Cue] = []
var _digit_labels: Array[Label] = []
## Pressed (highlighted) look per button.
var _active: Array[bool] = []
## Look last styled per button (see _look_of(); -1 = restyle).
var _looks: Array[int] = []
## Layout (see configure()).
var button_size: Vector2 = Vector2(UiTheme.PAD_BUTTON_SIZE, UiTheme.PAD_BUTTON_SIZE)
var gap: float = UiTheme.PAD_GAP


func _ready() -> void:
	# Swallow clicks in the gaps between buttons, so a near miss doesn't reach
	# the screen background (which would deselect the cell).
	mouse_filter = Control.MOUSE_FILTER_STOP
	for d in range(1, 10):
		var b: Button = UiTheme.make_button("Digit%d" % d, "", false)  # moves make their own sounds
		b.pressed.connect(_on_button_pressed.bind(d))
		add_child(b)

		# Digit in the top band, the cue in the rest (placed by _place()).
		var digit := Label.new()
		digit.text = str(d)
		digit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		digit.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		digit.mouse_filter = Control.MOUSE_FILTER_IGNORE
		digit.add_theme_font_override(&"font", UiTheme.display_font())
		b.add_child(digit)

		var cue := Cue.new()
		cue.name = "Cue"
		cue.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(cue)

		buttons.append(b)
		_digit_labels.append(digit)
		_cues.append(cue)
		_active.append(false)
		_looks.append(-1)
	_place()
	UiTheme.notifier.palette_changed.connect(_apply_theme)
	_apply_theme()


## Button size and gap (the layout calls this; the defaults are the
## landscape design: 100 px squares, 12 apart). The digit band and the digit
## size scale with the button height.
func configure(p_button_size: Vector2, p_gap: float) -> void:
	button_size = p_button_size
	gap = p_gap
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
		var cue: Cue = _cues[i]
		cue.position = Vector2(0, band)
		cue.size = Vector2(button_size.x, button_size.y - band)
		cue.queue_redraw()


## Show `game` (refreshes whenever it changes); null shows a blank pad.
## Rebinding disconnects the previous game.
func bind(game: GameState) -> void:
	if state != null and state.changed.is_connected(_refresh):
		state.changed.disconnect(_refresh)
	state = game
	if state != null:
		state.changed.connect(_refresh)
	_refresh()


## How many of digit `d` the cue says are left to place ("" while blank).
func count_text(d: int) -> String:
	var left: int = _cues[d - 1].remaining
	return "" if left < 0 else str(left)


## Where digit `d`'s cue dots are drawn, in its button's coordinates.
func cue_rect(d: int) -> Rect2:
	var cue: Cue = _cues[d - 1]
	var r: Rect2 = cue.dots_rect()
	r.position += cue.position
	return r


## True if digit `d`'s button has the pressed (highlighted) look.
func is_active(d: int) -> bool:
	return _active[d - 1]


## True if digit `d` is fully placed: its cue is the check mark (the button
## keeps its enabled look).
func is_done(d: int) -> bool:
	return _cues[d - 1].remaining == 0


## True if digit `d`'s button looks disabled (recessed, muted digit): only
## while it can't act (paused, or no game).
func looks_disabled(d: int) -> bool:
	return buttons[d - 1].disabled \
			and _digit_labels[d - 1].get_theme_color(&"font_color") == UiTheme.palette.text_disabled


func _on_button_pressed(d: int) -> void:
	digit_pressed.emit(d)


## Re-style every button from the active palette, then refresh.
func _apply_theme() -> void:
	for d in range(1, 10):
		_looks[d - 1] = -1
	_refresh()


## Apply digit `d`'s look (active or not, done, disabled) from the active
## palette.
func _style(d: int) -> void:
	var p: Palette = UiTheme.palette
	var active: bool = _active[d - 1]
	var b: Button = buttons[d - 1]
	UiTheme.style_button(b, active)
	var color: Color = p.pad_digit
	if active:
		color = p.pad_digit_active
	elif b.disabled:
		color = p.text_disabled
	_digit_labels[d - 1].add_theme_color_override(&"font_color", color)
	_cues[d - 1].active = active
	_cues[d - 1].queue_redraw()


## Cues, pressed looks and the done check from the state. With no game, or
## while it is paused, the pad gives nothing away and can't act: blank cues
## (they would reveal progress), no pressed look, and disabled buttons with
## the disabled look.
func _refresh() -> void:
	if buttons.is_empty():
		return
	var shown: bool = state != null and not state.paused
	var counts := PackedInt32Array()
	if shown:
		counts = state.remaining_counts()
	for d in range(1, 10):
		_active[d - 1] = shown and state.highlight == d
		buttons[d - 1].disabled = not shown
		var cue: Cue = _cues[d - 1]
		if cue.remaining != (counts[d] if shown else -1):
			cue.remaining = counts[d] if shown else -1
			cue.queue_redraw()
		var look: int = _look_of(d)
		if look != _looks[d - 1]:
			_looks[d - 1] = look
			_style(d)


## The look of digit `d`'s button as a number: active, disabled.
func _look_of(d: int) -> int:
	return (1 if _active[d - 1] else 0) + (2 if buttons[d - 1].disabled else 0)
