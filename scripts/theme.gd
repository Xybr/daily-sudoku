class_name UiTheme
extends RefCounted
## Sizes (constants) and the active colour Palette (runtime, swappable).
## (Named UiTheme because `Theme` is an engine class.)
##
## Views apply colours in an _apply_theme() that runs from _ready and again on
## UiTheme.notifier.palette_changed; call UiTheme.set_palette() to switch
## (Stage 5's dark toggle). Main thread only.

## Holder for the palette_changed signal (static classes can't have signals).
class Notifier extends RefCounted:
	signal palette_changed


static var palette: Palette = Palette.light()
static var notifier: Notifier = Notifier.new()


## Make `p` the active palette and tell every view to re-apply it.
static func set_palette(p: Palette) -> void:
	palette = p
	notifier.palette_changed.emit()


# --- Sizes -------------------------------------------------------------------

const BOARD_SIZE: float = 612.0
const CELL_SIZE: float = BOARD_SIZE / 9.0
const LINE_THIN_WIDTH: float = 1.0
const LINE_THICK_WIDTH: float = 3.0
const SELECTED_OUTLINE_WIDTH: float = 3.0
const DIGIT_FONT_SIZE: int = 40

const PAD_BUTTON_SIZE: float = 100.0
const PAD_GAP: float = 12.0
## Height of the digit label's band at the top of a pad button.
const PAD_DIGIT_BAND: float = 64.0
const PAD_DIGIT_FONT_SIZE: int = 40
const PAD_COUNT_FONT_SIZE: int = 16
const ACTION_BUTTON_HEIGHT: float = 56.0
const ACTION_FONT_SIZE: int = 22
const TITLE_FONT_SIZE: int = 28
const HUD_FONT_SIZE: int = 22
const STATUS_FONT_SIZE: int = 34
const CORNER_RADIUS: int = 10


## A rounded flat box for buttons and panels.
static func box(bg: Color, border: Color, border_width: int = 1, radius: int = CORNER_RADIUS) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	return sb


## Apply the active palette's normal / hover / pressed boxes and font colours
## to `button`. `active` gives the "pressed" (highlighted) look in every state.
static func style_button(button: Button, active: bool = false) -> void:
	var p: Palette = palette
	if active:
		var on := box(p.button_bg_active, p.button_border_active)
		for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
			button.add_theme_stylebox_override(state, on)
	else:
		button.add_theme_stylebox_override(&"normal", box(p.button_bg, p.button_border))
		button.add_theme_stylebox_override(&"hover", box(p.button_bg_hover, p.button_border))
		button.add_theme_stylebox_override(&"pressed", box(p.button_bg_down, p.button_border))
		button.add_theme_stylebox_override(&"hover_pressed", box(p.button_bg_down, p.button_border))
		button.add_theme_stylebox_override(&"disabled", box(p.button_bg, p.button_border))
	button.add_theme_stylebox_override(&"focus", StyleBoxEmpty.new())
	for c: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color"]:
		button.add_theme_color_override(c, p.text)
	button.add_theme_color_override(&"font_disabled_color", p.text_disabled)
