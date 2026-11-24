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
var pad_count: Color
var pad_count_active: Color
## Modulate for a pad button whose digit is fully placed (still clickable).
var pad_done_modulate: Color

var solved: Color

# HUD, pause overlay, Solved panel, celebration.
## The penalty next to the time ("+1:30").
var text_penalty: Color
## Opaque cover over the board while paused.
var pause_bg: Color
var panel_bg: Color
var panel_border: Color
## Drop shadow under the Solved panel.
var panel_shadow: Color
## Peak tint of the completion wave.
var tint_celebrate: Color

# Title, results, leaderboard.
## "In progress" on a title card, links and the selected tab.
var accent: Color
## Text on an "active" (button_bg_active) button, tab or card.
var text_on_active: Color
## Translucent cover behind the Back confirmation.
var overlay_dim: Color
## Every other leaderboard row.
var row_alt: Color
## The leaderboard row of the result just saved.
var row_highlight: Color

## True for dark() (the theme toggle labels read it).
var is_dark: bool = false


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
	p.pad_count = Color("#5f6878")
	p.pad_count_active = Color("#dbe7ff")
	p.pad_done_modulate = Color(1, 1, 1, 0.38)

	p.solved = Color("#0b6e4c")

	p.text_penalty = Color("#b91c1c")
	p.pause_bg = Color("#f7f9fc")
	p.panel_bg = Color("#ffffff")
	p.panel_border = Color("#d3d9e4")
	p.panel_shadow = Color(0.12, 0.15, 0.2, 0.18)
	p.tint_celebrate = Color("#bfe8d2")

	p.accent = Color("#1d4ed8")
	p.text_on_active = Color("#ffffff")
	p.overlay_dim = Color(0.12, 0.15, 0.2, 0.45)
	p.row_alt = Color("#f5f7fb")
	p.row_highlight = Color("#fff1c2")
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
	p.button_border = Color("#3a4455")
	p.button_bg_active = Color("#2f66d6")
	p.button_border_active = Color("#5b8ff0")
	p.pad_digit = Color("#e6e9ef")
	p.pad_digit_active = Color("#ffffff")
	p.pad_count = Color("#a3adbb")
	p.pad_count_active = Color("#dbe7ff")
	p.pad_done_modulate = Color(1, 1, 1, 0.38)

	p.solved = Color("#5ed6a2")

	p.text_penalty = Color("#ff8f8f")
	p.pause_bg = Color("#1c222c")
	p.panel_bg = Color("#1f2631")
	p.panel_border = Color("#3a4455")
	p.panel_shadow = Color(0.0, 0.0, 0.0, 0.45)
	p.tint_celebrate = Color("#1d5a44")

	p.accent = Color("#8cb8ff")
	p.text_on_active = Color("#ffffff")
	p.overlay_dim = Color(0.02, 0.03, 0.05, 0.6)
	p.row_alt = Color("#262e3b")
	p.row_highlight = Color("#4a3f1a")
	return p
