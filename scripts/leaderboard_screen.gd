class_name LeaderboardScreen
extends Control
## The leaderboard: a tab per difficulty (Easy to Grandmaster), the selected difficulty's
## streak (Leaderboard.streak(): days in a row with a result, current and
## best), and that difficulty's best Leaderboard.TOP_N results across all
## days (rank, date, score, time, mistakes, hints). One player plays each
## daily once, so there is no per-day view and no names. Dates are short
## ("11/23", day first outside US-style regions; the year is added when it
## isn't today's). One entry can be highlighted (the result just saved); if
## it is below the top N, a footer gives its rank. An empty tab says so.
##
## Keys (while visible; a hint line at the bottom lists them): Esc back;
## Tab / Shift+Tab and Down / Up next / previous difficulty tab (wrapping);
## 1-5 pick a tab. The selected tab shows the active look, which is the
## keyboard selection here. Buttons never take Godot keyboard focus.
##
## Tabs: one segmented control (a raised track holding five segments), each
## segment showing the difficulty's name over its 1-5 pip meter; the
## selected one is filled with the difficulty's accent. Landscape segments
## are equal; portrait segments are as wide as their names plus an equal
## share of the spare width, so all five fit one row at 540.
##
## Columns: when no shown row has a penalty, the table is just #, Date and
## the time (Score and Time are equal then, and the penalty columns would be
## all zeros); the Score column is titled "Time". Otherwise landscape shows
## #, Date, Score, Time, Mistakes, Hints (a dash for none) and portrait #,
## Date, Score, Time and Penalty ("+1:30", or a dash for none). Times use
## tabular figures.
##
## Layout (apply_layout()): landscape is a 720-tall block centred vertically
## with Back at its top left. Portrait fits 540 wide without smaller text:
## the block starts at the top. Content stays inside the safe area. On phones
## and tablets the key hint line is hidden.

signal back_requested

## Column widths (0 = not shown in that layout), with penalties shown.
const COLUMN_WIDTHS: Array[float] = [56.0, 120.0, 110.0, 110.0, 110.0, 80.0, 0.0]
const PORTRAIT_COLUMN_WIDTHS: Array[float] = [44.0, 96.0, 110.0, 110.0, 0.0, 0.0, 112.0]
## When no shown row has a penalty: #, Date and the time only.
const CLEAN_COLUMN_WIDTHS: Array[float] = [80.0, 180.0, 180.0, 0.0, 0.0, 0.0, 0.0]
const PORTRAIT_CLEAN_COLUMN_WIDTHS: Array[float] = [64.0, 160.0, 160.0, 0.0, 0.0, 0.0, 0.0]
const COLUMN_TITLES: Array[String] = ["#", "Date", "Score", "Time", "Mistakes", "Hints", "Penalty"]
const DATE_COLUMN: int = 1
const SCORE_COLUMN: int = 2
## Portrait only: the penalty time ("+1:30", a dash for none).
const PENALTY_COLUMN: int = 6
## Columns holding times (tabular figures).
const TIME_COLUMNS: Array[int] = [2, 3, 6]
const NO_PENALTY: String = "—"

# Landscape: a block centred vertically (offsets from the safe area's
# middle). Back sits on the title row at the tab track's left edge.
const BLOCK_TOP: float = -340.0
const BLOCK_BOTTOM: float = 344.0
# Portrait: space from the safe area's edges; Back beside the title.
const PORTRAIT_MARGIN: float = ScreenLayout.PORTRAIT_MARGIN
# Controls (raised to the layout's tap target).
## A landscape segment (portrait segments fit their names).
const TAB_SIZE: Vector2 = Vector2(156.0, 50.0)
## Space between the track's edge and the segments, and between segments.
const TRACK_PADDING: float = 4.0
## Portrait segment text (the min portrait size is 16).
const PORTRAIT_TAB_FONT_SIZE: int = 18
## Space between a segment's name and its pip meter.
const TAB_PIP_GAP: float = 6.0
## Portrait table rows (taller; the landscape block has no spare height).
const PORTRAIT_ROW_HEIGHT: float = 44.0
## Height of the streak line (raised to the tap target like the old day row,
## so the block keeps its rhythm).
const STREAK_HEIGHT: float = 44.0
# Spacing.
const BLOCK_GAP: int = 12
const KEYS_TEXT: String = "Tab, Up / Down or 1-5: difficulty  ·  Esc: back"

