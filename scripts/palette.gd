class_name Palette
extends RefCounted
## One colour scheme. Views read the active one from UiTheme.palette and
## re-apply it on UiTheme.notifier.palette_changed, so a scheme can be swapped
## at runtime (light() and dark(); Main picks one from the OS light / dark mode). Digit
## colours keep >= 4:1 contrast on every cell tint they can be drawn on
## (board, peer, selected, highlight, wrong) and >= 4.5:1 on the plain board.
## Every field must be set by each scheme (a test checks no colour is left at
## its default).

var background: Color
var text: Color
var text_muted: Color
var text_disabled: Color

# Board.
var board_bg: Color
var line_thin: Color
var line_thick: Color
## Row / column / box of the selected cell.
var tint_peer: Color
## The selected cell itself (it also gets selected_outline).
var tint_selected: Color
var selected_outline: Color
## Cells showing the highlighted digit.
var tint_highlight: Color
## Background of a wrong entry not under the selection or the highlight.
var tint_wrong: Color

var digit_given: Color
var digit_entry: Color
var digit_wrong: Color
## Hinted cells (locked like givens, distinct colour).
var digit_hint: Color

# Number pad and action buttons.
var button_bg: Color
var button_bg_hover: Color
var button_bg_down: Color
var button_border: Color
## A pad button whose digit is highlighted ("pressed" look).
var button_bg_active: Color
var button_border_active: Color
var pad_digit: Color
var pad_digit_active: Color
## The pad's progress cue: placed dots (normal and on the active button).
var pad_cue: Color
var pad_cue_active: Color

var solved: Color

# HUD, pause overlay, Solved panel, celebration.
## The penalty next to the time ("+1:30").
var text_penalty: Color
## Opaque cover over the board while paused.
var pause_bg: Color
var panel_bg: Color
var panel_border: Color
## The OVERLAY elevation's shadow (dialogs, the Solved and results panels;
## UiTheme.set_elevation).
var panel_shadow: Color
## Peak tint of the completion wave.
var tint_celebrate: Color

# Title, results, leaderboard.
## "In progress" on a title card, links and the selected tab.
var accent: Color
## Text on an "active" (button_bg_active) button, tab or card.
var text_on_active: Color
## Translucent cover behind a dialog (the Back confirmation): a deep navy.
var overlay_dim: Color
## Light veil over the finished board behind the Solved panel (the
## background colour, translucent), so the board reads faded, not grey.
var solved_veil: Color
## Every other leaderboard row.
var row_alt: Color

# Stage 9 design system (see UiTheme for radii, elevations and fonts).
## A control that can't act: a recessed fill, no border, no shadow, with
## text_disabled. Distinct from every enabled look.
var button_bg_disabled: Color
## Soft drop shadow under raised surfaces (buttons, cards, board, table).
var shadow: Color
## Unfilled pips of a difficulty meter, and the pad's "placed" dots.
var pip_off: Color
## Text on a difficulty accent fill (the selected leaderboard tab).
var text_on_accent: Color
## Difficulty accents (Easy .. Grandmaster), each >= 4.5:1 on the background,
## the buttons and the panels, and text_on_accent >= 4.5:1 on each. Read them
## with difficulty_accent(). None is the UI primary blue (button_bg_active,
## accent), which means active / selected / primary.
var difficulty_easy: Color
var difficulty_medium: Color
var difficulty_hard: Color
var difficulty_expert: Color
var difficulty_grandmaster: Color

# Stage 10 identity.
## The backdrop (Backdrop): a soft glow at the top of the screen fading into
## the background, and the faint grid pattern drawn on it.
var backdrop_glow: Color
var backdrop_line: Color
## The logo mark (LogoMark, the app icon drawn in code): the rounded plate,
## the grid's face, its three tinted boxes, its thin cell lines and its box
## lines.
var logo_plate: Color
var logo_face: Color
var logo_tint: Color
var logo_line_thin: Color
var logo_line: Color

## True for dark() (Main compares it with the wanted theme before swapping).
var is_dark: bool = false


## The accent colour of `difficulty` (Daily.Difficulty; clamped).
func difficulty_accent(difficulty: int) -> Color:
	match clampi(difficulty, 0, 4):
		0:
			return difficulty_easy
		1:
			return difficulty_medium
		2:
			return difficulty_hard
		3:
			return difficulty_expert
	return difficulty_grandmaster


