class_name TitleScreen
extends Control
## The title screen: today's date, one card per difficulty (Not started /
## In progress / Solved, see DailyStatus), a row of earlier dailies that still
## need the player (unfinished, or solved but not saved to the leaderboard),
## and the Leaderboard button. A view only: Main supplies the statuses and
## acts on the signals.
##
## While a puzzle is being prepared its card says so; the other cards are
## disabled, and clicking that card again or pressing Esc cancels.
##
## Keys (while visible): 1-5 open Easy / Medium / Hard / Expert / Grandmaster, L opens the
## leaderboard, Esc cancels preparing. Arrows and Tab /
## Shift+Tab move a drawn selection ring between the enabled items (cards,
## earlier dailies, Leaderboard); Enter / Space activate it.
## The ring is hidden whenever the screen is shown; the first arrow, Tab,
## Enter or Space only reveals it (where it was, or on the first usable item). Buttons never
## take Godot keyboard focus: the ring is drawn by this screen.
##
## Layout (apply_layout()): landscape puts the cards side by side; portrait
## stacks them (each card a row: name on the left, status on the right) and
## lists the earlier dailies one per line. Content stays inside the safe area;
## the background fills the screen. On phones (layout.key_hints off) the key
## labels and the key hint line are hidden.
##
## Each card carries its difficulty's identity: an accent strip along its
## top edge (landscape) or left edge (portrait) and a 1-5 pip meter under
## the name. Its lines: the status ("In progress" / "Solved" in the card's
## accent, "Not started" muted), the time as a display-weight hero line (a
## muted "--:--" before it starts), and a short detail ("+1:30 penalties",
## "Rank #1 all-time"). Landscape lines stack from the top, so every name,
## status and time sits at the same height; nothing wraps. A footer says what
## a click does ("Start ›", "Resume ›", "View ›", "Save result ›"): pinned
## to the bottom edge above a hairline in landscape, at the right in
## portrait. With key hints (desktop) a small keycap badge in the corner
## shows the card's key.
##
## Identity (Stage 10): the logo mark (the app icon drawn in code, LogoMark)
## above "Daily Sudoku" (beside it when the column would not fit the
## height: a short portrait screen), today's progress as five small badges
## after the date (ProgressBadges; under it when the line would be too
## wide), Main's shared Backdrop (top glow and a faint grid) behind it, and a
## gear button in the safe area's top-right corner that opens the Settings
## panel (S on a keyboard).

signal card_pressed(date: String, difficulty: int)
signal leaderboard_pressed
## Esc while a puzzle is being prepared.
signal cancel_requested
## The gear button or S: Main opens the Settings panel.
signal settings_requested

const NO_PREPARING: int = -1

const KEYS_TEXT: String = "1-5 open a puzzle  ·  arrows or Tab, Enter to choose  ·  L leaderboard  ·  S settings"
const PORTRAIT_KEYS_TEXT: String = "1-5 open a puzzle  ·  L leaderboard  ·  S settings\narrows or Tab, Enter to choose"
const BOTTOM_BUTTON_WIDTH: float = 220.0
# Spacing (landscape / portrait).
const COLUMN_GAP: int = 18
const PORTRAIT_COLUMN_GAP: int = 12
const PORTRAIT_CARD_GAP: int = 8
const EARLIER_GAP: int = 12
const PORTRAIT_EARLIER_GAP: int = 8
const BOTTOM_GAP: int = 16
## Between the lines inside a card.
const CARD_LINE_GAP: int = 8
## Between the status and the time on a card.
const CARD_STATUS_TIME_GAP: int = 0
## Portrait: the status and the time share a line, this far apart.
const PORTRAIT_STATUS_TIME_GAP: int = 12
## Portrait: tighter lines and padding, so five rows fit with phone-size text.
const PORTRAIT_CARD_LINE_GAP: int = 2
const CARD_PADDING: float = 20.0
const PORTRAIT_CARD_PADDING: float = 10.0
## Landscape: space above the key label (the lines stack from the top).
## Landscape: space above the name (clear of the keycap badge).
const CARD_TOP_PADDING: float = 32.0
## Landscape without the keycap (phones): the bigger touch text gets the room.
const CARD_TOP_PADDING_NO_KEYS: float = 18.0
## Portrait: space between the accent strip and the name column.
const PORTRAIT_CARD_LEFT_PADDING: float = 22.0
## The card footer ("Resume ›"): landscape band height at the bottom; the
## portrait footer column width at the right.
const CARD_FOOTER_HEIGHT: float = 42.0
const PORTRAIT_FOOTER_WIDTH: float = 112.0
## Keycap badge: inset from the card's corner and its text padding.
const KEYCAP_INSET: float = 10.0
const KEYCAP_PADDING: Vector2 = Vector2(7.0, 1.0)
## The time line before a daily is started.
const NO_TIME: String = "--:--"
## Earlier-daily buttons: the accent dot's radius and its x; the text is
## shifted right of it.
const EARLIER_DOT_RADIUS: float = 5.0
const EARLIER_DOT_X: float = 20.0
## Leading room in the text for the dot.
const EARLIER_DOT_ROOM: String = "         "
## Extra height under the landscape pip meter.
const PIPS_BOTTOM_SPACE: float = 4.0
## Extra space between the date and the cards.
const CARDS_SPACER: float = 14.0
# Portrait: cards stacked, each a row (name | status and detail).
const PORTRAIT_MARGIN: float = ScreenLayout.PORTRAIT_MARGIN
const PORTRAIT_CARD_HEIGHT: float = 82.0
const PORTRAIT_CARD_MAX_WIDTH: float = 560.0
const PORTRAIT_CARD_HEAD_WIDTH: float = 176.0
const PORTRAIT_BOTTOM_BUTTON_WIDTH: float = 200.0
# Identity (Stage 10).
## The logo mark above the name, and beside it (when the column is short of
## height), with the gap between them.
const LOGO_SIZE: float = 72.0
const LOGO_INLINE_SIZE: float = 48.0
const HEADER_GAP: int = 10
const HEADER_INLINE_GAP: int = 14
## Between the date and the progress badges.
const DATE_BADGES_GAP: int = 14
## The gear's distance from the safe area's top-right corner (landscape;
## portrait uses PORTRAIT_MARGIN).
const GEAR_INSET: float = 18.0

