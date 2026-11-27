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
## Layout (apply_layout()): landscape is a 720-tall block centred vertically
## with Back at its top left. Portrait fits 540 wide without smaller text:
## the block starts at the top and the table drops Mistakes and Hints for a
## compact "M/H" (mistakes / hints) column, and the tabs wrap to rows of
## PORTRAIT_TAB_COLUMNS. Content stays inside the safe
## area. On phones and tablets the key hint line is hidden.

signal back_requested

## Column widths (0 = not shown in that layout).
const COLUMN_WIDTHS: Array[float] = [56.0, 120.0, 110.0, 110.0, 110.0, 80.0, 0.0]
const PORTRAIT_COLUMN_WIDTHS: Array[float] = [44.0, 100.0, 110.0, 110.0, 0.0, 0.0, 80.0]
const COLUMN_TITLES: Array[String] = ["#", "Date", "Score", "Time", "Mistakes", "Hints", "M/H"]
const DATE_COLUMN: int = 1
## Portrait only: "mistakes/hints".
const MH_COLUMN: int = 6

# Landscape: a block centred vertically (offsets from the safe area's
# middle), Back at its top left.
const BLOCK_TOP: float = -340.0
const BLOCK_BOTTOM: float = 344.0
const BACK_TOP: float = -336.0
const BACK_X: float = 18.0
# Portrait: space from the safe area's edges; Back beside the title.
const PORTRAIT_MARGIN: float = ScreenLayout.PORTRAIT_MARGIN
# Controls (raised to the layout's tap target).
const TAB_SIZE: Vector2 = Vector2(150.0, 46.0)
## Tabs per row in portrait (landscape fits them all in one).
const PORTRAIT_TAB_COLUMNS: int = 3
## Height of the streak line (raised to the tap target like the old day row,
## so the block keeps its rhythm).
const STREAK_HEIGHT: float = 44.0
# Spacing.
const BLOCK_GAP: int = 12
const ROW_GAP: int = 10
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
var _tabs_row: HFlowContainer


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
	back_button.focus_mode = Control.FOCUS_NONE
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
	column.add_child(_title)

	var tabs_center := CenterContainer.new()
	tabs_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(tabs_center)
	var tabs := HFlowContainer.new()
	tabs.alignment = FlowContainer.ALIGNMENT_CENTER
	tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tabs.add_theme_constant_override(&"h_separation", ROW_GAP)
	tabs.add_theme_constant_override(&"v_separation", ROW_GAP)
	tabs_center.add_child(tabs)
	_tabs_row = tabs
	for d: int in Daily.DIFFICULTIES:
		var b: Button = _button("Tab" + Daily.display_name(d), Daily.display_name(d), tabs)
		b.pressed.connect(select_difficulty.bind(d))
		tab_buttons.append(b)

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
	keys_label = Label.new()
	keys_label.text = KEYS_TEXT
	keys_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	keys_label.add_theme_font_size_override(&"font_size", UiTheme.CARD_DETAIL_FONT_SIZE)
	column.add_child(keys_label)

	UiTheme.notifier.palette_changed.connect(_apply_theme)
	_apply_theme()
	resized.connect(_relayout)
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
		back_button.anchor_top = 0.0
		back_button.anchor_bottom = 0.0
		back_button.offset_left = area.position.x + PORTRAIT_MARGIN
		back_button.offset_top = area.position.y + PORTRAIT_MARGIN
	else:
		# A 720-tall block centred in the safe area (Back 24 px from its top).
		var mid: float = area.get_center().y - size.y * 0.5
		_column.anchor_top = 0.5
		_column.anchor_bottom = 0.5
		_column.offset_top = mid + BLOCK_TOP
		_column.offset_bottom = mid + BLOCK_BOTTOM
		back_button.anchor_top = 0.5
		back_button.anchor_bottom = 0.5
		back_button.offset_left = area.position.x + BACK_X
		back_button.offset_top = mid + BACK_TOP
	back_button.offset_right = back_button.offset_left + back_size.x
	back_button.offset_bottom = back_button.offset_top + back_size.y
	var side: float = PORTRAIT_MARGIN if portrait else 0.0
	_column.offset_left = area.position.x + side
	_column.offset_right = area.end.x - size.x - side
	_title.custom_minimum_size.y = back_size.y if portrait else 0.0
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	back_button.custom_minimum_size = back_size
	# The flow's width sets how many tabs share a row (a short last row is
	# centred).
	var tab_size: Vector2 = layout.target_size(TAB_SIZE)
	var per_row: int = PORTRAIT_TAB_COLUMNS if portrait else tab_buttons.size()
	_tabs_row.custom_minimum_size.x = per_row * tab_size.x + (per_row - 1) * ROW_GAP
	for b: Button in tab_buttons:
		b.custom_minimum_size = tab_size
	for b: Button in tab_buttons:
		b.add_theme_font_size_override(&"font_size", layout.font(UiTheme.NAV_FONT_SIZE))
	streak_label.add_theme_font_size_override(&"font_size", layout.font(UiTheme.NAV_FONT_SIZE))
	streak_label.custom_minimum_size.y = layout.target(STREAK_HEIGHT)

	for c in COLUMN_WIDTHS.size():
		var w: float = PORTRAIT_COLUMN_WIDTHS[c] if portrait else COLUMN_WIDTHS[c]
		_header_cells[c].custom_minimum_size.x = w
		for cells: Array in row_cells:
			(cells[c] as Label).custom_minimum_size.x = w
	var wrap: TextServer.AutowrapMode = TextServer.AUTOWRAP_WORD_SMART if portrait else TextServer.AUTOWRAP_OFF
	for l: Label in [empty_label, footer_label, keys_label]:
		l.autowrap_mode = wrap
	keys_label.add_theme_font_size_override(&"font_size", layout.font(UiTheme.CARD_DETAIL_FONT_SIZE))
	keys_label.visible = layout.shows_key_hints()
	refresh()


