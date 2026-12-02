class_name IconButton
extends Button
## A Button that shows a drawn symbol instead of text: a "<" chevron (Back),
## two bars (Pause), a triangle (Play / Resume) or a gear (Settings). Drawn in code like the rest
## of the game, so it needs no font glyphs or image files, and it takes its
## colour from the button's own font colours for the current state (so
## UiTheme.style_button and the light / dark palettes apply unchanged).
##
## The button's text stays empty; `tooltip_text` and the accessibility name
## carry the word ("Back", "Pause", "Resume").

enum Icon { BACK, PAUSE, PLAY, GEAR }

## The symbol to draw. Changing it redraws the button.
@export var icon_kind: Icon = Icon.BACK:
	set(value):
		icon_kind = value
		queue_redraw()

## Symbol height as a fraction of the button's smaller side.
const ICON_SCALE: float = 0.4


func _ready() -> void:
	text = ""


func _draw() -> void:
	var color: Color = _state_color()
	var s: float = minf(size.x, size.y) * ICON_SCALE
	var c: Vector2 = size * 0.5
	match icon_kind:
		Icon.BACK:
			var w: float = maxf(2.0, s * 0.16)
			var pts := PackedVector2Array([
				c + Vector2(s * 0.22, -s * 0.5),
				c + Vector2(-s * 0.28, 0.0),
				c + Vector2(s * 0.22, s * 0.5),
			])
			draw_polyline(pts, color, w, true)
			# Round the two ends and the tip so the thick stroke looks finished.
			for p: Vector2 in pts:
				draw_circle(p, w * 0.5, color, true, -1.0, true)
		Icon.PAUSE:
			var bar := Vector2(s * 0.26, s)
			var gap: float = s * 0.22
			draw_rect(Rect2(c + Vector2(-gap * 0.5 - bar.x, -s * 0.5), bar), color)
			draw_rect(Rect2(c + Vector2(gap * 0.5, -s * 0.5), bar), color)
		Icon.PLAY:
			# Nudged right so the triangle looks centred (its mass sits left).
			var x0: float = c.x - s * 0.36
			draw_colored_polygon(PackedVector2Array([
				Vector2(x0, c.y - s * 0.5),
				Vector2(x0, c.y + s * 0.5),
				Vector2(x0 + s * 0.88, c.y),
			]), color)
		Icon.GEAR:
			draw_gear(self, c, s * 1.1, color)


## A gear `s` across centred on `c` (drawn by `item`): a ring with eight
## teeth and an open hub. Shared with text buttons that lead with a gear.
static func draw_gear(item: CanvasItem, c: Vector2, s: float, color: Color) -> void:
	var w: float = maxf(2.0, s * 0.17)
	var ring: float = s * 0.3
	item.draw_arc(c, ring, 0.0, TAU, 32, color, w, true)
	for k in 8:
		var a: float = TAU * k / 8.0
		var d := Vector2(cos(a), sin(a))
		item.draw_line(c + d * ring, c + d * s * 0.5, color, w * 1.15, true)


## The font colour Button itself would use for its text in this state.
func _state_color() -> Color:
	match get_draw_mode():
		DRAW_DISABLED:
			return get_theme_color(&"font_disabled_color")
		DRAW_PRESSED:
			return get_theme_color(&"font_pressed_color")
		DRAW_HOVER:
			return get_theme_color(&"font_hover_color")
		DRAW_HOVER_PRESSED:
			return get_theme_color(&"font_hover_pressed_color")
	return get_theme_color(&"font_color")


## Show `kind` and name it `label` (tooltip and screen readers).
func set_symbol(kind: Icon, label: String) -> void:
	icon_kind = kind
	tooltip_text = label
	accessibility_name = label
