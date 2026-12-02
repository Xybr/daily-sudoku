class_name BoardView
extends Control
## Draws a GameState's board (tints, grid lines, digits) and turns left clicks
## into cell_clicked intents. Reads the state only; never changes it.
##
## While the game is paused nothing but the empty grid is drawn (no tints, no
## digits), so the board can't be read even if the pause overlay above it
## were missing. `celebration` (0-1, set by the screen's tween) sweeps a tint
## wave from the top-left corner to the bottom-right one.
##
## Cell animations (purely visual, real time, never block input or touch the
## state or its timer): a digit "pops" (scale 1 -> POP_SCALE -> 1 over
## POP_SECONDS) when a cell is filled or hinted, and "shakes" (horizontal,
## SHAKE_PIXELS, SHAKE_SECONDS) on a penalised mistake. They are driven by
## the GameState signals mistake_made, hinted and move_made (a move that adds
## a digit), never by `changed`. They only run when bound with
## `p_animate` (PLAY, not REVIEW) and are dropped when the game pauses.

## A left-button press landed on cell `cell` (0-80).
signal cell_clicked(cell: int)

## No celebration running.
const NO_CELEBRATION: float = -1.0

enum Anim { NONE, POP, SHAKE }

var state: GameState
## Progress of the completion wave, 0 to 1, or NO_CELEBRATION.
var celebration: float = NO_CELEBRATION:
	set(value):
		celebration = value
		queue_redraw()
## Digits drawn by the last _draw (tests use it to prove a paused board shows
## nothing).
var digits_drawn: int = 0
## Cell animations run for this binding (PLAY); off for REVIEW.
var animate: bool = false
## The board's side in canvas units (UiTheme.BOARD_SIZE in landscape; the
## portrait layout makes it smaller). Cells, hit-testing and the digit size
## follow it. Set through set_side().
var side: float = UiTheme.BOARD_SIZE

## Cached boxes (see _rebuild_styles()).
var _board_box: StyleBoxFlat
var _border_box: StyleBoxFlat
var _ring_box: StyleBoxFlat
## Corner-cell fills: top-left, top-right, bottom-left, bottom-right.
var _corner_boxes: Array[StyleBoxFlat] = []
## cell -> [Anim, seconds since start] for the running cell animations.
var _anims: Dictionary = {}
## state.history.size() after the last move seen (to tell a new move from an
## undo).
var _history_size: int = 0
## Cell already animated by mistake_made / hinted in the current intent (the
## move_made that follows in the same intent leaves it alone), or -1.
var _intent_cell: int = -1


func _ready() -> void:
	set_side(side)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	set_process(false)
	UiTheme.notifier.palette_changed.connect(_apply_theme)
	_apply_theme()


## Colours are read from UiTheme.palette at draw time; just redraw.
func _apply_theme() -> void:
	_rebuild_styles()
	queue_redraw()


## Build the cached boxes (board card, outer border, selection ring, the
## four corner-cell fills) from the active palette. Runs on a palette
## change; _draw only recolours the corner fills.
func _rebuild_styles() -> void:
	var p: Palette = UiTheme.palette
	var rad: int = UiTheme.CORNER_RADIUS
	_board_box = UiTheme.box(p.board_bg, p.board_bg, 0, rad, UiTheme.Elevation.CARD)
	_border_box = UiTheme.box(Color(p.line_thick, 0.0), p.line_thick, int(UiTheme.LINE_THICK_WIDTH), rad)
	_border_box.draw_center = false
	_ring_box = UiTheme.box(Color(p.selected_outline, 0.0), p.selected_outline, int(UiTheme.SELECTED_OUTLINE_WIDTH),
		UiTheme.SELECTED_RING_RADIUS)
	_ring_box.draw_center = false
	_corner_boxes.clear()
	for corner: Corner in [CORNER_TOP_LEFT, CORNER_TOP_RIGHT, CORNER_BOTTOM_LEFT, CORNER_BOTTOM_RIGHT]:
		var sb: StyleBoxFlat = UiTheme.box(p.board_bg, p.board_bg, 0, 0)
		sb.set_corner_radius(corner, rad)
		_corner_boxes.append(sb)


## Resize the board to a `p_side` square (the layout calls this).
func set_side(p_side: float) -> void:
	side = maxf(p_side, 9.0)
	custom_minimum_size = Vector2(side, side)
	size = custom_minimum_size
	queue_redraw()


## Side of one cell.
func cell_size() -> float:
	return side / 9.0


## Digit font size: DIGIT_FONT_SIZE on the 612 board, scaled with the side.
func digit_font_size() -> int:
	return roundi(UiTheme.DIGIT_FONT_SIZE * side / UiTheme.BOARD_SIZE)


