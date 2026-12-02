extends RefCounted
## Stage 9 visual polish: the design system (difficulty accents and their
## contrast in both palettes, the disabled look, elevations, the display and
## tabular fonts), consistent disabled states (paused, solved), the Solved
## scrim, the Back dialog hiding the pause cover's content, the pad's
## remaining cue, the breakdown's rows, the title cards' alignment and
## padding, the leaderboard's segments, and the portrait HUD band. Runs at
## the desktop size and in portrait through Main (window resized with the
## "expand" aspect, as test_phone does). Files live under user://test_tmp.

const U := preload("res://tests/test_util.gd")
const GameScene: PackedScene = preload("res://scenes/game.tscn")
const MainScene: PackedScene = preload("res://scenes/main.tscn")
const TODAY: String = "2026-11-23"


func run(t: TestRunner) -> void:
	_test_accents(t)
	_test_fonts(t)
	_test_pips(t)
	_test_large_timer_layout(t)
	_test_preview(t)
	for dark: bool in [false, true]:
		UiTheme.set_palette(Palette.dark() if dark else Palette.light())
		_test_design_tokens(t)
		await _test_disabled_states(t)
	UiTheme.set_palette(Palette.light())
	await _test_solved_scrim(t)
	await _test_confirm_hides_pause_content(t)
	await _test_pad_cue(t)
	await _test_breakdown_rows(t)
	var old_size: Vector2i = t.root.size
	t.root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	await _test_title_cards(t, Vector2i(1280, 720), false)
	await _test_title_cards(t, Vector2i(540, 960), true)
	await _test_portrait_hud(t)
	await _test_tabs(t, Vector2i(1280, 720), false)
	await _test_tabs(t, Vector2i(540, 960), true)
	await _test_buttons_wired(t)
	await _test_results_context(t)
	t.root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	t.root.content_scale_size = ScreenLayout.LANDSCAPE_DESIGN
	t.root.size = old_size
	await t.process_frame
	UiTheme.set_palette(Palette.light())
	var left: PackedStringArray = U.remove_tree(U.TEMP_ROOT)
	t.check("visual: temp files removed", left.is_empty(), ", ".join(left))


# --- Helpers -----------------------------------------------------------------

static func contrast(a: Color, b: Color) -> float:
	var la: float = a.srgb_to_linear().get_luminance()
	var lb: float = b.srgb_to_linear().get_luminance()
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


func _frames(t: TestRunner, n: int) -> void:
	for _i in n:
		await t.process_frame


func _spawn_game(t: TestRunner, game: GameState) -> GameScreen:
	var screen: GameScreen = GameScene.instantiate()
	t.root.add_child(screen)
	screen.set_process(false)
	screen.bind(game)
	await _frames(t, 2)
	return screen


func _free(t: TestRunner, node: Node) -> void:
	node.queue_free()
	await _frames(t, 2)


static func _fast_generate(date: String, difficulty: int, _token: SudokuGenerator.CancelToken) -> Puzzle:
	return U.daily_puzzle(date, difficulty)


func _spawn_main(t: TestRunner, window: Vector2i, touch: bool) -> Main:
	var dir: String = U.temp_dir("visual")
	t.root.size = window
	var main: Main = MainScene.instantiate()
	main.save_path = dir.path_join("save.json")
	main.leaderboard_path = dir.path_join("leaderboard.json")
	main.settings_path = dir.path_join("settings.json")
	main.today_fn = func() -> String: return TODAY
	main.now_fn = func() -> int: return 1764000000
	main.generate_fn = _fast_generate
	main.touch_fn = func() -> bool: return touch
	main.key_hints_fn = func() -> bool: return not touch
	main.safe_area_fn = func() -> Rect2i: return Rect2i()
	main.quit_fn = func() -> void: pass
	t.root.add_child(main)
	main.game_screen.set_process(false)
	await _frames(t, 2)
	return main


## A solved fixed game with `mistakes` (0 / 1) and `hints` (0 / 1).
static func _solved(mistakes: int, hints: int) -> GameState:
	var g: GameState = U.fixed_game()
	if mistakes > 0:
		var w: int = U.empty_cell_for(g, 3)
		g.click_cell(w)
		g.press_digit(U.wrong_digit(g, w))
		g.deselect()
	if hints > 0:
		g.hint()
	g.add_elapsed(95.0)
	for i in 81:
		if not g.is_locked(i) and g.entries[i] != g.puzzle.solution[i]:
			g.click_cell(i)
			g.press_digit(g.puzzle.solution[i])
	return g