## Whether table column `c` is shown in the current layout.
func column_shown(c: int) -> bool:
	if layout.is_portrait():
		return PORTRAIT_COLUMN_WIDTHS[c] > 0.0
	return COLUMN_WIDTHS[c] > 0.0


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
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	parent.add_child(b)
	return b


## A table row of COLUMN_WIDTHS labels inside `parent`; returns the labels.
func _make_row(parent: Control) -> Array[Label]:
	var line := HBoxContainer.new()
	line.custom_minimum_size.y = UiTheme.TABLE_ROW_HEIGHT
	line.add_theme_constant_override(&"separation", 0)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)
	var cells: Array[Label] = []
	for c in COLUMN_WIDTHS.size():
		var l := Label.new()
		l.custom_minimum_size.x = COLUMN_WIDTHS[c]
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.clip_text = true
		l.add_theme_font_size_override(&"font_size", UiTheme.TABLE_FONT_SIZE)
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
	var sb: StyleBoxFlat = UiTheme.box(p.panel_bg, p.panel_border, 1, UiTheme.CORNER_RADIUS)
	sb.set_content_margin_all(14.0)
	_table.add_theme_stylebox_override(&"panel", sb)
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
		_style_toggle(tab_buttons[i], i == difficulty)
	streak_label.text = streak_text(board.streak(difficulty, today) if board != null else Leaderboard.Streak.new())
	var hl: int = highlighted_row()
	for c in _header_cells.size():
		_header_cells[c].visible = column_shown(c)
	for i in rows.size():
		var cells: Array = row_cells[i]
		for c in cells.size():
			(cells[c] as Label).visible = column_shown(c)
		if i >= shown.size():
			rows[i].visible = false
			continue
		rows[i].visible = true
		var e: Leaderboard.Entry = shown[i]
		var values: Array[String] = ["%d" % (i + 1), Daily.numeric_date(e.date, today),
			TimeFormat.format_time(e.score_s), TimeFormat.format_time(e.elapsed_s), "%d" % e.mistakes,
			"%d" % e.hints, "%d/%d" % [e.mistakes, e.hints]]
		for c in values.size():
			var l: Label = cells[c]
			l.text = values[c]
			l.add_theme_color_override(&"font_color", p.text if c != 0 else p.text_muted)
		var bg: Color = p.row_highlight if i == hl else (p.row_alt if i % 2 == 1 else p.panel_bg)
		var sb: StyleBoxFlat = UiTheme.box(bg, bg, 0, 6)
		rows[i].add_theme_stylebox_override(&"panel", sb)
	empty_label.visible = shown.is_empty()
	empty_label.text = "No %s results yet." % Daily.display_name(difficulty)
	footer_label.visible = false
	if highlight != null and hl < 0 and highlight.difficulty == difficulty and board != null:
		footer_label.text = "Your result: #%d  ·  %s  ·  %s" % [board.rank_of(highlight, true),
			Daily.numeric_date(highlight.date, today), TimeFormat.format_time(highlight.score_s)]
		footer_label.visible = true


## A tab: the active look when on.
func _style_toggle(b: Button, on: bool) -> void:
	UiTheme.style_button(b, on)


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
