extends Control

signal continue_requested
signal new_game_requested

const WorldData = preload("res://world_data.gd")
const Calendar = preload("res://world_calendar.gd")
const Traits = preload("res://spiritual_traits.gd")
const Cultivation = preload("res://cultivation_state.gd")
const OCEAN := Color("16282e")
const PAPER := Color("ebdfc6")
const MUTED := Color("b3c2b9")

var continue_button := Button.new()
var new_game_button := Button.new()
var new_game_dialog := ConfirmationDialog.new()
var title := Label.new()
var save_info := Label.new()
var creation := VBoxContainer.new()
var root_buttons: Array[Button] = []
var gift_buttons: Array[Button] = []
var root_hint := Label.new()
var gift_hint := Label.new()
var selection := Traits.new()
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
	save_info.add_theme_color_override("font_color", MUTED)
	save_info.add_theme_font_size_override("font_size", 15)
	save_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(save_info)
	layout.add_child(creation)
	creation.add_theme_constant_override("separation", 7)
	creation.add_child(HSeparator.new())
	build_choices("Духовный корень", Traits.ROOTS, root_buttons, root_hint)
	build_choices("Талант", Traits.GIFTS, gift_buttons, gift_hint)
	refresh_selection()
	style_button(new_game_button, "Новая игра", Color("26383b"))
	continue_button.pressed.connect(continue_requested.emit)
	new_game_button.pressed.connect(request_new_game)

	new_game_dialog.title = "Начать новую игру?"
	new_game_dialog.dialog_text = "Новая игра заменит текущий прогресс на этой карте."
	new_game_dialog.ok_button_text = "Начать заново"
	new_game_dialog.get_cancel_button().text = "Отмена"
	new_game_dialog.confirmed.connect(new_game_requested.emit)
	add_child(new_game_dialog)
	resized.connect(place_content)
	layout.minimum_size_changed.connect(place_content)
	place_content()

func build_choices(caption: String, names: Array, buttons: Array[Button], hint: Label) -> void:
	var heading := Label.new()
	heading.text = caption
	heading.add_theme_color_override("font_color", PAPER)
	creation.add_child(heading)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	creation.add_child(row)
	var group := ButtonGroup.new()
	for option in names:
		var button := Button.new()
		button.text = option
		button.button_group = group
		button.toggle_mode = true
		button.custom_minimum_size.y = 36
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			var selected: bool = state in ["pressed", "hover_pressed"]
			var fill := Color("365b50") if selected else Color("203439")
			var rim := Color("d8bb82") if selected or state == "focus" else Color("546b68")
			if state.begins_with("hover"):
				fill = fill.lightened(0.13)
			var face := button_face(Color.TRANSPARENT if state == "focus" else fill, rim)
			face.set_content_margin_all(4)
			button.add_theme_stylebox_override(state, face)
		button.add_theme_color_override("font_pressed_color", Color("ffe3ad"))
		row.add_child(button)
		buttons.append(button)
	buttons[0].button_pressed = true
	group.pressed.connect(func(_button: BaseButton) -> void: refresh_selection())
	hint.add_theme_color_override("font_color", MUTED)
	hint.add_theme_font_size_override("font_size", 14)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	creation.add_child(hint)

func refresh_selection() -> void:
	for index in root_buttons.size():
		if root_buttons[index].button_pressed:
			selection.root = Traits.Root.values()[index]
	for index in gift_buttons.size():
		if gift_buttons[index].button_pressed:
			selection.gift = Traits.Gift.values()[index]
	var favored := selection.root
	root_hint.text = "+%d%% к практике «%s»" % [selection.root_bonus(favored), Cultivation.MANUALS[favored].name]
	if selection.root == Traits.Root.WATER:
		root_hint.text += ", +%d%% к остальным" % selection.root_bonus(0)
	elif selection.root == Traits.Root.METAL:
		root_hint.text += " и «Стальная кожа»"
	gift_hint.text = selection.gift_text()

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
		save_info.text = "Сохранение · день %d\n%s" % [day, Calendar.date_text(day - 1)]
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
	creation.hide()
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
