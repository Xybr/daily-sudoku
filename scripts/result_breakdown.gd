class_name ResultBreakdown
extends VBoxContainer
## A finished game's time breakdown: Time, Mistakes n x 30 s, Hints n x 60 s,
## a rule, then Total (the score time). Used by the Solved panel and the
## results screen, which both show the total as a big hero time above it
## (show_total = false hides the Total row then).
##
## Only what matters is shown: a penalty row only when its count is above
## zero, and the Time row and rule only when there is any penalty (otherwise
## Time equals the total). A clean solve shows the `clean_label` line ("No
## mistakes · no hints") instead. Every label keeps its text either way.
## Times use tabular figures (UiTheme.numeric_font()).

const CLEAN_TEXT: String = "No mistakes  ·  no hints"

var time_name: Label
var time_value: Label
var mistakes_name: Label
var mistakes_value: Label
var hints_name: Label
var hints_value: Label
var total_name: Label
var total_value: Label
## "No mistakes · no hints" (a clean solve only).
var clean_label: Label
## Show the Total row (false when the owner shows the total itself).
var show_total: bool = true:
	set(value):
		show_total = value
		_update_rows()
var _rule: ColorRect
var _time_row: HBoxContainer
var _mistakes_row: HBoxContainer
var _hints_row: HBoxContainer
var _total_row: HBoxContainer
var _mistakes: int = 0
var _hints: int = 0


func _ready() -> void:
	add_theme_constant_override(&"separation", 6)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row: Array[Label] = _add_row("Time", UiTheme.PANEL_ROW_FONT_SIZE)
	time_name = row[0]
	time_value = row[1]
	_time_row = time_name.get_parent()
	row = _add_row("Mistakes", UiTheme.PANEL_ROW_FONT_SIZE)
	mistakes_name = row[0]
	mistakes_value = row[1]
	_mistakes_row = mistakes_name.get_parent()
	row = _add_row("Hints", UiTheme.PANEL_ROW_FONT_SIZE)
	hints_name = row[0]
	hints_value = row[1]
	_hints_row = hints_name.get_parent()
	_rule = ColorRect.new()
	_rule.custom_minimum_size.y = 1.0
	_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rule)
	row = _add_row("Total", UiTheme.PANEL_TOTAL_FONT_SIZE)
	total_name = row[0]
	total_value = row[1]
	total_value.add_theme_font_override(&"font", UiTheme.display_numeric_font())
	_total_row = total_name.get_parent()
	clean_label = Label.new()
	clean_label.text = CLEAN_TEXT
	clean_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clean_label.add_theme_font_size_override(&"font_size", UiTheme.PANEL_ROW_FONT_SIZE - 2)
	add_child(clean_label)
	UiTheme.notifier.palette_changed.connect(_apply_theme)
	_apply_theme()
	_update_rows()


## A "name ... value" row; returns [name label, value label].
func _add_row(title: String, font_size: int) -> Array[Label]:
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(line)
	var name_label := Label.new()
	name_label.text = title
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.add_theme_font_size_override(&"font_size", font_size)
	line.add_child(name_label)
	var value := Label.new()
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.add_theme_font_size_override(&"font_size", font_size)
	value.add_theme_font_override(&"font", UiTheme.numeric_font())
	line.add_child(value)
	return [name_label, value]


func _apply_theme() -> void:
	var p: Palette = UiTheme.palette
	for l: Label in [time_name, mistakes_name, hints_name, clean_label]:
		l.add_theme_color_override(&"font_color", p.text_muted)
	for l: Label in [time_value, total_name, total_value]:
		l.add_theme_color_override(&"font_color", p.text)
	for l: Label in [mistakes_value, hints_value]:
		l.add_theme_color_override(&"font_color", p.text_penalty)
	_rule.color = p.panel_border


## Fill the rows from `game`.
func show_result(game: GameState) -> void:
	_mistakes = game.mistakes
	_hints = game.hints()
	time_value.text = TimeFormat.format_time(game.elapsed_seconds())
	mistakes_name.text = "Mistakes  %d × %d s" % [game.mistakes, GameState.MISTAKE_PENALTY_SECONDS]
	mistakes_value.text = "+" + TimeFormat.format_time(game.mistakes * GameState.MISTAKE_PENALTY_SECONDS, true)
	hints_name.text = "Hints  %d × %d s" % [game.hints(), GameState.HINT_PENALTY_SECONDS]
	hints_value.text = "+" + TimeFormat.format_time(game.hints() * GameState.HINT_PENALTY_SECONDS, true)
	total_value.text = TimeFormat.format_time(game.score_seconds())
	_update_rows()


## True when the shown game had no mistakes and no hints.
func is_clean() -> bool:
	return _mistakes == 0 and _hints == 0


func _update_rows() -> void:
	if _total_row == null:
		return
	var clean: bool = is_clean()
	_time_row.visible = not clean
	_mistakes_row.visible = _mistakes > 0
	_hints_row.visible = _hints > 0
	_rule.visible = not clean and show_total
	_total_row.visible = show_total
	total_name.text = "Total" if not clean else "Time"
	clean_label.visible = clean
