extends Control

const WorldData = preload("res://world_data.gd")
const TerrainView = preload("res://terrain_view.gd")
const WorldSimulation = preload("res://world_simulation.gd")
const WindowLayout = preload("res://window_layout.gd")
const GameSave = preload("res://game_save.gd")
const TitleMenu = preload("res://title_menu.gd")
const TimeControls = preload("res://time_controls.gd")
const TimeSkipOverlay = preload("res://time_skip_overlay.gd")
const BACKGROUND := Color("17242c")
const OCEAN := Color("263c49")
const GRID := Color("344d59")
const INK := Color("eef1e6")
const MUTED := Color("adbdbe")
const LAND_INK := Color("283a39")
const FULLSCREEN_BUTTON_WIDTH := 48.0
const AUTOSAVE_SECONDS := 300.0
const SKIP_COMBAT_RADIUS := 50.0
const SKIP_STEP := 0.125
const SKIP_FRAME_BUDGET_USEC := 10_000
const SKIP_MINUTES_PER_SECOND := 1440.0 / WorldSimulation.SECONDS_PER_DAY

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
var overview_button:=Button.new()
var overview:=preload("res://regional_overview.gd").new()
var coast_button := Button.new()
var fullscreen_button := Button.new()
var windowed_mode := Window.MODE_WINDOWED
var show_title_menu := true
var session_started := false
var campaign_paused := false
var coast_preview := false
var title_menu: TitleMenu
var simulation := WorldSimulation.new()
var window_layout := WindowLayout.new()
var map_clock_elapsed := 0.0
var persistence_enabled := true
var save_directory := "user://saves"
var autosave_elapsed := 0.0
var saved_on_close := false
var preserve_backup := false
var latest_save_error: Error = OK
var time_controls := TimeControls.new()
var time_skip_overlay := TimeSkipOverlay.new()
var time_skip_summary := AcceptDialog.new()
var life_summary := AcceptDialog.new()
var succession_button: Button
var playback_speed := 1
var playback_paused := false
var skip_started_at := 0.0
var skip_checkpoint := {}
var skip_until := -1.0
var skip_interrupted := false

func _ready() -> void:
	get_window().min_size = Vector2i(640, 580)
	if source_path.is_empty():
		source_path = WorldData.default_path()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--world="):
			source_path = WorldData.absolute_path(argument.trim_prefix("--world="))
		elif argument == "--coast-preview":
			persistence_enabled = false
			show_title_menu = false
			coast_preview = true
	region_button.text = "Открыть участок"
	region_button.pressed.connect(open_selected_region)
	coast_button.text = "Продолжить путешествие"
	coast_button.pressed.connect(open_starting_shore)
	add_child(overview)
	overview_button.text="Власть и поселения"
	overview_button.pressed.connect(func():
		if selected>=0:overview.show_region(simulation,regions[selected].id))
	add_child(overview_button)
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
	add_child(time_controls)
	time_controls.pause_requested.connect(toggle_playback_pause)
	time_controls.speed_requested.connect(select_playback_speed)
	time_controls.skip_requested.connect(start_day_skip)
	add_child(time_skip_overlay)
	time_skip_summary.title = "Пропуск суток прерван"
	time_skip_summary.ok_button_text = "Понятно"
	add_child(time_skip_summary)
	life_summary.title = "Смерть от старости"
	life_summary.ok_button_text = "В главное меню"
	succession_button = life_summary.add_button("Продолжить за наследника",true,"inherit")
	life_summary.custom_action.connect(continue_dynasty)
	life_summary.confirmed.connect(return_to_title)
	life_summary.canceled.connect(return_to_title)
	add_child(life_summary)
	simulation.combat_detected.connect(on_skip_combat)
	if show_title_menu:
		title_menu = TitleMenu.new()
		title_menu.continue_requested.connect(continue_game)
		title_menu.new_game_requested.connect(start_campaign.bind(false))
		add_child(title_menu)
		update_title_menu()
	resized.connect(update_buttons)
	read_world()
	update_buttons()

