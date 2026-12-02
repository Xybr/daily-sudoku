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
const ACTION_BUTTON_HEIGHT: float = 56.0
const ACTION_FONT_SIZE: int = 22
const TITLE_FONT_SIZE: int = 28
const HUD_FONT_SIZE: int = 22
const STATUS_FONT_SIZE: int = 34
const CORNER_RADIUS: int = 12

const TIME_FONT_SIZE: int = 52
const PENALTY_FONT_SIZE: int = 26
## "Solved · mm:ss" line in the HUD of the read-only review.
const REVIEW_FONT_SIZE: int = 34
# Portrait game screen (the HUD is narrower; still >= 16, see ScreenLayout).
const PORTRAIT_TITLE_FONT_SIZE: int = 24
const PORTRAIT_TIME_FONT_SIZE: int = 44
## The portrait timer when the screen is tall enough to keep the board at
## full width with it (540x1200 and taller).
const PORTRAIT_TIME_FONT_SIZE_LARGE: int = 60
const PORTRAIT_REVIEW_FONT_SIZE: int = 30
## Pause button in the HUD's time row (one pad column wide).
const HUD_BUTTON_SIZE: Vector2 = Vector2(100.0, 52.0)
const PAUSE_TITLE_FONT_SIZE: int = 44
const PAUSE_NOTE_FONT_SIZE: int = 18
const PANEL_WIDTH: float = 380.0
## "Solved!" on the Solved panel and the results screen.
const SOLVED_TITLE_FONT_SIZE: int = 40
## The score time shown big on the Solved panel and the results screen.
const HERO_TIME_FONT_SIZE: int = 60
## The hero time on the results screen.
const RESULTS_HERO_FONT_SIZE: int = 72
const PORTRAIT_RESULTS_HERO_FONT_SIZE: int = 96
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
## Five cards side by side fit the 1280-wide landscape design.
const CARD_SIZE: Vector2 = Vector2(226.0, 250.0)
const CARD_GAP: float = 16.0
## "Grandmaster" fits a landscape card (and the portrait name column).
const CARD_TITLE_FONT_SIZE: int = 26
## Portrait card rows: the name column is narrower.
const PORTRAIT_CARD_TITLE_FONT_SIZE: int = 22
const CARD_STATUS_FONT_SIZE: int = 22
## The time line on a landscape title card (display weight, tabular).
const CARD_TIME_FONT_SIZE: int = 28
## Corner radius of the keycap badges on the title cards.
const KEYCAP_RADIUS: int = 5
const CARD_DETAIL_FONT_SIZE: int = 16
## Back / Leaderboard / tab buttons.
const NAV_BUTTON_SIZE: Vector2 = Vector2(120.0, 48.0)
const NAV_FONT_SIZE: int = 20
const TABLE_FONT_SIZE: int = 20
const TABLE_ROW_HEIGHT: float = 36.0
const DIALOG_TITLE_FONT_SIZE: int = 30
const DIALOG_TEXT_FONT_SIZE: int = 20


# --- Design system (Stage 9) -------------------------------------------------
# One scale of radii, elevations and type for every screen (PLAN.md "AAA
# polish"). Colours come from the active Palette.

## Corner radii. RADIUS_SMALL: leaderboard rows, segment thumbs;
## CORNER_RADIUS: buttons, cards, the board and its pause cover, the table,
## the segmented track; RADIUS_LARGE: dialogs and the Solved / results panels.
const RADIUS_SMALL: int = 8
const RADIUS_LARGE: int = 18

## How far a surface stands off the background. FLAT has no shadow (pressed
## and disabled controls, rows); RAISED: buttons; CARD: title cards, the
## board, the leaderboard table; OVERLAY: dialogs and result panels.
enum Elevation { FLAT, RAISED, CARD, OVERLAY }
## Per Elevation: shadow blur (StyleBoxFlat.shadow_size), its downward offset
## and a multiplier on the palette's shadow alpha. OVERLAY uses
## Palette.panel_shadow instead.
const SHADOW_SIZE: Array[int] = [0, 5, 12, 20]
const SHADOW_OFFSET_Y: Array[float] = [0.0, 2.0, 4.0, 7.0]
const SHADOW_ALPHA: Array[float] = [0.0, 1.0, 1.25, 1.0]

