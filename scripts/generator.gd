class_name SudokuGenerator
extends RefCounted
## Seeded puzzle generator: a pure function of (seed, difficulty).
##
## 1. Build a complete grid by randomized backtracking.
## 2. Remove cells in a random order, keeping a removal only while the puzzle
##    still has exactly one solution (SudokuSolver, counting capped at 2), and
##    never going below the difficulty's clue floor.
## 3. Once the clue count is inside the difficulty's range (at or below a
##    random per-attempt ceiling), grade each state with LogicSolver and accept
##    the first whose grade matches.
## If an attempt never matches, the next attempt continues from the same RNG.
## After MAX_ATTEMPTS the closest graded state is used (see _score()). That
## fallback is never a puzzle the logic solver cannot finish: if no attempt has
## produced a gradable state yet, attempts continue (up to MAX_EXTRA_ATTEMPTS)
## until one does. A fallback has exact == false; its `grade` is still honest.
##
## Every random choice goes through one RandomNumberGenerator owned by the
## generator instance (own Fisher-Yates, never the global RNG or
## Array.shuffle()), so a seed always yields the same puzzle. Nothing here
## touches shared mutable state, so generate() is safe to run on a Thread.

## Short alias for the grid tables used in the hot loops. A `const X :=
## ClassName` alias is rejected as "not a constant expression" in Godot 4.7,
## so the alias has to be a preload.
const G := preload("res://scripts/sudoku_grid.gd")

## Bounded so generation time is bounded; the fallback keeps it deterministic.
## Measured hit rate per attempt is about 6% for both Medium and Hard (30-day
## sample: 15.8 and 17.4 attempts on average), so running out is a
## 1-in-millions event. An attempt costs about 9 ms (Medium) / 16 ms (Hard)
## on the dev machine: typical Hard is ~0.3 s, the slowest day in a year
## ~1.6 s, and the (practically unreachable) cap ~4 s. The cap is generous on
## purpose: a slow, rare day beats shipping a wrongly-graded fallback.
## Expert and Grandmaster (15-day samples) hit about 8% and 4% per attempt:
## averages 0.2 s and 0.4 s, worst ~1.1 s; running out stays a
## 1-in-tens-of-thousands-of-days event for Grandmaster.
const MAX_ATTEMPTS: int = 250
## Further attempts allowed only while every state so far was ungradable.
const MAX_EXTRA_ATTEMPTS: int = 1000

## Fallback score weights (lower score = closer to the request).
const SCORE_UNGRADED: int = 10000
const SCORE_PER_GRADE_STEP: int = 100
const SCORE_PER_CLUE_OUTSIDE: int = 1


## Thread-safe cancellation flag for generate(); set it from any thread.
class CancelToken extends RefCounted:
	var _mutex: Mutex = Mutex.new()
	var _cancelled: bool = false

	func cancel() -> void:
		_mutex.lock()
		_cancelled = true
		_mutex.unlock()

	func is_cancelled() -> bool:
		_mutex.lock()
		var c: bool = _cancelled
		_mutex.unlock()
		return c


var _rng: RandomNumberGenerator
var _difficulty: int = 0
# Best fallback candidate so far.
var _best_score: int = 0x7FFFFFFF
var _best: Puzzle = null


## The puzzle for `puzzle_seed` and `difficulty` (a Daily.Difficulty).
## Returns null (and logs an error) for an invalid difficulty, or null when
## `cancel` is cancelled (checked before every attempt). `max_attempts`
## exists so tests can exercise the fallback; games use the default.
static func generate(puzzle_seed: int, difficulty: int, max_attempts: int = MAX_ATTEMPTS,
		cancel: CancelToken = null) -> Puzzle:
	if not Daily.is_valid_difficulty(difficulty):
		push_error("SudokuGenerator: invalid difficulty %d" % difficulty)
		return null
	var gen := SudokuGenerator.new()
	return gen._generate(puzzle_seed, difficulty, maxi(1, max_attempts), cancel)


## The daily puzzle for a "YYYY-MM-DD" date and difficulty (date recorded on
## the result). Same null cases as generate().
static func generate_daily(date_str: String, difficulty: int, cancel: CancelToken = null) -> Puzzle:
	if not Daily.is_valid_difficulty(difficulty):
		push_error("SudokuGenerator: invalid difficulty %d" % difficulty)
		return null
	var p: Puzzle = generate(Daily.seed_for(date_str, difficulty), difficulty, MAX_ATTEMPTS, cancel)
	if p != null:
		p.date = date_str
	return p


