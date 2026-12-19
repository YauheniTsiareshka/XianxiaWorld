extends SceneTree

const Main = preload("res://main.tscn")
const Town = preload("res://region17_town.gd")
const Cultivation = preload("res://cultivation_state.gd")
const Abilities = preload("res://hero_abilities.gd")
const TEMPLATE := "res://tools/animation_preview.html"
const DATA_MARKER := "__ANIMATION_PREVIEW_DATA__"
const FRAME_SIZE := Vector2i(384, 216)
const FPS := 14
const ATLAS_COLUMNS := 6
const SECONDS_PER_FRAME := 1.0 / FPS
const TOWN_CENTER := Vector2(24680, 85616)
const WALK_DIRECTIONS := [Vector2.RIGHT, Vector2.UP, Vector2.LEFT, Vector2.DOWN]

var game: Control
var detail: Control
var simulation: RefCounted

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var output := ProjectSettings.globalize_path("res://../animation-previews.html").simplify_path()
	var args := OS.get_cmdline_user_args()
	var lake_only := args.has("--belozerye")
	if lake_only:
		args.remove_at(args.find("--belozerye"))
		output = ProjectSettings.globalize_path("res://../belozerye-previews.html").simplify_path()
	if not args.is_empty():
		if args.size() != 1 or not args[0].begins_with("--output=") or args[0].length() <= 9:
			printerr("Usage: godot --path game --script res://tools/generate_animation_preview.gd -- [--belozerye] [--output=PATH]")
			quit(2)
			return
		var destination := args[0].trim_prefix("--output=")
		output = destination.simplify_path() if destination.is_absolute_path() else ProjectSettings.globalize_path("res://../" + destination).simplify_path()
	if DisplayServer.get_name() == "headless":
		fail("This generator needs Godot's graphics renderer. Run it without --headless.")
		return
	var template := FileAccess.get_file_as_string(TEMPLATE)
	if template.count(DATA_MARKER) != 1 or output == ProjectSettings.globalize_path(TEMPLATE):
		fail("The HTML template is missing its data marker or was chosen as the output.")
		return

	root.size = Vector2i(840, 620)
	game = Main.instantiate()
	game.persistence_enabled = false
	game.show_title_menu = false
	root.add_child(game)
	await process_frame
	await process_frame
	detail = game.terrain_view
	simulation = game.simulation
	if detail == null or detail.town == null:
		fail("The gallery needs the saved region 17 coast from world-data/continent.json.")
		return
	game.set_process(false)
	game.set_physics_process(false)
	detail.set_physics_process(false)
	detail.tile_pixels = 32.0

	var clips: Array[Dictionary] = []
	if not lake_only:
		clips.append(await record_hero_walk())
		for realm in Cultivation.STAGES.size():
			clips.append(await record_meditation(realm, false))
			clips.append(await record_meditation(realm, true))
		for realm in Cultivation.HIGHEST_MANUAL_STAGE:
			clips.append(await record_breakthrough(realm))
		clips.append(await record_basic_attack())
	for id in Cultivation.ABILITY_LAYOUT.size():
		var book:=Cultivation.ability_manual(id)
		if lake_only and book not in Cultivation.LAKE_BOOKS:
			continue
		var clip:=await record_ability(id)
		if not clip.is_empty() and book in Cultivation.LAKE_BOOKS:
			var icon:=preload("res://wanderer_scroll_style.gd").technique_ability_icon(id)
			clip.icon=Marshalls.raw_to_base64(icon.get_image().save_png_to_buffer())
			if lake_only:
				clip.category=Cultivation.MANUALS[book].name
		clips.append(clip)
	if not lake_only:
		for item in Cultivation.Equipment.ACTIVE:
			clips.append(await record_artifact(item))
		clips.append(await record_wildlife("wolf"))
		clips.append(await record_wildlife("bear"))
		clips.append(await record_resident_walk())
	for clip in clips:
		if clip.is_empty():
			fail("Godot did not capture an animation. Check the renderer and region 17 assets.")
			return
	var data := {
		"width": FRAME_SIZE.x, "height": FRAME_SIZE.y, "fps": FPS, "columns": ATLAS_COLUMNS,
		"clips": clips,
	}
	var html := template.replace(DATA_MARKER, JSON.stringify(data).replace("<", "\\u003c"))
	var error := write_html(output, html)
	if error != OK:
		fail("Could not write %s: %s" % [output, error_string(error)])
		return
	print("Saved ", clips.size(), " animation previews: ", output)
	quit()