## Synthetic emboldening of the display weight (FontVariation on the
## default font, Open Sans SemiBold, which has no bold face of its own).
const DISPLAY_EMBOLDEN: float = 0.85

## Difficulty meter: pip diameter and gap (DifficultyPips).
const PIP_SIZE: float = 7.0
const PIP_GAP: float = 4.0

## Alpha of a faint mark on a fill (unfilled pips or dots on an accent or
## active fill): see faint().
const FAINT_ALPHA: float = 0.35
## Corner radius of the selected-cell ring on the board.
const SELECTED_RING_RADIUS: int = 6
## The "today" leaderboard row: the difficulty accent at this alpha over the
## panel, with an accent bar ROW_HIGHLIGHT_BAR wide on its left.
const ROW_HIGHLIGHT_ALPHA: float = 0.18
const ROW_HIGHLIGHT_BAR: int = 3
## Width of the accent strip along a title card's edge.
const STRIP_WIDTH: int = 5
## Padding inside dialogs and result panels, and inside the leaderboard
## table and the segmented track.
const PANEL_PADDING: float = 28.0
const TABLE_PADDING: float = 14.0
const TRACK_PADDING: float = 4.0

static var _display_font: FontVariation
static var _numeric_font: FontVariation
static var _display_numeric_font: FontVariation


## The display weight: titles, "Solved!", "Paused", the timer, big numbers.
static func display_font() -> Font:
	if _display_font == null:
		_display_font = _variation(true, false)
	return _display_font


## The body weight with tabular figures: every time shown in a table or
## breakdown (digits never shift width). Open Sans' digits are tabular by
## default already; "tnum" makes that explicit and survives a font change.
static func numeric_font() -> Font:
	if _numeric_font == null:
		_numeric_font = _variation(false, true)
	return _numeric_font


## Display weight with tabular figures: the timer and hero times.
static func display_numeric_font() -> Font:
	if _display_numeric_font == null:
		_display_numeric_font = _variation(true, true)
	return _display_numeric_font


static func _variation(bold: bool, tabular: bool) -> FontVariation:
	var v := FontVariation.new()
	v.base_font = ThemeDB.fallback_font
	if bold:
		v.variation_embolden = DISPLAY_EMBOLDEN
	if tabular:
		var ts: TextServer = TextServerManager.get_primary_interface()
		v.opentype_features = {ts.name_to_tag("tnum"): 1}
	return v


## A rounded flat box for buttons and panels, with the shadow of `elevation`.
static func box(bg: Color, border: Color, border_width: int = 1, radius: int = CORNER_RADIUS,
		elevation: Elevation = Elevation.FLAT) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	set_elevation(sb, elevation)
	return sb


## Give `sb` the shadow of `elevation` in the active palette.
static func set_elevation(sb: StyleBoxFlat, elevation: Elevation) -> void:
	var p: Palette = palette
	if elevation == Elevation.FLAT:
		sb.shadow_size = 0
		return
	var c: Color = p.panel_shadow if elevation == Elevation.OVERLAY else p.shadow
	c.a = minf(1.0, c.a * SHADOW_ALPHA[elevation])
	sb.shadow_color = c
	sb.shadow_size = SHADOW_SIZE[elevation]
	sb.shadow_offset = Vector2(0.0, SHADOW_OFFSET_Y[elevation])


## A dialog or panel over content (the Back dialog, the Solved panel):
## large radius, the OVERLAY shadow and padding.
static func panel_box() -> StyleBoxFlat:
	var p: Palette = palette
	var sb: StyleBoxFlat = box(p.panel_bg, p.panel_border, 1, RADIUS_LARGE, Elevation.OVERLAY)
	sb.set_content_margin_all(PANEL_PADDING)
	return sb


