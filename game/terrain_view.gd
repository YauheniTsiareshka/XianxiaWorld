extends Control

signal closed

const Terrain = preload("res://terrain_generator.gd")
const Tiles = preload("res://terrain_tiles.gd")
const RasterArt = preload("res://raster_art.gd")
const CoastalTown = preload("res://region17_town.gd")
const BuildingInterior = preload("res://building_interior.gd")
const TownResident = preload("res://town_resident.gd")
const TownConversation = preload("res://town_conversation.gd")
const TownWall = preload("res://town_wall.gd")
const WorldSimulation = preload("res://world_simulation.gd")
const CharacterPanel = preload("res://character_panel.gd")
const HudDock = preload("res://hud_dock.gd")
const AbilityBar = preload("res://ability_bar.gd")
const AbilityEffects = preload("res://ability_effects.gd")
const Cultivation = preload("res://cultivation_state.gd")
const WindowLayout = preload("res://window_layout.gd")
const ShoreShader = preload("res://shore_transitions.gdshader")
const LAND_TRANSITION_CHANNELS := {
	Terrain.Ground.BEACH: 0,
	Terrain.Ground.PLAINS: 1,
	Terrain.Ground.TROPICS: 2,
}
const ZOOM_LEVELS := [4.0, 6.0, 8.0, 12.0, 16.0, 24.0, 32.0, 40.0]
const TRACKPAD_ZOOM_DELTA := 1.0
const DEFAULT_ZOOM := 2
const TOWN_ZOOM := 4
const HERO_PREVIEW_ZOOM := 6
const HERO_HEIGHT_METERS := 1.8
const WALK_SPEED := 2.3
const FOOT_RADIUS := 0.20
const WALK_FPS := 8.0
const FRAMES_PER_DIRECTION := 4
const CAMERA_MARGIN := 6
const HERO_DIRECTIONS := ["спереди", "справа", "со спины", "слева"]
const BACKGROUND := Color("17242c")
const INK := Color("eef1e6")
const MUTED := Color("adbdbe")
const TALK_RANGE := 2.4
const RESIDENT_POSES := {
	0: "res://art/region17-dockworker-walk.png",
	1: "res://art/region17-townswoman-walk.png",
}

var terrain: Terrain
var simulation := WorldSimulation.new()
var window_layout: WindowLayout
var center := Vector2.ZERO
var zoom_level := DEFAULT_ZOOM
var trackpad_zoom_delta := 0.0
var chunks := {}
var loaded_cells := 0
var area := Control.new()
var ground := TileMapLayer.new()
var shore_transitions := ColorRect.new()
var shore_material := ShaderMaterial.new()
var features := TileMapLayer.new()
var back := Button.new()
var caption := "Участок материка"
var footer_reserved_width := 0.0
var scenery := Node2D.new()
var scenery_origin := Vector2.ZERO
var town: CoastalTown
var town_props: Array[Node2D] = []
var building_sprites: Array[Sprite2D] = []
var building_interiors: Array[BuildingInterior] = []
var residents: Array[TownResident] = []
var resident_sprites := {}
var resident_poses := {}
var meditation_marks := {}
var nearby_resident: TownResident
var conversation := TownConversation.new()
var character_panel := CharacterPanel.new()
var dock := HudDock.new()
var ability_bar := AbilityBar.new()
var hero_activity := Label.new()
var ability_effects := AbilityEffects.new()
var ui_elapsed := 0.0
var hero_meditation_mark: Line2D
var town_signs := Node2D.new()
var cutaway := Sprite2D.new()
var open_building := -1
var hero := Sprite2D.new()
var facing_button := Button.new()
var hero_position := Vector2.ZERO
var frames: Array[AtlasTexture] = []
var facing := 0
var walk_frames: Array[AtlasTexture] = []
var walk_heights := PackedFloat32Array()
var walk_time := 0.0
var walking := false
var painted_tiles := Rect2i()
var painted_scale := 0.0

