class_name SettingsPanel
extends Control
## The Settings panel (Stage 10): an in-scene dialog like ConfirmPanel (a
## dim over the whole screen that swallows clicks, a centred card) with
## three rows of segmented choices and Done:
##   Sound      On | Off
##   Vibration  On | Off             (phones and tablets only)
##   Theme      System | Light | Dark
## Main owns it (above every screen), opens it from the title's gear and the
## game's pause cover, applies and saves each change at once (`changed`),
## and closes it on Done, Esc, the Android back button or a click outside
## the card (`closed`). A view only: the values live in Settings.
##
## Keys (taken in its own _input while open; every key is swallowed): Up /
## Down / Tab / Shift+Tab move the selected row (the first one only shows
## the ring), Left / Right pick the previous / next choice, Enter / Space
## step the row's choice (or press Done), Esc closes. Buttons never take
## Godot focus; the ring is drawn.
##
## Children are placed by _layout() (no containers), so everything is where
## it is drawn the moment the panel opens. It fades in over
## UiTheme.PANEL_FADE_SECONDS; any input finishes the fade.

## A value changed (read sound / vibration / theme_mode).
signal changed
signal closed

enum Row { SOUND, VIBRATION, THEME, DONE }

const CARD_WIDTH: float = 500.0
const PADDING: float = 28.0
const GAP: float = 14.0
## Between a row's label and its choices.
const LABEL_GAP: float = 16.0
const ROW_HEIGHT: float = 48.0
const DONE_WIDTH: float = 200.0
const SIDE_MARGIN: float = ScreenLayout.PORTRAIT_MARGIN
const ON_OFF: Array[String] = ["On", "Off"]
const THEME_TEXTS: Array[String] = ["System", "Light", "Dark"]

var sound: bool = true
var vibration: bool = true
var theme_mode: Settings.ThemeMode = Settings.ThemeMode.SYSTEM
## The Vibration row is shown (a phone or tablet).
var show_vibration: bool = false
var layout: ScreenLayout = ScreenLayout.new()
## [On, Off] and [System, Light, Dark].
var sound_buttons: Array[Button] = []
var vibration_buttons: Array[Button] = []
var theme_buttons: Array[Button] = []
var done_button: Button
## The row under the keyboard ring (Row), and whether the ring is shown.
var selected_row: int = Row.SOUND
var ring_visible: bool = false

var _card: Panel
var _title: Label
## Per row (SOUND, VIBRATION, THEME): its label and its track.
var _labels: Array[Label] = []
var _tracks: Array[Panel] = []
var _ring: Control
var _fade: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card = Panel.new()
	_card.name = "Card"
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_card)
	_title = Label.new()
	_title.text = "Settings"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override(&"font_size", UiTheme.DIALOG_TITLE_FONT_SIZE)
	_title.add_theme_font_override(&"font", UiTheme.display_font())
	_card.add_child(_title)
	for row_name: String in ["Sound", "Vibration", "Theme"]:
		var l := Label.new()
		l.text = row_name
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_card.add_child(l)
		_labels.append(l)
		var track := Panel.new()
		track.name = row_name + "Track"
		track.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_card.add_child(track)
		_tracks.append(track)
	# Sound and Vibration confirm the NEW state (their tap comes after the
	# change applies: silent / still when switched off); Theme taps as usual.
	sound_buttons = _segments("Sound", ON_OFF, _user_pick.bind(Row.SOUND), false)
	vibration_buttons = _segments("Vibration", ON_OFF, _user_pick.bind(Row.VIBRATION), false)
	theme_buttons = _segments("Theme", THEME_TEXTS, _user_pick.bind(Row.THEME), true)
	done_button = UiTheme.make_button("DoneButton", "Done")
	done_button.pressed.connect(close)
	_card.add_child(done_button)
	_ring = Control.new()
	_ring.name = "Ring"
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.draw.connect(_draw_ring)
	_card.add_child(_ring)
	resized.connect(_layout)
	UiTheme.notifier.palette_changed.connect(_apply_theme)
	_apply_theme()
	visible = false


func _segments(row_name: String, texts: Array[String], on_pick: Callable, tap: bool) -> Array[Button]:
	var out: Array[Button] = []
	for i in texts.size():
		var b: Button = UiTheme.make_button(row_name + texts[i], texts[i], tap)
		b.pressed.connect(func() -> void: on_pick.call(i))
		_card.add_child(b)
		out.append(b)
	return out


func _apply_theme() -> void:
	var p: Palette = UiTheme.palette
	_card.add_theme_stylebox_override(&"panel", UiTheme.panel_box())
	_title.add_theme_color_override(&"font_color", p.text)
	for l: Label in _labels:
		l.add_theme_color_override(&"font_color", p.text)
	for t: Panel in _tracks:
		t.add_theme_stylebox_override(&"panel", UiTheme.track_box())
	UiTheme.style_button(done_button, true)  # the primary action
	_show_values()
	queue_redraw()