## In-place Fisher-Yates shuffle driven by `rng`.
static func shuffle(values: PackedInt32Array, rng: RandomNumberGenerator) -> void:
	for i in range(values.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: int = values[i]
		values[i] = values[j]
		values[j] = tmp


func _generate(puzzle_seed: int, difficulty: int, max_attempts: int, cancel: CancelToken) -> Puzzle:
	_difficulty = difficulty
	_rng = RandomNumberGenerator.new()
	_rng.seed = puzzle_seed
	var attempt: int = 0
	while attempt < max_attempts + MAX_EXTRA_ATTEMPTS:
		if attempt >= max_attempts and _best.grade != LogicSolver.UNGRADED:
			break
		if cancel != null and cancel.is_cancelled():
			return null
		attempt += 1
		var found: Puzzle = _attempt()
		if found != null:
			found.seed_value = puzzle_seed
			found.attempts = attempt
			return found
	# Every attempt evaluates at least one state, so _best is set.
	_best.seed_value = puzzle_seed
	_best.attempts = attempt
	return _best


## One full-grid + dig-out pass. Returns an exact match or null.
func _attempt() -> Puzzle:
	var solution: PackedInt32Array = _full_grid()
	var lo: int = Daily.clue_min(_difficulty)
	var ceiling: int = _rng.randi_range(lo, Daily.clue_max(_difficulty))
	var order := PackedInt32Array()
	for i in G.SIZE:
		order.append(i)
	shuffle(order, _rng)
	var puzzle: PackedInt32Array = solution.duplicate()
	var clues: int = G.SIZE
	var graded_any: bool = false
	for idx in order:
		if clues <= lo:
			break
		var v: int = puzzle[idx]
		puzzle[idx] = 0
		if SudokuSolver.count_solutions(puzzle, 2) != 1:
			puzzle[idx] = v
			continue
		clues -= 1
		if clues <= ceiling:
			graded_any = true
			var p: Puzzle = _evaluate(puzzle, solution, clues)
			if p.exact:
				return p
	if not graded_any:
		# Stuck above the ceiling: still a unique puzzle, keep it as a fallback.
		_evaluate(puzzle, solution, clues)
	return null


## Grade a dig state, remember it as a fallback candidate, and return it.
func _evaluate(puzzle: PackedInt32Array, solution: PackedInt32Array, clues: int) -> Puzzle:
	var report: LogicSolver.Report = LogicSolver.analyze(puzzle)
	var p := Puzzle.new()
	p.difficulty = _difficulty
	p.givens = puzzle.duplicate()
	p.solution = solution.duplicate()
	p.clues = clues
	p.grade = LogicSolver.grade(report, clues)
	p.stalls = report.stalls
	p.techniques = report.used()
	p.exact = p.grade == _difficulty and clues >= Daily.clue_min(_difficulty) \
			and clues <= Daily.clue_max(_difficulty)
	var s: int = _score(p.grade, clues)
	if s < _best_score:  # strict: the earliest of equal candidates wins
		_best_score = s
		_best = p
	return p


## Fallback distance (lower is closer): a puzzle the logic solver cannot
## finish ranks behind every gradable one (the player must never have to
## guess), then grade distance, then clues outside the range.
func _score(grade: int, clues: int) -> int:
	var s: int = 0
	if grade == LogicSolver.UNGRADED:
		s += SCORE_UNGRADED
	else:
		s += absi(grade - _difficulty) * SCORE_PER_GRADE_STEP
	s += maxi(0, Daily.clue_min(_difficulty) - clues) * SCORE_PER_CLUE_OUTSIDE
	s += maxi(0, clues - Daily.clue_max(_difficulty)) * SCORE_PER_CLUE_OUTSIDE
	return s


## A random complete valid grid.
func _full_grid() -> PackedInt32Array:
	var grid: PackedInt32Array = G.empty_grid()
	var rows := PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0])
	var cols := PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0])
	var boxes := PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0])
	var ok: bool = _fill(0, grid, rows, cols, boxes)
	assert(ok, "an empty grid always has a solution")
	return grid


## Randomized backtracking fill, cell by cell in row-major order.
## (Packed arrays are passed by reference, so the callee's writes are shared.)
func _fill(i: int, grid: PackedInt32Array, rows: PackedInt32Array,
		cols: PackedInt32Array, boxes: PackedInt32Array) -> bool:
	if i == G.SIZE:
		return true
	var r: int = G.ROW[i]
	var c: int = G.COL[i]
	var bx: int = G.BOX[i]
	var free_mask: int = G.ALL_DIGITS & ~(rows[r] | cols[c] | boxes[bx])
	if free_mask == 0:
		return false
	var digits: PackedInt32Array = G.mask_digits(free_mask)
	shuffle(digits, _rng)
	for d in digits:
		var b: int = 1 << (d - 1)
		grid[i] = d
		rows[r] |= b
		cols[c] |= b
		boxes[bx] |= b
		if _fill(i + 1, grid, rows, cols, boxes):
			return true
		rows[r] ^= b
		cols[c] ^= b
		boxes[bx] ^= b
	grid[i] = 0
	return false
