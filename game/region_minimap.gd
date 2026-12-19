extends Control

const Sim = preload("res://world_simulation.gd")
const Terrain = preload("res://terrain_generator.gd")
const Town = preload("res://region17_town.gd")
const Mountains = preload("res://mountain_sites.gd")
const Landscape = preload("res://crane_landscape.gd")
const Resident = preload("res://town_resident.gd")
const Factions = preload("res://regional_factions.gd")
const Memory = preload("res://hero_memory.gd")
const Sense = preload("res://spirit_sense.gd")
const SIGHT := 10.0
const AURA := Color("8cdcf4")
const LEAF := Color("98f286")
const GOLD := Color("ffcd5c")
const CELL := int(Sim.FOG_CELL_SIZE)
const INK := Color("102126")
const EDGE := Color("b69a67")
const WATER := Color("357085")
const COLORS := [Color("ffdc91"), Color("6cf3a4"), Color("ff625c")]
const LABELS := ["Нейтралы", "Друзья", "Враги"]
enum Side { NEUTRAL, FRIEND, ENEMY }
var world: Sim
var tiles := {}
var focus := Vector2.ZERO
var heading := Vector2.DOWN
var chart := Rect2()
var bounds := Rect2()
var pixels := 1.0
var cave := -1
var dots := [PackedVector2Array(), PackedVector2Array(), PackedVector2Array()]
var landmarks: Array[Dictionary] = []
var sense_radius := 0.0

func _ready() -> void:
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = "Карта области · Tab"

func _get_tooltip(at: Vector2) -> String:
	var best := 8.0 * 8.0
	var description := ""
	for site in landmarks:
		var distance := at.distance_squared_to(to_map(site.point))
		if distance <= best:
			best = distance
			description = "%s · %.1f м" % [site.label, focus.distance_to(site.point)]
	if not description.is_empty():
		return description
	if sense_radius <= 0.0:
		return "Карта области · Tab\nДуховное чувство откроется после изучения техники."
	return "Карта области · Tab\nДуховное чувство · %d м\nЛист — травы и плоды · Ромб — добыча\nАрка — пещера · Дом — поселение или обитель" % sense_radius

func fit(area: Rect2, actions: Rect2) -> void:
	var width := minf(224, floorf(minf(area.size.x * 0.30, area.size.y * 0.36)))
	var bottom := area.end.y - 10
	if area.position.x + width + 24 > actions.position.x:
		bottom = actions.position.y - 8
	size = Vector2(width, floorf(width * 0.82) + (24 if width >= 176 else 0))
	position = Vector2(area.position.x + 10, bottom - size.y)
	chart = Rect2(0, 0, width, floorf(width * 0.82))

func relation(person: Resident) -> int:
	if world.hostile_to_hero(person):
		return Side.ENEMY
	var member := world.society.factions.hero
	if member != Factions.NONE and member == Factions.of(person):
		return Side.FRIEND
	var oath = world.society.hero_oath
	if member == Factions.NONE and oath.serving() and person.paid_guard and person.home_city == oath.city:
		return Side.FRIEND
	if world.society.ties.score(person.social_id,-1)>=world.society.ties.FRIEND:
		return Side.FRIEND
	var memory := person.memory
	if memory.ferry in [Memory.Ferry.HELPED, Memory.Ferry.LESSON] or (memory.visits >= 3 and world.society.ties.get_bond(person.social_id,-1).is_empty() and memory.duel == Memory.Duel.NONE and memory.ferry != Memory.Ferry.OFFENDED):
		return Side.FRIEND
	return Side.NEUTRAL

func known(point: Vector2) -> bool:
	return world.fog_cells.has(Vector2i((point / CELL).floor()))

func in_sight(point: Vector2, viewport: Rect2, veiled := false) -> bool:
	var distance := Sense.CLOSE_RANGE if veiled else SIGHT
	if focus.distance_squared_to(point) > distance * distance:
		return false
	return viewport.has_point(point) if viewport.has_area() else known(point)

