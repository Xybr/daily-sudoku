class_name ResultBreakdown
extends VBoxContainer
## A finished game's time breakdown: Time, Mistakes n x 30 s, Hints n x 60 s,
## a rule, then Total (the score time). Used by the Solved panel now and
## meant for Stage 4's results screen.

var time_name: Label
var time_value: Label
var mistakes_name: Label
var mistakes_value: Label
var hints_name: Label
var hints_value: Label
var total_name: Label
var total_value: Label
var _rule: ColorRect


func _ready() -> void:
	add_theme_constant_override(&"separation", 6)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row: Array[Label] = _add_row("Time", UiTheme.PANEL_ROW_FONT_SIZE)
	time_name = row[0]
	time_value = row[1]
	row = _add_row("Mistakes", UiTheme.PANEL_ROW_FONT_SIZE)
	mistakes_name = row[0]
	mistakes_value = row[1]
	row = _add_row("Hints", UiTheme.PANEL_ROW_FONT_SIZE)
	hints_name = row[0]
	hints_value = row[1]
	_rule = ColorRect.new()
	_rule.custom_minimum_size.y = 1.0
	_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rule)
	row = _add_row("Total", UiTheme.PANEL_TOTAL_FONT_SIZE)
	total_name = row[0]
	total_value = row[1]
	UiTheme.notifier.palette_changed.connect(_apply_theme)
	_apply_theme()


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
	line.add_child(value)
	return [name_label, value]


func _apply_theme() -> void:
	var p: Palette = UiTheme.palette
	for l: Label in [time_name, mistakes_name, hints_name]:
		l.add_theme_color_override(&"font_color", p.text_muted)
	for l: Label in [time_value, mistakes_value, hints_value, total_name, total_value]:
		l.add_theme_color_override(&"font_color", p.text)
	_rule.color = p.panel_border


## Fill the rows from `game`.
func show_result(game: GameState) -> void:
	time_value.text = TimeFormat.format_time(game.elapsed_seconds())
	mistakes_name.text = "Mistakes  %d × %d s" % [game.mistakes, GameState.MISTAKE_PENALTY_SECONDS]
	mistakes_value.text = "+" + TimeFormat.format_time(game.mistakes * GameState.MISTAKE_PENALTY_SECONDS, true)
	hints_name.text = "Hints  %d × %d s" % [game.hints(), GameState.HINT_PENALTY_SECONDS]
	hints_value.text = "+" + TimeFormat.format_time(game.hints() * GameState.HINT_PENALTY_SECONDS, true)
	total_value.text = TimeFormat.format_time(game.score_seconds())