func place_hero(point: Vector2, camera: Vector2) -> void:
	detail.hero_position = point
	detail.center = camera
	simulation.hero_point = point
	detail.walking = false
	detail.rebuild()

func record_hero_walk() -> Dictionary:
	var start := TOWN_CENTER + Vector2(-1, 0)
	place_hero(start, TOWN_CENTER)
	var move_hero := func(frame: int) -> void:
		@warning_ignore("integer_division")
		detail.advance_hero(WALK_DIRECTIONS[frame / FPS], SECONDS_PER_FRAME)
		detail.center = TOWN_CENTER
		detail.rebuild()
	return await capture("Походка героя", "Персонажи", "Четыре направления", FPS * 4, move_hero)

func record_basic_attack() -> Dictionary:
	simulation.hero = Cultivation.new()
	simulation.abilities = Abilities.new()
	detail.facing = 1
	var point := Vector2(Town.SPAWN)
	place_hero(point, point + Vector2(1.6, -1.7))
	var direction := (Abilities.TARGET_POINT + Abilities.TARGET_OFFSET - point - Abilities.PROJECTILE_OFFSET).normalized()
	if not simulation.fire_basic_attack(direction):
		return {}
	var simulate := func(frame: int) -> void:
		if frame > 0:
			simulation.advance(SECONDS_PER_FRAME)
		detail.ability_effects.queue_redraw()
	var caption := "Шар ци · %d м · кулдаун %.0f с" % [Abilities.BASIC_ATTACK_RANGE, Abilities.BASIC_ATTACK_INTERVAL]
	return await capture("Базовая атака", "Умения", caption, FPS, simulate)

func record_meditation(realm: int, train_ability: bool) -> Dictionary:
	if detail.lotus_poses.size() != 3:
		return {}
	simulation.hero = Cultivation.new(realm * Cultivation.LEVELS_PER_REALM + 1)
	var ability := Cultivation.ability_id(simulation.hero.active_manual, Cultivation.AbilityType.ATTACK)
	detail.facing = 0
	var previous_scale: float = detail.tile_pixels
	var notice_visible: bool = detail.hero_activity.visible
	var status_visible: bool = detail.hero_status.visible
	detail.tile_pixels = 54.0
	detail.hero_activity.hide()
	detail.hero_status.hide()
	var point := Vector2(24691, 85576)
	place_hero(point, point + Vector2.UP * 0.65)
	var start: float = simulation.elapsed
	var meditate := func(frame: int) -> void:
		simulation.elapsed = start + frame * SECONDS_PER_FRAME
		if frame == 5:
			if train_ability:
				simulation.meditate_on_ability(ability)
			else:
				simulation.toggle_hero_meditation()
		elif frame == FPS * 3:
			simulation.stop_hero_meditation("")
		detail.position_hero()
	var title := "Восходящая спираль" if train_ability else "Орбиты ци"
	var caption := "Тренировка умения" if train_ability else "Обычная медитация"
	var clip := await capture(title + " · " + Cultivation.STAGES[realm], "Медитация", caption, FPS * 3 + 7, meditate)
	detail.tile_pixels = previous_scale
	detail.hero_activity.visible = notice_visible
	detail.hero_status.visible = status_visible
	return clip

