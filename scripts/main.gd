class_name Main
extends Control
## Main scene: the screen switcher (Title, Game, Results, Leaderboard) and the
## daily flow. Owns the SaveStore, the Leaderboard and the GenerationJob. The
## app always opens on the title screen. One player per machine (no
## profiles).
##
## Flow (PLAN.md "Daily flow, saving, leaderboard"):
## - Title card, Not started (today only): generate the puzzle on a thread
##   (GenerationJob) behind the card's "Preparing puzzle…" state; clicking the
##   card again, Esc, opening the leaderboard, the date changing, or quitting
##   cancels it. The new game is saved at once, so each daily is generated
##   only once.
## - A daily already on the leaderboard is never generated or played again,
##   even if its save record is gone (lost, reset, or pruned after the OS
##   clock moved): its card shows Solved and opens that day's leaderboard.
## - In progress: resume (unpaused) from the save.
## - Solved, result not submitted: the results screen. Submitted: REVIEW.
## - GameScreen.save_requested writes the bound game to the save (and the
##   finish time, the first time it is seen complete). Back returns to the
##   title; Continue on the Solved panel opens the results screen.
## - Results -> Save: the finish time is made durable first, then the entry
##   goes to the leaderboard (once per daily: Leaderboard.add() refuses a
##   second), and only once that file is written is the daily marked
##   submitted. The leaderboard then opens on that day and difficulty with the
##   new entry highlighted.
## - Past midnight: a game keeps its puzzle's date. The title shows today's
##   three dailies plus earlier ones still unfinished (or unsubmitted), and
##   re-reads today's date whenever it is shown, before acting on a card, and
##   every DAY_CHECK_SECONDS while it is up.
##
## - Settings (player name, sound, vibration, theme) live in their own file
##   and are loaded first, before any screen exists, so a corrupt save can't
##   reset them. An older settings file is migrated and written back once.
## - Light / dark theme: the Theme setting, System by default, follows the
##   OS (DisplayServer.is_dark_mode(); light where the OS has no dark mode).
##   It is read before any screen exists, so the first frame is already
##   right, and again whenever the OS reports a theme change and when the
##   app returns to the foreground; Light / Dark fix it.
## - Settings panel (Stage 10): the title's gear (or S) and the game's pause
##   cover open it. Opening it in a game first pauses a game being timed (the
##   board is hidden and the clock stops; closing resumes only a game it
##   paused), and opening it from the title cancels a puzzle being prepared,
##   so a game can never start under it. Each change applies at once
##   (Feedback, theme) and is saved. Done, Esc, the back button and a click
##   outside close it; while open it takes every key.
## - Feel (Stage 10): a Feedback node (sounds, haptics) made before the
##   screens; screen changes fade the new screen in (TRANSITION_SECONDS;
##   any key or click finishes the fade at once; visibility, and so
##   current_screen(), switches immediately).
##
## - Phones (PLAN.md "Phones"): the window's shape picks the layout
##   (ScreenLayout: landscape when width >= height, else portrait). Main
##   switches the root's content_scale_size between the two design canvases
##   (1280x720 / 540x960) and hands every screen the ScreenLayout (with the
##   touch flag and the safe-area insets) whenever the window size changes.
##   Only the layout moves: the game, its selection, highlight, pause and
##   clock are untouched. The Android back button (go_back()) acts like the
##   current screen's Back; on the title it quits.
##
## Test seams (set before the node enters the tree): save_path,
## leaderboard_path, settings_path, today_fn, now_fn, generate_fn, touch_fn, key_hints_fn,
## settle_layout,
## safe_area_fn, quit_fn, dark_mode_fn; after: feedback's mobile_fn,
## vibrate_fn and now_fn.

const TitleScene: PackedScene = preload("res://scenes/title.tscn")
const GameScene: PackedScene = preload("res://scenes/game.tscn")
const ResultsScene: PackedScene = preload("res://scenes/results.tscn")
const LeaderboardScene: PackedScene = preload("res://scenes/leaderboard.tscn")