## Index = Daily.Difficulty.
var cards: Array[Button] = []
var card_names: Array[Label] = []
var card_statuses: Array[Label] = []
var card_details: Array[Label] = []
## The small "1" to "5" key label on each card.
var card_keys: Array[Label] = []
## The 1-5 difficulty meter on each card.
var card_pips: Array[DifficultyPips] = []
## The time line on each card ("05:42", or NO_TIME).
var card_times: Array[Label] = []
## The footer on each card ("Resume ›").
var card_footers: Array[Label] = []
## Per card: the status + time line (vertical in landscape, a row in
## portrait).
var _card_status_lines: Array[BoxContainer] = []
## The accent strip drawn on each card.
var _card_strips: Array[Control] = []
var leaderboard_button: Button
## The item under the keyboard selection ring (a card, an earlier daily, the
## Leaderboard).
var focused: Button
## The ring is drawn (after an arrow or Tab key since the screen was shown).
var focus_visible: bool = false
## Buttons for the earlier dailies, in the order given to show_day().
var earlier_buttons: Array[Button] = []
var today: String = ""
var date_label: Label
## A problem reading the save files (Main's IO_WARNING); hidden when empty.
var warning_label: Label
## The difficulty being prepared, or NO_PREPARING.
var preparing: int = NO_PREPARING
## Orientation, touch and safe area (see apply_layout()).
var layout: ScreenLayout = ScreenLayout.new()
## The line listing the keys (hidden on phones: layout.key_hints).
var keys_label: Label
## The logo mark over (or beside) the name.
var logo: LogoMark
## Today's progress, one badge per difficulty.
var badges: ProgressBadges
## The gear (top-right corner): opens Settings.
var settings_button: IconButton

