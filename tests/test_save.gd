extends RefCounted
## Stage 4: SaveStore, JsonFile and DailyStatus. Every file lives in a temp
## directory under user://test_tmp (removed at the end); the real
## user://save.json is never touched.

const U := preload("res://tests/test_util.gd")

var dir: String = ""


func run(t: TestRunner) -> void:
	dir = U.temp_dir("save")
	_test_round_trip(t)
	_test_missing(t)
	_test_corrupt(t)
	_test_wrong_version(t)
	_test_atomic(t)
	_test_invalid_records(t)
	_test_submitted(t)
	_test_prune(t)
	_test_clean_name(t)
	_test_status(t)
	_test_migration(t)
	var left: PackedStringArray = U.remove_tree(dir)
	t.check("save: temp directory removed", left.is_empty(), ", ".join(left))


func _path(file_name: String) -> String:
	return dir.path_join(file_name)


func _in_progress(date: String, difficulty: int) -> GameState:
	var g := GameState.new(U.daily_puzzle(date, difficulty))
	g.click_cell(2)
	g.press_digit(U.wrong_digit(g, 2))
	g.click_cell(3)
	g.press_digit(g.puzzle.solution[3])
	g.add_elapsed(42.25)
	return g


func _test_round_trip(t: TestRunner) -> void:
	var path: String = _path("round.json")
	var store := SaveStore.new(path)
	var g: GameState = _in_progress("2026-11-23", Daily.Difficulty.MEDIUM)
	store.put_game(g)
	t.check("save: write succeeds", store.save_file() and FileAccess.file_exists(path))
	var again := SaveStore.new(path)
	again.load_file()
	var back: GameState = again.get_game("2026-11-23", Daily.Difficulty.MEDIUM)
	t.check("save: round trip status OK", again.load_status == JsonFile.Status.OK)
	t.check("save: round trip keeps the game", back != null
		and JSON.stringify(back.to_dict()) == JSON.stringify(g.to_dict()))
	t.check("save: round trip keeps elapsed, mistakes and the puzzle", back != null
		and is_equal_approx(back.elapsed, 42.25) and back.mistakes == 1
		and back.puzzle.givens == g.puzzle.givens and back.puzzle.date == "2026-11-23")
	t.check("save: the player name is no longer written (Settings owns it)",
		not U.read_text(path).contains("settings") and again.legacy_player_name == "")
	t.check("save: other dailies absent", not again.has_game("2026-11-23", Daily.Difficulty.EASY)
		and again.get_game("2026-11-22", Daily.Difficulty.MEDIUM) == null)
	t.check("save: get_game returns a fresh snapshot", again.get_game("2026-11-23", 1)
		!= again.get_game("2026-11-23", 1))
	var text: String = U.read_text(path)
	t.check("save: file is version-tagged JSON", (JSON.parse_string(text) as Dictionary).get("version") == 1.0)


func _test_missing(t: TestRunner) -> void:
	var store := SaveStore.new(_path("none.json"))
	store.load_file()
	t.check("save: missing file -> MISSING, empty", store.load_status == JsonFile.Status.MISSING
		and store.dailies().is_empty() and store.legacy_player_name == "")
	t.check("save: missing file makes no backup", not FileAccess.file_exists(_path("none.json.bad")))


