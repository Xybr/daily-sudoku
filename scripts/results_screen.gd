class_name ResultsScreen
extends Control
## The results screen after a solve, one card: "Solved!", the difficulty as a
## chip (pip meter and name in its accent), the date, the score time as a big
## hero number, the breakdown under it (ResultBreakdown: elapsed and the
## penalties, or "No mistakes · no hints"; its Total row is hidden, the hero
## is the total), three stat tiles (the rank this result would take on its
## difficulty's board, the personal best, the day streak; set by Main with
## show_context()), then Save result and Later. There is no name to enter:
## one player per machine, one result per daily, and the leaderboard shows no
## names.
##
## Enter saves and Esc is Later (caught in _input). A screen saves at most
## once per show_result() (Save is disabled after the first, until fail()
## re-enables it), and Main also refuses a second submission for the same
## daily. No control takes keyboard focus.
##
## Layout (apply_layout()): the card is sized to its content and centred in
## the safe area, at most the safe width minus SIDE_MARGIN on each side. It
## sits on the background (CARD elevation, not a dialog over content).

signal submitted
## Leave without saving (the title card still offers to save later).
signal later_requested

## Least space between the panel and the safe area's sides.
const SIDE_MARGIN: float = ScreenLayout.PORTRAIT_MARGIN
## Card width (before the safe-area limit).
const CARD_WIDTH: float = UiTheme.PANEL_WIDTH + 60.0
## Space between the card's lines; between the chip's pips and name; extra
## space above the buttons; between the stat tiles and the two buttons.
const LINE_GAP: int = 12
const CHIP_GAP: int = 10
const BUTTONS_EXTRA_GAP: float = 6.0
const TILE_GAP: int = 10
const BUTTON_GAP: int = 12
## Stat tiles: value and caption sizes, inner padding.
const TILE_VALUE_FONT_SIZE: int = 24
const TILE_CAPTION_FONT_SIZE: int = 16
const TILE_PADDING: float = 10.0

var breakdown: ResultBreakdown
var save_button: Button
var later_button: Button
var heading: Label
## The puzzle's date.
var subtitle: Label
## The difficulty's name, in its accent colour, beside its pip meter.
var difficulty_label: Label
## The score time, big (display weight, tabular figures).
var hero_label: Label
## The difficulty's 1-5 meter beside its name.
var pips: DifficultyPips
## Stat tiles: rank, best, streak (value labels and caption labels).
var rank_value: Label
var best_value: Label
var streak_value: Label
var best_caption: Label
var stats_row: HBoxContainer

var error_label: Label
## Orientation, touch and safe area (see apply_layout()).
var layout: ScreenLayout = ScreenLayout.new()

var _sent: bool = false
## Difficulty slot of the result on show (its accent colour).
var _difficulty: int = 0
var _background: ColorRect
var _center: CenterContainer
var _panel: PanelContainer
var _tiles: Array[PanelContainer] = []
var _captions: Array[Label] = []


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
	_panel.custom_minimum_size.x = CARD_WIDTH
	center.add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", LINE_GAP)
	_panel.add_child(box)

	heading = _label("Solved!", UiTheme.SOLVED_TITLE_FONT_SIZE)
	heading.add_theme_font_override(&"font", UiTheme.display_font())
	box.add_child(heading)
	var chip := HBoxContainer.new()
	chip.alignment = BoxContainer.ALIGNMENT_CENTER
	chip.add_theme_constant_override(&"separation", CHIP_GAP)
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(chip)
	pips = DifficultyPips.new()
	pips.name = "Pips"
	pips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.add_child(pips)
	difficulty_label = _label("", UiTheme.CARD_DETAIL_FONT_SIZE + 2)
	difficulty_label.add_theme_font_override(&"font", UiTheme.display_font())
	chip.add_child(difficulty_label)
	subtitle = _label("", UiTheme.CARD_DETAIL_FONT_SIZE + 2)
	box.add_child(subtitle)
	hero_label = _label("", UiTheme.RESULTS_HERO_FONT_SIZE)
	hero_label.name = "HeroTime"
	hero_label.add_theme_font_override(&"font", UiTheme.display_numeric_font())
	box.add_child(hero_label)
	breakdown = ResultBreakdown.new()
	breakdown.show_total = false
	box.add_child(breakdown)

	stats_row = HBoxContainer.new()
	stats_row.name = "Stats"
	stats_row.add_theme_constant_override(&"separation", TILE_GAP)
	stats_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(stats_row)
	rank_value = _tile("Rank")
	best_value = _tile("Personal best")
	best_caption = _captions[1]
	streak_value = _tile("Day streak")

	var gap := Control.new()
	gap.custom_minimum_size.y = BUTTONS_EXTRA_GAP
	box.add_child(gap)
	error_label = _label("", UiTheme.CARD_DETAIL_FONT_SIZE)
	error_label.visible = false
	box.add_child(error_label)

	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", BUTTON_GAP)
	box.add_child(row)
	later_button = _button("LaterButton", "Later", row)
	later_button.pressed.connect(later_requested.emit)
	save_button = _button("SaveButton", "Save result", row)
	save_button.pressed.connect(submit)

	UiTheme.notifier.palette_changed.connect(_apply_theme)
	_apply_theme()
	resized.connect(_relayout)
	_relayout()


