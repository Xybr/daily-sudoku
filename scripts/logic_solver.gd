class_name LogicSolver
extends RefCounted
## Human-style Sudoku solver used to grade puzzles.
##
## It repeatedly applies the simplest technique that makes progress
## (singles first, X-wing last) and records how often each was needed and how
## many times singles got stuck. A puzzle is only graded when these techniques
## alone fully solve it; the solver never guesses. Each call works on its own
## instance, so it is thread-safe.

## Short alias for the grid tables used in the hot loops. A `const X :=
## ClassName` alias is rejected as "not a constant expression" in Godot 4.7,
## so the alias has to be a preload.
const G := preload("res://scripts/sudoku_grid.gd")

## Techniques in the order they are tried (simplest first). Indices at or
## above LOCKED_CANDIDATES are "non-single" techniques.
enum Technique {
	NAKED_SINGLE,
	HIDDEN_SINGLE,
	LOCKED_CANDIDATES,
	NAKED_PAIR,
	HIDDEN_PAIR,
	NAKED_TRIPLE,
	HIDDEN_TRIPLE,
	X_WING,
}

## Grade value for a puzzle the logic solver cannot finish.
const UNGRADED: int = -1
## Hard without a triple/X-wing needs at least this many stall episodes
## (PLAN.md). Hard's clue cap comes from Daily.clue_max(HARD).
const HARD_MIN_STALLS: int = 2


## Result of a logic solve.
class Report extends RefCounted:
	## True if the techniques alone filled every cell (validly).
	var solved: bool = false
	## Steps taken per technique, indexed by LogicSolver.Technique. A step is
	## one placement (singles) or one elimination group (everything else).
	var steps: PackedInt32Array = PackedInt32Array()
	## Stall episodes: runs of non-single steps between single placements,
	## i.e. how many times singles alone got stuck.
	var stalls: int = 0
	## The grid as far as the solver got (the solution when solved).
	var grid: PackedInt32Array = PackedInt32Array()
	## True if the solver hit a contradiction (only possible for a puzzle with
	## no solution).
	var contradiction: bool = false

	func _init() -> void:
		steps.resize(Technique.size())
		steps.fill(0)

	func count(technique: int) -> int:
		return steps[technique]

	func single_steps() -> int:
		return steps[Technique.NAKED_SINGLE] + steps[Technique.HIDDEN_SINGLE]

	func non_single_steps() -> int:
		var n: int = 0
		for t in range(Technique.LOCKED_CANDIDATES, Technique.size()):
			n += steps[t]
		return n

	## The hardest technique used, or -1 if none was needed (a full grid).
	func hardest() -> int:
		for t in range(Technique.size() - 1, -1, -1):
			if steps[t] > 0:
				return t
		return -1

	## Technique name -> step count, for the techniques that were used.
	func used() -> Dictionary[String, int]:
		var out: Dictionary[String, int] = {}
		for t in steps.size():
			if steps[t] > 0:
				out[LogicSolver.technique_name(t)] = steps[t]
		return out


## Result of apply_technique().
class StepResult extends RefCounted:
	## True if the technique placed a digit or removed a candidate.
	var progress: bool = false
	## True if the step left a cell (or a digit in a unit) with no option.
	var contradiction: bool = false
	var values: PackedInt32Array = PackedInt32Array()
	var candidates: PackedInt32Array = PackedInt32Array()


var _values: PackedInt32Array
var _cand: PackedInt32Array
var _report: Report
var _contradiction: bool = false
# Empty cells left (maintained by _place; valid during _run()).
var _empty_count: int = 0
# Cells that may have become naked singles since the last sweep (may hold
# stale or duplicate entries; the sweep re-checks each one).
var _single_queue: PackedInt32Array = PackedInt32Array()
# Cache for _unit_positions(); cleared whenever a candidate changes.
var _pos: PackedInt32Array = PackedInt32Array()
var _pos_valid: bool = false


## Lower-case technique name ("naked_pair"), as used in reports and saves.
static func technique_name(technique: int) -> String:
	return String(Technique.keys()[technique]).to_lower()


## Technique for a name from technique_name(), or -1.
static func technique_index(technique_name_text: String) -> int:
	return Technique.keys().find(technique_name_text.to_upper())


## Solve `grid` with logic only and report which techniques it took.
static func analyze(grid: PackedInt32Array) -> Report:
	var s := LogicSolver.new()
	return s._run(grid)