## A raised card surface (title cards, the leaderboard table, the results
## card) with `padding` inside and `radius` corners.
static func card_box(padding: float = TABLE_PADDING, radius: int = CORNER_RADIUS) -> StyleBoxFlat:
	var p: Palette = palette
	var sb: StyleBoxFlat = box(p.panel_bg, p.panel_border, 1, radius, Elevation.CARD)
	sb.set_content_margin_all(padding)
	return sb


## The track of a segmented control: a raised button-coloured surface.
static func track_box() -> StyleBoxFlat:
	var p: Palette = palette
	var sb: StyleBoxFlat = box(p.button_bg, p.button_border, 1, CORNER_RADIUS, Elevation.RAISED)
	sb.set_content_margin_all(TRACK_PADDING)
	return sb


## An accent strip of `color` along one edge (`side`: SIDE_TOP or
## SIDE_LEFT) of a CORNER_RADIUS surface, following its rounded corners.
static func strip_box(color: Color, side: Side) -> StyleBoxFlat:
	var sb: StyleBoxFlat = box(Color(color, 0.0), color, 0, CORNER_RADIUS)
	sb.draw_center = false
	sb.set_border_width(side, STRIP_WIDTH)
	return sb


## The one scrim helper: cover `rect` of `item` with `color` (a dialog's dim
## or the Solved veil), with `radius` corners (0 = square).
static func draw_scrim(item: CanvasItem, rect: Rect2, color: Color, radius: int = 0) -> void:
	item.draw_style_box(box(color, color, 0, radius), rect)


## `c` faint (FAINT_ALPHA), for unfilled marks on a fill.
static func faint(c: Color) -> Color:
	return Color(c, FAINT_ALPHA)


## The "today" row fill for `accent`: the accent at ROW_HIGHLIGHT_ALPHA over
## the panel (opaque, so its text contrast can be measured).
static func row_highlight_color(accent: Color) -> Color:
	return palette.panel_bg.blend(Color(accent, ROW_HIGHLIGHT_ALPHA))


## The "today" row box: row_highlight_color() with an accent bar on the left.
static func row_highlight_box(accent: Color) -> StyleBoxFlat:
	var sb: StyleBoxFlat = box(row_highlight_color(accent), accent, 0, RADIUS_SMALL)
	sb.border_width_left = ROW_HIGHLIGHT_BAR
	sb.content_margin_left = 0.0  # the bar doesn't shift the row's cells
	return sb


## The one entry point for every button in the game: makes a Button named
## `node_name` showing `text` and wires it (see wire_button()).
static func make_button(node_name: String, text: String = "", tap: bool = true) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	wire_button(b, tap)
	return b


## Every button (made here, in a scene, or an IconButton) passes through
## this once: it never takes keyboard focus, and it gets the press feedback
## in one place (Stage 10):
## - it shrinks a little while held (press_scale(), easing in and out over
##   PRESS_SECONDS). The shrink is drawn only (the canvas item's transform),
##   never Control.scale, so hit-testing and layout keep the full rect: a
##   held touch that jitters near the edge stays a press. It is back to full
##   size on release, at once when hidden or disabled while held, and never
##   shrinks with reduced_motion;
## - a press plays the tap sound with a light haptic tick (Feedback.cue_tap).
##   `tap` false leaves it out for buttons whose action makes its own sound
##   (the pad digits; Hint, Erase, Undo; the Settings Sound / Vibration
##   choices, which confirm the new state themselves).
## Visual only: never blocks input or touches a game. Wiring a button again
## with another `tap` warns (the first wiring stays).
static func wire_button(b: BaseButton, tap: bool = true) -> void:
	b.focus_mode = Control.FOCUS_NONE
	if b.has_meta(WIRED_META):
		if b.get_meta(TAP_META) != tap:
			push_warning("UiTheme.wire_button: %s already wired with tap = %s" % [b.name, b.get_meta(TAP_META)])
		return
	b.set_meta(WIRED_META, true)
	b.set_meta(TAP_META, tap)
	b.button_down.connect(_press_in.bind(b))
	b.button_up.connect(_press_out.bind(b))
	b.visibility_changed.connect(_press_reset.bind(b))
	b.draw.connect(_press_check.bind(b))
	if tap:
		b.pressed.connect(Feedback.cue_tap)


