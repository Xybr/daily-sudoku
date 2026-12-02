class_name ConfirmPanel
extends Control
## An in-scene yes/no dialog (not a Window, so it never takes the
## application's focus): a translucent cover over the whole screen that
## swallows clicks, with a centred card holding a title, a message and two
## buttons, the safe choice ("cancel", e.g. Stay) first and selected by
## default.
##
## Buttons never take keyboard focus (like everything on the game screen);
## the owner routes keys to handle_key(): Left / Right / Tab / A / D move the
## selection, Enter / Space choose it, Esc always cancels.
##
## Children are placed by _layout() rather than containers so the buttons are
## where they are drawn in the very frame the panel opens. The card is centred
## in the safe area and narrows to fit a portrait screen (apply_layout()).

## The safe choice (Stay) or Esc.
signal cancelled
## The other choice (Leave).
signal confirmed

const CARD_WIDTH: float = 480.0
const PADDING: float = 28.0
const GAP: float = 14.0
const BUTTON_HEIGHT: float = 52.0
## Least space kept between the card and the safe area's sides.
const SIDE_MARGIN: float = ScreenLayout.PORTRAIT_MARGIN

var cancel_button: Button
var confirm_button: Button
## 0 = cancel button, 1 = confirm button.
var selected: int = 0
var layout: ScreenLayout = ScreenLayout.new()
var _card: Panel
var _title: Label
var _message: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card = Panel.new()
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_card)
	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override(&"font_size", UiTheme.DIALOG_TITLE_FONT_SIZE)
	_title.add_theme_font_override(&"font", UiTheme.display_font())
	_card.add_child(_title)
	_message = Label.new()
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.add_theme_font_size_override(&"font_size", UiTheme.DIALOG_TEXT_FONT_SIZE)
	_card.add_child(_message)
	cancel_button = _make_button("CancelButton", _choose.bind(0))
	confirm_button = _make_button("ConfirmButton", _choose.bind(1))
	resized.connect(_layout)
	UiTheme.notifier.palette_changed.connect(_apply_theme)
	_apply_theme()
	visible = false


func _make_button(node_name: String, on_press: Callable) -> Button:
	var b: Button = UiTheme.make_button(node_name)
	b.add_theme_font_size_override(&"font_size", UiTheme.ACTION_FONT_SIZE)
	b.pressed.connect(on_press)
	_card.add_child(b)
	return b


func _apply_theme() -> void:
	var p: Palette = UiTheme.palette
	var sb: StyleBoxFlat = UiTheme.panel_box()
	_card.add_theme_stylebox_override(&"panel", sb)
	_title.add_theme_color_override(&"font_color", p.text)
	_message.add_theme_color_override(&"font_color", p.text_muted)
	_show_selection()
	queue_redraw()


## Show the dialog with the safe choice selected.
func open(title: String, message: String, cancel_text: String, confirm_text: String) -> void:
	_title.text = title
	_message.text = message
	cancel_button.text = cancel_text
	confirm_button.text = confirm_text
	selected = 0
	_show_selection()
	visible = true
	_layout()


func is_open() -> bool:
	return visible


## The card's rect in global (canvas) coordinates.
func card_rect() -> Rect2:
	return _card.get_global_rect()


## Pick the safe choice (Stay), as Esc does. No-op while closed.
func cancel() -> void:
	_choose(0)


## Safe area, tap-target height and text sizes from `p_layout`.
func apply_layout(p_layout: ScreenLayout) -> void:
	layout = p_layout
	for b: Button in [cancel_button, confirm_button]:
		b.add_theme_font_size_override(&"font_size", layout.font(UiTheme.ACTION_FONT_SIZE))
	_message.add_theme_font_size_override(&"font_size", layout.font(UiTheme.DIALOG_TEXT_FONT_SIZE))
	_layout()


## Apply a key while open. Always returns true: an open dialog swallows every
## key, so nothing behind it can act.
func handle_key(key: InputEventKey) -> bool:
	if key.echo and key.keycode != KEY_LEFT and key.keycode != KEY_RIGHT:
		return true
	match key.keycode:
		KEY_ESCAPE:
			_choose(0)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			_choose(selected)
		KEY_LEFT, KEY_RIGHT, KEY_TAB:
			_select(1 - selected)
		_:
			if key.physical_keycode == KEY_A or key.physical_keycode == KEY_D:
				_select(1 - selected)
	return true


func _select(index: int) -> void:
	selected = index
	_show_selection()


## The selected button gets the "active" look.
func _show_selection() -> void:
	if cancel_button == null:
		return
	UiTheme.style_button(cancel_button, selected == 0)
	UiTheme.style_button(confirm_button, selected == 1)


func _choose(index: int) -> void:
	if not visible:
		return
	visible = false
	if index == 0:
		cancelled.emit()
	else:
		confirmed.emit()


func _layout() -> void:
	var area: Rect2 = layout.content_rect(Rect2(Vector2.ZERO, size))
	var card_w: float = minf(CARD_WIDTH, area.size.x - SIDE_MARGIN * 2.0)
	var button_h: float = layout.target(BUTTON_HEIGHT)
	var inner: float = card_w - PADDING * 2.0
	var title_h: float = _title.get_minimum_size().y
	_message.size = Vector2(inner, 0.0)
	_message.custom_minimum_size.x = inner
	var message_h: float = _message.get_minimum_size().y
	var card_h: float = PADDING * 2.0 + title_h + GAP + message_h + GAP * 2.0 + button_h
	_card.size = Vector2(card_w, card_h)
	_card.position = (area.position + (area.size - _card.size) * 0.5).round()
	var y: float = PADDING
	_title.position = Vector2(PADDING, y)
	_title.size = Vector2(inner, title_h)
	y += title_h + GAP
	_message.position = Vector2(PADDING, y)
	_message.size = Vector2(inner, message_h)
	y += message_h + GAP * 2.0
	var bw: float = (inner - GAP) * 0.5
	cancel_button.position = Vector2(PADDING, y)
	cancel_button.size = Vector2(bw, button_h)
	confirm_button.position = Vector2(PADDING + bw + GAP, y)
	confirm_button.size = Vector2(bw, button_h)


func _draw() -> void:
	UiTheme.draw_scrim(self, Rect2(Vector2.ZERO, size), UiTheme.palette.overlay_dim)


## Clicks outside the buttons do nothing and never reach the screen behind.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		accept_event()
