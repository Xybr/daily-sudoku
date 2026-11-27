extends RefCounted
## Tests for scripts/solver.gd (solution counter) and scripts/logic_solver.gd
## (technique solver and grader).

## Pure logic: runs on a worker thread (see run_tests.gd).
const RUN_ON_THREAD: bool = true

const T := LogicSolver.Technique
## Generated puzzles checked step by step in _test_soundness().
const SOUNDNESS_STATES: int = 100

## Published puzzles with their known solutions: [name, puzzle, solution].
const KNOWN: Array = [
	# Wikipedia "Sudoku" article example.
	["wikipedia",
		"53..7....6..195....98....6.8...6...34..8.3..17...2...6.6....28....419..5....8..79",
		"534678912672195348198342567859761423426853791713924856961537284287419635345286179"],
	# Project Euler problem 96, grid 01.
	["euler96_01",
		"003020600900305001001806400008102900700000008006708200002609500800203009005010300",
		"483921657967345821251876493548132976729564138136798245372689514814253769695417382"],
	# Arto Inkala's "world's hardest sudoku" (2012).
	["inkala_2012",
		"8..........36......7..9.2...5...7.......457.....1...3...1....68..85...1..9....4..",
		"812753649943682175675491283154237896369845721287169534521974368438526917796318452"],
]


func run(t: TestRunner) -> void:
	_test_known_puzzles_solve(t)
	_test_solution_counts(t)
	_test_two_solution_grid(t)
	_test_logic_on_known(t)
	_test_naked_single(t)
	_test_hidden_single(t)
	_test_locked_pointing(t)
	_test_locked_claiming(t)
	_test_naked_pair(t)
	_test_hidden_pair(t)
	_test_naked_triple(t)
	_test_hidden_triple(t)
	_test_x_wing(t)
	_test_swordfish(t)
	_test_xy_wing(t)
	_test_xyz_wing(t)
	_test_jellyfish(t)
	_test_xy_chain(t)
	_test_advanced_soundness(t)
	_test_no_false_progress(t)
	_test_technique_names(t)
	_test_step_result(t)
	_test_grade_rules(t)
	_test_soundness(t)


func _test_known_puzzles_solve(t: TestRunner) -> void:
	for entry: Array in KNOWN:
		var name: String = entry[0]
		var puzzle: PackedInt32Array = SudokuGrid.from_string(entry[1])
		var expected: PackedInt32Array = SudokuGrid.from_string(entry[2])
		t.check("known %s: expected solution is valid and fits the givens" % name,
				SudokuGrid.is_solved(expected) and TestUtil.givens_match(puzzle, expected))
		var start: int = Time.get_ticks_usec()
		var solved: PackedInt32Array = SudokuSolver.solve(puzzle)
		var took: int = Time.get_ticks_usec() - start
		t.check("known %s: solver finds the published solution (%s)" % [name, TestUtil.ms(took)],
				solved == expected)
		t.check("known %s: exactly one solution" % name, SudokuSolver.count_solutions(puzzle, 2) == 1)


func _test_solution_counts(t: TestRunner) -> void:
	var empty: PackedInt32Array = SudokuGrid.empty_grid()
	t.check("count: empty grid stops at cap 2", SudokuSolver.count_solutions(empty, 2) == 2)
	t.check("count: empty grid stops at cap 5", SudokuSolver.count_solutions(empty, 5) == 5)
	var full: PackedInt32Array = SudokuGrid.from_string(KNOWN[0][2])
	t.check("count: full grid has 1", SudokuSolver.count_solutions(full) == 1)
	t.check("count: has_unique_solution(full)", SudokuSolver.has_unique_solution(full))
	var bad: PackedInt32Array = full.duplicate()
	bad[0] = bad[1]
	t.check("count: inconsistent grid has 0", SudokuSolver.count_solutions(bad) == 0)
	t.check("count: solve() of inconsistent grid is empty", SudokuSolver.solve(bad).is_empty())
	# Consistent so far but unsolvable: r1c1 empty with all its candidates
	# blocked (1-8 in its row, 9 in its column).
	var dead: PackedInt32Array = SudokuGrid.empty_grid()
	for c in range(1, 9):
		dead[c] = c
	dead[SudokuGrid.index(5, 0)] = 9
	t.check("count: dead-end grid has 0", SudokuSolver.count_solutions(dead) == 0)