## Grade a puzzle from its logic report and clue count (PLAN.md). Returns a
## Daily.Difficulty value, or UNGRADED if the techniques cannot solve it.
## - EASY: singles only.
## - HARD: at most Daily.clue_max(HARD) clues and either a triple / X-wing
##   or at least HARD_MIN_STALLS stall episodes. A triple or X-wing with more
##   clues also grades HARD (it is too hard for MEDIUM), but is outside every
##   difficulty's acceptance window, so the generator never ships it.
## - MEDIUM: anything else (locked candidates and pairs only).
static func grade(report: Report, clues: int) -> int:
	if not report.solved:
		return UNGRADED
	if report.hardest() >= Technique.NAKED_TRIPLE:
		return Daily.Difficulty.HARD
	if report.non_single_steps() == 0:
		return Daily.Difficulty.EASY
	if clues <= Daily.clue_max(Daily.Difficulty.HARD) and report.stalls >= HARD_MIN_STALLS:
		return Daily.Difficulty.HARD
	return Daily.Difficulty.MEDIUM


## analyze() + grade() in one call.
static func grade_puzzle(grid: PackedInt32Array) -> int:
	return grade(analyze(grid), G.count_clues(grid))


## Apply one step of a single technique to an explicit candidate state (for
## tests and future hint explanations). `values` is a grid (0 = empty) and
## `candidates` its per-cell masks (0 for filled cells); neither is modified.
static func apply_technique(values: PackedInt32Array, candidates: PackedInt32Array,
		technique: int) -> StepResult:
	var s := LogicSolver.new()
	s._values = values.duplicate()
	s._cand = candidates.duplicate()
	var r := StepResult.new()
	r.progress = s._apply(technique)
	r.contradiction = s._contradiction
	r.values = s._values
	r.candidates = s._cand
	return r


func _apply(technique: int) -> bool:
	match technique:
		Technique.NAKED_SINGLE:
			return _naked_single()
		Technique.HIDDEN_SINGLE:
			return _hidden_single()
		Technique.LOCKED_CANDIDATES:
			return _locked_candidates()
		Technique.NAKED_PAIR:
			return _naked_subset(2)
		Technique.HIDDEN_PAIR:
			return _hidden_subset(2)
		Technique.NAKED_TRIPLE:
			return _naked_subset(3)
		Technique.HIDDEN_TRIPLE:
			return _hidden_subset(3)
		Technique.X_WING:
			return _x_wing()
	return false


func _run(grid: PackedInt32Array) -> Report:
	_report = Report.new()
	if not G.is_consistent(grid):
		_report.contradiction = true
		_report.grid = grid.duplicate()
		return _report
	_values = grid.duplicate()
	_cand = G.candidate_masks(grid)
	for i in G.SIZE:
		if _values[i] == 0:
			_empty_count += 1
			if _cand[i] == 0:
				_contradiction = true
			elif G.POPCOUNT[_cand[i]] == 1:
				_single_queue.append(i)
	# A stall episode starts when a non-single step follows a single (or is the
	# first step).
	var after_single: bool = true
	while not _contradiction and _empty_count > 0:
		# Fast path: place every naked single in one sweep. The set placed is
		# the same as one-at-a-time (naked-single propagation is order
		# independent), so step counts and stalls are unchanged.
		var placed: int = _naked_single_sweep()
		if placed > 0:
			_report.steps[Technique.NAKED_SINGLE] += placed
			after_single = true
			continue
		var used: int = -1
		for t in range(Technique.HIDDEN_SINGLE, Technique.size()):
			if _apply(t):
				used = t
				break
		if used < 0:
			break
		_report.steps[used] += 1
		if used >= Technique.LOCKED_CANDIDATES:
			if after_single:
				_report.stalls += 1
			after_single = false
		else:
			after_single = true
	_report.contradiction = _contradiction
	_report.solved = not _contradiction and G.is_solved(_values)
	_report.grid = _values.duplicate()
	return _report


func _place(i: int, digit: int) -> void:
	_pos_valid = false
	_values[i] = digit
	_cand[i] = 0
	_empty_count -= 1
	var clear: int = ~(1 << (digit - 1))
	var base: int = i * 20
	for k in 20:
		var p: int = G.PEERS[base + k]
		if _values[p] == 0:
			var m: int = _cand[p] & clear
			if m != _cand[p]:
				_cand[p] = m
				if m == 0:
					_contradiction = true
				elif G.POPCOUNT[m] == 1:
					_single_queue.append(p)
		elif _values[p] == digit:
			_contradiction = true


## Remove `mask` from cell i's candidates; true if anything was removed.
func _eliminate(i: int, mask: int) -> bool:
	if _values[i] != 0 or (_cand[i] & mask) == 0:
		return false
	_pos_valid = false
	_cand[i] &= ~mask
	if _cand[i] == 0:
		_contradiction = true
	elif G.POPCOUNT[_cand[i]] == 1:
		_single_queue.append(i)
	return true