var board: Leaderboard
var today: String = ""
var difficulty: int = Daily.Difficulty.EASY
var highlight: Leaderboard.Entry = null
## The entries on show, best first.
var shown: Array[Leaderboard.Entry] = []

## The square "<" Back button (same as the game screen's).
var back_button: IconButton
var tab_buttons: Array[Button] = []
## "Streak: 3 in a row  ·  Best: 7" for the selected difficulty.
var streak_label: Label
var empty_label: Label
## "Your result: #n" when the highlighted entry is below the top N.
var footer_label: Label
## The keys hint at the bottom.
var keys_label: Label
## Orientation, touch and safe area (see apply_layout()).
var layout: ScreenLayout = ScreenLayout.new()
## Row panels (TOP_N), and their cell labels.
var rows: Array[PanelContainer] = []
var row_cells: Array[Array] = []

var _background: ColorRect
var _title: Label
var _header_cells: Array[Label] = []
var _table: PanelContainer
var _column: VBoxContainer
## The segmented control: a raised track holding the segments.
var _tabs_track: PanelContainer
var _tabs_row: HBoxContainer
## Per tab: its pip meter.
var _tab_pips: Array[DifficultyPips] = []
## Segment text margins (top, bottom) placing the name over its pips.
var _tab_margins: Vector2 = Vector2(-1.0, -1.0)
## The header and row lines of the table (their height follows the layout).
var _lines: Array[HBoxContainer] = []
## Portrait: "Best 05:00 · Average 07:12 · 11 solved" for the difficulty, in a
## card under the table.
var summary: Label
var _summary_card: PanelContainer
## No shown row has a penalty (the compact columns are used).
var _clean: bool = true


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	_background = ColorRect.new()
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_background)

	# Back and the block are placed by _relayout().
	back_button = IconButton.new()
	back_button.name = "BackButton"
	UiTheme.wire_button(back_button)
	back_button.set_symbol(IconButton.Icon.BACK, "Back")
	add_child(back_button)
	back_button.pressed.connect(go_back)

	# In landscape a 720-tall block centred vertically, so a taller window
	# ("expand" aspect) doesn't leave the table stuck to the top; rows below
	# it don't move when a tab has fewer results.
	var column := VBoxContainer.new()
	column.anchor_left = 0.0
	column.anchor_right = 1.0
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", BLOCK_GAP)
	add_child(column)
	_column = column
	# Keep Back above the column so the column never eats its clicks.
	move_child(back_button, -1)

	_title = Label.new()
	_title.text = "Leaderboard"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override(&"font_size", UiTheme.SCREEN_TITLE_FONT_SIZE - 4)
	_title.add_theme_font_override(&"font", UiTheme.display_font())
	column.add_child(_title)

	var tabs_center := CenterContainer.new()
	tabs_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(tabs_center)
	_tabs_track = PanelContainer.new()
	_tabs_track.name = "TabsTrack"
	_tabs_track.mouse_filter = Control.MOUSE_FILTER_STOP
	tabs_center.add_child(_tabs_track)
	var tabs := HBoxContainer.new()
	tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tabs.add_theme_constant_override(&"separation", int(TRACK_PADDING))
	_tabs_track.add_child(tabs)
	_tabs_row = tabs
	for d: int in Daily.DIFFICULTIES:
		var b: Button = _button("Tab" + Daily.display_name(d), Daily.display_name(d), tabs)
		b.pressed.connect(select_difficulty.bind(d))
		tab_buttons.append(b)
		var pips := DifficultyPips.new()
		pips.name = "Pips"
		pips.difficulty = d
		b.add_child(pips)
		_tab_pips.append(pips)

	streak_label = Label.new()
	streak_label.name = "StreakLabel"
	streak_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	streak_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	column.add_child(streak_label)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(center)
	_table = PanelContainer.new()
	center.add_child(_table)
	var table := VBoxContainer.new()
	table.add_theme_constant_override(&"separation", 0)
	_table.add_child(table)
	var header: Array[Label] = _make_row(table)
	_header_cells = header
	for i in Leaderboard.TOP_N:
		var panel := PanelContainer.new()
		panel.name = "Row%d" % (i + 1)
		table.add_child(panel)
		rows.append(panel)
		row_cells.append(_make_row(panel))
	empty_label = Label.new()
	empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	empty_label.custom_minimum_size.y = UiTheme.TABLE_ROW_HEIGHT * 3.0
	empty_label.add_theme_font_size_override(&"font_size", UiTheme.TABLE_FONT_SIZE)
	table.add_child(empty_label)
	footer_label = Label.new()
	footer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer_label.custom_minimum_size.y = UiTheme.TABLE_ROW_HEIGHT
	footer_label.add_theme_font_size_override(&"font_size", UiTheme.TABLE_FONT_SIZE)
	table.add_child(footer_label)
	_summary_card = PanelContainer.new()
	_summary_card.name = "Summary"
	_summary_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_summary_card)
	summary = Label.new()
	summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	summary.add_theme_font_override(&"font", UiTheme.numeric_font())
	_summary_card.add_child(summary)
	keys_label = Label.new()
	keys_label.text = KEYS_TEXT
	keys_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	keys_label.add_theme_font_size_override(&"font_size", UiTheme.CARD_DETAIL_FONT_SIZE)
	column.add_child(keys_label)

	UiTheme.notifier.palette_changed.connect(_apply_theme)
	_apply_theme()
	resized.connect(_relayout)
	_tabs_track.item_rect_changed.connect(_place_back)
	_title.item_rect_changed.connect(_place_back)
	_relayout()


