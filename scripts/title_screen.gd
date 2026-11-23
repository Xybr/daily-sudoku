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
## Keys (while visible): 1 / 2 / 3 open Easy / Medium / Hard, L opens the
## leaderboard, Esc cancels preparing. Buttons never take keyboard focus.

signal card_pressed(date: String, difficulty: int)
signal leaderboard_pressed
## Esc while a puzzle is being prepared.
signal cancel_requested

const NO_PREPARING: int = -1

## Index = Daily.Difficulty.
var cards: Array[Button] = []
var card_names: Array[Label] = []
var card_statuses: Array[Label] = []
var card_details: Array[Label] = []
## The small "1" / "2" / "3" key label on each card.
var card_keys: Array[Label] = []
var leaderboard_button: Button
## Buttons for the earlier dailies, in the order given to show_day().
var earlier_buttons: Array[Button] = []
var today: String = ""
var date_label: Label
## The difficulty being prepared, or NO_PREPARING.
var preparing: int = NO_PREPARING

var _statuses: Array[DailyStatus] = []
var _earlier: Array[DailyStatus] = []
var _background: ColorRect
var _title: Label
var _earlier_row: HBoxContainer
var _earlier_label: Label
var _keys_label: Label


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
	column.add_theme_constant_override(&"separation", 18)
	add_child(column)

	_title = _label("Daily Sudoku", UiTheme.SCREEN_TITLE_FONT_SIZE)
	column.add_child(_title)
	date_label = _label("", UiTheme.SUBTITLE_FONT_SIZE)
	column.add_child(date_label)
	column.add_child(_spacer(14.0))

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", int(UiTheme.CARD_GAP))
	column.add_child(row)
	for d: int in Daily.DIFFICULTIES:
		row.add_child(_make_card(d))

	_earlier_row = HBoxContainer.new()
	_earlier_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_earlier_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_earlier_row.add_theme_constant_override(&"separation", 12)
	_earlier_row.custom_minimum_size.y = UiTheme.NAV_BUTTON_SIZE.y
	column.add_child(_earlier_row)
	_earlier_label = _label("Unfinished:", UiTheme.CARD_DETAIL_FONT_SIZE)
	_earlier_row.add_child(_earlier_label)

	leaderboard_button = Button.new()
	leaderboard_button.name = "LeaderboardButton"
	leaderboard_button.text = "Leaderboard"
	leaderboard_button.focus_mode = Control.FOCUS_NONE
	leaderboard_button.custom_minimum_size = Vector2(240.0, UiTheme.ACTION_BUTTON_HEIGHT)
	leaderboard_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	leaderboard_button.add_theme_font_size_override(&"font_size", UiTheme.ACTION_FONT_SIZE)
	leaderboard_button.pressed.connect(leaderboard_pressed.emit)
	column.add_child(leaderboard_button)

	_keys_label = _label("Keys: 1 / 2 / 3 open a puzzle  ·  L leaderboard", UiTheme.CARD_DETAIL_FONT_SIZE)
	column.add_child(_keys_label)

	UiTheme.notifier.palette_changed.connect(_apply_theme)
	_apply_theme()


