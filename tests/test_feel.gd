extends RefCounted
## Stage 10 identity and feel: settings.json version 2 (migration from
## version 1, persistence, bad files), the synthesised sounds (valid,
## quiet, never clipping), sound and vibration gating (settings and the
## phone flag, voice limits), the game's sounds and haptics, the button
## seam (press scale, tap sound), screen transitions (never touching a game
## or its clock, finished by any input), the Solved moment (burst and
## count-up, finished by any input), the Settings panel (pausing a game,
## Esc / back / outside click / Done closing it, changes applied and saved,
## keys), the title's progress badges, and the new title elements and the
## Settings panel at every test_phone layout size. Files live under
## user://test_tmp.

const U := preload("res://tests/test_util.gd")
const Phone := preload("res://tests/test_phone.gd")
const MainScene: PackedScene = preload("res://scenes/main.tscn")

const TODAY: String = "2026-11-23"


class FakeTime extends RefCounted:
	var usec: int = 1000000

	func now() -> int:
		return usec

	func advance(seconds: float) -> void:
		usec += roundi(seconds * 1000000.0)


var dir: String = ""
var ft: FakeTime
var touch: Array[bool] = [false]
var key_hints: Array[bool] = [true]
var os_dark: Array[bool] = [false]
var quits: Array[int] = [0]
## Fake Feedback time (msec): every read moves it a second on, so sounds
## never overlap or retrigger unless a test drives it itself.
var feel_ms: Array[int] = [0]
var mobile: Array[bool] = [false]
var phone: RefCounted = Phone.new()


func run(t: TestRunner) -> void:
	_test_settings_v2(t)
	_test_synth(t)
	await _test_feedback_gating(t)
	await _test_settings_in_main(t)
	await _test_game_feel(t)
	await _test_button_seam(t)
	await _test_transitions(t)
	await _test_solve_moment(t)
	await _test_settings_panel_game(t)
	await _test_settings_panel_closing(t)
	await _test_settings_panel_keys(t)
	await _test_title_badges(t)
	await _test_buttons_wired(t)
	var old_size: Vector2i = t.root.size
	t.root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	await _test_layouts(t)
	t.root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	t.root.content_scale_size = ScreenLayout.LANDSCAPE_DESIGN
	t.root.size = old_size
	await t.process_frame
	UiTheme.reduced_motion = false
	UiTheme.set_palette(Palette.light())
	var left: PackedStringArray = U.remove_tree(U.TEMP_ROOT)
	t.check("feel: temp files removed", left.is_empty(), ", ".join(left))


# --- Helpers -----------------------------------------------------------------

static func _fast_generate(date: String, difficulty: int, _token: SudokuGenerator.CancelToken) -> Puzzle:
	return U.daily_puzzle(date, difficulty)


func _spawn(t: TestRunner, p_touch: bool = false, window: Vector2i = Vector2i.ZERO, fresh: bool = true) -> Main:
	if fresh:
		dir = U.temp_dir("feel")
	touch[0] = p_touch
	key_hints[0] = not p_touch
	quits[0] = 0
	if window != Vector2i.ZERO:
		t.root.size = window
	var main: Main = MainScene.instantiate()
	main.save_path = dir.path_join("save.json")
	main.leaderboard_path = dir.path_join("leaderboard.json")
	main.settings_path = dir.path_join("settings.json")
	main.today_fn = func() -> String: return TODAY
	main.now_fn = func() -> int: return 1764000000
	main.generate_fn = _fast_generate
	main.touch_fn = func() -> bool: return touch[0]
	main.key_hints_fn = func() -> bool: return key_hints[0]
	main.safe_area_fn = func() -> Rect2i: return Rect2i()
	main.dark_mode_fn = func() -> bool: return os_dark[0]
	main.quit_fn = func() -> void: quits[0] += 1
	t.root.add_child(main)
	ft = FakeTime.new()
	main.game_screen.set_process(false)
	main.game_screen.time_source = ft.now
	main.feedback.now_fn = func() -> int:
		feel_ms[0] += 1000
		return feel_ms[0]
	main.feedback.mobile_fn = func() -> bool: return mobile[0]
	main.feedback.vibrate_fn = func(_ms: int, _amp: float) -> void: pass
	await _frames(t, 2)
	main.finish_transition()
	return main


func _frames(t: TestRunner, n: int) -> void:
	for _i in n:
		await t.process_frame


func _free(t: TestRunner, node: Node) -> void:
	node.queue_free()
	await _frames(t, 2)


func _state_json(g: GameState) -> String:
	return JSON.stringify(g.to_dict())


## Feedback log since `from`: sounds as Synth.Sound names.
static func _sounds(fb: Feedback, from: int = 0) -> Array[String]:
	var out: Array[String] = []
	for i in range(from, fb.played.size()):
		out.append(Synth.Sound.keys()[fb.played[i]])
	return out


# --- Settings file -----------------------------------------------------------------

func _test_settings_v2(t: TestRunner) -> void:
	dir = U.temp_dir("feel_settings")
	var path: String = dir.path_join("settings.json")
	var s := Settings.new(path)
	s.load_file()
	t.check("settings v2: defaults are sound on, vibration on, theme System", s.sound and s.vibration
		and s.theme == Settings.ThemeMode.SYSTEM and Settings.VERSION == 2)
	U.write_text(path, JSON.stringify({"version": 1, "player_name": "Ann", "dark_mode": true}))
	s.load_file()
	t.check("settings v2: a version 1 file migrates, keeping the name",
		s.load_status == JsonFile.Status.MIGRATED and s.player_name == "Ann" and s.sound and s.vibration
		and s.theme == Settings.ThemeMode.SYSTEM and U.read_text(path + ".v1.bak").contains("Ann"))
	s.sound = false
	s.vibration = false
	s.theme = Settings.ThemeMode.DARK
	t.check("settings v2: write", s.save_file())
	var back := Settings.new(path)
	back.load_file()
	var written: Dictionary = JSON.parse_string(U.read_text(path))
	t.check("settings v2: round trip of every field", back.load_status == JsonFile.Status.OK
		and back.player_name == "Ann" and not back.sound and not back.vibration
		and back.theme == Settings.ThemeMode.DARK and written.get("theme") == "dark"
		and written.get("version") == 2.0 and not written.has("dark_mode"), JSON.stringify(written))
	for th: String in ["light", "system", "dark"]:
		U.write_text(path, JSON.stringify({"version": 2, "theme": th}))
		back.load_file()
		t.check("settings v2: theme '%s' reads back" % th, Settings.THEME_NAMES[back.theme] == th)
	for bad: String in ["{\"version\": 3, \"sound\": false}", "not json", "{\"version\": 2, \"sound\""]:
		U.write_text(path, bad)
		DirAccess.remove_absolute(path + ".bad")
		var c := Settings.new(path)
		t.quietly(c.load_file)
		t.check("settings v2: bad file %s -> defaults, kept as .bad" % JSON.stringify(bad.left(12)),
			c.sound and c.vibration and c.theme == Settings.ThemeMode.SYSTEM and U.read_text(path + ".bad") == bad)