## Meta set on every button wired by wire_button() (tests check it), and
## whether its press plays the tap sound.
const WIRED_META: StringName = &"ui_wired"
const TAP_META: StringName = &"ui_tap"
## The drawn press scale now and the one it is heading to.
const PRESS_META: StringName = &"ui_press"
const PRESS_TARGET_META: StringName = &"ui_press_target"
const PRESS_TWEEN_META: StringName = &"ui_press_tween"


## The scale of `b` while held: PRESS_SCALE, or less shrink on a large
## control (at most PRESS_MAX_PIXELS off each side).
static func press_scale(b: Control) -> float:
	var longest: float = maxf(1.0, maxf(b.size.x, b.size.y))
	return 1.0 - minf(1.0 - PRESS_SCALE, PRESS_MAX_PIXELS * 2.0 / longest)


## The drawn scale of `b` now (1 = full size) and the one it eases to.
static func drawn_press_scale(b: Control) -> float:
	return b.get_meta(PRESS_META, 1.0)


static func press_target(b: Control) -> float:
	return b.get_meta(PRESS_TARGET_META, 1.0)


static func _press_in(b: BaseButton) -> void:
	if reduced_motion or not is_instance_valid(b):
		return
	_press_to(b, press_scale(b))


static func _press_out(b: BaseButton) -> void:
	if is_instance_valid(b) and (press_target(b) != 1.0 or drawn_press_scale(b) != 1.0):
		_press_to(b, 1.0)


## Back to full size at once (hidden, or disabled while held).
static func _press_reset(b: BaseButton) -> void:
	if is_instance_valid(b) and (press_target(b) != 1.0 or drawn_press_scale(b) != 1.0):
		_kill_press_tween(b)
		b.set_meta(PRESS_TARGET_META, 1.0)
		_set_press(1.0, b)


static func _press_check(b: BaseButton) -> void:
	if b.disabled and (press_target(b) != 1.0 or drawn_press_scale(b) != 1.0):
		_press_reset.call_deferred(b)  # not from inside its own draw


static func _press_to(b: BaseButton, target: float) -> void:
	_kill_press_tween(b)
	b.set_meta(PRESS_TARGET_META, target)
	var from: float = drawn_press_scale(b)
	if reduced_motion or not b.is_inside_tree() or is_equal_approx(from, target):
		_set_press(target, b)
		return
	var tw: Tween = b.create_tween()
	tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_method(_set_press.bind(b), from, target, PRESS_SECONDS)
	b.set_meta(PRESS_TWEEN_META, tw)


static func _kill_press_tween(b: BaseButton) -> void:
	var tw: Variant = b.get_meta(PRESS_TWEEN_META) if b.has_meta(PRESS_TWEEN_META) else null
	if tw is Tween and (tw as Tween).is_valid():
		(tw as Tween).kill()
	if b.has_meta(PRESS_TWEEN_META):
		b.remove_meta(PRESS_TWEEN_META)


## Draw `b` at scale `s` about its centre: only its canvas item's transform
## (Control keeps its own, unscaled, for layout and hit-testing).
static func _set_press(s: float, b: BaseButton) -> void:
	if not is_instance_valid(b):
		return
	b.set_meta(PRESS_META, s)
	var pivot: Vector2 = b.size * 0.5
	var xf: Transform2D = b.get_transform() * Transform2D(0.0, Vector2(s, s), 0.0, pivot * (1.0 - s))
	RenderingServer.canvas_item_set_transform(b.get_canvas_item(), xf)