func _input(event: InputEvent) -> void:
	if is_instance_valid(terrain_view) and terrain_view.path_panel.visible:
		return
	if time_skip_overlay.visible:
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: Key = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if key == KEY_F11:
		toggle_fullscreen()
		get_viewport().set_input_as_handled()
	elif key == KEY_SPACE and time_controls.visible and not time_skip_summary.visible:
		toggle_playback_pause()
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
	if time_skip_overlay.visible:
		time_skip_overlay.advance_fade(delta)
		if skip_until >= 0.0 and time_skip_overlay.darkness == 1.0:
			advance_day_skip()
		if not time_skip_overlay.visible:
			sync_playback()
			if skip_interrupted:
				time_skip_summary.popup_centered()
		return
	if campaign_paused:
		return
	elapsed += delta
	if elapsed >= 1.0:
		elapsed = 0.0
		read_world()
	if loaded and session_started and persistence_enabled and not playback_paused:
		autosave_elapsed += delta
		if autosave_elapsed >= AUTOSAVE_SECONDS and simulation.regional_day==null:
			save_game()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		saved_on_close = save_game()

func _exit_tree() -> void:
	if not saved_on_close:
		save_game()

func save_game() -> bool:
	if simulation.life_ended() or not persistence_enabled or not loaded or not session_started or seed_text.is_empty():
		return true
	autosave_elapsed = 0.0
	var path := GameSave.path_for(save_directory, source_path, seed_text)
	var error := GameSave.write(path, simulation.save_state(), not preserve_backup)
	if error != OK and error != latest_save_error:
		push_warning("Не удалось сохранить игру: " + error_string(error))
	if error == OK:
		preserve_backup = false
	latest_save_error = error
	return error == OK

func restore_game() -> bool:
	preserve_backup = false
	if not persistence_enabled:
		return false
	var primary := GameSave.path_for(save_directory, source_path, simulation.seed)
	var snapshot := GameSave.read(primary)
	if not snapshot.is_empty() and simulation.restore_state(snapshot):
		return true
	preserve_backup = FileAccess.file_exists(primary)
	var backup := GameSave.read(primary + ".bak")
	return not backup.is_empty() and simulation.restore_state(backup)

func _physics_process(delta: float) -> void:
	if overview.visible:return
	if is_instance_valid(terrain_view) and (terrain_view.path_panel.visible or terrain_view.travel_dialog.visible):
		return
	if not loaded or not session_started or campaign_paused or playback_paused or time_skip_overlay.visible:
		return
	var speaker = terrain_view.conversation.resident if terrain_view != null else null
	var hero_before := simulation.hero_point
	if simulation.abilities.casting >= 0 and terrain_view != null and terrain_view.hero_movement() != Vector2.ZERO:
		simulation.cancel_cast("Применение прервано движением.")
	simulation.advance_frame(delta * playback_speed, speaker)
	if simulation.life_ended():
		show_life_summary()
		return
	if speaker != null and not speaker.alive:
		terrain_view.conversation.dismiss()
	time_controls.skip_button.disabled = simulation.hero.hp <= 0.0
	if terrain_view != null and terrain_view.hero.visible and simulation.hero_point != hero_before:
		terrain_view.apply_teleport(simulation.hero_point)
	if terrain_view == null:
		map_clock_elapsed += delta
		if map_clock_elapsed >= 0.1:
			map_clock_elapsed = 0.0
			queue_redraw()

func show_life_summary() -> void:
	if terrain_view != null:
		terrain_view.character_panel.scroll.fatal_attempt.hide()
	life_summary.title = "Гибель при прорыве" if simulation.ended_by_breakthrough else "Смерть от старости"
	campaign_paused = true
	skip_until = -1.0
	skip_interrupted = false
	time_skip_overlay.hide()
	sync_playback()
	life_summary.dialog_text = "%s\n%s · %s" % [simulation.hero_notice, simulation.clock_text(true), simulation.hero.title()]
	if persistence_enabled:
		life_summary.dialog_text += "\nПоследнее сохранение не изменено."
	var heir := simulation.society.families.heir(simulation.society.last_day)
	succession_button.visible = heir != null
	if heir != null:
		life_summary.dialog_text += "\nНаследник · %s, %s. Имущество останется в семье." % [
			heir.person_name,WorldSimulation.Life.year_text(heir.life.age(simulation.society.last_day))]
	life_summary.popup_centered()

