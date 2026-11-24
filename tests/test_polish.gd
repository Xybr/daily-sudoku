extends RefCounted
## Stage 5 polish: Settings (own file, migration of the player name, corrupt
## files), the dark palette (completeness, contrast), the theme toggle (title,
## game, keys; persisted; every screen re-themed; clear colour), cell
## animations (pop, shake, hint; driven by the right signals, never touching
## the game), keyboard selection on the title and keys on the leaderboard (real
## key events), the "expand" layout, and the carried Stage 4 minors (JsonFile
## rename fallback, a saved unfinished game already on the board, the date
## re-check when a generation finishes). Files live under user://test_tmp.

const U := preload("res://tests/test_util.gd")
const MainScene: PackedScene = preload("res://scenes/main.tscn")
const GameScene: PackedScene = preload("res://scenes/game.tscn")
const LeaderboardScene: PackedScene = preload("res://scenes/leaderboard.tscn")


class FakeTime extends RefCounted:
	var usec: int = 1000000

	func now() -> int:
		return usec

	func advance(seconds: float) -> void:
		usec += roundi(seconds * 1000000.0)


## A generator stand-in that waits until opened or cancelled. Thread-safe.
class Gate extends RefCounted:
	var _mutex: Mutex = Mutex.new()
	var _open: bool = false

	func open() -> void:
		_mutex.lock()
		_open = true
		_mutex.unlock()

	func is_open() -> bool:
		_mutex.lock()
		var o: bool = _open
		_mutex.unlock()
		return o

	func generate(date: String, difficulty: int, token: SudokuGenerator.CancelToken) -> Puzzle:
		while not token.is_cancelled() and not is_open():
			OS.delay_msec(2)
		return null if token.is_cancelled() else U.daily_puzzle(date, difficulty)


var dir: String = ""
var today: Array[String] = ["2026-11-23"]
## What the fake OS reports for dark mode (Main.dark_mode_fn).
var os_dark: Array[bool] = [false]
var ft: FakeTime


func run(t: TestRunner) -> void:
	_test_settings_file(t)
	_test_json_rename_fallback(t)
	_test_json_no_backup_possible(t)
	_test_json_newer_temp(t)
	_test_unreadable_files(t)
	await _test_unreadable_in_main(t)
	await _test_legacy_name_kept(t)
	_test_palettes(t)
	await _test_settings_in_main(t)
	await _test_os_theme(t)
	await _test_dark_swap(t)
	await _test_animations(t)
	await _test_animations_real_time(t)
	await _test_title_keys(t)
	await _test_leaderboard_keys(t)
	await _test_unfinished_on_board(t)
	await _test_generation_past_midnight(t)
	await _test_expand_layout(t)
	UiTheme.set_palette(Palette.light())
	var left: PackedStringArray = U.remove_tree(U.TEMP_ROOT)
	t.check("polish: temp files removed", left.is_empty(), ", ".join(left))


# --- Helpers -----------------------------------------------------------------

static func _fast_generate(date: String, difficulty: int, _token: SudokuGenerator.CancelToken) -> Puzzle:
	return U.daily_puzzle(date, difficulty)


func _spawn(t: TestRunner, gen: Callable = Callable()) -> Main:
	var main: Main = MainScene.instantiate()
	main.save_path = dir.path_join("save.json")
	main.leaderboard_path = dir.path_join("leaderboard.json")
	main.settings_path = dir.path_join("settings.json")
	main.today_fn = func() -> String: return today[0]
	main.now_fn = func() -> int: return 1764000000
	main.generate_fn = gen if gen.is_valid() else _fast_generate
	main.dark_mode_fn = func() -> bool: return os_dark[0]
	t.root.add_child(main)
	ft = FakeTime.new()
	main.game_screen.set_process(false)
	main.game_screen.time_source = ft.now
	await _frames(t, 2)
	return main


func _frames(t: TestRunner, n: int) -> void:
	for _i in n:
		await t.process_frame


func _await_generation(t: TestRunner, main: Main) -> void:
	var deadline: int = Time.get_ticks_msec() + 10000
	while main.generation.is_alive() and Time.get_ticks_msec() < deadline:
		await t.process_frame
	t.check("generation finished within 10 s", not main.generation.is_alive())
	await _frames(t, 2)


func _free(t: TestRunner, node: Node) -> void:
	node.queue_free()
	await _frames(t, 2)


## Press and release a key with Shift held (Shift+Tab).
func _tap_shift(keycode: Key) -> void:
	for pressed: bool in [true, false]:
		var e: InputEventKey = U.key(keycode, pressed)
		e.shift_pressed = true
		Input.parse_input_event(e)
		Input.flush_buffered_events()


## WCAG contrast ratio of two opaque colours (sRGB).
static func contrast(a: Color, b: Color) -> float:
	var la: float = a.srgb_to_linear().get_luminance()
	var lb: float = b.srgb_to_linear().get_luminance()
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