## Show `game` (redraws whenever it changes); null shows an empty board.
## `p_animate` turns the cell animations on (PLAY). Rebinding disconnects the
## previous game and ends any celebration and animation.
func bind(game: GameState, p_animate: bool = false) -> void:
	if state != null:
		for pair: Array in _connections():
			var sig: Signal = pair[0]
			if sig.is_connected(pair[1]):
				sig.disconnect(pair[1])
	state = game
	animate = p_animate and game != null
	celebration = NO_CELEBRATION
	clear_animations()
	if state != null:
		_history_size = state.history.size()
		for pair: Array in _connections():
			var sig: Signal = pair[0]
			sig.connect(pair[1])
	queue_redraw()


func _connections() -> Array[Array]:
	return [
		[state.changed, queue_redraw],
		[state.mistake_made, _on_mistake_made],
		[state.hinted, _on_hinted],
		[state.move_made, _on_move_made],
		[state.paused_changed, _on_paused_changed],
	]


# --- Cell animations -------------------------------------------------------------

## The animation running on `cell` (Anim.NONE if none).
func animation_of(cell: int) -> Anim:
	var a: Variant = _anims.get(cell)
	return Anim.NONE if a == null else (a[0] as Anim)


func is_animating() -> bool:
	return not _anims.is_empty()


## Stop every cell animation.
func clear_animations() -> void:
	_anims.clear()
	set_process(false)
	queue_redraw()


## Start `kind` on `cell` (restarting one already running there).
func _start(cell: int, kind: Anim) -> void:
	if not animate or state == null or state.paused or cell < 0:
		return
	_anims[cell] = [kind, 0.0]
	set_process(true)
	queue_redraw()


func _on_mistake_made(cell: int) -> void:
	_intent_cell = cell
	_start(cell, Anim.SHAKE)


func _on_hinted(cell: int) -> void:
	_intent_cell = cell
	_start(cell, Anim.POP)


## A move that added a correct digit pops it, unless this intent already
## animated that cell (mistake shake, hint pop). GameState emits
## mistake_made / hinted before move_made within one intent. Undo, erase and
## re-entering an already-penalised wrong digit don't animate.
func _on_move_made() -> void:
	var handled: int = _intent_cell
	_intent_cell = -1
	var n: int = state.history.size()
	var grew: bool = n > _history_size
	_history_size = n
	if not grew:
		return
	var m: GameState.Move = state.history[n - 1]
	if m.after == 0 or m.cell == handled or state.is_wrong(m.cell):
		return
	_start(m.cell, Anim.POP)


func _on_paused_changed(is_paused: bool) -> void:
	if is_paused:
		clear_animations()


func _process(delta: float) -> void:
	advance_animations(delta)


## Move every cell animation `seconds` on, dropping the finished ones.
func advance_animations(seconds: float) -> void:
	for cell: int in _anims.keys():
		var a: Array = _anims[cell]
		a[1] = a[1] + seconds
		if a[1] >= _duration(a[0]):
			_anims.erase(cell)
	if _anims.is_empty():
		set_process(false)
	queue_redraw()


static func _duration(kind: Anim) -> float:
	return UiTheme.SHAKE_SECONDS if kind == Anim.SHAKE else UiTheme.POP_SECONDS


## Digit scale on `cell` now (1 = none): a sine bump up to POP_SCALE.
func digit_scale(cell: int) -> float:
	var a: Variant = _anims.get(cell)
	if a == null or a[0] != Anim.POP:
		return 1.0
	var x: float = clampf(a[1] / UiTheme.POP_SECONDS, 0.0, 1.0)
	return 1.0 + (UiTheme.POP_SCALE - 1.0) * sin(PI * x)


## Horizontal digit offset on `cell` now (0 = none): a decaying wobble.
func digit_offset(cell: int) -> float:
	var a: Variant = _anims.get(cell)
	if a == null or a[0] != Anim.SHAKE:
		return 0.0
	var x: float = clampf(a[1] / UiTheme.SHAKE_SECONDS, 0.0, 1.0)
	return UiTheme.SHAKE_PIXELS * sin(x * TAU * UiTheme.SHAKE_WOBBLES) * (1.0 - x)


## The cell under `local_pos` (this control's coordinates), or -1.
func cell_at(local_pos: Vector2) -> int:
	if local_pos.x < 0.0 or local_pos.y < 0.0 or local_pos.x >= side or local_pos.y >= side:
		return -1
	var c: int = clampi(int(local_pos.x / cell_size()), 0, 8)
	var r: int = clampi(int(local_pos.y / cell_size()), 0, 8)
	return SudokuGrid.index(r, c)


## Rect of cell `i` in local coordinates.
func cell_rect(i: int) -> Rect2:
	var s: float = cell_size()
	return Rect2(SudokuGrid.col_of(i) * s, SudokuGrid.row_of(i) * s, s, s)


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	accept_event()
	if mb.pressed:
		var cell: int = cell_at(mb.position)
		if cell >= 0:
			cell_clicked.emit(cell)


