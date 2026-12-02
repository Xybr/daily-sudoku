extends RefCounted
## Stage 4 flow tests: the real main scene (title, game, results,
## leaderboard) driven by real input events. Every test injects "today", the
## unix clock, a fast or gated stand-in generator, and save / leaderboard
## paths in a temp directory under user://test_tmp (removed at the end), so
## the real user://save.json is never touched. The game screen's own _process
## is off and its clock reads a FakeTime.

const U := preload("res://tests/test_util.gd")
const MainScene: PackedScene = preload("res://scenes/main.tscn")
const LeaderboardScene: PackedScene = preload("res://scenes/leaderboard.tscn")


class FakeTime extends RefCounted:
	var usec: int = 1000000

	func now() -> int:
		return usec

	func advance(seconds: float) -> void:
		usec += roundi(seconds * 1000000.0)


## A generator stand-in that waits (on the generation thread) until opened
## or cancelled. Thread-safe.
class Gate extends RefCounted:
	var _mutex: Mutex = Mutex.new()
	var _open: bool = false
	var _saw_cancel: bool = false

	func open() -> void:
		_mutex.lock()
		_open = true
		_mutex.unlock()

	func is_open() -> bool:
		_mutex.lock()
		var o: bool = _open
		_mutex.unlock()
		return o

	func saw_cancel() -> bool:
		_mutex.lock()
		var c: bool = _saw_cancel
		_mutex.unlock()
		return c

	func generate(date: String, difficulty: int, token: SudokuGenerator.CancelToken) -> Puzzle:
		while not token.is_cancelled() and not is_open():
			OS.delay_msec(2)
		if token.is_cancelled():
			_mutex.lock()
			_saw_cancel = true
			_mutex.unlock()
			return null
		return U.daily_puzzle(date, difficulty)


var dir: String = ""
var today: Array[String] = ["2026-11-23"]
var now: Array[int] = [1764000000]
var ft: FakeTime


func run(t: TestRunner) -> void:
	await _test_full_flow(t)
	await _test_submit_later(t)
	await _test_past_midnight(t)
	await _test_generation_cancel(t)
	await _test_bad_files_at_start(t)
	await _test_real_generator(t)
	await _test_replay_guard(t)
	await _test_submit_recovery(t)
	await _test_midnight_generation(t)
	await _test_palette_swap(t)
	await _test_leaderboard_screen(t)
	var left: PackedStringArray = U.remove_tree(U.TEMP_ROOT)
	t.check("screens: temp files removed", left.is_empty(), ", ".join(left))


# --- Helpers -----------------------------------------------------------------

static func _fast_generate(date: String, difficulty: int, _token: SudokuGenerator.CancelToken) -> Puzzle:
	return U.daily_puzzle(date, difficulty)


func _configure(main: Main, gen: Callable) -> void:
	main.save_path = dir.path_join("save.json")
	main.leaderboard_path = dir.path_join("leaderboard.json")
	main.settings_path = dir.path_join("settings.json")
	main.today_fn = func() -> String: return today[0]
	main.now_fn = func() -> int: return now[0]
	main.generate_fn = gen if gen.is_valid() else _fast_generate


## A main scene in the tree with all seams injected, settled on the title.
func _spawn(t: TestRunner, gen: Callable = Callable()) -> Main:
	var main: Main = MainScene.instantiate()
	_configure(main, gen)
	t.root.add_child(main)
	_setup_clock(main)
	await _frames(t, 2)
	return main


func _setup_clock(main: Main) -> void:
	ft = FakeTime.new()
	main.game_screen.set_process(false)
	main.game_screen.time_source = ft.now


func _frames(t: TestRunner, n: int) -> void:
	for _i in n:
		await t.process_frame


## Seconds of wall time _await_generation() waits before failing.
const GENERATION_TIMEOUT_SECONDS: float = 10.0


## Wait until the generation thread has been joined, for at most
## GENERATION_TIMEOUT_SECONDS of wall time (a timeout is its own failure).
func _await_generation(t: TestRunner, main: Main) -> void:
	var deadline: int = Time.get_ticks_msec() + int(GENERATION_TIMEOUT_SECONDS * 1000.0)
	while main.generation.is_alive() and Time.get_ticks_msec() < deadline:
		await t.process_frame
	if main.generation.is_alive():
		t.check("generation finished within %d s" % int(GENERATION_TIMEOUT_SECONDS), false)
	await _frames(t, 2)


func _play(main: Main, seconds: float) -> void:
	ft.advance(seconds)
	main.game_screen.tick()


func _click_cell(t: TestRunner, screen: GameScreen, cell: int) -> void:
	U.click(t, screen.board.global_position + screen.board.cell_rect(cell).get_center())


