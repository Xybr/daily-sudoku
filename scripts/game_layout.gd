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
## centred on the buttons (desktop, unchanged since Stage 5).
##
## Touch landscape (phones): a header row (Back, the title, Pause) spans the
## content, its ends aligned with the board's left edge and the column's
## right edge; under it the board (as tall as the rest of the height allows)
## and the column: HUD, a larger pad, and the Hint / Erase / Undo row, whose
## bottom lines up with the board's. The content block is centred in the
## safe area.
##
## Portrait: the frame is the safe area. A top bar (square Back, centred
## title, square Pause) at
## the top; the HUD, the board at full width and the 3x3 pad with
## Hint / Erase / Undo as a fourth column (a wider gap before it) sit together
## at the bottom, near the thumb: the HUD HUD_BOARD_GAP above the board,
## the pad BOARD_PAD_GAP below it; leftover height first makes the pad rows
## taller (up to PAD_ROW_MAX), then widens the HUD band above its content.
## The pad block is as wide as the board. Board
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
# Touch landscape (header row over the board and the column).
## Between the header row and the board / column.
const T_HEADER_GAP: float = 14.0
## Between the board and the column.
const T_COLUMN_GAP: float = 44.0
## Between Back / Pause and the title in the header.
const T_TITLE_INSET: float = 18.0
## Largest pad button (the pad fills the column's height up to this).
const T_PAD_BUTTON_MAX: float = 128.0

# Portrait.
const MARGIN: float = ScreenLayout.PORTRAIT_MARGIN
const GAP: float = 8.0
const PAD_GAP: float = 8.0
## Between the pad and the Hint / Erase / Undo column (a near miss on 3, 6
## or 9 mustn't cost a hint).
const ACTIONS_GAP: float = 18.0
## Pad rows grow up to this with leftover height (taller buttons rather
## than empty space).
const PAD_ROW_MAX: float = 140.0
## Between the HUD and the board, and between the board and the pad.
const HUD_BOARD_GAP: float = 20.0
const BOARD_PAD_GAP: float = 18.0
## The board leaves the pad rows at least this high when it can do so with
## cells still at the tap target (a wide portrait screen would otherwise
## give the board everything and the pad 56-unit rows).
const PAD_ROW_PREFERRED: float = 76.0
## Pad buttons are at most this many times as wide as tall (on a wide
## portrait screen the pad block is narrower than the board, centred);
## otherwise the pad block (digits and actions) is as wide as the board.
const PAD_MAX_ASPECT: float = 1.75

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
## Portrait: the HUD uses the large timer (compute() got `hud_min_large`
## and the board still has its full width with it).
var large_timer: bool = false
var actions_gap: float = L_COLUMN_GAP


## `full`: the screen's rect; `layout`: orientation, touch and insets;
## `title_h`: the title label's minimum height; `hud_min`: the HUD box's
## minimum size (both measured from their fonts by the caller); `with_actions`:
## the Hint / Erase / Undo buttons are shown (not in REVIEW);
## `hud_min_large`: portrait only, the HUD's minimum size with the large
## timer (zero = no large timer): it is used when the board still gets its
## full width with it (`large_timer`), else `hud_min`.
static func compute(full: Rect2, layout: ScreenLayout, title_h: float, hud_min: Vector2,
		with_actions: bool = true, hud_min_large: Vector2 = Vector2.ZERO) -> GameLayout:
	var area: Rect2 = layout.content_rect(full)
	if layout.is_portrait():
		if hud_min_large.y > 0.0:
			var big: GameLayout = _portrait(area, layout, hud_min_large.y, with_actions)
			if big.board.size.x >= area.size.x - MARGIN * 2.0 - 0.5:
				big.large_timer = true
				return big
		return _portrait(area, layout, hud_min.y, with_actions)
	return _landscape(area, layout, title_h, hud_min)


static func _landscape(area: Rect2, layout: ScreenLayout, title_h: float, hud_min: Vector2) -> GameLayout:
	if layout.touch:
		return _touch_landscape(area, layout, title_h, hud_min)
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