func continue_dynasty(action: StringName) -> void:
	if action != &"inherit" or not simulation.succeed_hero():
		return
	life_summary.hide()
	if terrain_view != null:
		terrain_view.conversation.dismiss()
		terrain_view.character_panel.close_all()
		terrain_view.apply_teleport(simulation.hero_point)
	campaign_paused = false
	playback_paused = true
	sync_playback()

func return_to_title() -> void:
	if simulation.life_ended():
		get_tree().reload_current_scene()

func toggle_playback_pause() -> void:
	if session_started and not campaign_paused and not time_skip_overlay.visible:
		playback_paused = not playback_paused
		sync_playback()

func select_playback_speed(speed: int) -> void:
	if not session_started or campaign_paused or time_skip_overlay.visible:
		return
	playback_speed = speed
	playback_paused = false
	sync_playback()

func sync_playback() -> void:
	if is_instance_valid(terrain_view):
		var frozen := campaign_paused or (playback_paused and (terrain_view.hero.visible or not terrain_view.winter_view.visible)) or time_skip_overlay.visible
		terrain_view.process_mode = Node.PROCESS_MODE_DISABLED if frozen else Node.PROCESS_MODE_INHERIT
		terrain_view.playback_speed = playback_speed
	update_time_controls()

func update_time_controls() -> void:
	time_controls.visible = loaded and session_started and not campaign_paused and not time_skip_overlay.visible
	time_controls.refresh(playback_paused, playback_speed, simulation.hero.hp > 0.0)
	time_controls.reset_size()
	var centered := (size.x - time_controls.size.x) * 0.5
	var left := minf(maxf(centered, 270.0), size.x - time_controls.size.x - 30.0) if is_instance_valid(terrain_view) else centered
	time_controls.position = Vector2(left, 103.0)

func start_day_skip(days := 1) -> void:
	if is_instance_valid(terrain_view) and terrain_view.path_panel.visible:
		return
	if days <= 0 or not loaded or not session_started or campaign_paused or time_skip_overlay.visible or simulation.hero.hp <= 0.0:
		return
	skip_started_at = simulation.elapsed
	skip_checkpoint = simulation.news_checkpoint()
	skip_until = skip_started_at + days * WorldSimulation.SECONDS_PER_DAY
	skip_interrupted = false
	for cue in simulation.combat_visuals:
		if cue.kind in WorldSimulation.COMBAT_CUES and simulation.elapsed - float(cue.at) <= WorldSimulation.COMBAT_VISUAL_LIFETIME:
			on_skip_combat(cue.from, cue.to)
	if is_instance_valid(terrain_view):
		terrain_view.conversation.dismiss()
	move_child(time_skip_overlay, -1)
	time_skip_overlay.cover((skip_until - skip_started_at) * SKIP_MINUTES_PER_SECOND)
	sync_playback()

func on_skip_combat(from: Vector2, to: Vector2) -> void:
	if skip_until < 0.0 or skip_interrupted:
		return
	var point := simulation.hero_point
	var nearest := to if to.is_finite() else from
	if from.is_finite() and to.is_finite():
		nearest = Geometry2D.get_closest_point_to_segment(point, from, to)
	skip_interrupted = point.distance_squared_to(nearest) <= SKIP_COMBAT_RADIUS * SKIP_COMBAT_RADIUS

