class_name LeaderboardScreen
extends Control
## The leaderboard: tabs for Easy / Medium / Hard, a day with previous / next
## stepping (next is disabled at today), an "All-time best" toggle, and the
## top Leaderboard.TOP_N for the selection (rank, name, score, time, mistakes,
## hints, plus the date in the all-time view). One entry can be highlighted
## (the result just saved). An empty selection says so.
##
## Keys (while visible; a hint line at the bottom lists them): Esc back;
## Left / Right, [ / ] and Page Up / Page Down previous / next day (these
## repeat when held); Tab / Shift+Tab and Down / Up next / previous difficulty
## tab (wrapping); 1 / 2 / 3 pick a tab; A toggles all-time. The selected tab
## and the all-time toggle show the active look, which is the keyboard
## selection here. Buttons never take Godot keyboard focus.

signal back_requested

const COLUMN_WIDTHS: Array[float] = [56.0, 230.0, 110.0, 110.0, 110.0, 80.0, 150.0]
const COLUMN_TITLES: Array[String] = ["#", "Name", "Score", "Time", "Mistakes", "Hints", "Date"]
const DATE_COLUMN: int = 6

var board: Leaderboard
var today: String = ""
var difficulty: int = Daily.Difficulty.EASY
var date: String = ""
var all_time: bool = false
var highlight: Leaderboard.Entry = null
## The entries on show, best first.
var shown: Array[Leaderboard.Entry] = []

var back_button: Button
var tab_buttons: Array[Button] = []
var prev_button: Button
var next_button: Button
var all_time_button: Button
var date_label: Label
var empty_label: Label
## "Your result: #n" when the highlighted entry is below the top N.
var footer_label: Label
## The keys hint at the bottom.
var keys_label: Label
## Row panels (TOP_N), and their cell labels.
var rows: Array[PanelContainer] = []
var row_cells: Array[Array] = []

var _background: ColorRect
var _title: Label
var _header_cells: Array[Label] = []
var _table: PanelContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	_background = ColorRect.new()
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_background)

	back_button = _button("BackButton", "Back", UiTheme.NAV_BUTTON_SIZE, self)
	# Top left of the centred 720-tall block (24 px from its top).
	back_button.anchor_top = 0.5
	back_button.anchor_bottom = 0.5
	back_button.offset_left = 18.0
	back_button.offset_right = 18.0 + UiTheme.NAV_BUTTON_SIZE.x
	back_button.offset_top = -336.0
	back_button.offset_bottom = -336.0 + UiTheme.NAV_BUTTON_SIZE.y
	back_button.pressed.connect(back_requested.emit)

	# A 1280x720 block centred vertically, so a taller window ("expand"
	# aspect) doesn't leave the table stuck to the top; rows below it don't
	# move when a tab has fewer results.
	var column := VBoxContainer.new()
	column.anchor_left = 0.0
	column.anchor_right = 1.0
	column.anchor_top = 0.5
	column.anchor_bottom = 0.5
	column.offset_top = -340.0
	column.offset_bottom = 344.0
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", 12)
	add_child(column)
	# Keep Back above the column so the column never eats its clicks.
	move_child(back_button, -1)

	_title = Label.new()
	_title.text = "Leaderboard"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override(&"font_size", UiTheme.SCREEN_TITLE_FONT_SIZE - 4)
	column.add_child(_title)

	var tabs := _row(column, 10)
	for d: int in Daily.DIFFICULTIES:
		var b: Button = _button("Tab" + Daily.display_name(d), Daily.display_name(d), Vector2(150.0, 46.0), tabs)
		b.pressed.connect(select_difficulty.bind(d))
		tab_buttons.append(b)

	var days := _row(column, 10)
	prev_button = _button("PrevButton", "‹", Vector2(56.0, 44.0), days)
	prev_button.pressed.connect(step_day.bind(-1))
	date_label = Label.new()
	date_label.custom_minimum_size = Vector2(330.0, 44.0)
	date_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	date_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	date_label.add_theme_font_size_override(&"font_size", UiTheme.NAV_FONT_SIZE)
	days.add_child(date_label)
	next_button = _button("NextButton", "›", Vector2(56.0, 44.0), days)
	next_button.pressed.connect(step_day.bind(1))
	var gap := Control.new()
	gap.custom_minimum_size.x = 24.0
	days.add_child(gap)
	all_time_button = _button("AllTimeButton", "All-time best", Vector2(170.0, 44.0), days)
	all_time_button.pressed.connect(toggle_all_time)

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
	keys_label.text = "Tab or Up / Down: difficulty  ·  Left / Right, [ ] or PgUp / PgDn: day" \
		+ "  ·  A: all-time  ·  Esc: back"
	keys_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	keys_label.add_theme_font_size_override(&"font_size", UiTheme.CARD_DETAIL_FONT_SIZE)
	column.add_child(keys_label)

	UiTheme.notifier.palette_changed.connect(_apply_theme)
	_apply_theme()


