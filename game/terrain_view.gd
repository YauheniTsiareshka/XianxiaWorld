extends Control

signal closed

const Terrain = preload("res://terrain_generator.gd")
const Tiles = preload("res://terrain_tiles.gd")
const RasterArt = preload("res://raster_art.gd")
const CoastalTown = preload("res://region17_town.gd")
const RegionOverlay = preload("res://region17_overlay.gd")
const WildlifeSprites = preload("res://wildlife_sprites.gd")
const Wildlife = preload("res://region_wildlife.gd")
const BuildingInterior = preload("res://building_interior.gd")
const TownResident = preload("res://town_resident.gd")
const TownConversation = preload("res://town_conversation.gd")
const TownWall = preload("res://town_wall.gd")
const WorldSimulation = preload("res://world_simulation.gd")
const CharacterPanel = preload("res://character_panel.gd")
const HudDock = preload("res://hud_dock.gd")
const HeroStatus = preload("res://hero_status.gd")
const TargetInspection = preload("res://target_inspection.gd")
const AbilityBar = preload("res://ability_bar.gd")
const AbilityEffects = preload("res://ability_effects.gd")
const HeroAbilities = preload("res://hero_abilities.gd")
const Cultivation = preload("res://cultivation_state.gd")
const MeditationAura = preload("res://meditation_aura.gd")
const WindowLayout = preload("res://window_layout.gd")
const ShoreShader = preload("res://shore_transitions.gdshader")
const LightProp = preload("res://light_prop.gd")
const CampfireFlame = preload("res://campfire_flame.gdshader")
const LAND_TRANSITION_CHANNELS := {
	Terrain.Ground.BEACH: 0,
	Terrain.Ground.PLAINS: 1,
	Terrain.Ground.TROPICS: 2,
}
const GAME_TILE_PIXELS := 40.0
const HERO_HEIGHT_METERS := 1.8
const LOTUS_HEIGHT_METERS := 1.12
const LOTUS_SHEET := "res://art/lotus-meditation.png"
const LOTUS_SLOTS := {3: 1, 4: 2}
const COMMON_LOTUS_SLOTS := {0: 0, 1: 1, 2: 2, 5: 3}
const WALK_SPEED := 2.3
const WALK_FPS := 8.0
const FRAMES_PER_DIRECTION := 4
const CAMERA_MARGIN := 6
const HERO_DIRECTIONS := ["спереди", "справа", "со спины", "слева"]
const BACKGROUND := Color("17242c")
const INK := Color("eef1e6")
const MUTED := Color("adbdbe")
const NIGHT_LIGHT := Color("8598c5")
const LANTERN_RADIUS := 6.0
const CAMPFIRE_RADIUS := 4.5
const DAYLIGHT := [
	[0.0, NIGHT_LIGHT],
	[5.0, NIGHT_LIGHT],
	[6.0, Color("f6caaa")],
	[7.0, Color.WHITE],
	[18.0, Color.WHITE],
	[19.25, Color("e9ab89")],
	[21.0, NIGHT_LIGHT],
	[24.0, NIGHT_LIGHT],
]
const TALK_RANGE := 2.4
const RESIDENT_POSES := {
	0: "res://art/region17-dockworker-walk.png",
	1: "res://art/region17-townswoman-walk.png",
	2: "res://art/region17-guard-walk.png",
	3: "res://art/region17-lord-walk.png",
	4: "res://art/region17-adept-walk.png",
	5: "res://art/region17-innkeeper-walk.png",
}

var terrain: Terrain
var simulation := WorldSimulation.new()
var window_layout: WindowLayout
var center := Vector2.ZERO
var tile_pixels := GAME_TILE_PIXELS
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
var street_lanterns: Array[LightProp] = []
var campfires: Dictionary[Vector2, LightProp] = {}
var campfire_art: AtlasTexture
var campfire_material := ShaderMaterial.new()
var building_sprites: Array[Node2D] = []
var terrain_landmarks := Node2D.new()
var field_markers := RegionOverlay.FieldMarkers.new()
var wildlife_sprites := WildlifeSprites.new()
var survey_map := RegionOverlay.SurveyMap.new()
var map_button := Button.new()
var tree_art: Array[AtlasTexture] = []
var tree_chunks := {}
var visible_tree_chunks := {}
var tree_window := Rect2i()
var building_interiors: Array[BuildingInterior]:
	get: return simulation.building_interiors
var residents: Array[TownResident] = []
var visible_residents: Array[TownResident] = []
var resident_sprites := {}
var resident_poses := {}
var town_walks := {}
var resident_art: Array[AtlasTexture] = []
var lotus_poses: Array[AtlasTexture] = []
var common_lotus_poses: Array[AtlasTexture] = []
var meditation_marks := {}
var nearby_resident: TownResident
var conversation := TownConversation.new()
var character_panel := CharacterPanel.new()
var dock := HudDock.new()
var hero_status: HeroStatus
var target_inspection := TargetInspection.new()
var ability_bar := AbilityBar.new()
var hero_activity := Label.new()
var ability_effects := AbilityEffects.new()
var aiming_ability := -1
var pointer := Vector2.INF
var ui_elapsed := 0.0
var hero_meditation_mark: MeditationAura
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
var playback_speed := 1
var painted_tiles := Rect2i()
var painted_scale := 0.0