func _test_corrupt(t: TestRunner) -> void:
	var path: String = _path("corrupt.json")
	for bad: String in ["{\"version\": 1, \"games\": [", "not json at all", "[1, 2, 3]", ""]:
		U.write_text(path, bad)
		DirAccess.remove_absolute(path + ".bad")
		var store := SaveStore.new(path)
		t.quietly(store.load_file)
		var label: String = "save: corrupt %s" % JSON.stringify(bad.left(12))
		t.check(label + " -> CORRUPT, starts fresh", store.load_status == JsonFile.Status.CORRUPT
			and store.dailies().is_empty())
		t.check(label + " -> backup keeps the bad bytes", U.read_text(path + ".bad") == bad)
		store.put_game(_in_progress("2026-11-23", 0))
		store.save_file()
		var again := SaveStore.new(path)
		again.load_file()
		t.check(label + " -> the next save is good", again.load_status == JsonFile.Status.OK
			and again.has_game("2026-11-23", 0) and U.read_text(path + ".bad") == bad)
	# Binary garbage (invalid UTF-8) is handled the same way.
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(PackedByteArray([0xFF, 0xFE, 0x00, 0x81, 0x7B]))
	f.close()
	var store := SaveStore.new(path)
	t.quietly(store.load_file)
	t.check("save: binary garbage -> CORRUPT, never crashes", store.load_status == JsonFile.Status.CORRUPT
		and store.dailies().is_empty())


func _test_wrong_version(t: TestRunner) -> void:
	var path: String = _path("version.json")
	var good := SaveStore.new(path)
	good.put_game(_in_progress("2026-11-23", 2))
	good.save_file()
	var data: Dictionary = JSON.parse_string(U.read_text(path))
	for v: Variant in [2, 0, "1", null]:
		data["version"] = v
		var text: String = JSON.stringify(data)
		U.write_text(path, text)
		var store := SaveStore.new(path)
		t.quietly(store.load_file)
		t.check("save: version %s -> WRONG_VERSION, fresh, backed up" % JSON.stringify(v),
			store.load_status == JsonFile.Status.WRONG_VERSION and store.dailies().is_empty()
			and U.read_text(path + ".bad") == text)


func _test_atomic(t: TestRunner) -> void:
	var path: String = _path("atomic.json")
	var store := SaveStore.new(path)
	store.put_game(_in_progress("2026-11-23", 0))
	store.save_file()
	t.check("save: atomic write leaves no temp file", not FileAccess.file_exists(path + ".tmp"))
	# A stale temp from an interrupted write is replaced by the next write.
	U.write_text(path + ".tmp", "half writ")
	store.put_game(_in_progress("2026-11-24", 2))
	store.save_file()
	t.check("save: a stale temp is replaced and removed", not FileAccess.file_exists(path + ".tmp")
		and U.read_text(path).contains("2026-11-24"))
	# Interrupted between removing the old file and the rename: only the
	# finished temp file is left, and it is recovered.
	DirAccess.rename_absolute(path, path + ".tmp")
	var again := SaveStore.new(path)
	again.load_file()
	t.check("save: a finished temp file alone is recovered", again.load_status == JsonFile.Status.RECOVERED
		and again.has_game("2026-11-24", 2) and again.has_game("2026-11-23", 0))
	t.check("save: the recovered temp is promoted to the real file", FileAccess.file_exists(path)
		and not FileAccess.file_exists(path + ".tmp"))
	# write() also promotes a finished temp before writing its own.
	DirAccess.rename_absolute(path, path + ".tmp")
	t.check("save: write promotes a finished temp first", JsonFile.write(path, {"version": 1})
		and not FileAccess.file_exists(path + ".tmp") and U.read_text(path) == "{\"version\":1}")
	again.save_file()
	again.save_file()
	t.check("save: recovery then write leaves the real file only", FileAccess.file_exists(path)
		and not FileAccess.file_exists(path + ".tmp"))
	# A broken temp file alone is ignored (MISSING), never trusted.
	DirAccess.remove_absolute(path)
	U.write_text(path + ".tmp", "{\"version\": 1, \"ga")
	var broken := SaveStore.new(path)
	broken.load_file()
	t.check("save: a broken temp file alone is ignored", broken.load_status == JsonFile.Status.MISSING
		and broken.dailies().is_empty())
	DirAccess.remove_absolute(path + ".tmp")
	t.check("save: write creates missing directories", JsonFile.write(dir.path_join("a/b/c.json"), {"version": 1})
		and FileAccess.file_exists(dir.path_join("a/b/c.json")))