func advance_day_skip() -> void:
	var deadline := Time.get_ticks_usec() + SKIP_FRAME_BUDGET_USEC
	while not skip_interrupted and simulation.elapsed < skip_until:
		simulation.advance(minf(SKIP_STEP, skip_until - simulation.elapsed))
		if simulation.life_ended():
			show_life_summary()
			return
		if Time.get_ticks_usec() >= deadline:
			break
	var simulated_minutes := (simulation.elapsed - skip_started_at) * SKIP_MINUTES_PER_SECOND
	time_skip_overlay.update_progress(simulated_minutes)
	if not skip_interrupted and simulation.elapsed < skip_until:
		return
	skip_until = -1.0
	simulation.finish_summary(skip_checkpoint, "Пропуск прерван" if skip_interrupted else "Пропуск времени")
	skip_checkpoint = {}
	if skip_interrupted:
		playback_paused = true
		var minutes := floori(simulated_minutes + 0.000001)
		@warning_ignore("integer_division")
		time_skip_summary.dialog_text = "Прошло %d ч %02d мин.\nПоблизости идёт нападение." % [minutes / 60, minutes % 60]
	if is_instance_valid(terrain_view):
		terrain_view.sync_residents()
		if terrain_view.hero.visible:
			terrain_view.apply_teleport(simulation.hero_point)
		else:
			terrain_view.rebuild()
		terrain_view.refresh_character()
		terrain_view.ability_effects.queue_redraw()
	queue_redraw()
	time_skip_overlay.reveal()

func read_world() -> void:
	var file := FileAccess.open(source_path, FileAccess.READ)
	var source := "" if file == null else file.get_as_text()
	if source == last_source and not source.is_empty():
		if not status.is_empty():
			status = ""
			update_title_menu()
			queue_redraw()
		return
	var document := WorldData.parse(source) if not source.is_empty() else {}
	if document.is_empty():
		var message := "Ожидается файл карты" if file == null else "Файл карты не удалось прочитать"
		if status != message:
			status = message
			update_title_menu()
			queue_redraw()
		return
	var changed_seed: bool = not loaded or seed_text != document.seed
	if loaded and session_started and changed_seed and not save_game():
		status = "Не удалось сохранить текущий мир. Смена карты отложена."
		simulation.hero_notice = status
		queue_redraw()
		return
	var updated: Array[Dictionary] = []
	for region in document.regions:
		updated.append({
			"id": int(region.id), "name": region.get("name", ""), "biome": region.biome, "area": region.area_km2,
			"center": Vector2(region.center[0], region.center[1]),
			"points": WorldData.decode_points(region.polygon),
		})
	coast = WorldData.decode_points(document.coast)
	regions = updated
	world_document = document
	last_source = source
	seed_text = document.seed
	loaded = true
	status = ""
	selected = -1
	if session_started:
		simulation.load_map(document)
		if changed_seed:
			if restore_game() and title_menu != null:
				pause_loaded_game()
			autosave_elapsed = 0.0
		if is_instance_valid(terrain_view):
			terrain_view.replace_world(world_document, simulation.hero_point if changed_seed else Vector2.INF)
	elif show_title_menu:
		if changed_seed:
			title_menu.new_game_dialog.hide()
		title_menu.set_map(coast, regions)
		update_title_menu()
	else:
		start_campaign(false)
	update_buttons()

func update_title_menu() -> void:
	if title_menu == null or session_started:
		return
	var day := 0
	var save_present := false
	if loaded and persistence_enabled:
		var path := GameSave.path_for(save_directory, source_path, seed_text)
		save_present = FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak")
		for candidate in [path, path + ".bak"]:
			var snapshot := GameSave.read(candidate)
			var fields: Variant = snapshot.get("fields")
			var day_length := WorldSimulation.save_seconds_per_day(snapshot)
			if day_length > 0.0 and snapshot.get("seed") == seed_text and fields is Dictionary and WorldData.number(fields.get("elapsed")) and fields.elapsed >= 0.0:
				day = int(float(fields.elapsed) / day_length) + 1
				break
	var message := status
	if message.is_empty() and day == 0 and save_present:
		message = "Сохранение не удалось прочитать"
	title_menu.configure(loaded and status.is_empty(), day, save_present, message)

func continue_game() -> void:
	if campaign_paused:
		campaign_paused = false
		title_menu.hide()
		sync_playback()
		update_buttons()
	else:
		start_campaign(true)

func start_campaign(from_save: bool) -> void:
	if not loaded or session_started:
		return
	simulation.load_map(world_document)
	if from_save and not restore_game():
		title_menu.configure(true, 0, true, "Сохранение не удалось загрузить")
		return
	if not from_save and title_menu != null:
		simulation.hero.traits.root = title_menu.selection.root
		simulation.hero.traits.gift = title_menu.selection.gift
	session_started = true
	if from_save:
		pause_loaded_game()
	elif title_menu != null:
		title_menu.hide()
	update_buttons()
	if coast_preview:
		open_terrain.call_deferred(Vector2i(-1, -1), "Побережье материка")
	else:
		open_starting_shore.call_deferred()