## Fill every open cell but the last correctly via the state, then the last
## by a real click and key press. The game completes.
func _complete_by_input(t: TestRunner, screen: GameScreen) -> void:
	var s: GameState = screen.state
	var last: int = -1
	for i in 81:
		if not s.is_locked(i) and s.entries[i] != s.puzzle.solution[i]:
			last = i
	for i in 81:
		if i != last and not s.is_locked(i) and s.entries[i] != s.puzzle.solution[i]:
			s.click_cell(i)
			s.press_digit(s.puzzle.solution[i])
	_click_cell(t, screen, last)
	U.tap_key((KEY_0 + s.puzzle.solution[last]) as Key)


func _reload_store(main: Main) -> SaveStore:
	var store := SaveStore.new(main.save_path)
	store.load_file()
	return store


func _reload_settings(main: Main) -> Settings:
	var st := Settings.new(main.settings_path)
	st.load_file()
	return st


func _focus_owner(t: TestRunner) -> Control:
	return t.root.gui_get_focus_owner()


func _free(t: TestRunner, main: Main) -> void:
	main.queue_free()
	await _frames(t, 2)


# --- Scenarios ---------------------------------------------------------------

## Title -> generate -> play -> back (confirm) -> resume -> complete ->
## results with a typed name -> leaderboard -> title (Solved, rank) -> review.
func _test_full_flow(t: TestRunner) -> void:
	dir = U.temp_dir("flow")
	today[0] = "2026-11-23"
	var main: Main = await _spawn(t)
	var title: TitleScreen = main.title_screen
	t.check("flow: the app opens on the title", main.current_screen() == title)
	t.check("flow: title shows today's date", title.date_label.text == "Monday 23 November 2026", title.date_label.text)
	var all_new: bool = title.cards.size() == 5
	for l: Label in title.card_statuses:
		all_new = all_new and l.text == "Not started"
	t.check("flow: five cards, all Not started", all_new)
	var no_focus: bool = true
	for b: Button in title.cards + [title.leaderboard_button]:
		if b.focus_mode != Control.FOCUS_NONE:
			no_focus = false
	t.check("flow: title buttons never take focus", no_focus)
	var screen_rect := Rect2(0, 0, 1280, 720)
	var fits: bool = screen_rect.encloses(title.leaderboard_button.get_global_rect())
	for i in 3:
		var r: Rect2 = title.cards[i].get_global_rect()
		fits = fits and screen_rect.encloses(r) and r.size == UiTheme.CARD_SIZE
		if i > 0:
			fits = fits and r.position.x > title.cards[i - 1].get_global_rect().end.x
	t.check("flow: title cards and button laid out inside 1280x720, side by side", fits)

	U.click_control(t, title.cards[1])
	await _await_generation(t, main)
	var gs: GameScreen = main.game_screen
	t.check("flow: Medium generated and opened, unpaused", main.current_screen() == gs and gs.mode == GameScreen.Mode.PLAY
		and gs.state != null and gs.state.puzzle.date == "2026-11-23" and gs.state.puzzle.difficulty == 1
		and not gs.state.paused)
	t.check("flow: the new game is saved at once (generated once per day)",
		_reload_store(main).has_game("2026-11-23", 1))
	var s: GameState = gs.state
	gs.tick()
	_play(main, 5.0)
	_click_cell(t, gs, 2)
	U.tap_key((KEY_0 + U.wrong_digit(s, 2)) as Key)
	_play(main, 2.0)
	U.tap_key(KEY_ESCAPE)
	t.check("flow: Esc pauses before asking", s.paused and gs.confirm.is_open() and gs.pause_overlay.visible)
	var mid: GameState = _reload_store(main).get_game("2026-11-23", 1)
	t.check("flow: pausing for the dialog saved the time", mid != null and is_equal_approx(mid.elapsed, 7.0)
		and mid.mistakes == 1)
	_play(main, 30.0)
	t.check("flow: no time passes behind the dialog", is_equal_approx(s.elapsed, 7.0))
	U.tap_key(KEY_P)
	U.tap_key(KEY_5)
	t.check("flow: the dialog takes every key", s.paused and gs.confirm.is_open() and s.entries[2] != 5)
	U.tap_key(KEY_ESCAPE)
	t.check("flow: Esc in the dialog = Stay, which resumes", not s.paused and not gs.confirm.is_open())
	_play(main, 1.0)
	U.click_control(t, gs.back_button)
	t.check("flow: the Back button asks too", s.paused and gs.confirm.is_open())
	U.click_control(t, gs.confirm.confirm_button)
	await _frames(t, 2)
	t.check("flow: Leave returns to the title and unbinds the game", main.current_screen() == title and gs.state == null)
	# Stage 9: the status and the time are separate lines on the card.
	t.check("flow: card shows the score time so far", title.card_statuses[1].text == "In progress"
		and title.card_times[1].text == "00:38" and title.card_footers[1].text.begins_with("Resume"),
		title.card_statuses[1].text + " / " + title.card_times[1].text)
	var saved: GameState = _reload_store(main).get_game("2026-11-23", 1)
	t.check("flow: leaving saved elapsed and the move", saved != null and is_equal_approx(saved.elapsed, 8.0)
		and saved.entries[2] == U.wrong_digit(saved, 2))

	U.tap_key(KEY_2)  # keyboard opens the Medium card
	await _frames(t, 1)
	var resumed: GameState = gs.state
	t.check("flow: resume shows the same state, unpaused", main.current_screen() == gs and resumed != null
		and resumed != s and not resumed.paused and is_equal_approx(resumed.elapsed, 8.0) and resumed.mistakes == 1
		and resumed.entries == saved.entries)
	gs.tick()
	_play(main, 2.0)
	_complete_by_input(t, gs)
	t.check("flow: completed", resumed.is_complete() and gs.is_celebrating())
	t.check("flow: the finish time is recorded on the completing save",
		_reload_store(main).finished_at("2026-11-23", 1) == now[0])
	gs.finish_celebration()
	U.click_control(t, gs.solved_panel.continue_button)
	await _frames(t, 2)
	var results: ResultsScreen = main.results_screen
	t.check("flow: Continue opens the results screen", main.current_screen() == results and gs.state == null
		and not gs.visible)
	t.check("flow: results breakdown", results.breakdown.total_value.text == TimeFormat.format_time(resumed.score_seconds())
		and results.breakdown.mistakes_value.text == "+0:30")
	t.check("flow: no name to enter, nothing takes keyboard focus", _focus_owner(t) == null
		and results.find_child("NameEdit", true, false) == null)
	var before: String = JSON.stringify(main.store.get_game("2026-11-23", 1).to_dict())
	U.tap_key(KEY_3)
	t.check("flow: other keys on the results don't touch the game or switch screens",
		JSON.stringify(main.store.get_game("2026-11-23", 1).to_dict()) == before
		and main.current_screen() == results)
	U.tap_key(KEY_ENTER)
	await _frames(t, 2)
	var lb: LeaderboardScreen = main.leaderboard_screen
	t.check("flow: Enter saves and opens the leaderboard on that difficulty", main.current_screen() == lb
		and lb.difficulty == 1)
	t.check("flow: the new entry is highlighted, with a short date", lb.highlighted_row() == 0
		and (lb.row_cells[0][LeaderboardScreen.DATE_COLUMN] as Label).text == "23/11",
		(lb.row_cells[0][LeaderboardScreen.DATE_COLUMN] as Label).text)
	t.check("flow: no control keeps focus after saving", _focus_owner(t) == null)
	t.check("flow: the Medium tab shows a one-day streak", lb.streak_label.visible
		and lb.streak_label.text == "Streak: 1 in a row  ·  Best: 1", lb.streak_label.text)
	lb.select_difficulty(0)
	t.check("flow: other tabs have no streak yet", lb.streak_label.text == "Streak: none yet")
	lb.select_difficulty(1)
	var board := Leaderboard.new(main.leaderboard_path)
	board.load_file()
	var st: SaveStore = _reload_store(main)
	t.check("flow: entry and submitted flag persisted", board.entries.size() == 1
		and board.entries[0].score_s == resumed.score_seconds() and board.entries[0].finished_at == now[0]
		and st.is_submitted("2026-11-23", 1) and board.entries[0].name == "Player")
	var back_r: Rect2 = lb.back_button.get_global_rect()
	t.check("flow: leaderboard Back is a square \"<\" icon button", lb.back_button.text == ""
		and lb.back_button.icon_kind == IconButton.Icon.BACK and lb.back_button.tooltip_text == "Back"
		and is_equal_approx(back_r.size.x, back_r.size.y), str(back_r))
	U.click_control(t, lb.back_button)
	await _frames(t, 2)
	t.check("flow: back on the title, card Solved with rank", main.current_screen() == title
		and title.card_statuses[1].text == "Solved"
		and title.card_times[1].text == TimeFormat.format_time(resumed.score_seconds())
		and title.card_details[1].text == "Rank #1 all-time", title.card_details[1].text)

	U.click_control(t, title.cards[1])
	await _frames(t, 1)
	t.check("flow: a submitted solve opens the read-only review", main.current_screen() == gs
		and gs.mode == GameScreen.Mode.REVIEW and gs.review_label.visible and not gs.solved_panel.visible)
	U.tap_key(KEY_ESCAPE)
	await _frames(t, 1)
	t.check("flow: Esc leaves the review at once", main.current_screen() == title and not gs.confirm.is_open())
	# A second submission for the same daily is refused.
	main._cur_date = "2026-11-23"
	main._cur_difficulty = 1
	main._on_results_submitted()
	t.check("flow: no double submission", main.leaderboard.entries.size() == 1)
	await _free(t, main)