func sync(sim: Sim, point: Vector2, facing: int, room: int, visible_world := Rect2()) -> void:
	if world == null or world.terrain != sim.terrain:
		tiles.clear()
	world = sim
	focus = point
	heading = [Vector2.DOWN, Vector2.RIGHT, Vector2.UP, Vector2.LEFT][facing]
	cave = Mountains.cave_at(point)
	sense_radius = Sense.radius(world.hero)
	pixels = chart.size.x / (maxf(72.0, sense_radius * 2.6) if cave < 0 else 28.0)
	var span := chart.size / pixels
	bounds = Rect2(focus - span * 0.5, span)
	for i in dots.size():
		dots[i].clear()
	for person in world.residents:
		if not person.alive or not bounds.has_point(person.point) or Mountains.cave_at(person.point) != cave:
			continue
		var veil := Sense.concealment(person.cultivation)
		var seen := (person.room < 0 or person.room == room) and in_sight(person.point, visible_world, veil > 0)
		if seen or Sense.detects(world.hero, focus, person.point, veil):
			dots[relation(person)].append(person.point)
	landmarks = Sense.finds(world, focus)
	if cave < 0:
		var local_id:=Terrain.Lake.ID if world.terrain!=null and world.terrain.lake!=null and world.terrain.lake.contains(focus) else Terrain.Sands.ID
		if world.provinces.has(local_id) and world.provinces[local_id].land.contains(focus):
			var sand: Sim.Province=world.provinces[local_id]
			for p in sand.people:
				if p.life.death_day>=0 or sand.emigrants.has(p.id): continue
				var at:=sand.position(p,world.elapsed/Sim.SECONDS_PER_DAY)
				if bounds.has_point(at) and (in_sight(at,visible_world,false) or Sense.detects(world.hero,focus,at)):
					dots[Side.NEUTRAL].append(at)
			for item in sand.land.places:
				if item.kind in ["mine","ruin","shrine"] and bounds.has_point(item.point) and known(item.point):
					landmarks.append({"type":"mine" if item.kind=="mine" else "ruin" if item.kind=="shrine" else "crossing","point":item.point,"label":item.name})
		if world.crossing!=null:
			var link := world.crossing
			for endpoint: Vector2 in [link.south_gate,link.north_gate,link.RUIN,link.palace]:
				if bounds.has_point(endpoint) and known(endpoint):
					landmarks.append({"type":"crossing","point":endpoint,"label":link.destination_name(endpoint)})
			if not link.explorers.is_empty() or world.terrain.winter.contains(focus):
				var north: Sim.Province = world.provinces[Terrain.Winter.ID]
				var date := world.elapsed/Sim.SECONDS_PER_DAY
				if world.terrain.winter.contains(focus):
					for p in north.people:
						if p.life.death_day<0:
							add_traveller(p,north.position(p,date),visible_world)
				else:
					for id in link.explorers:
						add_traveller(north.people[id],link.guest_point(id,date),visible_world)
		var life:=world.society.expeditions.lives
		for uid in life.free:
			var pos:Vector2=life.free[uid].point
			if not bounds.has_point(pos) or not (in_sight(pos,visible_world) or Sense.detects(world.hero,focus,pos)):
				continue
			var i:=life.ranges.nearest(pos)
			var threat:=false
			if i>=0:
				var g:Dictionary=life.ranges.grounds[i]
				threat=g.lord and (g.ruler==uid or uid in g.pack) and (world.hero.active_manual>=0 or g.fight.get("target")==-1)
			dots[Side.ENEMY if threat else Side.NEUTRAL].append(pos)
		for marker in world.wildlife.markers(bounds):
			if marker.type == "den" or marker.hp <= 0:
				continue
			if in_sight(marker.point, visible_world) or Sense.detects(world.hero, focus, marker.point):
				dots[Side.ENEMY if Sense.beast_threat(world, marker) else Side.NEUTRAL].append(marker.point)
		for village in Town.HAMLETS:
			if bounds.has_point(village.point) and known(village.point):
				landmarks.append({"type": "village", "point": village.point, "label": village.name})
		for ruin: Vector2 in Town.RUIN_SITES:
			if bounds.has_point(ruin) and known(ruin):
				landmarks.append({"type": "ruin", "point": ruin, "label": Town.RUIN_SITES[ruin]})
	for site in world.society.abodes.sites:
		if not bounds.has_point(site.point) or Mountains.cave_at(site.point) != cave or not world.society.abodes.visible(world, site):
			continue
		var title := "Твоя обитель" if site.owner == -1 else ("Покинутая обитель" if site.owner == -2 else "Обитель культиватора")
		landmarks.append({"type": "abode", "point": site.point, "label": title})
	queue_redraw()

func add_traveller(p: Dictionary, point: Vector2, visible_world: Rect2) -> void:
	if not bounds.has_point(point):
		return
	var border := world.crossing.border
	var veiled := border.veil(border.WINTER,p.id,p.cultivation,world.elapsed)>0
	if in_sight(point,visible_world,veiled) or border.identified(world,p,point):
		dots[Side.ENEMY if border.hostile(world,p,point) else Side.NEUTRAL].append(point)

func to_map(point: Vector2) -> Vector2:
	return chart.get_center() + (point - focus) * pixels

