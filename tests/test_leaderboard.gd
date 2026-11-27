extends RefCounted
## Stage 4: the Leaderboard model (ordering, ties, top-N, per-date and
## all-time queries, ranks, duplicates, persistence, bad files). Files live
## under user://test_tmp and are removed at the end.

const U := preload("res://tests/test_util.gd")

var dir: String = ""


func run(t: TestRunner) -> void:
	dir = U.temp_dir("leaderboard")
	_test_order(t)
	_test_queries(t)
	_test_streaks(t)
	_test_from_game(t)
	_test_persistence(t)
	_test_bad_files(t)
	var left: PackedStringArray = U.remove_tree(dir)
	t.check("board: temp directory removed", left.is_empty(), ", ".join(left))


func _entry(player: String, date: String, difficulty: int, score: int, mistakes: int = 0,
		finished: int = 1000, hints: int = 0) -> Leaderboard.Entry:
	var e := Leaderboard.Entry.new()
	e.name = player
	e.date = date
	e.difficulty = difficulty
	e.score_s = score
	e.mistakes = mistakes
	e.hints = hints
	e.elapsed_s = score - mistakes * 30 - hints * 60
	e.finished_at = finished
	return e


func _names(list: Array[Leaderboard.Entry]) -> Array[String]:
	var out: Array[String] = []
	for e in list:
		out.append(e.name)
	return out


func _test_order(t: TestRunner) -> void:
	var b := Leaderboard.new(dir.path_join("order.json"))
	b.add(_entry("slow", "2026-11-01", 1, 400, 0, 1))
	b.add(_entry("fast", "2026-11-02", 1, 100, 0, 2))
	b.add(_entry("tie_more_mistakes", "2026-11-03", 1, 200, 2, 3))
	b.add(_entry("tie_fewer_mistakes", "2026-11-04", 1, 200, 1, 4))
	b.add(_entry("tie_later", "2026-11-05", 1, 300, 0, 50))
	b.add(_entry("tie_earlier", "2026-11-06", 1, 300, 0, 40))
	t.check("board: sorted by score; ties by fewer mistakes, then earlier finish",
		_names(b.top(1)) == ["fast", "tie_fewer_mistakes", "tie_more_mistakes", "tie_earlier",
			"tie_later", "slow"], str(_names(b.top(1))))
	var a: Leaderboard.Entry = _entry("Bea", "2026-11-23", 0, 100, 0, 7)
	var c: Leaderboard.Entry = _entry("Al", "2026-11-23", 0, 100, 0, 7)
	t.check("board: a full tie falls back to the name (total order)", Leaderboard.ranks_before(c, a)
		and not Leaderboard.ranks_before(a, c))


func _test_queries(t: TestRunner) -> void:
	var b := Leaderboard.new(dir.path_join("queries.json"))
	for i in 12:
		b.add(_entry("m%02d" % i, Daily.add_days("2026-11-01", i), 1, 100 + i * 10, 0, 100 + i))
	b.add(_entry("easy", "2026-11-23", 0, 10, 0, 2))
	var all: Array[Leaderboard.Entry] = b.top(1)
	t.check("board: all-time top 10 of 12, across dates", all.size() == 10 and all[0].name == "m00"
		and all[9].name == "m09")
	t.check("board: all entries with n < 0", b.top(1, "", -1).size() == 12)
	var day: Array[Leaderboard.Entry] = b.top(1, "2026-11-03")
	t.check("board: per-date shows that day only", _names(day) == ["m02"])
	t.check("board: other difficulty separate", _names(b.top(0)) == ["easy"])
	t.check("board: empty selection", b.top(2).is_empty() and b.top(1, "2026-01-01").is_empty())
	var eleventh: Leaderboard.Entry = b.find("2026-11-11", 1, 110)
	t.check("board: find by date, slot and finish", eleventh != null and eleventh.name == "m10"
		and b.find_daily("2026-11-11", 1) == eleventh and b.find("2026-11-11", 1, 111) == null)
	t.check("board: rank per day and all-time (outside the top 10 too)", b.rank_of(eleventh, false) == 1
		and b.rank_of(eleventh, true) == 11)
	t.check("board: rank of an unknown entry is 0", b.rank_of(_entry("x", "2026-11-23", 1, 1, 0, 999), false) == 0)
	var replay: Leaderboard.Entry = _entry("again", "2026-11-11", 1, 1, 0, 999999)
	t.check("board: one entry per daily, whatever the finish time (no replays)", b.add(replay) == eleventh
		and b.entries.size() == 13 and b.top(1)[0].name == "m00")


