class_name Backdrop
extends Control
## The background behind the screens (Stage 10; Main keeps one under all of
## them, so it never blinks on a screen change): the base colour (with
## `draw_base`), a soft glow (Palette.backdrop_glow) at the top fading into
## the background over GLOW_SHARE of the height, and a faint sudoku grid
## (Palette.backdrop_line: thin cell lines, every third one heavier) fading
## out downwards with the glow, at `pattern_alpha` (Main eases it to 0 for
## the game screen, so nothing competes with the board). Never takes
## clicks. Both palettes; redraws on a palette change, a resize and a
## pattern change (nothing per frame otherwise).

## Share of the height the glow (and the pattern) covers.
const GLOW_SHARE: float = 0.6
## Side of one pattern cell, and the thicker box line every third cell.
const CELL: float = 44.0
const THIN: float = 1.0
const THICK: float = 2.0

## The grid's strength, 0 (none) to 1.
var pattern_alpha: float = 1.0:
	set(value):
		pattern_alpha = clampf(value, 0.0, 1.0)
		queue_redraw()
## Fill with the palette background first (an opaque base).
var draw_base: bool = false:
	set(value):
		draw_base = value
		queue_redraw()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	UiTheme.notifier.palette_changed.connect(queue_redraw)


func _draw() -> void:
	var p: Palette = UiTheme.palette
	if draw_base:
		draw_rect(Rect2(Vector2.ZERO, size), p.background)
	var h: float = size.y * GLOW_SHARE
	var clear := Color(p.backdrop_glow, 0.0)
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0.0), Vector2(size.x, h), Vector2(0.0, h)]),
		PackedColorArray([p.backdrop_glow, p.backdrop_glow, clear, clear]))
	if pattern_alpha <= 0.0:
		return
	var line := Color(p.backdrop_line, p.backdrop_line.a * pattern_alpha)
	# Centred horizontally on a box line, so the pattern is symmetric.
	var x0: float = fmod(size.x * 0.5, CELL * 3.0) - CELL * 3.0
	var rows: int = ceili(h / CELL)
	for r in rows + 1:
		var y: float = r * CELL
		var c: Color = _faded(line, y / h)
		draw_line(Vector2(0.0, y), Vector2(size.x, y), c, THICK if r % 3 == 0 else THIN)
	var k: int = 0
	var x: float = x0
	while x <= size.x:
		var colors := PackedColorArray([line, _faded(line, 1.0)])
		draw_polyline_colors(PackedVector2Array([Vector2(x, 0.0), Vector2(x, h)]), colors,
			THICK if k % 3 == 0 else THIN)
		x += CELL
		k += 1


## `c` faded by `t` (0 = as is, 1 = gone), easing out.
static func _faded(c: Color, t: float) -> Color:
	var k: float = 1.0 - clampf(t, 0.0, 1.0)
	return Color(c, c.a * k * k)