## Earlier unfinished dailies listed on the title, at most.
const MAX_EARLIER_SHOWN: int = 3
## How often the title re-reads today's date while it is shown.
const DAY_CHECK_SECONDS: float = 1.0
## Shown on the title when a save file exists but couldn't be read.
const IO_WARNING: String = "Couldn't read your saved files — progress won't be saved this session."
## Smallest window size. Square, so a desktop window can be made narrower
## than it is tall (the portrait layout); a 480 x 480 window still shows the
## landscape layout, scaled down.
const MIN_WINDOW_SIZE: Vector2i = Vector2i(480, 480)
## Most of the usable screen a scaled-up HiDPI window may take.
const HIDPI_SCREEN_SHARE: float = 0.9

var save_path: String = SaveStore.DEFAULT_PATH
var leaderboard_path: String = Leaderboard.DEFAULT_PATH
var settings_path: String = Settings.DEFAULT_PATH
## Returns today's local date as "YYYY-MM-DD".
var today_fn: Callable = _system_today
## Returns the current unix time in whole seconds.
var now_fn: Callable = _system_now
## (date: String, difficulty: int, cancel: SudokuGenerator.CancelToken) ->
## Puzzle. Runs on the generation thread; must touch no nodes.
var generate_fn: Callable = _generate_daily
## Returns whether the device has a touchscreen (touch sizes in landscape,
## "Tap" wording).
var touch_fn: Callable = _system_touch
## Returns whether to show the lines that only list keyboard keys (not on
## phones and tablets; a touchscreen laptop keeps them).
var key_hints_fn: Callable = _system_key_hints
## Re-run update_layout() one frame after a resize and on resume, so the
## safe area settles after a rotation (phones and tablets).
var settle_layout: bool = OS.has_feature("mobile")
## Returns the display safe area in window pixels (Rect2i() = all of it).
var safe_area_fn: Callable = _system_safe_area
## Quits the app (the back button on the title).
var quit_fn: Callable = _system_quit
## Returns whether the OS is in dark mode (see apply_system_theme()).
var dark_mode_fn: Callable = _system_dark_mode
## The layout every screen is using (see update_layout()).
var layout: ScreenLayout

var settings: Settings
var store: SaveStore
var leaderboard: Leaderboard
var generation: GenerationJob = GenerationJob.new()
var title_screen: TitleScreen
var game_screen: GameScreen
var results_screen: ResultsScreen
var leaderboard_screen: LeaderboardScreen
## Sounds and haptics (Stage 10).
var feedback: Feedback
## Sound, Vibration and Theme (above every screen).
var settings_panel: SettingsPanel
## The background (base colour, glow, grid) behind every screen.
var backdrop: Backdrop
## The date the title shows.
var today: String = ""

var _screens: Array[Control] = []
## The daily shown on the game or results screen.
var _cur_date: String = ""
var _cur_difficulty: int = -1
var _day_check: float = 0.0
## update_layout() is running (changing the content scale resizes the root
## again).
var _updating_layout: bool = false
## Tab the leaderboard opens on from the title.
var _board_difficulty: int = Daily.Difficulty.EASY
## The screen fade-in running (see _show()).
var _transition: Tween
## The Settings panel paused the game (closing it resumes the game).
var _settings_paused_game: bool = false


