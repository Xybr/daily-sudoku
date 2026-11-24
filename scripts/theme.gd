class_name UiTheme
extends RefCounted
## Sizes (constants) and the active colour Palette (runtime, swappable).
## (Named UiTheme because `Theme` is an engine class.)
##
## Views apply colours in an _apply_theme() that runs from _ready and again on
## UiTheme.notifier.palette_changed; call UiTheme.set_palette() to switch
## (Main does, following the OS light / dark mode). Main thread only.

## Holder for the palette_changed signal (static classes can't have signals).
class Notifier extends RefCounted:
	signal palette_changed


static var palette: Palette = Palette.light()
static var notifier: Notifier = Notifier.new()


## Make `p` the active palette and tell every view to re-apply it. The
## renderer's default clear colour follows the background too, so anything a
## screen doesn't cover matches the theme. (The game uses the "expand"
## stretch aspect: under the Compatibility renderer the letterbox bars of
## "keep" are always black, whatever the clear colour.)
static func set_palette(p: Palette) -> void:
	palette = p
	RenderingServer.set_default_clear_color(p.background)
	notifier.palette_changed.emit()


# --- Sizes -------------------------------------------------------------------

const BOARD_SIZE: float = 612.0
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

const TIME_FONT_SIZE: int = 52
const PENALTY_FONT_SIZE: int = 26
## "Solved · mm:ss" line in the HUD of the read-only review.
const REVIEW_FONT_SIZE: int = 34
# Portrait game screen (the HUD is narrower; still >= 16, see ScreenLayout).
const PORTRAIT_TITLE_FONT_SIZE: int = 24
const PORTRAIT_TIME_FONT_SIZE: int = 44
const PORTRAIT_REVIEW_FONT_SIZE: int = 30
## Pause button in the HUD's time row (one pad column wide).
const HUD_BUTTON_SIZE: Vector2 = Vector2(100.0, 52.0)
## The Pause / Resume button in portrait and on touch devices.
const TOUCH_PAUSE_WIDTH: float = 116.0
const PAUSE_TITLE_FONT_SIZE: int = 44
const PAUSE_NOTE_FONT_SIZE: int = 18
const PANEL_WIDTH: float = 380.0
const PANEL_ROW_FONT_SIZE: int = 22
const PANEL_TOTAL_FONT_SIZE: int = 28
## Length of the completion wave across the board, in seconds.
const CELEBRATION_SECONDS: float = 0.8
## Width of the wave front, as a fraction of the sweep (0-1).
const CELEBRATION_WAVE_WIDTH: float = 0.35

# Cell animations (BoardView). Visual only, real time.
## Digit pop on a fill or hint: 1 -> POP_SCALE -> 1.
const POP_SECONDS: float = 0.18
const POP_SCALE: float = 1.15
## Digit shake on a mistake: horizontal, decaying.
const SHAKE_SECONDS: float = 0.25
const SHAKE_PIXELS: float = 4.0
const SHAKE_WOBBLES: float = 3.0
## Keyboard selection ring (title items, leaderboard tabs).
const FOCUS_RING_WIDTH: int = 3
const FOCUS_RING_GROW: float = 5.0

# Title, results, leaderboard, Back confirmation.
const SCREEN_TITLE_FONT_SIZE: int = 44
const SUBTITLE_FONT_SIZE: int = 22
const CARD_SIZE: Vector2 = Vector2(300.0, 230.0)
const CARD_GAP: float = 32.0
const CARD_TITLE_FONT_SIZE: int = 34
const CARD_STATUS_FONT_SIZE: int = 22
const CARD_DETAIL_FONT_SIZE: int = 16
## Back / Leaderboard / tab buttons.
const NAV_BUTTON_SIZE: Vector2 = Vector2(120.0, 48.0)
const NAV_FONT_SIZE: int = 20
const TABLE_FONT_SIZE: int = 20
const TABLE_ROW_HEIGHT: float = 36.0
const NAME_FONT_SIZE: int = 24
const DIALOG_TITLE_FONT_SIZE: int = 30
const DIALOG_TEXT_FONT_SIZE: int = 20


## A rounded flat box for buttons and panels.
static func box(bg: Color, border: Color, border_width: int = 1, radius: int = CORNER_RADIUS) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	return sb


## The Solved panel's box: palette panel colours, a soft shadow and padding.
static func panel_box() -> StyleBoxFlat:
	var p: Palette = palette
	var sb: StyleBoxFlat = box(p.panel_bg, p.panel_border, 1, CORNER_RADIUS + 4)
	sb.shadow_color = p.panel_shadow
	sb.shadow_size = 18
	sb.shadow_offset = Vector2(0, 6)
	sb.set_content_margin_all(28.0)
	return sb


## A LineEdit in the palette's colours (the one control that takes focus).
static func style_line_edit(edit: LineEdit) -> void:
	var p: Palette = palette
	var normal: StyleBoxFlat = box(p.board_bg, p.button_border)
	normal.set_content_margin_all(10.0)
	var focus: StyleBoxFlat = box(Color(0, 0, 0, 0), p.selected_outline, 2)
	edit.add_theme_stylebox_override(&"normal", normal)
	edit.add_theme_stylebox_override(&"focus", focus)
	edit.add_theme_color_override(&"font_color", p.text)
	edit.add_theme_color_override(&"font_selected_color", p.text)
	edit.add_theme_color_override(&"font_placeholder_color", p.text_disabled)
	edit.add_theme_color_override(&"caret_color", p.selected_outline)
	edit.add_theme_color_override(&"selection_color", p.tint_highlight)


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
		button.add_theme_color_override(c, p.text_on_active if active else p.text)
	button.add_theme_color_override(&"font_disabled_color", p.text_on_active if active else p.text_disabled)