## A solution with a "deadly rectangle" blanked out has exactly two solutions.
func _test_two_solution_grid(t: TestRunner) -> void:
	var sol: PackedInt32Array = SudokuGrid.from_string(KNOWN[0][2])
	var cells: PackedInt32Array = _find_deadly_rectangle(sol)
	t.check("two-solution: rectangle found in known solution", cells.size() == 4)
	if cells.size() != 4:
		return
	var g: PackedInt32Array = sol.duplicate()
	for i in cells:
		g[i] = 0
	t.check("two-solution: counter reports 2", SudokuSolver.count_solutions(g, 2) == 2)
	t.check("two-solution: counter reports 2 with a higher cap", SudokuSolver.count_solutions(g, 10) == 2)
	t.check("two-solution: not unique", not SudokuSolver.has_unique_solution(g))


## Cells (r1,c1),(r1,c2),(r2,c1),(r2,c2) in one band and two boxes holding
## a b / b a: swapping them gives a second valid solution.
func _find_deadly_rectangle(sol: PackedInt32Array) -> PackedInt32Array:
	for r1 in 9:
		for r2 in range(r1 + 1, 9):
			if SudokuGrid.BOX[SudokuGrid.index(r1, 0)] != SudokuGrid.BOX[SudokuGrid.index(r2, 0)]:
				continue  # rows must share a band
			for c1 in 9:
				for c2 in range(c1 + 1, 9):
					if SudokuGrid.BOX[SudokuGrid.index(0, c1)] == SudokuGrid.BOX[SudokuGrid.index(0, c2)]:
						continue  # columns in different boxes
					var a: int = sol[SudokuGrid.index(r1, c1)]
					var b: int = sol[SudokuGrid.index(r1, c2)]
					if sol[SudokuGrid.index(r2, c1)] == b and sol[SudokuGrid.index(r2, c2)] == a:
						return PackedInt32Array([SudokuGrid.index(r1, c1), SudokuGrid.index(r1, c2),
								SudokuGrid.index(r2, c1), SudokuGrid.index(r2, c2)])
	return PackedInt32Array()


func _test_logic_on_known(t: TestRunner) -> void:
	var wiki: LogicSolver.Report = LogicSolver.analyze(SudokuGrid.from_string(KNOWN[0][1]))
	t.check("logic: wikipedia puzzle solved by logic", wiki.solved and wiki.grid == SudokuGrid.from_string(KNOWN[0][2]))
	t.check("logic: wikipedia puzzle needs singles only", wiki.non_single_steps() == 0
			and wiki.single_steps() == 51, str(wiki.used()))
	t.check("logic: wikipedia grades Easy", LogicSolver.grade_puzzle(SudokuGrid.from_string(KNOWN[0][1])) == Daily.Difficulty.EASY)
	var euler: LogicSolver.Report = LogicSolver.analyze(SudokuGrid.from_string(KNOWN[1][1]))
	t.check("logic: euler 01 solved by logic", euler.solved and euler.grid == SudokuGrid.from_string(KNOWN[1][2]))
	# Far beyond the technique set: must be reported unsolved, never guessed.
	var inkala_grid: PackedInt32Array = SudokuGrid.from_string(KNOWN[2][1])
	var inkala: LogicSolver.Report = LogicSolver.analyze(inkala_grid)
	t.check("logic: inkala is not solvable with the technique set", not inkala.solved and not inkala.contradiction)
	t.check("logic: inkala is ungraded", LogicSolver.grade(inkala, SudokuGrid.count_clues(inkala_grid)) == LogicSolver.UNGRADED)
	t.check("logic: partial progress agrees with the solution", TestUtil.givens_match(inkala.grid, SudokuGrid.from_string(KNOWN[2][2])))
	var full: LogicSolver.Report = LogicSolver.analyze(SudokuGrid.from_string(KNOWN[0][2]))
	t.check("logic: full grid solved with no steps", full.solved and full.hardest() == -1)
	var bad: PackedInt32Array = SudokuGrid.from_string(KNOWN[0][1])
	bad[2] = 5
	var bad_report: LogicSolver.Report = LogicSolver.analyze(bad)
	t.check("logic: inconsistent grid is a contradiction", bad_report.contradiction and not bad_report.solved)


