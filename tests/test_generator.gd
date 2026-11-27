extends RefCounted
## Tests for scripts/generator.gd and scripts/puzzle.gd: determinism,
## uniqueness, clue ranges and grades over a sample of dates, fallback,
## cancellation, serialization, thread safety, and timing.

## Pure logic: runs on a worker thread (see run_tests.gd).
const RUN_ON_THREAD: bool = true

## First date of the sample; the sample covers consecutive days from here.
const SAMPLE_START: String = "2026-01-01"
## Generation slower than this fails the run. Deliberately loose (the target is
## < 2 s on desktop; measured times are printed) so a slow machine doesn't
## make the suite flaky.
const TIME_LIMIT_USEC: int = 5000000

## Pinned output for 2026-01-01: [givens, solution] per difficulty. If this
## fails, the generator (or seeding) changed and every daily puzzle with it;
## only update these deliberately (and bump Puzzle.GENERATOR_VERSION).
const GOLDEN_DATE: String = "2026-01-01"
const GOLDEN: Array = [
	["..4.2.75.153.7...49.........7.5.81.6.8.932.7.2457..9.3..2.5739.53.2.1...79...4...",
		"864123759153879264927465831379548126681932475245716983412657398538291647796384512"],
	["5.19.4..64.8.2.1.9..96......9.2.7.8...7..35.4..3.86...7..8..49.8..37.........2...",
		"521934876468725139379618245695247381287193564143586927752861493814379652936452718"],
	[".......3.2....5..87..9..4.1...2..84.8.5.1....4..5.61...6..5.9....4.3..8...1.6...7",
		"649871532213645798758923461136297845825314679497586123362758914574139286981462357"],
	[".7....39.65.7....4............3....7.9..8.5...6.1.743.8....69.1.....1....26..4...",
		"472618395659723184381945672514369827793482516268157439835276941947531268126894753"],
	["28....9.....3....5.9..4.....652.1..9..15....6..9.8....4....8162....7....6..4.3...",
		"283165947174329685596847213865231479721594836349786521437958162918672354652413798"],
]

## Generated puzzles shared by several tests: "date:difficulty" -> Puzzle.
var _cache: Dictionary[String, Puzzle] = {}


func run(t: TestRunner) -> void:
	_test_shuffle(t)
	_test_same_seed_same_puzzle(t)
	_test_golden(t)
	_test_dates_differ(t)
	_test_fallback(t)
	_test_invalid_difficulty(t)
	_test_cancel(t)
	_test_serialization(t)
	_test_thread_matches(t)
	_test_sample(t, t.sample_size)


## Daily puzzle, generated once per test run.
func _daily(date: String, d: int) -> Puzzle:
	var k: String = "%s:%d" % [date, d]
	if not _cache.has(k):
		_cache[k] = SudokuGenerator.generate_daily(date, d)
	return _cache[k]


func _test_shuffle(t: TestRunner) -> void:
	var a := PackedInt32Array([0, 1, 2, 3, 4, 5, 6, 7, 8, 9])
	var b: PackedInt32Array = a.duplicate()
	var rng_a := RandomNumberGenerator.new()
	rng_a.seed = 42
	var rng_b := RandomNumberGenerator.new()
	rng_b.seed = 42
	SudokuGenerator.shuffle(a, rng_a)
	SudokuGenerator.shuffle(b, rng_b)
	var sorted: PackedInt32Array = a.duplicate()
	sorted.sort()
	t.check("shuffle: same seed, same order", a == b)
	t.check("shuffle: is a permutation", sorted == PackedInt32Array([0, 1, 2, 3, 4, 5, 6, 7, 8, 9]))
	t.check("shuffle: actually reorders", a != sorted)


func _test_same_seed_same_puzzle(t: TestRunner) -> void:
	for d: int in Daily.DIFFICULTIES:
		var p1: Puzzle = _daily(GOLDEN_DATE, d)
		# Deliberately uncached: a fresh generation must match.
		var p2: Puzzle = SudokuGenerator.generate_daily(GOLDEN_DATE, d)
		t.check("determinism %s: same date gives identical puzzle" % Daily.key(d),
				p1.givens == p2.givens and p1.solution == p2.solution and p1.attempts == p2.attempts
				and p1.stalls == p2.stalls and p1.grade == p2.grade)
		t.check("determinism %s: seed and date recorded" % Daily.key(d),
				p1.seed_value == Daily.seed_for(GOLDEN_DATE, d) and p1.date == GOLDEN_DATE)