func _ready() -> void:
	# Settings and theme first: the screens' _ready already draws in the
	# chosen theme.
	settings = Settings.new(settings_path)
	settings.load_file()
	if settings.load_status == JsonFile.Status.MIGRATED:
		settings.save_file()  # upgraded once (the original is kept as .v1.bak)
	apply_system_theme()
	if DisplayServer.is_dark_mode_supported():
		DisplayServer.set_system_theme_change_callback(apply_system_theme)
	feedback = Feedback.new()
	feedback.name = "Feedback"
	add_child(feedback)
	_apply_feedback_settings()
	var window: Window = get_window()
	if window != null and window == get_tree().root and not OS.has_feature("mobile"):
		window.min_size = MIN_WINDOW_SIZE
		_fit_hidpi_window(window)
	today = today_fn.call()
	store = SaveStore.new(save_path)
	store.load_file()
	if store.legacy_player_name != "":
		# Move the name out of an older save.json. The save keeps writing it
		# until settings.json is known to hold a name, so it is never lost.
		if settings.player_name == "":
			settings.player_name = store.legacy_player_name
			if settings.save_file():
				store.legacy_player_name = ""
		elif settings.load_status != JsonFile.Status.MISSING:
			store.legacy_player_name = ""  # settings.json already has its own name
	if store.prune(today) > 0:
		store.save_file()
	leaderboard = Leaderboard.new(leaderboard_path)
	leaderboard.load_file()

	title_screen = TitleScene.instantiate()
	game_screen = GameScene.instantiate()
	results_screen = ResultsScene.instantiate()
	leaderboard_screen = LeaderboardScene.instantiate()
	_screens = [title_screen, game_screen, results_screen, leaderboard_screen]
	# One backdrop behind every screen (it doesn't blink on a screen change;
	# the game screen gets the glow without the grid).
	backdrop = Backdrop.new()
	backdrop.name = "Backdrop"
	backdrop.draw_base = true
	add_child(backdrop)
	for screen in _screens:
		screen.visible = false
		add_child(screen)
		screen.show_own_background(false)
	settings_panel = SettingsPanel.new()
	settings_panel.name = "SettingsPanel"
	add_child(settings_panel)  # above every screen
	settings_panel.changed.connect(_on_settings_changed)
	settings_panel.closed.connect(_on_settings_closed)
	title_screen.settings_requested.connect(open_settings)
	game_screen.settings_requested.connect(open_settings)
	title_screen.card_pressed.connect(_on_card_pressed)
	title_screen.leaderboard_pressed.connect(_on_title_leaderboard)
	title_screen.cancel_requested.connect(cancel_generation)
	game_screen.save_requested.connect(_on_save_requested)
	game_screen.back_requested.connect(_on_game_back)
	game_screen.continue_requested.connect(_on_game_continue)
	results_screen.submitted.connect(_on_results_submitted)
	results_screen.later_requested.connect(show_title)
	leaderboard_screen.back_requested.connect(show_title)
	if store.read_only or leaderboard.read_only or settings.read_only:
		title_screen.set_warning(IO_WARNING)
	get_viewport().size_changed.connect(_on_size_changed)
	update_layout()
	show_title()


func _process(delta: float) -> void:
	poll_generation()
	if title_screen.visible:
		_day_check += delta
		if _day_check >= DAY_CHECK_SECONDS:
			_day_check = 0.0
			check_day()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		generation.stop()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		go_back()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_on_size_changed()
		apply_system_theme()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		apply_system_theme()


func _exit_tree() -> void:
	generation.stop()
	if DisplayServer.is_dark_mode_supported():
		DisplayServer.set_system_theme_change_callback(Callable())


# --- Settings --------------------------------------------------------------------

## Match the palette to the Theme setting: the OS light / dark mode
## (dark_mode_fn) for System, else Light or Dark. Every screen re-themes
## when it changes; nothing happens when it already matches.
func apply_system_theme() -> void:
	var dark: bool
	if settings != null and settings.theme != Settings.ThemeMode.SYSTEM:
		dark = settings.theme == Settings.ThemeMode.DARK
	else:
		dark = dark_mode_fn.call()
	if UiTheme.palette.is_dark != dark:
		UiTheme.set_palette(Palette.dark() if dark else Palette.light())


func _apply_feedback_settings() -> void:
	feedback.sound_enabled = settings.sound
	feedback.vibration_enabled = settings.vibration


## Open the Settings panel over the current screen (see the class docs).
func open_settings() -> void:
	if settings_panel.is_open():
		return
	finish_transition()
	_settings_paused_game = false
	var screen: Control = current_screen()
	if screen == title_screen:
		cancel_generation()  # a puzzle must not open under the panel
	elif screen == game_screen:
		_settings_paused_game = game_screen.pause_for_panel()
		game_screen.set_covered(true)
	settings_panel.open(settings.sound, settings.vibration, settings.theme, feedback.can_vibrate_here())


func _on_settings_changed() -> void:
	settings.sound = settings_panel.sound
	settings.vibration = settings_panel.vibration
	settings.theme = settings_panel.theme_mode
	_apply_feedback_settings()
	apply_system_theme()
	settings.save_file()  # a read-only file refuses quietly; a failed write warns


func _on_settings_closed() -> void:
	game_screen.set_covered(false)
	if _settings_paused_game and current_screen() == game_screen:
		game_screen.resume_from_panel()
	_settings_paused_game = false


## Any key or click finishes a screen fade-in (the input still acts). (The
## Settings panel takes its keys in its own _input, which runs before this
## one and every screen's.)
func _input(event: InputEvent) -> void:
	if is_transitioning() and event.is_pressed() and (event is InputEventKey or event is InputEventMouseButton
			or event is InputEventScreenTouch):
		finish_transition()