static func _color_props(p: Palette) -> Array[String]:
	var out: Array[String] = []
	for prop: Dictionary in p.get_property_list():
		if prop["type"] == TYPE_COLOR and prop["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			out.append(prop["name"])
	return out


# --- Settings ------------------------------------------------------------------

func _test_settings_file(t: TestRunner) -> void:
	dir = U.temp_dir("settings")
	var path: String = dir.path_join("settings.json")
	var s := Settings.new(path)
	s.load_file()
	t.check("settings: missing file -> defaults", s.load_status == JsonFile.Status.MISSING
		and s.player_name == "" and not FileAccess.file_exists(path + ".bad"))
	s.player_name = "Ann"
	t.check("settings: write succeeds", s.save_file())
	var back := Settings.new(path)
	back.load_file()
	var written: Dictionary = JSON.parse_string(U.read_text(path))
	t.check("settings: round trip", back.load_status == JsonFile.Status.OK and back.player_name == "Ann"
		and written.get("version") == 1.0 and not written.has("dark_mode"), JSON.stringify(written))
	for bad: String in ["{\"version\": 1, \"play", "[]", "{\"version\": 7, \"player_name\": \"Zed\"}"]:
		U.write_text(path, bad)
		DirAccess.remove_absolute(path + ".bad")
		var c := Settings.new(path)
		t.quietly(c.load_file)
		t.check("settings: bad file %s -> defaults, kept as .bad" % JSON.stringify(bad.left(10)),
			c.player_name == "" and U.read_text(path + ".bad") == bad)
	U.write_text(path, JSON.stringify({"version": 1, "player_name": 5, "x": 1}))
	var typed := Settings.new(path)
	typed.load_file()
	t.check("settings: mistyped fields fall back to defaults", typed.load_status == JsonFile.Status.OK
		and typed.player_name == "")
	U.write_text(path, JSON.stringify({"version": 1, "player_name": "  a very long name here ", "dark_mode": true}))
	typed.load_file()
	t.check("settings: the name is cleaned", typed.player_name == "a very long", typed.player_name)
	# Files from the in-game toggle era still hold "dark_mode": ignored, then dropped on save.
	t.check("settings: an old dark_mode is dropped on save", typed.save_file()
		and not (JSON.parse_string(U.read_text(path)) as Dictionary).has("dark_mode")
		and (JSON.parse_string(U.read_text(path)) as Dictionary).get("player_name") == "a very long")


## The .bad copy fails: the original is renamed instead, never overwritten.
func _test_json_rename_fallback(t: TestRunner) -> void:
	dir = U.temp_dir("rename")
	var path: String = dir.path_join("f.json")
	U.write_text(path, "garbage{")
	JsonFile.fail_copies = true
	var res: JsonFile.Result = t.quietly(func() -> JsonFile.Result: return JsonFile.read(path, 1))
	JsonFile.fail_copies = false
	t.check("json: copy failing -> the corrupt file is renamed to .bad", res.status == JsonFile.Status.CORRUPT
		and not FileAccess.file_exists(path) and U.read_text(path + ".bad") == "garbage{")
	t.check("json: the next write starts a fresh file, .bad untouched", JsonFile.write(path, {"version": 1})
		and U.read_text(path + ".bad") == "garbage{")
	# Bad records in a SaveStore: same fallback.
	var store_path: String = dir.path_join("save.json")
	U.write_text(store_path, JSON.stringify({"version": 1, "games": [{"date": "x"}]}))
	var store := SaveStore.new(store_path)
	JsonFile.fail_copies = true
	t.quietly(store.load_file)
	JsonFile.fail_copies = false
	t.check("json: dropped records with a failing copy -> original renamed, kept",
		store.dropped_records == 1 and not FileAccess.file_exists(store_path)
		and U.read_text(store_path + ".bad").contains("\"x\""))
	# A migration backup that can't be copied: renamed too.
	var mig_path: String = dir.path_join("m.json")
	U.write_text(mig_path, "{\"version\": 1, \"a\": 2}")
	var steps: Dictionary = {1: func(d: Dictionary) -> Dictionary: return d}
	JsonFile.fail_copies = true
	var mig: JsonFile.Result = JsonFile.read(mig_path, 2, steps)
	JsonFile.fail_copies = false
	t.check("json: migration backup by rename when the copy fails", mig.status == JsonFile.Status.MIGRATED
		and U.read_text(mig_path + ".v1.bak") == "{\"version\": 1, \"a\": 2}")


## Neither the .bad copy nor the rename works: the file is UNREADABLE (left
## as is) and its store never overwrites it this session.
func _test_json_no_backup_possible(t: TestRunner) -> void:
	dir = U.temp_dir("nobackup")
	var path: String = dir.path_join("f.json")
	U.write_text(path, "garbage{")
	JsonFile.fail_copies = true
	JsonFile.fail_renames = true
	var corrupt: JsonFile.Result = t.quietly(func() -> JsonFile.Result: return JsonFile.read(path, 1))
	U.write_text(path, "{\"version\": 9}")
	var newer: JsonFile.Result = t.quietly(func() -> JsonFile.Result: return JsonFile.read(path, 1))
	var save_path: String = dir.path_join("save.json")
	U.write_text(save_path, "{\"version\": 9, \"games\": []}")
	var store := SaveStore.new(save_path)
	t.quietly(store.load_file)
	var rec_path: String = dir.path_join("records.json")
	U.write_text(rec_path, JSON.stringify({"version": 1, "games": [{"date": "x"}]}))
	var rec_store := SaveStore.new(rec_path)
	t.quietly(rec_store.load_file)
	var board_path: String = dir.path_join("board.json")
	U.write_text(board_path, JSON.stringify({"version": 1, "entries": [{"name": 5}]}))
	var board := Leaderboard.new(board_path)
	t.quietly(board.load_file)
	JsonFile.fail_copies = false
	JsonFile.fail_renames = false
	t.check("no backup: corrupt file -> UNREADABLE, untouched", corrupt.status == JsonFile.Status.UNREADABLE
		and not FileAccess.file_exists(path + ".bad"))
	t.check("no backup: newer version -> UNREADABLE, untouched", newer.status == JsonFile.Status.UNREADABLE
		and U.read_text(path) == "{\"version\": 9}")
	t.check("no backup: newer save -> store read-only, save refused, file kept", store.read_only
		and not store.save_file() and U.read_text(save_path) == "{\"version\": 9, \"games\": []}")
	t.check("no backup: dropped records -> store read-only, file kept", rec_store.dropped_records == 1
		and rec_store.read_only and not rec_store.save_file() and U.read_text(rec_path).contains("\"x\""))
	t.check("no backup: dropped entries -> leaderboard read-only, file kept", board.read_only
		and not board.save_file() and U.read_text(board_path).contains("\"name\""))


## A temp file left by a newer build is promoted and then backed up as .bad,
## never overwritten; an older one is promoted and migrated.
func _test_json_newer_temp(t: TestRunner) -> void:
	dir = U.temp_dir("newertemp")
	var path: String = dir.path_join("f.json")
	U.write_text(path + ".tmp", "{\"version\": 5, \"z\": 1}")
	var res: JsonFile.Result = t.quietly(func() -> JsonFile.Result: return JsonFile.read(path, 1))
	t.check("newer temp (read): backed up as .bad, starts fresh", res.status == JsonFile.Status.WRONG_VERSION
		and U.read_text(path + ".bad") == "{\"version\": 5, \"z\": 1}"
		and not FileAccess.file_exists(path + ".tmp"))
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path + ".bad")
	U.write_text(path + ".tmp", "{\"version\": 5, \"z\": 2}")
	t.check("newer temp (write): kept as .bad before the write", t.quietly(
		func() -> bool: return JsonFile.write(path, {"version": 1}))
		and U.read_text(path + ".bad") == "{\"version\": 5, \"z\": 2}"
		and JSON.parse_string(U.read_text(path)).get("version") == 1.0)
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path + ".bad")
	U.write_text(path + ".tmp", "{\"version\": 5, \"z\": 3}")
	JsonFile.fail_renames = true
	var stuck: JsonFile.Result = t.quietly(func() -> JsonFile.Result: return JsonFile.read(path, 1))
	var wrote: bool = t.quietly(func() -> bool: return JsonFile.write(path, {"version": 1}))
	JsonFile.fail_renames = false
	t.check("newer temp that can't be moved: UNREADABLE, write refused, temp kept",
		stuck.status == JsonFile.Status.UNREADABLE and not wrote
		and U.read_text(path + ".tmp") == "{\"version\": 5, \"z\": 3}")
	DirAccess.remove_absolute(path + ".tmp")
	U.write_text(path + ".tmp", "{\"version\": 1, \"a\": 2}")
	var steps: Dictionary = {1: func(d: Dictionary) -> Dictionary: return d}
	var old: JsonFile.Result = JsonFile.read(path, 2, steps)
	t.check("older temp: promoted and migrated", old.status == JsonFile.Status.MIGRATED
		and old.data.get("version") == 2 and FileAccess.file_exists(path)
		and not FileAccess.file_exists(path + ".tmp"))