## Helper: an empty grid with full candidates, then apply one technique.
func _apply(cand: PackedInt32Array, technique: int) -> LogicSolver.StepResult:
	return LogicSolver.apply_technique(SudokuGrid.empty_grid(), cand, technique)


func _test_naked_single(t: TestRunner) -> void:
	var g: PackedInt32Array = SudokuGrid.from_string(KNOWN[0][1])
	var cand: PackedInt32Array = SudokuGrid.candidate_masks(g)
	var res: LogicSolver.StepResult = LogicSolver.apply_technique(g, cand, T.NAKED_SINGLE)
	var values: PackedInt32Array = res.values
	var placed: int = SudokuGrid.count_clues(values) - SudokuGrid.count_clues(g)
	t.check("naked single: places exactly one correct digit", res.progress and placed == 1
			and TestUtil.givens_match(values, SudokuGrid.from_string(KNOWN[0][2])))


func _test_hidden_single(t: TestRunner) -> void:
	var cand: PackedInt32Array = TestUtil.full_candidates()
	# Digit 5 can only go in r1c4 within row 1 (every other row-1 cell lacks it).
	for c in 9:
		if c != 3:
			cand[SudokuGrid.index(0, c)] &= ~SudokuGrid.bit(5)
	var res: LogicSolver.StepResult = _apply(cand, T.HIDDEN_SINGLE)
	var values: PackedInt32Array = res.values
	t.check("hidden single: places 5 at r1c4", res.progress and values[SudokuGrid.index(0, 3)] == 5)
	var after: PackedInt32Array = res.candidates
	t.check("hidden single: 5 removed from peers", (after[SudokuGrid.index(5, 3)] & SudokuGrid.bit(5)) == 0
			and (after[SudokuGrid.index(1, 4)] & SudokuGrid.bit(5)) == 0)


func _test_locked_pointing(t: TestRunner) -> void:
	var cand: PackedInt32Array = TestUtil.full_candidates()
	# In box 0, digit 1 only in row 0 (cells r1c1, r1c2).
	for i in [SudokuGrid.index(0, 2), SudokuGrid.index(1, 0), SudokuGrid.index(1, 1), SudokuGrid.index(1, 2),
			SudokuGrid.index(2, 0), SudokuGrid.index(2, 1), SudokuGrid.index(2, 2)]:
		cand[i] &= ~SudokuGrid.bit(1)
	var res: LogicSolver.StepResult = _apply(cand, T.LOCKED_CANDIDATES)
	var after: PackedInt32Array = res.candidates
	var ok: bool = res.progress
	for c in range(3, 9):
		if (after[SudokuGrid.index(0, c)] & SudokuGrid.bit(1)) != 0:
			ok = false
	ok = ok and (after[SudokuGrid.index(0, 0)] & SudokuGrid.bit(1)) != 0 and (after[SudokuGrid.index(4, 4)] & SudokuGrid.bit(1)) != 0
	t.check("locked candidates: pointing removes 1 from the rest of row 1", ok)


