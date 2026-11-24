extends SceneTree
## Renders the iOS launch screen image: the app icon centred above the words
## "Daily Sudoku" in the game's default font and title colour, on a transparent
## background (the launch screen's own background colour shows through).
##
## Writes ios/launch/launch@2x.png and launch@3x.png, which the iOS preset's
## storyboard/custom_image@2x / @3x use. The storyboard centres the image at its
## point size, so both files describe the same CANVAS in points.
##
## Needs a real renderer (not --headless), so it briefly opens a window:
##   godot --path sudoku --script res://ios/make_launch_image.gd

const CANVAS := Vector2(300, 200) ## points
const ICON_SIZE := 120.0 ## points
const GAP := 14.0 ## points between icon and text
const FONT_SIZE := 34 ## points
const TEXT_COLOR := Color("#1f2633") ## Palette.light().text
const OUT_DIR := "res://ios/launch"


func _initialize() -> void:
	_render_all.call_deferred()


func _render_all() -> void:
	var svg: String = FileAccess.get_file_as_string("res://icon.svg")
	for scale: int in [2, 3]:
		var path := "%s/launch@%dx.png" % [OUT_DIR, scale]
		var err: Error = await _render(svg, scale, path)
		if err != OK:
			printerr("Failed to write %s (%s)" % [path, error_string(err)])
			quit(1)
			return
		print("Wrote ", ProjectSettings.globalize_path(path))
	quit(0)


func _render(svg: String, scale: int, path: String) -> Error:
	var size := Vector2i(CANVAS * scale)
	var vp := SubViewport.new()
	vp.size = size
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)

	var icon_img := Image.new()
	var icon_px: float = ICON_SIZE * scale
	var err: Error = icon_img.load_svg_from_string(svg, icon_px / 512.0)
	if err != OK:
		return err
	var label := Label.new()
	label.text = "Daily Sudoku"
	label.add_theme_font_size_override(&"font_size", FONT_SIZE * scale)
	label.add_theme_color_override(&"font_color", TEXT_COLOR)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var text_h: float = ThemeDB.fallback_font.get_height(FONT_SIZE * scale)

	var group_h: float = icon_px + GAP * scale + text_h
	var top: float = (size.y - group_h) / 2.0

	var icon := TextureRect.new()
	icon.texture = ImageTexture.create_from_image(icon_img)
	icon.position = Vector2((size.x - icon_px) / 2.0, top)
	icon.size = Vector2(icon_px, icon_px)
	vp.add_child(icon)

	label.position = Vector2(0, top + icon_px + GAP * scale)
	label.size = Vector2(size.x, text_h)
	vp.add_child(label)

	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = vp.get_texture().get_image()
	vp.queue_free()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	return img.save_png(path)
