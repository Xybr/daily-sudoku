class_name TestUtil
extends RefCounted
## Shared helpers for the test suites (static, no state).



## True if every given in `puzzle` matches `solution`.
static func givens_match(puzzle: PackedInt32Array, solution: PackedInt32Array) -> bool:
	if puzzle.size() != SudokuGrid.SIZE or solution.size() != SudokuGrid.SIZE:
		return false
	for i in SudokuGrid.SIZE:
		if puzzle[i] != 0 and puzzle[i] != solution[i]:
			return false
	return true


## A full candidate-mask array (every cell may hold every digit).
static func full_candidates() -> PackedInt32Array:
	var cand := PackedInt32Array()
	cand.resize(SudokuGrid.SIZE)
	cand.fill(SudokuGrid.ALL_DIGITS)
	return cand


## Mask for a list of digits.
static func mask_of(digits: Array[int]) -> int:
	var m: int = 0
	for d in digits:
		m |= SudokuGrid.bit(d)
	return m


## Microseconds -> "12.3 ms".
static func ms(usec: int) -> String:
	return "%.1f ms" % (usec / 1000.0)


## Result of trace().
class Trace extends RefCounted:
	## No step ever placed a wrong digit or removed a cell's true digit.
	var sound: bool = true
	## Steps per LogicSolver.Technique, counted independently of analyze().
	var steps: PackedInt32Array = PackedInt32Array()
	var stalls: int = 0
	## The grid where the trace stopped.
	var values: PackedInt32Array = PackedInt32Array()
	## analyze() reported the same steps, stalls, final grid and outcome.
	var matches_analyze: bool = false


## Step through `givens` one technique application at a time (simplest first,
## via LogicSolver.apply_technique), checking every step against `solution`.
## An independent re-implementation of analyze()'s loop, used to cross-check
## it.
static func trace(givens: PackedInt32Array, solution: PackedInt32Array) -> Trace:
	var tr := Trace.new()
	tr.steps.resize(LogicSolver.Technique.size())
	tr.steps.fill(0)
	var values: PackedInt32Array = givens.duplicate()
	var cand: PackedInt32Array = SudokuGrid.candidate_masks(values)
	var after_single: bool = true
	while SudokuGrid.count_clues(values) < SudokuGrid.SIZE and tr.sound:
		var used: int = -1
		for tech in LogicSolver.Technique.size():
			var res: LogicSolver.StepResult = LogicSolver.apply_technique(values, cand, tech)
			if res.progress:
				used = tech
				values = res.values
				cand = res.candidates
				if res.contradiction:
					tr.sound = false
				break
		if used < 0:
			break
		tr.steps[used] += 1
		if used >= LogicSolver.Technique.LOCKED_CANDIDATES:
			if after_single:
				tr.stalls += 1
			after_single = false
		else:
			after_single = true
		for i in SudokuGrid.SIZE:
			if values[i] != 0:
				if values[i] != solution[i]:
					tr.sound = false
			elif (cand[i] & SudokuGrid.bit(solution[i])) == 0:
				tr.sound = false
	tr.values = values
	var report: LogicSolver.Report = LogicSolver.analyze(givens)
	tr.matches_analyze = report.steps == tr.steps and report.stalls == tr.stalls \
			and report.grid == values and report.solved == (values == solution)
	return tr