func _ready() -> void:
	area.clip_contents = true
	area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(area)
	var tile_set := Tiles.create_set()
	for layer in [ground, features]:
		layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		layer.tile_set = tile_set
		area.add_child(layer)
	shore_transitions.name = "ShoreTransitions"
	shore_transitions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shore_transitions.hide()
	shore_material.shader = ShoreShader
	shore_transitions.material = shore_material
	area.add_child(shore_transitions)
	area.move_child(shore_transitions, features.get_index())
	if tile_set.has_source(Tiles.COAST_SOURCE):
		var source := tile_set.get_source(Tiles.COAST_SOURCE) as TileSetAtlasSource
		shore_material.set_shader_parameter("coast_atlas", source.texture)
		shore_material.set_shader_parameter("texture_period", float(Tiles.TEXTURE_PERIOD))
		var rows := {
			"water_row": Terrain.Ground.SHALLOW_WATER, "deep_water_row": Terrain.Ground.DEEP_WATER,
			"wet_sand_row": Terrain.Ground.WET_SAND,
			"dry_sand_row": Terrain.Ground.BEACH, "plains_row": Terrain.Ground.PLAINS,
			"tropics_row": Terrain.Ground.TROPICS,
		}
		for parameter in rows:
			var coord := Tiles.coast_tile(rows[parameter], Vector2i.ZERO)
			shore_material.set_shader_parameter(parameter, float(coord.y) / Tiles.TEXTURE_PERIOD)
	cutaway.name = "BuildingCutaway"
	cutaway.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	cutaway.centered = false
	cutaway.hide()
	area.add_child(cutaway)
	hero.name = "Hero"
	hero.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hero.centered = false
	hero.hide()
	hero_meditation_mark = add_meditation_mark(hero)
	scenery.name = "Scenery"
	scenery.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	scenery.y_sort_enabled = true
	area.add_child(scenery)
	scenery.add_child(hero)
	ability_effects.simulation = simulation
	area.add_child(ability_effects)
	area.add_child(town_signs)
	add_child(conversation)
	conversation.visibility_changed.connect(queue_redraw)
	conversation.visibility_changed.connect(sync_dock)
	conversation.supplies_requested.connect(open_supplies)
	character_panel.simulation = simulation
	character_panel.layout_preferences = window_layout if window_layout != null else WindowLayout.new()
	add_child(character_panel)
	character_panel.windows_changed.connect(sync_dock)
	character_panel.scroll.cast_started.connect(character_panel.close_all)
	dock.hide()
	add_child(dock)
	dock.attributes.pressed.connect(toggle_character_panel.bind(CharacterPanel.Scroll.Page.ATTRIBUTES))
	dock.backpack.pressed.connect(toggle_character_panel.bind(CharacterPanel.Scroll.Page.BACKPACK))
	dock.abilities.pressed.connect(toggle_character_panel.bind(CharacterPanel.Scroll.Page.ABILITIES))
	dock.meditation.pressed.connect(toggle_meditation)
	ability_bar.simulation = simulation
	ability_bar.hide()
	add_child(ability_bar)
	ability_bar.slot_pressed.connect(use_ability_slot)
	hero_activity.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hero_activity.add_theme_color_override("font_outline_color", BACKGROUND)
	hero_activity.add_theme_constant_override("outline_size", 5)
	add_child(hero_activity)
	facing_button.name = "HeroFacing"
	facing_button.hide()
	facing_button.pressed.connect(next_facing)
	add_child(facing_button)
	back.text = "К карте материка"
	back.pressed.connect(func() -> void: closed.emit())
	add_child(back)
	resized.connect(rebuild)

func show_location(world: Dictionary, point: Vector2, title: String, preview_hero := false) -> void:
	if simulation.terrain == null:
		simulation.load_map(world)
	terrain = simulation.terrain
	center = Vector2(terrain.coastal_preview()) if point == Vector2(-1, -1) else point
	scenery_origin = center
	caption = title
	load_town()
	if preview_hero:
		zoom_level = TOWN_ZOOM if town != null else HERO_PREVIEW_ZOOM
		if town != null:
			caption = "Порт Белой Цапли · регион 17"
		frames = RasterArt.hero_frames()
		if not frames.is_empty():
			character_panel.scroll.portrait.texture = frames.front()
		walk_frames = RasterArt.hero_walk_frames()
		if walk_frames.size() == HERO_DIRECTIONS.size() * FRAMES_PER_DIRECTION:
			walk_heights.resize(HERO_DIRECTIONS.size())
			for direction in HERO_DIRECTIONS.size():
				for step in FRAMES_PER_DIRECTION:
					var frame := walk_frames[direction * FRAMES_PER_DIRECTION + step]
					walk_heights[direction] = maxf(walk_heights[direction], frame.get_height())
		hero_position = center
		hero.visible = not frames.is_empty()
		facing_button.visible = hero.visible
		dock.visible = hero.visible
		ability_bar.visible = hero.visible
	chunks.clear()
	painted_tiles = Rect2i()
	rebuild()