## Place naked singles until none remain (driven by _single_queue, so it
## costs nothing when there are none); returns how many were placed.
func _naked_single_sweep() -> int:
	var placed: int = 0
	while not _single_queue.is_empty() and not _contradiction:
		var i: int = _single_queue[_single_queue.size() - 1]
		_single_queue.remove_at(_single_queue.size() - 1)
		if _values[i] == 0 and G.POPCOUNT[_cand[i]] == 1:
			_place(i, G.digit_of_bit(_cand[i]))
			placed += 1
	return placed


func _naked_single() -> bool:
	for i in G.SIZE:
		if _values[i] == 0 and G.POPCOUNT[_cand[i]] == 1:
			_place(i, G.digit_of_bit(_cand[i]))
			return true
	return false


func _hidden_single() -> bool:
	for u in G.UNIT_COUNT:
		var base: int = u * 9
		var once: int = 0
		var twice: int = 0
		var placed: int = 0
		for k in 9:
			var i: int = G.UNIT_CELLS[base + k]
			if _values[i] != 0:
				placed |= 1 << (_values[i] - 1)
			else:
				var m: int = _cand[i]
				twice |= once & m
				once |= m
		if (once | placed) != G.ALL_DIGITS:
			_contradiction = true  # some digit has nowhere left in this unit
			return false
		var singles: int = once & ~twice
		if singles == 0:
			continue
		var b: int = singles & -singles
		for k in 9:
			var i: int = G.UNIT_CELLS[base + k]
			if _values[i] == 0 and (_cand[i] & b) != 0:
				_place(i, G.digit_of_bit(b))
				return true
	return false


## Where each digit may go in each unit: result[u * 9 + (d - 1)] is a 9-bit
## mask of positions k (UNIT_CELLS order) in unit u. Cached until a candidate
## changes, so the unit scans below are mask tests. Callers must not modify it.
func _unit_positions() -> PackedInt32Array:
	if _pos_valid:
		return _pos
	var pos := PackedInt32Array()
	pos.resize(G.UNIT_COUNT * 9)
	pos.fill(0)
	for i in G.SIZE:
		if _values[i] != 0:
			continue
		var r: int = G.ROW[i]
		var c: int = G.COL[i]
		var row_base: int = (G.ROW_UNIT + r) * 9
		var col_base: int = (G.COL_UNIT + c) * 9
		var box_base: int = (G.BOX_UNIT + G.BOX[i]) * 9
		var row_bit: int = 1 << c
		var col_bit: int = 1 << r
		var box_bit: int = 1 << ((r % 3) * 3 + c % 3)
		var m: int = _cand[i]
		while m != 0:
			var b: int = m & -m
			m ^= b
			# Digit index of a single bit, inlined (hot loop; see digit_of_bit).
			var d0: int = G.POPCOUNT[b - 1]
			pos[row_base + d0] |= row_bit
			pos[col_base + d0] |= col_bit
			pos[box_base + d0] |= box_bit
	_pos = pos
	_pos_valid = true
	return pos


## Pointing (box -> line), then claiming (line -> box). One elimination group
## per call.
func _locked_candidates() -> bool:
	var pos: PackedInt32Array = _unit_positions()
	# Pointing: within a box, a digit confined to one row or column of it.
	# Box positions 0-2 are its first row, 0/3/6 its first column, etc.
	for bx in 9:
		var base: int = (G.BOX_UNIT + bx) * 9
		var top_left: int = G.UNIT_CELLS[base]
		for d0 in 9:
			var m: int = pos[base + d0]
			if G.POPCOUNT[m] < 2:
				continue
			var line_unit: int = -1
			for k in 3:
				if (m & ~(0b111 << (3 * k))) == 0:
					line_unit = G.ROW_UNIT + G.ROW[top_left] + k
				elif (m & ~(0b001001001 << k)) == 0:
					line_unit = G.COL_UNIT + G.COL[top_left] + k
			if line_unit >= 0 and _eliminate_outside_box(line_unit, bx, 1 << d0):
				return true
	# Claiming: within a row or column, a digit confined to one box. Line
	# positions 0-2 lie in one box, 3-5 the next, 6-8 the last.
	for u in range(G.ROW_UNIT, G.BOX_UNIT):
		var base: int = u * 9
		for d0 in 9:
			var m: int = pos[base + d0]
			if G.POPCOUNT[m] < 2:
				continue
			for k in 3:
				if (m & ~(0b111 << (3 * k))) != 0:
					continue
				var bx: int = G.BOX[G.UNIT_CELLS[base + 3 * k]]
				var changed: bool = false
				var bbase: int = (G.BOX_UNIT + bx) * 9
				for j in 9:
					var i: int = G.UNIT_CELLS[bbase + j]
					var in_line: bool = (G.ROW[i] == u) if u < G.COL_UNIT else (G.COL[i] == u - G.COL_UNIT)
					if not in_line and _eliminate(i, 1 << d0):
						changed = true
				if changed:
					return true
	return false


