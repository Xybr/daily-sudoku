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

signal resume_requested

const GAP: float = 18.0

var resume_button: Button
## "or press P / Space" (hidden on phones: layout.key_hints).
var note: Label
var _title: Label
var _button_height: float = UiTheme.ACTION_BUTTON_HEIGHT


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE

	_title = Label.new()
	_title.text = "Paused"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.add_theme_font_size_override(&"font_size", UiTheme.PAUSE_TITLE_FONT_SIZE)
	add_child(_title)

	resume_button = Button.new()
	resume_button.name = "ResumeButton"
	resume_button.text = "Resume"
	resume_button.focus_mode = Control.FOCUS_NONE
	resume_button.add_theme_font_size_override(&"font_size", UiTheme.ACTION_FONT_SIZE)
	resume_button.pressed.connect(resume_requested.emit)
	add_child(resume_button)

	note = Label.new()
	note.text = "or press P / Space"
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note.add_theme_font_size_override(&"font_size", UiTheme.PAUSE_NOTE_FONT_SIZE)
	add_child(note)

	resized.connect(_layout)
	UiTheme.notifier.palette_changed.connect(_apply_theme)
	_apply_theme()
	_layout()


## Touch: no key reminder; the Resume button at least the tap target.
func apply_layout(layout: ScreenLayout) -> void:
	note.visible = layout.shows_key_hints()
	_button_height = layout.target(UiTheme.ACTION_BUTTON_HEIGHT)
	resume_button.add_theme_font_size_override(&"font_size", layout.font(UiTheme.ACTION_FONT_SIZE))
	_layout()


func _apply_theme() -> void:
	var p: Palette = UiTheme.palette
	_title.add_theme_color_override(&"font_color", p.text)
	note.add_theme_color_override(&"font_color", p.text_muted)
	UiTheme.style_button(resume_button)
	queue_redraw()


## Title, button and note (if shown) stacked in the middle, each centred
## horizontally.
func _layout() -> void:
	var title_h: float = _title.get_minimum_size().y
	var note_h: float = note.get_minimum_size().y if note.visible else -GAP
	var button_size := Vector2(200.0, _button_height)
	var y: float = (size.y - (title_h + GAP + button_size.y + GAP + note_h)) * 0.5
	_title.position = Vector2(0.0, y).round()
	_title.size = Vector2(size.x, title_h)
	y += title_h + GAP
	resume_button.position = Vector2((size.x - button_size.x) * 0.5, y).round()
	resume_button.size = button_size
	y += button_size.y + GAP
	note.position = Vector2(0.0, y).round()
	note.size = Vector2(size.x, maxf(note_h, 0.0))


func _draw() -> void:
	var p: Palette = UiTheme.palette
	var w: float = UiTheme.LINE_THICK_WIDTH
	draw_rect(Rect2(Vector2.ZERO, size), p.pause_bg)
	draw_rect(Rect2(Vector2(w, w) * 0.5, size - Vector2(w, w)), p.line_thick, false, w)


## Clicks on the overlay (outside the Resume button) do nothing, and never
## reach the board or the screen behind it.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		accept_event()