func _test_golden(t: TestRunner) -> void:
	for d: int in Daily.DIFFICULTIES:
		var p: Puzzle = _daily(GOLDEN_DATE, d)
		t.check("golden %s: %s puzzle unchanged" % [Daily.key(d), GOLDEN_DATE],
				SudokuGrid.to_text(p.givens) == GOLDEN[d][0] and SudokuGrid.to_text(p.solution) == GOLDEN[d][1],
				"%s %s" % [SudokuGrid.to_text(p.givens), SudokuGrid.to_text(p.solution)])


func _test_dates_differ(t: TestRunner) -> void:
	var next_day: String = Daily.add_days(GOLDEN_DATE, 1)
	for d: int in Daily.DIFFICULTIES:
		var a: Puzzle = _daily(GOLDEN_DATE, d)
		var b: Puzzle = _daily(next_day, d)
		t.check("dates differ %s: consecutive days give different puzzles" % Daily.key(d),
				a.givens != b.givens and a.solution != b.solution)
	var e: Puzzle = _daily(GOLDEN_DATE, Daily.Difficulty.EASY)
	var h: Puzzle = _daily(GOLDEN_DATE, Daily.Difficulty.HARD)
	t.check("dates differ: difficulties of one day differ", e.solution != h.solution)


## With the attempt limit forced to 1, misses take the fallback path: the
## result must still be unique, deterministic, honestly labelled, and never
## ungradable.
func _test_fallback(t: TestRunner) -> void:
	var fell_back: int = 0
	var ok: bool = true
	var detail: String = ""
	for k in 8:
		for d: int in [Daily.Difficulty.MEDIUM, Daily.Difficulty.HARD]:
			var s: int = 1000 + k
			var p: Puzzle = SudokuGenerator.generate(s, d, 1)
			var again: Puzzle = SudokuGenerator.generate(s, d, 1)
			if not p.exact:
				fell_back += 1
			var honest: bool = p.exact == (p.grade == d and p.clues >= Daily.clue_min(d)
					and p.clues <= Daily.clue_max(d))
			if p.attempts < 1 or not honest or p.clues != SudokuGrid.count_clues(p.givens) \
					or p.grade == LogicSolver.UNGRADED \
					or SudokuSolver.count_solutions(p.givens, 2) != 1 \
					or not TestUtil.givens_match(p.givens, p.solution) or p.givens != again.givens \
					or p.grade != LogicSolver.grade_puzzle(p.givens):
				ok = false
				detail = "seed %d diff %d grade %d attempts %d" % [s, d, p.grade, p.attempts]
	t.check("fallback: puzzles are unique, deterministic, honestly graded, never ungraded", ok, detail)
	t.check("fallback: path exercised (%d/16 fell back)" % fell_back, fell_back > 0)


func _test_invalid_difficulty(t: TestRunner) -> void:
	# Each call reports the bad input with push_error; silenced here.
	var results: Array = t.quietly(func() -> Array:
		return [SudokuGenerator.generate(1, 5), SudokuGenerator.generate(1, -1),
				SudokuGenerator.generate_daily("2026-01-01", 7)])
	t.check("invalid difficulty: generate and generate_daily return null",
			results[0] == null and results[1] == null and results[2] == null)


func _test_cancel(t: TestRunner) -> void:
	var token := SudokuGenerator.CancelToken.new()
	t.check("cancel: token starts clear", not token.is_cancelled())
	token.cancel()
	t.check("cancel: cancelled token stops generation",
			SudokuGenerator.generate(123, Daily.Difficulty.HARD, SudokuGenerator.MAX_ATTEMPTS, token) == null)
	# Cancel from another thread while generating: the result is null or a
	# complete puzzle, never a partial one.
	var token2 := SudokuGenerator.CancelToken.new()
	var worker := Thread.new()
	worker.start(func() -> Puzzle:
		return SudokuGenerator.generate_daily("2026-03-03", Daily.Difficulty.MEDIUM, token2))
	token2.cancel()
	var result: Puzzle = worker.wait_to_finish()
	t.check("cancel: cross-thread cancel yields null or a whole puzzle",
			result == null or SudokuSolver.count_solutions(result.givens, 2) == 1)