# --- Synthesis ---------------------------------------------------------------------

func _test_synth(t: TestRunner) -> void:
	for kind: int in Synth.Sound.values():
		var tag: String = "synth %s" % Synth.Sound.keys()[kind]
		var s: AudioStreamWAV = Synth.make(kind as Synth.Sound)
		var pcm: PackedInt32Array = Synth.pcm(s)
		var peak: int = 0
		for v in pcm:
			peak = maxi(peak, absi(v))
		t.check(tag + ": 16-bit mono at the mix rate", s.format == AudioStreamWAV.FORMAT_16_BITS and not s.stereo
			and s.mix_rate == Synth.MIX_RATE and pcm.size() > 100)
		t.check(tag + ": short", pcm.size() <= Synth.MIX_RATE * (1.4 if kind == Synth.Sound.FANFARE else 0.35),
			"%d samples" % pcm.size())
		t.check(tag + ": its own gain in the mix, never clipping",
			absf(peak / 32767.0 - Synth.GAIN[kind]) < 0.01 and peak < 32767, str(peak))
		t.check(tag + ": starts and ends in silence (no clicks)", absi(pcm[0]) < 600 and absi(pcm[pcm.size() - 1]) < 300,
			"%d .. %d" % [pcm[0], pcm[pcm.size() - 1]])
		t.check(tag + ": built once and kept; its length cached from the samples",
			Synth.stream(kind as Synth.Sound) == Synth.stream(kind as Synth.Sound)
			and Synth.length_msec(kind as Synth.Sound) == roundi(pcm.size() * 1000.0 / Synth.MIX_RATE))
	t.check("synth: deterministic", Synth.pcm(Synth.make(Synth.Sound.HINT)) == Synth.pcm(Synth.make(Synth.Sound.HINT)))
	var g: Array[float] = Synth.GAIN
	t.check("synth: the mix (tap quietest, then erase, place, hint, mistake, fanfare loudest)",
		g[Synth.Sound.TAP] < g[Synth.Sound.ERASE] and g[Synth.Sound.ERASE] < g[Synth.Sound.PLACE]
		and g[Synth.Sound.PLACE] < g[Synth.Sound.HINT] and g[Synth.Sound.HINT] < g[Synth.Sound.MISTAKE]
		and g[Synth.Sound.MISTAKE] < g[Synth.Sound.FANFARE])
	var loud: Array[float] = g.duplicate()
	loud.sort()
	var top: float = 0.0
	for i in Feedback.MAX_VOICES:
		top += loud[loud.size() - 1 - i]
	t.check("synth: the loudest MAX_VOICES at once stay under full scale at the player volume",
		top * db_to_linear(Feedback.VOLUME_DB) < 1.0, str(top))
	t.check("synth: the fanfare ends on a held chord (over a second long)",
		Synth.length_msec(Synth.Sound.FANFARE) > 1100)
	var pitches: Array[float] = []
	for d in range(1, 10):
		pitches.append(Synth.place_pitch(d))
	var in_range: bool = true
	for p in pitches:
		in_range = in_range and p >= pow(2.0, -5.0 / 12.0) - 0.001 and p <= pow(2.0, 5.0 / 12.0) + 0.001
	t.check("synth: placements are pitched by digit (pentatonic, within a fourth)", in_range
		and pitches[0] != pitches[1] and pitches[2] == 1.0)
	t.check("feedback: the solve pulses follow the fanfare notes",
		Feedback.SOLVE_GAP_MSEC == roundi(Synth.FANFARE_STEP * 1000.0)
		and Feedback.SOLVE_PULSES.size() == Synth.FANFARE_NOTES.size())


# --- Feedback gating -----------------------------------------------------------------