func replace_world(world: Dictionary) -> void:
	if simulation.seed != world.seed:
		simulation.load_map(world)
	terrain = simulation.terrain
	if hero.visible:
		simulation.hero_point = hero_position
	load_town()
	chunks.clear()
	painted_tiles = Rect2i()
	rebuild()

func load_town() -> void:
	for prop in town_props:
		scenery.remove_child(prop)
		prop.queue_free()
	town_props.clear()
	for sign in town_signs.get_children():
		town_signs.remove_child(sign)
		sign.queue_free()
	residents.clear()
	resident_sprites.clear()
	resident_poses.clear()
	meditation_marks.clear()
	nearby_resident = null
	conversation.dismiss()
	character_panel.close_all()
	building_sprites.clear()
	building_interiors.clear()
	open_building = -1
	cutaway.hide()
	cutaway.texture = null
	town = simulation.town
	if town == null:
		return
	var building_art := RasterArt.horizontal_frames("res://art/coastal-town.png", 2)
	var city_art := RasterArt.grid_frames(BuildingInterior.CITY_SHEET, 3, 2)
	if building_art.size() != 2 or city_art.size() != 6:
		town = null
		return
	for index in town.buildings.size():
		var building: Dictionary = town.buildings[index]
		var room_type: int = building.interior
		var art := city_art[room_type - 2] if room_type >= 2 else building_art[room_type]
		building_sprites.append(add_town_prop(art, building.foot, building.width, &"town_buildings"))
		building_interiors.append(BuildingInterior.place(building.interior, building.width, building.foot) as BuildingInterior)
		if index >= CoastalTown.TAVERN:
			add_town_sign(building.name, building.foot + Vector2(0, 1.65))
	for wall: Rect2 in CoastalTown.WALLS:
		if wall.size.y > wall.size.x:
			for y in range(int(wall.position.y), int(wall.end.y), 2):
				var section := Rect2(wall.position.x, y, wall.size.x, minf(2.0, wall.end.y - y))
				add_wall(section)
		else:
			add_wall(wall)
	add_wall(Rect2(CoastalTown.GATE - Vector2(3, 0.5), Vector2(6, 1)), true)
	var tree_art := RasterArt.horizontal_frames("res://art/coastal-trees.png", 2)
	if tree_art.size() == 2:
		for tree in town.trees:
			add_town_prop(tree_art[tree.art], tree.foot, tree.width, &"town_trees")
	var people_art := RasterArt.grid_frames("res://art/region17-residents.png", 3, 2)
	if people_art.size() == 6:
		residents.assign(simulation.residents)
		for resident in residents:
			var art := people_art[resident.art]
			var width := HERO_HEIGHT_METERS * art.get_width() / art.get_height()
			var sprite := add_town_prop(art, resident.point, width, &"town_residents")
			sprite.modulate = resident.tint
			resident_sprites[resident] = sprite
			if not resident.route.is_empty() and RESIDENT_POSES.has(resident.art):
				var poses := RasterArt.grid_frames(RESIDENT_POSES[resident.art], TownResident.POSES_PER_ROW, 3)
				if not poses.is_empty():
					resident_poses[resident] = poses
					sprite.scale = Vector2.ONE * (HERO_HEIGHT_METERS / poses[0].get_height())
			if resident.cultivation != null:
				meditation_marks[resident] = add_meditation_mark(sprite)
	position_residents()

func add_wall(bounds: Rect2, opening := false) -> void:
	var section := TownWall.new(bounds, scenery_origin, opening)
	scenery.add_child(section)
	town_props.append(section)

func add_town_sign(label: String, point: Vector2) -> void:
	var sign := Label.new()
	sign.text = label
	sign.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sign.add_theme_color_override("font_color", INK)
	sign.add_theme_color_override("font_outline_color", BACKGROUND)
	sign.add_theme_constant_override("outline_size", 5)
	sign.add_theme_font_size_override("font_size", 13)
	sign.set_meta(&"world_point", point)
	town_signs.add_child(sign)