## Background colour of cell `i`, by priority: selected cell, highlighted
## digit, wrong entry, selection row/column/box, plain board; then blended
## towards the celebration tint by wave_strength(i).
func cell_fill(i: int) -> Color:
	var base: Color = base_fill(i)
	var w: float = wave_strength(i)
	return base.lerp(UiTheme.palette.tint_celebrate, w) if w > 0.0 else base


## cell_fill() without the celebration wave.
func base_fill(i: int) -> Color:
	var p: Palette = UiTheme.palette
	if i == state.selected:
		return p.tint_selected
	if state.highlight != GameState.NO_DIGIT and state.value_at(i) == state.highlight:
		return p.tint_highlight
	if state.is_wrong(i):
		return p.tint_wrong
	if state.is_in_selection_area(i):
		return p.tint_peer
	return p.board_bg


## How strongly the completion wave tints cell `i` now (0-1). The wave front
## runs along anti-diagonals (row + col), reaching each cell at a phase in
## [0, 1] and covering CELEBRATION_WAVE_WIDTH of the sweep: a sine bump.
func wave_strength(i: int) -> float:
	if celebration < 0.0:
		return 0.0
	var width: float = UiTheme.CELEBRATION_WAVE_WIDTH
	var phase: float = (SudokuGrid.row_of(i) + SudokuGrid.col_of(i)) / 16.0
	var x: float = (celebration * (1.0 + width) - phase) / width
	if x <= 0.0 or x >= 1.0:
		return 0.0
	return sin(PI * x)


func digit_color(i: int) -> Color:
	var p: Palette = UiTheme.palette
	if state.is_given(i):
		return p.digit_given
	if state.is_hinted(i):
		return p.digit_hint
	if state.is_wrong(i):
		return p.digit_wrong
	return p.digit_entry


func _draw() -> void:
	var p: Palette = UiTheme.palette
	var full := Rect2(Vector2.ZERO, Vector2(side, side))
	# The board is a raised card: rounded like the buttons, with a soft
	# shadow; corner cells follow the rounding.
	if _board_box == null:
		_rebuild_styles()
	draw_style_box(_board_box, full)
	digits_drawn = 0
	var visible_state: bool = state != null and not state.paused
	if visible_state:
		for i in SudokuGrid.SIZE:
			var fill: Color = cell_fill(i)
			if fill != p.board_bg:
				_fill_cell(i, fill)
	_draw_lines(p)
	if not visible_state:
		return
	if state.selected != GameState.NO_CELL:
		draw_style_box(_ring_box, cell_rect(state.selected).grow(-2.0))
	_draw_digits()


## Tint cell `i`; a corner cell gets the board's rounded corner.
func _fill_cell(i: int, color: Color) -> void:
	var r: Rect2 = cell_rect(i)
	var row: int = SudokuGrid.row_of(i)
	var col: int = SudokuGrid.col_of(i)
	if (row == 0 or row == 8) and (col == 0 or col == 8):
		var sb: StyleBoxFlat = _corner_boxes[(2 if row == 8 else 0) + (1 if col == 8 else 0)]
		sb.bg_color = color
		draw_style_box(sb, r)
	else:
		draw_rect(r, color)


func _draw_lines(pal: Palette) -> void:
	var s: float = cell_size()
	var n: float = side
	for k in range(1, 9):
		if k % 3 == 0:
			continue
		var p: float = k * s
		draw_line(Vector2(p, 0), Vector2(p, n), pal.line_thin, UiTheme.LINE_THIN_WIDTH)
		draw_line(Vector2(0, p), Vector2(n, p), pal.line_thin, UiTheme.LINE_THIN_WIDTH)
	var w: float = UiTheme.LINE_THICK_WIDTH
	for k: int in [3, 6]:
		var p: float = k * s
		draw_line(Vector2(p, 0), Vector2(p, n), pal.line_thick, w)
		draw_line(Vector2(0, p), Vector2(n, p), pal.line_thick, w)
	# Outer border drawn inside the board (so it isn't clipped), rounded.
	draw_style_box(_border_box, Rect2(Vector2.ZERO, Vector2(n, n)))


func _draw_digits() -> void:
	var font: Font = get_theme_default_font()
	var fs: int = digit_font_size()
	for i in SudokuGrid.SIZE:
		var v: int = state.value_at(i)
		if v == 0:
			continue
		var text: String = str(v)
		var r: Rect2 = cell_rect(i)
		# A pop draws the glyph at a larger font size (crisp, not a scaled
		# texture), centred in the cell; a shake shifts it sideways.
		var glyph_size: int = roundi(fs * digit_scale(i))
		var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, glyph_size).x
		var pos := Vector2(r.position.x + (r.size.x - w) * 0.5 + digit_offset(i),
				r.position.y + (r.size.y - font.get_height(glyph_size)) * 0.5 + font.get_ascent(glyph_size))
		draw_string(font, pos.round(), text, HORIZONTAL_ALIGNMENT_LEFT, -1, glyph_size, digit_color(i))
		digits_drawn += 1