## True if `b` shows the disabled look: disabled, and its disabled box is
## the recessed one (no shadow) with text_disabled.
static func _looks_disabled(b: Button) -> bool:
	var p: Palette = UiTheme.palette
	var sb := b.get_theme_stylebox(&"disabled") as StyleBoxFlat
	return b.disabled and sb != null and sb.bg_color == p.button_bg_disabled and sb.shadow_size == 0 \
			and b.get_theme_color(&"font_disabled_color") == p.text_disabled


## True if `b` can act and shows an enabled (raised) look.
static func _looks_enabled(b: Button) -> bool:
	var p: Palette = UiTheme.palette
	var sb := b.get_theme_stylebox(&"normal") as StyleBoxFlat
	return not b.disabled and sb != null and sb.bg_color != p.button_bg_disabled and sb.shadow_size > 0


# --- Design system -------------------------------------------------------------

func _test_accents(t: TestRunner) -> void:
	for p: Palette in [Palette.light(), Palette.dark()]:
		var label: String = "dark" if p.is_dark else "light"
		var low: Array[String] = []
		var seen: Array[Color] = []
		for d: int in Daily.DIFFICULTIES:
			var c: Color = p.difficulty_accent(d)
			seen.append(c)
			for surface: String in ["background", "button_bg", "button_bg_hover", "panel_bg", "row_alt"]:
				var r: float = contrast(c, p.get(surface))
				if r < 4.5:
					low.append("%s/%s %.2f" % [Daily.display_name(d), surface, r])
			var on: float = contrast(p.text_on_accent, c)
			if on < 4.5:
				low.append("text_on_accent/%s %.2f" % [Daily.display_name(d), on])
			# The "today" leaderboard row (accent at 18% over the panel).
			var hl: Color = p.panel_bg.blend(Color(c, UiTheme.ROW_HIGHLIGHT_ALPHA))
			for txt: String in ["text", "text_penalty"]:  # the rank turns `text` on this row
				var r: float = contrast(p.get(txt), hl)
				if r < 4.5:
					low.append("%s/today row %s %.2f" % [txt, Daily.display_name(d), r])
		t.check(("accents %s: each >= 4.5:1 on the background, buttons (and hover), panels and rows; text on each"
			+ " and on its today row >= 4.5:1") % label, low.is_empty(), str(low))
		var far: bool = true
		for c: Color in seen:
			for primary: Color in [p.button_bg_active, p.accent, p.selected_outline]:
				var dist: float = Vector3(c.r - primary.r, c.g - primary.g, c.b - primary.b).length()
				far = far and dist > 0.2
		t.check("accents %s: none is the UI primary blue (active / selected)" % label, far)
		var distinct: bool = true
		for i in seen.size():
			for j in range(i + 1, seen.size()):
				if seen[i].is_equal_approx(seen[j]):
					distinct = false
		t.check("accents %s: five distinct colours" % label, distinct)
		t.check("accents %s: out-of-range difficulties clamp" % label,
			p.difficulty_accent(-3) == p.difficulty_easy and p.difficulty_accent(9) == p.difficulty_grandmaster)
		t.check("palette %s: penalty values on panels >= 4.5:1" % label,
			contrast(p.text_penalty, p.panel_bg) >= 4.5, "%.2f" % contrast(p.text_penalty, p.panel_bg))
		t.check("palette %s: pad dots >= 3:1 on buttons (non-text)" % label,
			contrast(p.pad_cue, p.button_bg) >= 3.0 and contrast(p.pad_cue_active, p.button_bg_active) >= 3.0)
		t.check("palette %s: the done check >= 3:1 on buttons (non-text)" % label,
			contrast(p.solved, p.button_bg) >= 3.0)
		t.check("palette %s: the disabled look differs from every enabled look" % label,
			p.button_bg_disabled != p.button_bg and p.button_bg_disabled != p.button_bg_hover
			and p.text_disabled != p.text)


