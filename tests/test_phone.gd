extends RefCounted
## Stage 6 phones: the layout helpers (orientation from the window, design
## canvases, safe-area insets, minimum sizes, the game geometry), Main
## switching layouts as the window changes shape (state, selection,
## highlight, pause and time kept), every screen at phone and desktop sizes
## (nothing interactive off the canvas or the safe area, nothing overlapping,
## text and tap targets at the PLAN.md minimums), key hint lines hidden on
## touch, the Android back button on each screen, and the background pause +
## save. The window is resized with the project's "expand" aspect; the touch
## and key-hint flags and the safe area are injected (Main.touch_fn /
## key_hints_fn / safe_area_fn). Files live under user://test_tmp.

const U := preload("res://tests/test_util.gd")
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
## Injected into Main (index 0), so a test can flip them.
var touch: Array[bool] = [false]
var key_hints: Array[bool] = [true]
var safe_area: Array[Rect2i] = [Rect2i()]
var quits: Array[int] = [0]
var saves: Array[int] = [0]


func run(t: TestRunner) -> void:
	_test_orientation_math(t)
	_test_insets_math(t)
	_test_minimums(t)
	_test_game_geometry(t)
	_test_project_settings(t)
	var old_size: Vector2i = t.root.size
	t.root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	await _test_switch_keeps_game(t)
	await _test_all_layouts(t)
	await _test_safe_area(t)
	await _test_key_hints(t)
	await _test_touch_wording(t)
	await _test_back_button(t)
	await _test_esc_matches_back(t)
	await _test_background_save(t)
	t.root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	t.root.content_scale_size = ScreenLayout.LANDSCAPE_DESIGN
	t.root.size = old_size
	await t.process_frame
	UiTheme.set_palette(Palette.light())
	var left: PackedStringArray = U.remove_tree(U.TEMP_ROOT)
	t.check("phone: temp files removed", left.is_empty(), ", ".join(left))


# --- Helpers -----------------------------------------------------------------

static func _fast_generate(date: String, difficulty: int, _token: SudokuGenerator.CancelToken) -> Puzzle:
	return U.daily_puzzle(date, difficulty)


## `p_touch` also stands for a phone (no key hints) unless `p_keys` says
## otherwise (0 = no hints, 1 = hints, -1 = not p_touch).
func _spawn(t: TestRunner, window: Vector2i, p_touch: bool = false, p_keys: int = -1) -> Main:
	dir = U.temp_dir("phone")
	touch[0] = p_touch
	key_hints[0] = (not p_touch) if p_keys < 0 else p_keys == 1
	safe_area[0] = Rect2i()
	quits[0] = 0
	saves[0] = 0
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
	main.safe_area_fn = func() -> Rect2i: return safe_area[0]
	main.quit_fn = func() -> void: quits[0] += 1
	t.root.add_child(main)
	main.game_screen.save_requested.connect(func() -> void: saves[0] += 1)
	ft = FakeTime.new()
	main.game_screen.set_process(false)
	main.game_screen.time_source = ft.now
	await _frames(t, 2)
	return main


func _frames(t: TestRunner, n: int) -> void:
	for _i in n:
		await t.process_frame


func _free(t: TestRunner, node: Node) -> void:
	node.queue_free()
	await _frames(t, 2)


## Resize the window and let the layout settle.
func _resize(t: TestRunner, window: Vector2i) -> void:
	t.root.size = window
	await _frames(t, 2)


func _canvas(t: TestRunner) -> Rect2:
	return t.root.get_visible_rect()


## A game in progress with a mistake, a hint, a selection and a highlight.
func _busy_game(date: String = TODAY, difficulty: int = 1) -> GameState:
	var g := GameState.new(U.daily_puzzle(date, difficulty))
	g.add_elapsed(125.0)
	var w: int = U.empty_cell_for(g, 3)
	g.click_cell(w)
	g.press_digit(U.wrong_digit(g, w))
	g.click_cell(U.empty_cell_for(g, 8))
	g.hint()
	g.click_cell(U.empty_cell_for(g, 7))
	g.toggle_highlight(5)
	return g


## Fill the save and the leaderboard so every screen shows its fullest
## content: three earlier unfinished dailies, today's Easy in progress,
## Medium solved, and a top 10 (plus one below it) for Medium.
func _populate(main: Main) -> Leaderboard.Entry:
	main.store.put_game(_busy_game(TODAY, 0))
	for i in 3:
		main.store.put_game(_busy_game(Daily.add_days(TODAY, -1 - i), 2))
	var low: Leaderboard.Entry = null
	for i in 11:
		var g: GameState = U.solved_daily(Daily.add_days(TODAY, -i), 1, 300.0 + i * 31.0)
		if i == 3:
			g = _solved_with_penalties(Daily.add_days(TODAY, -i), 1, 300.0 + i * 31.0)
		var e: Leaderboard.Entry = main.leaderboard.add(Leaderboard.Entry.from_game(g, "Wendelinewww", 1764000000 + i))
		if i == 10:
			low = e
	main.store.put_game(U.solved_daily(TODAY, 1, 300.0))
	main.store.set_submitted(TODAY, 1)
	main.refresh_title()
	return low


## A solved daily with one mistake and one hint (+1:30), so the leaderboard
## shows its widest columns.
static func _solved_with_penalties(date: String, difficulty: int, extra_seconds: float) -> GameState:
	var g := GameState.new(U.daily_puzzle(date, difficulty))
	g.add_elapsed(extra_seconds)
	var w: int = U.empty_cell_for(g, 3)
	g.click_cell(w)
	g.press_digit(U.wrong_digit(g, w))
	g.deselect()
	g.hint()
	for i in SudokuGrid.SIZE:
		if not g.is_locked(i) and g.entries[i] != g.puzzle.solution[i]:
			g.click_cell(i)
			g.press_digit(g.puzzle.solution[i])
	return g