func record_breakthrough(realm: int) -> Dictionary:
	var cultivator := Cultivation.new((realm + 1) * Cultivation.LEVELS_PER_REALM)
	var book: int = Cultivation.DEFAULT_MANUAL[realm + 1]
	cultivator.manual_levels[book] = cultivator.rank
	cultivator.select_manual(book)
	cultivator.breakthrough = Cultivation.BREAKTHROUGH_TARGET
	cultivator.pills[realm] = 1
	cultivator.failed_attempts = 5
	simulation.hero = cultivator
	simulation.abilities = Abilities.new()
	simulation.clear_combat_visuals()
	detail.facing = 0
	var previous_scale: float = detail.tile_pixels
	var notice_visible: bool = detail.hero_activity.visible
	var status_visible: bool = detail.hero_status.visible
	detail.tile_pixels = 54.0
	detail.hero_activity.hide()
	detail.hero_status.hide()
	var point := Vector2(24691, 85576)
	place_hero(point, point + Vector2.UP * 0.52)
	var simulate := func(frame: int) -> void:
		if frame == 4:
			simulation.break_through()
		if frame >= 4:
			simulation.advance(SECONDS_PER_FRAME)
		detail.position_hero()
		detail.ability_effects.queue_redraw()
	var caption := "Сбор ци → вспышка новой стадии"
	var clip := await capture(Cultivation.STAGES[realm + 1], "Прорывы", caption, FPS * 3, simulate)
	detail.tile_pixels = previous_scale
	detail.hero_activity.visible = notice_visible
	detail.hero_status.visible = status_visible
	return clip if cultivator.realm() == realm + 1 else {}

func record_artifact(item: int) -> Dictionary:
	simulation.hero = Cultivation.new(41)
	simulation.abilities = Abilities.new()
	simulation.flights.clear()
	simulation.hero.gear.owned[item] = 1
	if not simulation.hero.gear.equip(simulation.hero,item):
		return {}
	var point := Vector2(Town.SPAWN)
	place_hero(point,point+Vector2(1.6,-1.7))
	var simulate := func(frame: int) -> void:
		if frame == 7:
			simulation.launch_artifacts(null,&"training")
		if frame>0:
			simulation.advance(SECONDS_PER_FRAME)
		detail.ability_effects.queue_redraw()
	var clip := await capture(Cultivation.Equipment.NAMES[item],"Артефакты","Вылет, удар и возвращение",FPS*2,simulate)
	return clip if simulation.abilities.target_hp < Abilities.TARGET_HP else {}

func record_ability(id: int) -> Dictionary:
	var ability := Cultivation.ability_definition(id)
	var manual := Cultivation.ability_manual(id)
	var kind := Cultivation.ability_kind(id)
	var defence := kind == Cultivation.AbilityType.DEFENCE
	var level := maxi(Cultivation.MANUALS[manual].ceiling - 9, Cultivation.unlock_at(id))
	simulation.hero = Cultivation.new(level, 1.0, false)
	simulation.hero.manual_levels[manual] = level
	simulation.hero.select_manual(manual)
	simulation.abilities = Abilities.new()
	simulation.hero_meditating = false
	detail.facing = 1
	if kind in [Cultivation.AbilityType.MOVEMENT, Cultivation.AbilityType.ESCAPE]:
		return await record_teleport(id)
	var point := Vector2(Town.SPAWN)
	var previous_scale: float = detail.tile_pixels
	if kind == Cultivation.AbilityType.ATTACK and ability.get("range",10) < 4.5:
		point = Abilities.TARGET_POINT + Vector2(-3,1)
	if kind in [Cultivation.AbilityType.AREA,Cultivation.AbilityType.RITUAL]:
		detail.tile_pixels = 93.0/ability.range
		place_hero(point,point)
	else:
		place_hero(point, point + Vector2(1.6, -1.7))
	var direction := (Abilities.TARGET_POINT + Abilities.TARGET_OFFSET - point - Abilities.PROJECTILE_OFFSET).normalized()
	if not simulation.begin_ability(id, direction):
		return {}
	var duration: float = simulation.hero.ability_duration(id) + 0.65 if defence else 2.45
	if id == Abilities.ICE_NEEDLE:
		duration = simulation.hero.ability_prepare_time(id) + Abilities.ICE_IMPACT_DURATION + 0.35
	var simulate := func(frame: int) -> void:
		if frame > 0:
			simulation.advance(SECONDS_PER_FRAME)
		detail.ability_effects.queue_redraw()
	var school: String = Cultivation.MANUALS[manual].name
	var clip := await capture(ability.name, "Умения", school + " · " + Cultivation.ABILITY_TYPES[kind], ceili(duration * FPS), simulate)
	detail.tile_pixels = previous_scale
	return clip