func add_town_prop(art: AtlasTexture, point: Vector2, width: float, group: StringName) -> Sprite2D:
	var prop := Sprite2D.new()
	prop.texture = art
	prop.centered = false
	prop.offset = -art.get_size() * Vector2(0.5, 1.0)
	prop.scale = Vector2.ONE * (width / art.get_width())
	prop.position = point - scenery_origin
	prop.add_to_group(group)
	scenery.add_child(prop)
	town_props.append(prop)
	return prop

func _physics_process(delta: float) -> void:
	if terrain == null:
		return
	if hero.visible and not conversation.visible and not character_panel.any_open():
		var direction := hero_movement()
		advance_hero(direction, delta)
		if walking and direction.y < 0:
			greet_at_gate()
	position_residents()
	if hero.visible:
		ability_effects.queue_redraw()
	ui_elapsed += delta
	if ui_elapsed >= 0.1:
		ui_elapsed = 0.0
		refresh_character()

func hero_movement() -> Vector2:
	if not hero.visible or conversation.visible or character_panel.any_open():
		return Vector2.ZERO
	return Input.get_vector(&"walk_west", &"walk_east", &"walk_north", &"walk_south")

func refresh_character() -> void:
	character_panel.refresh()
	if ability_bar.visible:
		ability_bar.refresh()
	hero_meditation_mark.visible = hero.visible and simulation.hero_meditating
	hero_activity.text = simulation.hero_notice
	if simulation.hero_meditating:
		var meditation := simulation.meditation_label() + " · M"
		hero_activity.text = meditation if hero_activity.text.is_empty() else hero_activity.text + "\n" + meditation
	elif simulation.abilities.casting >= 0:
		hero_activity.text = "Подготовка: " + Cultivation.ability_definition(simulation.abilities.casting).name
	elif simulation.abilities.guard_remaining > 0.0:
		var guard := "Защита · +%.0f к поглощению · %.1f с" % [simulation.abilities.guard_bonus, simulation.abilities.guard_remaining]
		hero_activity.text = guard if hero_activity.text.is_empty() else hero_activity.text + "\n" + guard
	elif hero_activity.text.is_empty() and simulation.has_training_target() and hero_position.distance_to(simulation.abilities.TARGET_POINT) <= 10.0:
		hero_activity.text = "K — умения · Перетащи приём на панель внизу"
	hero_activity.visible = hero.visible and not hero_activity.text.is_empty() and not character_panel.any_open()
	sync_dock()
	queue_redraw()

func sync_dock() -> void:
	dock.attributes.set_pressed_no_signal(character_panel.is_page_open(CharacterPanel.Scroll.Page.ATTRIBUTES))
	dock.backpack.set_pressed_no_signal(character_panel.is_page_open(CharacterPanel.Scroll.Page.BACKPACK))
	dock.abilities.set_pressed_no_signal(character_panel.is_page_open(CharacterPanel.Scroll.Page.ABILITIES))
	dock.meditation.set_pressed_no_signal(simulation.hero_meditating)
	dock.meditation.disabled = conversation.visible

func toggle_meditation() -> void:
	simulation.toggle_hero_meditation()
	refresh_character()

func use_ability_slot(id: int) -> void:
	if conversation.visible:
		return
	if id < 0:
		if not character_panel.is_page_open(CharacterPanel.Scroll.Page.ABILITIES):
			toggle_character_panel(CharacterPanel.Scroll.Page.ABILITIES)
		return
	if simulation.begin_ability(id):
		character_panel.close_all()
	refresh_character()

func position_residents() -> void:
	var nearest: TownResident
	var distance := TALK_RANGE
	var dimensions := area.size / display_tile()
	var visible_world := Rect2(center - dimensions * 0.5, dimensions).grow(HERO_HEIGHT_METERS)
	for resident in residents:
		var sprite: Sprite2D = resident_sprites[resident]
		sprite.visible = (resident.room < 0 or resident.room == open_building) and visible_world.has_point(resident.point)
		if not sprite.visible:
			continue
		sprite.position = resident.point - scenery_origin
		if resident_poses.has(resident):
			var art: AtlasTexture = resident_poses[resident][resident.pose_index(resident != conversation.resident)]
			if sprite.texture != art:
				sprite.texture = art
				sprite.offset = -art.get_size() * Vector2(0.5, 1.0)
			sprite.flip_h = resident.facing == TownResident.Facing.WEST
		if meditation_marks.has(resident):
			var mark: Line2D = meditation_marks[resident]
			mark.visible = resident.meditating and resident != conversation.resident
			mark.scale = Vector2.ONE / sprite.scale
		if hero.visible and sprite.visible:
			var separation := resident.point.distance_to(hero_position)
			if separation < distance:
				nearest = resident
				distance = separation
	if nearest != nearby_resident:
		nearby_resident = nearest
		queue_redraw()