## A file that exists but can't be opened (a lock) is left alone and never
## overwritten this session.
func _test_unreadable_files(t: TestRunner) -> void:
	dir = U.temp_dir("unreadable")
	var save_path: String = dir.path_join("save.json")
	var store := SaveStore.new(save_path)
	store.put_game(GameState.new(U.daily_puzzle("2026-11-23", 0)))
	store.save_file()
	var original: String = U.read_text(save_path)
	JsonFile.fail_opens = true
	var res: JsonFile.Result = t.quietly(func() -> JsonFile.Result: return JsonFile.read(save_path, 1))
	var locked := SaveStore.new(save_path)
	t.quietly(locked.load_file)
	JsonFile.fail_opens = false
	t.check("unreadable: status UNREADABLE, no .bad backup, file untouched",
		res.status == JsonFile.Status.UNREADABLE and not res.ok()
		and not FileAccess.file_exists(save_path + ".bad") and U.read_text(save_path) == original)
	t.check("unreadable: the store is read-only and empty", locked.read_only and locked.dailies().is_empty())
	locked.put_game(GameState.new(U.daily_puzzle("2026-11-24", 1)))
	t.check("unreadable: save_file refuses, the only copy survives", not locked.save_file()
		and U.read_text(save_path) == original)
	var board_path: String = dir.path_join("board.json")
	JsonFile.write(board_path, {"version": 1, "entries": []})
	var set_path: String = dir.path_join("settings.json")
	JsonFile.write(set_path, {"version": 1, "player_name": "Ann", "dark_mode": true})
	JsonFile.fail_opens = true
	var board := Leaderboard.new(board_path)
	t.quietly(board.load_file)
	var st := Settings.new(set_path)
	t.quietly(st.load_file)
	JsonFile.fail_opens = false
	t.check("unreadable: leaderboard and settings are read-only too", board.read_only and st.read_only
		and not board.save_file() and not st.save_file()
		and U.read_text(set_path).contains("Ann"))
	# A transient lock: the read is retried and succeeds once the file opens.
	var again := SaveStore.new(save_path)
	again.load_file()
	t.check("unreadable: readable again -> normal load, writable", again.load_status == JsonFile.Status.OK
		and not again.read_only and again.has_game("2026-11-23", 0) and again.save_file())


func _test_unreadable_in_main(t: TestRunner) -> void:
	dir = U.temp_dir("unreadablemain")
	today[0] = "2026-11-23"
	var store := SaveStore.new(dir.path_join("save.json"))
	var g := GameState.new(U.daily_puzzle("2026-11-23", 0))
	g.add_elapsed(50.0)
	store.put_game(g)
	store.save_file()
	var original: String = U.read_text(dir.path_join("save.json"))
	var main: Main = MainScene.instantiate()
	main.save_path = dir.path_join("save.json")
	main.leaderboard_path = dir.path_join("leaderboard.json")
	main.settings_path = dir.path_join("settings.json")
	main.today_fn = func() -> String: return today[0]
	main.generate_fn = _fast_generate
	JsonFile.fail_opens = true
	t.quietly(func() -> void: t.root.add_child(main))
	JsonFile.fail_opens = false
	main.game_screen.set_process(false)
	await _frames(t, 2)
	t.check("unreadable main: the title says progress won't be saved", main.title_screen.warning_label.visible
		and main.title_screen.warning_label.text == Main.IO_WARNING and main.store.read_only)
	U.tap_key(KEY_1)
	await _await_generation(t, main)
	main.game_screen.request_back()
	main.game_screen.confirm.confirm_button.pressed.emit()
	await _frames(t, 2)
	t.check("unreadable main: playing never overwrites the unread save",
		U.read_text(dir.path_join("save.json")) == original)
	await _free(t, main)
	main = await _spawn(t)
	t.check("unreadable main: next launch reads it normally, no warning", not main.title_screen.warning_label.visible
		and main.title_screen.card_statuses[0].text.begins_with("In progress"))
	await _free(t, main)