func _test_feedback_gating(t: TestRunner) -> void:
	t.check("feedback: the static cues are no-ops without an instance", Feedback.instance == null
		and not Feedback.cue_tap() and not Feedback.cue_sound(Synth.Sound.PLACE)
		and not Feedback.cue_haptic(Feedback.Haptic.SOLVE))
	var fb := Feedback.new()
	var now: Array[int] = [10000]
	var sent: Array[Vector2] = []
	var ios: Array[bool] = [false]
	fb.now_fn = func() -> int: return now[0]
	fb.mobile_fn = func() -> bool: return mobile[0]
	fb.ios_fn = func() -> bool: return ios[0]
	fb.vibrate_fn = func(ms: int, amp: float) -> void: sent.append(Vector2(ms, amp))
	t.root.add_child(fb)
	await _frames(t, 1)
	t.check("feedback: registers itself", Feedback.instance == fb)
	fb.sound_enabled = false
	t.check("feedback: sound off plays nothing", not fb.play(Synth.Sound.TAP) and fb.played.is_empty())
	fb.sound_enabled = true
	t.check("feedback: sound on plays", fb.play(Synth.Sound.TAP) and fb.played == [Synth.Sound.TAP])
	now[0] += 10
	t.check("feedback: the same sound again at once is skipped (no stacking)", not fb.play(Synth.Sound.TAP))
	now[0] += Feedback.MIN_RETRIGGER_MSEC
	t.check("feedback: ... and plays again a little later (its own voice restarts)", fb.play(Synth.Sound.TAP))
	now[0] += 1000
	fb.play(Synth.Sound.MISTAKE)
	fb.play(Synth.Sound.HINT)
	fb.play(Synth.Sound.PLACE, Synth.place_pitch(1))
	t.check("feedback: a pitched sound plays at its pitch",
		is_equal_approx((fb.get_node("Voice%d" % Synth.Sound.PLACE) as AudioStreamPlayer).pitch_scale,
			Synth.place_pitch(1)))
	t.check("feedback: at most MAX_VOICES different sounds at once", fb.voices_playing() == Feedback.MAX_VOICES
		and not fb.play(Synth.Sound.ERASE), str(fb.voices_playing()))
	t.check("feedback: the fanfare stops the others and plays", fb.play(Synth.Sound.FANFARE)
		and fb.voices_playing(Synth.Sound.FANFARE) == 0)
	now[0] += 10000
	for i in Feedback.LOG_LIMIT + 10:
		now[0] += 1000
		fb.play(Synth.Sound.TAP)
	t.check("feedback: the logs are capped", fb.played.size() == Feedback.LOG_LIMIT)
	# Haptics: phones only, and only when on.
	mobile[0] = false
	t.check("feedback: no vibration off a phone", not fb.vibrate(Feedback.Haptic.PLACE) and sent.is_empty()
		and not fb.can_vibrate_here())
	mobile[0] = true
	fb.vibration_enabled = false
	t.check("feedback: no vibration when it is off", not fb.vibrate(Feedback.Haptic.MISTAKE) and sent.is_empty())
	fb.vibration_enabled = true
	fb.vibrate(Feedback.Haptic.TAP)
	fb.vibrate(Feedback.Haptic.PLACE)
	fb.vibrate(Feedback.Haptic.MISTAKE)
	t.check("feedback: a tick for a tap (12 ms), light for a placement, stronger for a mistake", sent.size() == 3
		and sent[0].is_equal_approx(Vector2(12, 0.3)) and sent[2].x > sent[1].x and sent[2].y > sent[1].y, str(sent))
	sent.clear()
	ios[0] = true
	var kept: Array[bool] = [fb.vibrate(Feedback.Haptic.TAP), fb.vibrate(Feedback.Haptic.PLACE),
		fb.vibrate(Feedback.Haptic.MISTAKE)]
	t.check("feedback: iOS vibrates only for a mistake and the solve", kept == [false, false, true]
		and sent.size() == 1)
	sent.clear()
	fb.vibrate(Feedback.Haptic.SOLVE)
	t.check("feedback: iOS keeps the solve pattern", sent.size() == 1 and fb.pending_pulses() == 3)
	fb.stop_all()
	ios[0] = false
	sent.clear()
	# The solve pattern, timed by now_fn (deterministic; flushed by hand).
	fb.vibrate(Feedback.Haptic.SOLVE)
	fb.set_process(false)
	t.check("feedback: the solve pattern starts at once", sent.size() == 1)
	now[0] += Feedback.SOLVE_GAP_MSEC - 1
	fb.flush_pattern()
	t.check("feedback: ... the next pulse waits for its note", sent.size() == 1)
	now[0] += 1
	fb.flush_pattern()
	t.check("feedback: ... and comes on it", sent.size() == 2)
	now[0] += Feedback.SOLVE_GAP_MSEC * 5
	fb.flush_pattern()
	t.check("feedback: ... all its pulses, the last (the chord) longest", sent.size() == Feedback.SOLVE_PULSES.size()
		and sent[sent.size() - 1].x == Feedback.SOLVE_PULSES[Feedback.SOLVE_PULSES.size() - 1]
		and fb.pending_pulses() == 0, str(sent))
	sent.clear()
	fb.vibrate(Feedback.Haptic.SOLVE)
	fb.set_process(false)
	fb.vibration_enabled = false  # switched off mid-pattern: the rest is dropped
	now[0] += 10000
	fb.flush_pattern()
	t.check("feedback: switching vibration off stops a running pattern", sent.size() == 1)
	fb.vibration_enabled = true
	sent.clear()
	fb.vibrate(Feedback.Haptic.SOLVE)
	fb.set_process(false)
	now[0] += 1000
	fb.play(Synth.Sound.FANFARE)
	fb.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	now[0] += 10000
	fb.flush_pattern()
	t.check("feedback: going to the background stops the pattern and the voices", sent.size() == 1
		and fb.voices_playing() == 0 and fb.pending_pulses() == 0)
	# Two at once (tests only): the last wins; when it leaves, the earlier one
	# takes over again.
	var second := Feedback.new()
	t.root.add_child(second)
	t.check("feedback: the newest instance is the one cued", Feedback.instance == second)
	second.queue_free()
	await _frames(t, 1)
	t.check("feedback: ... and the earlier live one takes over when it goes", Feedback.instance == fb)
	mobile[0] = false
	await _free(t, fb)
	t.check("feedback: unregisters when freed", Feedback.instance == null)


# --- Main applies the settings ------------------------------------------------------

func _test_settings_in_main(t: TestRunner) -> void:
	dir = U.temp_dir("feel")
	U.write_text(dir.path_join("settings.json"), JSON.stringify({"version": 1, "player_name": "Old"}))
	var main: Main = await _spawn(t, false, Vector2i.ZERO, false)
	var written: Dictionary = JSON.parse_string(U.read_text(main.settings_path))
	t.check("main settings: a version 1 file is migrated and written back once", written.get("version") == 2.0
		and written.get("player_name") == "Old" and written.get("sound") == true
		and FileAccess.file_exists(main.settings_path + ".v1.bak"), JSON.stringify(written))
	await _free(t, main)
	var st := Settings.new(dir.path_join("settings.json"))
	st.load_file()
	st.sound = false
	st.vibration = false
	st.theme = Settings.ThemeMode.DARK
	st.save_file()
	os_dark[0] = false
	main = await _spawn(t, false, Vector2i.ZERO, false)
	t.check("main settings: Theme Dark wins over a light OS from the first frame", UiTheme.palette.is_dark
		and main.title_screen._background.color == Palette.dark().background)
	t.check("main settings: sound and vibration settings reach Feedback", not main.feedback.sound_enabled
		and not main.feedback.vibration_enabled)
	main.apply_system_theme()
	t.check("main settings: an OS change doesn't override a fixed theme", UiTheme.palette.is_dark)
	await _free(t, main)
	UiTheme.set_palette(Palette.light())


# --- Game sounds and haptics -----------------------------------------------------------