func _test_locked_claiming(t: TestRunner) -> void:
	var cand: PackedInt32Array = TestUtil.full_candidates()
	# In row 0, digit 1 only in box 0.
	for c in range(3, 9):
		cand[SudokuGrid.index(0, c)] &= ~SudokuGrid.bit(1)
	var res: LogicSolver.StepResult = _apply(cand, T.LOCKED_CANDIDATES)
	var after: PackedInt32Array = res.candidates
	var ok: bool = res.progress
	for r in [1, 2]:
		for c in 3:
			if (after[SudokuGrid.index(r, c)] & SudokuGrid.bit(1)) != 0:
				ok = false
	ok = ok and (after[SudokuGrid.index(0, 1)] & SudokuGrid.bit(1)) != 0 and (after[SudokuGrid.index(1, 5)] & SudokuGrid.bit(1)) != 0
	t.check("locked candidates: claiming removes 1 from the rest of box 1", ok)


func _test_naked_pair(t: TestRunner) -> void:
	var cand: PackedInt32Array = TestUtil.full_candidates()
	var pair: int = TestUtil.mask_of([1, 2])
	cand[SudokuGrid.index(0, 0)] = pair
	cand[SudokuGrid.index(0, 5)] = pair
	var res: LogicSolver.StepResult = _apply(cand, T.NAKED_PAIR)
	var after: PackedInt32Array = res.candidates
	var ok: bool = res.progress and after[SudokuGrid.index(0, 0)] == pair and after[SudokuGrid.index(0, 5)] == pair
	for c in 9:
		if c != 0 and c != 5 and (after[SudokuGrid.index(0, c)] & pair) != 0:
			ok = false
	ok = ok and after[SudokuGrid.index(1, 0)] == SudokuGrid.ALL_DIGITS
	t.check("naked pair: {1,2} removed from the rest of the row only", ok)


func _test_hidden_pair(t: TestRunner) -> void:
	var cand: PackedInt32Array = TestUtil.full_candidates()
	var pair: int = TestUtil.mask_of([1, 2])
	for c in range(2, 9):
		cand[SudokuGrid.index(0, c)] &= ~pair
	var res: LogicSolver.StepResult = _apply(cand, T.HIDDEN_PAIR)
	var after: PackedInt32Array = res.candidates
	t.check("hidden pair: r1c1 and r1c2 reduced to {1,2}", res.progress
			and after[SudokuGrid.index(0, 0)] == pair and after[SudokuGrid.index(0, 1)] == pair
			and after[SudokuGrid.index(0, 2)] == SudokuGrid.ALL_DIGITS & ~pair)


func _test_naked_triple(t: TestRunner) -> void:
	var cand: PackedInt32Array = TestUtil.full_candidates()
	cand[SudokuGrid.index(0, 0)] = TestUtil.mask_of([1, 2])
	cand[SudokuGrid.index(0, 4)] = TestUtil.mask_of([2, 3])
	cand[SudokuGrid.index(0, 8)] = TestUtil.mask_of([1, 3])
	var pairs_first: LogicSolver.StepResult = _apply(cand, T.NAKED_PAIR)
	t.check("naked triple: no naked pair present", not pairs_first.progress)
	var res: LogicSolver.StepResult = _apply(cand, T.NAKED_TRIPLE)
	var after: PackedInt32Array = res.candidates
	var trio: int = TestUtil.mask_of([1, 2, 3])
	var ok: bool = res.progress
	for c in [1, 2, 3, 5, 6, 7]:
		if (after[SudokuGrid.index(0, c)] & trio) != 0:
			ok = false
	t.check("naked triple: {1,2,3} removed from the rest of the row", ok)