## The settings write fails during the name move: the save keeps the old
## name until a later launch moves it.
func _test_legacy_name_kept(t: TestRunner) -> void:
	dir = U.temp_dir("legacyname")
	today[0] = "2026-11-23"
	U.write_text(dir.path_join("save.json"), JSON.stringify({"version": 1,
		"settings": {"player_name": "Old"}, "games": []}))
	U.write_text(dir.path_join("blocker"), "a file where a directory should be")
	var main: Main = MainScene.instantiate()
	main.save_path = dir.path_join("save.json")
	main.leaderboard_path = dir.path_join("leaderboard.json")
	main.settings_path = dir.path_join("blocker/settings.json")
	main.today_fn = func() -> String: return today[0]
	main.generate_fn = _fast_generate
	t.quietly(func() -> void: t.root.add_child(main))
	main.game_screen.set_process(false)
	await _frames(t, 2)
	U.tap_key(KEY_1)  # generates and saves the save file
	await _await_generation(t, main)
	var reread := SaveStore.new(dir.path_join("save.json"))
	reread.load_file()
	t.check("legacy name: kept in save.json while settings can't be written",
		main.settings.player_name == "Old" and reread.legacy_player_name == "Old" and reread.has_game("2026-11-23", 0))
	main.game_screen.request_back()
	main.game_screen.confirm.confirm_button.pressed.emit()
	await _free(t, main)
	main = await _spawn(t)  # settings.json writable now
	await _free(t, main)
	reread.load_file()
	var st := Settings.new(dir.path_join("settings.json"))
	st.load_file()
	t.check("legacy name: moved once settings.json is written", st.player_name == "Old"
		and U.read_text(dir.path_join("save.json")).contains("Old"))
	main = await _spawn(t)
	var g: GameState = main.store.get_game("2026-11-23", 0)
	main.store.put_game(g)
	main.store.save_file()
	await _free(t, main)
	reread.load_file()
	t.check("legacy name: dropped from save.json after it is safely in settings",
		reread.legacy_player_name == "" and not U.read_text(dir.path_join("save.json")).contains("\"settings\""))


# --- Palettes ----------------------------------------------------------------

func _test_palettes(t: TestRunner) -> void:
	for p: Palette in [Palette.light(), Palette.dark()]:
		var label: String = "dark" if p.is_dark else "light"
		var unset: Array[String] = []
		for n in _color_props(p):
			if p.get(n) == Color():
				unset.append(n)
		t.check("palette %s: every colour set" % label, unset.is_empty(), str(unset))
		t.check("palette %s: pause cover opaque" % label, p.pause_bg.a == 1.0)
		var low: Array[String] = []
		for d: String in ["digit_given", "digit_entry", "digit_wrong", "digit_hint"]:
			var c: Color = p.get(d)
			if contrast(c, p.board_bg) < 4.5:
				low.append("%s/board %.2f" % [d, contrast(c, p.board_bg)])
			for tint: String in ["tint_peer", "tint_selected", "tint_highlight", "tint_wrong"]:
				var r: float = contrast(c, p.get(tint))
				if r < 4.0:
					low.append("%s/%s %.2f" % [d, tint, r])
		t.check("palette %s: digits >= 4.5:1 on the board, >= 4:1 on every tint" % label, low.is_empty(),
			str(low))
		var text_low: Array[String] = []
		for pair: Array in [["text", "background"], ["text_muted", "background"], ["text", "panel_bg"],
				["text_muted", "panel_bg"], ["text", "button_bg"], ["text_on_active", "button_bg_active"],
				["accent", "background"], ["solved", "background"], ["solved", "panel_bg"],
				["text_penalty", "background"], ["text", "row_alt"], ["text", "row_highlight"],
				["pad_digit", "button_bg"], ["pad_count", "button_bg"], ["text", "pause_bg"]]:
			var r: float = contrast(p.get(pair[0]), p.get(pair[1]))
			if r < 4.5:
				text_low.append("%s/%s %.2f" % [pair[0], pair[1], r])
		t.check("palette %s: HUD and secondary text >= 4.5:1" % label, text_low.is_empty(), str(text_low))
		t.check("palette %s: pad count on the active button >= 4:1" % label,
			contrast(p.pad_count_active, p.button_bg_active) >= 4.0)
		t.check("palette %s: selection outline visible (>= 3:1) on the board and background" % label,
			contrast(p.selected_outline, p.board_bg) >= 3.0 and contrast(p.selected_outline, p.background) >= 3.0)
	t.check("palette: dark really is dark", Palette.dark().background.get_luminance() < 0.1
		and Palette.light().background.get_luminance() > 0.8)


# --- Settings in Main ----------------------------------------------------------

func _test_settings_in_main(t: TestRunner) -> void:
	dir = U.temp_dir("mainsettings")
	today[0] = "2026-11-23"
	# A pre-Stage 5 save holding the name.
	U.write_text(dir.path_join("save.json"), JSON.stringify({"version": 1,
		"settings": {"player_name": "Old"}, "games": []}))
	var main: Main = await _spawn(t)
	t.check("main settings: the old name moved to settings.json", main.settings.player_name == "Old"
		and U.read_text(main.settings_path).contains("\"Old\""))
	t.check("main settings: minimum window size set", t.root.min_size == Main.MIN_WINDOW_SIZE)
	await _free(t, main)
	# The save still says "Old"; the settings name wins once it exists.
	var s := Settings.new(dir.path_join("settings.json"))
	s.load_file()
	s.player_name = "New"
	s.save_file()
	main = await _spawn(t)
	t.check("main settings: settings name kept, not re-migrated", main.settings.player_name == "New")
	await _free(t, main)
	# A corrupt save no longer resets the settings.
	U.write_text(dir.path_join("save.json"), "{\"version\": 1, \"games\": [")
	main = MainScene.instantiate()
	main.save_path = dir.path_join("save.json")
	main.leaderboard_path = dir.path_join("leaderboard.json")
	main.settings_path = dir.path_join("settings.json")
	main.today_fn = func() -> String: return today[0]
	main.dark_mode_fn = func() -> bool: return os_dark[0]
	t.quietly(func() -> void: t.root.add_child(main))
	main.game_screen.set_process(false)
	await _frames(t, 2)
	t.check("main settings: a corrupt save keeps the name", main.settings.player_name == "New"
		and main.store.load_status == JsonFile.Status.CORRUPT)
	await _free(t, main)
	UiTheme.set_palette(Palette.light())