func _test_game_feel(t: TestRunner) -> void:
	mobile[0] = true
	var main: Main = await _spawn(t)
	var fb: Feedback = main.feedback
	var sent: Array[Vector2] = []
	fb.vibrate_fn = func(ms: int, amp: float) -> void: sent.append(Vector2(ms, amp))
	var gs: GameScreen = main.game_screen
	var g := GameState.new(U.daily_puzzle(TODAY, 1))
	main._open_game(g, GameScreen.Mode.PLAY)
	await _frames(t, 1)
	gs.tick()
	var elapsed0: float = g.elapsed
	var n: int = fb.played.size()
	var c: int = U.empty_cell_for(g, 4)
	g.click_cell(c)
	g.press_digit(4)
	t.check("game feel: a correct digit plucks and pulses lightly", _sounds(fb, n) == ["PLACE"]
		and sent.size() == 1 and is_equal_approx(sent[0].y, Feedback.PULSES[Feedback.Haptic.PLACE][1]),
		"%s %s" % [_sounds(fb, n), sent])
	n = fb.played.size()
	var w: int = U.empty_cell_for(g, 6)
	g.click_cell(w)
	g.press_digit(U.wrong_digit(g, w))
	t.check("game feel: a mistake sounds once and pulses strongly", _sounds(fb, n) == ["MISTAKE"]
		and sent.size() == 2 and is_equal_approx(sent[1].y, Feedback.PULSES[Feedback.Haptic.MISTAKE][1]),
		"%s %s" % [_sounds(fb, n), sent])
	n = fb.played.size()
	g.click_cell(w)
	g.erase()
	t.check("game feel: erase blips", _sounds(fb, n) == ["ERASE"], str(_sounds(fb, n)))
	n = fb.played.size()
	g.undo()
	t.check("game feel: undo blips", _sounds(fb, n) == ["ERASE"], str(_sounds(fb, n)))
	n = fb.played.size()
	g.deselect()
	g.hint()
	t.check("game feel: a hint chimes", _sounds(fb, n) == ["HINT"], str(_sounds(fb, n)))
	n = fb.played.size()
	g.deselect()
	var hl: int = g.highlight
	U.click_control(t, gs.pad.buttons[2])  # no cell selected: a highlight toggle
	t.check("game feel: a pad press that only toggles the highlight taps", _sounds(fb, n) == ["TAP"]
		and g.highlight != hl, str(_sounds(fb, n)))
	# The buttons: exactly the move's sound, never a tap on top.
	g.click_cell(U.empty_cell_for(g, 9))
	n = fb.played.size()
	U.click_control(t, gs.hint_button)
	t.check("game feel: the Hint button: one chime, no tap", _sounds(fb, n) == ["HINT"], str(_sounds(fb, n)))
	var we: int = U.empty_cell_for(g, 1)
	g.click_cell(we)
	g.press_digit(1)
	g.click_cell(we)
	n = fb.played.size()
	U.click_control(t, gs.erase_button)
	t.check("game feel: the Erase button: one blip, no tap", _sounds(fb, n) == ["ERASE"], str(_sounds(fb, n)))
	n = fb.played.size()
	U.click_control(t, gs.undo_button)
	t.check("game feel: the Undo button: one blip, no tap", _sounds(fb, n) == ["ERASE"], str(_sounds(fb, n)))
	var c3: int = U.empty_cell_for(g, 7)
	g.click_cell(c3)
	g.press_digit(7)
	t.check("game feel: a placement is pitched by its digit",
		is_equal_approx((fb.get_node("Voice%d" % Synth.Sound.PLACE) as AudioStreamPlayer).pitch_scale,
			Synth.place_pitch(7)))
	t.check("game feel: none of it touched the clock", g.elapsed == elapsed0)
	# Sound off: silence; vibration off: no pulses.
	main.settings_panel.open(true, true, Settings.ThemeMode.SYSTEM, true)
	main.settings_panel.set_sound(false)
	main.settings_panel.set_vibration(false)
	main.settings_panel.close()
	n = fb.played.size()
	var pulses: int = sent.size()
	var c2: int = U.empty_cell_for(g, 2)
	g.click_cell(c2)
	g.press_digit(2)
	t.check("game feel: Sound and Vibration off -> silent and still", fb.played.size() == n and sent.size() == pulses
		and not main.settings.sound and not main.settings.vibration)
	main.settings_panel.open(false, false, Settings.ThemeMode.SYSTEM, true)
	main.settings_panel.set_sound(true)
	main.settings_panel.set_vibration(true)
	main.settings_panel.close()
	# The completing move: the fanfare and the solve pattern, no pluck.
	for i in SudokuGrid.SIZE:
		if not g.is_locked(i) and g.entries[i] != g.puzzle.solution[i]:
			g.click_cell(i)
			n = fb.played.size()
			pulses = sent.size()
			g.press_digit(g.puzzle.solution[i])
	t.check("game feel: the solve plays the fanfare (not a pluck) and starts the pattern",
		g.is_complete() and _sounds(fb, n) == ["FANFARE"] and sent.size() == pulses + 1
		and is_equal_approx(sent[pulses].y, Feedback.SOLVE_AMPLITUDE), "%s %s" % [_sounds(fb, n), sent])
	gs.bind(null)
	# REVIEW: no move sounds (it has no moves); a pad toggle still taps.
	var solved: GameState = U.solved_daily(TODAY, 0)
	main._open_game(solved, GameScreen.Mode.REVIEW)
	await _frames(t, 1)
	n = fb.played.size()
	gs._on_digit_pressed(5)
	t.check("game feel: a review pad toggle taps", _sounds(fb, n) == ["TAP"])
	gs.bind(null)
	mobile[0] = false
	await _free(t, main)


# --- Button seam ---------------------------------------------------------------------