func _test_design_tokens(t: TestRunner) -> void:
	var p: Palette = UiTheme.palette
	var tag: String = "tokens %s" % ("dark" if p.is_dark else "light")
	var b := Button.new()
	UiTheme.style_button(b)
	var normal := b.get_theme_stylebox(&"normal") as StyleBoxFlat
	var pressed := b.get_theme_stylebox(&"pressed") as StyleBoxFlat
	var disabled := b.get_theme_stylebox(&"disabled") as StyleBoxFlat
	t.check(tag + ": an enabled button is raised (soft shadow), radius CORNER_RADIUS",
		normal.shadow_size == UiTheme.SHADOW_SIZE[UiTheme.Elevation.RAISED] and normal.shadow_offset.y > 0.0
		and normal.corner_radius_top_left == UiTheme.CORNER_RADIUS and normal.shadow_color.a > 0.0)
	t.check(tag + ": a press drops the shadow and changes the fill (darker in light)",
		pressed.shadow_size == 0 and pressed.bg_color == p.button_bg_down and pressed.bg_color != normal.bg_color
		and (p.is_dark or pressed.bg_color.get_luminance() < normal.bg_color.get_luminance()))
	t.check(tag + ": disabled is recessed (own fill, no border, no shadow, muted text)",
		disabled.shadow_size == 0 and disabled.bg_color == p.button_bg_disabled
		and disabled.border_width_top == 0 and disabled.border_width_left == 0
		and b.get_theme_color(&"font_disabled_color") == p.text_disabled)
	t.check(tag + ": an enabled button has a border, lighter than its fill in dark mode",
		normal.border_width_top > 0 and (not p.is_dark
			or normal.border_color.get_luminance() > normal.bg_color.get_luminance()))
	b.free()
	var panel: StyleBoxFlat = UiTheme.panel_box()
	var card: StyleBoxFlat = UiTheme.card_box()
	t.check(tag + ": radii scale small < standard < large, panels use the large one",
		UiTheme.RADIUS_SMALL < UiTheme.CORNER_RADIUS and UiTheme.CORNER_RADIUS < UiTheme.RADIUS_LARGE
		and panel.corner_radius_top_left == UiTheme.RADIUS_LARGE and card.corner_radius_top_left == UiTheme.CORNER_RADIUS)
	t.check(tag + ": elevation shadows grow RAISED < CARD < OVERLAY",
		UiTheme.SHADOW_SIZE[UiTheme.Elevation.RAISED] < card.shadow_size and card.shadow_size < panel.shadow_size
		and panel.shadow_color == p.panel_shadow)


