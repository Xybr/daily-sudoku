class_name SolvedPanel
extends PanelContainer
## "Solved!" card shown after the completion celebration: a ResultBreakdown
## (elapsed, mistakes x 30 s, hints x 60 s, total) and a Continue button.
## Stage 4 replaces it with the results screen, which is why it is its own
## node with a single continue_requested signal. Shown only in PLAY mode.

signal continue_requested

var breakdown: ResultBreakdown
var continue_button: Button
var _title: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size.x = UiTheme.PANEL_WIDTH
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 14)
	add_child(box)

	_title = Label.new()
	_title.text = "Solved!"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override(&"font_size", UiTheme.PAUSE_TITLE_FONT_SIZE)
	box.add_child(_title)

	breakdown = ResultBreakdown.new()
	box.add_child(breakdown)

	continue_button = Button.new()
	continue_button.name = "ContinueButton"
	continue_button.text = "Continue"
	continue_button.focus_mode = Control.FOCUS_NONE
	continue_button.custom_minimum_size.y = UiTheme.ACTION_BUTTON_HEIGHT
	continue_button.add_theme_font_size_override(&"font_size", UiTheme.ACTION_FONT_SIZE)
	continue_button.pressed.connect(continue_requested.emit)
	box.add_child(continue_button)

	UiTheme.notifier.palette_changed.connect(_apply_theme)
	_apply_theme()


func _apply_theme() -> void:
	add_theme_stylebox_override(&"panel", UiTheme.panel_box())
	_title.add_theme_color_override(&"font_color", UiTheme.palette.solved)
	UiTheme.style_button(continue_button)


## Fill the breakdown from a finished `game`.
func show_result(game: GameState) -> void:
	breakdown.show_result(game)
