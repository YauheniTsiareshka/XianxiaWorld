extends Control

const WorldData = preload("res://world_data.gd")
const TerrainView = preload("res://terrain_view.gd")
const WorldSimulation = preload("res://world_simulation.gd")
const WindowLayout = preload("res://window_layout.gd")
const BACKGROUND := Color("17242c")
const OCEAN := Color("263c49")
const GRID := Color("344d59")
const INK := Color("eef1e6")
const MUTED := Color("adbdbe")
const LAND_INK := Color("283a39")
const FULLSCREEN_BUTTON_WIDTH := 48.0

var source_path := ""
var last_source := ""
var loaded := false
var status := "Ожидается файл карты"
var seed_text := ""
var coast := PackedVector2Array()
var regions: Array[Dictionary] = []
var selected := -1
var elapsed := 0.0
var world_document := {}
var terrain_view: TerrainView
var region_button := Button.new()
var coast_button := Button.new()
var fullscreen_button := Button.new()
var windowed_mode := Window.MODE_WINDOWED
var startup_pending := true
var simulation := WorldSimulation.new()
var window_layout := WindowLayout.new()
var map_clock_elapsed := 0.0

func _ready() -> void:
	get_window().min_size = Vector2i(640, 580)
	source_path = WorldData.default_path()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--world="):
			source_path = WorldData.absolute_path(argument.trim_prefix("--world="))
	region_button.text = "Открыть участок"
	region_button.pressed.connect(open_selected_region)
	coast_button.text = "Открыть побережье"
	coast_button.pressed.connect(open_starting_shore)
	add_child(region_button)
	add_child(coast_button)
	fullscreen_button.name = "Fullscreen"
	fullscreen_button.text = "F11"
	fullscreen_button.toggle_mode = true
	fullscreen_button.pressed.connect(toggle_fullscreen)
	add_child(fullscreen_button)
	fullscreen_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	fullscreen_button.offset_left = -30.0 - FULLSCREEN_BUTTON_WIDTH
	fullscreen_button.offset_right = -30.0
	fullscreen_button.offset_top = -34.0
	fullscreen_button.offset_bottom = -6.0
	update_fullscreen_button()
	resized.connect(update_buttons)
	read_world()
	update_buttons()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		toggle_fullscreen()
		get_viewport().set_input_as_handled()

func toggle_fullscreen() -> void:
	var window := get_window()
	if is_fullscreen():
		window.mode = windowed_mode
	else:
		windowed_mode = Window.MODE_MAXIMIZED if window.mode == Window.MODE_MAXIMIZED else Window.MODE_WINDOWED
		window.mode = Window.MODE_FULLSCREEN
	update_fullscreen_button()

func is_fullscreen() -> bool:
	var mode := get_window().mode
	return mode == Window.MODE_FULLSCREEN or mode == Window.MODE_EXCLUSIVE_FULLSCREEN

func update_fullscreen_button() -> void:
	var active := is_fullscreen()
	fullscreen_button.set_pressed_no_signal(active)
	fullscreen_button.tooltip_text = "Вернуться в окно (F11)" if active else "На весь экран (F11)"

func _process(delta: float) -> void:
	elapsed += delta
	if elapsed >= 1.0:
		elapsed = 0.0
		read_world()

func _physics_process(delta: float) -> void:
	if not loaded:
		return
	var speaker = terrain_view.conversation.resident if terrain_view != null else null
	if simulation.abilities.casting >= 0 and terrain_view != null and terrain_view.hero_movement() != Vector2.ZERO:
		simulation.cancel_cast("Применение прервано движением.")
	simulation.advance(delta, speaker)
	if terrain_view == null:
		map_clock_elapsed += delta
		if map_clock_elapsed >= 0.1:
			map_clock_elapsed = 0.0
			queue_redraw()

func read_world() -> void:
	var file := FileAccess.open(source_path, FileAccess.READ)
	var source := "" if file == null else file.get_as_text()
	if source == last_source and not source.is_empty():
		if not status.is_empty():
			status = ""
			queue_redraw()
		return
	var document := WorldData.parse(source) if not source.is_empty() else {}
	if document.is_empty():
		var message := "Ожидается файл карты" if file == null else "Файл карты не удалось прочитать"
		if status != message:
			status = message
			queue_redraw()
		return
	var updated: Array[Dictionary] = []
	for region in document.regions:
		updated.append({
			"id": int(region.id), "biome": region.biome, "area": region.area_km2,
			"center": Vector2(region.center[0], region.center[1]),
			"points": WorldData.decode_points(region.polygon),
		})
	coast = WorldData.decode_points(document.coast)
	regions = updated
	world_document = document
	simulation.load_map(document)
	last_source = source
	seed_text = document.seed
	loaded = true
	status = ""
	selected = -1
	if is_instance_valid(terrain_view):
		terrain_view.replace_world(world_document)
	update_buttons()
	if startup_pending:
		startup_pending = false
		if OS.get_cmdline_user_args().has("--coast-preview"):
			open_terrain.call_deferred(Vector2i(-1, -1), "Побережье материка")
		else:
			open_starting_shore.call_deferred()

func map_rect() -> Rect2:
	var available := size.x - 258.0
	var side := minf(available - 44.0, size.y - 130.0)
	return Rect2(Vector2(22 + (available - 44.0 - side) * 0.5, 96), Vector2(side, side))