var _statuses: Array[DailyStatus] = []
var _earlier: Array[DailyStatus] = []
var _background: ColorRect
var _title: Label
## Logo + name (vertical, or a row when short of height) and date + badges
## (a row, or stacked when too wide).
var _header: BoxContainer
var _date_row: BoxContainer
var _column: VBoxContainer
var _cards_row: BoxContainer
var _earlier_row: BoxContainer
var _earlier_label: Label
var _bottom: HBoxContainer
var _ring: Control
## Per card: the inner box (vertical in landscape) and its two halves.
var _card_boxes: Array[BoxContainer] = []
var _card_heads: Array[VBoxContainer] = []
var _card_bodies: Array[VBoxContainer] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	_background = ColorRect.new()
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_background)

	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", COLUMN_GAP)
	add_child(column)
	_column = column

	_header = BoxContainer.new()
	_header.name = "Header"
	_header.vertical = true
	_header.alignment = BoxContainer.ALIGNMENT_CENTER
	_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_header)
	logo = LogoMark.new()
	logo.name = "Logo"
	logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	logo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	logo.set_side(LOGO_SIZE)
	_header.add_child(logo)
	_title = _label("Daily Sudoku", UiTheme.SCREEN_TITLE_FONT_SIZE)
	_title.add_theme_font_override(&"font", UiTheme.display_font())
	_header.add_child(_title)
	_date_row = BoxContainer.new()
	_date_row.name = "DateRow"
	_date_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_date_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_date_row.add_theme_constant_override(&"separation", DATE_BADGES_GAP)
	column.add_child(_date_row)
	date_label = _label("", UiTheme.SUBTITLE_FONT_SIZE)
	date_label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_date_row.add_child(date_label)
	badges = ProgressBadges.new()
	badges.name = "Badges"
	badges.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	badges.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_date_row.add_child(badges)
	warning_label = _label("", UiTheme.CARD_DETAIL_FONT_SIZE)
	warning_label.visible = false
	column.add_child(warning_label)
	column.add_child(_spacer(CARDS_SPACER))

	var row := BoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", int(UiTheme.CARD_GAP))
	column.add_child(row)
	_cards_row = row
	for d: int in Daily.DIFFICULTIES:
		row.add_child(_make_card(d))

	_earlier_row = BoxContainer.new()
	_earlier_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_earlier_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_earlier_row.add_theme_constant_override(&"separation", EARLIER_GAP)
	_earlier_row.custom_minimum_size.y = UiTheme.NAV_BUTTON_SIZE.y
	column.add_child(_earlier_row)
	_earlier_label = _label("Unfinished", UiTheme.CARD_DETAIL_FONT_SIZE)
	_earlier_row.add_child(_earlier_label)

	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_theme_constant_override(&"separation", BOTTOM_GAP)
	column.add_child(bottom)
	_bottom = bottom
	leaderboard_button = _bottom_button("LeaderboardButton", "Leaderboard", bottom)
	leaderboard_button.pressed.connect(leaderboard_pressed.emit)

	keys_label = _label(KEYS_TEXT, UiTheme.CARD_DETAIL_FONT_SIZE)
	column.add_child(keys_label)

	settings_button = IconButton.new()
	settings_button.name = "SettingsButton"
	UiTheme.wire_button(settings_button)
	settings_button.set_symbol(IconButton.Icon.GEAR, "Settings")
	settings_button.pressed.connect(settings_requested.emit)
	add_child(settings_button)

	# Drawn above everything, never takes clicks.
	_ring = Control.new()
	_ring.name = "FocusRing"
	_ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.draw.connect(_draw_ring)
	# Redraw whenever the layout moves (no per-frame work).
	for c: Container in [column, row, _earlier_row, bottom]:
		c.sort_children.connect(_ring.queue_redraw)
	resized.connect(_ring.queue_redraw)
	add_child(_ring)
	focused = cards[0]
	visibility_changed.connect(_on_visibility_changed)

	UiTheme.notifier.palette_changed.connect(_apply_theme)
	_apply_theme()
	resized.connect(_relayout)
	_relayout()


## Use `p_layout` (orientation, touch sizes, safe area) from now on.
func apply_layout(p_layout: ScreenLayout) -> void:
	layout = p_layout
	_relayout()