func _test_serialization(t: TestRunner) -> void:
	var p: Puzzle = _daily(GOLDEN_DATE, Daily.Difficulty.HARD)
	var d: Dictionary = p.to_dict()
	t.check("serialize: dict uses text grids and difficulty key",
			d["givens"] == SudokuGrid.to_text(p.givens) and d["difficulty"] == "hard"
			and d["generator_version"] == Puzzle.GENERATOR_VERSION)
	# Through real JSON, as the save file will do (ints come back as floats).
	var parsed: Variant = JSON.parse_string(JSON.stringify(d))
	var back: Puzzle = Puzzle.from_dict(parsed) if parsed is Dictionary else null
	t.check("serialize: JSON round trip restores every field", back != null
			and back.givens == p.givens and back.solution == p.solution and back.date == p.date
			and back.seed_value == p.seed_value and back.difficulty == p.difficulty
			and back.clues == p.clues and back.grade == p.grade and back.stalls == p.stalls
			and back.attempts == p.attempts and back.exact == p.exact
			and back.techniques == p.techniques and back.generator_version == p.generator_version)
	var corrupt: Array[Dictionary] = []
	var c1: Dictionary = d.duplicate(true)
	c1.erase("solution")
	corrupt.append(c1)
	var c2: Dictionary = d.duplicate(true)
	c2["givens"] = "123"
	corrupt.append(c2)
	var c3: Dictionary = d.duplicate(true)
	c3["difficulty"] = "extreme"
	corrupt.append(c3)
	var c4: Dictionary = d.duplicate(true)  # a given that contradicts the solution
	var g: String = c4["givens"]
	var first: int = 0
	while g[first] == ".":
		first += 1
	var wrong: int = (g[first].to_int() % 9) + 1
	c4["givens"] = g.substr(0, first) + str(wrong) + g.substr(first + 1)
	corrupt.append(c4)
	var c5: Dictionary = d.duplicate(true)
	c5["grade"] = "hard"
	corrupt.append(c5)
	var c6: Dictionary = d.duplicate(true)
	c6["techniques"] = {"guessing": 3}
	corrupt.append(c6)
	var c7: Dictionary = d.duplicate(true)
	c7["date"] = "2026-02-30"
	corrupt.append(c7)
	var c8: Dictionary = d.duplicate(true)
	var bad_solution: String = c8["solution"]
	c8["solution"] = bad_solution.substr(1) + bad_solution[0]  # not a valid grid
	corrupt.append(c8)
	var rejected: int = 0
	for c in corrupt:
		if Puzzle.from_dict(c) == null:
			rejected += 1
	var gm: Puzzle = _daily(GOLDEN_DATE, Daily.Difficulty.GRANDMASTER)
	var gm_parsed: Variant = JSON.parse_string(JSON.stringify(gm.to_dict()))
	var gm_back: Puzzle = Puzzle.from_dict(gm_parsed) if gm_parsed is Dictionary else null
	t.check("serialize: a Grandmaster puzzle round trips", gm_back != null
			and gm_back.difficulty == Daily.Difficulty.GRANDMASTER and gm_back.grade == Daily.Difficulty.GRANDMASTER
			and gm_back.techniques == gm.techniques)
	t.check("serialize: corrupt data rejected (%d/%d)" % [rejected, corrupt.size()], rejected == corrupt.size())
	t.check("serialize: empty dict rejected", Puzzle.from_dict({}) == null)


## Generation on several threads at once (as the game does) matches
## generation on this thread.
func _test_thread_matches(t: TestRunner) -> void:
	var date: String = "2026-02-14"
	var threads: Array[Thread] = []
	for d: int in Daily.DIFFICULTIES:
		var th := Thread.new()
		th.start(func() -> Puzzle: return SudokuGenerator.generate_daily(date, d))
		threads.append(th)
	var ok: bool = true
	for d: int in Daily.DIFFICULTIES:
		var from_thread: Puzzle = threads[d].wait_to_finish()
		var here: Puzzle = _daily(date, d)
		if from_thread == null or from_thread.givens != here.givens \
				or from_thread.solution != here.solution:
			ok = false
	t.check("thread: 3 concurrent generations match", ok)


