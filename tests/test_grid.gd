extends RefCounted
## Unit tests for scripts/sudoku_grid.gd and scripts/daily.gd.

## Pure logic: runs on a worker thread (see run_tests.gd).
const RUN_ON_THREAD: bool = true


const SOLVED: String = "534678912672195348198342567859761423426853791713924856961537284287419635345286179"
const PUZZLE: String = "53..7....6..195....98....6.8...6...34..8.3..17...2...6.6....28....419..5....8..79"


func run(t: TestRunner) -> void:
	_test_tables(t)
	_test_index_helpers(t)
	_test_bits(t)
	_test_parse_and_format(t)
	_test_candidates(t)
	_test_consistency(t)
	_test_date_string(t)
	_test_fnv1a(t)
	_test_seed_for(t)
	_test_difficulty_params(t)


## The generated constant tables must match their definitions.
func _test_tables(t: TestRunner) -> void:
	var ok_rc: bool = true
	for i in 81:
		var r: int = int(floor(i / 9.0))
		var c: int = i % 9
		var b: int = int(floor(r / 3.0)) * 3 + int(floor(c / 3.0))
		if SudokuGrid.ROW[i] != r or SudokuGrid.COL[i] != c or SudokuGrid.BOX[i] != b:
			ok_rc = false
	t.check("grid: ROW/COL/BOX tables", ok_rc)

	var ok_pop: bool = SudokuGrid.POPCOUNT.size() == 512
	for m in 512:
		var n: int = 0
		for k in 9:
			if (m >> k) & 1:
				n += 1
		if SudokuGrid.POPCOUNT[m] != n:
			ok_pop = false
	t.check("grid: POPCOUNT table", ok_pop)

	var ok_units: bool = SudokuGrid.UNIT_CELLS.size() == 243
	for u in 27:
		var cells: PackedInt32Array = SudokuGrid.unit_cells(u)
		var seen: Dictionary = {}
		for i in cells:
			seen[i] = true
			if u < 9 and SudokuGrid.ROW[i] != u:
				ok_units = false
			elif u >= 9 and u < 18 and SudokuGrid.COL[i] != u - 9:
				ok_units = false
			elif u >= 18 and SudokuGrid.BOX[i] != u - 18:
				ok_units = false
		if seen.size() != 9:
			ok_units = false
	t.check("grid: UNIT_CELLS table", ok_units)

	var ok_peers: bool = SudokuGrid.PEERS.size() == 1620
	for i in 81:
		var peers: PackedInt32Array = SudokuGrid.peers_of(i)
		var expected: int = 0
		for j in 81:
			if j != i and (SudokuGrid.ROW[i] == SudokuGrid.ROW[j] or SudokuGrid.COL[i] == SudokuGrid.COL[j] or SudokuGrid.BOX[i] == SudokuGrid.BOX[j]):
				expected += 1
				if not peers.has(j):
					ok_peers = false
		if peers.size() != 20 or expected != 20 or peers.has(i):
			ok_peers = false
	t.check("grid: PEERS table", ok_peers)


func _test_index_helpers(t: TestRunner) -> void:
	t.check("grid: index(4, 7) == 43", SudokuGrid.index(4, 7) == 43)
	t.check("grid: row/col/box of 43", SudokuGrid.row_of(43) == 4 and SudokuGrid.col_of(43) == 7 and SudokuGrid.box_of(43) == 5)
	t.check("grid: box of 80 is 8", SudokuGrid.box_of(80) == 8)


func _test_bits(t: TestRunner) -> void:
	var ok: bool = true
	for d in range(1, 10):
		if SudokuGrid.digit_of_bit(SudokuGrid.bit(d)) != d:
			ok = false
	t.check("grid: bit/digit_of_bit round trip", ok)
	t.check("grid: digit_of_bit rejects non-single bits", SudokuGrid.digit_of_bit(0) == 0
			and SudokuGrid.digit_of_bit(3) == 0 and SudokuGrid.digit_of_bit(512) == 0
			and SudokuGrid.digit_of_bit(-1) == 0)
	t.check("grid: is_peer", SudokuGrid.is_peer(0, 8) and SudokuGrid.is_peer(0, 72)
			and SudokuGrid.is_peer(0, 20) and not SudokuGrid.is_peer(0, 21) and not SudokuGrid.is_peer(5, 5))
	t.check("grid: popcount", SudokuGrid.popcount(0) == 0 and SudokuGrid.popcount(SudokuGrid.ALL_DIGITS) == 9 and SudokuGrid.popcount(0b101) == 2)
	t.check("grid: mask_digits", SudokuGrid.mask_digits(0b100000101) == PackedInt32Array([1, 3, 9]))


func _test_parse_and_format(t: TestRunner) -> void:
	var g: PackedInt32Array = SudokuGrid.from_string(PUZZLE)
	t.check("grid: parse 81 cells", g.size() == 81)
	t.check("grid: parse values", g[0] == 5 and g[1] == 3 and g[2] == 0 and g[80] == 9)
	t.check("grid: to_text round trip", SudokuGrid.to_text(g) == PUZZLE)
	t.check("grid: '0' means empty", SudokuGrid.from_string(PUZZLE.replace(".", "0")) == g)
	t.check("grid: wrong length rejected", SudokuGrid.from_string("123").is_empty())
	t.check("grid: bad character rejected", SudokuGrid.from_string(PUZZLE.substr(0, 80) + "x").is_empty())
	t.check("grid: count_clues", SudokuGrid.count_clues(g) == 30)