func cell_texture(cell: Vector2i) -> Texture2D:
	if tiles.has(cell):
		return tiles[cell]
	var image := Image.create_empty(CELL, CELL, false, Image.FORMAT_RGB8)
	var ground := world.terrain.generate_area(cell * CELL, Vector2i.ONE * CELL)
	for y in CELL:
		for x in CELL:
			var code := ground[y * CELL + x]
			var color := Color("647857")
			match floori(float(code) / Terrain.VARIANTS):
				Terrain.Ground.SNOW, Terrain.Ground.WINTER_PLAZA: color = Color("cedee1")
				Terrain.Ground.ICE, Terrain.Ground.GLACIER, Terrain.Ground.SPRING: color = Color("8cc5db")
				Terrain.Ground.SNOW_PINES: color = Color("526e72")
				Terrain.Ground.SNOW_RIDGE: color = Color("72869c")
				Terrain.Ground.FROST_ROAD: color = Color("ab9378")
				Terrain.Ground.DEEP_WATER: color = Color("21465f")
				Terrain.Ground.SHALLOW_WATER: color = WATER
				Terrain.Ground.BEACH, Terrain.Ground.WET_SAND: color = Color("a79669")
				Terrain.Ground.FOREST, Terrain.Ground.BAMBOO, Terrain.Ground.TROPICS: color = Color("345e49")
			image.set_pixel(x, y, color.lightened(float(code % Terrain.VARIANTS) * 0.005))
	# The largest sense radius can expose more than a 5 by 5 grid.
	if tiles.size() >= 100:
		tiles.erase(tiles.keys().front())
	tiles[cell] = ImageTexture.create_from_image(image)
	return tiles[cell]

func draw_surface() -> void:
	var town := world.town
	var first := Vector2i((bounds.position / CELL).floor())
	var last := Vector2i((bounds.end / CELL).floor())
	var fog: Array[Rect2] = []
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell := Vector2i(x, y)
			var pos := to_map(Vector2(cell * CELL)).round()
			var rect := Rect2(pos, to_map(Vector2((cell + Vector2i.ONE) * CELL)).round() - pos)
			if world.fog_cells.has(cell):
				draw_texture_rect(cell_texture(cell), rect, false)
			else:
				fog.append(rect)
	for ridge in town.ridges:
		if bounds.intersects(ridge.bounds):
			draw_colored_polygon(project(ridge.outline), Color("555965"))
			draw_polyline(project(ridge.crest), Color("acaeaf"), 1.5, true)
	for city in town.city_areas:
		if bounds.intersects(city):
			draw_rect(Rect2(to_map(city.position), city.size * pixels), Color("777563"))
	for street in town.streets:
		draw_polyline(project(street), Color("c2ab7b"), maxf(2, pixels * 1.6), true)
	for wall in town.walls:
		draw_line(to_map(wall[0]), to_map(wall[1]), Color("2c3940"), maxf(2, pixels), true)
	for house in town.buildings:
		var footprint: Rect2 = house.footprint
		if bounds.intersects(footprint):
			var roof := Rect2(to_map(footprint.position), footprint.size * pixels)
			draw_rect(roof, Color("75483c"))
			draw_rect(roof, Color("edcf98"), false, 1)
	for site in Landscape.SITES:
		if bounds.has_point(site.point) and known(site.point):
			draw_rect(Rect2(to_map(site.point) - Vector2.ONE * 2, Vector2.ONE * 4), EDGE)
	if bounds.has_point(Town.VILLAGE) and known(Town.VILLAGE):
		draw_circle(to_map(Town.VILLAGE), 4, Color("85e09f"))
		draw_arc(to_map(Town.VILLAGE), 4, 0, TAU, 20, EDGE, 1.25, true)
	for side in Town.Roster.sect_ids:
		var court := Town.Roster.court(side)
		if bounds.has_point(court) and known(court):
			draw_circle(to_map(court), 5 * pixels, Color("853948") if court == Town.CRIMSON_COURT else Color("396b76"))
			draw_arc(to_map(court), 5 * pixels, 0, TAU, 28, EDGE, 1.25, true)
	for mine: Vector2 in Sim.Mines.POINTS:
		if bounds.has_point(mine) and known(mine):
			var p := to_map(mine)
			draw_rect(Rect2(p-Vector2(4,4),Vector2(8,8)),INK)
			draw_arc(p,4,PI,TAU,10,Color("ffbf64"),2,true)
			draw_line(p-Vector2(4,0),p+Vector2(-4,4),Color("ffbf64"),2)
			draw_line(p+Vector2(4,0),p+Vector2(4,4),Color("ffbf64"),2)
	var sites := world.society.grove.points
	if not sites.is_empty() and bounds.has_point(sites[0]) and known(sites[0]):
		var tree := to_map(sites[0])
		var owner := Sim.Society.Post.owner(world.society)
		var cloth := Color("ffce70")
		if owner != Factions.NONE:
			cloth = Color("e44964") if owner == Factions.CRIMSON else Color("35c6aa")
		draw_line(tree,tree + Vector2.UP * 12,INK,2)
		draw_rect(Rect2(tree + Vector2(0,-12),Vector2(9,7)),cloth)
		draw_rect(Rect2(tree + Vector2(0,-12),Vector2(9,7)),INK,false,1)
	for rect in fog:
		draw_rect(rect, INK)

