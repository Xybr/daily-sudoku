class_name BoardView
extends Control
## Draws a GameState's board (tints, grid lines, digits) and turns left clicks
## into cell_clicked intents. Reads the state only; never changes it.
##
## While the game is paused nothing but the empty grid is drawn (no tints, no
## digits), so the board can't be read even if the pause overlay above it
## were missing. `celebration` (0-1, set by the screen's tween) sweeps a tint
## wave from the top-left corner to the bottom-right one.

## A left-button press landed on cell `cell` (0-80).
signal cell_clicked(cell: int)

## No celebration running.
const NO_CELEBRATION: float = -1.0

var state: GameState
## Progress of the completion wave, 0 to 1, or NO_CELEBRATION.
var celebration: float = NO_CELEBRATION:
	set(value):
		celebration = value
		queue_redraw()
## Digits drawn by the last _draw (tests use it to prove a paused board shows
## nothing).
var digits_drawn: int = 0


func _ready() -> void:
	custom_minimum_size = Vector2(UiTheme.BOARD_SIZE, UiTheme.BOARD_SIZE)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	UiTheme.notifier.palette_changed.connect(_apply_theme)
	_apply_theme()


## Colours are read from UiTheme.palette at draw time; just redraw.
func _apply_theme() -> void:
	queue_redraw()


## Show `game` (redraws whenever it changes); null shows an empty board.
## Rebinding disconnects the previous game and ends any celebration.
func bind(game: GameState) -> void:
	if state != null and state.changed.is_connected(queue_redraw):
		state.changed.disconnect(queue_redraw)
	state = game
	celebration = NO_CELEBRATION
	if state != null:
		state.changed.connect(queue_redraw)
	queue_redraw()


## The cell under `local_pos` (this control's coordinates), or -1.
func cell_at(local_pos: Vector2) -> int:
	if local_pos.x < 0.0 or local_pos.y < 0.0 or local_pos.x >= UiTheme.BOARD_SIZE \
			or local_pos.y >= UiTheme.BOARD_SIZE:
		return -1
	var c: int = clampi(int(local_pos.x / UiTheme.CELL_SIZE), 0, 8)
	var r: int = clampi(int(local_pos.y / UiTheme.CELL_SIZE), 0, 8)
	return SudokuGrid.index(r, c)


## Rect of cell `i` in local coordinates.
func cell_rect(i: int) -> Rect2:
	var s: float = UiTheme.CELL_SIZE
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
	var full := Rect2(Vector2.ZERO, Vector2(UiTheme.BOARD_SIZE, UiTheme.BOARD_SIZE))
	draw_rect(full, p.board_bg)
	digits_drawn = 0
	var visible_state: bool = state != null and not state.paused
	if visible_state:
		for i in SudokuGrid.SIZE:
			var fill: Color = cell_fill(i)
			if fill != p.board_bg:
				draw_rect(cell_rect(i), fill)
	_draw_lines(p)
	if not visible_state:
		return
	if state.selected != GameState.NO_CELL:
		var w: float = UiTheme.SELECTED_OUTLINE_WIDTH
		draw_rect(cell_rect(state.selected).grow(-w * 0.5 - 1.0), p.selected_outline, false, w)
	_draw_digits()


func _draw_lines(pal: Palette) -> void:
	var s: float = UiTheme.CELL_SIZE
	var n: float = UiTheme.BOARD_SIZE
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
	# Outer border drawn inside the board so it isn't clipped.
	draw_rect(Rect2(w * 0.5, w * 0.5, n - w, n - w), pal.line_thick, false, w)


func _draw_digits() -> void:
	var font: Font = get_theme_default_font()
	var fs: int = UiTheme.DIGIT_FONT_SIZE
	var ascent: float = font.get_ascent(fs)
	var height: float = font.get_height(fs)
	for i in SudokuGrid.SIZE:
		var v: int = state.value_at(i)
		if v == 0:
			continue
		var text: String = str(v)
		var r: Rect2 = cell_rect(i)
		var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var pos := Vector2(r.position.x + (r.size.x - w) * 0.5,
				r.position.y + (r.size.y - height) * 0.5 + ascent)
		draw_string(font, pos.round(), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, digit_color(i))
		digits_drawn += 1