func _label(text: String, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override(&"font_size", font_size)
	return l


func _spacer(height: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = height
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _make_card(difficulty: int) -> Button:
	var card := Button.new()
	card.name = "Card" + Daily.display_name(difficulty)
	card.focus_mode = Control.FOCUS_NONE
	card.custom_minimum_size = UiTheme.CARD_SIZE
	card.pressed.connect(_on_card_pressed.bind(difficulty))
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 20)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override(&"separation", 10)
	card.add_child(box)
	var key_label := _label("%d" % (difficulty + 1), UiTheme.CARD_DETAIL_FONT_SIZE)
	key_label.name = "Key"
	box.add_child(key_label)
	var title := _label(Daily.display_name(difficulty), UiTheme.CARD_TITLE_FONT_SIZE)
	box.add_child(title)
	var status := _label("", UiTheme.CARD_STATUS_FONT_SIZE)
	box.add_child(status)
	var detail := _label("", UiTheme.CARD_DETAIL_FONT_SIZE)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(detail)
	cards.append(card)
	card_names.append(title)
	card_statuses.append(status)
	card_details.append(detail)
	card_keys.append(key_label)
	return card


func _apply_theme() -> void:
	var p: Palette = UiTheme.palette
	_background.color = p.background
	_title.add_theme_color_override(&"font_color", p.text)
	date_label.add_theme_color_override(&"font_color", p.text_muted)
	_earlier_label.add_theme_color_override(&"font_color", p.text_muted)
	_keys_label.add_theme_color_override(&"font_color", p.text_muted)
	UiTheme.style_button(leaderboard_button)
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
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size.y = UiTheme.NAV_BUTTON_SIZE.y
		b.add_theme_font_size_override(&"font_size", UiTheme.CARD_DETAIL_FONT_SIZE)
		b.text = "  %s · %s — %s  " % [Daily.display_name(s.difficulty), Daily.short_date(s.date),
			"in progress " + TimeFormat.format_time(s.score_s) if s.state == DailyStatus.State.IN_PROGRESS
				else "save result"]
		b.pressed.connect(_on_earlier_pressed.bind(s.date, s.difficulty))
		UiTheme.style_button(b)
		_earlier_row.add_child(b)
		earlier_buttons.append(b)
	_earlier_label.visible = not earlier.is_empty()
	_refresh_cards()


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
		var color: Color = p.text_muted
		if i == preparing:
			card_statuses[i].text = "Preparing puzzle…"
			card_details[i].text = "Click or press Esc to cancel"
			color = p.accent
		elif status != null:
			card_statuses[i].text = status.status_text()
			card_details[i].text = status.detail_text()
			if status.state == DailyStatus.State.IN_PROGRESS:
				color = p.accent
			elif status.state == DailyStatus.State.SOLVED:
				color = p.solved
		else:
			card_statuses[i].text = ""
			card_details[i].text = ""
		cards[i].disabled = preparing != NO_PREPARING and i != preparing
		UiTheme.style_button(cards[i], i == preparing)
		var key_label: Label = card_keys[i]
		if i == preparing:
			# Readable on the active (blue) look.
			for l: Label in [card_names[i], card_statuses[i], card_details[i]]:
				l.add_theme_color_override(&"font_color", p.text_on_active)
			key_label.add_theme_color_override(&"font_color", p.pad_count_active)
		elif cards[i].disabled:
			for l: Label in [card_names[i], card_statuses[i], card_details[i], key_label]:
				l.add_theme_color_override(&"font_color", p.text_disabled)
		else:
			card_names[i].add_theme_color_override(&"font_color", p.text)
			card_statuses[i].add_theme_color_override(&"font_color", color)
			card_details[i].add_theme_color_override(&"font_color", p.text_muted)
			key_label.add_theme_color_override(&"font_color", p.text_disabled)
	for b in earlier_buttons:
		b.disabled = preparing != NO_PREPARING
	leaderboard_button.disabled = false


func _on_card_pressed(difficulty: int) -> void:
	card_pressed.emit(today, difficulty)


func _on_earlier_pressed(date: String, difficulty: int) -> void:
	card_pressed.emit(date, difficulty)


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or not is_visible_in_tree():
		return
	if key.ctrl_pressed or key.alt_pressed or key.meta_pressed:
		return
	var handled: bool = true
	var digit: int = KeyInput.digit(key)
	if digit >= 1 and digit <= cards.size():
		if not cards[digit - 1].disabled:
			_on_card_pressed(digit - 1)
	elif key.keycode == KEY_L:
		leaderboard_pressed.emit()
	elif key.keycode == KEY_ESCAPE and preparing != NO_PREPARING:
		cancel_requested.emit()
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()