## Sizes and arrangement for the layout (see the class docs).
func _relayout() -> void:
	if not is_node_ready():
		return
	var portrait: bool = layout.is_portrait()
	var area: Rect2 = layout.content_rect(Rect2(Vector2.ZERO, size))
	if portrait:
		area = area.grow_individual(-PORTRAIT_MARGIN, 0.0, -PORTRAIT_MARGIN, 0.0)
	_column.offset_left = area.position.x
	_column.offset_top = area.position.y
	_column.offset_right = area.end.x - size.x
	_column.offset_bottom = area.end.y - size.y
	_column.add_theme_constant_override(&"separation", PORTRAIT_COLUMN_GAP if portrait else COLUMN_GAP)
	var gear: float = layout.target(UiTheme.HUD_BUTTON_SIZE.y)
	var inset: float = PORTRAIT_MARGIN if portrait else GEAR_INSET
	var safe: Rect2 = layout.content_rect(Rect2(Vector2.ZERO, size))
	settings_button.size = Vector2(gear, gear)
	settings_button.position = Vector2(safe.end.x - inset - gear, safe.position.y + inset)
	var detail_font: int = layout.font(UiTheme.CARD_DETAIL_FONT_SIZE)
	for l: Label in [warning_label, _earlier_label, keys_label]:
		l.add_theme_font_size_override(&"font_size", detail_font)
	keys_label.visible = layout.shows_key_hints()
	keys_label.text = PORTRAIT_KEYS_TEXT if portrait else KEYS_TEXT
	keys_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if portrait else TextServer.AUTOWRAP_OFF
	warning_label.autowrap_mode = keys_label.autowrap_mode

	_cards_row.vertical = portrait
	_cards_row.add_theme_constant_override(&"separation", PORTRAIT_CARD_GAP if portrait else int(UiTheme.CARD_GAP))
	var card_size: Vector2 = UiTheme.CARD_SIZE
	if portrait:
		card_size = Vector2(minf(area.size.x, PORTRAIT_CARD_MAX_WIDTH), PORTRAIT_CARD_HEIGHT)
	for i in cards.size():
		cards[i].custom_minimum_size = card_size
		cards[i].size_flags_horizontal = Control.SIZE_SHRINK_CENTER if portrait else Control.SIZE_FILL
		_card_boxes[i].vertical = not portrait
		_card_heads[i].custom_minimum_size.x = PORTRAIT_CARD_HEAD_WIDTH if portrait else 0.0
		var box: BoxContainer = _card_boxes[i]
		box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE,
			int(PORTRAIT_CARD_PADDING if portrait else CARD_PADDING))
		var footer: Label = card_footers[i]
		footer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if portrait:
			box.offset_left = PORTRAIT_CARD_LEFT_PADDING
			box.offset_right = -PORTRAIT_FOOTER_WIDTH
			footer.offset_left = card_size.x - PORTRAIT_FOOTER_WIDTH
			footer.offset_right = -PORTRAIT_CARD_PADDING
			footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		else:
			box.offset_top = CARD_TOP_PADDING if layout.shows_key_hints() else CARD_TOP_PADDING_NO_KEYS
			box.offset_bottom = -CARD_FOOTER_HEIGHT
			footer.offset_top = card_size.y - CARD_FOOTER_HEIGHT
			footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		footer.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		footer.add_theme_font_size_override(&"font_size", detail_font)
		_card_status_lines[i].vertical = not portrait
		_card_status_lines[i].add_theme_constant_override(&"separation",
			PORTRAIT_STATUS_TIME_GAP if portrait else CARD_STATUS_TIME_GAP)
		card_times[i].add_theme_font_size_override(&"font_size",
			layout.font(UiTheme.CARD_STATUS_FONT_SIZE if portrait else UiTheme.CARD_TIME_FONT_SIZE))
		card_statuses[i].add_theme_font_size_override(&"font_size", layout.font(UiTheme.CARD_STATUS_FONT_SIZE))
		_place_keycap(i)
		# Landscape lines stack from the top, so names and statuses align
		# across the cards; portrait rows are centred vertically.
		var align: BoxContainer.AlignmentMode = BoxContainer.ALIGNMENT_CENTER if portrait \
				else BoxContainer.ALIGNMENT_BEGIN
		box.alignment = align
		_card_heads[i].alignment = BoxContainer.ALIGNMENT_CENTER if portrait else BoxContainer.ALIGNMENT_BEGIN
		_card_bodies[i].alignment = align
		var gap: int = PORTRAIT_CARD_LINE_GAP if portrait else CARD_LINE_GAP
		for c: BoxContainer in [_card_heads[i], _card_bodies[i]]:
			c.add_theme_constant_override(&"separation", gap)
		card_names[i].horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if portrait else HORIZONTAL_ALIGNMENT_CENTER
		card_names[i].add_theme_font_size_override(&"font_size",
			layout.font(UiTheme.PORTRAIT_CARD_TITLE_FONT_SIZE if portrait else UiTheme.CARD_TITLE_FONT_SIZE))
		card_pips[i].align_left = portrait
		card_pips[i].custom_minimum_size = DifficultyPips.meter_size() \
				+ Vector2(0.0, 0.0 if portrait else PIPS_BOTTOM_SPACE)
		_card_strips[i].queue_redraw()
		card_details[i].add_theme_font_size_override(&"font_size", detail_font)
		for l: Label in [card_statuses[i], card_times[i], card_details[i]]:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if portrait else HORIZONTAL_ALIGNMENT_CENTER
	_earlier_row.vertical = portrait
	_earlier_row.add_theme_constant_override(&"separation", PORTRAIT_EARLIER_GAP if portrait else EARLIER_GAP)
	_earlier_row.custom_minimum_size.y = layout.target(UiTheme.NAV_BUTTON_SIZE.y)
	for i in earlier_buttons.size():
		_size_earlier_button(earlier_buttons[i])
		earlier_buttons[i].text = _earlier_text(_earlier[i])
	for b: Button in [leaderboard_button]:
		b.custom_minimum_size = layout.target_size(Vector2(PORTRAIT_BOTTOM_BUTTON_WIDTH if portrait
			else BOTTOM_BUTTON_WIDTH, UiTheme.ACTION_BUTTON_HEIGHT))
		b.add_theme_font_size_override(&"font_size", layout.font(UiTheme.ACTION_FONT_SIZE))
	_refresh_cards()
	_fit_header(area)