func _ready() -> void:
	lotus_poses = RasterArt.horizontal_frames(LOTUS_SHEET, 3)
	common_lotus_poses = RasterArt.horizontal_frames("res://art/region17-common-lotus.png", 4)
	for art: int in RESIDENT_POSES:
		var poses := RasterArt.grid_frames(RESIDENT_POSES[art], TownResident.POSES_PER_ROW, 3)
		if poses.size() == TownResident.POSES_PER_ROW * 3:
			town_walks[art] = poses
	area.clip_contents = true
	area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(area)
	var tile_set := Tiles.create_set()
	load_campfire_art()
	for layer in [ground, features]:
		layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		layer.light_mask = LightProp.WORLD_LIGHT_MASK
		layer.tile_set = tile_set
		area.add_child(layer)
	shore_transitions.name = "ShoreTransitions"
	shore_transitions.light_mask = LightProp.WORLD_LIGHT_MASK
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
	cutaway.light_mask = LightProp.WORLD_LIGHT_MASK
	cutaway.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	cutaway.centered = false
	cutaway.hide()
	terrain_landmarks.name = "TerrainLandmarks"
	area.add_child(terrain_landmarks)
	area.add_child(cutaway)
	hero.name = "Hero"
	hero.light_mask = LightProp.WORLD_LIGHT_MASK
	hero.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hero.centered = false
	hero.hide()
	hero_meditation_mark = add_meditation_mark(hero)
	scenery.name = "Scenery"
	scenery.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	scenery.y_sort_enabled = true
	area.add_child(scenery)
	scenery.add_child(hero)
	scenery.add_child(wildlife_sprites)
	field_markers.name = "RegionMarkers"
	field_markers.light_mask = LightProp.WORLD_LIGHT_MASK
	field_markers.wildlife_sprites = wildlife_sprites
	area.add_child(field_markers)
	ability_effects.simulation = simulation
	ability_effects.visible_residents = visible_residents
	area.add_child(ability_effects)
	area.add_child(town_signs)
	var layout := window_layout if window_layout != null else WindowLayout.new()
	hero_status = HeroStatus.new(layout)
	add_child(hero_status)
	add_child(conversation)
	conversation.visibility_changed.connect(queue_redraw)
	conversation.visibility_changed.connect(sync_dock)
	conversation.supplies_requested.connect(open_supplies)
	conversation.hunt_trade_requested.connect(open_hunt_trade)
	character_panel.simulation = simulation
	character_panel.layout_preferences = layout
	add_child(character_panel)
	character_panel.windows_changed.connect(sync_dock)
	character_panel.scroll.cast_started.connect(character_panel.close_all)
	character_panel.scroll.aim_requested.connect(request_ability_aim)
	dock.hide()
	add_child(dock)
	dock.attributes.pressed.connect(toggle_character_panel.bind(CharacterPanel.Scroll.Page.ATTRIBUTES))
	dock.backpack.pressed.connect(toggle_character_panel.bind(CharacterPanel.Scroll.Page.BACKPACK))
	dock.abilities.pressed.connect(toggle_character_panel.bind(CharacterPanel.Scroll.Page.ABILITIES))
	dock.meditation.pressed.connect(toggle_meditation)
	dock.world_log.pressed.connect(toggle_world_log)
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
	map_button.name = "SurveyMapButton"
	map_button.text = "Карта · Tab"
	map_button.focus_mode = Control.FOCUS_NONE
	map_button.pressed.connect(toggle_survey_map)
	map_button.hide()
	add_child(map_button)
	survey_map.name = "SurveyMap"
	survey_map.hide()
	add_child(survey_map)
	survey_map.visibility_changed.connect(refresh_character)
	add_child(target_inspection)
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
		if town != null:
			caption = "Побережье Белого Журавля"
		frames = RasterArt.hero_frames()
		if not frames.is_empty():
			character_panel.scroll.portrait.texture = frames.front()
			hero_status.set_portrait(frames.front())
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
		hero_status.visible = hero.visible
		hero_status.refresh(simulation.hero)
		hero_status.fit_to_workspace()
	map_button.visible = hero.visible and town != null
	chunks.clear()
	painted_tiles = Rect2i()
	rebuild()

func replace_world(world: Dictionary, restored_position := Vector2.INF) -> void:
	if simulation.seed != world.seed:
		simulation.load_map(world)
	terrain = simulation.terrain
	if hero.visible:
		if restored_position.is_finite():
			hero_position = restored_position
			center = restored_position
			scenery_origin = restored_position
		simulation.hero_point = hero_position
	load_town()
	map_button.visible = hero.visible and town != null
	if not map_button.visible:
		survey_map.hide()
	chunks.clear()
	painted_tiles = Rect2i()
	rebuild()

func load_town() -> void:
	aiming_ability = -1
	wildlife_sprites.sync_visible([], simulation.wildlife, scenery_origin)
	for prop in town_props:
		prop.get_parent().remove_child(prop)
		prop.queue_free()
	town_props.clear()
	street_lanterns.clear()
	sync_campfires([])
	for coordinate: Vector2i in visible_tree_chunks.keys():
		remove_tree_chunk(coordinate)
	tree_chunks.clear()
	tree_window = Rect2i()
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
	open_building = -1
	cutaway.hide()
	cutaway.texture = null
	town = simulation.town
	if town == null:
		return
	var building_art := RasterArt.horizontal_frames("res://art/coastal-town.png", 2)
	var city_art := RasterArt.grid_frames(BuildingInterior.CITY_SHEET, 3, 2)
	var crane_art := RasterArt.horizontal_frames("res://art/crane-statue.png", 1)
	var portal_art := RasterArt.single_frame("res://art/travel-gate.png")
	var arena_art := [RasterArt.single_frame("res://art/duel-arena-white.png"), RasterArt.single_frame("res://art/duel-arena.png")]
	var lantern_art := RasterArt.single_frame("res://art/street-lantern.png")
	if building_art.size() != 2 or city_art.size() != 6:
		town = null
		return
	for index in town.buildings.size():
		var building: Dictionary = town.buildings[index]
		var room_type: int = building.interior
		if building.has("pagoda_art"):
			var art := RasterArt.horizontal_frames(building.pagoda_art, 1)
			if art.is_empty():
				var fallback := add_landmark(&"pagoda", building.foot, Vector2(building.width, 0), CoastalTown.CITY_COLORS[1], scenery)
				fallback.add_to_group(&"town_buildings")
				building_sprites.append(fallback)
			else:
				var pagoda := add_town_prop(art[0], building.foot, building.width, &"town_buildings")
				building_sprites.append(pagoda)
		else:
			var art := city_art[room_type - 2] if room_type >= 2 else building_art[room_type]
			var sprite := add_town_prop(art, building.foot, building.width, &"town_buildings")
			if index >= CoastalTown.BLACK_TAVERN:
				sprite.modulate = Color("c9b9a2")
			building_sprites.append(sprite)
		if index >= CoastalTown.TAVERN:
			add_town_sign(building.name, building.foot + Vector2(0, 1.65))
	for wall in town.walls:
		var count := maxi(1, ceili(wall[0].distance_to(wall[1]) / 2.6))
		for index in count:
			var from := wall[0].lerp(wall[1], float(index) / count)
			var to := wall[0].lerp(wall[1], float(index + 1) / count)
			add_wall(from, to)
	for city in town.gates.size():
		var accent: Color = CoastalTown.CITY_COLORS[city]
		if lantern_art != null:
			for point: Vector2 in CoastalTown.STREET_LANTERNS[city]:
				var lantern := LightProp.new(lantern_art, 2.55, Vector2(0.15, -1.6), LANTERN_RADIUS, Color("ffd2a0"))
				lantern.position = point - scenery_origin
				lantern.add_to_group(&"street_lanterns")
				scenery.add_child(lantern)
				town_props.append(lantern)
				street_lanterns.append(lantern)
		var half_gate := Vector2(CoastalTown.GATE_WIDTH * 0.5, 0)
		for gate in town.gates[city]:
			add_wall(gate - half_gate, gate + half_gate, true)
		var plaza := add_landmark(&"crane_plaza", town.statues[city], Vector2.ZERO, accent, terrain_landmarks)
		for seat in CoastalTown.CULTIVATION_SEATS:
			plaza.seats.append(town.cultivation_seat(city, seat) - town.statues[city])
		if not crane_art.is_empty():
			var statue := add_town_prop(crane_art[0], town.statues[city] + Vector2(0, 0.58), 3.25, &"crane_statues")
			statue.modulate = Color.WHITE if city == 0 else Color("969586")
		if portal_art == null:
			add_landmark(&"portal", town.portals[city], Vector2.ZERO, accent, terrain_landmarks)
		else:
			add_town_prop(portal_art, town.portals[city] + Vector2(0, 1.15), 6.4, &"travel_gates")
		add_town_sign("Городской портал", town.portals[city] + Vector2(0, 2.4))
		add_town_sign("Площадь журавля", town.statues[city] + Vector2(0, CoastalTown.STATUE_RADIUS + 0.75))
		var arena := add_landmark(&"arena", town.arenas[city].get_center(), town.arenas[city].size, accent, terrain_landmarks)
		arena.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		arena.art = arena_art[city]
		add_town_sign("Арена для дуэлей", Vector2(town.arenas[city].get_center().x, town.arenas[city].end.y + 0.9))
	add_landmark(&"boat", town.boat, Vector2.ZERO, CoastalTown.CITY_COLORS[0], scenery)
	add_landmark(&"dock", Vector2(24672, 85665.9), Vector2.ZERO, CoastalTown.CITY_COLORS[0], terrain_landmarks)
	for formation in town.ridges:
		var ridge := RegionOverlay.Ridge.new(formation, scenery_origin)
		ridge.light_mask = LightProp.WORLD_LIGHT_MASK
		ridge.add_to_group(&"mountain_ridges")
		terrain_landmarks.add_child(ridge)
		town_props.append(ridge)
		add_town_sign(formation.name, formation.crest[-1] + Vector2(0, 1.4))
	tree_art = RasterArt.horizontal_frames("res://art/coastal-trees.png", 2)
	for tree in town.trees:
		var coordinate := Terrain.chunk_coordinate(Vector2i(tree.foot))
		if not tree_chunks.has(coordinate):
			tree_chunks[coordinate] = []
		tree_chunks[coordinate].append(tree)
	resident_art = RasterArt.grid_frames("res://art/region17-residents.png", 3, 2)
	sync_residents()
	position_residents()