# --- OS light / dark mode -----------------------------------------------------------

func _test_os_theme(t: TestRunner) -> void:
	dir = U.temp_dir("ostheme")
	today[0] = "2026-11-23"
	var dark: Palette = Palette.dark()
	var light: Palette = Palette.light()
	os_dark[0] = false
	var main: Main = await _spawn(t)
	var title: TitleScreen = main.title_screen
	t.check("os theme: a light OS starts light", not UiTheme.palette.is_dark
		and title._background.color == light.background
		and RenderingServer.get_default_clear_color() == light.background)
	t.check("os theme: no theme button on the title or in the game",
		title.find_child("ThemeButton", true, false) == null
		and main.game_screen.find_child("ThemeButton", true, false) == null
		and not title.keys_label.text.contains("theme"))
	U.tap_key(KEY_T)
	await _frames(t, 1)
	t.check("os theme: T no longer switches the theme", not UiTheme.palette.is_dark)
	os_dark[0] = true
	main.apply_system_theme()
	await _frames(t, 1)
	t.check("os theme: the OS going dark re-themes every screen", UiTheme.palette.is_dark
		and title._background.color == dark.background
		and main.game_screen.background.color == dark.background
		and main.leaderboard_screen._background.color == dark.background
		and main.results_screen._background.color == dark.background)
	t.check("os theme: clear colour follows (letterbox / uncovered areas)",
		RenderingServer.get_default_clear_color() == dark.background)
	# In a game (paused too): coming back to the app picks up the OS theme;
	# the game itself is untouched.
	U.tap_key(KEY_1)
	await _await_generation(t, main)
	var gs: GameScreen = main.game_screen
	U.tap_key(KEY_P)
	var before: String = JSON.stringify(gs.state.to_dict())
	os_dark[0] = false
	main.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await _frames(t, 1)
	t.check("os theme: focus in follows the OS back to light", not UiTheme.palette.is_dark
		and gs.background.color == light.background and gs.state.paused)
	os_dark[0] = true
	main.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await _frames(t, 1)
	t.check("os theme: resume follows the OS to dark", UiTheme.palette.is_dark
		and gs.background.color == dark.background)
	t.check("os theme: the game itself is untouched", JSON.stringify(gs.state.to_dict()) == before)
	await _free(t, main)
	# A dark OS: the very first frame is dark, and nothing is written for it.
	main = await _spawn(t)
	t.check("os theme: a dark OS starts dark", UiTheme.palette.is_dark
		and main.title_screen._background.color == dark.background)
	t.check("os theme: the theme is not stored in settings.json", not FileAccess.file_exists(main.settings_path)
		or not U.read_text(main.settings_path).contains("dark_mode"))
	await _free(t, main)
	os_dark[0] = false
	UiTheme.set_palette(Palette.light())


## Swapping light -> dark leaves no light-only colour on any screen.
func _test_dark_swap(t: TestRunner) -> void:
	dir = U.temp_dir("darkswap")
	today[0] = "2026-11-23"
	var main: Main = await _spawn(t)
	U.tap_key(KEY_1)
	await _await_generation(t, main)
	main.leaderboard_screen.show_board(main.leaderboard, today[0], 0, today[0])
	var light: Palette = Palette.light()
	var dark: Palette = Palette.dark()
	var dark_colors: Dictionary = {}
	for n in _color_props(dark):
		dark_colors[dark.get(n)] = true
	var light_only: Dictionary = {}
	for n in _color_props(light):
		if not dark_colors.has(light.get(n)):
			light_only[light.get(n)] = n
	os_dark[0] = true
	main.apply_system_theme()
	var stale: Array[String] = []
	_collect_stale(main, light_only, stale)
	t.check("dark swap: no light-only colour left on any screen", stale.is_empty(), str(stale.slice(0, 6)))
	os_dark[0] = false
	main.apply_system_theme()
	await _free(t, main)


const COLOR_NAMES: Array[StringName] = [&"font_color", &"font_hover_color", &"font_pressed_color",
	&"font_hover_pressed_color", &"font_disabled_color", &"font_placeholder_color", &"caret_color",
	&"selection_color"]
const STYLE_NAMES: Array[StringName] = [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled",
	&"focus", &"panel"]


func _collect_stale(node: Node, old_colors: Dictionary, out: Array[String]) -> void:
	var c := node as Control
	if c != null:
		for n in COLOR_NAMES:
			if c.has_theme_color_override(n) and old_colors.has(c.get_theme_color(n)):
				out.append("%s.%s" % [c.get_path(), n])
		for n in STYLE_NAMES:
			if c.has_theme_stylebox_override(n):
				var sb := c.get_theme_stylebox(n) as StyleBoxFlat
				if sb != null and (old_colors.has(sb.bg_color) or old_colors.has(sb.border_color)):
					out.append("%s.%s" % [c.get_path(), n])
		var rect := node as ColorRect
		if rect != null and old_colors.has(rect.color):
			out.append("%s.color" % rect.get_path())
	for child in node.get_children():
		_collect_stale(child, old_colors, out)


# --- Animations --------------------------------------------------------------------

func _spawn_game(t: TestRunner, mode: GameScreen.Mode = GameScreen.Mode.PLAY,
		game: GameState = null) -> GameScreen:
	var screen: GameScreen = GameScene.instantiate()
	t.root.add_child(screen)
	screen.set_process(false)
	ft = FakeTime.new()
	screen.time_source = ft.now
	screen.bind(game if game != null else U.fixed_game(), mode)
	screen.tick()
	screen.board.set_process(false)  # tests step the animations themselves
	await t.process_frame
	return screen


