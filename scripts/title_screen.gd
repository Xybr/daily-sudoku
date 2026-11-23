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
## leaderboard, T toggles the theme, Esc cancels preparing. Arrows and Tab /
## Shift+Tab move a drawn selection ring between the enabled items (cards,
## earlier dailies, Leaderboard, theme button); Enter / Space activate it.
## The ring is hidden whenever the screen is shown; the first arrow, Tab,
## Enter or Space only reveals it (where it was, or on the first usable item). Buttons never
## take Godot keyboard focus: the ring is drawn by this screen.

signal card_pressed(date: String, difficulty: int)
signal leaderboard_pressed
## Esc while a puzzle is being prepared.
signal cancel_requested
## The theme button or T.
signal theme_toggle_requested

const NO_PREPARING: int = -1

## Index = Daily.Difficulty.
var cards: Array[Button] = []
var card_names: Array[Label] = []
var card_statuses: Array[Label] = []
var card_details: Array[Label] = []
## The small "1" / "2" / "3" key label on each card.
var card_keys: Array[Label] = []
var leaderboard_button: Button
## "Dark mode" / "Light mode" (names the theme it switches to).
var theme_button: Button
## The item under the keyboard selection ring (a card, an earlier daily, the
## Leaderboard or the theme button).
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

var _statuses: Array[DailyStatus] = []
var _earlier: Array[DailyStatus] = []
var _background: ColorRect
var _title: Label
var _earlier_row: HBoxContainer
var _earlier_label: Label
var _keys_label: Label
var _ring: Control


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
	warning_label = _label("", UiTheme.CARD_DETAIL_FONT_SIZE)
	warning_label.visible = false
	column.add_child(warning_label)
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

	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_theme_constant_override(&"separation", 16)
	column.add_child(bottom)
	leaderboard_button = _bottom_button("LeaderboardButton", "Leaderboard", bottom)
	leaderboard_button.pressed.connect(leaderboard_pressed.emit)
	theme_button = _bottom_button("ThemeButton", "Dark mode", bottom)
	theme_button.pressed.connect(theme_toggle_requested.emit)

	_keys_label = _label("1 / 2 / 3 open a puzzle  ·  arrows or Tab, Enter to choose  ·  L leaderboard  ·  T theme",
		UiTheme.CARD_DETAIL_FONT_SIZE)
	column.add_child(_keys_label)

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


func _label(text: String, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override(&"font_size", font_size)
	return l


func _bottom_button(node_name: String, text: String, parent: Control) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(220.0, UiTheme.ACTION_BUTTON_HEIGHT)
	b.add_theme_font_size_override(&"font_size", UiTheme.ACTION_FONT_SIZE)
	parent.add_child(b)
	return b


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
	warning_label.add_theme_color_override(&"font_color", p.text_penalty)
	_earlier_label.add_theme_color_override(&"font_color", p.text_muted)
	_keys_label.add_theme_color_override(&"font_color", p.text_muted)
	UiTheme.style_button(leaderboard_button)
	UiTheme.style_button(theme_button)
	theme_button.text = "Light mode" if p.is_dark else "Dark mode"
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


## Show `text` under the date (empty hides it).
func set_warning(text: String) -> void:
	warning_label.text = text
	warning_label.visible = text != ""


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
	if not _is_navigable(focused):
		focused = cards[preparing] if preparing != NO_PREPARING else cards[0]
	_ring.queue_redraw()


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
	out.append(theme_button)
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
	var sb: StyleBoxFlat = UiTheme.box(Color(0, 0, 0, 0), UiTheme.palette.selected_outline,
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
		elif key.keycode == KEY_T:
			theme_toggle_requested.emit()
		elif key.keycode == KEY_ESCAPE and preparing != NO_PREPARING:
			cancel_requested.emit()
		else:
			handled = false
	if handled:
		get_viewport().set_input_as_handled()