func _test_candidates(t: TestRunner) -> void:
	var g: PackedInt32Array = SudokuGrid.from_string(PUZZLE)
	# r1c3 (index 2): row has 5,3,7; column has 8; box has 5,3,6,9,8.
	t.check("grid: candidates of r1c3", SudokuGrid.candidates(g, 2) == (SudokuGrid.bit(1) | SudokuGrid.bit(2) | SudokuGrid.bit(4)))
	t.check("grid: filled cell has no candidates", SudokuGrid.candidates(g, 0) == 0)
	t.check("grid: can_place rejects row clash", not SudokuGrid.can_place(g, 2, 5))
	t.check("grid: can_place accepts candidate", SudokuGrid.can_place(g, 2, 4))


func _test_consistency(t: TestRunner) -> void:
	var solved: PackedInt32Array = SudokuGrid.from_string(SOLVED)
	t.check("grid: known solution is solved", SudokuGrid.is_solved(solved))
	t.check("grid: puzzle is consistent, not solved",
			SudokuGrid.is_consistent(SudokuGrid.from_string(PUZZLE)) and not SudokuGrid.is_solved(SudokuGrid.from_string(PUZZLE)))
	var bad: PackedInt32Array = SudokuGrid.from_string(PUZZLE)
	bad[2] = 5  # row 1 already has a 5
	t.check("grid: duplicate in row is inconsistent", not SudokuGrid.is_consistent(bad))
	var bad_col: PackedInt32Array = SudokuGrid.empty_grid()
	bad_col[0] = 7
	bad_col[72] = 7
	t.check("grid: duplicate in column is inconsistent", not SudokuGrid.is_consistent(bad_col))
	var bad_box: PackedInt32Array = SudokuGrid.empty_grid()
	bad_box[0] = 4
	bad_box[20] = 4
	t.check("grid: duplicate in box is inconsistent", not SudokuGrid.is_consistent(bad_box))
	var out_of_range: PackedInt32Array = SudokuGrid.empty_grid()
	out_of_range[5] = 10
	t.check("grid: value 10 is inconsistent", not SudokuGrid.is_consistent(out_of_range))
	t.check("grid: wrong size is inconsistent", not SudokuGrid.is_consistent(PackedInt32Array([1, 2, 3])))


func _test_date_string(t: TestRunner) -> void:
	t.check("daily: date_string pads", Daily.date_string({"year": 2026, "month": 3, "day": 7}) == "2026-03-07")
	var today: String = Daily.today_string()
	t.check("daily: today_string is a valid date", Daily.is_valid_date_string(today), today)
	t.check("daily: today_string override",
			Daily.today_string({"year": 2027, "month": 12, "day": 31}) == "2027-12-31")
	t.check("daily: valid date strings", Daily.is_valid_date_string("2026-11-23")
			and Daily.is_valid_date_string("2024-02-29") and Daily.is_valid_date_string("2000-02-29"))
	var invalid: Array[String] = ["2026-02-29", "1900-02-29", "2026-13-01", "2026-00-10", "2026-04-31",
			"2026-1-01", "2026/01/01", "26-01-01", "", "2026-01-0x", "2026-01-001"]
	var all_rejected: bool = true
	for s in invalid:
		if Daily.is_valid_date_string(s):
			all_rejected = false
	t.check("daily: invalid date strings rejected", all_rejected)
	t.check("daily: add_days", Daily.add_days("2026-11-23", 1) == "2026-11-24"
			and Daily.add_days("2026-12-31", 1) == "2027-01-01"
			and Daily.add_days("2024-03-01", -1) == "2024-02-29"
			and Daily.add_days("2026-11-23", 0) == "2026-11-23"
			and Daily.add_days("2026-11-23", -365) == "2025-11-23")
	t.check("daily: add_days of invalid date is empty", Daily.add_days("2026-02-30", 1) == "")
	_test_date_styles(t)


