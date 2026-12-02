class_name DifficultyPips
extends Control
## A small 1-5 difficulty meter: `level` round pips filled with the
## difficulty's accent colour, the rest in Palette.pip_off. Drawn in code,
## centred in its rect (left-aligned with `align_left`), never takes clicks.
## Used on the title cards and the leaderboard tabs.

## Pips in the meter (one per difficulty).
const COUNT: int = 5
## No override: the palette colours are used.
const NO_OVERRIDE: Color = Color(0, 0, 0, 0)

## 0-based Daily.Difficulty: Easy fills one pip, Grandmaster all five.
var difficulty: int = 0:
	set(value):
		difficulty = value
		queue_redraw()
## Filled pips use this colour instead of the palette accent when set
## (alpha > 0), e.g. text_on_accent on a selected tab.
var fill_override: Color = NO_OVERRIDE:
	set(value):
		fill_override = value
		queue_redraw()
## Unfilled pips use this colour instead of pip_off when set (alpha > 0).
var empty_override: Color = NO_OVERRIDE:
	set(value):
		empty_override = value
		queue_redraw()
var align_left: bool = false:
	set(value):
		align_left = value
		queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = meter_size()
	UiTheme.notifier.palette_changed.connect(queue_redraw)


## Width and height of the meter.
static func meter_size() -> Vector2:
	return Vector2(UiTheme.PIP_SIZE * COUNT + UiTheme.PIP_GAP * (COUNT - 1), UiTheme.PIP_SIZE)


## Pips filled for the current difficulty (1-5).
func level() -> int:
	return clampi(difficulty, 0, COUNT - 1) + 1


## The colour of the filled pips: the difficulty's accent, unless
## overridden.
func fill_color() -> Color:
	return fill_override if fill_override.a > 0.0 else UiTheme.palette.difficulty_accent(difficulty)


func _draw() -> void:
	var p: Palette = UiTheme.palette
	var on: Color = fill_color()
	var off: Color = empty_override if empty_override.a > 0.0 else p.pip_off
	var m: Vector2 = meter_size()
	var x0: float = 0.0 if align_left else roundf((size.x - m.x) * 0.5)
	var y: float = roundf((size.y - m.y) * 0.5) + UiTheme.PIP_SIZE * 0.5
	var r: float = UiTheme.PIP_SIZE * 0.5
	for i in COUNT:
		var c := Vector2(x0 + r + i * (UiTheme.PIP_SIZE + UiTheme.PIP_GAP), y)
		draw_circle(c, r, on if i < level() else off, true, -1.0, true)