func _streak_of(b: Leaderboard, difficulty: int, today: String) -> String:
	var s: Leaderboard.Streak = b.streak(difficulty, today)
	return "%d/%d" % [s.current, s.best]


func _test_streaks(t: TestRunner) -> void:
	var b := Leaderboard.new(dir.path_join("streaks.json"))
	t.check("streak: an empty board has none", _streak_of(b, 0, "2026-11-23") == "0/0")
	# Easy: Nov 1-4 (4 in a row), a gap, then Nov 21-23 (3 ending today).
	for d: String in ["2026-11-01", "2026-11-02", "2026-11-03", "2026-11-04",
			"2026-11-21", "2026-11-22", "2026-11-23"]:
		b.add(_entry("me", d, 0, 100))
	t.check("streak: current run ends today, best is the longest", _streak_of(b, 0, "2026-11-23") == "3/4",
		_streak_of(b, 0, "2026-11-23"))
	t.check("streak: today not finished yet keeps yesterday's run", _streak_of(b, 0, "2026-11-24") == "3/4")
	t.check("streak: a missed day ends the current run", _streak_of(b, 0, "2026-11-25") == "0/4")
	t.check("streak: each difficulty has its own", _streak_of(b, 1, "2026-11-23") == "0/0")
	# Medium: across a month and a year boundary, one result per day.
	for d: String in ["2026-12-30", "2026-12-31", "2027-01-01", "2027-01-02"]:
		b.add(_entry("me", d, 1, 100))
	t.check("streak: runs continue across month and year ends", _streak_of(b, 1, "2027-01-02") == "4/4")
	# Hard: one day only, and a result dated after "today" (clock moved back).
	b.add(_entry("me", "2026-11-23", 2, 100))
	b.add(_entry("me", "2026-11-25", 2, 100))
	t.check("streak: a single day is a run of 1", _streak_of(b, 2, "2026-11-23") == "1/1")
	b.add(_entry("me", "2026-11-24", 2, 100))
	t.check("streak: a future-dated result counts for best only", _streak_of(b, 2, "2026-11-23") == "1/3"
		and _streak_of(b, 2, "2026-11-25") == "3/3")
	var none := Leaderboard.Streak.new()
	var one := Leaderboard.Streak.new()
	one.current = 1
	one.best = 1
	var some := Leaderboard.Streak.new()
	some.current = 0
	some.best = 7
	t.check("streak: text", LeaderboardScreen.streak_text(none) == "Streak: none yet"
		and LeaderboardScreen.streak_text(one) == "Streak: 1 in a row  ·  Best: 1"
		and LeaderboardScreen.streak_text(some) == "No current streak  ·  Best: 7",
		LeaderboardScreen.streak_text(some))


func _test_from_game(t: TestRunner) -> void:
	var g: GameState = U.fixed_game()
	g.puzzle.date = "2026-11-23"
	g.click_cell(2)
	g.press_digit(U.wrong_digit(g, 2))
	g.hint()
	g.add_elapsed(123.9)
	var e: Leaderboard.Entry = Leaderboard.Entry.from_game(g, "  Ann Example Long  ", 77)
	t.check("board: entry from a game", e.date == "2026-11-23" and e.difficulty == Daily.Difficulty.MEDIUM
		and e.elapsed_s == 123 and e.mistakes == 1 and e.hints == 1 and e.score_s == 123 + 30 + 60
		and e.finished_at == 77 and e.name == "Ann Example")