## The logo above the name and the badges beside the date when they fit;
## otherwise the badges go under the date (too wide), then the logo beside
## the name (too tall), so the column always fits `area`.
func _fit_header(area: Rect2) -> void:
	_date_row.vertical = false
	_date_row.add_theme_constant_override(&"separation", DATE_BADGES_GAP)
	if _date_row.get_combined_minimum_size().x > area.size.x:
		_date_row.vertical = true
		_date_row.add_theme_constant_override(&"separation", HEADER_GAP)
	_header.vertical = true
	_header.add_theme_constant_override(&"separation", HEADER_GAP)
	logo.set_side(LOGO_SIZE)
	if _column.get_combined_minimum_size().y > area.size.y:
		_header.vertical = false
		_header.add_theme_constant_override(&"separation", HEADER_INLINE_GAP)
		logo.set_side(LOGO_INLINE_SIZE)


## The logo stands above the name (false: beside it).
func is_logo_above() -> bool:
	return _header.vertical


func _size_earlier_button(b: Button) -> void:
	# Portrait rows are full width: the text leads from the accent dot.
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT if layout.is_portrait() else HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size.y = layout.target(UiTheme.NAV_BUTTON_SIZE.y)
	b.add_theme_font_size_override(&"font_size", layout.font(UiTheme.CARD_DETAIL_FONT_SIZE))