func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var frame := map_rect()
	if not frame.has_point(event.position):
		return
	var point: Vector2 = (event.position - frame.position) * 100.0 / frame.size.x
	if event.double_click and loaded:
		open_terrain(Vector2i(point * 1000.0), "Участок материка")
		accept_event()
		return
	selected = -1
	for index in regions.size():
		if Geometry2D.is_point_in_polygon(point, regions[index].points):
			selected = index
			break
	update_buttons()
	accept_event()

func update_buttons() -> void:
	var frame := map_rect()
	var left := frame.end.x + 24
	region_button.position = Vector2(left, frame.position.y + 390)
	coast_button.position = Vector2(left, frame.position.y + 427)
	region_button.visible = loaded and selected >= 0 and not is_instance_valid(terrain_view)
	coast_button.visible = loaded and not is_instance_valid(terrain_view)
	queue_redraw()

func open_selected_region() -> void:
	if selected >= 0:
		open_terrain(Vector2i(regions[selected].center * 1000.0), "Участок материка")

func open_starting_shore() -> void:
	open_terrain(simulation.hero_point, "Побережье материка", true)

func open_terrain(point: Vector2, caption: String, preview_hero := false) -> void:
	if not loaded or is_instance_valid(terrain_view):
		return
	terrain_view = TerrainView.new()
	terrain_view.simulation = simulation
	terrain_view.window_layout = window_layout
	terrain_view.footer_reserved_width = FULLSCREEN_BUTTON_WIDTH + 12.0
	add_child(terrain_view)
	move_child(fullscreen_button, -1)
	terrain_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	terrain_view.closed.connect(close_terrain)
	terrain_view.show_location(world_document, Vector2(point), caption, preview_hero)
	update_buttons()

func close_terrain() -> void:
	simulation.cancel_cast("Применение прервано.")
	terrain_view.hide()
	terrain_view.queue_free()
	terrain_view = null
	update_buttons()

func _draw() -> void:
	var font := ThemeDB.fallback_font
	draw_rect(Rect2(Vector2.ZERO, size), BACKGROUND)
	draw_string(font, Vector2(32, 45), "Материк Сянся", HORIZONTAL_ALIGNMENT_LEFT, -1, 29, INK)
	var summary := "100 × 100 км    ·    20 областей" if loaded else "Карта мира"
	if loaded:
		summary += "    ·    " + simulation.clock_text()
	draw_string(font, Vector2(33, 72), summary, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, MUTED)
	var frame := map_rect()
	if frame.size.x <= 0.0:
		return
	var scale := frame.size.x / 100.0
	draw_rect(frame, OCEAN)
	for index in range(1, 5):
		var local := frame.size.x * index / 5.0
		draw_line(frame.position + Vector2(local, 0), frame.position + Vector2(local, frame.size.y), GRID)
		draw_line(frame.position + Vector2(0, local), frame.position + Vector2(frame.size.x, local), GRID)
	for region in regions:
		var polygon := transform_points(region.points, frame.position, scale)
		draw_colored_polygon(polygon, Color(WorldData.BIOMES[region.biome][1]))
	for region in regions:
		var polygon := transform_points(region.points, frame.position, scale)
		draw_outline(polygon, LAND_INK, 1.2)
	if not coast.is_empty():
		draw_outline(transform_points(coast, frame.position, scale), Color("7daba5"), 2.0)
	if selected >= 0:
		draw_outline(transform_points(regions[selected].points, frame.position, scale), INK, 2.4)
	for region in regions:
		var center: Vector2 = frame.position + region.center * scale
		var label := "%02d" % region.id
		var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		draw_string(font, center + Vector2(-width * 0.5, 5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, LAND_INK)
	var compass := frame.position + Vector2(20, 28)
	draw_string(font, compass, "С", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)
	draw_line(compass + Vector2(5, 7), compass + Vector2(5, 24), MUTED)
	var bar := Vector2(frame.position.x + 14, frame.end.y - 17)
	draw_line(bar, bar + Vector2(20 * scale, 0), INK, 2)
	draw_string(font, bar + Vector2(0, -6), "20 км", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, INK)
	draw_legend(font, Vector2(frame.end.x + 24, frame.position.y + 23))
	if not status.is_empty():
		draw_string(font, frame.position + Vector2(16, 87), status, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, INK)

func draw_legend(font: Font, origin: Vector2) -> void:
	draw_string(font, origin, "Биомы", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, INK)
	var row := 0
	for biome in WorldData.BIOMES:
		var style: Array = WorldData.BIOMES[biome]
		var at := origin + Vector2(0, 30 + row * 26)
		draw_rect(Rect2(at + Vector2(0, -12), Vector2(13, 13)), Color(style[1]))
		draw_string(font, at + Vector2(22, 0), style[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)
		row += 1
	if loaded:
		var at := origin + Vector2(0, 304)
		draw_string(font, at, "Ключ мира " + seed_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, MUTED)
		if selected >= 0:
			var region := regions[selected]
			var description: String = "%02d  ·  %s" % [region.id, WorldData.BIOMES[region.biome][0]]
			draw_string(font, at + Vector2(0, 32), description, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, INK)
			draw_string(font, at + Vector2(0, 54), "%.1f км²" % region.area, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, MUTED)
		else:
			draw_string(font, at + Vector2(0, 32), "Выберите область", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, MUTED)

func draw_outline(polygon: PackedVector2Array, color: Color, width: float) -> void:
	var loop := polygon.duplicate()
	loop.append(loop[0])
	draw_polyline(loop, color, width, true)

func transform_points(points: PackedVector2Array, origin: Vector2, scale: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	result.resize(points.size())
	for index in points.size():
		result[index] = points[index] * scale + origin
	return result