## The clean light theme (the default).
static func light() -> Palette:
	var p := Palette.new()
	p.background = Color("#eef1f6")
	p.text = Color("#1f2633")
	p.text_muted = Color("#5f6878")
	p.text_disabled = Color("#aab2c0")

	p.board_bg = Color("#ffffff")
	p.line_thin = Color("#c9d0dc")
	p.line_thick = Color("#2b3445")
	p.tint_peer = Color("#e9f0fc")
	p.tint_selected = Color("#d4e3fc")
	p.selected_outline = Color("#2563eb")
	p.tint_highlight = Color("#bcd4fa")
	p.tint_wrong = Color("#fde8e8")

	p.digit_given = Color("#1f2633")
	p.digit_entry = Color("#1d4ed8")
	p.digit_wrong = Color("#b91c1c")
	p.digit_hint = Color("#0b6e4c")

	p.button_bg = Color("#ffffff")
	p.button_bg_hover = Color("#f2f6fd")
	p.button_bg_down = Color("#dde8fb")
	p.button_border = Color("#d3d9e4")
	p.button_bg_active = Color("#2563eb")
	p.button_border_active = Color("#1d4ed8")
	p.pad_digit = Color("#1f2633")
	p.pad_digit_active = Color("#ffffff")
	p.pad_cue = Color("#5f6878")
	p.pad_cue_active = Color("#dbe7ff")

	p.solved = Color("#0b6e4c")

	p.text_penalty = Color("#b91c1c")
	p.pause_bg = Color("#f7f9fc")
	p.panel_bg = Color("#ffffff")
	p.panel_border = Color("#d3d9e4")
	p.panel_shadow = Color(0.12, 0.15, 0.2, 0.18)
	p.tint_celebrate = Color("#bfe8d2")

	p.accent = Color("#1d4ed8")
	p.text_on_active = Color("#ffffff")
	p.overlay_dim = Color(0.04, 0.07, 0.2, 0.35)
	p.solved_veil = Color(p.background, 0.6)
	p.row_alt = Color("#f5f7fb")

	p.button_bg_disabled = Color("#f3f5f9")
	p.shadow = Color(0.09, 0.13, 0.22, 0.10)
	p.pip_off = Color("#d3d9e4")
	p.text_on_accent = Color("#ffffff")
	p.difficulty_easy = Color("#237a3b")
	p.difficulty_medium = Color("#0369a1")
	p.difficulty_hard = Color("#a44a06")
	p.difficulty_expert = Color("#c0264f")
	p.difficulty_grandmaster = Color("#7539d6")
	p.backdrop_glow = Color("#dfe7f7")
	p.backdrop_line = Color(0.15, 0.39, 0.92, 0.07)
	p.logo_plate = Color("#2563eb")
	p.logo_face = Color("#ffffff")
	p.logo_tint = Color("#bfd4fb")
	p.logo_line_thin = Color("#8fa8d8")
	p.logo_line = Color("#1e3a8a")
	return p


## The dark theme: deep blue-grey surfaces, light text, brighter accents.
## Contrast (WCAG): given digits >= 7.7:1 on every tint; entry 4.7, wrong 4.3,
## hint 5.2 on the highlight (their lowest); text 14.6:1 and muted text 7.8:1
## on the background.
static func dark() -> Palette:
	var p := Palette.new()
	p.is_dark = true
	p.background = Color("#14181f")
	p.text = Color("#e6e9ef")
	p.text_muted = Color("#a3adbb")
	p.text_disabled = Color("#636c7a")

	p.board_bg = Color("#1c222c")
	p.line_thin = Color("#36404e")
	p.line_thick = Color("#8792a4")
	p.tint_peer = Color("#283245")
	p.tint_selected = Color("#2f3f5e")
	p.selected_outline = Color("#5b9bff")
	p.tint_highlight = Color("#2c4670")
	p.tint_wrong = Color("#3d2328")

	p.digit_given = Color("#e6e9ef")
	p.digit_entry = Color("#8cb8ff")
	p.digit_wrong = Color("#ff8f8f")
	p.digit_hint = Color("#5ed6a2")

	p.button_bg = Color("#232a36")
	p.button_bg_hover = Color("#2a3341")
	p.button_bg_down = Color("#2f3d55")
	p.button_border = Color("#4a566b")
	p.button_bg_active = Color("#2f66d6")
	p.button_border_active = Color("#5b8ff0")
	p.pad_digit = Color("#e6e9ef")
	p.pad_digit_active = Color("#ffffff")
	p.pad_cue = Color("#a3adbb")
	p.pad_cue_active = Color("#dbe7ff")

	p.solved = Color("#5ed6a2")

	p.text_penalty = Color("#ff8f8f")
	p.pause_bg = Color("#1c222c")
	p.panel_bg = Color("#1f2631")
	p.panel_border = Color("#3a4455")
	p.panel_shadow = Color(0.0, 0.0, 0.0, 0.45)
	p.tint_celebrate = Color("#1d5a44")

	p.accent = Color("#8cb8ff")
	p.text_on_active = Color("#ffffff")
	p.overlay_dim = Color(0.0, 0.02, 0.08, 0.55)
	p.solved_veil = Color(p.background, 0.62)
	p.row_alt = Color("#262e3b")

	p.button_bg_disabled = Color("#1a2029")
	p.shadow = Color(0.0, 0.0, 0.0, 0.32)
	p.pip_off = Color("#3a4455")
	p.text_on_accent = Color("#14181f")
	p.difficulty_easy = Color("#6ad48b")
	p.difficulty_medium = Color("#4fd0e8")
	p.difficulty_hard = Color("#f5a54a")
	p.difficulty_expert = Color("#ff8aa8")
	p.difficulty_grandmaster = Color("#b79cff")
	p.backdrop_glow = Color("#1b2333")
	p.backdrop_line = Color(0.55, 0.72, 1.0, 0.06)
	p.logo_plate = Color("#2f66d6")
	p.logo_face = Color("#eef2fa")
	p.logo_tint = Color("#b3c9f3")
	p.logo_line_thin = Color("#86a0d2")
	p.logo_line = Color("#1e3a8a")
	return p
