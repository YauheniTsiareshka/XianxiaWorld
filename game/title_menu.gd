extends Control

signal continue_requested
signal new_game_requested

const WorldData = preload("res://world_data.gd")
const OCEAN := Color("16282e")
const PAPER := Color("ebdfc6")
const MUTED := Color("b3c2b9")

var continue_button := Button.new()
var new_game_button := Button.new()
var new_game_dialog := ConfirmationDialog.new()
var title := Label.new()
var save_info := Label.new()
var layout := VBoxContainer.new()
var coast := PackedVector2Array()
var regions: Array[Dictionary] = []
var replaces_save := false
var paused_view := false

func _ready() -> void:
	name = "TitleMenu"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(layout)
	layout.add_theme_constant_override("separation", 13)

	var title_font := SystemFont.new()
	title_font.font_names = PackedStringArray(["Georgia", "DejaVu Serif", "Times New Roman"])
	title.text = "Сянся Ворлд"
	title.add_theme_font_override("font", title_font)
	title.add_theme_color_override("font_color", PAPER)
	layout.add_child(title)
	layout.add_child(HSeparator.new())

	style_button(continue_button, "Продолжить", Color("30574d"))
	style_button(new_game_button, "Новая игра", Color("26383b"))
	continue_button.pressed.connect(continue_requested.emit)
	new_game_button.pressed.connect(request_new_game)
	continue_button.focus_neighbor_bottom = continue_button.get_path_to(new_game_button)
	new_game_button.focus_neighbor_top = new_game_button.get_path_to(continue_button)

	save_info.add_theme_color_override("font_color", MUTED)
	save_info.add_theme_font_size_override("font_size", 15)
	save_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(save_info)

	new_game_dialog.title = "Начать новую игру?"
	new_game_dialog.dialog_text = "Новая игра заменит текущий прогресс на этой карте."
	new_game_dialog.ok_button_text = "Начать заново"
	new_game_dialog.get_cancel_button().text = "Отмена"
	new_game_dialog.confirmed.connect(new_game_requested.emit)
	add_child(new_game_dialog)
	resized.connect(place_content)
	layout.minimum_size_changed.connect(place_content)
	place_content()

func style_button(button: Button, caption: String, fill: Color) -> void:
	button.text = caption
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size = Vector2(280, 50)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 19)
	button.add_theme_color_override("font_color", PAPER)
	button.add_theme_color_override("font_disabled_color", Color("a3aea6"))
	button.add_theme_stylebox_override("normal", button_face(fill, Color("7c8e78")))
	button.add_theme_stylebox_override("hover", button_face(fill.lightened(0.13), Color("b4bd9b")))
	button.add_theme_stylebox_override("pressed", button_face(fill.darkened(0.1), Color("c2ba94")))
	button.add_theme_stylebox_override("disabled", button_face(Color("253332"), Color("566660")))
	var focus := button_face(Color.TRANSPARENT, Color("e4c990"))
	focus.set_border_width_all(2)
	button.add_theme_stylebox_override("focus", focus)
	layout.add_child(button)

func button_face(fill: Color, rim: Color) -> StyleBoxFlat:
	var face := StyleBoxFlat.new()
	face.bg_color = fill
	face.border_color = rim
	face.set_border_width_all(1)
	face.set_corner_radius_all(3)
	face.content_margin_left = 18
	face.content_margin_right = 14
	return face

func place_content() -> void:
	var font_size := 48 if paused_view else roundi(clampf(size.x * 0.063, 39.0, 68.0))
	if title.get_theme_font_size("font_size") != font_size:
		title.add_theme_font_size_override("font_size", font_size)
	var width := 320.0 if paused_view else clampf(size.x * 0.42, 320.0, 540.0)
	layout.size = Vector2(width, 0.0)
	if paused_view:
		layout.position = (size - layout.size) * 0.5
	else:
		layout.position = Vector2(maxf(28.0, size.x * 0.082), maxf(34.0, (size.y - layout.size.y) * 0.48))
	queue_redraw()

func configure(map_ready: bool, day: int, save_present: bool, message := "") -> void:
	replaces_save = save_present
	continue_button.disabled = not map_ready or day <= 0
	new_game_button.disabled = not map_ready
	save_info.text = message
	if message.is_empty() and day > 0:
		save_info.text = "Сохранение · день %d" % day
	elif message.is_empty() and map_ready:
		save_info.text = "Сохранений пока нет"
	if get_viewport().gui_get_focus_owner() == null:
		if not continue_button.disabled:
			continue_button.grab_focus()
		elif not new_game_button.disabled:
			new_game_button.grab_focus()

func request_new_game() -> void:
	if replaces_save:
		new_game_dialog.popup_centered(Vector2i(380, 0))
		new_game_dialog.get_cancel_button().grab_focus()
	else:
		new_game_requested.emit()

func show_loaded_pause() -> void:
	paused_view = true
	title.text = "Пауза"
	continue_button.text = "Продолжить игру"
	continue_button.disabled = false
	new_game_button.hide()
	save_info.hide()
	show()
	place_content()
	continue_button.grab_focus()

func set_map(outline: PackedVector2Array, map_regions: Array[Dictionary]) -> void:
	coast = outline
	regions = map_regions
	queue_redraw()

func _draw() -> void:
	if paused_view:
		draw_rect(Rect2(Vector2.ZERO, size), Color("101b21ae"))
		var card := Rect2(layout.position, layout.size).grow(24)
		draw_rect(card, OCEAN)
		draw_rect(card, Color("7c8e78"), false, 1.0)
		return
	draw_rect(Rect2(Vector2.ZERO, size), OCEAN)
	var gutter := maxf(24.0, size.x * 0.045)
	var map_space := size.x - layout.position.x - layout.size.x - gutter - 28.0
	var map_size := minf(size.y * 0.85, map_space)
	if map_size <= 0.0:
		return
	var bounds := Rect2(Vector2(size.x - map_size - gutter, (size.y - map_size) * 0.5), Vector2.ONE * map_size)
	draw_rect(bounds, Color("22373b"))
	for index in range(1, 10):
		var offset := map_size * index / 10.0
		draw_line(bounds.position + Vector2(offset, 0), Vector2(bounds.position.x + offset, bounds.end.y), Color("2c4347"))
		draw_line(bounds.position + Vector2(0, offset), Vector2(bounds.end.x, bounds.position.y + offset), Color("2c4347"))
	if coast.size() >= 3:
		for region in regions:
			var shade := OCEAN.lerp(Color(WorldData.BIOMES[region.biome][1]), 0.34)
			var polygon := project_points(region.points, bounds)
			draw_colored_polygon(polygon, shade)
			polygon.append(polygon[0])
			draw_polyline(polygon, Color("41585a"), 1.0, true)
		var outline := project_points(coast, bounds)
		outline.append(outline[0])
		draw_polyline(outline, Color("8a9e85"), 1.6, true)
	draw_rect(bounds, Color("566c65"), false, 1.2)

func project_points(points: PackedVector2Array, bounds: Rect2) -> PackedVector2Array:
	var projected := PackedVector2Array()
	for point in points:
		projected.append(bounds.position + point * (bounds.size.x / 100.0))
	return projected