## Quit the solve before saving the result: the card still offers it.
func _test_submit_later(t: TestRunner) -> void:
	dir = U.temp_dir("later")
	today[0] = "2026-11-23"
	var main: Main = await _spawn(t)
	main.settings.player_name = "Zoe"
	var title: TitleScreen = main.title_screen
	U.click_control(t, title.cards[0])
	await _await_generation(t, main)
	var gs: GameScreen = main.game_screen
	gs.tick()
	_complete_by_input(t, gs)
	gs.finish_celebration()
	U.tap_key(KEY_ESCAPE)
	await _frames(t, 2)
	# Stage 6: Esc (like the Android back button) on the Solved panel is
	# Continue; Esc on the results is Later.
	t.check("later: Esc on a solved game continues to the results", main.current_screen() == main.results_screen)
	U.tap_key(KEY_ESCAPE)
	await _frames(t, 2)
	t.check("later: Esc on the results goes back to the title", main.current_screen() == title)
	t.check("later: card says the result isn't saved", title.card_statuses[0].text.begins_with("Solved")
		and title.card_details[0].text.contains("not saved"))
	U.click_control(t, title.cards[0])
	await _frames(t, 2)
	var results: ResultsScreen = main.results_screen
	t.check("later: card opens the results", main.current_screen() == results)
	U.click_control(t, results.later_button)
	await _frames(t, 2)
	t.check("later: Later returns without saving", main.current_screen() == title and main.leaderboard.entries.is_empty())
	U.tap_key(KEY_1)
	await _frames(t, 2)
	U.tap_key(KEY_ESCAPE)
	await _frames(t, 2)
	t.check("later: Esc on the results = Later", main.current_screen() == title
		and main.leaderboard.entries.is_empty())
	U.tap_key(KEY_1)
	await _frames(t, 2)
	t.check("later: results again", main.current_screen() == results)
	U.click_control(t, results.save_button)
	U.click_control(t, results.save_button)
	await _frames(t, 2)
	t.check("later: Save once (second click ignored); an older build's name is kept in the file",
		main.leaderboard.entries.size() == 1
		and main.leaderboard.entries[0].name == "Zoe" and main.current_screen() == main.leaderboard_screen)
	U.tap_key(KEY_ESCAPE)
	await _frames(t, 2)
	U.click_control(t, title.cards[0])
	await _frames(t, 1)
	t.check("later: now the card opens the review", main.current_screen() == gs and gs.mode == GameScreen.Mode.REVIEW)
	await _free(t, main)