func _test_button_seam(t: TestRunner) -> void:
	var main: Main = await _spawn(t)
	var b: Button = main.title_screen.leaderboard_button
	var rect: Rect2 = b.get_global_rect()
	b.button_down.emit()
	t.check("seam: a held button heads for a slight shrink", UiTheme.press_target(b) < 1.0
		and UiTheme.press_target(b) >= UiTheme.PRESS_SCALE - 0.001)
	t.check("seam: ... drawn only: its Control scale and rect (layout, hit-testing) stay full size",
		b.scale == Vector2.ONE and b.get_global_rect() == rect)
	await t.create_timer(UiTheme.PRESS_SECONDS + 0.1).timeout
	t.check("seam: ... eased in", is_equal_approx(UiTheme.drawn_press_scale(b), UiTheme.press_target(b)))
	b.button_up.emit()
	t.check("seam: release heads back to full size", UiTheme.press_target(b) == 1.0)
	await t.create_timer(UiTheme.PRESS_SECONDS + 0.1).timeout
	t.check("seam: ... eased out", UiTheme.drawn_press_scale(b) == 1.0)
	var card: Button = main.title_screen.cards[0]
	card.button_down.emit()
	var shrink: float = card.size.y * (1.0 - UiTheme.press_target(card)) * 0.5
	t.check("seam: a big card shrinks at most PRESS_MAX_PIXELS a side",
		UiTheme.press_target(card) < 1.0 and shrink <= UiTheme.PRESS_MAX_PIXELS + 0.01, str(shrink))
	card.visible = false
	t.check("seam: hiding a held button resets it at once", UiTheme.press_target(card) == 1.0
		and UiTheme.drawn_press_scale(card) == 1.0)
	card.visible = true
	card.button_down.emit()
	card.disabled = true
	await _frames(t, 2)
	t.check("seam: a button disabled while held returns to full size", UiTheme.press_target(card) == 1.0
		and UiTheme.drawn_press_scale(card) == 1.0)
	card.disabled = false
	UiTheme.reduced_motion = true
	b.button_down.emit()
	t.check("seam: reduced motion: no shrink", UiTheme.press_target(b) == 1.0 and UiTheme.drawn_press_scale(b) == 1.0)
	b.button_up.emit()
	UiTheme.reduced_motion = false
	var n: int = main.feedback.played.size()
	U.click_control(t, main.title_screen.leaderboard_button)
	await _frames(t, 1)
	t.check("seam: a click taps (and still acts)", _sounds(main.feedback, n) == ["TAP"]
		and main.current_screen() == main.leaderboard_screen)
	t.check("seam: pad digits, Hint / Erase / Undo and the Sound / Vibration choices leave the tap out",
		not main.game_screen.pad.buttons[0].get_meta(UiTheme.TAP_META)
		and not main.game_screen.hint_button.get_meta(UiTheme.TAP_META)
		and not main.settings_panel.sound_buttons[0].get_meta(UiTheme.TAP_META)
		and main.settings_panel.theme_buttons[0].get_meta(UiTheme.TAP_META)
		and main.game_screen.pause_button.get_meta(UiTheme.TAP_META)
		and main.title_screen.settings_button.get_meta(UiTheme.TAP_META))
	var twice := Button.new()
	UiTheme.wire_button(twice, true)
	t.quietly(func() -> void: UiTheme.wire_button(twice, false))
	t.check("seam: wiring again with another tap keeps the first", twice.get_meta(UiTheme.TAP_META)
		and twice.pressed.get_connections().size() == 1)
	twice.free()
	await _free(t, main)


# --- Screen transitions ------------------------------------------------------------------

func _test_transitions(t: TestRunner) -> void:
	var main: Main = await _spawn(t)
	var gs: GameScreen = main.game_screen
	var g := GameState.new(U.daily_puzzle(TODAY, 2))
	g.add_elapsed(42.0)
	main.store.put_game(g)
	var before: String = _state_json(g)
	main._open_game(g, GameScreen.Mode.PLAY)
	t.check("transition: the new screen is current at once and fades in", main.current_screen() == gs
		and main.is_transitioning() and gs.modulate.a < 1.0 and not main.title_screen.visible)
	t.check("transition: the game is untouched", _state_json(g) == before)
	t.check("transition: one backdrop under every screen (their own bases hidden)",
		not gs.background.visible and not main.title_screen._background.visible
		and main.backdrop.get_index() < main.title_screen.get_index())
	main.finish_transition()
	t.check("transition: the game gets the glow without the grid", main.backdrop.pattern_alpha == 0.0)
	main._show(main.title_screen)
	t.check("transition: ... the grid eases back on the title", main.is_transitioning()
		and main.backdrop.pattern_alpha == 0.0)
	main.finish_transition()
	t.check("transition: ... and is there once it ends", main.backdrop.pattern_alpha == 1.0)
	main._show(gs)
	gs.tick()  # the first interval after bind is skipped
	ft.advance(1.5)
	gs.tick()
	t.check("transition: the clock runs normally under it", main.is_transitioning()
		and is_equal_approx(g.elapsed, 43.5) and gs.clock.is_running(), str(g.elapsed))
	var cell: int = U.empty_cell_for(g, 5)
	U.click(t, gs.board.get_global_transform() * gs.board.cell_rect(cell).get_center())
	t.check("transition: input acts during it (a click selects) and finishes it",
		g.selected == cell and not main.is_transitioning() and gs.modulate.a == 1.0)
	gs.go_back()  # the Back dialog
	main.go_back()  # Stay
	g.set_paused(true)
	gs.request_back()
	gs.confirm.confirmed.emit()
	await _frames(t, 1)
	t.check("transition: leaving fades the title in", main.current_screen() == main.title_screen
		and main.is_transitioning())
	U.tap_key(KEY_SHIFT)
	t.check("transition: any key finishes it", not main.is_transitioning()
		and main.title_screen.modulate.a == 1.0)
	main._open_board(0, null)
	var ticks: int = 0
	while main.is_transitioning() and ticks < 300:
		await t.process_frame
		ticks += 1
	t.check("transition: ends by itself (real time)", not main.is_transitioning()
		and main.leaderboard_screen.modulate.a == 1.0)
	UiTheme.reduced_motion = true
	main.show_title()
	t.check("transition: reduced motion switches at once", not main.is_transitioning()
		and main.title_screen.modulate.a == 1.0)
	UiTheme.reduced_motion = false
	main.show_title()
	t.check("transition: showing the screen already shown doesn't fade", not main.is_transitioning())
	await _free(t, main)


# --- The Solved moment -----------------------------------------------------------------