## Touch landscape: header row, then the board beside the column (see the
## class docs). Content spans x L_SIDE_X .. the column's right edge and y
## L_SIDE_X .. LANDSCAPE_FRAME.y - L_SIDE_X inside the frame.
static func _touch_landscape(area: Rect2, layout: ScreenLayout, title_h: float, hud_min: Vector2) -> GameLayout:
	var g := GameLayout.new()
	var m: float = L_SIDE_X
	var bar: float = layout.target(UiTheme.HUD_BUTTON_SIZE.y)
	var top: float = m + bar + T_HEADER_GAP
	var side: float = LANDSCAPE_FRAME.y - m - top
	g.board = Rect2(m, top, side, side)
	g.pad_gap = UiTheme.PAD_GAP
	g.actions_gap = UiTheme.PAD_GAP
	var actions_h: float = layout.target(UiTheme.ACTION_BUTTON_HEIGHT)
	var hud_h: float = hud_min.y
	# The pad takes the column's remaining height (square buttons).
	var pad_h: float = side - hud_h - actions_h - L_COLUMN_GAP * 2.0
	var button: float = floorf(minf((pad_h - g.pad_gap * 2.0) / 3.0, T_PAD_BUTTON_MAX))
	g.pad_button = Vector2(button, button)
	var column_w: float = button * 3.0 + g.pad_gap * 2.0
	var cx: float = g.board.end.x + T_COLUMN_GAP
	g.actions = Rect2(cx, g.board.end.y - actions_h, column_w, actions_h)
	g.pad = Rect2(cx, g.actions.position.y - L_COLUMN_GAP - column_w, column_w, column_w)
	g.hud = Rect2(cx, top, maxf(column_w, hud_min.x), g.pad.position.y - L_COLUMN_GAP - top)
	var right: float = maxf(g.pad.end.x, g.hud.end.x)
	g.back = Rect2(m, m, bar, bar)
	g.pause = Rect2(right - bar, m, bar, bar)
	var tx: float = g.back.end.x + T_TITLE_INSET
	g.title = Rect2(tx, m, g.pause.position.x - T_TITLE_INSET - tx, maxf(bar, title_h))

	var content_w: float = right - m
	var content_h: float = LANDSCAPE_FRAME.y - m * 2.0
	g.frame_scale = minf(1.0, minf((area.size.x - m * 2.0) / content_w, (area.size.y - m * 2.0) / content_h))
	var s: float = g.frame_scale
	# Centre the content block (m .. right) in the safe area.
	var x: float = area.get_center().x - (m + right) * 0.5 * s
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
	var avail: float = bottom - y - hud_h - HUD_BOARD_GAP - BOARD_PAD_GAP  # board + pad
	var side: float = floorf(clampf(avail - pad_min, minf(target * 9.0, w), w))
	# Leftover height makes the pad rows taller (up to PAD_ROW_MAX); only
	# what is left after that widens the HUD band, whose content sits at
	# its bottom, HUD_BOARD_GAP above the board.
	var pad_h: float = minf(maxf(avail - side, 0.0), PAD_ROW_MAX * 3.0 + PAD_GAP * 2.0)
	var extra: float = maxf(0.0, avail - side - pad_h)
	g.hud = Rect2(x0, y, w, hud_h + floorf(extra))
	y += g.hud.size.y + HUD_BOARD_GAP
	g.board = Rect2(x0 + floorf((w - side) * 0.5), y, side, side)
	y += side + BOARD_PAD_GAP

	g.pad_gap = PAD_GAP
	g.actions_gap = PAD_GAP
	var row_h: float = floorf((pad_h - PAD_GAP * 2.0) / 3.0)
	var columns: float = 4.0 if with_actions else 3.0
	# The pad block (digits and actions) is as wide as the board.
	var spare_w: float = side - PAD_GAP * 2.0 - (ACTIONS_GAP if with_actions else 0.0)
	var col_w: float = floorf(minf(spare_w / columns, row_h * PAD_MAX_ASPECT))
	g.pad_button = Vector2(col_w, row_h)
	var pad_w: float = col_w * 3.0 + PAD_GAP * 2.0
	var block_w: float = pad_w + (ACTIONS_GAP + col_w if with_actions else 0.0)
	var px: float = g.board.position.x + floorf((side - block_w) * 0.5)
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