## Use `p_layout` (orientation, touch sizes, safe area) from now on.
func apply_layout(p_layout: ScreenLayout) -> void:
	layout = p_layout
	_relayout()


## Sizes and placement for the layout (see the class docs).
func _relayout() -> void:
	if not is_node_ready():
		return
	var portrait: bool = layout.is_portrait()
	var area: Rect2 = layout.content_rect(Rect2(Vector2.ZERO, size))
	var back_side: float = layout.target(UiTheme.HUD_BUTTON_SIZE.y)
	var back_size := Vector2(back_side, back_side)
	if portrait:
		# The block starts at the top of the safe area, Back beside the title.
		_column.anchor_top = 0.0
		_column.anchor_bottom = 1.0
		_column.offset_top = area.position.y + PORTRAIT_MARGIN
		_column.offset_bottom = area.end.y - size.y - PORTRAIT_MARGIN
	else:
		# A 720-tall block centred in the safe area (Back 24 px from its top).
		var mid: float = area.get_center().y - size.y * 0.5
		_column.anchor_top = 0.5
		_column.anchor_bottom = 0.5
		_column.offset_top = mid + BLOCK_TOP
		_column.offset_bottom = mid + BLOCK_BOTTOM
	var side: float = PORTRAIT_MARGIN if portrait else 0.0
	_column.offset_left = area.position.x + side
	_column.offset_right = area.end.x - size.x - side
	# The title row is the header: as tall as Back, which sits on it at the
	# tab track's left edge (placed by _place_back() once the column sorts).
	_title.custom_minimum_size.y = back_size.y
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	back_button.size = back_size
	back_button.custom_minimum_size = back_size
	for line: HBoxContainer in _lines:
		line.custom_minimum_size.y = PORTRAIT_ROW_HEIGHT if portrait else UiTheme.TABLE_ROW_HEIGHT
	summary.add_theme_font_size_override(&"font_size", layout.font(UiTheme.NAV_FONT_SIZE - 2))
	_size_tabs(area.size.x - side * 2.0)
	streak_label.add_theme_font_size_override(&"font_size", layout.font(UiTheme.NAV_FONT_SIZE))
	streak_label.custom_minimum_size.y = layout.target(STREAK_HEIGHT)
	var wrap: TextServer.AutowrapMode = TextServer.AUTOWRAP_WORD_SMART if portrait else TextServer.AUTOWRAP_OFF
	for l: Label in [empty_label, footer_label, keys_label]:
		l.autowrap_mode = wrap
	keys_label.add_theme_font_size_override(&"font_size", layout.font(UiTheme.CARD_DETAIL_FONT_SIZE))
	keys_label.visible = layout.shows_key_hints()
	refresh()
	_place_back.call_deferred()