func _test_solve_moment(t: TestRunner) -> void:
	var main: Main = await _spawn(t)
	var gs: GameScreen = main.game_screen
	var g := GameState.new(U.daily_puzzle(TODAY, 4))
	g.add_elapsed(75.0)
	main._open_game(g, GameScreen.Mode.PLAY)
	await _frames(t, 1)
	main.finish_transition()
	var last: int = -1
	for i in SudokuGrid.SIZE:
		if not g.is_locked(i) and g.entries[i] != g.puzzle.solution[i]:
			if last >= 0:
				g.click_cell(last)
				g.press_digit(g.puzzle.solution[last])
			last = i
	g.click_cell(last)
	g.press_digit(g.puzzle.solution[last])
	t.check("solve: the wave plays first (no burst yet)", gs.is_celebrating() and not gs.burst.is_running())
	var final: String = TimeFormat.format_time(g.score_seconds())
	var snap: String = _state_json(g)
	gs.finish_celebration()
	t.check("solve: the panel brings the burst and the count-up", gs.solved_panel.visible
		and gs.burst.is_running() and gs.solved_panel.is_counting()
		and gs.solved_panel.hero_label.text != final, gs.solved_panel.hero_label.text)
	t.check("solve: the breakdown shows the real values at once",
		gs.solved_panel.breakdown.total_value.text == final)
	t.check("solve: the HUD (elapsed only) fades while the total counts up",
		is_equal_approx(gs.hud.modulate.a, GameScreen.HUD_DIM_ALPHA))
	t.check("solve: the burst covers exactly the board, clipped to it", gs.burst.clip_contents
		and gs.burst.get_global_rect().is_equal_approx(gs.board.get_global_rect()))
	var apex_ok: bool = true
	for i in SolveBurst.PIECES:
		apex_ok = apex_ok and gs.burst.piece_apex(i) >= 0.0
	t.check("solve: every piece peaks inside the board", apex_ok)
	gs.burst.advance(0.4)
	var pos_ok: bool = true
	for i in SolveBurst.PIECES:
		var p: Vector2 = gs.burst.piece_position(i)
		pos_ok = pos_ok and is_finite(p.x) and is_finite(p.y)
	t.check("solve: the burst moves (finite positions)", pos_ok and gs.burst.is_running())
	U.tap_key(KEY_SHIFT)
	t.check("solve: any key finishes the burst and the count-up", not gs.burst.is_running()
		and not gs.solved_panel.is_counting() and gs.solved_panel.hero_label.text == final
		and gs.solved_panel.visible)
	t.check("solve: ... and the HUD is back", gs.hud.modulate.a == 1.0)
	t.check("solve: the game and its clock are untouched", _state_json(g) == snap and not gs.clock.is_running())
	# Rebind the solved game: the panel without the wave, burst or count-up.
	gs.bind(null)
	main._open_game(g, GameScreen.Mode.PLAY)
	await _frames(t, 1)
	t.check("solve: re-opening a solved game shows the panel plainly", gs.solved_panel.visible
		and not gs.burst.is_running() and not gs.solved_panel.is_counting()
		and gs.solved_panel.hero_label.text == final and gs.hud.modulate.a == 1.0)
	# Leaving mid-count restores the HUD; so does REVIEW.
	gs.bind(null)
	var g2: GameState = GameState.new(U.daily_puzzle(TODAY, 3))
	g2.add_elapsed(50.0)
	main._open_game(g2, GameScreen.Mode.PLAY)
	for i in SudokuGrid.SIZE:
		if not g2.is_locked(i) and g2.entries[i] != g2.puzzle.solution[i]:
			g2.click_cell(i)
			g2.press_digit(g2.puzzle.solution[i])
	gs.finish_celebration()
	t.check("solve: (counting again)", gs.solved_panel.is_counting() and gs.hud.modulate.a < 1.0)
	gs.bind(null)
	t.check("solve: leaving mid-count restores the HUD", gs.hud.modulate.a == 1.0)
	main._open_game(g2, GameScreen.Mode.REVIEW)
	t.check("solve: REVIEW shows the HUD in full", gs.hud.modulate.a == 1.0)
	gs.bind(null)
	# The burst ends by itself; a seed always draws the same burst.
	var a := SolveBurst.new()
	var b := SolveBurst.new()
	for sb: SolveBurst in [a, b]:
		sb.size = Vector2(500, 500)
		t.root.add_child(sb)
		sb.start(7, [Color.RED, Color.BLUE])
		sb.advance(0.3)
	t.check("solve: a seed always draws the same burst", a.piece_position(5) == b.piece_position(5))
	a.advance(UiTheme.BURST_SECONDS)
	t.check("solve: the burst ends by itself", not a.is_running())
	UiTheme.reduced_motion = true
	b.start(7, [Color.RED])
	t.check("solve: reduced motion: no burst", not b.is_running())
	UiTheme.reduced_motion = false
	a.queue_free()
	b.queue_free()
	gs.bind(null)
	await _free(t, main)


# --- Settings panel ------------------------------------------------------------------------

func _test_settings_panel_game(t: TestRunner) -> void:
	var main: Main = await _spawn(t)
	var gs: GameScreen = main.game_screen
	var panel: SettingsPanel = main.settings_panel
	var g := GameState.new(U.daily_puzzle(TODAY, 1))
	main._open_game(g, GameScreen.Mode.PLAY)
	await _frames(t, 1)
	main.finish_transition()
	gs.tick()
	ft.advance(3.0)
	gs.tick()
	var saves: Array[int] = [0]
	gs.save_requested.connect(func() -> void: saves[0] += 1)
	# Opened while the game is being timed: it pauses first.
	main.open_settings()
	t.check("settings in game: opening it pauses a running game first (hidden board, clock stopped, saved)",
		panel.is_open() and g.paused and gs.pause_overlay.visible and not gs.clock.is_running() and saves[0] == 1)
	t.check("settings in game: only the plain cover shows around it",
		not gs.pause_overlay.is_content_shown())
	var e: float = g.elapsed
	ft.advance(30.0)
	gs.tick()
	U.tap_key(KEY_P)
	U.tap_key(KEY_SPACE)
	t.check("settings in game: no time passes and game keys can't resume", g.elapsed == e and g.paused
		and panel.is_open())
	panel.close()
	gs.tick()
	t.check("settings in game: closing resumes the game it paused", not g.paused and not panel.is_open()
		and gs.pause_overlay.visible == false)
	# The game's way in: the pause cover's Settings button.
	g.set_paused(true)
	await _frames(t, 1)
	U.click_control(t, gs.pause_overlay.settings_button)
	await _frames(t, 1)
	t.check("settings in game: the pause cover's Settings button opens it", panel.is_open() and g.paused)
	panel.close()
	t.check("settings in game: closing leaves a game paused by the player paused",
		g.paused and gs.pause_overlay.is_content_shown())
	# A solved game: nothing to pause.
	gs.bind(null)
	var done: GameState = U.solved_daily(TODAY, 0)
	main._open_game(done, GameScreen.Mode.PLAY)
	main.open_settings()
	t.check("settings in game: a solved game isn't paused", panel.is_open() and not done.paused)
	panel.close()
	gs.bind(null)
	# From the title, it cancels a puzzle being prepared.
	main.show_title()
	main._on_card_pressed(TODAY, 3)
	t.check("settings: preparing a puzzle first", main.is_generating())
	main.open_settings()
	t.check("settings: opening it from the title cancels the preparation", not main.is_generating()
		and main.title_screen.preparing == TitleScreen.NO_PREPARING)
	await _frames(t, 2)
	t.check("settings: no game opened under it", main.current_screen() == main.title_screen)
	panel.close()
	await _free(t, main)