## A puzzle keeps its own date; earlier unfinished ones stay reachable.
func _test_past_midnight(t: TestRunner) -> void:
	dir = U.temp_dir("midnight")
	today[0] = "2026-11-23"
	var main: Main = await _spawn(t)
	var title: TitleScreen = main.title_screen
	U.click_control(t, title.cards[2])
	await _await_generation(t, main)
	var gs: GameScreen = main.game_screen
	gs.tick()
	_play(main, 3.0)
	U.tap_key(KEY_ESCAPE)
	U.click_control(t, gs.confirm.confirm_button)
	await _frames(t, 2)
	today[0] = "2026-11-24"
	main._process(Main.DAY_CHECK_SECONDS + 0.1)  # the title's periodic date check
	await _frames(t, 2)
	t.check("midnight: an open title rolls over to the new day", title.today == "2026-11-24"
		and title.date_label.text == "Tuesday 24 November 2026" and title.card_statuses[2].text == "Not started")
	t.check("midnight: yesterday's unfinished puzzle is listed", title.earlier_buttons.size() == 1
		and title.earlier_buttons[0].text.contains("Hard") and title.earlier_buttons[0].text.contains("Mon 23 Nov"),
		"" if title.earlier_buttons.is_empty() else title.earlier_buttons[0].text)
	U.click_control(t, title.earlier_buttons[0])
	await _frames(t, 1)
	var s: GameState = gs.state
	t.check("midnight: it resumes with its own date", main.current_screen() == gs and s.puzzle.date == "2026-11-23"
		and s.puzzle.difficulty == 2 and is_equal_approx(s.elapsed, 3.0))
	today[0] = "2026-11-25"  # another midnight while playing
	gs.tick()
	_complete_by_input(t, gs)
	gs.finish_celebration()
	U.click_control(t, gs.solved_panel.continue_button)
	await _frames(t, 2)
	U.tap_key(KEY_ENTER)
	await _frames(t, 2)
	var lb: LeaderboardScreen = main.leaderboard_screen
	t.check("midnight: the result is filed under the puzzle's date", main.leaderboard.entries.size() == 1
		and main.leaderboard.entries[0].date == "2026-11-23" and lb.difficulty == 2 and lb.highlighted_row() == 0)
	t.check("midnight: save record stays on the puzzle's date", _reload_store(main).is_submitted("2026-11-23", 2)
		and not _reload_store(main).has_game("2026-11-25", 2))
	U.click_control(t, lb.back_button)
	await _frames(t, 2)
	t.check("midnight: back on today's title, nothing left to finish", title.today == "2026-11-25"
		and title.earlier_buttons.is_empty())
	await _free(t, main)