func _test_hidden_triple(t: TestRunner) -> void:
	var cand: PackedInt32Array = TestUtil.full_candidates()
	var trio: int = TestUtil.mask_of([1, 2, 3])
	for c in range(3, 9):
		cand[SudokuGrid.index(0, c)] &= ~trio
	cand[SudokuGrid.index(0, 0)] = TestUtil.mask_of([1, 2, 4, 5])
	cand[SudokuGrid.index(0, 1)] = TestUtil.mask_of([2, 3, 6])
	cand[SudokuGrid.index(0, 2)] = TestUtil.mask_of([1, 3, 7])
	var res: LogicSolver.StepResult = _apply(cand, T.HIDDEN_TRIPLE)
	var after: PackedInt32Array = res.candidates
	t.check("hidden triple: cells reduced to the triple digits", res.progress
			and after[SudokuGrid.index(0, 0)] == TestUtil.mask_of([1, 2])
			and after[SudokuGrid.index(0, 1)] == TestUtil.mask_of([2, 3])
			and after[SudokuGrid.index(0, 2)] == TestUtil.mask_of([1, 3]))


func _test_x_wing(t: TestRunner) -> void:
	var cand: PackedInt32Array = TestUtil.full_candidates()
	# Digit 1 in rows 1 and 5 only at columns 2 and 7.
	for r in [1, 5]:
		for c in 9:
			if c != 2 and c != 7:
				cand[SudokuGrid.index(r, c)] &= ~SudokuGrid.bit(1)
	var res: LogicSolver.StepResult = _apply(cand, T.X_WING)
	var after: PackedInt32Array = res.candidates
	var ok: bool = res.progress
	for r in 9:
		for c in [2, 7]:
			var has: bool = (after[SudokuGrid.index(r, c)] & SudokuGrid.bit(1)) != 0
			if has != (r == 1 or r == 5):
				ok = false
	ok = ok and (after[SudokuGrid.index(0, 0)] & SudokuGrid.bit(1)) != 0
	t.check("x-wing: 1 removed from columns 3 and 8 outside rows 2 and 6", ok)


## Full candidates except digit 1, which in each listed row stays only in the
## listed columns.
func _fish_candidates(rows: Dictionary) -> PackedInt32Array:
	var cand: PackedInt32Array = TestUtil.full_candidates()
	for r: int in rows:
		for c in 9:
			if not (rows[r] as Array).has(c):
				cand[SudokuGrid.index(r, c)] &= ~SudokuGrid.bit(1)
	return cand


## True if digit 1 is gone from every `cols` cell outside the `keep` rows,
## and still in every other column of those rows.
func _fish_cleared(after: PackedInt32Array, cols: Array, keep: Array) -> bool:
	for r in 9:
		if keep.has(r):
			continue
		for c in 9:
			var has: bool = (after[SudokuGrid.index(r, c)] & SudokuGrid.bit(1)) != 0
			if has == cols.has(c):
				return false
	return true


func _test_swordfish(t: TestRunner) -> void:
	var cand: PackedInt32Array = _fish_candidates({0: [0, 3], 3: [3, 6], 6: [0, 6]})
	t.check("swordfish: no X-wing in the pattern", not _apply(cand, T.X_WING).progress)
	var res: LogicSolver.StepResult = _apply(cand, T.SWORDFISH)
	t.check("swordfish: 1 removed from columns 1, 4, 7 outside rows 1, 4, 7", res.progress
			and _fish_cleared(res.candidates, [0, 3, 6], [0, 3, 6])
			and (res.candidates[SudokuGrid.index(1, 1)] & SudokuGrid.bit(1)) != 0)


func _test_jellyfish(t: TestRunner) -> void:
	var cand: PackedInt32Array = _fish_candidates({0: [0, 2], 2: [2, 4], 4: [4, 6], 6: [6, 0]})
	t.check("jellyfish: no swordfish in the pattern", not _apply(cand, T.SWORDFISH).progress)
	var res: LogicSolver.StepResult = _apply(cand, T.JELLYFISH)
	t.check("jellyfish: 1 removed from four columns outside four rows", res.progress
			and _fish_cleared(res.candidates, [0, 2, 4, 6], [0, 2, 4, 6]))


## Full candidates with the given cells (index -> digits) set.
func _cells(set: Dictionary) -> PackedInt32Array:
	var cand: PackedInt32Array = TestUtil.full_candidates()
	for i: int in set:
		var m: int = 0
		for d: int in set[i]:
			m |= SudokuGrid.bit(d)
		cand[i] = m
	return cand


