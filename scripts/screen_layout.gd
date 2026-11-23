class_name ScreenLayout
extends RefCounted
## Which layout the screens use and the sizes that go with it (PLAN.md
## "Phones"). Pure data and math: no nodes, so it can be unit-tested.
##
## - Orientation comes from the window's shape: LANDSCAPE when width >=
##   height (the 1280x720 design canvas), PORTRAIT otherwise (540x960). Main
##   switches the root's content_scale_size to design_size(); the stretch
##   stays canvas_items + expand, so the canvas grows along the longer side
##   (a 20:9 phone gets 540x1200 or 1600x720).
## - `touch` (DisplayServer.is_touchscreen_available(), injectable in Main)
##   switches landscape to the touch sizes and touch wording ("Tap ...").
##   Desktop landscape (no touch) uses the original sizes unchanged:
##   min_font() and min_target() are 0 there.
## - `key_hints` (false on phones and tablets: OS feature "mobile";
##   injectable in Main) shows the lines that only list keyboard keys. A
##   touchscreen laptop has touch and key hints.
## - `insets` keep content inside the display safe area (notch, rounded
##   corners, gesture bar), in canvas units. Backgrounds still fill the whole
##   screen. Zero on desktop.
##
## Screens take one through apply_layout() and keep using it when they are
## resized; content_rect() gives the safe part of a screen-sized rect.

enum Mode { LANDSCAPE, PORTRAIT }

## Design canvases (content_scale_size) per orientation.
const LANDSCAPE_DESIGN: Vector2i = Vector2i(1280, 720)
const PORTRAIT_DESIGN: Vector2i = Vector2i(540, 960)

## Portrait: no text below this many canvas units (~12 dp on the reference
## phone), and every tap target at least PORTRAIT_MIN_TARGET (~43 dp).
const PORTRAIT_MIN_FONT: int = 16
const PORTRAIT_MIN_TARGET: float = 56.0
## Landscape on a touch device (1 unit is ~0.57 dp there).
const TOUCH_MIN_FONT: int = 20
const TOUCH_MIN_TARGET: float = 64.0
## A safe-area inset larger than this share of the canvas side is ignored
## (a bogus safe area must not squeeze the layout to nothing).
const MAX_INSET_SHARE: float = 0.25
## Space between portrait content and the safe area's sides (every screen).
const PORTRAIT_MARGIN: float = 12.0

var orientation: Mode = Mode.LANDSCAPE
var touch: bool = false
var key_hints: bool = true
## Safe-area insets in canvas units: x = left, y = top, z = right, w = bottom.
var insets: Vector4 = Vector4.ZERO


func _init(p_orientation: Mode = Mode.LANDSCAPE, p_touch: bool = false,
		p_insets: Vector4 = Vector4.ZERO, p_key_hints: bool = true) -> void:
	orientation = p_orientation
	touch = p_touch
	insets = p_insets
	key_hints = p_key_hints


## LANDSCAPE for a window at least as wide as it is tall, else PORTRAIT. A
## degenerate (empty) size counts as landscape.
static func orientation_for(window_size: Vector2i) -> Mode:
	return Mode.PORTRAIT if window_size.y > window_size.x and window_size.x > 0 \
			else Mode.LANDSCAPE


static func design_size(o: Mode) -> Vector2i:
	return PORTRAIT_DESIGN if o == Mode.PORTRAIT else LANDSCAPE_DESIGN


## Insets (left, top, right, bottom) in canvas units for a safe area given in
## window pixels. An empty `safe_px` means the whole window is safe. The
## canvas_items stretch scales uniformly, so one factor converts both axes.
static func insets_for(window_size: Vector2i, canvas_size: Vector2, safe_px: Rect2i) -> Vector4:
	if safe_px.size.x <= 0 or safe_px.size.y <= 0 or window_size.x <= 0 or window_size.y <= 0:
		return Vector4.ZERO
	var k: float = canvas_size.x / float(window_size.x)
	var safe: Rect2i = safe_px.intersection(Rect2i(Vector2i.ZERO, window_size))
	if safe.size.x <= 0 or safe.size.y <= 0:
		return Vector4.ZERO
	var out := Vector4(safe.position.x, safe.position.y, window_size.x - safe.end.x,
		window_size.y - safe.end.y) * k
	var cap := Vector2(canvas_size.x, canvas_size.y) * MAX_INSET_SHARE
	return Vector4(_inset(out.x, cap.x), _inset(out.y, cap.y), _inset(out.z, cap.x), _inset(out.w, cap.y))


static func _inset(v: float, cap: float) -> float:
	return 0.0 if v <= 0.0 or v > cap else ceilf(v)


func is_portrait() -> bool:
	return orientation == Mode.PORTRAIT


## Landscape on a touch device: the bigger touch sizes.
func is_touch_landscape() -> bool:
	return touch and orientation == Mode.LANDSCAPE


## Lines that only list keyboard keys are shown (not on phones / tablets).
func shows_key_hints() -> bool:
	return key_hints


## Smallest text allowed in this layout (0 = no rule: desktop landscape).
func min_font() -> int:
	if is_portrait():
		return PORTRAIT_MIN_FONT
	return TOUCH_MIN_FONT if touch else 0


## Smallest tap target side allowed in this layout (0 = no rule).
func min_target() -> float:
	if is_portrait():
		return PORTRAIT_MIN_TARGET
	return TOUCH_MIN_TARGET if touch else 0.0


## `base` raised to this layout's minimum text size.
func font(base: int) -> int:
	return maxi(base, min_font())


## `base` raised to this layout's minimum tap target.
func target(base: float) -> float:
	return maxf(base, min_target())


## `base` with both sides raised to the minimum tap target.
func target_size(base: Vector2) -> Vector2:
	return Vector2(target(base.x), target(base.y))


## The safe part of `full` (a screen's own rect).
func content_rect(full: Rect2) -> Rect2:
	return full.grow_individual(-insets.x, -insets.y, -insets.z, -insets.w)


func equals(other: ScreenLayout) -> bool:
	return other != null and other.orientation == orientation and other.touch == touch \
			and other.insets == insets and other.key_hints == key_hints