## Show the panel with these values (the Vibration row only with
## `p_show_vibration`), the first row selected and the ring hidden.
func open(p_sound: bool, p_vibration: bool, p_theme: Settings.ThemeMode, p_show_vibration: bool) -> void:
	sound = p_sound
	vibration = p_vibration
	theme_mode = p_theme
	show_vibration = p_show_vibration
	selected_row = Row.SOUND
	ring_visible = false
	_show_values()
	visible = true
	_layout()
	finish_fade()
	var seconds: float = UiTheme.motion(UiTheme.PANEL_FADE_SECONDS)
	if seconds > 0.0 and is_inside_tree():
		modulate.a = 0.0
		_fade = create_tween()
		_fade.tween_property(self, ^"modulate:a", 1.0, seconds).set_ease(Tween.EASE_OUT)


func is_open() -> bool:
	return visible


func is_fading() -> bool:
	return _fade != null and _fade.is_valid() and _fade.is_running()


func finish_fade() -> void:
	if _fade != null and _fade.is_valid():
		_fade.kill()
	_fade = null
	modulate.a = 1.0


## Hide the panel (no-op while closed).
func close() -> void:
	if not visible:
		return
	finish_fade()
	visible = false
	closed.emit()


func set_sound(on: bool) -> void:
	_change(func() -> void: sound = on)


func set_vibration(on: bool) -> void:
	_change(func() -> void: vibration = on)


func set_theme_mode(mode: Settings.ThemeMode) -> void:
	_change(func() -> void: theme_mode = clampi(mode, 0, THEME_TEXTS.size() - 1) as Settings.ThemeMode)


## Apply `change`; emit `changed` if a value moved.
func _change(change: Callable) -> void:
	var before: Array = [sound, vibration, theme_mode]
	change.call()
	_show_values()
	if before != [sound, vibration, theme_mode]:
		changed.emit()


## The choice row `row` shows (an index into its buttons).
func choice_of(row: int) -> int:
	match row:
		Row.SOUND:
			return 0 if sound else 1
		Row.VIBRATION:
			return 0 if vibration else 1
	return theme_mode


func _buttons_of(row: int) -> Array[Button]:
	match row:
		Row.SOUND:
			return sound_buttons
		Row.VIBRATION:
			return vibration_buttons
		Row.THEME:
			return theme_buttons
	var done: Array[Button] = [done_button]
	return done


func _show_values() -> void:
	if done_button == null:
		return
	var p: Palette = UiTheme.palette
	for row: int in [Row.SOUND, Row.VIBRATION, Row.THEME]:
		var buttons: Array[Button] = _buttons_of(row)
		for i in buttons.size():
			UiTheme.style_choice(buttons[i], i == choice_of(row))
	for b: Button in vibration_buttons:
		b.visible = show_vibration
	_labels[Row.VIBRATION].visible = show_vibration
	_tracks[Row.VIBRATION].visible = show_vibration
	_ring.queue_redraw()


## The rows shown, in order (Done last).
func rows() -> Array[int]:
	var out: Array[int] = [Row.SOUND]
	if show_vibration:
		out.append(Row.VIBRATION)
	out.append_array([Row.THEME, Row.DONE])
	return out


## The card's rect in global (canvas) coordinates.
func card_rect() -> Rect2:
	return _card.get_global_rect()


## Safe area, tap targets and text sizes from `p_layout`.
func apply_layout(p_layout: ScreenLayout) -> void:
	layout = p_layout
	_layout()


func _layout() -> void:
	if done_button == null:
		return
	var font: int = layout.font(UiTheme.DIALOG_TEXT_FONT_SIZE)
	var button_font: int = layout.font(UiTheme.ACTION_FONT_SIZE)
	for l: Label in _labels:
		l.add_theme_font_size_override(&"font_size", font)
	for row: int in [Row.SOUND, Row.VIBRATION, Row.THEME, Row.DONE]:
		for b: Button in _buttons_of(row):
			b.add_theme_font_size_override(&"font_size", button_font if row == Row.DONE else font)
	var area: Rect2 = layout.content_rect(Rect2(Vector2.ZERO, size))
	var card_w: float = minf(CARD_WIDTH, area.size.x - SIDE_MARGIN * 2.0)
	var inner: float = card_w - PADDING * 2.0
	var row_h: float = layout.target(ROW_HEIGHT)
	var track_h: float = row_h + UiTheme.TRACK_PADDING * 2.0
	var label_w: float = 0.0
	for l: Label in _labels:
		label_w = maxf(label_w, l.get_minimum_size().x)
	var title_h: float = _title.get_minimum_size().y
	var y: float = PADDING
	_title.position = Vector2(PADDING, y)
	_title.size = Vector2(inner, title_h)
	y += title_h + GAP
	var track_x: float = PADDING + label_w + LABEL_GAP
	var track_w: float = card_w - PADDING - track_x
	for row: int in [Row.SOUND, Row.VIBRATION, Row.THEME]:
		if row == Row.VIBRATION and not show_vibration:
			continue
		_labels[row].position = Vector2(PADDING, y)
		_labels[row].size = Vector2(label_w, track_h)
		_tracks[row].position = Vector2(track_x, y)
		_tracks[row].size = Vector2(track_w, track_h)
		var buttons: Array[Button] = _buttons_of(row)
		var seg_w: float = (track_w - UiTheme.TRACK_PADDING * 2.0) / buttons.size()
		for i in buttons.size():
			buttons[i].position = Vector2(track_x + UiTheme.TRACK_PADDING + seg_w * i, y + UiTheme.TRACK_PADDING)
			buttons[i].size = Vector2(seg_w, row_h)
		y += track_h + GAP
	y += GAP
	var done_w: float = minf(inner, maxf(DONE_WIDTH, layout.target(0.0)))
	done_button.position = Vector2((card_w - done_w) * 0.5, y)
	done_button.size = Vector2(done_w, row_h)
	y += row_h + PADDING
	_card.size = Vector2(card_w, y)
	_card.position = (area.position + (area.size - _card.size) * 0.5).round()
	_ring.position = Vector2.ZERO
	_ring.size = _card.size
	_ring.queue_redraw()