func sync_residents() -> void:
	if town == null or resident_art.is_empty():
		return
	var current: Array[TownResident] = []
	for resident in simulation.residents:
		if resident.alive:
			current.append(resident)
	for resident in residents:
		if not resident.alive or resident not in current:
			var sprite: Sprite2D = resident_sprites[resident]
			town_props.erase(sprite)
			scenery.remove_child(sprite)
			sprite.queue_free()
			resident_sprites.erase(resident)
			resident_poses.erase(resident)
			meditation_marks.erase(resident)
			if conversation.resident == resident:
				conversation.dismiss()
	residents = current
	for resident in residents:
		if not resident_sprites.has(resident):
			var art := resident_art[resident.appearance]
			var width := HERO_HEIGHT_METERS * art.get_width() / art.get_height()
			var sprite := add_town_prop(art, resident.point, width, &"town_residents")
			resident_sprites[resident] = sprite
		if town_walks.has(resident.appearance):
			resident_poses[resident] = town_walks[resident.appearance]

func add_landmark(type: StringName, point: Vector2, dimensions: Vector2, color: Color, layer: Node2D) -> RegionOverlay.Landmark:
	var landmark := RegionOverlay.Landmark.new(type, point - scenery_origin, dimensions, color)
	landmark.light_mask = LightProp.WORLD_LIGHT_MASK
	layer.add_child(landmark)
	town_props.append(landmark)
	return landmark

func update_trees(visible: Rect2i) -> void:
	if town == null or tree_art.size() != 2:
		return
	var first := Terrain.chunk_coordinate(visible.position)
	var last := Terrain.chunk_coordinate(visible.end - Vector2i.ONE)
	var current := Rect2i(first, last - first + Vector2i.ONE)
	if tree_window == current:
		return
	tree_window = current
	for coordinate: Vector2i in visible_tree_chunks.keys():
		if not current.has_point(coordinate):
			remove_tree_chunk(coordinate)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var coordinate := Vector2i(x, y)
			if visible_tree_chunks.has(coordinate) or not tree_chunks.has(coordinate):
				continue
			var sprites: Array[Sprite2D] = []
			for tree: Dictionary in tree_chunks[coordinate]:
				sprites.append(add_town_prop(tree_art[tree.art], tree.foot, tree.width, &"town_trees", false))
			visible_tree_chunks[coordinate] = sprites

func remove_tree_chunk(coordinate: Vector2i) -> void:
	for sprite: Sprite2D in visible_tree_chunks[coordinate]:
		scenery.remove_child(sprite)
		sprite.queue_free()
	visible_tree_chunks.erase(coordinate)

func add_wall(from: Vector2, to: Vector2, opening := false) -> void:
	var section := TownWall.new(from, to, scenery_origin, opening)
	section.light_mask = LightProp.WORLD_LIGHT_MASK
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

func add_town_prop(art: AtlasTexture, point: Vector2, width: float, group: StringName, persistent := true) -> Sprite2D:
	var prop := Sprite2D.new()
	prop.light_mask = LightProp.WORLD_LIGHT_MASK
	prop.texture = art
	prop.centered = false
	prop.offset = -art.get_size() * Vector2(0.5, 1.0)
	prop.scale = Vector2.ONE * (width / art.get_width())
	prop.position = point - scenery_origin
	prop.add_to_group(group)
	scenery.add_child(prop)
	if persistent:
		town_props.append(prop)
	return prop

func _physics_process(delta: float) -> void:
	if terrain == null:
		return
	if conversation.resident != null and conversation.resident.guard_defending:
		conversation.dismiss()
	var direction := hero_movement()
	advance_hero(direction, delta * playback_speed)
	if walking and direction.y < 0:
		greet_at_gate()
	position_residents()
	if hero.visible:
		position_hero()
		var cursor := cursor_position()
		ability_effects.aim_ability = aiming_ability
		ability_effects.aim_direction = aim_direction(cursor, aiming_ability) if aiming_ability >= 0 and is_world_cursor(cursor) else Vector2.ZERO
		ability_effects.queue_redraw()
	ui_elapsed += delta
	if ui_elapsed >= 0.1:
		ui_elapsed = 0.0
		sync_residents()
		if hero.visible:
			update_field_markers()
		refresh_character()
	if hero.visible:
		update_target_inspection()
	update_daylight()