## Preparing state, cancelling (Esc, clicking the card, leaderboard), and
## quitting while a puzzle is being generated.
func _test_generation_cancel(t: TestRunner) -> void:
	dir = U.temp_dir("generation")
	today[0] = "2026-11-23"
	var gate := Gate.new()
	var main: Main = await _spawn(t, gate.generate)
	var title: TitleScreen = main.title_screen
	U.click_control(t, title.cards[2])
	await _frames(t, 2)
	t.check("gen: the card shows Preparing", main.is_generating() and title.preparing == 2
		and title.card_statuses[2].text == "Preparing puzzle…")
	t.check("gen: other cards disabled while preparing", title.cards[0].disabled and title.cards[1].disabled
		and not title.cards[2].disabled)
	U.click_control(t, title.cards[0])
	U.tap_key(KEY_2)
	t.check("gen: other cards can't start a second generation", title.preparing == 2 and main.generating_difficulty() == 2)
	U.tap_key(KEY_ESCAPE)
	t.check("gen: Esc cancels at once (UI not blocked)", not main.is_generating()
		and title.preparing == TitleScreen.NO_PREPARING and not title.cards[0].disabled)
	await _await_generation(t, main)
	t.check("gen: the cancelled thread stopped and was joined", gate.saw_cancel() and not main.generation.is_alive()
		and main.current_screen() == title and not main.store.has_game("2026-11-23", 2))

	var gate2 := Gate.new()
	main.generate_fn = gate2.generate
	U.tap_key(KEY_3)
	await _frames(t, 1)
	U.click_control(t, title.cards[2])
	await _await_generation(t, main)
	t.check("gen: clicking the preparing card cancels", gate2.saw_cancel() and title.preparing == -1
		and main.current_screen() == title)

	var gate3 := Gate.new()
	main.generate_fn = gate3.generate
	U.tap_key(KEY_2)
	U.tap_key(KEY_L)
	await _await_generation(t, main)
	t.check("gen: opening the leaderboard cancels", gate3.saw_cancel()
		and main.current_screen() == main.leaderboard_screen)
	U.tap_key(KEY_ESCAPE)
	await _frames(t, 2)

	var gate4 := Gate.new()
	main.generate_fn = gate4.generate
	U.tap_key(KEY_3)
	await _frames(t, 3)
	t.check("gen: still preparing while the generator runs", main.is_generating() and title.preparing == 2)
	gate4.open()
	await _await_generation(t, main)
	t.check("gen: when ready the game opens", main.current_screen() == main.game_screen
		and main.game_screen.state.puzzle.difficulty == 2)
	main.game_screen.request_back()
	main.game_screen.confirm.confirm_button.pressed.emit()
	await _frames(t, 2)

	var gate5 := Gate.new()
	main.generate_fn = gate5.generate
	U.tap_key(KEY_1)
	await _frames(t, 2)
	var job: GenerationJob = main.generation
	t.check("gen: generating before quit", job.is_busy())
	await _free(t, main)
	t.check("gen: quitting mid-generation cancels and joins the thread", gate5.saw_cancel()
		and not job.is_alive())


## Corrupt save and leaderboard files at launch: backed up, fresh start.
func _test_bad_files_at_start(t: TestRunner) -> void:
	dir = U.temp_dir("badstart")
	today[0] = "2026-11-23"
	U.write_text(dir.path_join("save.json"), "{\"version\": 1, \"games\": [{")
	U.write_text(dir.path_join("leaderboard.json"), "{\"version\": 99}")
	var main: Main = MainScene.instantiate()
	_configure(main, Callable())
	t.quietly(func() -> void: t.root.add_child(main))
	_setup_clock(main)
	await _frames(t, 2)
	t.check("bad start: opens on the title with nothing started", main.current_screen() == main.title_screen
		and main.title_screen.card_statuses[0].text == "Not started")
	t.check("bad start: bad files kept as .bad", FileAccess.file_exists(dir.path_join("save.json.bad"))
		and FileAccess.file_exists(dir.path_join("leaderboard.json.bad")))
	U.click_control(t, main.title_screen.cards[0])
	await _await_generation(t, main)
	t.check("bad start: the next save writes a good file", _reload_store(main).load_status == JsonFile.Status.OK)
	await _free(t, main)