func add_meditation_mark(sprite: Sprite2D) -> Line2D:
	var mark := Line2D.new()
	for i in 20:
		var angle := TAU * i / 20
		mark.add_point(Vector2(cos(angle) * 0.43, sin(angle) * 0.22))
	mark.closed = true
	mark.width = 0.045
	mark.default_color = Color("99dfcbd9")
	mark.antialiased = true
	mark.show_behind_parent = true
	mark.hide()
	sprite.add_child(mark)
	return mark

func toggle_character_panel(page: int) -> void:
	if character_panel.is_page_open(page):
		character_panel.journal.hide()
	else:
		conversation.dismiss()
		character_panel.open_page(page)
		walking = false
		position_hero()
	refresh_character()

func open_supplies() -> void:
	conversation.dismiss()
	character_panel.supplies.open()
	refresh_character()

func greet_at_gate() -> void:
	if town == null or simulation.hero_greeted or not CoastalTown.GATE_APPROACH.has_point(hero_position):
		return
	var guard: TownResident
	var distance := INF
	for resident in residents:
		if resident.is_gate_guard():
			var separation := resident.point.distance_squared_to(hero_position)
			if separation < distance:
				guard = resident
				distance = separation
	if guard != null:
		talk_to(guard)

func talk_to(resident: TownResident) -> void:
	if conversation.start(resident):
		simulation.stop_hero_meditation("Медитация прервана разговором.")
		simulation.cancel_cast("Применение прервано разговором.")
		simulation.hero_greeted = simulation.hero_greeted or resident.is_gate_guard()
		walking = false
		walk_time = 0.0
		position_hero()

func advance_hero(direction: Vector2, delta: float) -> void:
	if direction == Vector2.ZERO and not walking:
		return
	var previous := hero_position
	if direction != Vector2.ZERO:
		simulation.stop_hero_meditation("Медитация прервана движением.")
		simulation.cancel_cast("Применение прервано движением.")
		if absf(direction.x) > absf(direction.y):
			facing = 1 if direction.x > 0 else 3
		else:
			facing = 0 if direction.y > 0 else 2
		var stride := direction * WALK_SPEED * delta
		for step: Vector2 in [Vector2(stride.x, 0), Vector2(0, stride.y)]:
			var target := hero_position + step
			if step != Vector2.ZERO and has_solid_ground(target):
				hero_position = target
	var traveled := hero_position - previous
	center += traveled
	if traveled != Vector2.ZERO:
		simulation.hero_point = hero_position
	walking = traveled != Vector2.ZERO
	walk_time = fposmod(walk_time + delta, FRAMES_PER_DIRECTION / WALK_FPS) if walking else 0.0
	rebuild()

func has_solid_ground(point: Vector2) -> bool:
	if town != null:
		if town.wall_at(point, FOOT_RADIUS):
			return false
		var index := town.building_at(point, FOOT_RADIUS)
		if index >= 0:
			var interior := building_interiors[index]
			return interior != null and interior.can_walk(point, FOOT_RADIUS)
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var tile := Vector2i((point + corner * FOOT_RADIUS).floor())
		if tile_value(tile) < Terrain.Ground.BEACH * Terrain.VARIANTS:
			return false
	return true

func tile_value(tile: Vector2i) -> int:
	var coordinate := Terrain.chunk_coordinate(tile)
	if not chunks.has(coordinate):
		chunks[coordinate] = terrain.generate_chunk(coordinate)
	var offset := tile - coordinate * Terrain.CHUNK_SIZE
	return chunks[coordinate][offset.y * Terrain.CHUNK_SIZE + offset.x]

func update_cutaway(top_left: Vector2, pixels: float) -> void:
	var next_building := -1
	if hero.visible:
		for index in building_interiors.size():
			var interior := building_interiors[index]
			if interior != null and interior.reveals_at(hero_position):
				next_building = index
				break
	if next_building != open_building:
		if open_building >= 0:
			building_sprites[open_building].show()
		open_building = next_building
		cutaway.visible = open_building >= 0
		if cutaway.visible:
			building_sprites[open_building].hide()
			cutaway.texture = building_interiors[open_building].art
	if cutaway.visible:
		var bounds := building_interiors[open_building].art_rect
		cutaway.position = (bounds.position - top_left) * pixels
		cutaway.scale = bounds.size * pixels / cutaway.texture.get_size()