func load_campfire_art() -> void:
	campfire_art = RasterArt.single_frame("res://art/bandit-campfire.png")
	if campfire_art == null:
		return
	var atlas_size := campfire_art.atlas.get_size()
	var origin := campfire_art.region.position / atlas_size
	var dimensions := campfire_art.region.size / atlas_size
	campfire_material.shader = CampfireFlame
	campfire_material.set_shader_parameter("sprite_region", Vector4(origin.x, origin.y, dimensions.x, dimensions.y))

func update_daylight() -> void:
	var day_length := WorldSimulation.SECONDS_PER_DAY
	var hour := fposmod(simulation.elapsed, day_length) * 24.0 / day_length
	for index in range(1, DAYLIGHT.size()):
		var next: Array = DAYLIGHT[index]
		if hour < next[0]:
			var previous: Array = DAYLIGHT[index - 1]
			var color: Color = previous[1]
			area.modulate = color.lerp(next[1], smoothstep(previous[0], next[0], hour))
			break
	var lamplight := smoothstep(18.0, 20.0, hour) if hour >= 18.0 else 1.0 - smoothstep(5.0, 7.0, hour)
	for lantern in street_lanterns:
		lantern.set_light_energy(0.82 * lamplight)
	if not campfires.is_empty():
		var phase := fposmod(simulation.elapsed * 10.0, TAU)
		campfire_material.set_shader_parameter("flame_phase", phase)
		var flicker := 1.0 + 0.10 * sin(phase) + 0.04 * sin(2.0 * phase)
		for fire in campfires.values():
			fire.set_light_energy(lerpf(0.16, 0.90, lamplight) * flicker)

func hero_movement() -> Vector2:
	if not hero.visible or simulation.hero.hp <= 0.0 or conversation.visible or character_panel.supplies.visible or survey_map.visible:
		return Vector2.ZERO
	return Input.get_vector(&"walk_west", &"walk_east", &"walk_north", &"walk_south")

func refresh_character() -> void:
	hero_status.refresh(simulation.hero)
	character_panel.refresh()
	if ability_bar.visible:
		ability_bar.refresh()
	if hero.visible and hero_meditation_mark.visible != simulation.hero_meditating:
		position_hero()
	hero_activity.text = simulation.hero_notice
	if aiming_ability >= 0:
		var guide := "щелчок по карте — выпустить"
		if aiming_ability != HeroAbilities.QI_WAVE:
			guide = "щелчок — телепорт от курсора" if Cultivation.aims_away_from_cursor(aiming_ability) else "щелчок — телепорт к курсору"
		hero_activity.text = Cultivation.ability_definition(aiming_ability).name + " · " + guide + " · Esc — отменить"
	elif simulation.hero.breaking_through():
		hero_activity.text = "Ци собирается для прорыва"
	elif simulation.hero_meditating:
		var meditation := simulation.meditation_label() + " · M"
		if simulation.meditation_ability < 0:
			meditation += " · Скорость познания " + simulation.knowledge_rate_text()
		hero_activity.text = meditation if hero_activity.text.is_empty() else hero_activity.text + "\n" + meditation
	elif simulation.abilities.casting >= 0:
		hero_activity.text = "Подготовка: " + Cultivation.ability_definition(simulation.abilities.casting).name
	elif simulation.abilities.guard_remaining > 0.0:
		var guard := "Защита · +%.0f к поглощению · %.1f с" % [simulation.abilities.guard_bonus, simulation.abilities.guard_remaining]
		hero_activity.text = guard if hero_activity.text.is_empty() else hero_activity.text + "\n" + guard
	elif hero_activity.text.is_empty() and simulation.hero.active_manual < 0:
		hero_activity.text = "B — открыть рюкзак и изучить мануал"
	elif hero_activity.text.is_empty() and simulation.has_training_target() and hero_position.distance_to(simulation.abilities.TARGET_POINT) <= 10.0:
		hero_activity.text = "K — умения · Перетащи приём на панель внизу"
	if town != null and hero.visible:
		var alarm_city := simulation.society.alarm_city_at(hero_position)
		if alarm_city >= 0:
			var alarm: String = "Тревога · " + CoastalTown.CITY_NAMES[alarm_city]
			hero_activity.text = alarm if hero_activity.text.is_empty() else alarm + "\n" + hero_activity.text
		var benefit := town.terrain_bonus(hero_position)
		if benefit > 0.0:
			var boost := "Площадь журавля · +%.0f%% к скорости культивации" % (benefit * 100)
			hero_activity.text = boost if hero_activity.text.is_empty() else hero_activity.text + "\n" + boost
		if simulation.duel_opponent != null:
			var duel := "Дуэль · " + simulation.duel_opponent.person_name
			hero_activity.text = duel if hero_activity.text.is_empty() else duel + "\n" + hero_activity.text
	hero_activity.visible = hero.visible and not hero_activity.text.is_empty() and not character_panel.any_open() and not survey_map.visible
	position_notice()
	if survey_map.visible:
		survey_map.set_view(terrain, town, simulation.fog_cells, hero_position)
	sync_dock()
	queue_redraw()

func position_notice() -> void:
	var notice := area.position + Vector2(12, 10)
	if hero_status.visible and hero_status.get_rect().intersects(Rect2(notice, hero_activity.get_minimum_size())):
		notice.y = hero_status.get_rect().end.y + 8.0
	hero_activity.position = notice

func toggle_survey_map() -> void:
	if survey_map.visible:
		survey_map.hide()
	elif hero.visible and town != null and not conversation.visible:
		character_panel.close_all()
		aiming_ability = -1
		survey_map.set_view(terrain, town, simulation.fog_cells, hero_position)
		survey_map.show()

func update_field_markers() -> void:
	var dimensions := area.size / display_tile()
	var bounds := Rect2(center - dimensions * 0.5, dimensions).grow(CAMPFIRE_RADIUS + 0.6)
	var markers := simulation.region_markers(bounds)
	wildlife_sprites.sync_visible(markers, simulation.wildlife, scenery_origin)
	field_markers.update_visible(markers, scenery_origin)
	sync_campfires(markers)