## Every visible control under `node` (depth first).
static func _visible_controls(node: Node, out: Array[Control]) -> void:
	for child in node.get_children():
		var c := child as Control
		if c != null and not c.is_visible_in_tree():
			continue
		if c != null:
			out.append(c)
		_visible_controls(child, out)


static func _is_target(c: Control) -> bool:
	return c is Button or c is LineEdit or c is BoardView


static func _has_text(c: Control) -> bool:
	if c is Label:
		return (c as Label).text != ""
	if c is Button:
		return (c as Button).text != ""
	return c is LineEdit


## One screen state: interactive controls (buttons, the name field, the
## board) inside the safe area and not overlapping each other; text inside
## the safe area; text sizes and tap targets at the layout's minimums.
## `top` (when not null) is a modal over the screen: only its controls count
## as interactive.
func _check_screen(t: TestRunner, tag: String, screen: Control, layout: ScreenLayout, top: Control = null) -> void:
	var canvas: Rect2 = screen.get_viewport().get_visible_rect()
	var safe: Rect2 = layout.content_rect(canvas).grow(0.5)
	var all: Array[Control] = []
	_visible_controls(screen, all)
	var targets: Array[Control] = []
	var outside: Array[String] = []
	var small_text: Array[String] = []
	var small_target: Array[String] = []
	for c in all:
		var r: Rect2 = c.get_global_rect()
		if _is_target(c) or (_has_text(c) and c is Label):
			if not safe.encloses(r):
				outside.append("%s %s" % [c.name, r])
		if _has_text(c) and layout.min_font() > 0:
			var fs: int = c.get_theme_font_size(&"font_size")
			if fs < layout.min_font():
				small_text.append("%s=%d" % [c.name, fs])
		if _is_target(c) and (top == null or top.is_ancestor_of(c)):
			targets.append(c)
			if layout.min_target() > 0.0:
				var side: Vector2 = r.size
				if c is BoardView:
					side = Vector2.ONE * (c as BoardView).cell_size()
				if side.x < layout.min_target() - 0.01 or side.y < layout.min_target() - 0.01:
					small_target.append("%s %s" % [c.name, side])
	var overlaps: Array[String] = []
	for i in targets.size():
		for j in range(i + 1, targets.size()):
			var a: Control = targets[i]
			var b: Control = targets[j]
			if a.is_ancestor_of(b) or b.is_ancestor_of(a):
				continue
			# The pause cover and the Solved panel sit over the board.
			if (a is BoardView and a.get_parent().is_ancestor_of(b)) \
					or (b is BoardView and b.get_parent().is_ancestor_of(a)):
				continue
			if a.get_global_rect().grow(-0.5).intersects(b.get_global_rect().grow(-0.5)):
				overlaps.append("%s/%s" % [a.name, b.name])
	t.check(tag + ": text and controls inside the safe area", outside.is_empty(), ", ".join(outside))
	t.check(tag + ": no interactive controls overlap", overlaps.is_empty() and targets.size() > 0,
		"%d targets; %s" % [targets.size(), ", ".join(overlaps)])
	if layout.min_font() > 0:
		t.check(tag + ": no text below %d" % layout.min_font(), small_text.is_empty(), ", ".join(small_text))
	if layout.min_target() > 0.0:
		t.check(tag + ": tap targets at least %d" % int(layout.min_target()), small_target.is_empty(),
			", ".join(small_target))


# --- Pure helpers ------------------------------------------------------------------

func _test_orientation_math(t: TestRunner) -> void:
	var cases: Dictionary = {
		Vector2i(540, 960): ScreenLayout.Mode.PORTRAIT,
		Vector2i(540, 1200): ScreenLayout.Mode.PORTRAIT,
		Vector2i(1080, 2400): ScreenLayout.Mode.PORTRAIT,
		Vector2i(700, 1300): ScreenLayout.Mode.PORTRAIT,
		Vector2i(2400, 1080): ScreenLayout.Mode.LANDSCAPE,
		Vector2i(1600, 720): ScreenLayout.Mode.LANDSCAPE,
		Vector2i(1280, 720): ScreenLayout.Mode.LANDSCAPE,
		Vector2i(1920, 1080): ScreenLayout.Mode.LANDSCAPE,
		Vector2i(1000, 1000): ScreenLayout.Mode.LANDSCAPE,
		Vector2i(0, 0): ScreenLayout.Mode.LANDSCAPE,
	}
	var wrong: Array[String] = []
	for size: Vector2i in cases:
		if ScreenLayout.orientation_for(size) != cases[size]:
			wrong.append(str(size))
	t.check("layout: orientation from the window (square = landscape)", wrong.is_empty(), ", ".join(wrong))
	t.check("layout: design canvases 1280x720 / 540x960",
		ScreenLayout.design_size(ScreenLayout.Mode.LANDSCAPE) == Vector2i(1280, 720)
		and ScreenLayout.design_size(ScreenLayout.Mode.PORTRAIT) == Vector2i(540, 960))