# --- Motion (Stage 10) ---------------------------------------------------------
# Every duration of the UI's motion lives here. Real time, visual only: none
# of it blocks input, changes a game or touches its clock, and any input
# finishes a transition, the solve burst or the count-up at once.

## The incoming screen fades in from the background (Main).
const TRANSITION_SECONDS: float = 0.22
## The Settings panel fades in.
const PANEL_FADE_SECONDS: float = 0.16
## A held button shrinks to this (see press_scale()), easing over
## PRESS_SECONDS.
const PRESS_SCALE: float = 0.96
const PRESS_MAX_PIXELS: float = 5.0
const PRESS_SECONDS: float = 0.07
## The confetti burst over the board when the Solved panel appears.
const BURST_SECONDS: float = 1.6
## The Solved panel's time counts up from zero over this.
const COUNT_UP_SECONDS: float = 0.7
## Reduced motion: transitions, the burst and the count-up are skipped and
## buttons don't shrink (the completion wave still plays: it leads into the
## panel). Off by default; nothing sets it yet (one switch for a future
## setting or OS flag).
static var reduced_motion: bool = false


## `seconds`, or 0 with reduced motion (skip the animation).
static func motion(seconds: float) -> float:
	return 0.0 if reduced_motion else seconds


## Apply the active palette's normal / hover / pressed / disabled boxes and
## font colours to `button`. `active` gives the "pressed" (highlighted) look
## in every state. Enabled buttons stand at `elevation` (RAISED: a soft
## shadow; CARD for the title cards); a press drops
## the shadow and darkens the fill; a disabled button is recessed (its own
## fill, no border, no shadow, text_disabled), so it never looks usable,
## in dark mode too (enabled buttons there have a lighter border).
static func style_button(button: Button, active: bool = false, elevation: Elevation = Elevation.RAISED) -> void:
	var p: Palette = palette
	if active:
		var on := box(p.button_bg_active, p.button_border_active, 1, CORNER_RADIUS, elevation)
		var down := box(p.button_bg_active.darkened(0.12), p.button_border_active)
		for state: StringName in [&"normal", &"hover", &"disabled"]:
			button.add_theme_stylebox_override(state, on)
		for state: StringName in [&"pressed", &"hover_pressed"]:
			button.add_theme_stylebox_override(state, down)
	else:
		button.add_theme_stylebox_override(&"normal", box(p.button_bg, p.button_border, 1, CORNER_RADIUS,
			elevation))
		button.add_theme_stylebox_override(&"hover", box(p.button_bg_hover, p.button_border, 1, CORNER_RADIUS,
			elevation))
		button.add_theme_stylebox_override(&"pressed", box(p.button_bg_down, p.button_border))
		button.add_theme_stylebox_override(&"hover_pressed", box(p.button_bg_down, p.button_border))
		button.add_theme_stylebox_override(&"disabled", box(p.button_bg_disabled, p.button_bg_disabled, 0))
	button.add_theme_stylebox_override(&"focus", StyleBoxEmpty.new())
	for c: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color"]:
		button.add_theme_color_override(c, p.text_on_active if active else p.text)
	button.add_theme_color_override(&"font_disabled_color", p.text_on_active if active else p.text_disabled)
	if button.has_meta(GEAR_META):
		_make_gear_room(button)


## A text button that leads with a drawn gear (Settings): the text moves
## right by the gear's room and the gear is drawn before it, so the pair is
## centred. Call once; style_button() keeps the room.
static func lead_with_gear(button: Button) -> void:
	button.set_meta(GEAR_META, true)
	_make_gear_room(button)
	button.draw.connect(_draw_gear_lead.bind(button))


const GEAR_META: StringName = &"ui_gear"
## The leading gear's size relative to the font size, and its gap to the
## text.
const GEAR_LEAD_SCALE: float = 0.95
const GEAR_LEAD_GAP: float = 10.0