func _click_cell(t: TestRunner, screen: GameScreen, cell: int) -> void:
	U.click(t, screen.board.global_position + screen.board.cell_rect(cell).get_center())


func _test_animations(t: TestRunner) -> void:
	var screen: GameScreen = await _spawn_game(t)
	var s: GameState = screen.state
	var b: BoardView = screen.board
	t.check("anim: nothing at the start", not b.is_animating() and b.animate)
	var cell: int = U.empty_cell_for(s, 4)
	_click_cell(t, screen, cell)
	t.check("anim: selecting doesn't animate (changed alone)", not b.is_animating())
	U.tap_key(KEY_4)
	b.set_process(false)
	t.check("anim: a correct fill pops the cell", b.animation_of(cell) == BoardView.Anim.POP)
	var snap: String = JSON.stringify(s.to_dict())
	var elapsed: float = s.elapsed
	b.advance_animations(UiTheme.POP_SECONDS * 0.5)
	t.check("anim: mid-pop the digit is scaled up to POP_SCALE",
		is_equal_approx(b.digit_scale(cell), UiTheme.POP_SCALE) and b.digit_offset(cell) == 0.0)
	b.advance_animations(UiTheme.POP_SECONDS)
	t.check("anim: the pop finishes", not b.is_animating() and b.digit_scale(cell) == 1.0)
	t.check("anim: game state and timer untouched by the animation", JSON.stringify(s.to_dict()) == snap
		and s.elapsed == elapsed)
	# Mistake: shake, not pop.
	var other: int = U.empty_cell_for(s, 7)
	_click_cell(t, screen, other)
	U.tap_key((KEY_0 + U.wrong_digit(s, other)) as Key)
	b.set_process(false)
	t.check("anim: a mistake shakes the cell", b.animation_of(other) == BoardView.Anim.SHAKE and s.mistakes == 1)
	b.advance_animations(UiTheme.SHAKE_SECONDS / (4.0 * UiTheme.SHAKE_WOBBLES))
	var dx: float = b.digit_offset(other)
	t.check("anim: the shake moves the digit sideways (at most SHAKE_PIXELS)", absf(dx) > 1.0
		and absf(dx) <= UiTheme.SHAKE_PIXELS and b.digit_scale(other) == 1.0, str(dx))
	b.advance_animations(UiTheme.SHAKE_SECONDS)
	t.check("anim: the shake finishes", not b.is_animating() and b.digit_offset(other) == 0.0)
	# Re-entering the same wrong digit: no new penalty, so no shake; it pops.
	_click_cell(t, screen, other)
	U.tap_key(KEY_DELETE)
	t.check("anim: erase doesn't animate", not b.is_animating())
	U.tap_key((KEY_0 + U.wrong_digit(s, other)) as Key)
	t.check("anim: re-entering an already-penalised wrong digit doesn't animate", not b.is_animating()
		and s.mistakes == 1 and s.is_wrong(other))
	b.clear_animations()
	U.tap_ctrl_key(KEY_Z)
	t.check("anim: undo doesn't animate", not b.is_animating())
	# Hint.
	var hinted: int = s.hint_target()
	U.tap_key(KEY_H)
	t.check("anim: a hint pops the hinted cell", s.is_hinted(hinted)
		and b.animation_of(hinted) == BoardView.Anim.POP)
	# Pause drops animations; nothing animates while paused.
	U.tap_key(KEY_P)
	t.check("anim: pausing drops the animations", s.paused and not b.is_animating())
	U.tap_key(KEY_4)
	t.check("anim: nothing animates while paused", not b.is_animating())
	U.tap_key(KEY_P)
	await _free(t, screen)
	# REVIEW: no animations at all.
	var solved: GameState = U.solved_daily("2026-11-23", 1)
	screen = await _spawn_game(t, GameScreen.Mode.REVIEW, solved)
	b = screen.board
	U.tap_key(KEY_5)
	_click_cell(t, screen, 1)  # a given 3: toggles the highlight to 3
	t.check("anim: off in REVIEW", not b.animate and not b.is_animating() and solved.highlight == 3)
	await _free(t, screen)
	# Completion: the last fill pops and the wave still runs.
	screen = await _spawn_game(t)
	s = screen.state
	var last: int = -1
	for i in 81:
		if not s.is_locked(i) and s.entries[i] != s.puzzle.solution[i]:
			last = i
	for i in 81:
		if i != last and not s.is_locked(i):
			s.click_cell(i)
			s.press_digit(s.puzzle.solution[i])
	screen.board.clear_animations()
	_click_cell(t, screen, last)
	U.tap_key((KEY_0 + s.puzzle.solution[last]) as Key)
	t.check("anim: the completing fill pops and the wave plays", s.is_complete()
		and screen.board.animation_of(last) == BoardView.Anim.POP and screen.is_celebrating())
	screen.finish_celebration()
	await _free(t, screen)


## With real frames the animations finish on their own, and the clock is not
## affected (it reads the fake time only).
func _test_animations_real_time(t: TestRunner) -> void:
	var screen: GameScreen = await _spawn_game(t)
	var s: GameState = screen.state
	var b: BoardView = screen.board
	var cell: int = U.empty_cell_for(s, 4)
	_click_cell(t, screen, cell)
	U.tap_key(KEY_4)
	t.check("anim rt: running, processing on", b.is_animating() and b.is_processing())
	await t.create_timer(UiTheme.SHAKE_SECONDS + 0.15).timeout
	t.check("anim rt: finished within its time, processing off again", not b.is_animating()
		and not b.is_processing())
	screen.tick()
	t.check("anim rt: no time charged by the animation (fake clock still)", s.elapsed == 0.0)
	await _free(t, screen)


# --- Keyboard selection ------------------------------------------------------------