func next_facing() -> void:
	if frames.is_empty():
		return
	facing = (facing + 1) % frames.size()
	position_hero()

func position_hero() -> void:
	if not hero.visible:
		return
	var height: float
	if walking and not walk_heights.is_empty():
		var step := int(walk_time * WALK_FPS) % FRAMES_PER_DIRECTION
		hero.texture = walk_frames[facing * FRAMES_PER_DIRECTION + step]
		height = walk_heights[facing]
	else:
		hero.texture = frames[facing]
		height = hero.texture.get_height()
	var sprite_size := hero.texture.get_size()
	hero.scale = Vector2.ONE * (HERO_HEIGHT_METERS / height)
	hero_meditation_mark.scale = Vector2.ONE / hero.scale
	hero.offset = -sprite_size * Vector2(0.5, 1.0)
	hero.position = hero_position - scenery_origin
	var facing_text: String = "Герой · " + HERO_DIRECTIONS[facing]
	if facing_button.text != facing_text:
		facing_button.text = facing_text
		facing_button.size = facing_button.get_minimum_size()
	facing_button.position = Vector2(back.position.x - facing_button.size.x - 12, 30)

func _gui_input(event: InputEvent) -> void:
	if terrain == null or not (event is InputEventMouseButton or event is InputEventPanGesture):
		return
	var viewport_rect := area.get_rect()
	if not viewport_rect.has_point(event.position):
		trackpad_zoom_delta = 0.0
		return
	var step := 0
	if event is InputEventPanGesture:
		var vertical: float = event.delta.y
		if absf(vertical) <= absf(event.delta.x):
			return
		if trackpad_zoom_delta * vertical < 0.0:
			trackpad_zoom_delta = 0.0
		trackpad_zoom_delta += vertical
		var notches := int(trackpad_zoom_delta / TRACKPAD_ZOOM_DELTA)
		trackpad_zoom_delta -= notches * TRACKPAD_ZOOM_DELTA
		step = -notches
	elif event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP: step = 1
			MOUSE_BUTTON_WHEEL_DOWN: step = -1
			_: return
		trackpad_zoom_delta = 0.0
	else:
		return
	accept_event()
	var next_level := clampi(zoom_level + step, 0, ZOOM_LEVELS.size() - 1)
	if next_level == zoom_level:
		return
	var offset: Vector2 = event.position - viewport_rect.get_center()
	center += offset / display_tile() - offset / float(ZOOM_LEVELS[next_level])
	zoom_level = next_level
	rebuild()

func _unhandled_key_input(event: InputEvent) -> void:
	if terrain == null or not event is InputEventKey or not event.pressed:
		return
	var key: Key = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if conversation.visible:
		if not event.echo:
			conversation.handle_key(key)
		accept_event()
		return
	if character_panel.any_open() and key == KEY_ESCAPE and not event.echo:
		character_panel.close_top()
		refresh_character()
		accept_event()
		return
	if event.keycode == KEY_ESCAPE and not event.echo:
		closed.emit()
		accept_event()
		return
	if hero.visible:
		if not event.echo and key in [KEY_M, KEY_C, KEY_B, KEY_K]:
			match key:
				KEY_M: toggle_meditation()
				KEY_C: toggle_character_panel(CharacterPanel.Scroll.Page.ATTRIBUTES)
				KEY_B: toggle_character_panel(CharacterPanel.Scroll.Page.BACKPACK)
				KEY_K: toggle_character_panel(CharacterPanel.Scroll.Page.ABILITIES)
			accept_event()
			return
		if not event.echo and not event.is_command_or_control_pressed() and not event.alt_pressed and not event.shift_pressed:
			if ability_bar.activate_key(key):
				accept_event()
				return
		if character_panel.any_open():
			return
		if key == KEY_E and not event.echo and nearby_resident != null:
			talk_to(nearby_resident)
			accept_event()
		return
	var direction := Vector2i.ZERO
	match event.keycode:
		KEY_UP: direction = Vector2i.UP
		KEY_DOWN: direction = Vector2i.DOWN
		KEY_LEFT: direction = Vector2i.LEFT
		KEY_RIGHT: direction = Vector2i.RIGHT
		_: return
	pan(direction * roundi(192.0 / display_tile()))
	accept_event()

