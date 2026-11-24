class_name ResultsScreen
extends Control
## The results screen after a solve: the difficulty and date, the time
## breakdown (ResultBreakdown: elapsed, mistakes x 30 s, hints x 60 s,
## total), Save result and Later. There is no name to enter: one player per
## machine, one result per daily, and the leaderboard shows no names.
##
## Enter saves and Esc is Later (caught in _input). A screen saves at most
## once per show_result() (Save is disabled after the first, until fail()
## re-enables it), and Main also refuses a second submission for the same
## daily. No control takes keyboard focus.
##
## Layout (apply_layout()): the panel is centred in the safe area, at most
## the safe width minus SIDE_MARGIN on each side.

signal submitted
## Leave without saving (the title card still offers to save later).
signal later_requested

## Least space between the panel and the safe area's sides.
const SIDE_MARGIN: float = ScreenLayout.PORTRAIT_MARGIN

var breakdown: ResultBreakdown
var save_button: Button
var later_button: Button
var heading: Label
var subtitle: Label

var error_label: Label
## Orientation, touch and safe area (see apply_layout()).
var layout: ScreenLayout = ScreenLayout.new()

var _sent: bool = false
var _background: ColorRect
var _center: CenterContainer
var _panel: PanelContainer
var _box: VBoxContainer
var _gap: Control
var _buttons_row: HBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	_background = ColorRect.new()
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_background)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_center = center
	_panel = PanelContainer.new()
	_panel.custom_minimum_size.x = UiTheme.PANEL_WIDTH + 60.0
	center.add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 14)
	_panel.add_child(box)
	_box = box

	heading = _label("Solved!", UiTheme.PAUSE_TITLE_FONT_SIZE)
	box.add_child(heading)
	subtitle = _label("", UiTheme.CARD_DETAIL_FONT_SIZE + 2)
	box.add_child(subtitle)
	breakdown = ResultBreakdown.new()
	box.add_child(breakdown)
	var gap := Control.new()
	gap.custom_minimum_size.y = 6.0
	box.add_child(gap)
	_gap = gap
	error_label = _label("", UiTheme.CARD_DETAIL_FONT_SIZE)
	error_label.visible = false
	box.add_child(error_label)

	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 12)
	box.add_child(row)
	_buttons_row = row
	later_button = _button("LaterButton", "Later", row)
	later_button.pressed.connect(later_requested.emit)
	save_button = _button("SaveButton", "Save result", row)
	save_button.pressed.connect(submit)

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
	var area: Rect2 = layout.content_rect(Rect2(Vector2.ZERO, size))
	subtitle.add_theme_font_size_override(&"font_size", layout.font(UiTheme.CARD_DETAIL_FONT_SIZE + 2))
	error_label.add_theme_font_size_override(&"font_size", layout.font(UiTheme.CARD_DETAIL_FONT_SIZE))
	for b: Button in [later_button, save_button]:
		b.custom_minimum_size = Vector2(0.0, layout.target(UiTheme.ACTION_BUTTON_HEIGHT))
		b.add_theme_font_size_override(&"font_size", layout.font(UiTheme.ACTION_FONT_SIZE))
	_panel.custom_minimum_size.x = minf(UiTheme.PANEL_WIDTH + 60.0, area.size.x - SIDE_MARGIN * 2.0)
	_center.offset_left = area.position.x
	_center.offset_right = area.end.x - size.x
	_center.offset_top = area.position.y
	_center.offset_bottom = area.end.y - size.y


func _label(text: String, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override(&"font_size", font_size)
	return l


func _button(node_name: String, text: String, parent: Control) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y = UiTheme.ACTION_BUTTON_HEIGHT
	b.add_theme_font_size_override(&"font_size", UiTheme.ACTION_FONT_SIZE)
	parent.add_child(b)
	return b


func _apply_theme() -> void:
	var p: Palette = UiTheme.palette
	_background.color = p.background
	_panel.add_theme_stylebox_override(&"panel", UiTheme.panel_box())
	heading.add_theme_color_override(&"font_color", p.solved)
	subtitle.add_theme_color_override(&"font_color", p.text_muted)
	error_label.add_theme_color_override(&"font_color", p.text_penalty)
	UiTheme.style_button(later_button)
	UiTheme.style_button(save_button, true)


## Show a completed `game`.
func show_result(game: GameState) -> void:
	var p: Puzzle = game.puzzle
	# The slot (the card played), as on the leaderboard tabs.
	subtitle.text = "%s  ·  %s" % [Daily.display_name(p.difficulty), Daily.long_date(p.date)]
	breakdown.show_result(game)
	error_label.visible = false
	_relayout()
	_enable()


func _enable() -> void:
	_sent = false
	save_button.disabled = false


## The save failed: say so and allow another try.
func fail(message: String) -> void:
	error_label.text = message
	error_label.visible = true
	_relayout()
	_enable()


## Esc and the Android back button: Later, unless the result was just sent.
func go_back() -> void:
	if not _sent:
		later_requested.emit()


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or not is_visible_in_tree():
		return
	match key.keycode:
		KEY_ENTER, KEY_KP_ENTER:
			get_viewport().set_input_as_handled()
			submit()
		KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			go_back()


## Save the result (once). Save button or Enter.
func submit() -> void:
	if _sent:
		return
	_sent = true
	save_button.disabled = true
	submitted.emit()