static func _system_dark_mode() -> bool:
	return DisplayServer.is_dark_mode_supported() and DisplayServer.is_dark_mode()


# --- Layout (orientation, touch, safe area) --------------------------------------

## Pick the layout for the window's current shape, switch the root's design
## canvas to match, and give every screen the new layout (only when it
## changed). Called on every window resize; never touches a game.
func update_layout() -> void:
	if _updating_layout or title_screen == null:
		return
	_updating_layout = true
	var window: Window = get_window()
	var window_size: Vector2i = window.size
	var mode: ScreenLayout.Mode = ScreenLayout.orientation_for(window_size)
	var design: Vector2i = ScreenLayout.design_size(mode)
	if window == get_tree().root and window.content_scale_size != design:
		window.content_scale_size = design
	var canvas: Vector2 = get_viewport().get_visible_rect().size
	var insets: Vector4 = ScreenLayout.insets_for(window_size, canvas, safe_area_fn.call())
	var next := ScreenLayout.new(mode, touch_fn.call(), insets, key_hints_fn.call())
	if layout == null or not next.equals(layout):
		layout = next
		title_screen.apply_layout(layout)
		game_screen.apply_layout(layout)
		results_screen.apply_layout(layout)
		leaderboard_screen.apply_layout(layout)
		settings_panel.apply_layout(layout)
	_updating_layout = false


func _on_size_changed() -> void:
	if title_screen == null:
		return
	update_layout()
	if settle_layout and not get_tree().process_frame.is_connected(update_layout):
		get_tree().process_frame.connect(update_layout, CONNECT_ONE_SHOT)


## The Android back button: the current screen's go_back() (the same one Esc
## uses). Game: Stay on the dialog, Continue on a solved game, else the Back
## flow; results: Later; leaderboard: the title; title: cancel a puzzle being
## prepared, else quit.
func go_back() -> void:
	if settings_panel.is_open():
		settings_panel.close()
		return
	var screen: Control = current_screen()
	if screen == title_screen:
		if not title_screen.go_back():
			generation.stop()
			quit_fn.call()
	elif screen == game_screen:
		game_screen.go_back()
	elif screen == results_screen:
		results_screen.go_back()
	elif screen == leaderboard_screen:
		leaderboard_screen.go_back()


# --- Screens -------------------------------------------------------------------

## The visible screen.
func current_screen() -> Control:
	for screen in _screens:
		if screen.visible:
			return screen
	return null


## Make `screen` the visible one. A different screen than before fades in
## over UiTheme.TRANSITION_SECONDS (real time; never blocks input, and any
## key or click finishes it).
func _show(screen: Control) -> void:
	var before: Control = current_screen()
	for s in _screens:
		s.visible = s == screen
	if screen != before and before != null:
		_start_transition(screen)
	elif not is_transitioning():
		backdrop.pattern_alpha = _pattern_for(screen)


## The backdrop's grid: on everywhere but the game screen.
func _pattern_for(screen: Control) -> float:
	return 0.0 if screen == game_screen else 1.0


func _start_transition(screen: Control) -> void:
	var grid_from: float = backdrop.pattern_alpha
	finish_transition()
	backdrop.pattern_alpha = grid_from
	var seconds: float = UiTheme.motion(UiTheme.TRANSITION_SECONDS)
	if seconds <= 0.0 or not is_inside_tree():
		backdrop.pattern_alpha = _pattern_for(screen)
		return
	screen.modulate.a = 0.0
	_transition = create_tween()
	_transition.set_parallel(true)
	_transition.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_transition.tween_property(screen, ^"modulate:a", 1.0, seconds)
	_transition.tween_property(backdrop, ^"pattern_alpha", _pattern_for(screen), seconds)


func is_transitioning() -> bool:
	return _transition != null and _transition.is_valid() and _transition.is_running()


## End a screen fade-in now (every screen fully shown).
func finish_transition() -> void:
	if _transition != null and _transition.is_valid():
		_transition.kill()
	_transition = null
	for s in _screens:
		s.modulate.a = 1.0
	if backdrop != null:
		backdrop.pattern_alpha = _pattern_for(current_screen())