func _test_invalid_records(t: TestRunner) -> void:
	var path: String = _path("records.json")
	var good: Dictionary = _in_progress("2026-11-23", 1).to_dict()
	var other_day: Dictionary = _in_progress("2026-11-20", 1).to_dict()
	var broken: Dictionary = good.duplicate(true)
	broken["entries"] = "nonsense"
	var data: Dictionary = {
		"version": 1,
		"future_key": {"x": 1},
		"settings": {"player_name": "  Zed  ", "theme": "dark"},
		"games": [
			{"date": "2026-11-23", "difficulty": "medium", "game": good, "submitted": false, "finished_at": 0, "extra": 1},
			{"date": "2026-13-01", "difficulty": "medium", "game": good},
			{"date": "2026-11-23", "difficulty": "expert", "game": good},
			{"date": "2026-11-23", "difficulty": "easy", "game": good},
			{"date": "2026-11-21", "difficulty": "medium", "game": other_day},
			{"date": "2026-11-22", "difficulty": "medium", "game": broken},
			{"date": "2026-11-22", "difficulty": "hard", "game": "x"},
			"not a record",
			42,
		],
	}
	U.write_text(path, JSON.stringify(data))
	var store := SaveStore.new(path)
	t.quietly(store.load_file)
	t.check("save: unknown keys ignored, file still OK", store.load_status == JsonFile.Status.OK)
	t.check("save: only the valid record survives", store.dailies().size() == 1
		and store.has_game("2026-11-23", 1))
	t.check("save: a game filed under another date or slot is dropped", not store.has_game("2026-11-23", 0)
		and not store.has_game("2026-11-21", 1))
	t.check("save: a pre-Stage 5 settings name is read (cleaned) for the move to Settings",
		store.legacy_player_name == "Zed")
	var bad_games := SaveStore.new(path)
	U.write_text(path, JSON.stringify({"version": 1, "games": "nope", "settings": 3}))
	bad_games.load_file()
	t.check("save: mistyped sections are ignored", bad_games.load_status == JsonFile.Status.OK
		and bad_games.dailies().is_empty() and bad_games.legacy_player_name == "")


func _test_submitted(t: TestRunner) -> void:
	var path: String = _path("submitted.json")
	var store := SaveStore.new(path)
	var done: GameState = U.solved_daily("2026-11-23", 0)
	store.put_game(done)
	store.set_finished_at("2026-11-23", 0, 1764000000)
	store.set_submitted("2026-11-23", 0)
	store.put_game(done)  # a later snapshot keeps the flags
	t.check("save: submitted and finish time kept across put_game", store.is_submitted("2026-11-23", 0)
		and store.finished_at("2026-11-23", 0) == 1764000000)
	store.set_submitted("2026-11-24", 0)
	t.check("save: flags on a missing daily do nothing", not store.is_submitted("2026-11-24", 0)
		and store.dailies().size() == 1)
	store.save_file()
	var again := SaveStore.new(path)
	again.load_file()
	t.check("save: submitted and finish time persist", again.is_submitted("2026-11-23", 0)
		and again.finished_at("2026-11-23", 0) == 1764000000 and again.get_game("2026-11-23", 0).is_complete())
	# A submitted flag on an unfinished game is not believed.
	var data: Dictionary = JSON.parse_string(U.read_text(path))
	data["games"][0]["game"] = _in_progress("2026-11-23", 0).to_dict()
	data["games"][0]["finished_at"] = -5
	U.write_text(path, JSON.stringify(data))
	again.load_file()
	t.check("save: submitted ignored for an unfinished game, bad finish time -> 0",
		not again.is_submitted("2026-11-23", 0) and again.finished_at("2026-11-23", 0) == 0)
	# Mistyped flags never throw (a Variant == on mixed types would).
	data["games"][0]["game"] = done.to_dict()
	for odd: Variant in ["yes", 1, null, [true], {"a": 1}]:
		data["games"][0]["submitted"] = odd
		data["games"][0]["finished_at"] = 1e300 if typeof(odd) == TYPE_NIL else "soon"
		U.write_text(path, JSON.stringify(data))
		again.load_file()
		t.check("save: submitted = %s is read as false, the record kept" % JSON.stringify(odd),
			again.has_game("2026-11-23", 0) and not again.is_submitted("2026-11-23", 0)
			and again.finished_at("2026-11-23", 0) == 0 and again.dropped_records == 0)