func _test_settings_panel_closing(t: TestRunner) -> void:
	var main: Main = await _spawn(t)
	var panel: SettingsPanel = main.settings_panel
	U.click_control(t, main.title_screen.settings_button)
	t.check("settings: the title's gear opens it", panel.is_open())
	U.tap_key(KEY_ESCAPE)
	t.check("settings: Esc closes it", not panel.is_open() and main.current_screen() == main.title_screen)
	U.tap_key(KEY_S)
	t.check("settings: S on the title opens it", panel.is_open())
	t.root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(t, 1)
	t.check("settings: the back button closes it (and doesn't quit)", not panel.is_open() and quits[0] == 0)
	main.open_settings()
	await _frames(t, 1)
	U.click(t, panel.card_rect().position - Vector2(6, 6))
	t.check("settings: a click outside the card closes it", not panel.is_open())
	main.open_settings()
	await _frames(t, 1)
	U.click_control(t, panel.done_button)
	t.check("settings: Done closes it", not panel.is_open())
	# Changes apply at once and are saved.
	main.open_settings()
	await _frames(t, 1)
	var n_before: int = main.feedback.played.size()
	U.click_control(t, panel.sound_buttons[1])
	t.check("settings: Sound Off is silent (the tap comes after the change)",
		main.feedback.played.size() == n_before)
	var st := Settings.new(main.settings_path)
	st.load_file()
	t.check("settings: Sound Off applies and is saved", not main.feedback.sound_enabled and not st.sound
		and panel.is_open())
	os_dark[0] = false
	U.click_control(t, panel.theme_buttons[2])
	st.load_file()
	t.check("settings: Theme Dark applies at once and is saved", UiTheme.palette.is_dark
		and st.theme == Settings.ThemeMode.DARK)
	U.click_control(t, panel.theme_buttons[0])
	t.check("settings: Theme System follows the OS again", not UiTheme.palette.is_dark)
	os_dark[0] = true
	main.apply_system_theme()
	t.check("settings: ... live", UiTheme.palette.is_dark)
	os_dark[0] = false
	main.apply_system_theme()
	n_before = main.feedback.played.size()
	U.click_control(t, panel.sound_buttons[0])
	t.check("settings: Sound On confirms with a tap in the new state", _sounds(main.feedback, n_before) == ["TAP"])
	t.check("settings: Vibration is offered on phones only", not panel.vibration_buttons[0].visible
		and not panel.rows().has(SettingsPanel.Row.VIBRATION))
	panel.close()
	mobile[0] = true
	main.open_settings()
	await _frames(t, 1)
	t.check("settings: ... shown on a phone", panel.vibration_buttons[0].is_visible_in_tree()
		and panel.rows().has(SettingsPanel.Row.VIBRATION))
	var pulses: Array[Vector2] = []
	main.feedback.vibrate_fn = func(ms: int, amp: float) -> void: pulses.append(Vector2(ms, amp))
	U.click_control(t, panel.vibration_buttons[1])
	t.check("settings: Vibration Off is still (no tick after the change)", pulses.is_empty())
	U.click_control(t, panel.vibration_buttons[0])
	t.check("settings: Vibration On ticks to confirm", pulses.size() == 1)
	U.click_control(t, panel.vibration_buttons[1])
	st.load_file()
	t.check("settings: Vibration Off applies and is saved", not main.feedback.vibration_enabled and not st.vibration)
	panel.close()
	mobile[0] = false
	t.check("settings: buttons never take focus", t.root.gui_get_focus_owner() == null)
	await _free(t, main)
	UiTheme.set_palette(Palette.light())


func _test_settings_panel_keys(t: TestRunner) -> void:
	var main: Main = await _spawn(t)
	var panel: SettingsPanel = main.settings_panel
	main.open_settings()
	U.tap_key(KEY_L)
	t.check("settings keys: other keys are swallowed (no leaderboard behind it)", panel.is_open()
		and main.current_screen() == main.title_screen)
	U.tap_key(KEY_DOWN)
	t.check("settings keys: the first arrow shows the ring", panel.ring_visible
		and panel.selected_row == SettingsPanel.Row.SOUND)
	U.tap_key(KEY_RIGHT)
	t.check("settings keys: Right picks Off", not panel.sound and not main.settings.sound)
	U.tap_key(KEY_LEFT)
	t.check("settings keys: Left picks On", panel.sound and main.settings.sound)
	U.tap_key(KEY_DOWN)
	t.check("settings keys: Down skips the hidden Vibration row", panel.selected_row == SettingsPanel.Row.THEME)
	U.tap_key(KEY_ENTER)
	t.check("settings keys: Enter steps the choice", panel.theme_mode == Settings.ThemeMode.LIGHT)
	U.tap_key(KEY_ENTER)
	U.tap_key(KEY_ENTER)
	t.check("settings keys: ... wrapping", panel.theme_mode == Settings.ThemeMode.SYSTEM)
	U.tap_key(KEY_DOWN)
	U.tap_key(KEY_ENTER)
	t.check("settings keys: Enter on Done closes", not panel.is_open())
	await _frames(t, 1)
	t.check("settings keys: the title didn't see those keys", not main.title_screen.focus_visible)
	await _free(t, main)


# --- Title identity ------------------------------------------------------------------------