func pause_loaded_game() -> void:
	campaign_paused = true
	title_menu.show_loaded_pause()
	move_child(title_menu, -1)
	sync_playback()

func map_rect() -> Rect2:
	var available := size.x - 258.0
	var side := minf(available - 44.0, size.y - 130.0)
	return Rect2(Vector2(22 + (available - 44.0 - side) * 0.5, 96), Vector2(side, side))

func _gui_input(event: InputEvent) -> void:
	if not session_started or campaign_paused or not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var frame := map_rect()
	if not frame.has_point(event.position):
		return
	var point: Vector2 = (event.position - frame.position) * 100.0 / frame.size.x
	selected = -1
	for index in regions.size():
		if Geometry2D.is_point_in_polygon(point, regions[index].points):
			selected = index
			break
	if event.double_click and loaded:
		open_terrain(Vector2i(point * 1000.0), selected_caption())
	else:
		update_buttons()
	accept_event()

func update_buttons() -> void:
	var frame := map_rect()
	var left := frame.end.x + 24
	region_button.position = Vector2(left, frame.position.y + 390)
	coast_button.position = Vector2(left, frame.position.y + 427)
	var map_open := session_started and not campaign_paused and not is_instance_valid(terrain_view)
	region_button.visible = map_open and selected >= 0
	overview_button.visible=region_button.visible and loaded
	overview_button.position=Vector2(left,frame.position.y)
	region_button.text = "Осмотреть область" if selected>=0 and simulation.provinces.has(regions[selected].id) else "Открыть участок"
	coast_button.visible = map_open
	fullscreen_button.visible = session_started
	update_time_controls()
	queue_redraw()

func selected_caption() -> String:
	if selected >= 0 and not regions[selected].name.is_empty():
		return regions[selected].name
	return "Участок материка"

func open_selected_region() -> void:
	if selected >= 0:
		open_terrain(Vector2i(regions[selected].center * 1000.0), selected_caption())
		if is_instance_valid(terrain_view) and terrain_view.winter_view.visible:
			terrain_view.toggle_survey_map()

func open_starting_shore() -> void:
	open_terrain(simulation.hero_point, "Побережье материка", true)