func record_teleport(id: int) -> Dictionary:
	var passive := Cultivation.ability_kind(id) == Cultivation.AbilityType.ESCAPE
	var away := Cultivation.aims_away_from_cursor(id)
	var point := Abilities.TARGET_POINT + Vector2.RIGHT * 5.0 if passive else TOWN_CENTER
	var direction := Vector2.LEFT if away else Vector2.RIGHT
	var reach: float = simulation.hero.ability_range(id)
	var stationary := passive and Cultivation.ability_manual(id)==Cultivation.OAK
	var destination: Vector2 = point if stationary else simulation.teleport_landing(point, direction, reach)
	if not destination.is_finite():
		return {}
	var camera := (Abilities.TARGET_POINT if passive else point).lerp(destination, 0.5)
	var previous_scale: float = detail.tile_pixels
	detail.tile_pixels = minf(12.0 if passive else 16.0, 325.0 / (reach + (5.0 if passive else 0.0)))
	if stationary:
		detail.tile_pixels=29.0
		camera=point+Vector2.UP
	detail.face_direction(direction)
	place_hero(point, camera)
	if passive:
		simulation.hero.qi = 0.0
		simulation.hero.hp = simulation.hero.max_hp() * 0.251
		simulation.abilities.response_remaining = 0.48
	elif not simulation.begin_ability(id, direction):
		return {}
	var simulate := func(frame: int) -> void:
		if frame > 0:
			simulation.advance(SECONDS_PER_FRAME)
			if detail.hero_position != simulation.hero_point:
				place_hero(simulation.hero_point, camera)
		detail.ability_effects.queue_redraw()
	var ability := Cultivation.ability_definition(id)
	var school: String = Cultivation.MANUALS[Cultivation.ability_manual(id)].name
	var caption := "Против курсора" if away else "К курсору"
	if passive:
		caption = "Пассивный побег"
	var description: String = school+" · Щит на 3000 урона" if stationary else "%s · %s · %.0f м" % [school, caption, point.distance_to(destination)]
	var clip := await capture(ability.name, "Умения", description, ceili(1.35 * FPS), simulate)
	detail.tile_pixels = previous_scale
	# A preview must show a real cast or escape that reaches its landing point.
	if simulation.hero_point != destination or (stationary and simulation.abilities.lake.bastion<=0):
		printerr("No landing for ",ability.name," · ",simulation.hero_point," vs ",destination)
		return {}
	return clip

func record_wildlife(kind: String) -> Dictionary:
	var wildlife = simulation.wildlife
	var markers: Array[Dictionary] = wildlife.markers(Rect2(0, 0, 100000, 100000))
	var marker := {}
	for candidate in markers:
		if candidate.type == kind:
			marker = candidate
			break
	if marker.is_empty() or not detail.wildlife_sprites.frames.has(kind):
		return {}
	var beast = wildlife.visible_beast(marker.id)
	var previous_position: Vector2 = beast.previous
	var position: Vector2 = beast.point
	var facing: Vector2 = beast.facing
	var attack_direction: Vector2 = beast.attack_facing
	var attack_start: float = beast.attack_started_at
	var hero_was_visible: bool = detail.hero.visible
	var camera := TOWN_CENTER + Vector2(35, 0)
	var course := [Vector2(-1.5, 1.1), Vector2(1.5, 1.1), Vector2(1.5, -0.8), Vector2(-1.5, -0.8), Vector2(-1.5, 1.1)]
	detail.hero.hide()
	detail.center = camera
	detail.rebuild()
	detail.field_markers.hide()
	detail.wildlife_sprites.set_process(false)
	var selected: Array[Dictionary] = [marker]
	detail.wildlife_sprites.sync_visible(selected, wildlife, detail.scenery_origin)
	var show_pose := func(frame: int) -> void:
		var seconds := frame * SECONDS_PER_FRAME
		beast.facing = Vector2.RIGHT
		beast.previous = camera + Vector2(-1.5, 1.1)
		beast.point = beast.previous
		beast.attack_started_at = -INF
		if seconds >= 1.0 and seconds < 3.0:
			var leg := (seconds - 1.0) * 2.0
			var index := floori(leg)
			var start: Vector2 = course[index]
			var next: Vector2 = course[index + 1]
			beast.facing = start.direction_to(next)
			beast.previous = camera + start.lerp(next, fposmod(leg, 1.0))
			beast.point = beast.previous + beast.facing * 0.25
		elif seconds >= 3.0:
			beast.attack_facing = Vector2.RIGHT
			beast.attack_started_at = 3.0
		detail.wildlife_sprites.refresh(seconds)
	var name := "Волк" if kind == "wolf" else "Медведь"
	var clip := await capture(name, "Дикие звери", "Покой, бег в четырёх направлениях и атака", FPS * 4, show_pose)
	beast.previous = previous_position
	beast.point = position
	beast.facing = facing
	beast.attack_facing = attack_direction
	beast.attack_started_at = attack_start
	selected.clear()
	detail.wildlife_sprites.sync_visible(selected, wildlife, detail.scenery_origin)
	detail.wildlife_sprites.set_process(true)
	detail.field_markers.show()
	detail.hero.visible = hero_was_visible
	return clip

