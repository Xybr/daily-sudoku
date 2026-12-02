class_name SolveBurst
extends Control
## The confetti of the "Solved!" moment (Stage 10), drawn in code: two
## cannons at the board's lower corners throw PIECES pieces (rectangles and
## dots in the difficulty accents and the UI accent) up and inwards; they
## tumble, reach their apex inside the board, fall and fade over
## UiTheme.BURST_SECONDS. It covers exactly the board (GameScreen sizes it to
## the board area) and clips to it (clip_contents), and it sits over the
## Solved veil but under the panel, so it never hides the time or spills
## over the HUD and pad. Real time, visual only: never takes clicks, never
## touches the game or its clock; finish() ends it at once (GameScreen calls
## it on any input). A seeded RandomNumberGenerator: a given seed always
## draws the same burst. Sizes and speeds scale with the board side (k =
## side / UiTheme.BOARD_SIZE).

const PIECES: int = 72
## Gravity, and the launch speed range, per unit of k. Speeds are capped so
## the highest apex (vy^2 / 2g) stays under APEX_SHARE of the board's side.
const GRAVITY: float = 1500.0
const SPEED_MIN: float = 820.0
const SPEED_MAX: float = 1260.0
const APEX_SHARE: float = 0.88
## Sideways speed (inwards), per unit of k.
const SIDE_MIN: float = 80.0
const SIDE_MAX: float = 420.0
## Piece size range (per unit of k), the floor of the tumbling flip (a flat
## piece never shrinks to a scratch), and the share of the run spent fading
## out at the end.
const PIECE_MIN: Vector2 = Vector2(14.0, 8.0)
const PIECE_MAX: Vector2 = Vector2(20.0, 12.0)
const FLIP_FLOOR: float = 0.35
const FADE_SHARE: float = 0.35

## Seconds since start(), or -1 when idle.
var elapsed: float = -1.0
var _pieces: Array[Dictionary] = []
var _duration: float = UiTheme.BURST_SECONDS
var _k: float = 1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	set_process(false)


## Throw a new burst (seeded by `seed_value`) with `colors`; with reduced
## motion (a zero duration) nothing is drawn.
func start(seed_value: int, colors: Array[Color]) -> void:
	_duration = UiTheme.motion(UiTheme.BURST_SECONDS)
	_pieces.clear()
	if _duration <= 0.0 or colors.is_empty() or size.x <= 0.0 or size.y <= 0.0:
		finish()
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	_k = minf(size.x, size.y) / UiTheme.BOARD_SIZE
	var vy_cap: float = sqrt(2.0 * GRAVITY * _k * size.y * APEX_SHARE)
	for i in PIECES:
		var left: bool = i % 2 == 0
		var origin := Vector2(0.0 if left else size.x, size.y) + Vector2(rng.randf_range(-6.0, 6.0) * _k, 4.0 * _k)
		var vx: float = rng.randf_range(SIDE_MIN, SIDE_MAX) * _k * (1.0 if left else -1.0)
		var vy: float = minf(rng.randf_range(SPEED_MIN, SPEED_MAX) * _k, vy_cap)
		_pieces.append({
			"pos": origin,
			"vel": Vector2(vx, -vy),
			"rot": rng.randf_range(0.0, TAU),
			"spin": rng.randf_range(-8.0, 8.0),
			"size": Vector2(rng.randf_range(PIECE_MIN.x, PIECE_MAX.x), rng.randf_range(PIECE_MIN.y, PIECE_MAX.y)) * _k,
			"round": rng.randf() < 0.25,
			"color": colors[i % colors.size()],
			"delay": rng.randf_range(0.0, 0.12),
		})
	elapsed = 0.0
	set_process(true)
	queue_redraw()


func is_running() -> bool:
	return elapsed >= 0.0


## End the burst now (nothing left on screen).
func finish() -> void:
	elapsed = -1.0
	_pieces.clear()
	set_process(false)
	queue_redraw()


func _process(delta: float) -> void:
	advance(delta)


## Move the burst `seconds` on (tests drive it directly).
func advance(seconds: float) -> void:
	if not is_running():
		return
	elapsed += seconds
	if elapsed >= _duration:
		finish()
		return
	queue_redraw()


## Where piece `i` is now, in local coordinates (a plain throw under
## gravity, after its small launch delay).
func piece_position(i: int) -> Vector2:
	var p: Dictionary = _pieces[i]
	var t: float = maxf(0.0, elapsed - p["delay"])
	var v: Vector2 = p["vel"]
	return p["pos"] + v * t + Vector2(0.0, 0.5 * GRAVITY * _k * t * t)


## The highest point (smallest y) piece `i` reaches.
func piece_apex(i: int) -> float:
	var p: Dictionary = _pieces[i]
	var v: Vector2 = p["vel"]
	var start: Vector2 = p["pos"]
	return start.y - v.y * v.y / (2.0 * GRAVITY * _k)


func _draw() -> void:
	if not is_running():
		return
	var x: float = elapsed / _duration
	var alpha: float = clampf((1.0 - x) / FADE_SHARE, 0.0, 1.0)
	for i in _pieces.size():
		var p: Dictionary = _pieces[i]
		if elapsed < p["delay"]:
			continue
		var c: Color = p["color"]
		c.a *= alpha
		var at: Vector2 = piece_position(i)
		var sz: Vector2 = p["size"]
		if p["round"]:
			draw_circle(at, sz.y * 0.55, c, true, -1.0, true)
			continue
		var rot: float = p["rot"] + p["spin"] * elapsed
		# A flat piece tumbling: its height flips with a second, faster spin.
		var flip: float = maxf(FLIP_FLOOR, absf(cos(rot * 1.7)))
		draw_set_transform(at, rot, Vector2(1.0, flip))
		draw_rect(Rect2(-sz * 0.5, sz), c)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