## Back on the header row: its left edge on the tab track's, centred on the
## title (after the containers have placed them).
func _place_back() -> void:
	if not is_node_ready():
		return
	var to_local: Transform2D = get_global_transform().affine_inverse()
	var track: Rect2 = to_local * _tabs_track.get_global_rect()
	var title: Rect2 = to_local * _title.get_global_rect()
	back_button.set_anchors_preset(Control.PRESET_TOP_LEFT)
	back_button.position = Vector2(track.position.x, title.get_center().y - back_button.size.y * 0.5).round()


## Segment sizes for a column `width` wide: equal in landscape; in portrait
## each name's width plus an equal share of the rest (one row of five).
func _size_tabs(width: float) -> void:
	var portrait: bool = layout.is_portrait()
	var font_size: int = layout.font(PORTRAIT_TAB_FONT_SIZE if portrait else UiTheme.NAV_FONT_SIZE)
	var h: float = layout.target(TAB_SIZE.y)
	var n: int = tab_buttons.size()
	var font: Font = get_theme_default_font()
	var texts: Array[float] = []
	var total: float = 0.0
	for b: Button in tab_buttons:
		var w: float = font.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		texts.append(w)
		total += w
	var inner: float = width - TRACK_PADDING * (n + 1)
	var share: float = maxf(0.0, (inner - total) / n)
	for i in n:
		var b: Button = tab_buttons[i]
		b.add_theme_font_size_override(&"font_size", font_size)
		var w: float = floorf(texts[i] + share) if portrait else layout.target(TAB_SIZE.x)
		b.custom_minimum_size = Vector2(maxf(w, layout.target(0.0)), h)
		# The name and its pips are one group, centred vertically.
		var text_h: float = font.get_height(font_size)
		var top: float = floorf((h - (text_h + TAB_PIP_GAP + UiTheme.PIP_SIZE)) * 0.5)
		_tab_margins = Vector2(top, h - top - text_h)
		var pips: DifficultyPips = _tab_pips[i]
		pips.position = Vector2(0.0, top + text_h + TAB_PIP_GAP)
		pips.size = Vector2(b.custom_minimum_size.x, UiTheme.PIP_SIZE)


## No shown row has a mistake or a hint (the compact columns are used).
func is_clean() -> bool:
	return _clean


## Table column widths for the current layout and rows (0 = hidden).
func column_widths() -> Array[float]:
	if layout.is_portrait():
		return PORTRAIT_CLEAN_COLUMN_WIDTHS if _clean else PORTRAIT_COLUMN_WIDTHS
	return CLEAN_COLUMN_WIDTHS if _clean else COLUMN_WIDTHS


## Whether table column `c` is shown in the current layout and rows.
func column_shown(c: int) -> bool:
	return column_widths()[c] > 0.0


## Back, Esc and the Android back button: back to the title.
func go_back() -> void:
	back_requested.emit()


