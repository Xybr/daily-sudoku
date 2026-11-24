class_name GameLayout
extends RefCounted
## Where the game screen's parts go, for one ScreenLayout and screen size.
## Pure: rects only, no nodes (GameScreen applies them). Every rect except
## `frame` is relative to the frame's top-left corner; the frame is drawn at
## `frame_scale` (1 except in a landscape safe area too narrow for the
## design).
##
## Landscape: the original 1280x720 design. Its content (Back to Pause) is
## centred in the safe area and clamped inside it: the square Back button
## top left, the 612 board, a right column with the title, the HUD (time
## row, review line, stats), the pad and the
## Hint / Erase / Undo row, and the square Pause button just right of the
## column. Back, the title and Pause share the top row (L_TOP), the title
## centred on the buttons. On a touch device the buttons grow to the touch
## target (the pad moves up to make room for the taller action row) and the
## HUD may widen into the free space on its right.
##
## Portrait: the frame is the safe area. A top bar (square Back, centred
## title, square Pause) at
## the top; the HUD, the board at full width and the 3x3 pad with
## Hint / Erase / Undo as a fourth column (a wider gap before it) sit together
## at the bottom, near the thumb, with any spare height above them. Board
## cells keep the tap target before the pad rows do (pad rows prefer
## PAD_ROW_PREFERRED, then shrink). Pad buttons are never
## wider than PAD_MAX_ASPECT times their height (a wide portrait screen
## centres a narrower pad block). Without the action column (REVIEW) the pad
## is centred alone.

# Landscape design (1280x720 frame).
const LANDSCAPE_FRAME: Vector2 = Vector2(1280.0, 720.0)
## Top of the board, Back and the right column; bottom of the column.
const L_TOP: float = 54.0
const L_BOTTOM: float = 666.0
const L_SIDE_X: float = 18.0
const L_BOARD_X: float = 138.0
const L_COLUMN_X: float = 818.0
## Space between the title and the HUD, and around the pad.
const L_TITLE_GAP: float = 6.0
const L_COLUMN_GAP: float = 12.0

# Portrait.
const MARGIN: float = ScreenLayout.PORTRAIT_MARGIN
const GAP: float = 8.0
const PAD_GAP: float = 8.0
## Between the pad and the Hint / Erase / Undo column (a near miss on 3, 6
## or 9 mustn't cost a hint).
const ACTIONS_GAP: float = 18.0
const PAD_ROW_MAX: float = 112.0
## The board leaves the pad rows at least this high when it can do so with
## cells still at the tap target (a wide portrait screen would otherwise
## give the board everything and the pad 56-unit rows).
const PAD_ROW_PREFERRED: float = 76.0
const PAD_MAX_ASPECT: float = 1.5

var frame: Rect2
var frame_scale: float = 1.0
var back: Rect2
## Pause / Resume (a square symbol button on the title row).
var pause: Rect2
var title: Rect2
## Time row, review line and stats (a VBox).
var hud: Rect2
## The board (square) and everything over it (pause cover, Solved panel).
var board: Rect2
var pad: Rect2
var pad_button: Vector2
var pad_gap: float
## Hint / Erase / Undo; a column (vertical) in portrait, a row in landscape.
var actions: Rect2
var actions_vertical: bool = false
var actions_gap: float = L_COLUMN_GAP


## `full`: the screen's rect; `layout`: orientation, touch and insets;
## `title_h`: the title label's minimum height; `hud_min`: the HUD box's
## minimum size (both measured from their fonts by the caller); `with_actions`:
## the Hint / Erase / Undo buttons are shown (not in REVIEW).
static func compute(full: Rect2, layout: ScreenLayout, title_h: float, hud_min: Vector2,
		with_actions: bool = true) -> GameLayout:
	var area: Rect2 = layout.content_rect(full)
	if layout.is_portrait():
		return _portrait(area, layout, hud_min.y, with_actions)
	return _landscape(area, layout, title_h, hud_min)