func _test_persistence(t: TestRunner) -> void:
	var path: String = dir.path_join("persist.json")
	var b := Leaderboard.new(path)
	b.add(_entry("Ann", "2026-11-23", 2, 321, 1, 1764000000, 1))
	b.add(_entry("Bo", "2026-11-22", 0, 99, 0, 1763900000))
	t.check("board: save writes the file, no temp left", b.save_file() and FileAccess.file_exists(path)
		and not FileAccess.file_exists(path + ".tmp"))
	var again := Leaderboard.new(path)
	again.load_file()
	var e: Leaderboard.Entry = again.find("2026-11-23", 2, 1764000000)
	t.check("board: round trip", again.load_status == JsonFile.Status.OK and again.entries.size() == 2
		and e != null and e.name == "Ann" and e.score_s == 321 and e.mistakes == 1 and e.hints == 1
		and e.elapsed_s == 321 - 90)
	var missing := Leaderboard.new(dir.path_join("nothing.json"))
	missing.load_file()
	t.check("board: missing file -> empty", missing.load_status == JsonFile.Status.MISSING and missing.entries.is_empty())


func _test_bad_files(t: TestRunner) -> void:
	var path: String = dir.path_join("bad.json")
	U.write_text(path, "{\"version\": 1, \"entries\": [{\"name\"")
	var b := Leaderboard.new(path)
	t.quietly(b.load_file)
	t.check("board: corrupt -> empty, backed up", b.load_status == JsonFile.Status.CORRUPT and b.entries.is_empty()
		and FileAccess.file_exists(path + ".bad"))
	U.write_text(path, "{\"version\": 7, \"entries\": []}")
	t.quietly(b.load_file)
	t.check("board: wrong version -> empty, backed up", b.load_status == JsonFile.Status.WRONG_VERSION
		and U.read_text(path + ".bad") == "{\"version\": 7, \"entries\": []}")
	var good: Dictionary = _entry("Ok", "2026-11-23", 0, 100).to_dict()
	var entries: Array = [good]
	for change: Array in [["name", 5], ["date", "2026-02-30"], ["difficulty", "master"], ["score_s", -1],
			["mistakes", 1.5], ["finished_at", "x"]]:
		var bad: Dictionary = good.duplicate()
		bad[change[0]] = change[1]
		bad["finished_at"] = bad["finished_at"] if change[0] == "finished_at" else entries.size()
		entries.append(bad)
	entries.append("junk")
	var second: Dictionary = good.duplicate()
	second["finished_at"] = 999
	second["score_s"] = 1
	entries.append(second)  # a second result for the same daily
	var huge: Dictionary = good.duplicate()
	huge["date"] = "2026-11-24"
	huge["score_s"] = 1e300  # would wrap to a huge negative int and rank first
	entries.append(huge)
	U.write_text(path, JSON.stringify({"version": 1, "entries": entries, "other": true}))
	DirAccess.remove_absolute(path + ".bad")
	t.quietly(b.load_file)
	t.check("board: invalid, out-of-range and second-per-daily entries dropped, unknown keys ignored",
		b.load_status == JsonFile.Status.OK and b.entries.size() == 1 and b.entries[0].name == "Ok"
		and b.dropped_entries == 9, str(b.dropped_entries))
	t.check("board: a file with dropped entries is backed up first", FileAccess.file_exists(path + ".bad"))
	# An older version is migrated, not wiped.
	var old_path: String = dir.path_join("old.json")
	U.write_text(old_path, JSON.stringify({"version": 0, "rows": [good]}))
	var mig: JsonFile.Result = JsonFile.read(old_path, Leaderboard.VERSION,
		{0: func(d: Dictionary) -> Dictionary: return {"entries": d["rows"]}})
	t.check("board: an older file migrates through the hook", mig.status == JsonFile.Status.MIGRATED
		and mig.data["version"] == Leaderboard.VERSION and (mig.data["entries"] as Array).size() == 1
		and FileAccess.file_exists(old_path + ".v0.bak") and not FileAccess.file_exists(old_path + ".bad"))