func _test_insets_math(t: TestRunner) -> void:
	var w := Vector2i(1080, 2400)
	var canvas := Vector2(540, 1200)
	t.check("insets: no safe area = none", ScreenLayout.insets_for(w, canvas, Rect2i()) == Vector4.ZERO)
	t.check("insets: a full-window safe area = none",
		ScreenLayout.insets_for(w, canvas, Rect2i(Vector2i.ZERO, w)) == Vector4.ZERO)
	var notch := Rect2i(0, 96, 1080, 2400 - 96 - 48)
	t.check("insets: notch and gesture bar in canvas units (x0.5)",
		ScreenLayout.insets_for(w, canvas, notch) == Vector4(0, 48, 0, 24),
		str(ScreenLayout.insets_for(w, canvas, notch)))
	var side := Rect2i(90, 0, 2400 - 90, 1080)
	t.check("insets: a landscape cutout on the left",
		ScreenLayout.insets_for(Vector2i(2400, 1080), Vector2(1600, 720), side) == Vector4(60, 0, 0, 0),
		str(ScreenLayout.insets_for(Vector2i(2400, 1080), Vector2(1600, 720), side)))
	var bogus := Rect2i(0, 1500, 1080, 900)
	var ins: Vector4 = ScreenLayout.insets_for(w, canvas, bogus)
	t.check("insets: an inset over a quarter of the side is ignored", ins.y == 0.0 and ins.w == 0.0, str(ins))
	var l := ScreenLayout.new(ScreenLayout.Mode.PORTRAIT, true, Vector4(0, 48, 0, 24))
	t.check("insets: content_rect is the safe part",
		l.content_rect(Rect2(0, 0, 540, 1200)) == Rect2(0, 48, 540, 1128))


func _test_minimums(t: TestRunner) -> void:
	var desk := ScreenLayout.new()
	var touch_l := ScreenLayout.new(ScreenLayout.Mode.LANDSCAPE, true)
	var port := ScreenLayout.new(ScreenLayout.Mode.PORTRAIT, false)
	var port_t := ScreenLayout.new(ScreenLayout.Mode.PORTRAIT, true, Vector4.ZERO, false)
	touch_l.key_hints = false
	t.check("minimums: desktop landscape keeps every size", desk.min_font() == 0 and desk.min_target() == 0.0
		and desk.font(13) == 13 and desk.target(40.0) == 40.0 and desk.shows_key_hints())
	t.check("minimums: touch landscape text 20, targets 64", touch_l.min_font() == 20
		and touch_l.min_target() == 64.0 and touch_l.font(16) == 20 and touch_l.target(52.0) == 64.0
		and touch_l.is_touch_landscape() and not touch_l.shows_key_hints())
	t.check("minimums: portrait text 16, targets 56 (touch or not)", port.min_font() == 16
		and port_t.min_font() == 16 and port.min_target() == 56.0 and port_t.min_target() == 56.0
		and port.shows_key_hints() and not port_t.shows_key_hints())