func _label(text: String, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override(&"font_size", font_size)
	return l


func _bottom_button(node_name: String, text: String, parent: Control) -> Button:
	var b: Button = UiTheme.make_button(node_name, text)
	b.custom_minimum_size = Vector2(BOTTOM_BUTTON_WIDTH, UiTheme.ACTION_BUTTON_HEIGHT)
	b.add_theme_font_size_override(&"font_size", UiTheme.ACTION_FONT_SIZE)
	parent.add_child(b)
	return b


func _spacer(height: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = height
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _make_card(difficulty: int) -> Button:
	var card: Button = UiTheme.make_button("Card" + Daily.display_name(difficulty))
	card.custom_minimum_size = UiTheme.CARD_SIZE
	card.pressed.connect(_on_card_pressed.bind(difficulty))
	# Landscape: one column (name, pips, status, time, detail). Portrait: a
	# row, the head (name, pips) beside the body (status and time, detail).
	var strip := Control.new()
	strip.name = "Strip"
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	strip.draw.connect(_draw_strip.bind(difficulty))
	card.add_child(strip)
	_card_strips.append(strip)
	var box := BoxContainer.new()
	box.vertical = true
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, int(CARD_PADDING))
	box.alignment = BoxContainer.ALIGNMENT_BEGIN
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override(&"separation", CARD_LINE_GAP)
	card.add_child(box)
	var head := VBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override(&"separation", CARD_LINE_GAP)
	box.add_child(head)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_theme_constant_override(&"separation", CARD_LINE_GAP)
	box.add_child(body)
	var title := _label(Daily.display_name(difficulty), UiTheme.CARD_TITLE_FONT_SIZE)
	title.add_theme_font_override(&"font", UiTheme.display_font())
	head.add_child(title)
	var pips := DifficultyPips.new()
	pips.name = "Pips"
	pips.difficulty = difficulty
	head.add_child(pips)
	card_pips.append(pips)
	var line := BoxContainer.new()
	line.vertical = true
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override(&"separation", CARD_STATUS_TIME_GAP)
	body.add_child(line)
	_card_status_lines.append(line)
	var status := _label("", UiTheme.CARD_STATUS_FONT_SIZE)
	line.add_child(status)
	var time := _label("", UiTheme.CARD_TIME_FONT_SIZE)
	time.name = "Time"
	time.add_theme_font_override(&"font", UiTheme.display_numeric_font())
	line.add_child(time)
	var detail := _label("", UiTheme.CARD_DETAIL_FONT_SIZE)
	body.add_child(detail)
	var footer := _label("", UiTheme.CARD_DETAIL_FONT_SIZE)
	footer.name = "Footer"
	footer.add_theme_font_override(&"font", UiTheme.display_font())
	card.add_child(footer)
	var key_label := _label("%d" % (difficulty + 1), UiTheme.CARD_DETAIL_FONT_SIZE)
	key_label.name = "Key"
	card.add_child(key_label)
	_card_boxes.append(box)
	_card_heads.append(head)
	_card_bodies.append(body)
	cards.append(card)
	card_names.append(title)
	card_statuses.append(status)
	card_times.append(time)
	card_details.append(detail)
	card_footers.append(footer)
	card_keys.append(key_label)
	return card


## Card `i`'s key as a keycap badge in its top-right corner (desktop only).
func _place_keycap(i: int) -> void:
	var key: Label = card_keys[i]
	key.visible = layout.shows_key_hints()
	key.add_theme_font_size_override(&"font_size", layout.font(UiTheme.CARD_DETAIL_FONT_SIZE))
	var sz: Vector2 = key.get_minimum_size()
	var card_w: float = cards[i].custom_minimum_size.x
	key.size = sz
	key.position = Vector2(card_w - KEYCAP_INSET - sz.x, KEYCAP_INSET).round()


func _apply_theme() -> void:
	var p: Palette = UiTheme.palette
	_background.color = p.background
	_title.add_theme_color_override(&"font_color", p.text)
	date_label.add_theme_color_override(&"font_color", p.text_muted)
	warning_label.add_theme_color_override(&"font_color", p.text_penalty)
	_earlier_label.add_theme_color_override(&"font_color", p.text_muted)
	keys_label.add_theme_color_override(&"font_color", p.text_muted)
	UiTheme.style_button(leaderboard_button)
	UiTheme.style_button(settings_button)
	_ring.queue_redraw()
	for b in earlier_buttons:
		UiTheme.style_button(b)
	_refresh_cards()


## Show `p_today` with one status per difficulty (index = Daily.Difficulty)
## and the earlier dailies that still need the player.
func show_day(p_today: String, statuses: Array[DailyStatus], earlier: Array[DailyStatus]) -> void:
	today = p_today
	_statuses = statuses
	_earlier = earlier
	date_label.text = Daily.long_date(today)
	for b in earlier_buttons:
		b.queue_free()
	earlier_buttons.clear()
	for s in earlier:
		var b: Button = UiTheme.make_button("Earlier%d" % earlier_buttons.size())
		b.draw.connect(_draw_earlier_dot.bind(b, s.difficulty))
		_size_earlier_button(b)
		b.text = _earlier_text(s)
		b.pressed.connect(_on_earlier_pressed.bind(s.date, s.difficulty))
		UiTheme.style_button(b)
		_earlier_row.add_child(b)
		earlier_buttons.append(b)
	_earlier_label.visible = not earlier.is_empty()
	var states: Array[int] = []
	for st: DailyStatus in statuses:
		states.append(st.state)
	badges.set_states(states)
	_relayout()  # the Unfinished rows change the column's height


## The accent dot leading an earlier daily's button (muted while disabled).
func _draw_earlier_dot(b: Button, difficulty: int) -> void:
	var p: Palette = UiTheme.palette
	b.draw_circle(Vector2(EARLIER_DOT_X, b.size.y * 0.5), EARLIER_DOT_RADIUS,
		p.pip_off if b.disabled else p.difficulty_accent(difficulty), true, -1.0, true)


## An earlier daily's button text. On touch the text is bigger, so it drops
## "in progress" (the time says it) and three still fit 1280 wide.
func _earlier_text(s: DailyStatus) -> String:
	var what: String = "save result"
	if s.state == DailyStatus.State.IN_PROGRESS:
		what = ("" if layout.touch else "in progress ") + TimeFormat.format_time(s.score_s)
	return EARLIER_DOT_ROOM + "%s · %s — %s  " % [Daily.display_name(s.difficulty), Daily.short_date(s.date), what]


## Show `text` under the date (empty hides it).
func set_warning(text: String) -> void:
	warning_label.text = text
	warning_label.visible = text != ""
	_relayout()


## Mark `difficulty`'s card as preparing (NO_PREPARING clears it).
func set_preparing(difficulty: int) -> void:
	preparing = difficulty
	_refresh_cards()


func _refresh_cards() -> void:
	if cards.is_empty():
		return
	var p: Palette = UiTheme.palette
	for i in cards.size():
		var status: DailyStatus = _statuses[i] if i < _statuses.size() else null
		var accent: Color = p.difficulty_accent(i)
		var status_color: Color = p.text_muted
		var time_color: Color = p.text
		if i == preparing:
			card_statuses[i].text = "Preparing puzzle…"
			card_times[i].text = NO_TIME
			card_details[i].text = _cancel_text()
			card_footers[i].text = "Cancel  ›"
		elif status != null:
			card_statuses[i].text = status.state_text()
			card_times[i].text = status.time_text() if status.time_text() != "" else NO_TIME
			card_details[i].text = status.detail_text()
			card_footers[i].text = status.action_text() + "  ›"
			if status.state != DailyStatus.State.NOT_STARTED:
				status_color = accent
			else:
				time_color = p.pip_off
		else:
			card_statuses[i].text = ""
			card_times[i].text = ""
			card_details[i].text = ""
			card_footers[i].text = ""
		cards[i].disabled = preparing != NO_PREPARING and i != preparing
		UiTheme.style_button(cards[i], i == preparing, UiTheme.Elevation.CARD)
		var muted_mark: Color = p.pip_off
		card_pips[i].fill_override = p.text_on_active if i == preparing \
				else (muted_mark if cards[i].disabled else DifficultyPips.NO_OVERRIDE)
		card_pips[i].empty_override = UiTheme.faint(p.text_on_active) if i == preparing else DifficultyPips.NO_OVERRIDE
		_card_strips[i].queue_redraw()
		var key_label: Label = card_keys[i]
		var labels: Array[Label] = [card_names[i], card_statuses[i], card_times[i], card_details[i], card_footers[i]]
		if i == preparing:
			# Readable on the active (blue) look.
			for l: Label in labels:
				l.add_theme_color_override(&"font_color", p.text_on_active)
			key_label.add_theme_color_override(&"font_color", p.text_on_active)
		elif cards[i].disabled:
			for l: Label in labels:
				l.add_theme_color_override(&"font_color", p.text_disabled)
			key_label.add_theme_color_override(&"font_color", p.text_disabled)
		else:
			card_names[i].add_theme_color_override(&"font_color", p.text)
			card_statuses[i].add_theme_color_override(&"font_color", status_color)
			card_times[i].add_theme_color_override(&"font_color", time_color)
			card_details[i].add_theme_color_override(&"font_color", p.text_muted)
			card_footers[i].add_theme_color_override(&"font_color", accent)
			key_label.add_theme_color_override(&"font_color", p.text_muted)
		var cap: StyleBoxFlat = UiTheme.box(p.background, p.button_border, 1, UiTheme.KEYCAP_RADIUS)
		cap.content_margin_left = KEYCAP_PADDING.x
		cap.content_margin_right = KEYCAP_PADDING.x
		cap.content_margin_top = KEYCAP_PADDING.y
		cap.content_margin_bottom = KEYCAP_PADDING.y
		key_label.add_theme_stylebox_override(&"normal", cap)
		_place_keycap(i)
	for b in earlier_buttons:
		b.disabled = preparing != NO_PREPARING
		b.queue_redraw()
	leaderboard_button.disabled = false
	if not _is_navigable(focused):
		focused = cards[preparing] if preparing != NO_PREPARING else cards[0]
	_ring.queue_redraw()


## The accent strip of `difficulty`'s card: along the top edge (landscape)
## or the left edge (portrait), following the card's rounded corners. Not on
## the preparing card (it is filled with the active colour); muted on a
## disabled card.
func _draw_strip(difficulty: int) -> void:
	var strip: Control = _card_strips[difficulty]
	if difficulty == preparing:
		return
	var p: Palette = UiTheme.palette
	var color: Color = p.pip_off if cards[difficulty].disabled else p.difficulty_accent(difficulty)
	var portrait: bool = layout.is_portrait()
	strip.draw_style_box(UiTheme.strip_box(color, SIDE_LEFT if portrait else SIDE_TOP),
		Rect2(Vector2.ZERO, strip.size))
	if not portrait:
		# A hairline over the footer band.
		var y: float = strip.size.y - CARD_FOOTER_HEIGHT
		strip.draw_line(Vector2(CARD_PADDING, y), Vector2(strip.size.x - CARD_PADDING, y), p.panel_border, 1.0)


## How to cancel a puzzle being prepared, in this layout's words.
func _cancel_text() -> String:
	if not layout.shows_key_hints():
		return "Tap again to cancel"
	return ("Tap again" if layout.touch else "Click") + " or press Esc to cancel"


## Esc, and the Android back button (Main): cancel the puzzle being
## prepared. Returns false when there was nothing to cancel (Main then quits
## on the back button; Esc does nothing).
func go_back() -> bool:
	if preparing == NO_PREPARING:
		return false
	cancel_requested.emit()
	return true


func _on_card_pressed(difficulty: int) -> void:
	card_pressed.emit(today, difficulty)


func _on_earlier_pressed(date: String, difficulty: int) -> void:
	card_pressed.emit(date, difficulty)


# --- Keyboard selection ------------------------------------------------------

## Every item the ring can rest on, in Tab order.
func nav_items() -> Array[Button]:
	var out: Array[Button] = []
	out.append_array(cards)
	out.append_array(earlier_buttons)
	out.append(leaderboard_button)
	return out


func _is_navigable(b: Button) -> bool:
	return b != null and is_instance_valid(b) and not b.is_queued_for_deletion() and not b.disabled \
			and nav_items().has(b)


## Move the ring one step in Tab order (`step` +1 / -1), wrapping and
## skipping disabled items.
func focus_step(step: int) -> void:
	var items: Array[Button] = nav_items()
	var i: int = items.find(focused)
	if i < 0:
		i = -1 if step > 0 else items.size()
	for _n in items.size():
		i = posmod(i + step, items.size())
		if _is_navigable(items[i]):
			_set_focus(items[i])
			return


## Move the ring to the nearest enabled item in direction `dir` (screen
## space), if any: same row for left / right, the next row for up / down.
func focus_direction(dir: Vector2i) -> void:
	if not _is_navigable(focused):
		focus_step(1)
		return
	var from: Vector2 = focused.get_global_rect().get_center()
	var best: Button = null
	var best_score: float = INF
	for b in nav_items():
		if b == focused or not _is_navigable(b):
			continue
		var d: Vector2 = b.get_global_rect().get_center() - from
		var along: float = d.x * dir.x + d.y * dir.y
		if along <= 1.0:
			continue
		var across: float = absf(d.y) if dir.x != 0 else absf(d.x)
		if dir.x != 0 and across > 40.0:
			continue  # left / right stay in the row
		var score: float = along + across * 2.0 if dir.x != 0 else along * 4.0 + across
		if score < best_score:
			best_score = score
			best = b
	if best != null:
		_set_focus(best)
	else:
		_set_focus(focused)  # nothing there; just make the ring visible


## Show the ring without moving it (on the first navigable item if the
## selected one can't be used).
func reveal_focus() -> void:
	if _is_navigable(focused):
		_set_focus(focused)
	else:
		focused = null
		focus_step(1)


func _set_focus(b: Button) -> void:
	focused = b
	focus_visible = true
	_ring.queue_redraw()


## Press the item under the ring (if it is shown and enabled; a disabled one
## moves the ring to the next usable item instead).
func activate_focused() -> void:
	if not focus_visible:
		return
	if not _is_navigable(focused):
		reveal_focus()
		return
	focused.pressed.emit()


func _on_visibility_changed() -> void:
	if visible:
		focus_visible = false
		_ring.queue_redraw()


func _draw_ring() -> void:
	if not focus_visible or not _is_navigable(focused):
		return
	var to_local: Transform2D = _ring.get_global_transform().affine_inverse()
	var r: Rect2 = to_local * focused.get_global_rect()
	r = r.grow(UiTheme.FOCUS_RING_GROW)
	var sb: StyleBoxFlat = UiTheme.box(Color.TRANSPARENT, UiTheme.palette.selected_outline,
		UiTheme.FOCUS_RING_WIDTH, UiTheme.CORNER_RADIUS + int(UiTheme.FOCUS_RING_GROW))
	sb.draw_center = false
	_ring.draw_style_box(sb, r)


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or not is_visible_in_tree():
		return
	if key.ctrl_pressed or key.alt_pressed or key.meta_pressed:
		return
	var handled: bool = true
	var digit: int = KeyInput.digit(key)
	var nav: bool = key.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_TAB]
	if nav and not focus_visible:
		reveal_focus()  # the first navigation key only shows the ring
		get_viewport().set_input_as_handled()
		return
	match key.keycode:
		KEY_LEFT:
			focus_direction(Vector2i.LEFT)
		KEY_RIGHT:
			focus_direction(Vector2i.RIGHT)
		KEY_UP:
			focus_direction(Vector2i.UP)
		KEY_DOWN:
			focus_direction(Vector2i.DOWN)
		KEY_TAB:
			focus_step(-1 if key.shift_pressed else 1)
		_:
			handled = false
	if not handled and not key.echo:
		handled = true
		if digit >= 1 and digit <= cards.size():
			if not cards[digit - 1].disabled:
				_on_card_pressed(digit - 1)
		elif key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER or key.keycode == KEY_SPACE:
			if focus_visible:
				activate_focused()
			else:
				reveal_focus()
		elif key.keycode == KEY_L:
			leaderboard_pressed.emit()
		elif key.keycode == KEY_S:
			settings_requested.emit()
		elif key.keycode == KEY_ESCAPE and go_back():
			pass
		else:
			handled = false
	if handled:
		get_viewport().set_input_as_handled()

## Main draws one shared Backdrop behind every screen (Stage 10): it hides
## this screen's own opaque base colour (kept, and still themed, for the
## screen used on its own).
func show_own_background(on: bool) -> void:
	_background.visible = on
