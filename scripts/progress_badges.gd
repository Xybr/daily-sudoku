class_name ProgressBadges
extends Control
## Today's progress at a glance (title screen, Stage 10): one small round
## badge per difficulty in its accent colour. Not started: a ring; in
## progress: the ring half filled; solved: a filled disc with a check (in
## text_on_accent). Drawn in code, never takes clicks; the tooltip and the
## accessibility name spell the states out.

const COUNT: int = 5
## Badge diameter, the gap between badges and the ring width.
const BADGE_SIZE: float = 18.0
const GAP: float = 8.0
const RING_WIDTH: float = 2.0

## DailyStatus.State per difficulty (index = Daily.Difficulty).
var states: Array[int] = [0, 0, 0, 0, 0]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = row_size()
	UiTheme.notifier.palette_changed.connect(queue_redraw)


## Width and height of the row of badges.
static func row_size() -> Vector2:
	return Vector2(BADGE_SIZE * COUNT + GAP * (COUNT - 1), BADGE_SIZE)


## Show `p_states` (DailyStatus.State per difficulty; missing ones count as
## not started).
func set_states(p_states: Array[int]) -> void:
	states.clear()
	var words := PackedStringArray()
	for i in COUNT:
		var s: int = p_states[i] if i < p_states.size() else DailyStatus.State.NOT_STARTED
		states.append(s)
		words.append("%s: %s" % [Daily.display_name(i), _state_word(s)])
	tooltip_text = "  ·  ".join(words)
	accessibility_name = tooltip_text
	queue_redraw()


## The state badge `i` shows (DailyStatus.State).
func state_of(i: int) -> int:
	return states[i]


## Centre of badge `i` in local coordinates.
func badge_center(i: int) -> Vector2:
	var m: Vector2 = row_size()
	var x0: float = roundf((size.x - m.x) * 0.5)
	return Vector2(x0 + BADGE_SIZE * 0.5 + i * (BADGE_SIZE + GAP), roundf(size.y * 0.5))


static func _state_word(s: int) -> String:
	match s:
		DailyStatus.State.IN_PROGRESS:
			return "in progress"
		DailyStatus.State.SOLVED:
			return "solved"
	return "not started"


func _draw() -> void:
	var p: Palette = UiTheme.palette
	var r: float = BADGE_SIZE * 0.5
	for i in COUNT:
		var c: Vector2 = badge_center(i)
		var accent: Color = p.difficulty_accent(i)
		match states[i]:
			DailyStatus.State.SOLVED:
				draw_circle(c, r, accent, true, -1.0, true)
				var s: float = BADGE_SIZE * 0.5
				var pts := PackedVector2Array([c + Vector2(-s * 0.48, s * 0.02), c + Vector2(-s * 0.12, s * 0.36),
					c + Vector2(s * 0.5, -s * 0.34)])
				draw_polyline(pts, p.text_on_accent, 2.0, true)
			DailyStatus.State.IN_PROGRESS:
				draw_circle(c, r - RING_WIDTH * 0.5, accent, false, RING_WIDTH, true)
				# The left half filled: on its way.
				var half := PackedVector2Array()
				var steps: int = 16
				for k in steps + 1:
					var a: float = PI * 0.5 + PI * k / steps
					half.append(c + Vector2(cos(a), sin(a)) * r)
				draw_colored_polygon(half, accent)
			_:
				draw_circle(c, r - RING_WIDTH * 0.5, accent, false, RING_WIDTH, true)