## Main's default generator on the thread (Easy: a few ms).
func _test_real_generator(t: TestRunner) -> void:
	dir = U.temp_dir("realgen")
	today[0] = "2026-11-23"
	var main: Main = await _spawn(t, Main._generate_daily)
	U.tap_key(KEY_1)
	await _await_generation(t, main)
	var g: GameState = main.game_screen.state
	var expected: Puzzle = SudokuGenerator.generate_daily("2026-11-23", Daily.Difficulty.EASY)
	t.check("real gen: the real daily puzzle is generated on the thread and opened", g != null
		and g.puzzle.date == "2026-11-23" and g.puzzle.givens == expected.givens and g.puzzle.exact)
	var cached: GameState = _reload_store(main).get_game("2026-11-23", 0)
	t.check("real gen: cached in the save", cached != null and cached.puzzle.givens == expected.givens)
	await _free(t, main)


func _test_leaderboard_screen(t: TestRunner) -> void:
	dir = U.temp_dir("lbscreen")
	var board := Leaderboard.new(dir.path_join("b.json"))
	var made: Array[Leaderboard.Entry] = []
	for i in 12:  # one per day, 12 Nov .. 23 Nov
		var e := Leaderboard.Entry.new()
		e.name = "P%02d" % i
		e.date = Daily.add_days("2026-11-12", i)
		e.difficulty = 1
		e.score_s = 100 + i
		e.elapsed_s = 100 + i
		e.finished_at = i
		board.add(e)
		made.append(e)
	var old := Leaderboard.Entry.new()
	old.name = "Old"
	old.date = "2026-11-11"
	old.difficulty = 1
	old.score_s = 50
	old.elapsed_s = 50
	board.add(old)
	var screen: LeaderboardScreen = LeaderboardScene.instantiate()
	t.root.add_child(screen)
	var backs: Array[int] = [0]
	screen.back_requested.connect(func() -> void: backs[0] += 1)
	screen.show_board(board, "2026-11-23", 1, made[11])
	await _frames(t, 2)
	var visible_rows: int = 0
	for r in screen.rows:
		if r.visible:
			visible_rows += 1
	t.check("lb screen: one list per difficulty, best first, top 10 across days", visible_rows == 10
		and screen.shown.size() == 10 and screen.shown[0] == old and screen.shown[1] == made[0])
	# Stage 9: no shown row has a penalty, so the table is #, Date, Time only
	# (Score equals Time; the penalty columns would be all zeros).
	t.check("lb screen: without penalties the columns are #, date and the time (no name)",
		screen.is_clean() and screen._header_cells[1].text == "Date" and screen._header_cells[2].text == "Time"
		and screen.column_shown(0) and screen.column_shown(1) and screen.column_shown(2)
		and not screen.column_shown(3) and not screen.column_shown(4) and not screen.column_shown(5)
		and not screen.column_shown(LeaderboardScreen.PENALTY_COLUMN)
		and not LeaderboardScreen.COLUMN_TITLES.has("Name")
		and (screen.row_cells[0][LeaderboardScreen.DATE_COLUMN] as Label).text == "11/11"
		and (screen.row_cells[1][2] as Label).text == "01:40")
	t.check("lb screen: a result below the top 10 gets a footer with its rank and date",
		screen.highlighted_row() == -1 and screen.footer_label.visible
		and screen.footer_label.text == "Your result: #13  ·  23/11  ·  01:51", screen.footer_label.text)
	var table_bottom: float = screen.footer_label.get_global_rect().end.y
	t.check("lb screen: ten rows and the footer fit in 720 px", table_bottom < 712.0
		and screen.rows[0].get_global_rect().position.y > screen.streak_label.get_global_rect().end.y,
		str(table_bottom))
	t.check("lb screen: no day stepper or all-time toggle", screen.find_child("PrevButton", true, false) == null
		and screen.find_child("AllTimeButton", true, false) == null)
	screen.show_board(board, "2026-11-23", 1, made[2])
	var hl_box := screen.rows[3].get_theme_stylebox(&"panel") as StyleBoxFlat
	t.check("lb screen: the highlighted entry's row", screen.highlighted_row() == 3
		and not screen.footer_label.visible
		and hl_box.bg_color == UiTheme.row_highlight_color(UiTheme.palette.difficulty_accent(1))
		and hl_box.border_width_left == UiTheme.ROW_HIGHLIGHT_BAR
		and hl_box.border_color == UiTheme.palette.difficulty_accent(1))
	t.check("lb screen: a result from another year shows its year",
		Daily.numeric_date("2025-12-31", "2026-11-23") == "31/12/25" and Daily.numeric_date("2026-01-02", "2026-11-23") == "2/1")
	U.click_control(t, screen.tab_buttons[0])
	t.check("lb screen: Easy tab, empty state text", screen.difficulty == 0 and screen.shown.is_empty()
		and screen.empty_label.visible and screen.empty_label.text == "No Easy results yet.", screen.empty_label.text)
	U.tap_key(KEY_2)
	t.check("lb screen: key 2 -> Medium", screen.difficulty == 1 and screen.shown.size() == 10)
	U.tap_key(KEY_LEFT)
	U.tap_key(KEY_A)
	t.check("lb screen: Left and A do nothing now", screen.difficulty == 1)
	U.tap_key(KEY_ESCAPE)
	t.check("lb screen: Esc asks to go back", backs[0] == 1)
	var pen := Leaderboard.Entry.new()
	pen.name = "Pen"
	pen.date = "2026-11-10"
	pen.difficulty = 1
	pen.elapsed_s = 15
	pen.mistakes = 1
	pen.score_s = 45
	board.add(pen)
	screen.refresh()
	t.check("lb screen: with a penalty shown the columns are #, date, score, time, mistakes, hints",
		not screen.is_clean() and screen._header_cells[2].text == "Score" and screen.column_shown(3)
		and screen.column_shown(4) and screen.column_shown(5) and screen.shown[0] == pen
		and (screen.row_cells[0][4] as Label).text == "1" and (screen.row_cells[0][2] as Label).text == "00:45"
		and (screen.row_cells[0][3] as Label).text == "00:15")
	screen.queue_free()
	await _frames(t, 1)