func pan(offset: Vector2i) -> void:
	center = (center + Vector2(offset)).clamp(Vector2.ZERO, Vector2(99999, 99999))
	rebuild()

func display_tile() -> float:
	return ZOOM_LEVELS[zoom_level]

func rebuild() -> void:
	if not is_node_ready() or terrain == null:
		return
	area.position = Vector2(30, 96)
	area.size = size - Vector2(60, 134)
	back.position = Vector2(size.x - 30 - back.get_minimum_size().x, 30)
	if area.size.x <= 0 or area.size.y <= 0:
		return
	dock.fit(area.get_rect())
	ability_bar.fit(area.get_rect(), dock.position.x)
	hero_activity.position = area.position + Vector2(12, 10)
	var window_insets := Vector2(20, maxf(dock.size.y, ability_bar.size.y) + 30)
	character_panel.fit(Rect2(area.position + Vector2(10, 10), (area.size - window_insets).max(Vector2.ZERO)))
	var pixels := display_tile()
	var top_left := center - area.size / (2.0 * pixels)
	scenery.position = (scenery_origin - top_left) * pixels
	scenery.scale = Vector2.ONE * pixels
	ability_effects.position = scenery.position
	ability_effects.scale = scenery.scale
	ability_effects.origin = scenery_origin
	ability_effects.visible = hero.visible
	ability_effects.show_target = town != null and simulation.has_training_target()
	update_cutaway(top_left, pixels)
	position_hero()
	position_residents()
	conversation.fit(area.get_rect())
	town_signs.visible = pixels >= 12.0
	for sign: Label in town_signs.get_children():
		var point: Vector2 = sign.get_meta(&"world_point")
		sign.position = (point - top_left) * pixels - Vector2(sign.size.x * 0.5, sign.size.y * 0.5)
	var origin := Vector2i(top_left.floor())
	var end := Vector2i((top_left + area.size / pixels).ceil())
	var visible := Rect2i(origin, end - origin)
	if painted_scale != pixels or not painted_tiles.encloses(visible) or (not hero.visible and painted_tiles != visible):
		paint_terrain(visible.grow(CAMERA_MARGIN) if hero.visible else visible)
		painted_scale = pixels
	for layer in [ground, features]:
		layer.scale = Vector2.ONE * (pixels / Tiles.TILE_PIXELS)
		layer.position = (Vector2(painted_tiles.position) - top_left) * pixels
	if shore_transitions.visible:
		shore_transitions.size = area.size
		shore_material.set_shader_parameter("view_origin", top_left - Vector2(painted_tiles.position - Vector2i.ONE))
		shore_material.set_shader_parameter("view_size", area.size / pixels)
	loaded_cells = visible.get_area()
	queue_redraw()