func _has(cand: PackedInt32Array, r: int, c: int, d: int) -> bool:
	return (cand[SudokuGrid.index(r, c)] & SudokuGrid.bit(d)) != 0


func _test_xy_wing(t: TestRunner) -> void:
	# Pivot r1c1 {1,2}; pincers r1c5 {1,3} and r5c1 {2,3}: 3 leaves r5c5.
	var cand: PackedInt32Array = _cells({SudokuGrid.index(0, 0): [1, 2], SudokuGrid.index(0, 4): [1, 3],
		SudokuGrid.index(4, 0): [2, 3]})
	var res: LogicSolver.StepResult = _apply(cand, T.XY_WING)
	var after: PackedInt32Array = res.candidates
	t.check("xy-wing: 3 removed where both pincers see", res.progress and not _has(after, 4, 4, 3)
			and _has(after, 4, 4, 1) and _has(after, 4, 5, 3) and _has(after, 0, 4, 3) and _has(after, 4, 0, 3))


func _test_xyz_wing(t: TestRunner) -> void:
	# Pivot r1c1 {1,2,3}; pincers r1c5 {1,3} and r2c2 {2,3}: 3 leaves r1c2 and
	# r1c3 (they see all three), nothing else.
	var cand: PackedInt32Array = _cells({SudokuGrid.index(0, 0): [1, 2, 3], SudokuGrid.index(0, 4): [1, 3],
		SudokuGrid.index(1, 1): [2, 3]})
	t.check("xyz-wing: not an XY-wing", not _apply(cand, T.XY_WING).progress)
	var res: LogicSolver.StepResult = _apply(cand, T.XYZ_WING)
	var after: PackedInt32Array = res.candidates
	t.check("xyz-wing: 3 removed where all three see", res.progress and not _has(after, 0, 1, 3)
			and not _has(after, 0, 2, 3) and _has(after, 0, 3, 3) and _has(after, 1, 0, 3) and _has(after, 0, 0, 3))


func _test_xy_chain(t: TestRunner) -> void:
	# r1c1 {1,2} - r1c5 {2,3} - r5c5 {3,4} - r5c9 {4,1}: 1 leaves r1c9 and r5c1.
	var cand: PackedInt32Array = _cells({SudokuGrid.index(0, 0): [1, 2], SudokuGrid.index(0, 4): [2, 3],
		SudokuGrid.index(4, 4): [3, 4], SudokuGrid.index(4, 8): [4, 1]})
	t.check("xy-chain: no wing in the pattern", not _apply(cand, T.XY_WING).progress
			and not _apply(cand, T.XYZ_WING).progress)
	var res: LogicSolver.StepResult = _apply(cand, T.XY_CHAIN)
	var after: PackedInt32Array = res.candidates
	t.check("xy-chain: 1 removed where both ends see", res.progress and not _has(after, 0, 8, 1)
			and not _has(after, 4, 0, 1) and _has(after, 0, 8, 2) and _has(after, 1, 8, 1) and _has(after, 0, 0, 1))


## Expert and Grandmaster dailies: every step sound, and they grade as asked.
func _test_advanced_soundness(t: TestRunner) -> void:
	var unsound: int = 0
	var wrong_grade: int = 0
	var used := PackedInt32Array()
	used.resize(LogicSolver.Technique.size())
	used.fill(0)
	for k in 6:
		for d: int in [Daily.Difficulty.EXPERT, Daily.Difficulty.GRANDMASTER]:
			var p: Puzzle = SudokuGenerator.generate(7000 + k, d)
			var tr: TestUtil.Trace = TestUtil.trace(p.givens, p.solution)
			if not tr.sound or not tr.matches_analyze:
				unsound += 1
			if LogicSolver.grade_puzzle(p.givens) != d or not p.exact:
				wrong_grade += 1
			for tech in used.size():
				used[tech] += tr.steps[tech]
	t.check("advanced: Expert / Grandmaster traces are sound and match analyze()", unsound == 0,
			"%d unsound" % unsound)
	t.check("advanced: generated puzzles grade as requested", wrong_grade == 0, "%d wrong" % wrong_grade)
	t.check("advanced: the new techniques get used", used[T.XY_WING] > 0 and used[T.XY_CHAIN] > 0, str(used))