func show_title() -> void:
	_show(title_screen)
	_day_check = 0.0
	today = today_fn.call()
	refresh_title()


## Re-read today's date. If it changed (midnight passed): cancel a puzzle
## being prepared for the old day and refresh the title.
func check_day() -> void:
	var now: String = today_fn.call()
	if now == today:
		return
	today = now
	if generation.is_busy() and generation.date != today:
		generation.cancel()
	if title_screen.visible:
		refresh_title()


func refresh_title() -> void:
	var statuses: Array[DailyStatus] = []
	for d: int in Daily.DIFFICULTIES:
		statuses.append(DailyStatus.build(store, leaderboard, today, d))
	title_screen.show_day(today, statuses, DailyStatus.earlier_open(store, leaderboard, today, MAX_EARLIER_SHOWN))
	title_screen.set_preparing(generating_difficulty())


func _on_card_pressed(date: String, difficulty: int) -> void:
	if date == today:
		check_day()
		if date != today:
			return  # the card was yesterday's; the title now shows the new day
	if generation.is_busy():
		if date == generation.date and difficulty == generation.difficulty:
			cancel_generation()
		return
	var entry: Leaderboard.Entry = leaderboard.find_daily(date, difficulty)
	var game: GameState = store.get_game(date, difficulty)
	if entry != null and (game == null or not game.is_complete()):
		# Solved here before (the save is gone or older than the result):
		# never played again.
		_open_board(difficulty, entry)
		return
	if game == null:
		if date == today:
			generation.start(generate_fn, date, difficulty)
			title_screen.set_preparing(difficulty)
		return
	if not game.is_complete():
		_open_game(game, GameScreen.Mode.PLAY)
	elif store.is_submitted(date, difficulty) or entry != null:
		if not store.is_submitted(date, difficulty):
			store.set_submitted(date, difficulty)  # on the board already
			store.save_file()
		_open_game(game, GameScreen.Mode.REVIEW)
	else:
		_open_results(game)


func _on_title_leaderboard() -> void:
	cancel_generation()
	_open_board(_board_difficulty, null)


## The leaderboard on `difficulty`'s tab, highlighting `highlight` (null =
## none).
func _open_board(difficulty: int, highlight: Leaderboard.Entry) -> void:
	_show(leaderboard_screen)
	leaderboard_screen.show_board(leaderboard, today, difficulty, highlight)


func _open_game(game: GameState, mode: GameScreen.Mode) -> void:
	_cur_date = game.puzzle.date
	_cur_difficulty = game.puzzle.difficulty
	_show(game_screen)
	game_screen.bind(game, mode)


func _open_results(game: GameState) -> void:
	_cur_date = game.puzzle.date
	_cur_difficulty = game.puzzle.difficulty
	_show(results_screen)
	results_screen.show_result(game)
	# What this result would mean once saved: rank, personal best, streak.
	var pv: Dictionary = leaderboard.preview(Leaderboard.Entry.from_game(game, "", now_fn.call()), today)
	results_screen.show_context(pv["rank"], pv["best_s"], pv["streak"], pv["new_best"])


# --- Game screen -----------------------------------------------------------------

func _on_save_requested() -> void:
	var game: GameState = game_screen.state
	if game == null:
		return
	store.put_game(game)
	var p: Puzzle = game.puzzle
	if game.is_complete() and store.finished_at(p.date, p.difficulty) == 0:
		store.set_finished_at(p.date, p.difficulty, now_fn.call())
	store.save_file()


func _on_game_back() -> void:
	game_screen.bind(null)
	show_title()


func _on_game_continue() -> void:
	var game: GameState = game_screen.state
	game_screen.bind(null)
	if game == null or not game.is_complete() \
			or leaderboard.find_daily(game.puzzle.date, game.puzzle.difficulty) != null:
		show_title()
	else:
		_open_results(game)


# --- Results -------------------------------------------------------------------