func _test_title_badges(t: TestRunner) -> void:
	var main: Main = await _spawn(t)
	var title: TitleScreen = main.title_screen
	var all_new: bool = true
	for i in 5:
		all_new = all_new and title.badges.state_of(i) == DailyStatus.State.NOT_STARTED
	t.check("badges: five, all not started on a fresh day", all_new and title.badges.states.size() == 5)
	var busy := GameState.new(U.daily_puzzle(TODAY, 0))
	busy.add_elapsed(10.0)
	main.store.put_game(busy)
	main.store.put_game(U.solved_daily(TODAY, 1))
	main.leaderboard.add(Leaderboard.Entry.from_game(U.solved_daily(TODAY, 4), "", 1764000000))
	main.refresh_title()
	t.check("badges: in progress, solved, and solved from the board alone",
		title.badges.state_of(0) == DailyStatus.State.IN_PROGRESS
		and title.badges.state_of(1) == DailyStatus.State.SOLVED
		and title.badges.state_of(2) == DailyStatus.State.NOT_STARTED
		and title.badges.state_of(4) == DailyStatus.State.SOLVED)
	t.check("badges: the tooltip spells the states out", title.badges.tooltip_text.contains("Easy: in progress")
		and title.badges.tooltip_text.contains("Medium: solved"), title.badges.tooltip_text)
	t.check("title: the logo mark and the name", title.logo.is_visible_in_tree() and title.logo.size.x > 0.0)
	await _free(t, main)


func _test_buttons_wired(t: TestRunner) -> void:
	mobile[0] = true
	var main: Main = await _spawn(t)
	main._open_game(GameState.new(U.daily_puzzle(TODAY, 2)), GameScreen.Mode.PLAY)
	main.game_screen.state.set_paused(true)
	main.open_settings()
	await _frames(t, 1)
	var unwired: Array[String] = []
	_collect_unwired(main, unwired)
	t.check("buttons: every button (Settings panel, gear, cover) still made or wired by UiTheme",
		unwired.is_empty(), str(unwired))
	main.settings_panel.close()
	main.game_screen.bind(null)
	mobile[0] = false
	await _free(t, main)


func _collect_unwired(node: Node, out: Array[String]) -> void:
	var b := node as BaseButton
	if b != null and not b.has_meta(UiTheme.WIRED_META):
		out.append(str(b.get_path()))
	for child in node.get_children():
		_collect_unwired(child, out)


# --- Layouts ---------------------------------------------------------------------------------

## The title's new elements and the Settings panel at every test_phone size.
func _test_layouts(t: TestRunner) -> void:
	var cases: Array = [
		[Vector2i(540, 960), true], [Vector2i(540, 1200), true], [Vector2i(1080, 2400), true],
		[Vector2i(540, 960), false], [Vector2i(700, 1300), false],
		[Vector2i(768, 1024), true], [Vector2i(1600, 2560), true],
		[Vector2i(2400, 1080), true], [Vector2i(1600, 720), true], [Vector2i(1280, 720), true],
		[Vector2i(1280, 720), false], [Vector2i(1920, 1080), false],
	]
	for c: Array in cases:
		await _check_layout(t, c[0], c[1])


func _check_layout(t: TestRunner, window: Vector2i, p_touch: bool) -> void:
	mobile[0] = p_touch
	var main: Main = await _spawn(t, p_touch, window)
	var tag: String = "feel %dx%d %s" % [window.x, window.y, "touch" if p_touch else "desktop"]
	var layout: ScreenLayout = main.layout
	var title: TitleScreen = main.title_screen
	# The fullest title: three earlier dailies.
	main.store.put_game(GameState.new(U.daily_puzzle(TODAY, 0)))
	for i in 3:
		var g := GameState.new(U.daily_puzzle(Daily.add_days(TODAY, -1 - i), 2))
		g.add_elapsed(30.0)
		main.store.put_game(g)
	main.refresh_title()
	await _frames(t, 2)
	phone._check_screen(t, tag + " title", title, layout)
	var safe: Rect2 = layout.content_rect(t.root.get_visible_rect()).grow(0.5)
	var gear: Rect2 = title.settings_button.get_global_rect()
	t.check(tag + " title: logo, badges and gear inside the safe area", safe.encloses(title.logo.get_global_rect())
		and safe.encloses(title.badges.get_global_rect()) and safe.encloses(gear))
	t.check(tag + " title: the gear is at least the tap target", gear.size.x >= layout.min_target() - 0.01
		and gear.size.y >= layout.min_target() - 0.01, str(gear.size))
	var content: Array[Rect2] = [title.logo.get_global_rect(), title.badges.get_global_rect(),
		_text_rect(title._title), _text_rect(title.date_label)]
	var clear: bool = true
	for r: Rect2 in content:
		clear = clear and not r.grow(-0.5).intersects(gear)
	t.check(tag + " title: the gear clears the logo, name, date and badges", clear)
	t.check(tag + " title: the column fits the height",
		title._column.get_combined_minimum_size().y <= layout.content_rect(t.root.get_visible_rect()).size.y + 0.5)
	if not layout.is_portrait() or t.root.get_visible_rect().size.y >= 1150.0:
		t.check(tag + " title: room for the logo above the name", title.is_logo_above())
	var gm := GameState.new(U.daily_puzzle(TODAY, 4))
	main._open_game(gm, GameScreen.Mode.PLAY)
	await _frames(t, 2)
	var gs: GameScreen = main.game_screen
	t.check(tag + " game: the Grandmaster header chip fits its slot (the date drops if it must)",
		gs.title_chip.get_combined_minimum_size().x <= gs.placed.title.size.x + 0.5,
		"%s in %s" % [gs.title_chip.get_combined_minimum_size(), gs.placed.title])
	gs.bind(null)
	main.show_title()
	main.open_settings()
	await _frames(t, 2)
	var panel: SettingsPanel = main.settings_panel
	phone._check_screen(t, tag + " settings", main, layout, panel)
	t.check(tag + " settings: the card inside the safe area", safe.encloses(panel.card_rect()))
	t.check(tag + " settings: Vibration only on phones", panel.vibration_buttons[0].is_visible_in_tree() == p_touch)
	panel.close()
	mobile[0] = false
	await _free(t, main)


## Where a centred label's text really is (its rect may be wider).
static func _text_rect(l: Label) -> Rect2:
	var r: Rect2 = l.get_global_rect()
	var w: float = l.get_theme_font(&"font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		l.get_theme_font_size(&"font_size")).x
	return Rect2(r.get_center().x - w * 0.5, r.position.y, w, r.size.y)