func _test_no_false_progress(t: TestRunner) -> void:
	var cand: PackedInt32Array = TestUtil.full_candidates()
	var none: bool = true
	for technique in LogicSolver.Technique.size():
		if _apply(cand, technique).progress:
			none = false
	t.check("logic: no technique fires on an open grid", none)


func _test_technique_names(t: TestRunner) -> void:
	t.check("names: technique_name", LogicSolver.technique_name(T.X_WING) == "x_wing"
			and LogicSolver.technique_name(T.NAKED_SINGLE) == "naked_single")
	var ok: bool = true
	for k in LogicSolver.Technique.size():
		if LogicSolver.technique_index(LogicSolver.technique_name(k)) != k:
			ok = false
	t.check("names: technique_index round trip", ok and LogicSolver.technique_index("simple_coloring") == -1)


func _test_step_result(t: TestRunner) -> void:
	# Row 1: cells r1c1..r1c8 hold 1-8, r1c9 is left with no candidate.
	var values: PackedInt32Array = SudokuGrid.empty_grid()
	for c in 8:
		values[c] = c + 1
	values[SudokuGrid.index(4, 8)] = 9
	var cand: PackedInt32Array = SudokuGrid.candidate_masks(values)
	t.check("candidate_masks: dead cell has none, filled cells 0",
			cand[8] == 0 and cand[0] == 0 and cand[SudokuGrid.index(1, 0)] != 0)
	var res: LogicSolver.StepResult = LogicSolver.apply_technique(values, cand, T.HIDDEN_SINGLE)
	t.check("step result: contradiction reported", res.contradiction and not res.progress)
	var report: LogicSolver.Report = LogicSolver.analyze(values)
	t.check("analyze: dead cell is a contradiction", report.contradiction and not report.solved)