func _test_title_keys(t: TestRunner) -> void:
	dir = U.temp_dir("titlekeys")
	today[0] = "2026-11-23"
	var gate := Gate.new()
	var main: Main = await _spawn(t, gate.generate)
	var title: TitleScreen = main.title_screen
	t.check("title keys: ring hidden at first", not title.focus_visible and title.focused == title.cards[0])
	U.tap_key(KEY_RIGHT)
	t.check("title keys: the first arrow only shows the ring", title.focus_visible
		and title.focused == title.cards[0])
	U.tap_key(KEY_RIGHT)
	t.check("title keys: Right moves to Medium", title.focused == title.cards[1])
	U.tap_key(KEY_RIGHT)
	U.tap_key(KEY_RIGHT)
	t.check("title keys: Right stops at the row end", title.focused == title.cards[2])
	U.tap_key(KEY_DOWN)
	t.check("title keys: Down goes to the bottom button", title.focused == title.leaderboard_button)
	U.tap_key(KEY_LEFT)
	t.check("title keys: Left stays on the only bottom button", title.focused == title.leaderboard_button)
	U.tap_key(KEY_UP)
	t.check("title keys: Up returns to the nearest card", title.focused == title.cards[1])
	U.tap_key(KEY_TAB)
	t.check("title keys: Tab steps forward", title.focused == title.cards[2])
	_tap_shift(KEY_TAB)
	_tap_shift(KEY_TAB)
	t.check("title keys: Shift+Tab steps back", title.focused == title.cards[0])
	_tap_shift(KEY_TAB)
	t.check("title keys: Tab order wraps", title.focused == title.leaderboard_button)
	await _frames(t, 1)
	t.check("title keys: the ring is drawn on the Leaderboard button",
		title.get_node("FocusRing").get_global_rect().encloses(title.leaderboard_button.get_global_rect()))
	U.tap_key(KEY_TAB)  # wraps to Easy
	U.tap_key(KEY_TAB)  # Medium
	U.tap_key(KEY_ENTER)
	await _frames(t, 1)
	t.check("title keys: Enter on a card starts it", main.is_generating() and title.preparing == 1)
	U.tap_key(KEY_LEFT)
	t.check("title keys: disabled cards are skipped", title.focused == title.cards[1])
	U.tap_key(KEY_TAB)
	t.check("title keys: Tab skips disabled cards too", title.focused == title.leaderboard_button)
	U.tap_key(KEY_ESCAPE)
	await _await_generation(t, main)
	t.check("title keys: buttons still never take focus", t.root.gui_get_focus_owner() == null)
	U.tap_key(KEY_ENTER)
	await _frames(t, 1)
	t.check("title keys: Enter on Leaderboard opens it", main.current_screen() == main.leaderboard_screen)
	U.tap_key(KEY_ESCAPE)
	await _frames(t, 1)
	t.check("title keys: the ring is hidden again when the title is shown", main.current_screen() == title
		and not title.focus_visible)
	U.tap_key(KEY_ENTER)
	t.check("title keys: Enter with the ring hidden only reveals it", title.focus_visible
		and main.current_screen() == title and not main.is_generating())
	await _free(t, main)


func _test_leaderboard_keys(t: TestRunner) -> void:
	var screen: LeaderboardScreen = LeaderboardScene.instantiate()
	t.root.add_child(screen)
	screen.show_board(Leaderboard.new(dir.path_join("none.json")), "2026-11-23", 0, "2026-11-23")
	await _frames(t, 1)
	t.check("lb keys: a hint line lists the keys", screen.keys_label.visible
		and screen.keys_label.text.contains("PgUp") and screen.keys_label.text.contains("Tab"))
	U.tap_key(KEY_TAB)
	t.check("lb keys: Tab -> next tab", screen.difficulty == 1)
	U.tap_key(KEY_DOWN)
	U.tap_key(KEY_DOWN)
	t.check("lb keys: Down -> next tab, wrapping", screen.difficulty == 0)
	U.tap_key(KEY_UP)
	t.check("lb keys: Up -> previous tab, wrapping", screen.difficulty == 2)
	_tap_shift(KEY_TAB)
	t.check("lb keys: Shift+Tab -> previous tab", screen.difficulty == 1)
	t.check("lb keys: the selected tab has the active look", (screen.tab_buttons[1].get_theme_stylebox(&"normal")
		as StyleBoxFlat).bg_color == UiTheme.palette.button_bg_active)
	U.tap_key(KEY_BRACKETLEFT)
	t.check("lb keys: [ -> previous day", screen.date == "2026-11-22")
	U.tap_key(KEY_PAGEUP)
	t.check("lb keys: PgUp -> previous day", screen.date == "2026-11-21")
	U.tap_key(KEY_BRACKETRIGHT)
	U.tap_key(KEY_PAGEDOWN)
	t.check("lb keys: ] and PgDn -> next day", screen.date == "2026-11-23")
	U.tap_key(KEY_PAGEDOWN)
	t.check("lb keys: never past today", screen.date == "2026-11-23")
	U.tap_key(KEY_A)
	t.check("lb keys: A -> all-time", screen.all_time)
	U.tap_key(KEY_BRACKETLEFT)
	t.check("lb keys: stepping a day leaves all-time", not screen.all_time and screen.date == "2026-11-22")
	await _free(t, screen)


# --- Carried minors ----------------------------------------------------------------

## A saved game that is still unfinished, but whose daily is already on the
## leaderboard (e.g. an older save restored): Solved, never played again.
func _test_unfinished_on_board(t: TestRunner) -> void:
	dir = U.temp_dir("unfinishedboard")
	today[0] = "2026-11-23"
	var store := SaveStore.new(dir.path_join("save.json"))
	var g := GameState.new(U.daily_puzzle("2026-11-23", 0))
	g.add_elapsed(10.0)
	store.put_game(g)
	store.save_file()
	var board := Leaderboard.new(dir.path_join("leaderboard.json"))
	board.add(Leaderboard.Entry.from_game(U.solved_daily("2026-11-23", 0), "Ann", 100))
	board.save_file()
	var main: Main = await _spawn(t)
	var title: TitleScreen = main.title_screen
	t.check("unfinished on board: card shows Solved with its rank", title.card_statuses[0].text.begins_with("Solved")
		and title.card_details[0].text == "Rank #1 all-time", title.card_statuses[0].text)
	U.tap_key(KEY_1)
	await _frames(t, 1)
	t.check("unfinished on board: clicking opens that day's leaderboard, not the game",
		main.current_screen() == main.leaderboard_screen and main.leaderboard_screen.highlighted_row() == 0
		and main.game_screen.state == null)
	await _free(t, main)