func _row(parent: Control, separation: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", separation)
	parent.add_child(row)
	return row


## A button (sized by _relayout()).
func _button(node_name: String, text: String, parent: Control) -> Button:
	var b: Button = UiTheme.make_button(node_name, text)
	parent.add_child(b)
	return b


## A table row of COLUMN_WIDTHS labels inside `parent`; returns the labels.
func _make_row(parent: Control) -> Array[Label]:
	var line := HBoxContainer.new()
	line.custom_minimum_size.y = UiTheme.TABLE_ROW_HEIGHT
	line.add_theme_constant_override(&"separation", 0)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)
	_lines.append(line)
	var cells: Array[Label] = []
	for c in COLUMN_WIDTHS.size():
		var l := Label.new()
		l.custom_minimum_size.x = COLUMN_WIDTHS[c]
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.clip_text = true
		l.add_theme_font_size_override(&"font_size", UiTheme.TABLE_FONT_SIZE)
		if TIME_COLUMNS.has(c):
			l.add_theme_font_override(&"font", UiTheme.numeric_font())
		line.add_child(l)
		cells.append(l)
	return cells


func _apply_theme() -> void:
	var p: Palette = UiTheme.palette
	_background.color = p.background
	_title.add_theme_color_override(&"font_color", p.text)
	streak_label.add_theme_color_override(&"font_color", p.text)
	empty_label.add_theme_color_override(&"font_color", p.text_muted)
	footer_label.add_theme_color_override(&"font_color", p.text)
	keys_label.add_theme_color_override(&"font_color", p.text_muted)
	_table.add_theme_stylebox_override(&"panel", UiTheme.card_box())
	_summary_card.add_theme_stylebox_override(&"panel", UiTheme.card_box())
	summary.add_theme_color_override(&"font_color", p.text_muted)
	_tabs_track.add_theme_stylebox_override(&"panel", UiTheme.track_box())
	for i in COLUMN_TITLES.size():
		_header_cells[i].text = COLUMN_TITLES[i]
		_header_cells[i].add_theme_color_override(&"font_color", p.text_muted)
	UiTheme.style_button(back_button)
	refresh()


## Show `p_board` on `p_difficulty`'s tab, highlighting `p_highlight` (null
## = none). `p_today` is the date streaks are counted to.
func show_board(p_board: Leaderboard, p_today: String, p_difficulty: int,
		p_highlight: Leaderboard.Entry = null) -> void:
	board = p_board
	today = p_today
	difficulty = p_difficulty
	highlight = p_highlight
	refresh()


func select_difficulty(d: int) -> void:
	difficulty = d
	refresh()


## The next (`step` +1) or previous (-1) difficulty tab, wrapping.
func step_difficulty(step: int) -> void:
	select_difficulty(posmod(difficulty + step, tab_buttons.size()))


## "Streak: 3 in a row  ·  Best: 7"; "No current streak  ·  Best: 7" once a
## day was missed; "Streak: none yet" before the first result.
static func streak_text(s: Leaderboard.Streak) -> String:
	if s.best == 0:
		return "Streak: none yet"
	if s.current == 0:
		return "No current streak  ·  Best: %d" % s.best
	return "Streak: %d in a row  ·  Best: %d" % [s.current, s.best]


## Index of the highlighted row on show, or -1.
func highlighted_row() -> int:
	return -1 if highlight == null else shown.find(highlight)