func sync_campfires(markers: Array[Dictionary]) -> void:
	var visible_fires := {}
	if campfire_art != null:
		for marker in markers:
			if marker.type != "camp":
				continue
			var point: Vector2 = marker.point
			visible_fires[point] = true
			if campfires.has(point):
				continue
			var fire := LightProp.new(campfire_art, 1.75, Vector2(0.0, -0.60), CAMPFIRE_RADIUS, Color("ffac68"))
			fire.position = point - scenery_origin
			fire.sprite.material = campfire_material
			fire.add_to_group(&"bandit_campfires")
			scenery.add_child(fire)
			campfires[point] = fire
	for point in campfires.keys():
		if not visible_fires.has(point):
			var fire := campfires[point]
			scenery.remove_child(fire)
			fire.queue_free()
			campfires.erase(point)

func update_target_inspection() -> void:
	var cursor := cursor_position()
	if town == null or survey_map.visible or not is_world_cursor(cursor):
		target_inspection.hide()
		return
	var observer_rank := simulation.hero.rank if simulation.hero.active_manual >= 0 else 0
	target_inspection.present(inspection_at(cursor), observer_rank, cursor, area.get_rect().grow(-4.0))

func inspection_at(cursor: Vector2) -> Dictionary:
	var global_cursor := get_global_transform_with_canvas() * cursor
	var foreground := -INF
	var result := {}
	for resident in visible_residents:
		var sprite := resident_sprites.get(resident) as Sprite2D
		if not resident.alive or resident.point.y < foreground or not sprite_contains_cursor(sprite, global_cursor):
			continue
		foreground = resident.point.y
		result = resident_inspection(resident)
	for id in wildlife_sprites.sprites:
		var beast := simulation.wildlife.visible_beast(id)
		var sprite: Sprite2D = wildlife_sprites.sprites[id]
		if beast == null or beast.point.y < foreground or not sprite_contains_cursor(sprite, global_cursor):
			continue
		foreground = beast.point.y
		result = beast_inspection(beast)
	if not result.is_empty():
		return result
	var point := center + (cursor - area.get_rect().get_center()) / display_tile()
	var nearest := 1.7 * 1.7
	for marker in field_markers.markers:
		var offset: Vector2 = point - marker.point
		if marker.type == "corpse":
			var width := RegionOverlay.FieldMarkers.corpse_width(marker.get("species", ""))
			if absf(offset.x) <= width * 0.60 and absf(offset.y) <= 0.73:
				return marker
			continue
		if marker.type in Wildlife.SPECIES:
			if not wildlife_sprites.frames.has(marker.type) and offset.length_squared() < 0.8 * 0.8:
				var beast := simulation.wildlife.visible_beast(marker.id)
				if beast != null:
					return beast_inspection(beast)
			continue
		if offset.length_squared() < nearest:
			nearest = offset.length_squared()
			result = marker
	return result

func sprite_contains_cursor(sprite: Sprite2D, cursor: Vector2) -> bool:
	if sprite == null or not sprite.visible or sprite.texture == null:
		return false
	return sprite.get_rect().has_point(sprite.get_global_transform_with_canvas().affine_inverse() * cursor)

func resident_inspection(person: TownResident) -> Dictionary:
	var result := {"type": "person", "label": person.person_name, "rank": 0, "hp": person.health(), "max_hp": TownResident.MORTAL_MAX_HP}
	if person.cultivation != null:
		var cultivation := person.cultivation
		result.merge({"rank": cultivation.rank, "technique": cultivation.technique_name(), "max_hp": cultivation.max_hp(),
			"qi": cultivation.qi, "max_qi": cultivation.max_qi()}, true)
	return result

func beast_inspection(beast: Wildlife.Beast) -> Dictionary:
	return {"type": beast.kind, "label": beast.display_name(simulation.wildlife.is_pack_leader(beast)), "rank": beast.rank,
		"technique": Wildlife.BEAST_HEART, "hp": beast.hp, "max_hp": beast.max_hp(),
		"qi": beast.qi, "max_qi": beast.max_qi()}

func sync_dock() -> void:
	dock.attributes.set_pressed_no_signal(character_panel.is_page_open(CharacterPanel.Scroll.Page.ATTRIBUTES))
	dock.backpack.set_pressed_no_signal(character_panel.is_page_open(CharacterPanel.Scroll.Page.BACKPACK))
	dock.abilities.set_pressed_no_signal(character_panel.is_page_open(CharacterPanel.Scroll.Page.ABILITIES))
	dock.meditation.set_pressed_no_signal(simulation.hero_meditating)
	dock.meditation.disabled = conversation.visible or survey_map.visible
	dock.world_log.set_pressed_no_signal(character_panel.world_log.visible)
	dock.world_log.disabled = conversation.visible or survey_map.visible

func toggle_world_log() -> void:
	if not hero.visible or conversation.visible or survey_map.visible:
		return
	aiming_ability = -1
	character_panel.toggle_world_log()
	refresh_character()

func toggle_meditation() -> void:
	aiming_ability = -1
	simulation.toggle_hero_meditation()
	refresh_character()

func use_ability_slot(id: int, from_key: bool) -> void:
	if conversation.visible:
		return
	if id < 0:
		if not character_panel.is_page_open(CharacterPanel.Scroll.Page.ABILITIES):
			toggle_character_panel(CharacterPanel.Scroll.Page.ABILITIES)
		return
	if HeroAbilities.requires_aim(id):
		var cursor := cursor_position()
		if from_key and is_world_cursor(cursor):
			cast_aimed(id, cursor)
		else:
			request_ability_aim(id)
		return
	aiming_ability = -1
	if simulation.begin_ability(id):
		character_panel.close_all()
	refresh_character()

func request_ability_aim(id: int) -> void:
	var reason := simulation.cast_requirement(id)
	if reason.is_empty():
		character_panel.close_all()
		aiming_ability = id
		simulation.hero_notice = ""
	else:
		simulation.hero_notice = reason
	refresh_character()

func is_world_cursor(cursor: Vector2) -> bool:
	var hovered := get_viewport().gui_get_hovered_control()
	return area.get_rect().has_point(cursor) and (hovered == null or hovered == self)

func cursor_position() -> Vector2:
	return pointer if pointer.is_finite() else get_local_mouse_position()

func aim_direction(cursor: Vector2, id := HeroAbilities.QI_WAVE) -> Vector2:
	var from_hero := (center - hero_position) + (cursor - area.get_rect().get_center()) / display_tile()
	if id == HeroAbilities.QI_WAVE:
		return (from_hero - HeroAbilities.PROJECTILE_OFFSET).normalized()
	return -from_hero.normalized() if Cultivation.aims_away_from_cursor(id) else from_hero.normalized()