func _test_prune(t: TestRunner) -> void:
	var store := SaveStore.new(_path("prune.json"))
	for date: String in ["2026-10-01", "2026-10-23", "2026-10-24", "2026-11-22", "2026-11-23"]:
		store.put_game(_in_progress(date, 0))
	store.put_game(U.solved_daily("2026-09-01", 2))
	var dropped: int = store.prune("2026-11-23")
	var kept: Array[String] = []
	for d: Array in store.dailies():
		kept.append(d[0])
	t.check("save: prune drops records over 30 days old, solved or not", dropped == 3
		and kept == ["2026-10-24", "2026-11-22", "2026-11-23"], str(kept))
	t.check("save: prune with a bad date does nothing", store.prune("garbage") == 0 and store.dailies().size() == 3)


func _test_clean_name(t: TestRunner) -> void:
	t.check("name: trimmed", SaveStore.clean_name("  Ann  ") == "Ann")
	t.check("name: empty -> Player", SaveStore.clean_name("") == "Player" and SaveStore.clean_name("   ") == "Player")
	t.check("name: at most 12 characters", SaveStore.clean_name("ABCDEFGHIJKLMNOP") == "ABCDEFGHIJKL")
	t.check("name: control characters removed", SaveStore.clean_name("A\tB\nC") == "ABC")
	t.check("name: custom fallback", SaveStore.clean_name("", "") == "")


func _test_status(t: TestRunner) -> void:
	var store := SaveStore.new(_path("status.json"))
	var board := Leaderboard.new(_path("status_board.json"))
	var today: String = "2026-11-23"
	var s: DailyStatus = DailyStatus.build(store, board, today, 0)
	t.check("status: not started", s.state == DailyStatus.State.NOT_STARTED and s.status_text() == "Not started"
		and s.state_text() == "Not started" and s.time_text() == "" and s.detail_text() == ""
		and s.action_text() == "Start")
	var g: GameState = _in_progress(today, 0)
	store.put_game(g)
	s = DailyStatus.build(store, board, today, 0)
	t.check("status: in progress shows the score time so far (with penalties)",
		s.state == DailyStatus.State.IN_PROGRESS and s.score_s == 42 + 30
		and s.status_text() == "In progress — 01:12" and s.state_text() == "In progress" and s.time_text() == "01:12"
		and s.detail_text() == "+0:30 penalties" and s.action_text() == "Resume", s.detail_text())
	var done: GameState = U.solved_daily(today, 1, 200.0)
	store.put_game(done)
	store.set_finished_at(today, 1, 1000)
	s = DailyStatus.build(store, board, today, 1)
	t.check("status: solved, not submitted", s.state == DailyStatus.State.SOLVED and not s.submitted
		and s.status_text() == "Solved — " + TimeFormat.format_time(done.score_seconds())
		and s.detail_text() == "Result not saved" and s.action_text() == "Save result")
	var faster: Leaderboard.Entry = Leaderboard.Entry.from_game(U.solved_daily("2026-11-20", 1, 50.0), "Bo", 5)
	board.add(faster)
	board.add(Leaderboard.Entry.from_game(done, "Ann", 1000))
	store.set_submitted(today, 1)
	s = DailyStatus.build(store, board, today, 1)
	t.check("status: solved and submitted shows the all-time rank", s.submitted and s.rank == 2
		and s.detail_text() == "Rank #2 all-time" and s.action_text() == "View", s.detail_text())

	# Earlier dailies that still need the player, most recent first.
	store.put_game(_in_progress("2026-11-22", 2))
	store.put_game(_in_progress("2026-11-21", 0))
	store.put_game(U.solved_daily("2026-11-20", 0))  # solved, not submitted
	var sub: GameState = U.solved_daily("2026-11-19", 0)
	store.put_game(sub)
	store.set_submitted("2026-11-19", 0)
	var earlier: Array[DailyStatus] = DailyStatus.earlier_open(store, board, today, 3)
	var got: Array[String] = []
	for e in earlier:
		got.append("%s/%d" % [e.date, e.difficulty])
	t.check("status: earlier open dailies, newest first, limited, today excluded",
		got == ["2026-11-22/2", "2026-11-21/0", "2026-11-20/0"], str(got))
	t.check("status: a submitted earlier daily isn't listed",
		DailyStatus.earlier_open(store, board, today, 10).size() == 3)


