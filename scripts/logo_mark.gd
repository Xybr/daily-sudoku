class_name LogoMark
extends Control
## The logo mark: the app icon (icon.svg) drawn in code at any size: a
## rounded plate, the white 9x9 board on it (rounded like the game board)
## with three tinted boxes on a diagonal, thin cell lines and thick box lines. Colours from the palette (logo_*), so it
## follows the theme. Square; its side is custom_minimum_size (set_side()).
## Never takes clicks.

## Geometry of icon.svg (512 units): the plate's corner radius, the grid's
## inset and corner radius, and the line widths.
const ICON_UNITS: float = 512.0
const PLATE_RADIUS: float = 96.0
const GRID_INSET: float = 96.0
const GRID_RADIUS: float = 20.0
const LINE_WIDTH: float = 10.0
const THIN_LINE_WIDTH: float = 3.0
## The tinted boxes (column, row).
const TINTED: Array[Vector2i] = [Vector2i(0, 0), Vector2i(2, 1), Vector2i(1, 2)]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTheme.notifier.palette_changed.connect(queue_redraw)


## Make the mark `side` square.
func set_side(side: float) -> void:
	custom_minimum_size = Vector2(side, side)
	queue_redraw()


func _draw() -> void:
	var p: Palette = UiTheme.palette
	var side: float = minf(size.x, size.y)
	var k: float = side / ICON_UNITS
	var o := Vector2((size.x - side) * 0.5, (size.y - side) * 0.5)
	var plate: StyleBoxFlat = UiTheme.box(p.logo_plate, p.logo_plate, 0, roundi(PLATE_RADIUS * k),
		UiTheme.Elevation.RAISED)
	draw_style_box(plate, Rect2(o, Vector2(side, side)))
	var grid := Rect2(o + Vector2.ONE * GRID_INSET * k, Vector2.ONE * (ICON_UNITS - GRID_INSET * 2.0) * k)
	var r: int = maxi(1, roundi(GRID_RADIUS * k))
	draw_style_box(UiTheme.box(p.logo_face, p.logo_face, 0, r), grid)
	var box: float = grid.size.x / 3.0
	for b: Vector2i in TINTED:
		var cr := Rect2(grid.position + Vector2(b.x, b.y) * box, Vector2(box, box))
		var sb: StyleBoxFlat = UiTheme.box(p.logo_tint, p.logo_tint, 0, 0)
		if b == Vector2i(0, 0):
			sb.corner_radius_top_left = r  # follows the grid's rounded corner
		draw_style_box(sb, cr)
	var cell: float = grid.size.x / 9.0
	var thin: float = maxf(1.0, THIN_LINE_WIDTH * k)
	for i in range(1, 9):
		if i % 3 == 0:
			continue
		var tx: float = grid.position.x + cell * i
		var ty: float = grid.position.y + cell * i
		draw_line(Vector2(tx, grid.position.y), Vector2(tx, grid.end.y), p.logo_line_thin, thin, true)
		draw_line(Vector2(grid.position.x, ty), Vector2(grid.end.x, ty), p.logo_line_thin, thin, true)
	var w: float = maxf(1.0, LINE_WIDTH * k)
	for i: int in [1, 2]:
		var x: float = grid.position.x + box * i
		var y: float = grid.position.y + box * i
		draw_line(Vector2(x, grid.position.y), Vector2(x, grid.end.y), p.logo_line, w, true)
		draw_line(Vector2(grid.position.x, y), Vector2(grid.end.x, y), p.logo_line, w, true)
	var border: StyleBoxFlat = UiTheme.box(Color(p.logo_line, 0.0), p.logo_line, maxi(1, roundi(w)), r)
	border.draw_center = false
	draw_style_box(border, grid.grow(w * 0.5))