func cast_aimed(id: int, cursor: Vector2) -> void:
	var direction := aim_direction(cursor, id)
	aiming_ability = -1
	if simulation.begin_ability(id, direction):
		character_panel.close_all()
		face_direction(direction)
		walking = false
		position_hero()
	refresh_character()

func fire_basic_attack(cursor: Vector2) -> void:
	var direction := aim_direction(cursor)
	if simulation.fire_basic_attack(direction):
		face_direction(direction)
		position_hero()
		ability_effects.queue_redraw()
		refresh_character()

func face_direction(direction: Vector2) -> void:
	if absf(direction.x) > absf(direction.y):
		facing = 1 if direction.x > 0 else 3
	else:
		facing = 0 if direction.y > 0 else 2

func position_residents() -> void:
	visible_residents.clear()
	var nearest: TownResident
	var distance := TALK_RANGE
	var dimensions := area.size / display_tile()
	var visible_world := Rect2(center - dimensions * 0.5, dimensions).grow(HERO_HEIGHT_METERS)
	for resident in residents:
		var sprite: Sprite2D = resident_sprites[resident]
		sprite.visible = (resident.room < 0 or resident.room == open_building) and visible_world.has_point(resident.point)
		if not sprite.visible:
			continue
		visible_residents.append(resident)
		position_resident_pose(resident, sprite)
		if hero.visible and sprite.visible:
			var separation := resident.point.distance_to(hero_position)
			if separation < distance:
				nearest = resident
				distance = separation
	if nearest != nearby_resident:
		nearby_resident = nearest
		queue_redraw()

func position_resident_pose(resident: TownResident, sprite: Sprite2D) -> void:
	var age := simulation.elapsed - resident.strike_at
	var preparing := age < 0.0
	var attacking := age >= -WorldSimulation.STRIKE_WINDUP and age < 0.28
	var recoil := clampf(1.0 - (simulation.elapsed - resident.hurt_at) / 0.26, 0.0, 1.0)
	var gathering := resident.cultivation != null and resident.cultivation.breaking_through()
	var meditating := resident.cultivation != null and (resident.meditating or gathering)
	var appearance := resident.appearance
	var art := resident_art[appearance]
	var seated_art: AtlasTexture
	if meditating:
		if lotus_poses.size() == 3 and LOTUS_SLOTS.has(appearance):
			seated_art = lotus_poses[LOTUS_SLOTS[appearance]]
		elif common_lotus_poses.size() == 4 and COMMON_LOTUS_SLOTS.has(appearance):
			seated_art = common_lotus_poses[COMMON_LOTUS_SLOTS[appearance]]
	var height := HERO_HEIGHT_METERS
	var source_height := art.get_height()
	var flip := false
	if seated_art != null:
		art = seated_art
		height = LOTUS_HEIGHT_METERS
		source_height = art.get_height()
	elif town_walks.has(appearance):
		var poses: Array[AtlasTexture] = town_walks[appearance]
		var pose := resident.pose_index(resident != conversation.resident)
		var first_pose := pose - pose % TownResident.POSES_PER_ROW
		art = poses[first_pose + (0 if preparing else 1)] if attacking else poses[pose]
		source_height = poses[first_pose].get_height()
		flip = resident.facing == TownResident.Facing.WEST
	if sprite.texture != art:
		sprite.texture = art
		sprite.scale = Vector2.ONE * (height / source_height)
		sprite.offset = -art.get_size() * Vector2(0.5, 1.0)
	sprite.flip_h = flip
	var lunge := 0.0
	if attacking:
		lunge = -0.15 * (1.0 + age / WorldSimulation.STRIKE_WINDUP) if preparing else 0.29 * (1.0 - age / 0.28)
	sprite.rotation = resident.strike_direction.x * lunge * 0.33
	var standing_point := resident.point - scenery_origin
	sprite.position = standing_point + resident.strike_direction * lunge + resident.hurt_direction * recoil * 0.16
	sprite.self_modulate = resident.tint.lerp(Color("ffb6a2"), recoil * 0.62)
	var mark: MeditationAura = meditation_marks.get(resident)
	if meditating and not gathering and mark == null:
		mark = add_meditation_mark(sprite)
		meditation_marks[resident] = mark
	if mark != null:
		var offset := posmod(resident.person_name.hash(), 19) * 0.18
		var realm := resident.cultivation.realm() if resident.cultivation != null else 0
		mark.animate(meditating and not gathering, simulation.elapsed + offset, sprite.scale, MeditationAura.Style.ORBITS, realm)

func add_meditation_mark(sprite: Sprite2D) -> MeditationAura:
	var mark := MeditationAura.new()
	var back := MeditationAura.new()
	back.rear = true
	back.show_behind_parent = true
	back.hide()
	mark.back = back
	mark.hide()
	sprite.add_child(back)
	sprite.add_child(mark)
	return mark

func toggle_character_panel(page: int) -> void:
	if character_panel.is_page_open(page):
		character_panel.journal.hide()
	else:
		conversation.dismiss()
		character_panel.open_page(page)
	refresh_character()

func open_supplies() -> void:
	var city := 0 if conversation.resident == null else conversation.resident.market_city
	conversation.dismiss()
	character_panel.open_market(city)
	refresh_character()

func open_hunt_trade() -> void:
	var keeper := conversation.resident
	conversation.dismiss()
	character_panel.open_trading_post(keeper)
	refresh_character()

func interact_world() -> void:
	simulation.hero_point = hero_position
	if simulation.use_portal():
		aiming_ability = -1
		apply_teleport(simulation.hero_point)
	elif simulation.try_duel():
		if simulation.hero_point != hero_position:
			apply_teleport(simulation.hero_point)
	elif not simulation.interact_region() and nearby_resident != null:
		talk_to(nearby_resident)
	update_field_markers()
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
		character_panel.journal.hide()
		aiming_ability = -1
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
		face_direction(direction)
		var stride := direction * WALK_SPEED * simulation.hero.movement_speed_multiplier() * delta
		for step: Vector2 in [Vector2(stride.x, 0), Vector2(0, stride.y)]:
			if step == Vector2.ZERO:
				continue
			var target := hero_position + step
			var crosses_ridge := town != null and town.ridge_crossed(hero_position, target, WorldSimulation.FOOT_RADIUS)
			if not crosses_ridge and not simulation.duel_blocks_step(hero_position, target) and has_solid_ground(target) \
				and simulation.hero_can_walk_past_bodies(hero_position, target):
				hero_position = target
	var traveled := hero_position - previous
	center += traveled
	if traveled != Vector2.ZERO:
		simulation.hero_point = hero_position
		simulation.explore(hero_position)
	walking = traveled != Vector2.ZERO
	walk_time = fposmod(walk_time + delta, FRAMES_PER_DIRECTION / WALK_FPS) if walking else 0.0
	rebuild()