func refresh() -> void:
	if rows.is_empty():
		return
	var p: Palette = UiTheme.palette
	shown.clear()
	if board != null:
		shown = board.top(difficulty)
	for i in tab_buttons.size():
		_style_toggle(i, i == difficulty)
	streak_label.text = streak_text(board.streak(difficulty, today) if board != null else Leaderboard.Streak.new())
	var hl: int = highlighted_row()
	_clean = true
	for e: Leaderboard.Entry in shown:
		if e.mistakes > 0 or e.hints > 0:
			_clean = false
	var widths: Array[float] = column_widths()
	for c in _header_cells.size():
		_header_cells[c].visible = widths[c] > 0.0
		_header_cells[c].custom_minimum_size.x = widths[c]
	_header_cells[SCORE_COLUMN].text = "Time" if _clean else COLUMN_TITLES[SCORE_COLUMN]
	for i in rows.size():
		var cells: Array = row_cells[i]
		for c in cells.size():
			(cells[c] as Label).visible = widths[c] > 0.0
			(cells[c] as Label).custom_minimum_size.x = widths[c]
		if i >= shown.size():
			rows[i].visible = false
			continue
		rows[i].visible = true
		var e: Leaderboard.Entry = shown[i]
		var penalty: int = e.score_s - e.elapsed_s
		var values: Array[String] = ["%d" % (i + 1), Daily.numeric_date(e.date, today),
			TimeFormat.format_time(e.score_s), TimeFormat.format_time(e.elapsed_s), _count_text(e.mistakes),
			_count_text(e.hints), TimeFormat.format_penalty(penalty) if penalty > 0 else NO_PENALTY]
		for c in values.size():
			var l: Label = cells[c]
			l.text = values[c]
			var color: Color = p.text
			if (c == 0 and i != hl) or values[c] == NO_PENALTY:
				color = p.text_muted
			elif c == PENALTY_COLUMN:
				color = p.text_penalty
			l.add_theme_color_override(&"font_color", color)
		var sb: StyleBoxFlat
		if i == hl:
			sb = UiTheme.row_highlight_box(p.difficulty_accent(difficulty))
		else:
			var bg: Color = p.row_alt if i % 2 == 1 else p.panel_bg
			sb = UiTheme.box(bg, bg, 0, UiTheme.RADIUS_SMALL)
		rows[i].add_theme_stylebox_override(&"panel", sb)
	empty_label.visible = shown.is_empty()
	empty_label.text = "No %s results yet." % Daily.display_name(difficulty)
	footer_label.visible = false
	if highlight != null and hl < 0 and highlight.difficulty == difficulty and board != null:
		footer_label.text = "Your result: #%d  ·  %s  ·  %s" % [board.rank_of(highlight, true),
			Daily.numeric_date(highlight.date, today), TimeFormat.format_time(highlight.score_s)]
		footer_label.visible = true
	_refresh_summary()


## Portrait: the difficulty's best and average score and how many dailies
## were solved, in a card under the table (hidden in landscape, whose block
## has no spare height, and with no results).
func _refresh_summary() -> void:
	var all: Array[Leaderboard.Entry] = []
	if board != null:
		all = board.top(difficulty, "", -1)
	_summary_card.visible = layout.is_portrait() and not all.is_empty()
	if all.is_empty():
		summary.text = ""
		return
	var total: int = 0
	for e: Leaderboard.Entry in all:
		total += e.score_s
	summary.text = "Best %s  ·  Average %s  ·  %d solved" % [TimeFormat.format_time(all[0].score_s),
		TimeFormat.format_time(roundi(float(total) / all.size())), all.size()]


## A mistakes / hints count: the number, or a dash for none.
static func _count_text(n: int) -> String:
	return "%d" % n if n > 0 else NO_PENALTY


## Tab `i`: filled with its difficulty's accent when on.
func _style_toggle(i: int, on: bool) -> void:
	var p: Palette = UiTheme.palette
	var b: Button = tab_buttons[i]
	UiTheme.style_segment(b, p.difficulty_accent(i), on, _tab_margins.x, _tab_margins.y)
	var pips: DifficultyPips = _tab_pips[i]
	pips.fill_override = p.text_on_accent if on else DifficultyPips.NO_OVERRIDE
	pips.empty_override = UiTheme.faint(p.text_on_accent) if on else DifficultyPips.NO_OVERRIDE


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or not is_visible_in_tree():
		return
	if key.ctrl_pressed or key.alt_pressed or key.meta_pressed:
		return
	var handled: bool = true
	var digit: int = KeyInput.digit(key)
	var code: Key = key.keycode
	if key.echo:
		handled = false
	elif code == KEY_TAB:
		step_difficulty(-1 if key.shift_pressed else 1)
	elif code == KEY_DOWN:
		step_difficulty(1)
	elif code == KEY_UP:
		step_difficulty(-1)
	elif code == KEY_ESCAPE:
		go_back()
	elif digit >= 1 and digit <= tab_buttons.size():
		select_difficulty(digit - 1)
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()

## Main draws one shared Backdrop behind every screen (Stage 10): it hides
## this screen's own opaque base colour (kept, and still themed, for the
## screen used on its own).
func show_own_background(on: bool) -> void:
	_background.visible = on