## Solve, submit, then move the OS clock: a submitted daily can't be
## generated and played again once its save record is gone.
func _test_replay_guard(t: TestRunner) -> void:
	dir = U.temp_dir("replay")
	today[0] = "2026-11-23"
	var main: Main = await _spawn(t)
	U.tap_key(KEY_1)
	await _await_generation(t, main)
	main.game_screen.tick()
	_play(main, 4.0)
	_complete_by_input(t, main.game_screen)
	main.game_screen.finish_celebration()
	main.game_screen.solved_panel.continue_button.pressed.emit()
	await _frames(t, 2)
	U.tap_key(KEY_ENTER)
	await _frames(t, 2)
	t.check("replay: submitted once", main.leaderboard.entries.size() == 1)
	await _free(t, main)
	# The OS clock jumps 31 days ahead: launching prunes the record...
	today[0] = "2026-12-24"
	main = await _spawn(t)
	await _free(t, main)
	t.check("replay: the forward clock pruned the save record",
		not _reload_store_at(dir.path_join("save.json")).has_game("2026-11-23", 0))
	# ...and back again.
	today[0] = "2026-11-23"
	main = await _spawn(t)
	var title: TitleScreen = main.title_screen
	t.check("replay: the card still shows Solved with its rank", title.card_statuses[0].text.begins_with("Solved")
		and title.card_details[0].text == "Rank #1 all-time", title.card_statuses[0].text)
	U.tap_key(KEY_1)
	await _frames(t, 2)
	t.check("replay: clicking it opens that day's leaderboard, no generation", not main.generation.is_alive()
		and main.current_screen() == main.leaderboard_screen and main.leaderboard_screen.highlighted_row() == 0
		and main.leaderboard_screen.difficulty == 0)
	t.check("replay: still exactly one entry", main.leaderboard.entries.size() == 1
		and not main.store.has_game("2026-11-23", 0))
	await _free(t, main)
	# A lost save file behaves the same.
	DirAccess.remove_absolute(dir.path_join("save.json"))
	main = await _spawn(t)
	U.click_control(t, main.title_screen.cards[0])
	await _frames(t, 2)
	t.check("replay: a lost save can't replay either", not main.generation.is_alive()
		and main.current_screen() == main.leaderboard_screen and main.leaderboard.entries.size() == 1)
	await _free(t, main)


func _reload_store_at(path: String) -> SaveStore:
	var store := SaveStore.new(path)
	store.load_file()
	return store