func paint_terrain(bounds: Rect2i) -> void:
	painted_tiles = bounds
	var padded := bounds.grow(1)
	var first := Terrain.chunk_coordinate(padded.position)
	var last := Terrain.chunk_coordinate(padded.end - Vector2i.ONE)
	var visible := {}
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var coordinate := Vector2i(x, y)
			visible[coordinate] = chunks[coordinate] if chunks.has(coordinate) else terrain.generate_chunk(coordinate)
	chunks = visible
	ground.clear()
	features.clear()
	var has_coast_art := ground.tile_set.has_source(Tiles.COAST_SOURCE)
	var samples := PackedByteArray()
	samples.resize(padded.get_area() * 3)
	var land_samples := PackedByteArray()
	land_samples.resize(padded.get_area() * 3)
	var land_types := {}
	var has_wet_sand := false
	var has_other_ground := false
	var has_deep_water := false
	var has_shallow_water := false
	var town_visible := town != null and padded.intersects(CoastalTown.BOUNDS)
	for y in padded.size.y:
		for x in padded.size.x:
			var tile := padded.position + Vector2i(x, y)
			var value := tile_value(tile)
			@warning_ignore("integer_division")
			var material := value / Terrain.VARIANTS
			var street := false
			if town_visible and material >= Terrain.Ground.BEACH and CoastalTown.BOUNDS.has_point(tile):
				var midpoint := Vector2(tile) + Vector2(0.5, 0.5)
				street = town.is_street(midpoint) or town.blocks(midpoint, 0.6)
				if street:
					material = Terrain.Ground.BEACH
			var sample := y * padded.size.x + x
			var land := material >= Terrain.Ground.BEACH
			var wet := material == Terrain.Ground.WET_SAND
			var shallow := material == Terrain.Ground.SHALLOW_WATER
			samples[sample * 3] = 255 if land else 0
			samples[sample * 3 + 1] = 255 if land and not wet else 0
			samples[sample * 3 + 2] = 255 if shallow else 0
			has_wet_sand = has_wet_sand or wet
			has_other_ground = has_other_ground or not wet
			has_shallow_water = has_shallow_water or shallow
			has_deep_water = has_deep_water or material == Terrain.Ground.DEEP_WATER
			var channel: int = LAND_TRANSITION_CHANNELS.get(material, -1)
			if channel >= 0:
				land_samples[sample * 3 + channel] = 255
				land_types[material] = true
			if not bounds.has_point(tile):
				continue
			var local := tile - bounds.position
			if has_coast_art and Tiles.COAST_SWATCHES.has(material):
				ground.set_cell(local, Tiles.COAST_SOURCE, Tiles.coast_tile(material, tile))
			else:
				ground.set_cell(local, 0, Vector2i(value % Terrain.VARIANTS, material))
			var feature := -1 if street else terrain.feature_at(tile, material)
			if feature >= 0:
				features.set_cell(local, 1, Vector2i(feature, 0))
	var has_shore := has_wet_sand and has_other_ground
	var has_outer_shoal := has_deep_water and has_shallow_water
	shore_transitions.visible = has_coast_art and (has_shore or has_outer_shoal or land_types.size() >= 2)
	if shore_transitions.visible:
		var coverage := Image.create_from_data(padded.size.x, padded.size.y, false, Image.FORMAT_RGB8, samples)
		var ground_coverage := Image.create_from_data(padded.size.x, padded.size.y, false, Image.FORMAT_RGB8, land_samples)
		shore_material.set_shader_parameter("shore_samples", ImageTexture.create_from_image(coverage))
		shore_material.set_shader_parameter("land_samples", ImageTexture.create_from_image(ground_coverage))
		shore_material.set_shader_parameter("sample_origin", Vector2(padded.position))

func _draw() -> void:
	var font := ThemeDB.fallback_font
	draw_rect(Rect2(Vector2.ZERO, size), BACKGROUND)
	var heading := caption
	if hero.visible and town != null and CoastalTown.CITY.has_point(hero_position):
		heading = "Порт Белой Цапли · городская зона"
	draw_string(font, Vector2(30, 45), heading, HORIZONTAL_ALIGNMENT_LEFT, -1, 29, INK)
	var pixels := display_tile()
	var zoom_percent: float = pixels / ZOOM_LEVELS[DEFAULT_ZOOM] * 100.0
	var location := "%.3f / %.3f км    ·    1 тайл = 1 м    ·    %.0f%%" % [center.x / 1000.0, center.y / 1000.0, zoom_percent]
	location += "    ·    " + simulation.clock_text()
	if hero.visible and town != null and not CoastalTown.CITY.has_point(hero_position):
		location += "    ·    Ворота к северу" if hero_position.y > CoastalTown.GATE.y else ""
	draw_string(font, Vector2(31, 72), location, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, MUTED)
	var meters := 20
	if pixels <= 4.0:
		meters = 40
	elif pixels >= 24.0:
		meters = 5
	elif pixels >= 12.0:
		meters = 10
	var bar := Vector2(30, size.y - 20)
	var length := meters * pixels
	draw_line(bar, bar + Vector2(length, 0), INK, 2)
	draw_string(font, bar + Vector2(length + 10, 4), "%d м" % meters, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, MUTED)
	var hint := "Прокрутка — масштаб   ·   Стрелки — перемещение"
	if hero.visible:
		hint = "WASD / стрелки — ходьба   ·   Прокрутка — масштаб"
		if nearby_resident != null:
			hint = "E — поговорить: " + nearby_resident.person_name + "   ·   " + hint
	if conversation.visible:
		hint = "Esc — закончить разговор"
	draw_footer(font, hint)

func draw_footer(font: Font, hint: String) -> void:
	var hint_width := font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	draw_string(font, Vector2(size.x - 30 - footer_reserved_width - hint_width, size.y - 16), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, MUTED)