## Day-first and US month-first text, and the style chosen per locale.
func _test_date_styles(t: TestRunner) -> void:
	var saved: Daily.DateStyle = Daily.date_style
	Daily.date_style = Daily.DateStyle.DAY_FIRST
	t.check("dates: day first", Daily.long_date("2026-11-23") == "Monday 23 November 2026"
			and Daily.medium_date("2026-11-23") == "23 Nov 2026" and Daily.short_date("2026-11-22") == "Sun 22 Nov",
			"%s | %s | %s" % [Daily.long_date("2026-11-23"), Daily.medium_date("2026-11-23"), Daily.short_date("2026-11-22")])
	Daily.date_style = Daily.DateStyle.MONTH_FIRST
	t.check("dates: US month first", Daily.long_date("2026-11-23") == "Monday, November 23, 2026"
			and Daily.medium_date("2026-11-23") == "Nov 23, 2026" and Daily.short_date("2026-11-22") == "Sun, Nov 22",
			"%s | %s | %s" % [Daily.long_date("2026-11-23"), Daily.medium_date("2026-11-23"), Daily.short_date("2026-11-22")])
	t.check("dates: invalid text passes through", Daily.long_date("x") == "x" and Daily.medium_date("") == ""
			and Daily.short_date("2026-02-30") == "2026-02-30")
	Daily.date_style = saved
	var us: Daily.DateStyle = Daily.DateStyle.MONTH_FIRST
	var eu: Daily.DateStyle = Daily.DateStyle.DAY_FIRST
	var cases: Dictionary = {"en_US": us, "es-US": us, "en_US.UTF-8": us, "en_PH": us, "zh_Hans_US": us,
			"en_GB": eu, "en_AU": eu, "de_DE": eu, "fr": eu, "en": eu, "": eu, "US": eu}
	var wrong: Array[String] = []
	for locale: String in cases:
		if Daily.style_for_locale(locale) != cases[locale]:
			wrong.append(locale)
	t.check("dates: locale picks the style", wrong.is_empty(), ", ".join(wrong))
	# iOS: the region plugin's region wins over the preferred language.
	var region_cases: Array = [["US", "en_GB", us], ["US", "en", us], ["us", "fr_FR", us], [" PR ", "es", us],
			["GB", "en_US", eu], ["CA", "en_US", eu], ["", "en_US", us], ["", "en_GB", eu], ["  ", "en", eu]]
	var region_wrong: Array[String] = []
	for c: Array in region_cases:
		if Daily.style_for(c[0], c[1]) != c[2]:
			region_wrong.append("%s/%s" % [c[0], c[1]])
	t.check("dates: device region overrides the locale", region_wrong.is_empty(), ", ".join(region_wrong))


func _test_fnv1a(t: TestRunner) -> void:
	# Published FNV-1a 32-bit test vectors.
	t.check("daily: fnv1a32('') ", Daily.fnv1a32("".to_utf8_buffer()) == 0x811C9DC5)
	t.check("daily: fnv1a32('a')", Daily.fnv1a32("a".to_utf8_buffer()) == 0xE40C292C)
	t.check("daily: fnv1a32('foobar')", Daily.fnv1a32("foobar".to_utf8_buffer()) == 0xBF9CF968)


func _test_seed_for(t: TestRunner) -> void:
	t.check("daily: seed_key format", Daily.seed_key("2026-11-23", Daily.Difficulty.MEDIUM) == "2026-11-23:medium")
	var s: int = Daily.seed_for("2026-11-23", Daily.Difficulty.EASY)
	t.check("daily: seed is fnv1a of the key",
			s == Daily.fnv1a32("2026-11-23:easy".to_utf8_buffer()))
	t.check("daily: seed is 32-bit non-negative", s >= 0 and s <= 0xFFFFFFFF)
	# Pinned literals: if these change, every daily puzzle changes.
	t.check("daily: pinned seeds for 2026-01-01",
			Daily.seed_for("2026-01-01", Daily.Difficulty.EASY) == 1691484029
			and Daily.seed_for("2026-01-01", Daily.Difficulty.MEDIUM) == 3710870820
			and Daily.seed_for("2026-01-01", Daily.Difficulty.HARD) == 308775534)
	t.check("daily: seed differs by difficulty",
			s != Daily.seed_for("2026-11-23", Daily.Difficulty.HARD))
	t.check("daily: seed differs by date", s != Daily.seed_for("2026-11-24", Daily.Difficulty.EASY))


func _test_difficulty_params(t: TestRunner) -> void:
	t.check("daily: clue ranges per PLAN.md",
			Daily.clue_min(Daily.Difficulty.EASY) == 36 and Daily.clue_max(Daily.Difficulty.EASY) == 40
			and Daily.clue_min(Daily.Difficulty.MEDIUM) == 29 and Daily.clue_max(Daily.Difficulty.MEDIUM) == 34
			and Daily.clue_min(Daily.Difficulty.HARD) == 25 and Daily.clue_max(Daily.Difficulty.HARD) == 28
			and Daily.clue_min(Daily.Difficulty.EXPERT) == 22 and Daily.clue_max(Daily.Difficulty.EXPERT) == 28
			and Daily.clue_min(Daily.Difficulty.GRANDMASTER) == 21 and Daily.clue_max(Daily.Difficulty.GRANDMASTER) == 27)
	t.check("daily: new difficulty keys and names", Daily.key(Daily.Difficulty.EXPERT) == "expert"
			and Daily.key(Daily.Difficulty.GRANDMASTER) == "grandmaster"
			and Daily.display_name(Daily.Difficulty.GRANDMASTER) == "Grandmaster" and Daily.DIFFICULTIES.size() == 5)
	t.check("daily: names", Daily.display_name(Daily.Difficulty.HARD) == "Hard" and Daily.key(Daily.Difficulty.EASY) == "easy")
	t.check("daily: valid difficulty", Daily.is_valid_difficulty(4) and not Daily.is_valid_difficulty(5)
			and not Daily.is_valid_difficulty(-1))