## The leaderboard got the entry but the save didn't (a crash in between), or
## the leaderboard couldn't be written: never a second entry, never lost.
func _test_submit_recovery(t: TestRunner) -> void:
	dir = U.temp_dir("recovery")
	today[0] = "2026-11-23"
	var main: Main = await _spawn(t)
	U.tap_key(KEY_2)
	await _await_generation(t, main)
	main.game_screen.tick()
	_complete_by_input(t, main.game_screen)
	main.game_screen.finish_celebration()
	main.game_screen.solved_panel.continue_button.pressed.emit()
	await _frames(t, 2)
	var results: ResultsScreen = main.results_screen
	# The leaderboard can't be written: say so, stay, allow a retry.
	var good_path: String = main.leaderboard.path
	U.write_text(dir.path_join("blocker"), "a file where a directory should be")
	main.leaderboard.path = dir.path_join("blocker/leaderboard.json")
	t.quietly(func() -> void: U.tap_key(KEY_ENTER))
	await _frames(t, 1)
	t.check("recovery: a failed leaderboard write keeps the results up with a message",
		main.current_screen() == results and results.error_label.visible and not results.save_button.disabled
		and main.leaderboard.entries.is_empty() and not main.store.is_submitted("2026-11-23", 1))
	main.leaderboard.path = good_path
	# The crash case: an earlier attempt reached the leaderboard file but not
	# the save.
	var game: GameState = main.store.get_game("2026-11-23", 1)
	var earlier: Leaderboard.Entry = Leaderboard.Entry.from_game(game, "Ann",
		main.store.finished_at("2026-11-23", 1))
	main.leaderboard.add(earlier)
	main.leaderboard.save_file()
	U.tap_key(KEY_ENTER)  # Enter submits even when the field isn't being edited
	await _frames(t, 2)
	t.check("recovery: retry after a half-finished save -> exactly one entry, marked submitted",
		main.current_screen() == main.leaderboard_screen and main.leaderboard.entries.size() == 1
		and main.leaderboard_screen.highlight == earlier and _reload_store(main).is_submitted("2026-11-23", 1))
	await _free(t, main)
	# Same crash, then a relaunch: the card treats the daily as submitted.
	var rec_path: String = dir.path_join("save.json")
	var data: Dictionary = JSON.parse_string(U.read_text(rec_path))
	for r: Dictionary in data["games"]:
		r["submitted"] = false
	U.write_text(rec_path, JSON.stringify(data))
	main = await _spawn(t)
	t.check("recovery: after a relaunch the card is Solved with its rank",
		main.title_screen.card_details[1].text == "Rank #1 all-time", main.title_screen.card_details[1].text)
	U.tap_key(KEY_2)
	await _frames(t, 1)
	t.check("recovery: and opens the review, never the results", main.current_screen() == main.game_screen
		and main.game_screen.mode == GameScreen.Mode.REVIEW and main.leaderboard.entries.size() == 1
		and main.store.is_submitted("2026-11-23", 1))
	await _free(t, main)


## Midnight while a puzzle is being prepared.
func _test_midnight_generation(t: TestRunner) -> void:
	dir = U.temp_dir("midgen")
	today[0] = "2026-11-23"
	var gate := Gate.new()
	var main: Main = await _spawn(t, gate.generate)
	var title: TitleScreen = main.title_screen
	U.tap_key(KEY_3)
	await _frames(t, 1)
	t.check("midgen: preparing", main.is_generating())
	today[0] = "2026-11-24"
	main.check_day()
	t.check("midgen: the date change cancels yesterday's preparation", not main.is_generating()
		and title.today == "2026-11-24" and title.preparing == TitleScreen.NO_PREPARING
		and not title.cards[0].disabled)
	await _await_generation(t, main)
	t.check("midgen: nothing opened or saved for the old day", gate.saw_cancel()
		and main.current_screen() == title and main.store.dailies().is_empty())
	today[0] = "2026-11-25"  # midnight again, before the periodic check
	U.tap_key(KEY_1)
	await _frames(t, 1)
	t.check("midgen: a card click re-checks the day first (no stale start)", not main.generation.is_alive()
		and title.today == "2026-11-25" and title.card_statuses[0].text == "Not started")
	await _free(t, main)


## Swapping the palette re-themes every screen: afterwards no override
## (font colours, StyleBoxFlat colours, ColorRect colours) still holds a
## colour of the old palette.
func _test_palette_swap(t: TestRunner) -> void:
	dir = U.temp_dir("palette")
	today[0] = "2026-11-23"
	var main: Main = await _spawn(t)
	U.tap_key(KEY_1)
	await _await_generation(t, main)
	main.leaderboard_screen.show_board(main.leaderboard, today[0], 0)
	var light: Palette = Palette.light()
	var old_colors: Dictionary = {}
	var swapped := Palette.new()
	var i: int = 0
	for prop: Dictionary in light.get_property_list():
		if prop["type"] == TYPE_COLOR and prop["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			old_colors[light.get(prop["name"])] = prop["name"]
	for prop: Dictionary in light.get_property_list():
		if prop["type"] == TYPE_COLOR and prop["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			i += 1
			var c := Color(0.013 * i, 0.47, 0.29, 1.0)
			while old_colors.has(c):
				c.b += 0.001
			swapped.set(prop["name"], c)
	UiTheme.set_palette(swapped)
	var stale: Array[String] = []
	_collect_stale(main, old_colors, stale)
	UiTheme.set_palette(Palette.light())
	t.check("palette: every screen re-themed (no old colour left)", stale.is_empty(), str(stale.slice(0, 6)))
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