## For `days` consecutive dates x 3 difficulties: every puzzle hits its clue
## range and grade (re-graded independently here), has a unique solution equal
## to the generator's, and the logic solver alone reaches that solution.
## Prints timing, clue and stall distributions.
func _test_sample(t: TestRunner, days: int) -> void:
	print("generator sample: %d dates x %d difficulties from %s" % [days, Daily.DIFFICULTIES.size(), SAMPLE_START])
	var all_trace_steps := PackedInt32Array()
	all_trace_steps.resize(LogicSolver.Technique.size())
	all_trace_steps.fill(0)
	for d: int in Daily.DIFFICULTIES:
		var total_us: int = 0
		var max_us: int = 0
		var in_range: int = 0
		var graded: int = 0
		var unique: int = 0
		var logic_ok: int = 0
		var exact: int = 0
		var attempts_total: int = 0
		var attempts_max: int = 0
		var clue_hist: Dictionary[int, int] = {}
		var stall_hist: Dictionary[int, int] = {}
		var tech_hist: Dictionary[String, int] = {}
		var misses := PackedStringArray()
		var sound: int = 0
		var trace_steps := PackedInt32Array()
		trace_steps.resize(LogicSolver.Technique.size())
		trace_steps.fill(0)
		for k in days:
			var date: String = Daily.add_days(SAMPLE_START, k)
			var start: int = Time.get_ticks_usec()
			var p: Puzzle = SudokuGenerator.generate_daily(date, d)
			var took: int = Time.get_ticks_usec() - start
			total_us += took
			max_us = maxi(max_us, took)
			attempts_total += p.attempts
			attempts_max = maxi(attempts_max, p.attempts)
			var report: LogicSolver.Report = LogicSolver.analyze(p.givens)
			var clues: int = SudokuGrid.count_clues(p.givens)
			var regrade: int = LogicSolver.grade(report, clues)
			clue_hist[clues] = clue_hist.get(clues, 0) + 1
			stall_hist[report.stalls] = stall_hist.get(report.stalls, 0) + 1
			for name: String in report.used():
				tech_hist[name] = tech_hist.get(name, 0) + 1
			var clues_ok: bool = clues >= Daily.clue_min(d) and clues <= Daily.clue_max(d) and p.clues == clues
			if clues_ok:
				in_range += 1
			if regrade == d and p.grade == d and p.stalls == report.stalls:
				graded += 1
			if p.exact:
				exact += 1
			var is_unique: bool = SudokuGrid.is_solved(p.solution) and TestUtil.givens_match(p.givens, p.solution) \
					and SudokuSolver.count_solutions(p.givens, 2) == 1 \
					and SudokuSolver.solve(p.givens) == p.solution
			if is_unique:
				unique += 1
			if report.solved and report.grid == p.solution:
				logic_ok += 1
			var tr: TestUtil.Trace = TestUtil.trace(p.givens, p.solution)
			if tr.sound and tr.matches_analyze:
				sound += 1
			for tech in trace_steps.size():
				trace_steps[tech] += tr.steps[tech]
			if not (clues_ok and regrade == d and p.exact and is_unique):
				misses.append("%s(clues %d, grade %d, attempts %d)" % [date, clues, regrade, p.attempts])
		var key: String = Daily.key(d)
		print("  %s: avg %s, max %s, attempts avg %.1f max %d" % [key, TestUtil.ms(int(total_us / float(days))),
				TestUtil.ms(max_us), attempts_total / float(days), attempts_max])
		print("  %s: clues %s" % [key, _hist_text(clue_hist)])
		print("  %s: stalls %s" % [key, _hist_text(stall_hist)])
		print("  %s: puzzles using each technique %s" % [key, str(tech_hist)])
		if not misses.is_empty():
			print("  %s: misses %s" % [key, ", ".join(misses)])
		t.check("sample %s: all %d in clue range" % [key, days], in_range == days, "%d/%d" % [in_range, days])
		t.check("sample %s: all %d re-grade as %s" % [key, days, key], graded == days, "%d/%d" % [graded, days])
		t.check("sample %s: all exact (no fallback)" % key, exact == days, "%d/%d" % [exact, days])
		t.check("sample %s: all unique, solution matches generator" % key, unique == days,
				"%d/%d" % [unique, days])
		t.check("sample %s: logic solver alone reaches the solution" % key, logic_ok == days,
				"%d/%d" % [logic_ok, days])
		t.check("sample %s: step-by-step trace sound and matches analyze()" % key, sound == days,
				"%d/%d" % [sound, days])
		for tech in trace_steps.size():
			all_trace_steps[tech] += trace_steps[tech]
		t.check("sample %s: max generation time %s under the %s limit" % [key, TestUtil.ms(max_us),
				TestUtil.ms(TIME_LIMIT_USEC)], max_us < TIME_LIMIT_USEC)
	print("  trace steps per technique (all difficulties) %s" % str(all_trace_steps))
	# The 30-day gate sample is known to need every technique except the
	# jellyfish (real puzzles almost never need one; its unit test in
	# test_solver covers it); a shorter run may legitimately miss the rare
	# ones (X-wing, hidden triple).
	if days >= 30:
		var unused: int = 0
		for k in all_trace_steps.size():
			if all_trace_steps[k] == 0 and k != LogicSolver.Technique.JELLYFISH:
				unused += 1
		t.check("sample: every technique exercised on real puzzles", unused == 0, str(all_trace_steps))


func _hist_text(hist: Dictionary) -> String:
	var keys: Array = hist.keys()
	keys.sort()
	var parts := PackedStringArray()
	for k: int in keys:
		parts.append("%d:%d" % [k, hist[k]])
	return " ".join(parts)