static func _gear_room(button: Button) -> float:
	return button.get_theme_font_size(&"font_size") * GEAR_LEAD_SCALE + GEAR_LEAD_GAP


static func _make_gear_room(button: Button) -> void:
	var room: float = _gear_room(button)
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		if button.has_theme_stylebox_override(state):
			button.get_theme_stylebox(state).content_margin_left = room


static func _draw_gear_lead(button: Button) -> void:
	var fs: int = button.get_theme_font_size(&"font_size")
	var font: Font = button.get_theme_font(&"font")
	var tw: float = font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var g: float = fs * GEAR_LEAD_SCALE
	var text_left: float = (button.size.x + _gear_room(button) - tw) * 0.5
	var color: Color = button.get_theme_color(&"font_disabled_color" if button.disabled else &"font_color")
	IconButton.draw_gear(button, Vector2(text_left - GEAR_LEAD_GAP - g * 0.5, button.size.y * 0.5), g, color)


## A choice of a segmented control (the Settings panel): `on` is a light
## tint of the primary blue (CHOICE_TINT_ALPHA over the track) with a blue
## edge and the accent text, so the panel's only solid primary is Done; off
## is a plain segment (style_segment).
static func style_choice(button: Button, on: bool) -> void:
	var p: Palette = palette
	if not on:
		style_segment(button, p.button_bg_active, false)
		return
	var fill: Color = p.button_bg.blend(Color(p.button_bg_active, CHOICE_TINT_ALPHA))
	var sb: StyleBoxFlat = box(fill, p.button_bg_active, CHOICE_BORDER, RADIUS_SMALL)
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		button.add_theme_stylebox_override(state, sb)
	button.add_theme_stylebox_override(&"focus", StyleBoxEmpty.new())
	for c: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color",
			&"font_disabled_color"]:
		button.add_theme_color_override(c, p.accent)


## The selected choice's tint and edge (style_choice()).
const CHOICE_TINT_ALPHA: float = 0.16
const CHOICE_BORDER: int = 2


## A segment of a segmented control (the leaderboard's difficulty tabs):
## `on` fills it with `accent` (text_on_accent, or `on_text` when given);
## off it is transparent on the
## track, with a hover tint. `margin_top` / `margin_bottom` (>= 0) place the
## text (room for the pip meter under it).
static func style_segment(button: Button, accent: Color, on: bool, margin_top: float = -1.0,
		margin_bottom: float = -1.0, on_text: Color = Color(0, 0, 0, 0)) -> void:
	var p: Palette = palette
	var clear := Color(p.button_bg_hover, 0.0)
	if on:
		var fill := box(accent, accent, 0, RADIUS_SMALL, Elevation.RAISED)
		for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
			button.add_theme_stylebox_override(state, fill)
	else:
		button.add_theme_stylebox_override(&"normal", box(clear, clear, 0, RADIUS_SMALL))
		button.add_theme_stylebox_override(&"hover", box(p.button_bg_hover, p.button_bg_hover, 0, RADIUS_SMALL))
		button.add_theme_stylebox_override(&"pressed", box(p.button_bg_down, p.button_bg_down, 0, RADIUS_SMALL))
		button.add_theme_stylebox_override(&"hover_pressed", box(p.button_bg_down, p.button_bg_down, 0,
			RADIUS_SMALL))
		button.add_theme_stylebox_override(&"disabled", box(clear, clear, 0, RADIUS_SMALL))
	button.add_theme_stylebox_override(&"focus", StyleBoxEmpty.new())
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		var sb := button.get_theme_stylebox(state) as StyleBoxFlat
		sb.content_margin_top = margin_top
		sb.content_margin_bottom = margin_bottom
	for c: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color",
			&"font_disabled_color"]:
		button.add_theme_color_override(c, (on_text if on_text.a > 0.0 else p.text_on_accent) if on else p.text)