func _eliminate_outside_box(line_unit: int, bx: int, b: int) -> bool:
	var changed: bool = false
	var base: int = line_unit * 9
	for k in 9:
		var i: int = G.UNIT_CELLS[base + k]
		if G.BOX[i] != bx and _eliminate(i, b):
			changed = true
	return changed


## Naked pair (size 2) / triple (size 3): `size` cells in a unit whose
## candidates together are exactly `size` digits; those digits leave every
## other cell of the unit.
func _naked_subset(size: int) -> bool:
	for u in G.UNIT_COUNT:
		var base: int = u * 9
		var cells := PackedInt32Array()
		for k in 9:
			var i: int = G.UNIT_CELLS[base + k]
			if _values[i] == 0:
				var pc: int = G.POPCOUNT[_cand[i]]
				if pc >= 2 and pc <= size:
					cells.append(i)
		var n: int = cells.size()
		if n < size:
			continue
		for a in n:
			for bb in range(a + 1, n):
				var m2: int = _cand[cells[a]] | _cand[cells[bb]]
				if size == 2:
					if G.POPCOUNT[m2] == 2 and _clear_unit_except(base, m2, cells[a], cells[bb], -1):
						return true
					continue
				if G.POPCOUNT[m2] > 3:
					continue
				for c in range(bb + 1, n):
					var m3: int = m2 | _cand[cells[c]]
					if G.POPCOUNT[m3] == 3 and _clear_unit_except(base, m3, cells[a], cells[bb], cells[c]):
						return true
	return false


func _clear_unit_except(base: int, mask: int, x: int, y: int, z: int) -> bool:
	var changed: bool = false
	for k in 9:
		var i: int = G.UNIT_CELLS[base + k]
		if i != x and i != y and i != z and _eliminate(i, mask):
			changed = true
	return changed


## Hidden pair (size 2) / triple (size 3): `size` digits whose possible places
## in a unit are exactly `size` cells; those cells lose every other candidate.
func _hidden_subset(size: int) -> bool:
	var all_pos: PackedInt32Array = _unit_positions()
	for u in G.UNIT_COUNT:
		var base: int = u * 9
		# all_pos[base + d0] = positions in this unit where digit d0 + 1 may go.
		var digits := PackedInt32Array()
		for d0 in 9:
			var pc: int = G.POPCOUNT[all_pos[base + d0]]
			if pc >= 2 and pc <= size:
				digits.append(d0)
		var n: int = digits.size()
		if n < size:
			continue
		for a in n:
			for bb in range(a + 1, n):
				var p2: int = all_pos[base + digits[a]] | all_pos[base + digits[bb]]
				var dm2: int = (1 << digits[a]) | (1 << digits[bb])
				if size == 2:
					if G.POPCOUNT[p2] == 2 and _keep_only(base, p2, dm2):
						return true
					continue
				if G.POPCOUNT[p2] > 3:
					continue
				for c in range(bb + 1, n):
					var p3: int = p2 | all_pos[base + digits[c]]
					if G.POPCOUNT[p3] == 3 and _keep_only(base, p3, dm2 | (1 << digits[c])):
						return true
	return false


## In the unit cells picked by position mask `positions`, remove every
## candidate outside `keep`.
func _keep_only(base: int, positions: int, keep: int) -> bool:
	var changed: bool = false
	for k in 9:
		if (positions & (1 << k)) != 0:
			if _eliminate(G.UNIT_CELLS[base + k], G.ALL_DIGITS & ~keep):
				changed = true
	return changed


## X-wing on rows, then on columns.
func _x_wing() -> bool:
	var pos: PackedInt32Array = _unit_positions()
	for by_rows: bool in [true, false]:
		# Row units list a digit's columns; column units list its rows.
		var first_unit: int = G.ROW_UNIT if by_rows else G.COL_UNIT
		for d0 in 9:
			var b: int = 1 << d0
			for l1 in 9:
				var m: int = pos[(first_unit + l1) * 9 + d0]
				if G.POPCOUNT[m] != 2:
					continue
				for l2 in range(l1 + 1, 9):
					if pos[(first_unit + l2) * 9 + d0] != m:
						continue
					var changed: bool = false
					for cross in 9:
						if (m & (1 << cross)) == 0:
							continue
						for l in 9:
							if l == l1 or l == l2:
								continue
							var i: int = G.index(l, cross) if by_rows else G.index(cross, l)
							if _eliminate(i, b):
								changed = true
					if changed:
						return true
	return false