## Save the shown result. There is no name entry; entries keep the name
## field (the name from older builds' settings, else "Player") for the file
## format, but nothing shows it.
func _on_results_submitted() -> void:
	var d: String = _cur_date
	var k: int = _cur_difficulty
	var game: GameState = store.get_game(d, k)
	if game == null or not game.is_complete():
		show_title()
		return
	var finished: int = store.finished_at(d, k)
	if finished == 0:
		# Durable before the leaderboard sees it, so a retry after a crash
		# carries the same finish time.
		finished = now_fn.call()
		store.set_finished_at(d, k, finished)
		store.save_file()
	var entry: Leaderboard.Entry = leaderboard.find_daily(d, k)  # already there: never twice
	if entry == null:
		entry = leaderboard.add(Leaderboard.Entry.from_game(game, settings.player_name, finished))
		if not leaderboard.save_file():
			leaderboard.entries.erase(entry)
			results_screen.fail("Couldn't save the leaderboard. Try again.")
			return
	store.set_submitted(d, k)
	store.save_file()
	_board_difficulty = k
	_open_board(k, entry)


# --- Generation ------------------------------------------------------------------

## True while a puzzle is being prepared (not cancelled).
func is_generating() -> bool:
	return generation.is_busy()


## The difficulty being prepared for today, or TitleScreen.NO_PREPARING.
func generating_difficulty() -> int:
	return generation.difficulty if generation.is_busy() and generation.date == today \
			else TitleScreen.NO_PREPARING


## Cancel the puzzle being prepared (no-op if none). Never waits.
func cancel_generation() -> void:
	generation.cancel()
	if title_screen != null and title_screen.preparing != TitleScreen.NO_PREPARING:
		title_screen.set_preparing(TitleScreen.NO_PREPARING)


## Join a finished generation and open its game (called every frame).
func poll_generation() -> void:
	if not generation.is_alive():
		return
	var date: String = generation.date
	var difficulty: int = generation.difficulty
	var puzzle: Puzzle = generation.poll()
	if generation.is_alive():
		return  # still running
	if title_screen.preparing != TitleScreen.NO_PREPARING:
		title_screen.set_preparing(TitleScreen.NO_PREPARING)
	if puzzle == null:
		return
	if puzzle.date != date or puzzle.difficulty != difficulty:
		push_error("Main: generated puzzle is for %s/%d, expected %s/%d" % [puzzle.date, puzzle.difficulty,
			date, difficulty])
		return
	if date != today_fn.call():
		# Midnight passed while it was being prepared (after the last check):
		# only today's dailies start, so drop it and show the new day.
		check_day()
		return
	var game := GameState.new(puzzle)
	store.put_game(game)
	store.save_file()
	if title_screen.visible:
		_open_game(game, GameScreen.Mode.PLAY)
	else:
		refresh_title()


# --- Defaults for the seams ------------------------------------------------------

## On a Retina Mac the window opens at the project size in pixels, half its
## intended size on screen. Scale it (and its minimum) by the display's scale,
## kept within 90% of the usable screen, and centre it. No-op where the scale
## is 1 (Windows, Linux, headless).
func _fit_hidpi_window(window: Window) -> void:
	var screen: int = window.current_screen
	var scale: float = DisplayServer.screen_get_scale(screen)
	if scale <= 1.0:
		return
	var usable: Rect2i = DisplayServer.screen_get_usable_rect(screen)
	var want := Vector2(window.size) * scale
	var fit: float = minf(1.0, minf(usable.size.x * HIDPI_SCREEN_SHARE / want.x,
		usable.size.y * HIDPI_SCREEN_SHARE / want.y))
	window.min_size = Vector2i(Vector2(MIN_WINDOW_SIZE) * scale)
	window.size = Vector2i(want * fit)
	window.position = usable.position + (usable.size - window.size) / 2


func _system_touch() -> bool:
	return DisplayServer.is_touchscreen_available()


func _system_key_hints() -> bool:
	return not OS.has_feature("mobile")


## The display's safe area in this window's pixels, on phones and tablets
## only. A desktop's "safe area" is its usable area (without the taskbar),
## which says nothing about the window, so desktop gets none.
func _system_safe_area() -> Rect2i:
	if not OS.has_feature("mobile"):
		return Rect2i()
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	return Rect2i(safe.position - get_window().position, safe.size)


func _system_quit() -> void:
	get_tree().quit()


func _system_today() -> String:
	return Daily.today_string()


func _system_now() -> int:
	return int(Time.get_unix_time_from_system())


## The real generator (runs on the generation thread).
static func _generate_daily(date: String, difficulty: int, token: SudokuGenerator.CancelToken) -> Puzzle:
	return SudokuGenerator.generate_daily(date, difficulty, token)