func _test_grade_rules(t: TestRunner) -> void:
	t.check("grade: unsolved is UNGRADED", LogicSolver.grade(_report(false, {}, 0), 30) == LogicSolver.UNGRADED)
	t.check("grade: singles only is Easy",
			LogicSolver.grade(_report(true, {T.NAKED_SINGLE: 40, T.HIDDEN_SINGLE: 5}, 0), 30) == Daily.Difficulty.EASY)
	t.check("grade: one locked candidates step is Medium",
			LogicSolver.grade(_report(true, {T.HIDDEN_SINGLE: 40, T.LOCKED_CANDIDATES: 1}, 1), 30) == Daily.Difficulty.MEDIUM)
	t.check("grade: 2 stalls at 29+ clues stay Medium",
			LogicSolver.grade(_report(true, {T.NAKED_PAIR: 5}, 2), 29) == Daily.Difficulty.MEDIUM)
	t.check("grade: 2 stalls at 28 clues is Hard",
			LogicSolver.grade(_report(true, {T.LOCKED_CANDIDATES: 2}, 2), 28) == Daily.Difficulty.HARD)
	t.check("grade: 5 non-single steps in 1 stall at 26 clues is Medium",
			LogicSolver.grade(_report(true, {T.LOCKED_CANDIDATES: 4, T.HIDDEN_PAIR: 1}, 1), 26) == Daily.Difficulty.MEDIUM)
	t.check("grade: a triple is Hard",
			LogicSolver.grade(_report(true, {T.NAKED_TRIPLE: 1}, 1), 27) == Daily.Difficulty.HARD)
	t.check("grade: an X-wing is Hard",
			LogicSolver.grade(_report(true, {T.X_WING: 1}, 1), 27) == Daily.Difficulty.HARD)
	t.check("grade: a swordfish or wing is Expert",
			LogicSolver.grade(_report(true, {T.SWORDFISH: 1}, 1), 26) == Daily.Difficulty.EXPERT
			and LogicSolver.grade(_report(true, {T.XY_WING: 2}, 2), 24) == Daily.Difficulty.EXPERT
			and LogicSolver.grade(_report(true, {T.XYZ_WING: 1}, 1), 27) == Daily.Difficulty.EXPERT)
	t.check("grade: a lone chain is Expert (too few advanced steps)",
			LogicSolver.grade(_report(true, {T.XY_CHAIN: 1, T.XY_WING: 1}, 2), 25) == Daily.Difficulty.EXPERT)
	t.check("grade: a chain with 3+ advanced steps is Grandmaster",
			LogicSolver.grade(_report(true, {T.XY_CHAIN: 2, T.XY_WING: 1}, 2), 25) == Daily.Difficulty.GRANDMASTER
			and LogicSolver.grade(_report(true, {T.JELLYFISH: 1, T.SWORDFISH: 2}, 2), 25) == Daily.Difficulty.GRANDMASTER)
	t.check("grade: wings alone never reach Grandmaster",
			LogicSolver.grade(_report(true, {T.XY_WING: 5, T.SWORDFISH: 3}, 4), 22) == Daily.Difficulty.EXPERT)
	var r: LogicSolver.Report = _report(true, {T.HIDDEN_PAIR: 2, T.NAKED_SINGLE: 3}, 1)
	var used: Dictionary[String, int] = r.used()
	t.check("report: used() names techniques", used.size() == 2 and used.get("naked_single", 0) == 3
			and used.get("hidden_pair", 0) == 2)
	t.check("report: hardest()", r.hardest() == T.HIDDEN_PAIR)


func _report(solved: bool, steps: Dictionary, stalls: int) -> LogicSolver.Report:
	var r := LogicSolver.Report.new()
	r.solved = solved
	r.stalls = stalls
	for k: int in steps:
		r.steps[k] = steps[k]
	return r


## Soundness over many states (see TestUtil.trace): no placed digit is ever
## wrong, no cell ever loses its true digit, and the independent one-step-at-
## a-time trace agrees with analyze() on steps, stalls and outcome. The
## generator sample (test_generator.gd) runs the same check on every daily
## puzzle it generates, including Hard ones with X-wings and triples.
func _test_soundness(t: TestRunner) -> void:
	var unsound: int = 0
	var disagree: int = 0
	var steps_by_technique := PackedInt32Array()
	steps_by_technique.resize(LogicSolver.Technique.size())
	steps_by_technique.fill(0)
	for k in SOUNDNESS_STATES:
		var p: Puzzle = SudokuGenerator.generate(5000 + k, Daily.Difficulty.HARD, 1)
		var tr: TestUtil.Trace = TestUtil.trace(p.givens, p.solution)
		if not tr.sound:
			unsound += 1
		if not tr.matches_analyze:
			disagree += 1
		for tech in steps_by_technique.size():
			steps_by_technique[tech] += tr.steps[tech]
	print("soundness: steps per technique over %d states %s" % [SOUNDNESS_STATES, str(steps_by_technique)])
	t.check("soundness: no wrong placement or lost true candidate over %d states" % SOUNDNESS_STATES,
			unsound == 0, "%d unsound" % unsound)
	t.check("soundness: independent trace matches analyze() (steps, stalls, result)", disagree == 0,
			"%d differ" % disagree)
	# Inkala: far beyond the technique set, so the trace stalls part-way; every
	# step taken before that must still be sound.
	var ink: TestUtil.Trace = TestUtil.trace(SudokuGrid.from_string(KNOWN[2][1]), SudokuGrid.from_string(KNOWN[2][2]))
	t.check("soundness: partial trace on inkala is sound and matches analyze()",
			ink.sound and ink.matches_analyze)
