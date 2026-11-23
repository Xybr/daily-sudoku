extends Control
## Main scene. Stage 1 placeholder: shows the title only. Later stages turn
## this into the screen switcher (Title, Game, Results, Leaderboard).


func _ready() -> void:
	var label := Label.new()
	label.text = "Daily Sudoku"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 48)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(label)
