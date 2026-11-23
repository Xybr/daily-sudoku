class_name ResultsScreen
extends Control
## The results screen after a solve: the time breakdown (ResultBreakdown:
## elapsed, mistakes x 30 s, hints x 60 s, total), a name field (prefilled
## with the last name used, at most SaveStore.MAX_NAME_LENGTH characters; an
## empty name becomes "Player"), Save and Later.
##
## The name field is the one control in the game that takes keyboard focus;
## it is focused when the screen is shown, so typed digits go into the name
## (the hidden game screen ignores keys anyway). Enter saves and Esc is
## Later, whether or not the field is being edited (caught in _input, before
## the field). A screen saves at most once per show_result() (Save is
## disabled after the first, until fail() re-enables it), and Main also
## refuses a second submission for the same daily.
##
## Layout (apply_layout()): desktop landscape centres the panel with the
## breakdown above the name. In portrait, and in landscape on a touch device,
## the panel sits at the top of the safe area with the name field and the
## buttons first and the breakdown below them, so the on-screen keyboard
## doesn't cover the field or Save.

signal submitted(player_name: String)
## Leave without saving (the title card still offers to save later).
signal later_requested

## Least space between the panel and the safe area's sides.
const SIDE_MARGIN: float = ScreenLayout.PORTRAIT_MARGIN
## Space above the panel when it sits at the top.
const TOP_MARGIN: float = 24.0
## Touch landscape: a wider panel with the name field, Later and Save on one
## row, and a smaller heading, so Save ends in the top ~40% of the screen
## (the on-screen keyboard covers the bottom half).
const COMPACT_PANEL_WIDTH: float = 760.0
const COMPACT_HEADING_FONT_SIZE: int = 32
const COMPACT_BUTTON_WIDTH: float = 160.0

var breakdown: ResultBreakdown
var name_edit: LineEdit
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
var _name_label: Label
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
	_name_label = _label("Your name for the leaderboard", UiTheme.CARD_DETAIL_FONT_SIZE + 2)
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(_name_label)

	name_edit = LineEdit.new()
	name_edit.name = "NameEdit"
	name_edit.max_length = SaveStore.MAX_NAME_LENGTH
	name_edit.placeholder_text = "Player"
	name_edit.select_all_on_focus = true
	name_edit.context_menu_enabled = false
	name_edit.custom_minimum_size.y = UiTheme.ACTION_BUTTON_HEIGHT
	name_edit.add_theme_font_size_override(&"font_size", UiTheme.NAME_FONT_SIZE)
	name_edit.text_submitted.connect(_on_text_submitted)
	box.add_child(name_edit)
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


## True when the name field and Save come first, at the top of the screen.
func name_first() -> bool:
	return layout.is_portrait() or layout.is_touch_landscape()


## Touch landscape: the name field shares the row with Later and Save.
func compact() -> bool:
	return layout.is_touch_landscape()


## Sizes, order and placement for the layout (see the class docs).
func _relayout() -> void:
	if not is_node_ready():
		return
	var area: Rect2 = layout.content_rect(Rect2(Vector2.ZERO, size))
	var detail_font: int = layout.font(UiTheme.CARD_DETAIL_FONT_SIZE + 2)
	subtitle.add_theme_font_size_override(&"font_size", detail_font)
	_name_label.add_theme_font_size_override(&"font_size", detail_font)
	error_label.add_theme_font_size_override(&"font_size", layout.font(UiTheme.CARD_DETAIL_FONT_SIZE))
	name_edit.custom_minimum_size.y = layout.target(UiTheme.ACTION_BUTTON_HEIGHT)
	for b: Button in [later_button, save_button]:
		b.custom_minimum_size = Vector2(COMPACT_BUTTON_WIDTH if compact() else 0.0,
			layout.target(UiTheme.ACTION_BUTTON_HEIGHT))
		b.size_flags_horizontal = Control.SIZE_FILL if compact() else Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override(&"font_size", layout.font(UiTheme.ACTION_FONT_SIZE))
	heading.add_theme_font_size_override(&"font_size",
		COMPACT_HEADING_FONT_SIZE if compact() else UiTheme.PAUSE_TITLE_FONT_SIZE)
	_panel.custom_minimum_size.x = minf(COMPACT_PANEL_WIDTH if compact() else UiTheme.PANEL_WIDTH + 60.0,
		area.size.x - SIDE_MARGIN * 2.0)
	# The name field: in the column, or first in the buttons row (compact).
	var parent: Node = _buttons_row if compact() else _box
	if name_edit.get_parent() != parent:
		var had_focus: bool = name_edit.has_focus()
		name_edit.get_parent().remove_child(name_edit)
		parent.add_child(name_edit)
		if had_focus and is_visible_in_tree():
			name_edit.grab_focus()
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var order: Array[Control] = [heading, subtitle, breakdown, _gap, _name_label, name_edit, error_label,
		_buttons_row]
	if compact():
		_buttons_row.move_child(name_edit, 0)
		order = [heading, subtitle, _name_label, _buttons_row, error_label, _gap, breakdown]
	elif name_first():
		order = [heading, subtitle, _name_label, name_edit, error_label, _buttons_row, _gap, breakdown]
	for i in order.size():
		_box.move_child(order[i], i)
	# Centred in the safe area, or (name first) at its top.
	var top: float = area.position.y
	var bottom: float = area.end.y
	if name_first():
		top += TOP_MARGIN
		bottom = minf(bottom, top + _panel.get_combined_minimum_size().y)
	_center.offset_left = area.position.x
	_center.offset_right = area.end.x - size.x
	_center.offset_top = top
	_center.offset_bottom = bottom - size.y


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
	_name_label.add_theme_color_override(&"font_color", p.text_muted)
	error_label.add_theme_color_override(&"font_color", p.text_penalty)
	UiTheme.style_line_edit(name_edit)
	UiTheme.style_button(later_button)
	UiTheme.style_button(save_button, true)


## Show a completed `game`, with `last_name` in the name field (selected, so
## typing replaces it). Call once the screen is visible: it focuses the field.
func show_result(game: GameState, last_name: String) -> void:
	var p: Puzzle = game.puzzle
	# The slot (the card played), as on the leaderboard tabs.
	subtitle.text = "%s  ·  %s" % [Daily.display_name(p.difficulty), Daily.long_date(p.date)]
	breakdown.show_result(game)
	name_edit.text = last_name
	error_label.visible = false
	_relayout()
	_enable()


func _enable() -> void:
	_sent = false
	save_button.disabled = false
	name_edit.editable = true
	if is_visible_in_tree():
		name_edit.grab_focus()
		name_edit.edit()
		name_edit.select_all()
		name_edit.caret_column = name_edit.text.length()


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


## Send the name (once). Save button, or Enter in the name field.
func submit() -> void:
	if _sent:
		return
	_sent = true
	save_button.disabled = true
	name_edit.editable = false
	name_edit.release_focus()
	submitted.emit(SaveStore.clean_name(name_edit.text))


func _on_text_submitted(_text: String) -> void:
	submit()
