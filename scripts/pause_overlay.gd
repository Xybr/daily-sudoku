class_name PauseOverlay
extends Control
## The cover shown over the board while the game is paused: an opaque panel
## the size of the board with "Paused", a Resume button and a key reminder.
## It swallows every click on the board area, so nothing underneath can be
## reached. (BoardView also stops drawing tints and digits while paused.)
##
## Children are placed by _layout() rather than a container: a container
## only sorts its children (deferred) once it is visible, which would leave
## the Resume button in the wrong place for input arriving in the same frame
## the overlay appears.
##
## The cover is rounded like the board. While the Back dialog (or the
## Settings panel) is open over it, set_content_shown(false) leaves only the
## plain cover, so no fragment of "Paused" or Resume shows around the dialog.
##
## Under Resume, a Settings button (leading gear) opens the Settings panel
## (Stage 10): the game's way in, so Settings only ever opens on a paused,
## hidden board with the clock stopped.

signal resume_requested
signal settings_requested

const GAP: float = 18.0
## Between Resume and Settings.
const BUTTON_GAP: float = 12.0
const BUTTON_WIDTH: float = 200.0

var resume_button: Button
var settings_button: Button
## "or press P / Space" (hidden on phones: layout.key_hints).
var note: Label
var _title: Label
var _button_height: float = UiTheme.ACTION_BUTTON_HEIGHT
## The layout shows key hints (the note is shown with the content).
var _key_hints: bool = true


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE

	_title = Label.new()
	_title.text = "Paused"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.add_theme_font_size_override(&"font_size", UiTheme.PAUSE_TITLE_FONT_SIZE)
	_title.add_theme_font_override(&"font", UiTheme.display_font())
	add_child(_title)

	resume_button = UiTheme.make_button("ResumeButton", "Resume")
	resume_button.add_theme_font_size_override(&"font_size", UiTheme.ACTION_FONT_SIZE)
	resume_button.pressed.connect(resume_requested.emit)
	add_child(resume_button)

	settings_button = UiTheme.make_button("SettingsButton", "Settings")
	settings_button.add_theme_font_size_override(&"font_size", UiTheme.ACTION_FONT_SIZE)
	settings_button.pressed.connect(settings_requested.emit)
	add_child(settings_button)

	note = Label.new()
	note.text = "or press P / Space"
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note.add_theme_font_size_override(&"font_size", UiTheme.PAUSE_NOTE_FONT_SIZE)
	add_child(note)

	resized.connect(_layout)
	UiTheme.notifier.palette_changed.connect(_apply_theme)
	_apply_theme()
	UiTheme.lead_with_gear(settings_button)
	_layout()


## Show or hide the title, Resume, Settings and the note (the cover stays).
func set_content_shown(shown: bool) -> void:
	for c: Control in [_title, resume_button, settings_button]:
		c.visible = shown
	note.visible = shown and _key_hints


## True while the title and Resume are shown.
func is_content_shown() -> bool:
	return _title.visible


## Touch: no key reminder; the Resume button at least the tap target.
func apply_layout(layout: ScreenLayout) -> void:
	_key_hints = layout.shows_key_hints()
	note.visible = _key_hints and _title.visible
	_button_height = layout.target(UiTheme.ACTION_BUTTON_HEIGHT)
	for b: Button in [resume_button, settings_button]:
		b.add_theme_font_size_override(&"font_size", layout.font(UiTheme.ACTION_FONT_SIZE))
	UiTheme.style_button(settings_button)  # the gear's room follows the font size
	_layout()


func _apply_theme() -> void:
	var p: Palette = UiTheme.palette
	_title.add_theme_color_override(&"font_color", p.text)
	note.add_theme_color_override(&"font_color", p.text_muted)
	UiTheme.style_button(resume_button, true)  # the primary action
	UiTheme.style_button(settings_button)
	queue_redraw()


## Title, Resume, Settings and the note (if shown) stacked in the middle,
## each centred horizontally.
func _layout() -> void:
	var title_h: float = _title.get_minimum_size().y
	# Sized for the note whenever the layout shows key hints, even while
	# the content is hidden behind the Back dialog, so the title and Resume
	# come back exactly where they were.
	var note_h: float = note.get_minimum_size().y if _key_hints else -GAP
	var button_size := Vector2(BUTTON_WIDTH, _button_height)
	var y: float = (size.y - (title_h + GAP + button_size.y * 2.0 + BUTTON_GAP + GAP + note_h)) * 0.5
	_title.position = Vector2(0.0, y).round()
	_title.size = Vector2(size.x, title_h)
	y += title_h + GAP
	resume_button.position = Vector2((size.x - button_size.x) * 0.5, y).round()
	resume_button.size = button_size
	y += button_size.y + BUTTON_GAP
	settings_button.position = Vector2((size.x - button_size.x) * 0.5, y).round()
	settings_button.size = button_size
	y += button_size.y + GAP
	note.position = Vector2(0.0, y).round()
	note.size = Vector2(size.x, maxf(note_h, 0.0))


func _draw() -> void:
	var p: Palette = UiTheme.palette
	var w: float = UiTheme.LINE_THICK_WIDTH
	draw_style_box(UiTheme.box(p.pause_bg, p.line_thick, int(w), UiTheme.CORNER_RADIUS), Rect2(Vector2.ZERO, size))


## Clicks on the overlay (outside the Resume button) do nothing, and never
## reach the board or the screen behind it.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		accept_event()