func open_terrain(point: Vector2, caption: String, preview_hero := false) -> void:
	if not session_started or is_instance_valid(terrain_view):
		return
	terrain_view = TerrainView.new()
	terrain_view.simulation = simulation
	terrain_view.window_layout = window_layout
	terrain_view.footer_reserved_width = FULLSCREEN_BUTTON_WIDTH + 12.0
	if campaign_paused or playback_paused or time_skip_overlay.visible:
		terrain_view.process_mode = Node.PROCESS_MODE_DISABLED
	terrain_view.playback_speed = playback_speed
	add_child(terrain_view)
	move_child(fullscreen_button, -1)
	move_child(time_controls, -1)
	if campaign_paused and title_menu != null:
		move_child(title_menu, -1)
	terrain_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	terrain_view.closed.connect(close_terrain)
	terrain_view.show_location(world_document, Vector2(point), caption, preview_hero)
	if terrain_view.winter_view.visible:
		sync_playback()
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
		summary += "    ·    " + simulation.clock_text(true)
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
	if not overview_button.visible:draw_string(font, origin, "Биомы", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, INK)
	var row := 0
	for biome in WorldData.BIOMES:
		var style: Array = WorldData.BIOMES[biome]
		var at := origin + Vector2(0, 30 + row * 19)
		draw_rect(Rect2(at + Vector2(0, -12), Vector2(13, 13)), Color(style[1]))
		draw_string(font, at + Vector2(22, 0), style[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)
		row += 1
	if loaded:
		var at := origin + Vector2(0, 223)
		if selected>=0:
			var id: int = regions[selected].id
			var enemies := simulation.relations.enemies(id)
			var migration:=simulation.migration
			var rural:=migration.growth.population(id)
			var sites:Array=migration.growth.areas[id].villages
			var cities:=sites.filter(func(v):return v.city>0).size()
			var schools:=sites.filter(func(v):return v.master>0).size()
			var held:=sites.filter(func(v):return v.owner>0).size()
			var villages:=sites.size()-cities
			var camps:Array=simulation.society.bands if id==WorldData.CRANE_REGION and simulation.town!=null else migration.bands[id]
			var forts:=camps.filter(func(g):return g.get("fort",0)>0).size()
			var flow:="Морем %d"%migration.ships[id] if id in migration.ports else "Принято %d"%migration.settled[id]
			flow+=" · Крепости %d · захватов %d"%[forts,held]
			var bands:int=migration.bands[id].size()
			var outlaws:=migration.outlaws(id)
			if id==WorldData.CRANE_REGION and simulation.town!=null:
				bands=0
				for band in simulation.society.bands:
					var active:int=band.members.filter(func(p):return p.alive).size()
					outlaws+=active
					if active>0:bands+=1
			draw_string(font,at+Vector2(0,108),flow,HORIZONTAL_ALIGNMENT_LEFT,-1,14,MUTED)
			draw_string(font,at+Vector2(0,126),"Шаек %d · бойцов %d · врагов %d" % [bands,outlaws,enemies],HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("f2aa97"))
			if not simulation.provinces.has(id):
				draw_string(font,at+Vector2(0,144),"Новые города %d · сёла %d · секты %d"%[cities,villages,schools],HORIZONTAL_ALIGNMENT_LEFT,-1,14,INK)
			if simulation.provinces.has(id):
				var province: WorldSimulation.Province = simulation.provinces[id]
				draw_string(font,at,"%02d · %s"%[id,province.land.NAME.trim_prefix("Область ")],HORIZONTAL_ALIGNMENT_LEFT,-1,18,INK)
				var capitals:int=province.land.sites.filter(func(v):return v.kind=="город").size()
				var orders:int=province.land.sites.filter(func(v):return v.kind=="секта").size()
				var notes := ["%.1f км² · %d жителей" % [regions[selected].area,province.population+rural],
					"Города %d · секты %d · сёла %d"%[capitals+cities,orders+schools,province.land.sites.size()-capitals-orders+villages],"Поставок · %d" % province.deliveries,
					"Tab · карта и осмотр"]
				if id==WorldData.SAND_REGION:
					notes[2]="С севера · %d  Остались · %d"%[migration.visits,migration.north_settled]
				for i in notes.size():
					draw_string(font,at+Vector2(0,23+i*22),notes[i],HORIZONTAL_ALIGNMENT_LEFT,-1,14,MUTED)
				return
		if selected >= 0 and simulation.distant.areas.has(regions[selected].id):
			var distant := regions[selected]
			var title := "%02d · %s · %.0f км²" % [distant.id, WorldData.BIOMES[distant.biome][0], distant.area]
			draw_string(font, at, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, INK)
			var lines := simulation.distant.summary(distant.id,simulation.migration.growth.population(distant.id)).split("\n")
			for i in lines.size():
				draw_string(font, at + Vector2(0, 18 + i * 18), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, MUTED)
			return
		draw_string(font, at, "Ключ мира " + seed_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, MUTED)
		if selected >= 0:
			var region := regions[selected]
			var description: String = "%02d  ·  %s" % [region.id, WorldData.BIOMES[region.biome][0]]
			var detail := "%.1f км²" % region.area
			if not region.name.is_empty():
				description = "%02d  ·  %s" % [region.id, region.name]
				detail = "%s  ·  %s" % [WorldData.BIOMES[region.biome][0], detail]
			draw_string(font, at + Vector2(0, 32), description, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, INK)
			draw_string(font, at + Vector2(0, 54), detail, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, MUTED)
			if region.id == WorldData.CRANE_REGION:
				var recipes := simulation.distant.Workshops.products(region.id)
				for i in recipes.size():
					draw_string(font, at + Vector2(0, 73+i*17), recipes[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)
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