func _row(parent: Control, separation: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", separation)
	parent.add_child(row)
	return row


func _button(node_name: String, text: String, min_size: Vector2, parent: Control) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override(&"font_size", UiTheme.NAV_FONT_SIZE)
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
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if c == 1 else HORIZONTAL_ALIGNMENT_CENTER
		l.clip_text = true
		l.add_theme_font_size_override(&"font_size", UiTheme.TABLE_FONT_SIZE)
		line.add_child(l)
		cells.append(l)
	return cells


func _apply_theme() -> void:
	var p: Palette = UiTheme.palette
	_background.color = p.background
	_title.add_theme_color_override(&"font_color", p.text)
	date_label.add_theme_color_override(&"font_color", p.text)
	empty_label.add_theme_color_override(&"font_color", p.text_muted)
	footer_label.add_theme_color_override(&"font_color", p.text)
	keys_label.add_theme_color_override(&"font_color", p.text_muted)
	var sb: StyleBoxFlat = UiTheme.box(p.panel_bg, p.panel_border, 1, UiTheme.CORNER_RADIUS)
	sb.set_content_margin_all(14.0)
	_table.add_theme_stylebox_override(&"panel", sb)
	for i in COLUMN_TITLES.size():
		_header_cells[i].text = COLUMN_TITLES[i]
		_header_cells[i].add_theme_color_override(&"font_color", p.text_muted)
	for b: Button in [back_button, prev_button, next_button]:
		UiTheme.style_button(b)
	refresh()


## Show `p_board` for `p_difficulty` on `p_date` (or all-time), highlighting
## `p_highlight` (null = none). `p_today` limits next-day stepping.
func show_board(p_board: Leaderboard, p_today: String, p_difficulty: int, p_date: String,
		p_all_time: bool = false, p_highlight: Leaderboard.Entry = null) -> void:
	board = p_board
	today = p_today
	difficulty = p_difficulty
	date = p_date if p_date != "" else p_today
	all_time = p_all_time
	highlight = p_highlight
	refresh()


func select_difficulty(d: int) -> void:
	difficulty = d
	refresh()


## The next (`step` +1) or previous (-1) difficulty tab, wrapping.
func step_difficulty(step: int) -> void:
	select_difficulty(posmod(difficulty + step, tab_buttons.size()))


## Move the day by `days` (never past today). Leaves the all-time view.
func step_day(days: int) -> void:
	var next: String = Daily.add_days(date, days)
	if next == "" or (today != "" and next > today):
		return
	date = next
	all_time = false
	refresh()


func toggle_all_time() -> void:
	all_time = not all_time
	refresh()


## Index of the highlighted row on show, or -1.
func highlighted_row() -> int:
	return -1 if highlight == null else shown.find(highlight)


func refresh() -> void:
	if rows.is_empty():
		return
	var p: Palette = UiTheme.palette
	shown.clear()
	if board != null:
		shown = board.top(difficulty, "" if all_time else date)
	for i in tab_buttons.size():
		_style_toggle(tab_buttons[i], i == difficulty)
	_style_toggle(all_time_button, all_time)
	date_label.text = "All dates" if all_time else Daily.long_date(date)
	prev_button.disabled = false
	next_button.disabled = all_time or (today != "" and date >= today)
	var hl: int = highlighted_row()
	_header_cells[DATE_COLUMN].visible = all_time
	for i in rows.size():
		var cells: Array = row_cells[i]
		(cells[DATE_COLUMN] as Label).visible = all_time
		if i >= shown.size():
			rows[i].visible = false
			continue
		rows[i].visible = true
		var e: Leaderboard.Entry = shown[i]
		var values: Array[String] = ["%d" % (i + 1), e.name, TimeFormat.format_time(e.score_s),
			TimeFormat.format_time(e.elapsed_s), "%d" % e.mistakes, "%d" % e.hints, Daily.short_date(e.date)]
		for c in values.size():
			var l: Label = cells[c]
			l.text = values[c]
			l.add_theme_color_override(&"font_color", p.text if c != 0 else p.text_muted)
		var bg: Color = p.row_highlight if i == hl else (p.row_alt if i % 2 == 1 else p.panel_bg)
		var sb: StyleBoxFlat = UiTheme.box(bg, bg, 0, 6)
		rows[i].add_theme_stylebox_override(&"panel", sb)
	empty_label.visible = shown.is_empty()
	footer_label.visible = false
	if highlight != null and hl < 0 and highlight.difficulty == difficulty 			and (all_time or highlight.date == date):
		var e: Leaderboard.Entry = highlight
		footer_label.text = "Your result: #%d  ·  %s  ·  %s" % [board.rank_of(e, all_time), e.name,
			TimeFormat.format_time(e.score_s)]
		footer_label.visible = true
	if all_time:
		empty_label.text = "No %s results yet." % Daily.display_name(difficulty)
	else:
		empty_label.text = "No %s results for %s." % [Daily.display_name(difficulty), Daily.long_date(date)]


## A tab or toggle: the active look when on.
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
	if code == KEY_LEFT or code == KEY_BRACKETLEFT or code == KEY_PAGEUP:
		step_day(-1)
	elif code == KEY_RIGHT or code == KEY_BRACKETRIGHT or code == KEY_PAGEDOWN:
		if not next_button.disabled:
			step_day(1)
	elif key.echo:
		handled = false
	elif code == KEY_TAB:
		step_difficulty(-1 if key.shift_pressed else 1)
	elif code == KEY_DOWN:
		step_difficulty(1)
	elif code == KEY_UP:
		step_difficulty(-1)
	elif code == KEY_ESCAPE:
		back_requested.emit()
	elif digit >= 1 and digit <= tab_buttons.size():
		select_difficulty(digit - 1)
	elif code == KEY_A:
		toggle_all_time()
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()