func has_solid_ground(point: Vector2) -> bool:
	return simulation.has_solid_ground(point, tile_value)

func apply_teleport(point: Vector2) -> void:
	center += point - hero_position
	hero_position = point
	walking = false
	walk_time = 0.0
	rebuild()

func tile_value(tile: Vector2i) -> int:
	var coordinate := Terrain.chunk_coordinate(tile)
	if not chunks.has(coordinate):
		chunks[coordinate] = terrain.generate_chunk(coordinate)
	var offset := tile - coordinate * Terrain.CHUNK_SIZE
	return chunks[coordinate][offset.y * Terrain.CHUNK_SIZE + offset.x]

func update_cutaway(pixels: float) -> void:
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
		cutaway.position = (bounds.position - center) * pixels + area.size * 0.5
		cutaway.scale = bounds.size * pixels / cutaway.texture.get_size()

func next_facing() -> void:
	if frames.is_empty():
		return
	facing = (facing + 1) % frames.size()
	position_hero()

func position_hero() -> void:
	if not hero.visible:
		return
	var seated := (simulation.hero_meditating or (simulation.hero.breaking_through() and not walking)) and lotus_poses.size() == 3
	var height: float
	if seated:
		hero.texture = lotus_poses[0]
		height = hero.texture.get_height()
	elif walking and not walk_heights.is_empty():
		var step := int(walk_time * WALK_FPS) % FRAMES_PER_DIRECTION
		hero.texture = walk_frames[facing * FRAMES_PER_DIRECTION + step]
		height = walk_heights[facing]
	else:
		hero.texture = frames[facing]
		height = hero.texture.get_height()
	var sprite_size := hero.texture.get_size()
	hero.scale = Vector2.ONE * ((LOTUS_HEIGHT_METERS if seated else HERO_HEIGHT_METERS) / height)
	var aura_style := MeditationAura.Style.RISING_SPIRAL if simulation.meditation_ability >= 0 else MeditationAura.Style.ORBITS
	hero_meditation_mark.animate(simulation.hero_meditating, simulation.elapsed, hero.scale, aura_style, simulation.hero.realm())
	hero.offset = -sprite_size * Vector2(0.5, 1.0)
	var recoil := clampf(1.0 - (simulation.elapsed - simulation.hero_hurt_at) / 0.26, 0.0, 1.0)
	var lunge := clampf(1.0 - (simulation.elapsed - simulation.hero_strike_at) / 0.24, 0.0, 1.0) * 0.18
	hero.position = hero_position - scenery_origin + simulation.hero_hurt_direction * recoil * 0.18 + simulation.hero_strike_direction * lunge
	hero.rotation = simulation.hero_strike_direction.x * lunge * 0.34
	hero.modulate = Color.WHITE.lerp(Color("ffab98"), recoil * 0.63)
	facing_button.disabled = seated
	var facing_text: String = "Герой · медитация" if seated else "Герой · " + HERO_DIRECTIONS[facing]
	facing_button.tooltip_text = facing_text
	if size.x < 760:
		facing_text = "Герой · M" if seated else "Герой ↻"
	if facing_button.text != facing_text:
		facing_button.text = facing_text
		facing_button.size = facing_button.get_minimum_size()
	facing_button.position = Vector2(back.position.x - facing_button.size.x - 12, 30)

func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		pointer = get_global_transform_with_canvas().affine_inverse() * event.position
	elif event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_TAB or event.physical_keycode == KEY_TAB) and map_button.visible:
		toggle_survey_map()
		get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT:
		pointer = Vector2.INF

func _gui_input(event: InputEvent) -> void:
	if terrain == null or survey_map.visible or not event is InputEventMouseButton or not event.pressed:
		return
	if not area.get_rect().has_point(event.position):
		return
	match event.button_index:
		MOUSE_BUTTON_LEFT:
			if aiming_ability >= 0:
				cast_aimed(aiming_ability, event.position)
				accept_event()
			elif hero.visible and not conversation.visible and not character_panel.any_open():
				fire_basic_attack(event.position)
				accept_event()
		MOUSE_BUTTON_RIGHT:
			if aiming_ability >= 0:
				aiming_ability = -1
				refresh_character()
				accept_event()

func _unhandled_key_input(event: InputEvent) -> void:
	if terrain == null or not event is InputEventKey or not event.pressed:
		return
	var key: Key = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if survey_map.visible:
		if key == KEY_ESCAPE and not event.echo:
			survey_map.hide()
		accept_event()
		return
	if conversation.visible:
		if not event.echo:
			conversation.handle_key(key)
		accept_event()
		return
	if aiming_ability >= 0 and key == KEY_ESCAPE and not event.echo:
		aiming_ability = -1
		refresh_character()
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
		if not event.echo and key in [KEY_M, KEY_C, KEY_B, KEY_K, KEY_J]:
			match key:
				KEY_M: toggle_meditation()
				KEY_C: toggle_character_panel(CharacterPanel.Scroll.Page.ATTRIBUTES)
				KEY_B: toggle_character_panel(CharacterPanel.Scroll.Page.BACKPACK)
				KEY_K: toggle_character_panel(CharacterPanel.Scroll.Page.ABILITIES)
				KEY_J: toggle_world_log()
			accept_event()
			return
		if not event.echo and not event.is_command_or_control_pressed() and not event.alt_pressed and not event.shift_pressed:
			if ability_bar.activate_key(key):
				accept_event()
				return
		if character_panel.any_open():
			return
		if key == KEY_E and not event.echo:
			interact_world()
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
	return tile_pixels