## Older versions are upgraded step by step, never wiped; dropped records
## back up the whole file.
func _test_migration(t: TestRunner) -> void:
	var path: String = _path("migrate.json")
	U.write_text(path, JSON.stringify({"version": 1, "players": ["Ann"]}))
	var steps: Dictionary = {1: _step_1, 2: _step_2}
	var res: JsonFile.Result = JsonFile.read(path, 3, steps)
	t.check("migrate: v1 -> v3 stepwise", res.status == JsonFile.Status.MIGRATED and res.data["version"] == 3
		and res.data["names"] == ["Ann"] and res.data["count"] == 1)
	t.check("migrate: original kept as .v1.bak, no .bad", FileAccess.file_exists(path + ".v1.bak")
		and not FileAccess.file_exists(path + ".bad"))
	var gap: JsonFile.Result = t.quietly(func() -> JsonFile.Result: return JsonFile.read(path, 4, steps))
	t.check("migrate: a missing step -> WRONG_VERSION, backed up", gap.status == JsonFile.Status.WRONG_VERSION
		and FileAccess.file_exists(path + ".bad"))
	DirAccess.remove_absolute(path + ".bad")
	var failing: Dictionary = {1: _failing_step}
	var bad_step: JsonFile.Result = t.quietly(func() -> JsonFile.Result: return JsonFile.read(path, 2, failing))
	t.check("migrate: a failing step -> WRONG_VERSION, backed up", bad_step.status == JsonFile.Status.WRONG_VERSION
		and FileAccess.file_exists(path + ".bad"))
	var newer: JsonFile.Result = t.quietly(func() -> JsonFile.Result: return JsonFile.read(path, 0))
	t.check("migrate: a newer file is never read (backed up)", newer.status == JsonFile.Status.WRONG_VERSION)
	t.check("migrate: the stores pass their migration tables", SaveStore.MIGRATIONS.is_empty()
		and Leaderboard.MIGRATIONS.is_empty())

	# A record from an older GameState format is dropped, the file kept.
	var store_path: String = _path("old_record.json")
	var keep: Dictionary = _in_progress("2026-11-23", 0).to_dict()
	var old: Dictionary = _in_progress("2026-11-22", 1).to_dict()
	old["version"] = 1
	old.erase("elapsed_ms")
	var text: String = JSON.stringify({"version": 1, "games": [
		{"date": "2026-11-23", "difficulty": "easy", "game": keep},
		{"date": "2026-11-22", "difficulty": "medium", "game": old}]})
	U.write_text(store_path, text)
	var store := SaveStore.new(store_path)
	t.quietly(store.load_file)
	t.check("migrate: an unreadable GameState record is dropped, the rest kept", store.dropped_records == 1
		and store.has_game("2026-11-23", 0) and not store.has_game("2026-11-22", 1))
	t.check("migrate: and the whole file is backed up before it can be overwritten",
		U.read_text(store_path + ".bad") == text)


func _step_1(d: Dictionary) -> Dictionary:
	return {"names": d["players"]}


func _step_2(d: Dictionary) -> Dictionary:
	var out: Dictionary = d.duplicate()
	out["count"] = (d["names"] as Array).size()
	return out


func _failing_step(_d: Dictionary) -> Variant:
	return null