## A stat tile (value over caption) in the stats row; returns the value label.
func _tile(caption: String) -> Label:
	var tile := PanelContainer.new()
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_row.add_child(tile)
	_tiles.append(tile)
	var v := VBoxContainer.new()
	v.add_theme_constant_override(&"separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(v)
	var value := _label("—", TILE_VALUE_FONT_SIZE)
	value.add_theme_font_override(&"font", UiTheme.display_numeric_font())
	v.add_child(value)
	var cap := _label(caption, TILE_CAPTION_FONT_SIZE)
	v.add_child(cap)
	_captions.append(cap)
	return value


## Use `p_layout` (orientation, touch sizes, safe area) from now on.
func apply_layout(p_layout: ScreenLayout) -> void:
	layout = p_layout
	_relayout()


## Sizes and placement for the layout (see the class docs).
func _relayout() -> void:
	if not is_node_ready():
		return
	var area: Rect2 = layout.content_rect(Rect2(Vector2.ZERO, size))
	for l: Label in [subtitle, difficulty_label]:
		l.add_theme_font_size_override(&"font_size", layout.font(UiTheme.CARD_DETAIL_FONT_SIZE + 2))
	error_label.add_theme_font_size_override(&"font_size", layout.font(UiTheme.CARD_DETAIL_FONT_SIZE))
	for l: Label in _captions:
		l.add_theme_font_size_override(&"font_size", layout.font(TILE_CAPTION_FONT_SIZE))
	for l: Label in [rank_value, best_value, streak_value]:
		l.add_theme_font_size_override(&"font_size", layout.font(TILE_VALUE_FONT_SIZE))
	for b: Button in [later_button, save_button]:
		b.custom_minimum_size = Vector2(0.0, layout.target(UiTheme.ACTION_BUTTON_HEIGHT))
		b.add_theme_font_size_override(&"font_size", layout.font(UiTheme.ACTION_FONT_SIZE))
	_panel.custom_minimum_size.x = minf(CARD_WIDTH, area.size.x - SIDE_MARGIN * 2.0)
	hero_label.add_theme_font_size_override(&"font_size",
		UiTheme.PORTRAIT_RESULTS_HERO_FONT_SIZE if layout.is_portrait() else UiTheme.RESULTS_HERO_FONT_SIZE)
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
	var b: Button = UiTheme.make_button(node_name, text)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y = UiTheme.ACTION_BUTTON_HEIGHT
	b.add_theme_font_size_override(&"font_size", UiTheme.ACTION_FONT_SIZE)
	parent.add_child(b)
	return b


func _apply_theme() -> void:
	var p: Palette = UiTheme.palette
	_background.color = p.background
	_panel.add_theme_stylebox_override(&"panel", UiTheme.card_box(UiTheme.PANEL_PADDING, UiTheme.RADIUS_LARGE))
	heading.add_theme_color_override(&"font_color", p.text)
	subtitle.add_theme_color_override(&"font_color", p.text_muted)
	hero_label.add_theme_color_override(&"font_color", p.text)
	difficulty_label.add_theme_color_override(&"font_color", p.difficulty_accent(_difficulty))
	error_label.add_theme_color_override(&"font_color", p.text_penalty)
	for tile: PanelContainer in _tiles:
		var sb: StyleBoxFlat = UiTheme.box(p.row_alt, p.row_alt, 0, UiTheme.RADIUS_SMALL)
		sb.set_content_margin_all(TILE_PADDING)
		tile.add_theme_stylebox_override(&"panel", sb)
	for l: Label in [rank_value, best_value, streak_value]:
		l.add_theme_color_override(&"font_color", p.text)
	for l: Label in _captions:
		l.add_theme_color_override(&"font_color", p.text_muted)
	UiTheme.style_button(later_button)
	UiTheme.style_button(save_button, true)


## Show a completed `game`.
func show_result(game: GameState) -> void:
	var p: Puzzle = game.puzzle
	# The slot (the card played), as on the leaderboard tabs.
	subtitle.text = Daily.long_date(p.date)
	difficulty_label.text = Daily.display_name(p.difficulty)
	pips.difficulty = p.difficulty
	_difficulty = p.difficulty
	hero_label.text = TimeFormat.format_time(game.score_seconds())
	breakdown.show_result(game)
	show_context(0, -1, 0, false)
	error_label.visible = false
	_apply_theme()
	_relayout()
	_enable()


## The stat tiles: `rank` this result takes on its difficulty's board (0 =
## unknown), the personal best in seconds (-1 = none) and whether this
## result is it (`new_best`), and the day `streak` with it.
func show_context(rank: int, best_s: int, streak: int, new_best: bool) -> void:
	rank_value.text = "#%d" % rank if rank > 0 else "—"
	best_value.text = TimeFormat.format_time(best_s) if best_s >= 0 else "—"
	best_caption.text = "New best!" if new_best else "Personal best"
	streak_value.text = "%d" % streak if streak > 0 else "—"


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

## Main draws one shared Backdrop behind every screen (Stage 10): it hides
## this screen's own opaque base colour (kept, and still themed, for the
## screen used on its own).
func show_own_background(on: bool) -> void:
	_background.visible = on