func project(points: PackedVector2Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for point in points:
		result.append(to_map(point))
	return result

func draw_landmark(site: Dictionary) -> void:
	var p := to_map(site.point)
	draw_circle(p, 6, INK, true, -1, true)
	match site.type:
		"herb":
			draw_colored_polygon(PackedVector2Array([p + Vector2(-3, 3), p + Vector2(-2, -2),
				p + Vector2(4, -4), p + Vector2(2, 2)]), LEAF)
			draw_line(p + Vector2(-3, 3), p + Vector2(1, -1), INK, 1)
		"treasure":
			draw_colored_polygon(PackedVector2Array([p + Vector2.LEFT * 4, p + Vector2.UP * 5,
				p + Vector2.RIGHT * 4, p + Vector2.DOWN * 5]), GOLD)
		"cave":
			draw_arc(p + Vector2.DOWN * 2, 3.5, PI, TAU, 12, AURA, 2, true)
		"crossing":
			draw_arc(p,4,0,TAU,24,Color("79ffed"),2,true)
		"ruin":
			draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), EDGE, false, 1.5)
		_:
			var tint := AURA if site.type == "abode" else Color("f5e1b5")
			draw_rect(Rect2(p - Vector2(2.5, 0), Vector2(5, 3)), tint)
			draw_colored_polygon(PackedVector2Array([p + Vector2(-5, 0), p + Vector2(0, -4), p + Vector2(5, 0)]), tint)

func _draw() -> void:
	if world == null or world.town == null or not chart.has_area():
		return
	draw_rect(chart, INK)
	if cave < 0:
		draw_surface()
	else:
		var center: Vector2 = Mountains.CENTERS[cave]
		draw_set_transform(to_map(center), 0, Vector2(9.4, 6.1) * pixels)
		draw_circle(Vector2.ZERO, 1, Color("526270"))
		draw_set_transform(Vector2.ZERO)
		draw_circle(to_map(center + Mountains.STAIRS), 4, EDGE)
	if sense_radius > 0.0 and cave < 0:
		draw_arc(chart.get_center(), sense_radius * pixels, 0, TAU, 80, Color(AURA, 0.65), 1.25, true)
	for site in landmarks:
		draw_landmark(site)
	for i in dots.size():
		for point: Vector2 in dots[i]:
			var p := to_map(point)
			draw_circle(p, 3.6, INK, true, -1, true)
			draw_circle(p, 2.5, COLORS[i], true, -1, true)
	var pos := chart.get_center()
	var across := heading.orthogonal() * 5
	draw_circle(pos, 7, INK, true, -1, true)
	draw_colored_polygon(PackedVector2Array([pos + heading * 7, pos - heading * 5 + across,
		pos - heading * 3, pos - heading * 5 - across]), Color("96f7ff"))
	var font := ThemeDB.fallback_font
	draw_circle(Vector2(15, 15), 10, INK, true, -1, true)
	draw_string(font, Vector2(10.5, 19), "С", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, EDGE)
	if size.y > chart.size.y:
		draw_rect(Rect2(0, chart.size.y, size.x, 24), INK)
		var x := 10.0
		var text_size := 12 if size.x >= 201 else 10
		for i in [Side.FRIEND, Side.NEUTRAL, Side.ENEMY]:
			draw_circle(Vector2(x, size.y - 12), 3, COLORS[i], true, -1, true)
			draw_string(font, Vector2(x + 6, size.y - 8), LABELS[i], HORIZONTAL_ALIGNMENT_LEFT, -1, text_size, Color("eee9d9"))
			x += font.get_string_size(LABELS[i], HORIZONTAL_ALIGNMENT_LEFT, -1, text_size).x + 19
	draw_rect(Rect2(Vector2.ONE, size - Vector2.ONE * 2), INK, false, 3)
	draw_rect(Rect2(Vector2.ONE, size - Vector2.ONE * 2), EDGE, false, 1)
