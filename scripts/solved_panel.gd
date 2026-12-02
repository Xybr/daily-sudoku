class_name SolvedPanel
extends PanelContainer
## "Solved!" card shown after the completion celebration: the score time as
## a big hero number, a ResultBreakdown under it (elapsed and the penalties,
## or "No mistakes · no hints"; its Total row is hidden, the hero is the
## total) and a Continue button. GameScreen dims the board behind it.
## Its Continue leads to the results screen (via GameScreen.continue_requested).
## Shown only in PLAY mode.
##
## After a live solve (Stage 10) the hero time counts up from zero to the
## score over UiTheme.COUNT_UP_SECONDS (count_up(); visual only, the
## breakdown shows the real values at once). finish_count_up() jumps to the
## end (any input does, through GameScreen).

signal continue_requested
## The count-up ended (by itself or finished early).
signal count_finished

## Space between the lines, and extra space above Continue.
const LINE_GAP: int = 12
const BUTTON_GAP: float = 4.0

var breakdown: ResultBreakdown
var continue_button: Button
## The score time, big (display weight, tabular figures).
var hero_label: Label
var _title: Label
## The score being shown (whole seconds) and the running count-up.
var _score: int = 0
var _count: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size.x = UiTheme.PANEL_WIDTH
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", LINE_GAP)
	add_child(box)

	_title = Label.new()
	_title.text = "Solved!"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override(&"font_size", UiTheme.SOLVED_TITLE_FONT_SIZE)
	_title.add_theme_font_override(&"font", UiTheme.display_font())
	box.add_child(_title)

	hero_label = Label.new()
	hero_label.name = "HeroTime"
	hero_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hero_label.add_theme_font_size_override(&"font_size", UiTheme.HERO_TIME_FONT_SIZE)
	hero_label.add_theme_font_override(&"font", UiTheme.display_numeric_font())
	box.add_child(hero_label)

	breakdown = ResultBreakdown.new()
	breakdown.show_total = false
	box.add_child(breakdown)
	var gap := Control.new()
	gap.custom_minimum_size.y = BUTTON_GAP
	box.add_child(gap)

	continue_button = UiTheme.make_button("ContinueButton", "Continue")
	continue_button.custom_minimum_size.y = UiTheme.ACTION_BUTTON_HEIGHT
	continue_button.add_theme_font_size_override(&"font_size", UiTheme.ACTION_FONT_SIZE)
	continue_button.pressed.connect(continue_requested.emit)
	box.add_child(continue_button)

	UiTheme.notifier.palette_changed.connect(_apply_theme)
	_apply_theme()


func _apply_theme() -> void:
	add_theme_stylebox_override(&"panel", UiTheme.panel_box())
	_title.add_theme_color_override(&"font_color", UiTheme.palette.text)
	hero_label.add_theme_color_override(&"font_color", UiTheme.palette.text)
	UiTheme.style_button(continue_button, true)  # the primary action


## Continue at least the tap target (the panel fits the portrait board).
func apply_layout(layout: ScreenLayout) -> void:
	continue_button.custom_minimum_size.y = layout.target(UiTheme.ACTION_BUTTON_HEIGHT)
	continue_button.add_theme_font_size_override(&"font_size", layout.font(UiTheme.ACTION_FONT_SIZE))


## Fill the breakdown from a finished `game` (the hero shows the score; see
## count_up()).
func show_result(game: GameState) -> void:
	finish_count_up()
	_score = game.score_seconds()
	hero_label.text = TimeFormat.format_time(_score)
	breakdown.show_result(game)


## Count the hero time up from zero to the score (skipped with reduced
## motion).
func count_up() -> void:
	finish_count_up()
	var seconds: float = UiTheme.motion(UiTheme.COUNT_UP_SECONDS)
	if seconds <= 0.0 or _score <= 0 or not is_inside_tree():
		return
	_show_count(0.0)
	_count = create_tween()
	_count.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_count.tween_method(_show_count, 0.0, float(_score), seconds)
	_count.tween_callback(finish_count_up)


func is_counting() -> bool:
	return _count != null and _count.is_valid() and _count.is_running()


## Stop a count-up and show the final time.
func finish_count_up() -> void:
	var was: bool = is_counting()
	if _count != null and _count.is_valid():
		_count.kill()
	_count = null
	if hero_label != null:
		hero_label.text = TimeFormat.format_time(_score)
	if was:
		count_finished.emit()


func _show_count(v: float) -> void:
	hero_label.text = TimeFormat.format_time(mini(_score, floori(v)))