static func _landscape(area: Rect2, layout: ScreenLayout, title_h: float, hud_min: Vector2) -> GameLayout:
	var g := GameLayout.new()
	var side_h: float = layout.target(UiTheme.HUD_BUTTON_SIZE.y)
	g.back = Rect2(L_SIDE_X, L_TOP, side_h, side_h)
	g.board = Rect2(L_BOARD_X, L_TOP, UiTheme.BOARD_SIZE, UiTheme.BOARD_SIZE)
	var column_w: float = UiTheme.PAD_BUTTON_SIZE * 3.0 + UiTheme.PAD_GAP * 2.0
	var actions_h: float = layout.target(UiTheme.ACTION_BUTTON_HEIGHT)
	g.actions = Rect2(L_COLUMN_X, L_BOTTOM - actions_h, column_w, actions_h)
	g.actions_gap = UiTheme.PAD_GAP
	g.pad_button = Vector2(UiTheme.PAD_BUTTON_SIZE, UiTheme.PAD_BUTTON_SIZE)
	g.pad_gap = UiTheme.PAD_GAP
	g.pad = Rect2(L_COLUMN_X, g.actions.position.y - L_COLUMN_GAP - column_w, column_w, column_w)
	var row_h: float = maxf(title_h, side_h)
	g.title = Rect2(L_COLUMN_X, L_TOP, column_w, row_h)
	g.pause = Rect2(L_COLUMN_X + column_w + L_COLUMN_GAP, L_TOP, side_h, side_h)
	var hud_y: float = L_TOP + row_h + L_TITLE_GAP
	g.hud = Rect2(L_COLUMN_X, hud_y, maxf(column_w, hud_min.x), g.pad.position.y - L_COLUMN_GAP - hud_y)

	# Centre the content (Back .. the right column) in the safe area, then
	# keep it inside; shrink it only if it can't fit at all.
	# Content spans x L_SIDE_X .. `right` and y L_TOP .. L_BOTTOM; keep it
	# L_SIDE_X from the safe area's sides (and its top and bottom).
	var right: float = maxf(maxf(g.pad.end.x, g.hud.end.x), g.pause.end.x)
	var content_w: float = right - L_SIDE_X
	var content_h: float = L_BOTTOM - L_TOP
	g.frame_scale = minf(1.0, minf((area.size.x - L_SIDE_X * 2.0) / content_w,
		(area.size.y - L_SIDE_X * 2.0) / content_h))
	var s: float = g.frame_scale
	var lo: float = area.position.x + L_SIDE_X - L_SIDE_X * s
	var hi: float = area.end.x - L_SIDE_X - right * s
	var x: float = clampf(area.get_center().x - LANDSCAPE_FRAME.x * 0.5 * s, lo, maxf(lo, hi))
	var y: float = area.get_center().y - LANDSCAPE_FRAME.y * 0.5 * s
	g.frame = Rect2(Vector2(x, y), LANDSCAPE_FRAME)
	return g


static func _portrait(area: Rect2, layout: ScreenLayout, hud_h: float, with_actions: bool) -> GameLayout:
	var g := GameLayout.new()
	g.frame = area
	var w: float = area.size.x - MARGIN * 2.0
	var x0: float = MARGIN
	var y: float = MARGIN
	var bar_h: float = layout.target(UiTheme.HUD_BUTTON_SIZE.y)
	g.back = Rect2(x0, y, bar_h, bar_h)
	g.pause = Rect2(x0 + w - bar_h, y, bar_h, bar_h)
	g.title = Rect2(x0 + bar_h + GAP, y, w - (bar_h + GAP) * 2.0, bar_h)
	y += bar_h + GAP

	# Below the top bar: HUD, board, pad. Board cells keep the tap target
	# first; the pad gets three rows of tap targets when there is room.
	var target: float = layout.target(0.0)
	var pad_min: float = maxf(target, PAD_ROW_PREFERRED) * 3.0 + PAD_GAP * 2.0
	var bottom: float = area.size.y - MARGIN
	var avail: float = bottom - y - hud_h - GAP - GAP  # board + pad
	var side: float = floorf(clampf(avail - pad_min, minf(target * 9.0, w), w))
	var pad_h: float = minf(maxf(avail - side, 0.0), PAD_ROW_MAX * 3.0 + PAD_GAP * 2.0)
	var extra: float = maxf(0.0, avail - side - pad_h)
	y += floorf(extra)  # spare height goes above the HUD
	g.hud = Rect2(x0, y, w, hud_h)
	y += hud_h + GAP
	g.board = Rect2(x0 + floorf((w - side) * 0.5), y, side, side)
	y += side + GAP

	g.pad_gap = PAD_GAP
	g.actions_gap = PAD_GAP
	var row_h: float = floorf((pad_h - PAD_GAP * 2.0) / 3.0)
	var columns: float = 4.0 if with_actions else 3.0
	var spare_w: float = w - PAD_GAP * 2.0 - (ACTIONS_GAP if with_actions else 0.0)
	var col_w: float = floorf(minf(spare_w / columns, row_h * PAD_MAX_ASPECT))
	g.pad_button = Vector2(col_w, row_h)
	var pad_w: float = col_w * 3.0 + PAD_GAP * 2.0
	var block_w: float = pad_w + (ACTIONS_GAP + col_w if with_actions else 0.0)
	var px: float = x0 + floorf((w - block_w) * 0.5)
	g.pad = Rect2(px, y, pad_w, row_h * 3.0 + PAD_GAP * 2.0)
	g.actions = Rect2(px + pad_w + ACTIONS_GAP, y, col_w, g.pad.size.y)
	g.actions_vertical = true
	return g


## Every rect that holds a control, by name (for tests and checks).
func parts() -> Dictionary:
	return {
		"back": back, "pause": pause, "title": title, "hud": hud, "board": board, "pad": pad,
		"actions": actions,
	}