## Midnight passes while a puzzle is being prepared and the thread finishes
## before the periodic day check: the finished puzzle is dropped, not opened.
func _test_generation_past_midnight(t: TestRunner) -> void:
	dir = U.temp_dir("genmidnight")
	today[0] = "2026-11-23"
	var gate := Gate.new()
	var main: Main = await _spawn(t, gate.generate)
	main.set_process(false)  # no periodic check: poll by hand
	U.tap_key(KEY_2)
	await _frames(t, 1)
	t.check("gen midnight: preparing", main.is_generating())
	today[0] = "2026-11-24"
	gate.open()
	var deadline: int = Time.get_ticks_msec() + 10000
	while main.generation.is_alive() and Time.get_ticks_msec() < deadline:
		main.poll_generation()
		await t.process_frame
	t.check("gen midnight: the old day's puzzle is not opened or saved", main.current_screen() == main.title_screen
		and main.store.dailies().is_empty() and main.game_screen.state == null)
	t.check("gen midnight: the title shows the new day, nothing preparing", main.title_screen.today == "2026-11-24"
		and main.title_screen.preparing == TitleScreen.NO_PREPARING
		and main.title_screen.card_statuses[1].text == "Not started")
	main.set_process(true)
	# Cancelled by the date change before it finishes: also nothing.
	var gate2 := Gate.new()
	main.generate_fn = gate2.generate
	U.tap_key(KEY_3)
	await _frames(t, 1)
	today[0] = "2026-11-25"
	main.check_day()
	gate2.open()
	await _await_generation(t, main)
	t.check("gen midnight: a cancel at midnight opens nothing", main.current_screen() == main.title_screen
		and main.store.dailies().is_empty() and main.title_screen.today == "2026-11-25")
	await _free(t, main)


# --- Layout ------------------------------------------------------------------------

## The project uses the "expand" aspect: a taller (or wider) window grows the
## canvas, the backgrounds fill it and the content stays centred. (A square
## 1000x1000 window gives a 1280x1280 canvas.)
func _test_expand_layout(t: TestRunner) -> void:
	t.check("layout: the project uses canvas_items + expand",
		ProjectSettings.get_setting("display/window/stretch/mode") == "canvas_items"
		and ProjectSettings.get_setting("display/window/stretch/aspect") == "expand")
	for window: Vector2i in [Vector2i(1000, 1000), Vector2i(2560, 1080)]:
		await _check_expand(t, window)


func _check_expand(t: TestRunner, window: Vector2i) -> void:
	dir = U.temp_dir("expand")
	today[0] = "2026-11-23"
	var tag: String = "layout %dx%d" % [window.x, window.y]
	var main: Main = await _spawn(t)
	var old_size: Vector2i = t.root.size
	t.root.size = window  # above Main's minimum size
	t.root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	await _frames(t, 2)
	var vis: Rect2 = t.root.get_visible_rect()
	t.check(tag + ": the canvas grows with the window", vis.size.y > 721.0 or vis.size.x > 1281.0,
		"%s root %s" % [vis, t.root.size])
	var title: TitleScreen = main.title_screen
	var cards: Rect2 = title.cards[0].get_global_rect().merge(title.cards[2].get_global_rect())
	t.check(tag + ": title background fills, cards centred", title._background.get_global_rect().encloses(vis)
		and absf(cards.get_center().x - vis.get_center().x) < 2.0 and vis.encloses(cards))
	U.tap_key(KEY_1)
	await _await_generation(t, main)
	var gs: GameScreen = main.game_screen
	var frame: Control = gs.get_node("Frame")
	t.check(tag + ": game frame centred, background fills", gs.background.get_global_rect().encloses(vis)
		and frame.get_global_rect().get_center().distance_to(vis.get_center()) < 2.0
		and vis.encloses(gs.board.get_global_rect()) and vis.encloses(gs.pad.get_global_rect()))
	_click_cell(t, gs, U.empty_cell_for(gs.state, 4))
	t.check(tag + ": clicks still land on the right cell", gs.state.selected == U.empty_cell_for(gs.state, 4))
	gs.request_back()
	gs.confirm.confirm_button.pressed.emit()
	await _frames(t, 2)
	U.tap_key(KEY_L)
	await _frames(t, 2)
	var lb: LeaderboardScreen = main.leaderboard_screen
	var block: Rect2 = (lb.keys_label.get_parent() as Control).get_global_rect()
	t.check(tag + ": leaderboard block centred vertically, background fills", main.current_screen() == lb
		and lb._background.get_global_rect().encloses(vis) and vis.encloses(block)
		and vis.encloses(lb.back_button.get_global_rect()) and block.size.y < 720.0
		and absf(block.get_center().y - vis.get_center().y) < 4.0
		and absf(lb._title.get_global_rect().get_center().x - vis.get_center().x) < 2.0, str(block))
	U.tap_key(KEY_ESCAPE)
	await _frames(t, 2)
	main._open_results(U.solved_daily("2026-11-23", 2))
	await _frames(t, 2)
	var rs: ResultsScreen = main.results_screen
	t.check(tag + ": results panel centred, background fills", rs._background.get_global_rect().encloses(vis)
		and rs._panel.get_global_rect().get_center().distance_to(vis.get_center()) < 2.0)
	rs.later_requested.emit()
	await _free(t, main)
	t.root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	t.root.size = old_size
	await _frames(t, 2)