## The rect (card coordinates) the ring goes around for `row`.
func _row_rect(row: int) -> Rect2:
	if row == Row.DONE:
		return Rect2(done_button.position, done_button.size)
	return Rect2(_tracks[row].position, _tracks[row].size)


func _draw_ring() -> void:
	if not ring_visible:
		return
	var sb: StyleBoxFlat = UiTheme.box(Color.TRANSPARENT, UiTheme.palette.selected_outline,
		UiTheme.FOCUS_RING_WIDTH, UiTheme.CORNER_RADIUS + int(UiTheme.FOCUS_RING_GROW))
	sb.draw_center = false
	_ring.draw_style_box(sb, _row_rect(selected_row).grow(UiTheme.FOCUS_RING_GROW))


## Apply one key while open. Always returns true: an open panel swallows
## every key, so nothing behind it can act.
func handle_key(key: InputEventKey) -> bool:
	if not key.pressed:
		return true
	finish_fade()
	var nav: bool = key.keycode in [KEY_UP, KEY_DOWN, KEY_TAB, KEY_LEFT, KEY_RIGHT]
	if key.echo and not nav:
		return true
	if key.keycode == KEY_ESCAPE:
		close()
		return true
	if nav and not ring_visible:
		ring_visible = true  # the first navigation key only shows the ring
		_ring.queue_redraw()
		return true
	var order: Array[int] = rows()
	var at: int = maxi(0, order.find(selected_row))
	match key.keycode:
		KEY_UP:
			_select(order[posmod(at - 1, order.size())])
		KEY_DOWN:
			_select(order[posmod(at + 1, order.size())])
		KEY_TAB:
			_select(order[posmod(at + (-1 if key.shift_pressed else 1), order.size())])
		KEY_LEFT, KEY_RIGHT:
			_key_pick(selected_row, choice_of(selected_row) + (1 if key.keycode == KEY_RIGHT else -1), false)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			if not ring_visible:
				ring_visible = true
				_ring.queue_redraw()
			elif selected_row == Row.DONE:
				close()
			else:
				_key_pick(selected_row, choice_of(selected_row) + 1, true)
	return true


## A key picked a choice: apply it, then the tap confirms it.
func _key_pick(row: int, index: int, wrap: bool) -> void:
	_pick(row, index, wrap)
	Feedback.cue_tap()


func _select(row: int) -> void:
	selected_row = row
	ring_visible = true
	_ring.queue_redraw()


## The player picked choice `index` on `row` (a click or a key): apply it,
## then confirm it with the tap (Sound / Vibration: in their new state).
func _user_pick(index: int, row: int) -> void:
	_pick(row, index, false)
	if row != Row.THEME:  # Theme clicks tap through the button seam
		Feedback.cue_tap()


## Pick choice `index` on `row` (wrapping when `wrap`, else clamped).
func _pick(row: int, index: int, wrap: bool) -> void:
	var n: int = _buttons_of(row).size()
	if row == Row.DONE:
		return
	index = posmod(index, n) if wrap else clampi(index, 0, n - 1)
	match row:
		Row.SOUND:
			set_sound(index == 0)
		Row.VIBRATION:
			set_vibration(index == 0)
		Row.THEME:
			set_theme_mode(index as Settings.ThemeMode)


func _draw() -> void:
	UiTheme.draw_scrim(self, Rect2(Vector2.ZERO, size), UiTheme.palette.overlay_dim)


## A click outside the card closes the panel; nothing reaches the screen
## behind it.
func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null:
		return
	accept_event()
	if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not _card.get_rect().has_point(mb.position):
		close()


## While open, every key comes here first (this _input runs before Main's
## and every screen's: the panel is Main's last child) and stops: nothing
## beneath sees it. Any press also finishes the fade-in (a click still
## acts).
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if is_fading() and (event is InputEventMouseButton or event is InputEventScreenTouch) and event.is_pressed():
		finish_fade()
	var key := event as InputEventKey
	if key != null:
		handle_key(key)
		get_viewport().set_input_as_handled()