func _test_game_geometry(t: TestRunner) -> void:
	var hud := Vector2(324.0, 98.0)
	var desk: GameLayout = GameLayout.compute(Rect2(0, 0, 1280, 720), ScreenLayout.new(), 39.0, hud)
	t.check("geometry: desktop landscape is the Stage 5 design", desk.frame == Rect2(0, 0, 1280, 720)
		and desk.back == Rect2(18, 54, 52, 52) and desk.pause == Rect2(1154, 54, 52, 52)
		and desk.board == Rect2(138, 54, 612, 612) and desk.pad == Rect2(818, 274, 324, 324)
		and desk.actions == Rect2(818, 610, 324, 56) and desk.title == Rect2(818, 54, 324, 52)
		and desk.hud.position == Vector2(818, 112) and not desk.actions_vertical and desk.frame_scale == 1.0)
	var wide: GameLayout = GameLayout.compute(Rect2(0, 0, 1600, 720), ScreenLayout.new(), 39.0, hud)
	t.check("geometry: a wider canvas centres the frame", wide.frame.position == Vector2(160, 0))
	var touch_hud: GameLayout = GameLayout.compute(Rect2(0, 0, 1600, 720),
		ScreenLayout.new(ScreenLayout.Mode.LANDSCAPE, true), 39.0, Vector2(340.0, 98.0))
	t.check("geometry: touch landscape buttons at the touch target", touch_hud.back.size.y == 64.0
		and touch_hud.actions.size.y == 64.0)
	# A HUD wider than the column (500 > the 408 pad) gets the room, and
	# Pause stays on the content's right edge (the HUD's now).
	var wide_hud: GameLayout = GameLayout.compute(Rect2(0, 0, 1600, 720),
		ScreenLayout.new(ScreenLayout.Mode.LANDSCAPE, true), 39.0, Vector2(500.0, 98.0))
	t.check("geometry: a touch HUD wider than the column gets the room, Pause aligns with it",
		wide_hud.hud.size.x >= 500.0 and wide_hud.pad.size.x < 500.0
		and absf(wide_hud.pause.end.x - wide_hud.hud.end.x) < 0.5, "%s %s" % [wide_hud.hud, wide_hud.pause])
	# Touch landscape header (Stage 9): Back, the title and Pause on one row
	# above the board and the column, its ends aligned with the board's left
	# edge and the column's right edge; the action row ends level with the
	# board; the content block is centred on the canvas.
	var th: GameLayout = touch_hud
	var col_right: float = maxf(th.pad.end.x, th.hud.end.x)
	t.check("geometry: touch landscape header spans the board and the column",
		th.back.position.x == th.board.position.x and th.pause.end.x == col_right
		and th.back.position.y == th.pause.position.y and th.title.position.x >= th.back.end.x
		and th.title.end.x <= th.pause.position.x and th.back.end.y < th.board.position.y
		and th.pause.end.y < th.hud.position.y, "%s %s %s" % [th.back, th.pause, th.board])
	t.check("geometry: touch landscape column ends level with the board, pad buttons at least 64",
		absf(th.actions.end.y - th.board.end.y) < 0.5 and th.pad.position.x >= th.board.end.x
		and th.pad_button.x >= 64.0 and th.pad_button.x == th.pad_button.y)
	var block_mid: float = th.frame.position.x + (th.back.position.x + col_right) * 0.5 * th.frame_scale
	t.check("geometry: touch landscape content centred", absf(block_mid - 800.0) <= 1.0, str(block_mid))
	# A 16:9 phone in landscape (canvas 1280x720) with a side cutout.
	var cut := ScreenLayout.new(ScreenLayout.Mode.LANDSCAPE, true, Vector4(90, 0, 0, 0))
	var cg: GameLayout = GameLayout.compute(Rect2(0, 0, 1280, 720), cut, 39.0, Vector2(340.0, 98.0))
	var content := Rect2(cg.frame.position + cg.back.position * cg.frame_scale,
		(Vector2(maxf(maxf(cg.hud.end.x, cg.pad.end.x), cg.pause.end.x), cg.actions.end.y) - cg.back.position) * cg.frame_scale)
	t.check("geometry: landscape content is clamped inside a cut-out safe area",
		Rect2(90, 0, 1190, 720).encloses(content) and cg.frame_scale <= 1.0, "%s scale %f" % [content, cg.frame_scale])
	var narrow := ScreenLayout.new(ScreenLayout.Mode.LANDSCAPE, true, Vector4(200, 0, 0, 0))
	var ng: GameLayout = GameLayout.compute(Rect2(0, 0, 1280, 720), narrow, 39.0, Vector2(340.0, 98.0))
	var ncontent := Rect2(ng.frame.position + ng.back.position * ng.frame_scale,
		(Vector2(maxf(maxf(ng.hud.end.x, ng.pad.end.x), ng.pause.end.x), ng.actions.end.y) - ng.back.position) * ng.frame_scale)
	t.check("geometry: a safe area too narrow for the design scales the frame down",
		ng.frame_scale < 1.0 and Rect2(200, 0, 1080, 720).encloses(ncontent), "%s scale %f" % [ncontent, ng.frame_scale])
	# Portrait: phones, a tall desktop window, a wide portrait (tablet) and a
	# notch inset on the smallest canvas.
	var cases: Array = [
		[Vector2(540, 960), Vector4.ZERO], [Vector2(540, 1200), Vector4.ZERO], [Vector2(540, 1002), Vector4.ZERO],
		[Vector2(720, 960), Vector4.ZERO], [Vector2(600, 960), Vector4.ZERO], [Vector2(540, 960), Vector4(0, 30, 0, 0)],
	]
	for c: Array in cases:
		var size: Vector2 = c[0]
		var l := ScreenLayout.new(ScreenLayout.Mode.PORTRAIT, true, c[1])
		var g: GameLayout = GameLayout.compute(Rect2(Vector2.ZERO, size), l, 33.0, hud)
		var tag: String = "geometry portrait %dx%d inset %d" % [size.x, size.y, c[1].y]
		var inside: bool = true
		var rects: Array = g.parts().values()
		for r: Rect2 in rects:
			inside = inside and Rect2(Vector2.ZERO, g.frame.size).encloses(r)
		var apart: bool = true
		for i in rects.size():
			for j in range(i + 1, rects.size()):
				if (rects[i] as Rect2).intersects(rects[j]):
					apart = false
		t.check(tag + ": parts inside the frame, none overlapping", inside and apart)
		t.check(tag + ": the board is square, cells at least 56", g.board.size.x == g.board.size.y
			and g.board.size.x / 9.0 >= 56.0, str(g.board))
		t.check(tag + ": pad buttons are tap targets, never wider than 1.5x their height",
			g.pad_button.x >= 56.0 and g.pad_button.y >= 56.0 and g.back.size.y >= 56.0
			and g.pad_button.x <= g.pad_button.y * GameLayout.PAD_MAX_ASPECT + 0.5, str(g.pad_button))
		t.check(tag + ": top bar is square Back, centred title, square Pause on one row",
			g.back.size.x == g.back.size.y and g.pause.size == g.back.size and g.pause.position.y == g.back.position.y
			and g.title.position.y == g.back.position.y and g.pause.end.x == g.frame.size.x - GameLayout.MARGIN
			and absf(g.title.get_center().x - g.frame.size.x * 0.5) <= 1.0)
		var block := g.pad.merge(g.actions)
		t.check(tag + ": the pad block is centred under the board, with a wider gap before the actions",
			absf(block.get_center().x - g.board.get_center().x) <= 1.0
			and g.actions.position.x - g.pad.end.x >= 16.0)
		t.check(tag + ": HUD, board and pad sit at the bottom (spare height above the HUD)",
			g.pad.end.y >= g.frame.size.y - GameLayout.MARGIN - 3.0, str(g.pad))
		t.check(tag + ": top bar, HUD, board, then pad with the actions beside it",
			g.back.end.y <= g.hud.position.y and g.hud.end.y <= g.board.position.y
			and g.board.end.y <= g.pad.position.y and g.actions.position.x >= g.pad.end.x
			and g.actions.position.y == g.pad.position.y and g.actions_vertical)
	var rl: GameLayout = GameLayout.compute(Rect2(0, 0, 540, 1200),
		ScreenLayout.new(ScreenLayout.Mode.PORTRAIT, true), 33.0, hud, false)
	t.check("geometry: without the actions (REVIEW) the pad is centred alone",
		absf(rl.pad.get_center().x - rl.board.get_center().x) <= 1.0)