func record_resident_walk() -> Dictionary:
	simulation.abilities = Abilities.new()
	detail.hero.hide()
	detail.center = TOWN_CENTER
	var walkers := {}
	for resident in detail.residents:
		if resident.art in [0, 1] and detail.resident_poses.has(resident) and not walkers.has(resident.art):
			walkers[resident.art] = resident
	if walkers.size() != 2:
		return {}
	for resident in detail.residents:
		if not walkers.values().has(resident):
			detail.resident_sprites[resident].hide()
	detail.residents.assign(walkers.values())
	for art in walkers:
		var resident = walkers[art]
		var start := TOWN_CENTER + Vector2(-1.5, 0.9 if art == 0 else -1.0)
		resident.point = start
		resident.route = PackedVector2Array([start + Vector2(1.38, 0), start + Vector2(1.38, -1.38), start + Vector2(0, -1.38), start])
		resident.visits = {0: [0.0, ""], 1: [0.0, ""], 2: [0.0, ""], 3: [0.0, ""]}
		resident.next_stop = 0
		resident.pause = 0.0
		resident.room = -1
		resident.departure_hour = -1.0
	detail.rebuild()
	var walk_residents := func(_frame: int) -> void:
		for resident in detail.residents:
			resident.advance(SECONDS_PER_FRAME, 12.0, 0.0, 0)
		detail.position_residents()
	return await capture("Походка горожан", "Персонажи", "Горожанин и горожанка", FPS * 5, walk_residents)

func capture(title: String, category: String, caption: String, count: int, step: Callable) -> Dictionary:
	print("Recording ", title, " · ", count, " frames")
	var rows := ceili(float(count) / ATLAS_COLUMNS)
	var atlas := Image.create_empty(FRAME_SIZE.x * ATLAS_COLUMNS, FRAME_SIZE.y * rows, false, Image.FORMAT_RGBA8)
	var center: Vector2 = detail.area.get_global_rect().get_center()
	var crop := Rect2i(Vector2i(center) - Vector2i(Vector2(FRAME_SIZE) * 0.5), FRAME_SIZE)
	for frame in count:
		step.call(frame)
		detail.hero_activity.hide()
		detail.hero_status.hide()
		await RenderingServer.frame_post_draw
		var pixels := root.get_texture().get_image()
		if pixels == null or not Rect2i(Vector2i.ZERO, pixels.get_size()).encloses(crop):
			return {}
		pixels.convert(Image.FORMAT_RGBA8)
		@warning_ignore("integer_division")
		var tile := Vector2i(frame % ATLAS_COLUMNS, frame / ATLAS_COLUMNS) * FRAME_SIZE
		atlas.blit_rect(pixels, crop, tile)
	var encoded := atlas.save_webp_to_buffer(true, 0.81)
	if encoded.is_empty():
		return {}
	return {
		"title": title, "category": category, "caption": caption, "frames": count,
		"image": "data:image/webp;base64," + Marshalls.raw_to_base64(encoded),
	}

func write_html(output: String, html: String) -> Error:
	var result := DirAccess.make_dir_recursive_absolute(output.get_base_dir())
	if result != OK:
		return result
	var temporary := "%s.%d.tmp" % [output, OS.get_process_id()]
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var written := file.store_string(html)
	file.close()
	result = DirAccess.rename_absolute(temporary, output) if written else ERR_FILE_CANT_WRITE
	if result != OK:
		DirAccess.remove_absolute(temporary)
	return result

func fail(message: String) -> void:
	printerr(message)
	quit(1)