func rebuild() -> void:
	if not is_node_ready() or terrain == null:
		return
	area.position = Vector2(30, 96)
	area.size = size - Vector2(60, 134)
	back.position = Vector2(size.x - 30 - back.get_minimum_size().x, 30)
	map_button.position = Vector2(size.x - 30 - map_button.get_minimum_size().x, 62)
	if area.size.x <= 0 or area.size.y <= 0:
		return
	dock.fit(area.get_rect())
	ability_bar.fit(area.get_rect(), dock.position.x)
	hero_status.set_workspace(area.get_rect().grow(-5.0))
	position_notice()
	var window_insets := Vector2(20, maxf(dock.size.y, ability_bar.size.y) + 30)
	character_panel.fit(Rect2(area.position + Vector2(10, 10), (area.size - window_insets).max(Vector2.ZERO)))
	var pixels := display_tile()
	var half_screen := area.size * 0.5
	var half_view := half_screen / pixels
	survey_map.position = area.position + Vector2(6, 6)
	survey_map.size = area.size - Vector2(12, 12)
	# Subtract nearby world positions before converting to pixels.
	scenery.position = (scenery_origin - center) * pixels + half_screen
	scenery.scale = Vector2.ONE * pixels
	for canvas: Node2D in [terrain_landmarks, field_markers, ability_effects]:
		canvas.position = scenery.position
		canvas.scale = scenery.scale
	ability_effects.origin = scenery_origin
	ability_effects.visible = hero.visible
	ability_effects.show_target = town != null and simulation.has_training_target()
	update_cutaway(pixels)
	position_hero()
	position_residents()
	conversation.fit(area.get_rect())
	town_signs.visible = pixels >= 12.0
	for sign: Label in town_signs.get_children():
		var point: Vector2 = sign.get_meta(&"world_point")
		sign.position = (point - center) * pixels + half_screen - sign.size * 0.5
	var origin := Vector2i((center - half_view).floor())
	var end := Vector2i((center + half_view).ceil())
	var visible := Rect2i(origin, end - origin)
	update_trees(visible.grow(8))
	if hero.visible:
		update_field_markers()
	update_daylight()
	if painted_scale != pixels or not painted_tiles.encloses(visible) or (not hero.visible and painted_tiles != visible):
		paint_terrain(visible.grow(CAMERA_MARGIN) if hero.visible else visible)
		painted_scale = pixels
	var painted_offset := center - Vector2(painted_tiles.position)
	for layer in [ground, features]:
		layer.scale = Vector2.ONE * (pixels / Tiles.TILE_PIXELS)
		layer.position = half_screen - painted_offset * pixels
	if shore_transitions.visible:
		shore_transitions.size = area.size
		shore_material.set_shader_parameter("view_origin", painted_offset + Vector2.ONE - half_view)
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
	var has_cobblestone := ground.tile_set.has_source(Tiles.COBBLESTONE_SOURCE)
	var samples := PackedByteArray()
	samples.resize(padded.get_area() * 3)
	var land_samples := PackedByteArray()
	land_samples.resize(padded.get_area() * 3)
	var land_types := {}
	var has_wet_sand := false
	var has_other_ground := false
	var has_deep_water := false
	var has_shallow_water := false
	for y in padded.size.y:
		for x in padded.size.x:
			var tile := padded.position + Vector2i(x, y)
			var value := tile_value(tile)
			@warning_ignore("integer_division")
			var material := value / Terrain.VARIANTS
			var street := false
			var cobblestone := false
			var city_path := false
			if town != null and material >= Terrain.Ground.BEACH:
				var midpoint := Vector2(tile) + Vector2(0.5, 0.5)
				cobblestone = has_cobblestone and town.city_at(midpoint) >= 0
				city_path = cobblestone and town.is_street(midpoint)
				street = cobblestone or town.paved_at(midpoint)
				if street and not cobblestone:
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
			var channel: int = -1 if cobblestone else LAND_TRANSITION_CHANNELS.get(material, -1)
			if channel >= 0:
				land_samples[sample * 3 + channel] = 255
				land_types[material] = true
			if not bounds.has_point(tile):
				continue
			var local := tile - bounds.position
			if cobblestone:
				ground.set_cell(local, Tiles.COBBLESTONE_SOURCE, Tiles.cobblestone_tile(tile, city_path))
			elif has_coast_art and Tiles.COAST_SWATCHES.has(material):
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
	var city := town.city_at(hero_position) if hero.visible and town != null else -1
	if city >= 0:
		heading = CoastalTown.CITY_NAMES[city]
	elif hero.visible and town != null and hero_position.y < CoastalTown.GATE.y:
		heading = "Окрестности городов"
	var heading_width := facing_button.position.x - 40 if facing_button.visible else back.position.x - 40
	var heading_font := 24 if size.x < 760 else 26
	draw_string(font, Vector2(30, 45), heading, HORIZONTAL_ALIGNMENT_LEFT, heading_width, heading_font, INK)
	var pixels := display_tile()
	var location := "%.3f / %.3f км    ·    1 тайл = 1 м" % [center.x / 1000.0, center.y / 1000.0]
	location += "    ·    " + simulation.clock_text()
	if city >= 0:
		location += "    ·    Жители %d / %d" % [simulation.city_population(city), simulation.CITY_CAPACITIES[city]]
	elif hero.visible and town != null and hero_position.y > CoastalTown.GATE.y:
		location += "    ·    Ворота к северу"
	var location_width := map_button.position.x - 42 if map_button.visible else -1.0
	draw_string(font, Vector2(31, 78), location, HORIZONTAL_ALIGNMENT_LEFT, location_width, 14, MUTED)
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
	var hint := "Стрелки — перемещение"
	if hero.visible:
		hint = "WASD / стрелки — ходьба"
		if nearby_resident != null:
			hint = "E — поговорить: " + nearby_resident.person_name + "   ·   " + hint
		var interaction_hint := world_interaction_hint()
		if not interaction_hint.is_empty():
			hint = "E — " + interaction_hint + "   ·   WASD / стрелки — ходьба"
	if conversation.visible:
		hint = "Esc — закончить разговор"
	elif survey_map.visible:
		hint = ""
	draw_footer(font, hint)

func world_interaction_hint() -> String:
	if town == null:
		return ""
	for city in town.portals.size():
		if town.portals[city].distance_to(hero_position) <= simulation.REACH:
			return "портал в " + CoastalTown.CITY_NAMES[1 - city]
		if town.arenas[city].grow(1.0).has_point(hero_position) and simulation.duel_opponent == null:
			return "вызвать на дуэль"
	for marker in field_markers.markers:
		var point: Vector2 = marker.point
		if point.distance_to(hero_position) > simulation.REACH:
			continue
		match marker.type:
			"corpse":
				if marker.lootable:
					return "обыскать"
			"loot": return "подобрать добычу"
			"herb": return "собрать растение"
	return ""

func draw_footer(font: Font, hint: String) -> void:
	var space := maxf(size.x - 325.0 - footer_reserved_width, 0.0)
	var hint_width := minf(font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x, space)
	draw_string(font, Vector2(size.x - 30 - footer_reserved_width - hint_width, size.y - 16), hint, HORIZONTAL_ALIGNMENT_LEFT, hint_width, 13, MUTED)