func _test_project_settings(t: TestRunner) -> void:
	t.check("project: Android back button doesn't quit by itself",
		ProjectSettings.get_setting("application/config/quit_on_go_back") == false)
	t.check("project: handheld orientation is sensor (6)",
		ProjectSettings.get_setting("display/window/handheld/orientation") == DisplayServer.SCREEN_SENSOR)
	t.check("project: taps arrive as mouse clicks",
		ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch") == true)
	t.check("project: a square minimum window allows portrait", Main.MIN_WINDOW_SIZE.x == Main.MIN_WINDOW_SIZE.y
		and Main.MIN_WINDOW_SIZE.x <= ScreenLayout.PORTRAIT_DESIGN.x)


# --- Main switching layouts --------------------------------------------------------

func _test_switch_keeps_game(t: TestRunner) -> void:
	var main: Main = await _spawn(t, Vector2i(1280, 720))
	t.check("switch: a landscape window uses the 1280x720 canvas", not main.layout.is_portrait()
		and t.root.content_scale_size == Vector2i(1280, 720))
	var g: GameState = _busy_game()
	main.store.put_game(g)
	main._open_game(g, GameScreen.Mode.PLAY)
	await _frames(t, 2)
	var gs: GameScreen = main.game_screen
	gs.tick()  # the first interval after bind isn't charged
	ft.advance(4.0)
	gs.tick()
	var before: Dictionary = g.to_dict()
	var sel: int = g.selected
	var hl: int = g.highlight
	var elapsed: float = g.elapsed
	var saves_before: int = saves[0]
	var land_board: Rect2 = gs.board.get_global_rect()

	await _resize(t, Vector2i(1080, 2400))
	t.check("switch: a tall window switches to portrait (540-wide canvas)", main.layout.is_portrait()
		and t.root.content_scale_size == Vector2i(540, 960) and is_equal_approx(_canvas(t).size.x, 540.0)
		and is_equal_approx(_canvas(t).size.y, 1200.0), str(_canvas(t)))
	t.check("switch: same game, selection, highlight and history", gs.state == g and g.selected == sel
		and g.highlight == hl and g.to_dict() == before and main.current_screen() == gs)
	t.check("switch: the board moved and shrank", gs.board.get_global_rect() != land_board
		and gs.board.side < UiTheme.BOARD_SIZE)
	gs.tick()
	t.check("switch: rotating charges no time and saves nothing", g.elapsed == elapsed and saves[0] == saves_before,
		"%f vs %f" % [g.elapsed, elapsed])
	ft.advance(1.5)
	gs.tick()
	t.check("switch: real time keeps counting after the switch", is_equal_approx(g.elapsed, elapsed + 1.5))

	# Clicks and keys land where things are drawn now.
	var cell: int = U.empty_cell_for(g, 4)
	U.click(t, gs.board.global_position + gs.board.cell_rect(cell).get_center())
	t.check("switch: a click selects the cell under it in portrait", g.selected == cell)
	U.click_control(t, gs.pad.buttons[3])
	t.check("switch: the pad fills it", g.entries[cell] == 4 and g.highlight == 4)
	U.tap_key(KEY_P)
	t.check("switch: P pauses in portrait", g.paused and gs.pause_overlay.visible)
	var paused_elapsed: float = g.elapsed
	await _resize(t, Vector2i(2400, 1080))
	t.check("switch: back to landscape (1600-wide canvas), still paused",
		not main.layout.is_portrait() and t.root.content_scale_size == Vector2i(1280, 720)
		and is_equal_approx(_canvas(t).size.x, 1600.0) and g.paused and gs.pause_overlay.visible
		and gs.board.side == UiTheme.BOARD_SIZE)
	ft.advance(30.0)
	gs.tick()
	t.check("switch: no time while paused across the switch", g.elapsed == paused_elapsed)
	U.click_control(t, gs.pause_overlay.resume_button)
	t.check("switch: Resume works in the new layout", not g.paused)
	await _free(t, main)


## Each screen state, at phone and desktop sizes.
func _test_all_layouts(t: TestRunner) -> void:
	var cases: Array = [
		[Vector2i(540, 960), true], [Vector2i(540, 1200), true], [Vector2i(1080, 2400), true],
		[Vector2i(540, 960), false], [Vector2i(700, 1300), false],
		[Vector2i(768, 1024), true], [Vector2i(1600, 2560), true],
		[Vector2i(2400, 1080), true], [Vector2i(1600, 720), true], [Vector2i(1280, 720), true],
		[Vector2i(1280, 720), false], [Vector2i(1920, 1080), false],
	]
	for c: Array in cases:
		await _check_all_screens(t, c[0], c[1])


func _check_all_screens(t: TestRunner, window: Vector2i, p_touch: bool) -> void:
	var main: Main = await _spawn(t, window, p_touch)
	var tag: String = "%dx%d %s" % [window.x, window.y, "touch" if p_touch else "desktop"]
	var layout: ScreenLayout = main.layout
	t.check(tag + ": layout picked", layout.is_portrait() == (window.y > window.x) and layout.touch == p_touch)
	var low: Leaderboard.Entry = _populate(main)
	await _frames(t, 2)
	_check_screen(t, tag + " title", main.title_screen, layout)
	t.check(tag + " title: cards stacked in portrait, side by side in landscape",
		_cards_stacked(main.title_screen) == layout.is_portrait())

	var g: GameState = _busy_game(TODAY, 2)
	main._open_game(g, GameScreen.Mode.PLAY)
	await _frames(t, 2)
	var gs: GameScreen = main.game_screen
	_check_screen(t, tag + " game", gs, layout)
	var cues_in: bool = true
	for d in range(1, 10):
		var r: Rect2 = gs.pad.cue_rect(d)
		cues_in = cues_in and Rect2(Vector2.ZERO, gs.pad.buttons[d - 1].size).encloses(r) and r.size.x > 0.0
	t.check(tag + " game: every pad cue fits inside its button", cues_in)
	var hud_min: Vector2 = gs.hud.get_combined_minimum_size()
	t.check(tag + " game: the HUD's content fits its rect", hud_min.y <= gs.placed.hud.size.y + 0.5
		and hud_min.x <= gs.placed.hud.size.x + 0.5, "%s in %s" % [hud_min, gs.placed.hud])
	g.set_paused(true)
	await _frames(t, 1)
	_check_screen(t, tag + " paused", gs, layout)
	gs.request_back()
	await _frames(t, 1)
	_check_screen(t, tag + " back dialog", gs, layout, gs.confirm)
	t.check(tag + " back dialog: card inside the safe area",
		layout.content_rect(_canvas(t)).encloses(gs.confirm.card_rect()))
	gs.go_back()  # Stay
	gs.bind(null)
	var solved: GameState = U.solved_daily(TODAY, 0)
	main._open_game(solved, GameScreen.Mode.PLAY)
	await _frames(t, 2)
	_check_screen(t, tag + " solved", gs, layout)
	t.check(tag + " solved: the panel fits on the board",
		gs.board.get_global_rect().encloses(gs.solved_panel.get_global_rect()))
	var review: GameState = U.solved_daily(TODAY, 1)
	gs.bind(null)
	main._open_game(review, GameScreen.Mode.REVIEW)
	await _frames(t, 2)
	_check_screen(t, tag + " review", gs, layout)
	if layout.is_portrait():
		t.check(tag + " review: the pad is centred without the actions",
			absf(gs.pad.get_global_rect().get_center().x - gs.board.get_global_rect().get_center().x) <= 1.0)
	gs.bind(null)

	main._open_results(solved)
	await _frames(t, 2)
	var rs: ResultsScreen = main.results_screen
	_check_screen(t, tag + " results", rs, layout)
	t.check(tag + " results: the panel is centred in the safe area",
		absf(rs._panel.get_global_rect().get_center().x - layout.content_rect(_canvas(t)).get_center().x) <= 1.0)

	main._open_board(1, low)
	await _frames(t, 2)
	var lb: LeaderboardScreen = main.leaderboard_screen
	_check_screen(t, tag + " leaderboard", lb, layout)
	t.check(tag + " leaderboard: ten rows and the footer", lb.shown.size() == 10 and lb.footer_label.visible)
	var table_ok: bool = true
	for r: PanelContainer in lb.rows:
		table_ok = table_ok and layout.content_rect(_canvas(t)).encloses(r.get_global_rect())
	t.check(tag + " leaderboard: every row inside the safe area", table_ok)
	var pen_row: int = -1
	for i in lb.shown.size():
		if lb.shown[i].mistakes > 0:
			pen_row = i
	t.check(tag + " leaderboard: a row with penalties shows the full columns", pen_row >= 0
		and not lb.is_clean() and lb.column_shown(2) and lb.column_shown(3)
		and lb._header_cells[LeaderboardScreen.SCORE_COLUMN].text == "Score")
	if layout.is_portrait():
		t.check(tag + " leaderboard: portrait drops Mistakes / Hints for a readable Penalty, keeps Date, Score, Time",
			not lb.column_shown(4) and not lb.column_shown(5) and lb.column_shown(1)
			and lb.column_shown(LeaderboardScreen.PENALTY_COLUMN)
			and lb.row_cells[pen_row][LeaderboardScreen.PENALTY_COLUMN].text == "+1:30"
			and lb.row_cells[0][LeaderboardScreen.PENALTY_COLUMN].text == LeaderboardScreen.NO_PENALTY)
	else:
		t.check(tag + " leaderboard: landscape shows Mistakes and Hints, no Penalty column",
			lb.column_shown(4) and lb.column_shown(5) and not lb.column_shown(LeaderboardScreen.PENALTY_COLUMN))
	var segs_ok: bool = true
	for b: Button in lb.tab_buttons:
		segs_ok = segs_ok and absf(b.get_global_rect().position.y - lb.tab_buttons[0].get_global_rect().position.y) < 0.5
		segs_ok = segs_ok and layout.content_rect(_canvas(t)).encloses(b.get_global_rect())
	t.check(tag + " leaderboard: the five difficulty tabs are one row inside the safe area", segs_ok)
	await _free(t, main)


static func _cards_stacked(title: TitleScreen) -> bool:
	return title.cards[1].get_global_rect().position.y >= title.cards[0].get_global_rect().end.y


func _test_safe_area(t: TestRunner) -> void:
	var main: Main = await _spawn(t, Vector2i(1080, 2400), true)
	safe_area[0] = Rect2i(0, 120, 1080, 2400 - 120 - 64)
	main.update_layout()
	await _frames(t, 2)
	var layout: ScreenLayout = main.layout
	t.check("safe area: insets in canvas units", layout.insets == Vector4(0, 60, 0, 32), str(layout.insets))
	_populate(main)
	await _frames(t, 2)
	_check_screen(t, "safe area title", main.title_screen, layout)
	var g: GameState = _busy_game()
	main._open_game(g, GameScreen.Mode.PLAY)
	await _frames(t, 2)
	var gs: GameScreen = main.game_screen
	_check_screen(t, "safe area game", gs, layout)
	t.check("safe area: backgrounds still fill the screen",
		gs.background.get_global_rect().encloses(_canvas(t))
		and gs.back_button.get_global_rect().position.y >= 60.0)
	gs.bind(null)
	main._open_board(0, null)
	await _frames(t, 2)
	_check_screen(t, "safe area leaderboard", main.leaderboard_screen, layout)
	# A landscape phone with the cutout on the left.
	await _resize(t, Vector2i(2400, 1080))
	safe_area[0] = Rect2i(100, 0, 2300, 1080)
	main.update_layout()
	await _frames(t, 2)
	t.check("safe area: landscape cutout inset", main.layout.insets.x > 60.0 and main.layout.insets.y == 0.0,
		str(main.layout.insets))
	_check_screen(t, "safe area landscape leaderboard", main.leaderboard_screen, main.layout)
	# The longest likely streak line, with cutouts on both sides.
	for i in 30:
		main.leaderboard.add(_streak_entry(Daily.add_days("2026-01-01", i)))
	for i in 12:
		main.leaderboard.add(_streak_entry(Daily.add_days(TODAY, -i)))
	safe_area[0] = Rect2i(100, 0, 2200, 1080)
	main.update_layout()
	main._open_board(0, null)
	await _frames(t, 2)
	var lbs: LeaderboardScreen = main.leaderboard_screen
	t.check("safe area: a long streak line fits beside two cutouts",
		lbs.streak_label.text == "Streak: 12 in a row  ·  Best: 30"
		and main.layout.content_rect(_canvas(t)).encloses(lbs.streak_label.get_global_rect()),
		"%s in %s" % [lbs.streak_label.get_global_rect(), main.layout.content_rect(_canvas(t))])
	_check_screen(t, "safe area landscape leaderboard with a streak", lbs, main.layout)
	safe_area[0] = Rect2i(100, 0, 2300, 1080)
	main.update_layout()
	await _frames(t, 2)
	main._open_game(g, GameScreen.Mode.PLAY)
	await _frames(t, 2)
	_check_screen(t, "safe area landscape game", gs, main.layout)
	gs.bind(null)
	safe_area[0] = Rect2i()
	t.check("safe area: none on desktop (the real seam)", main._system_safe_area() == Rect2i())
	await _free(t, main)


func _streak_entry(date: String) -> Leaderboard.Entry:
	var e := Leaderboard.Entry.new()
	e.name = "Ann"
	e.date = date
	e.difficulty = 0
	e.score_s = 300
	e.elapsed_s = 300
	return e


## Key hint lines follow key_hints (phones and tablets: off), not the touch
## flag: a touchscreen laptop keeps them.
func _test_key_hints(t: TestRunner) -> void:
	for kind: Array in [[true, 0, "phone"], [false, 1, "desktop"], [true, 1, "touch laptop"]]:
		for window: Vector2i in [Vector2i(540, 1200), Vector2i(1600, 720)]:
			var p_touch: bool = kind[0]
			var main: Main = await _spawn(t, window, p_touch, kind[1])
			var tag: String = "key hints %s %dx%d" % [kind[2], window.x, window.y]
			var title: TitleScreen = main.title_screen
			var cards_keys: bool = false
			for l: Label in title.card_keys:
				cards_keys = cards_keys or l.is_visible_in_tree()
			main._open_game(_busy_game(), GameScreen.Mode.PLAY)
			await _frames(t, 1)
			main.game_screen.state.set_paused(true)
			var note: bool = main.game_screen.pause_overlay.note.is_visible_in_tree()
			main.game_screen.bind(null)
			main._open_board(0, null)
			await _frames(t, 1)
			var lb_keys: bool = main.leaderboard_screen.keys_label.is_visible_in_tree()
			main.show_title()
			await _frames(t, 1)
			var title_keys: bool = title.keys_label.is_visible_in_tree()
			var shown: bool = kind[1] == 1
			t.check(tag + ": keyboard-only lines " + ("shown" if shown else "hidden"),
				title_keys == shown and cards_keys == shown and note == shown and lb_keys == shown,
				"title %s cards %s pause %s board %s" % [title_keys, cards_keys, note, lb_keys])
			main.title_screen.set_preparing(0)
			var cancel: String = "Tap again to cancel"
			if shown:
				cancel = ("Tap again" if p_touch else "Click") + " or press Esc to cancel"
			t.check(tag + ": preparing card says how to cancel", title.card_details[0].text == cancel,
				title.card_details[0].text)
			t.check(tag + ": touch sizes follow the touch flag", main.layout.touch == p_touch)
			main.title_screen.set_preparing(TitleScreen.NO_PREPARING)
			await _free(t, main)


## Stage 9: the cards no longer say "Click / Tap to ..."; a footer names the
## action instead, the same on every device ("Start ›"). Only the preparing
## card's cancel line still depends on touch (see _test_key_hints).
func _test_touch_wording(t: TestRunner) -> void:
	var st := DailyStatus.new()
	var says: Array[String] = [st.action_text()]
	st.state = DailyStatus.State.IN_PROGRESS
	says.append(st.action_text())
	st.state = DailyStatus.State.SOLVED
	says.append(st.action_text())
	st.submitted = true
	says.append(st.action_text())
	t.check("wording: the card actions", says == ["Start", "Resume", "Save result", "View"], str(says))
	for p_touch: bool in [true, false]:
		var main: Main = await _spawn(t, Vector2i(540, 1200), p_touch)
		t.check("wording: the title card footer says Start (touch %s)" % p_touch,
			main.title_screen.card_footers[2].text.begins_with("Start")
			and not main.title_screen.card_details[2].text.contains("ick to")
			and not main.title_screen.card_details[2].text.contains("ap to"),
			main.title_screen.card_footers[2].text)
		await _free(t, main)


# --- Android back button and background ------------------------------------------------

func _go_back(t: TestRunner) -> void:
	t.root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(t, 1)


func _test_back_button(t: TestRunner) -> void:
	var main: Main = await _spawn(t, Vector2i(540, 1200), true)
	var gs: GameScreen = main.game_screen
	var g: GameState = _busy_game()
	main.store.put_game(g)
	main._open_game(g, GameScreen.Mode.PLAY)
	await _frames(t, 1)
	var s0: int = saves[0]
	await _go_back(t)
	t.check("back button: in a game it pauses, saves and asks", g.paused and gs.confirm.is_open()
		and saves[0] > s0 and main.current_screen() == gs)
	await _go_back(t)
	t.check("back button: on the dialog it means Stay (resumes)", not gs.confirm.is_open() and not g.paused
		and main.current_screen() == gs)
	g.set_paused(true)
	await _go_back(t)
	await _go_back(t)
	t.check("back button: Stay keeps a game paused before Back paused", g.paused and not gs.confirm.is_open())
	await _go_back(t)
	gs.confirm.confirm_button.pressed.emit()
	await _frames(t, 1)
	t.check("back button: Leave goes to the title", main.current_screen() == main.title_screen and quits[0] == 0)

	var review: GameState = U.solved_daily(TODAY, 1)
	main._open_game(review, GameScreen.Mode.REVIEW)
	await _go_back(t)
	t.check("back button: a review leaves at once", main.current_screen() == main.title_screen)

	main._open_results(U.solved_daily(TODAY, 2))
	await _frames(t, 1)
	await _go_back(t)
	t.check("back button: results = Later (nothing saved)", main.current_screen() == main.title_screen
		and main.leaderboard.entries.is_empty())

	main._open_board(0, null)
	await _go_back(t)
	t.check("back button: leaderboard returns to the title", main.current_screen() == main.title_screen)

	var solved: GameState = U.solved_daily(TODAY, 2)
	main.store.put_game(solved)
	main._open_game(solved, GameScreen.Mode.PLAY)
	await _frames(t, 1)
	await _go_back(t)
	t.check("back button: on the Solved panel it continues to the results",
		main.current_screen() == main.results_screen)
	await _go_back(t)

	# A puzzle being prepared: back cancels it; only then does back quit.
	var gate: Array[bool] = [false]
	main.generate_fn = func(date: String, difficulty: int, token: SudokuGenerator.CancelToken) -> Puzzle:
		while not token.is_cancelled() and not gate[0]:
			OS.delay_msec(2)
		return null if token.is_cancelled() else U.daily_puzzle(date, difficulty)
	main.store = SaveStore.new(dir.path_join("empty.json"))
	main.refresh_title()
	main.title_screen.cards[2].pressed.emit()
	t.check("back button: (a puzzle is being prepared)", main.is_generating())
	await _go_back(t)
	t.check("back button: on the title it cancels the preparation, no quit", not main.is_generating()
		and main.title_screen.preparing == TitleScreen.NO_PREPARING and quits[0] == 0)
	await _go_back(t)
	t.check("back button: on the title with nothing preparing it quits", quits[0] == 1)
	gate[0] = true
	await _free(t, main)


## Esc runs through the same go_back() as the back button.
func _test_esc_matches_back(t: TestRunner) -> void:
	var main: Main = await _spawn(t, Vector2i(1280, 720))
	var solved: GameState = U.solved_daily(TODAY, 2)
	main.store.put_game(solved)
	main._open_game(solved, GameScreen.Mode.PLAY)
	await _frames(t, 1)
	U.tap_key(KEY_ESCAPE)
	await _frames(t, 1)
	t.check("esc: on the Solved panel Esc continues to the results", main.current_screen() == main.results_screen)
	U.tap_key(KEY_ESCAPE)
	await _frames(t, 1)
	t.check("esc: on the results Esc is Later", main.current_screen() == main.title_screen)
	main._open_game(solved, GameScreen.Mode.PLAY)
	await _frames(t, 1)
	main.game_screen.back_button.pressed.emit()
	await _frames(t, 1)
	t.check("esc: the HUD Back button still leaves a solved game", main.current_screen() == main.title_screen)
	main._open_board(0, null)
	U.tap_key(KEY_ESCAPE)
	await _frames(t, 1)
	t.check("esc: leaderboard Esc goes back", main.current_screen() == main.title_screen)
	U.tap_key(KEY_ESCAPE)
	await _frames(t, 1)
	t.check("esc: on the title Esc with nothing preparing doesn't quit", quits[0] == 0)
	await _free(t, main)


func _test_background_save(t: TestRunner) -> void:
	var main: Main = await _spawn(t, Vector2i(540, 1200), true)
	var gs: GameScreen = main.game_screen
	var g: GameState = GameState.new(U.daily_puzzle(TODAY, 1))
	main.store.put_game(g)
	main._open_game(g, GameScreen.Mode.PLAY)
	await _frames(t, 1)
	gs.tick()
	ft.advance(7.25)
	var s0: int = saves[0]
	t.root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var saved: SaveStore = SaveStore.new(main.save_path)
	saved.load_file()
	var on_disk: GameState = saved.get_game(TODAY, 1)
	t.check("background: going to the background pauses and saves at once", g.paused and saves[0] == s0 + 1
		and on_disk != null and is_equal_approx(on_disk.elapsed, 7.25) and is_equal_approx(g.elapsed, 7.25),
		"saves %d elapsed %f" % [saves[0] - s0, g.elapsed])
	t.root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	t.check("background: a second notification with nothing changed doesn't save again", saves[0] == s0 + 1)
	main.game_screen._saved_clean = false  # as if something changed since that save
	t.root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	t.check("background: an already paused game with unsaved changes is saved (once)", saves[0] == s0 + 2)
	t.root.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	t.root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	ft.advance(60.0)
	gs.tick()
	t.check("background: coming back never resumes or charges time", g.paused and is_equal_approx(g.elapsed, 7.25))
	g.set_paused(false)
	gs.tick()
	ft.advance(2.0)
	var s1: int = saves[0]
	t.root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	t.check("background: focus loss pauses and saves once", g.paused and saves[0] == s1 + 1
		and is_equal_approx(g.elapsed, 9.25))
	t.root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	t.check("background: Android's focus-out then paused saves only once", saves[0] == s1 + 1)
	gs.bind(null)
	var done: GameState = U.solved_daily(TODAY, 0)
	main.store.put_game(done)
	main._open_game(done, GameScreen.Mode.PLAY)
	await _frames(t, 1)
	var s2: int = saves[0]
	t.root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	t.check("background: a solved game is still saved (it can't pause)", saves[0] == s2 + 1 and not done.paused)
	gs.bind(null)
	main.show_title()
	var s3: int = saves[0]
	t.root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	t.check("background: nothing to save off the game screen", saves[0] == s3)
	await _free(t, main)