func _test_fonts(t: TestRunner) -> void:
	var display := UiTheme.display_font() as FontVariation
	var numeric := UiTheme.numeric_font() as FontVariation
	var both := UiTheme.display_numeric_font() as FontVariation
	var ts: TextServer = TextServerManager.get_primary_interface()
	var tnum: int = ts.name_to_tag("tnum")
	t.check("fonts: the display weight is a bolder variation of the default font",
		display.base_font == ThemeDB.fallback_font and display.variation_embolden > 0.0
		and both.variation_embolden == display.variation_embolden)
	t.check("fonts: times ask for tabular figures (tnum)", numeric.opentype_features.get(tnum, 0) == 1
		and both.opentype_features.get(tnum, 0) == 1 and numeric.variation_embolden == 0.0)
	t.check("fonts: the default font supports tnum", (ThemeDB.fallback_font as FontFile)
		.get_supported_feature_list().has(tnum))
	var equal: bool = true
	var detail: String = ""
	for f: Font in [numeric, both]:
		for fs: int in [20, 44, 60]:
			var w0: float = f.get_string_size("0", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			for d in range(1, 10):
				var w: float = f.get_string_size(str(d), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				if not is_equal_approx(w, w0):
					equal = false
					detail = "%d at %d: %.1f vs %.1f" % [d, fs, w, w0]
			var a: float = f.get_string_size("11:11", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var b: float = f.get_string_size("08:48", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			if not is_equal_approx(a, b):
				equal = false
				detail = "11:11 %.1f vs 08:48 %.1f at %d" % [a, b, fs]
	t.check("fonts: every digit has the same advance, so times never shift width", equal, detail)


func _test_pips(t: TestRunner) -> void:
	var pips := DifficultyPips.new()
	pips.difficulty = -2
	var low: bool = pips.level() == 1 and pips.fill_color() == UiTheme.palette.difficulty_easy
	pips.difficulty = 11
	var high: bool = pips.level() == DifficultyPips.COUNT and pips.fill_color() == UiTheme.palette.difficulty_grandmaster
	t.check("pips: out-of-range difficulties clamp to one / five pips and the end accents", low and high)
	pips.difficulty = 2
	pips.fill_override = Color.WHITE
	t.check("pips: an override replaces the accent", pips.fill_color() == Color.WHITE and pips.level() == 3)
	pips.free()


## GameLayout picks the large portrait timer only when the board keeps its
## full width with it (pure).
func _test_large_timer_layout(t: TestRunner) -> void:
	var l := ScreenLayout.new(ScreenLayout.Mode.PORTRAIT, true)
	var small := Vector2(516.0, 96.0)
	var large := Vector2(516.0, 118.0)
	var tall: GameLayout = GameLayout.compute(Rect2(0, 0, 540, 1200), l, 33.0, small, true, large)
	var short: GameLayout = GameLayout.compute(Rect2(0, 0, 540, 960), l, 33.0, small, true, large)
	var full_w: float = 540.0 - GameLayout.MARGIN * 2.0
	t.check("layout: 540x1200 takes the large timer with the board at full width",
		tall.large_timer and tall.board.size.x == full_w and tall.hud.size.y >= large.y)
	t.check("layout: 540x960 keeps the normal timer (the large one would shrink the board)",
		not short.large_timer and short.hud.size.y >= small.y)
	for g: GameLayout in [tall, short]:
		t.check("layout %d: HUD_BOARD_GAP above the board, BOARD_PAD_GAP below, pad block as wide as the board"
			% int(g.frame.size.y),
			absf(g.board.position.y - g.hud.end.y - GameLayout.HUD_BOARD_GAP) < 0.5
			and absf(g.pad.position.y - g.board.end.y - GameLayout.BOARD_PAD_GAP) < 0.5
			and absf(g.pad.merge(g.actions).size.x - g.board.size.x) <= 3.0,
			"%s %s %s" % [g.board, g.pad, g.actions])
	t.check("layout: leftover height makes the pad rows taller first", tall.pad_button.y > short.pad_button.y)


## Leaderboard.preview(): rank, best and streak a result would get, without
## changing the board.
func _test_preview(t: TestRunner) -> void:
	var board := Leaderboard.new("")
	for i in 3:
		var e := Leaderboard.Entry.new()
		e.date = Daily.add_days(TODAY, -1 - i)
		e.difficulty = 1
		e.score_s = 200 + i * 10
		e.elapsed_s = e.score_s
		board.add(e)
	var mine := Leaderboard.Entry.new()
	mine.date = TODAY
	mine.difficulty = 1
	mine.score_s = 205
	mine.elapsed_s = 205
	var pv: Dictionary = board.preview(mine, TODAY)
	t.check("preview: rank, best, not a new best, streak including today",
		pv["rank"] == 2 and pv["best_s"] == 200 and not pv["new_best"] and pv["streak"] == 4
		and board.entries.size() == 3, str(pv))
	mine.score_s = 150
	pv = board.preview(mine, TODAY)
	t.check("preview: a new personal best", pv["rank"] == 1 and pv["best_s"] == 150 and pv["new_best"])


# --- Disabled states -------------------------------------------------------------

func _test_disabled_states(t: TestRunner) -> void:
	UiTheme.set_palette(Palette.light())
	var game: GameState = U.fixed_game()
	game.click_cell(U.empty_cell_for(game, 3))
	game.press_digit(3)  # something to undo
	var screen: GameScreen = await _spawn_game(t, game)
	var enabled: Array[String] = []
	for b: Button in [screen.hint_button, screen.undo_button, screen.pause_button, screen.back_button]:
		if not _looks_enabled(b):
			enabled.append(b.name)
	for d in range(1, 10):
		if screen.pad.looks_disabled(d) or not _looks_enabled(screen.pad.buttons[d - 1]):
			enabled.append("Digit%d" % d)
	t.check("states: playing, every control that can act looks enabled", enabled.is_empty(), str(enabled))
	t.check("states: playing, Erase with nothing to erase looks disabled",
		not game.can_erase() and _looks_disabled(screen.erase_button))

	game.set_paused(true)
	await _frames(t, 1)
	var wrong: Array[String] = []
	for b: Button in [screen.hint_button, screen.erase_button, screen.undo_button]:
		if not _looks_disabled(b):
			wrong.append(b.name)
	for d in range(1, 10):
		if not screen.pad.looks_disabled(d) or not _looks_disabled(screen.pad.buttons[d - 1]):
			wrong.append("Digit%d" % d)
	t.check("states: paused, Hint / Erase / Undo and every pad digit look disabled", wrong.is_empty(), str(wrong))
	t.check("states: paused, Resume (Pause button) and Back still look enabled",
		_looks_enabled(screen.pause_button) and _looks_enabled(screen.back_button))
	await _free(t, screen)

	var solved: GameState = _solved(1, 1)
	screen = await _spawn_game(t, solved)
	t.check("states: solved, the Solved panel is up", screen.solved_panel.visible)
	wrong.clear()
	for b: Button in [screen.hint_button, screen.erase_button, screen.undo_button, screen.pause_button]:
		if not _looks_disabled(b):
			wrong.append(b.name)
	t.check("states: solved, Hint / Erase / Undo / Pause all look disabled", wrong.is_empty(), str(wrong))
	var pad_ok: bool = true
	for d in range(1, 10):
		pad_ok = pad_ok and screen.pad.is_done(d) and _looks_enabled(screen.pad.buttons[d - 1]) \
				and not screen.pad.looks_disabled(d)
	t.check("states: solved, the pad can still toggle highlights, so it looks enabled (with done checks)",
		pad_ok and _looks_enabled(screen.back_button))
	await _free(t, screen)


func _test_solved_scrim(t: TestRunner) -> void:
	var screen: GameScreen = await _spawn_game(t, _solved(0, 0))
	var scrim: Control = screen.solved_scrim
	t.check("scrim: shown with the Solved panel, covering the board, under the panel",
		scrim.visible and screen.solved_panel.visible and scrim.get_global_rect().is_equal_approx(screen.board.get_global_rect())
		and scrim.get_index() < screen.solved_panel.get_parent().get_index()
		and scrim.get_index() > screen.board.get_index())
	t.check("scrim: never takes clicks", scrim.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	screen.solved_panel.continue_button.pressed.emit()
	await _frames(t, 1)
	t.check("scrim: gone with the panel after Continue", not scrim.visible and not screen.solved_panel.visible)
	await _free(t, screen)


func _test_confirm_hides_pause_content(t: TestRunner) -> void:
	var screen: GameScreen = await _spawn_game(t, U.fixed_game())
	screen.state.set_paused(true)
	await _frames(t, 1)
	var overlay: PauseOverlay = screen.pause_overlay
	t.check("pause cover: paused shows Paused and Resume", overlay.visible and overlay.is_content_shown()
		and overlay.resume_button.is_visible_in_tree())
	screen.request_back()
	await _frames(t, 1)
	t.check("pause cover: behind the Back dialog only the plain cover shows (no clipped Paused / Resume)",
		screen.confirm.is_open() and overlay.visible and not overlay.is_content_shown()
		and not overlay.resume_button.is_visible_in_tree() and not overlay.note.is_visible_in_tree())
	screen.go_back()  # Stay (the game was already paused, so it stays paused)
	await _frames(t, 1)
	t.check("pause cover: Stay brings Paused and Resume back", not screen.confirm.is_open()
		and screen.state.paused and overlay.is_content_shown() and overlay.resume_button.is_visible_in_tree())
	await _free(t, screen)


# --- Pad cue and breakdown ---------------------------------------------------

func _test_pad_cue(t: TestRunner) -> void:
	var game: GameState = U.fixed_game()
	var screen: GameScreen = await _spawn_game(t, game)
	var ok: bool = true
	for d in range(1, 10):
		ok = ok and screen.pad.count_text(d) == str(game.remaining(d)) \
				and screen.pad.is_done(d) == (game.remaining(d) == 0)
	t.check("pad cue: tells the remaining count per digit", ok)
	# Place every copy of one digit: its cue becomes the check.
	var d: int = 0
	for cand in range(1, 10):
		if game.remaining(cand) > 0:
			d = cand
			break
	for i in 81:
		if not game.is_locked(i) and game.puzzle.solution[i] == d and game.entries[i] != d:
			game.click_cell(i)
			game.press_digit(d)
	await _frames(t, 1)
	t.check("pad cue: all nine placed -> the check, the button still enabled",
		game.remaining(d) == 0 and screen.pad.is_done(d) and screen.pad.count_text(d) == "0"
		and not screen.pad.buttons[d - 1].disabled and not screen.pad.looks_disabled(d))
	game.set_paused(true)
	await _frames(t, 1)
	var blank: bool = true
	for k in range(1, 10):
		blank = blank and screen.pad.count_text(k) == "" and not screen.pad.is_done(k)
	t.check("pad cue: blank while paused (no dots, no check)", blank)
	await _free(t, screen)


func _test_breakdown_rows(t: TestRunner) -> void:
	var screen: GameScreen = await _spawn_game(t, _solved(0, 0))
	var bd: ResultBreakdown = screen.solved_panel.breakdown
	t.check("breakdown: a clean solve shows only 'No mistakes · no hints' under the hero time",
		bd.is_clean() and bd.clean_label.visible and not bd.time_name.is_visible_in_tree()
		and not bd.mistakes_name.is_visible_in_tree() and not bd.hints_name.is_visible_in_tree()
		and not bd.total_name.is_visible_in_tree()
		and screen.solved_panel.hero_label.text == bd.total_value.text)
	screen.bind(_solved(1, 0))
	await _frames(t, 1)
	t.check("breakdown: one mistake, no hint -> Time and Mistakes rows, no Hints row",
		not bd.clean_label.visible and bd.time_name.is_visible_in_tree() and bd.mistakes_name.is_visible_in_tree()
		and not bd.hints_name.is_visible_in_tree() and bd.mistakes_value.text == "+0:30")
	screen.bind(_solved(1, 1))
	await _frames(t, 1)
	t.check("breakdown: mistake and hint -> both penalty rows; the hero is the total",
		bd.mistakes_name.is_visible_in_tree() and bd.hints_name.is_visible_in_tree()
		and screen.solved_panel.hero_label.text == TimeFormat.format_time(screen.state.score_seconds()))
	await _free(t, screen)
	var solo := ResultBreakdown.new()
	t.root.add_child(solo)
	solo.show_result(_solved(1, 1))
	await _frames(t, 1)
	t.check("breakdown: with show_total the Total row and rule show (and say Total)",
		solo.total_name.is_visible_in_tree() and solo.total_name.text == "Total")
	solo.queue_free()
	await _frames(t, 1)


# --- Screens --------------------------------------------------------------------

func _test_title_cards(t: TestRunner, window: Vector2i, portrait: bool) -> void:
	var main: Main = await _spawn_main(t, window, false)
	main.store.put_game(U.solved_daily(TODAY, 1, 300.0))
	var busy := GameState.new(U.daily_puzzle(TODAY, 0))
	busy.add_elapsed(754.0)
	busy.click_cell(U.empty_cell_for(busy, 3))
	busy.press_digit(3)
	main.store.put_game(busy)
	main.refresh_title()
	await _frames(t, 2)
	var title: TitleScreen = main.title_screen
	var tag: String = "%dx%d title" % [window.x, window.y]
	var names_y: Array[float] = []
	var status_y: Array[float] = []
	var pad_ok: bool = true
	var detail: String = ""
	for i in title.cards.size():
		var name_label: Label = title.card_names[i]
		var font: Font = name_label.get_theme_font(&"font")
		names_y.append(name_label.get_global_rect().position.y - title.cards[i].get_global_rect().position.y)
		status_y.append(title.card_statuses[i].get_global_rect().position.y - title.cards[i].get_global_rect().position.y)
		var text_w: float = font.get_string_size(name_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			name_label.get_theme_font_size(&"font_size")).x
		var card_r: Rect2 = title.cards[i].get_global_rect()
		var room: float = (card_r.size.x - text_w) * 0.5 if not portrait \
				else title._card_heads[i].get_global_rect().end.x - (name_label.get_global_rect().position.x + text_w)
		if room < 12.0:
			pad_ok = false
			detail = "%s room %.1f" % [name_label.text, room]
		t.check(tag + ": %s card shows its pip meter in its accent" % name_label.text,
			title.card_pips[i].is_visible_in_tree() and title.card_pips[i].difficulty == i
			and title.card_pips[i].fill_color() == UiTheme.palette.difficulty_accent(i))
	var aligned: bool = true
	for i in range(1, names_y.size()):
		aligned = aligned and is_equal_approx(names_y[i], names_y[0]) and is_equal_approx(status_y[i], status_y[0])
	t.check(tag + ": every card's name and status sit at the same height", aligned,
		"%s / %s" % [names_y, status_y])
	var one_line: bool = true
	for i in title.cards.size():
		for l: Label in [title.card_statuses[i], title.card_times[i], title.card_details[i]]:
			one_line = one_line and l.get_line_count() <= 1
	t.check(tag + ": no card line wraps (status and time on their own lines)", one_line)
	var footers: bool = true
	for i in title.cards.size():
		var f: Rect2 = title.card_footers[i].get_global_rect()
		var c: Rect2 = title.cards[i].get_global_rect()
		footers = footers and c.encloses(f) and (portrait or absf(f.end.y - c.end.y) < 1.0)
	t.check(tag + ": each card's footer sits inside it, on its bottom edge in landscape", footers)
	t.check(tag + ": Grandmaster has room around its name (>= 12 each side)", pad_ok, detail)
	await _free(t, main)


func _test_portrait_hud(t: TestRunner) -> void:
	for window: Vector2i in [Vector2i(540, 1200), Vector2i(540, 960)]:
		var main: Main = await _spawn_main(t, window, true)
		var g := GameState.new(U.daily_puzzle(TODAY, 2))
		g.add_elapsed(754.0)
		var w: int = U.empty_cell_for(g, 3)
		g.click_cell(w)
		g.press_digit(U.wrong_digit(g, w))  # a penalty to align
		main._open_game(g, GameScreen.Mode.PLAY)
		await _frames(t, 2)
		var gs: GameScreen = main.game_screen
		var tag: String = "%dx%d portrait HUD" % [window.x, window.y]
		var hud_r: Rect2 = gs.hud.get_global_rect()
		t.check(tag + ": the HUD content sits at the bottom of its band, HUD_BOARD_GAP above the board",
			absf(gs.stats_row.get_global_rect().end.y - hud_r.end.y) < 1.0
			and absf(gs.placed.board.position.y - gs.placed.hud.end.y - GameLayout.HUD_BOARD_GAP) < 0.5,
			"%s %s" % [gs.placed.hud, gs.placed.board])
		t.check(tag + ": the timer row is centred",
			absf(gs.time_row.get_global_rect().get_center().x - hud_r.get_center().x) < 40.0)
		var time_base: float = gs.time_label.get_global_rect().position.y \
				+ gs.time_label.get_theme_font(&"font").get_ascent(gs.time_label.get_theme_font_size(&"font_size"))
		var pen_r: Rect2 = gs.penalty_label.get_global_rect()
		var pen_font: Font = gs.penalty_label.get_theme_font(&"font")
		var pen_size: int = gs.penalty_label.get_theme_font_size(&"font_size")
		var pen_base: float = pen_r.end.y - gs.penalty_label.get_theme_stylebox(&"normal").content_margin_bottom \
				- pen_font.get_descent(pen_size)
		t.check(tag + ": the penalty sits on the timer's baseline", gs.penalty_label.text != ""
			and absf(time_base - pen_base) <= 2.0, "%.1f vs %.1f" % [time_base, pen_base])
		# Full width, or (on the shortest screens) cells still at the tap target.
		var full_w: float = window.x - GameLayout.MARGIN * 2.0
		t.check(tag + ": the board keeps its width",
			gs.placed.board.size.x >= minf(full_w, ScreenLayout.PORTRAIT_MIN_TARGET * 9.0))
		if window.y >= 1200:
			t.check(tag + ": a tall screen gets the large timer",
				gs.time_label.get_theme_font_size(&"font_size") == UiTheme.PORTRAIT_TIME_FONT_SIZE_LARGE)
		await _free(t, main)


func _test_tabs(t: TestRunner, window: Vector2i, portrait: bool) -> void:
	var main: Main = await _spawn_main(t, window, portrait)
	main._open_board(4, null)
	await _frames(t, 2)
	var lb: LeaderboardScreen = main.leaderboard_screen
	var tag: String = "%dx%d tabs" % [window.x, window.y]
	var font: Font = lb.get_theme_default_font()
	var row_y: float = lb.tab_buttons[0].get_global_rect().position.y
	var ok: bool = true
	var detail: String = ""
	for i in lb.tab_buttons.size():
		var b: Button = lb.tab_buttons[i]
		var r: Rect2 = b.get_global_rect()
		var w: float = font.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size(&"font_size")).x
		if absf(r.position.y - row_y) > 0.5 or (r.size.x - w) * 0.5 < 10.0:
			ok = false
			detail = "%s %s text %.0f" % [b.text, r, w]
		if i > 0 and r.position.x < lb.tab_buttons[i - 1].get_global_rect().end.x:
			ok = false
			detail = "%s overlaps" % b.text
	t.check(tag + ": one row of five segments, each name padded >= 10 each side", ok, detail)
	var track: Rect2 = lb._tabs_track.get_global_rect()
	var inside: bool = true
	for b: Button in lb.tab_buttons:
		inside = inside and track.encloses(b.get_global_rect())
	t.check(tag + ": the segments sit inside one track", inside)
	var on := lb.tab_buttons[4].get_theme_stylebox(&"normal") as StyleBoxFlat
	var off := lb.tab_buttons[0].get_theme_stylebox(&"normal") as StyleBoxFlat
	t.check(tag + ": the selected segment is filled with its accent, the others clear",
		on.bg_color == UiTheme.palette.difficulty_grandmaster and off.bg_color.a == 0.0
		and lb.tab_buttons[4].get_theme_color(&"font_color") == UiTheme.palette.text_on_accent)
	await _free(t, main)


## Every button on every screen went through UiTheme's one entry point
## (make_button / wire_button: the Stage 10 feedback seam).
func _test_buttons_wired(t: TestRunner) -> void:
	var main: Main = await _spawn_main(t, Vector2i(1280, 720), false)
	var busy := GameState.new(U.daily_puzzle(TODAY, 2))
	busy.add_elapsed(30.0)
	main.store.put_game(busy)
	main.store.put_game(GameState.new(U.daily_puzzle(Daily.add_days(TODAY, -1), 1)))
	var old := GameState.new(U.daily_puzzle(Daily.add_days(TODAY, -1), 1))
	old.add_elapsed(20.0)
	main.store.put_game(old)
	main.refresh_title()
	main._open_game(U.fixed_game(), GameScreen.Mode.PLAY)
	main.game_screen.request_back()
	await _frames(t, 1)
	var unwired: Array[String] = []
	_collect_unwired(main, unwired)
	t.check("buttons: every button is made or wired by UiTheme", unwired.is_empty(), str(unwired))
	await _free(t, main)


func _collect_unwired(node: Node, out: Array[String]) -> void:
	var b := node as BaseButton
	if b != null and not b.has_meta(UiTheme.WIRED_META):
		out.append(str(b.get_path()))
	for child in node.get_children():
		_collect_unwired(child, out)


## The results card's stat tiles come from the board (Main previews the
## result: rank, best, streak).
func _test_results_context(t: TestRunner) -> void:
	var main: Main = await _spawn_main(t, Vector2i(1280, 720), false)
	for i in 3:
		main.leaderboard.add(Leaderboard.Entry.from_game(U.solved_daily(Daily.add_days(TODAY, -1 - i), 0, 50.0),
			"", 1764000000 + i))
	var g: GameState = U.solved_daily(TODAY, 0, 400.0)
	main._open_results(g)
	await _frames(t, 1)
	var rs: ResultsScreen = main.results_screen
	var best: int = main.leaderboard.top(0, "", 1)[0].score_s
	t.check("results: rank, personal best and streak tiles", rs.rank_value.text == "#4"
		and rs.best_value.text == TimeFormat.format_time(best) and rs.best_caption.text == "Personal best"
		and rs.streak_value.text == "4", "%s %s %s" % [rs.rank_value.text, rs.best_value.text, rs.streak_value.text])
	var card := rs._panel.get_theme_stylebox(&"panel") as StyleBoxFlat
	t.check("results: the card sits on the background (CARD elevation, not a dialog's)",
		card.shadow_size == UiTheme.SHADOW_SIZE[UiTheme.Elevation.CARD]
		and rs.heading.get_theme_color(&"font_color") == UiTheme.palette.text)
	await _free(t, main)
