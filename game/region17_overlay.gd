extends RefCounted

const Town = preload("res://region17_town.gd")
const Terrain = preload("res://terrain_generator.gd")
const RasterArt = preload("res://raster_art.gd")
const WildlifeSprites = preload("res://wildlife_sprites.gd")
const INK := Color("eee9d9")
const GOLD := Color("dbba7a")
const SHADE := Color("242b2a")
const WATER := Color("2a6b75")


class Landmark extends Node2D:
	var kind: StringName
	var extent: Vector2
	var accent: Color
	var seats := PackedVector2Array()
	var art: Texture2D

	func _init(type: StringName, point: Vector2, dimensions: Vector2, color: Color) -> void:
		kind = type
		position = point
		extent = dimensions
		accent = color

	func _draw() -> void:
		match kind:
			&"portal": draw_portal()
			&"crane_plaza": draw_crane_plaza()
			&"arena": draw_arena()
			&"pagoda": draw_pagoda()
			&"boat": draw_boat()
			&"dock": draw_dock()

	func polygon(vertices: Array, color: Color) -> void:
		draw_colored_polygon(PackedVector2Array(vertices), color)

	func line(points: Array, color: Color, width: float) -> void:
		draw_polyline(PackedVector2Array(points), color, width, true)

	func draw_portal() -> void:
		draw_circle(Vector2.ZERO, 3.1, Color("656258ab"), true, -1.0, true)
		draw_circle(Vector2.ZERO, 2.62, Color("2b3f3c"), true, -1.0, true)
		draw_arc(Vector2.ZERO, 2.64, 0, TAU, 44, accent, 0.14, true)
		draw_arc(Vector2.ZERO, 1.86, 0, TAU, 32, accent.lerp(Color("79d6c9"), 0.6), 0.08, true)
		for i in 8:
			var outer := Vector2.from_angle(i * TAU / 8.0)
			var side := outer.orthogonal() * 0.18
			polygon([outer * 2.42, outer * 2.2 + side, outer * 2.05, outer * 2.2 - side], accent)
		var jade := Color("8ed8cc")
		polygon([Vector2(0, -0.75), Vector2(0.52, 0), Vector2(0, 0.75), Vector2(-0.52, 0)], jade)
		draw_circle(Vector2.ZERO, 0.25, INK, true, -1.0, true)

	func draw_crane_plaza() -> void:
		var radius := Town.STATUE_RADIUS
		draw_circle(Vector2.ZERO, radius, Color("55544a82"), true, -1.0, true)
		draw_circle(Vector2.ZERO, radius - 0.25, Color("a59b83af"), true, -1.0, true)
		draw_arc(Vector2.ZERO, radius - 0.22, 0.0, TAU, 120, Color("e4d6ab"), 0.12, true)
		for ring in [3.0, 7.1, 11.4, radius - 0.85]:
			draw_arc(Vector2.ZERO, ring, 0.0, TAU, 100, Color("655d4d70"), 0.052, true)
		for index in 24:
			var radial := Vector2.from_angle(index * TAU / 24.0)
			draw_line(radial * 11.4, radial * (radius - 0.25), Color("655d4d70"), 0.058, true)
		draw_circle(Vector2.ZERO, 2.1, Color("aa9577"), true, -1.0, true)
		draw_arc(Vector2.ZERO, 2.1, 0.0, TAU, 48, accent, 0.085, true)
		for seat in seats:
			var mat := Rect2(seat - Vector2(0.64, 0.41), Vector2(1.28, 0.82))
			draw_rect(mat.grow(0.09), Color("60574c"))
			draw_rect(mat, Color("4c6b5c"))
			draw_rect(mat.grow(-0.12), Color("c4b383"), false, 0.065)

	func draw_arena() -> void:
		var bounds := Rect2(-extent * 0.5, extent)
		if art != null:
			draw_texture_rect(art, bounds, false)
		else:
			draw_rect(bounds, Color("777065"))
			draw_rect(bounds.grow(-0.32), accent, false, 0.14)
			var radius := minf(extent.x, extent.y) * 0.28
			draw_arc(Vector2.ZERO, radius, 0, TAU, 48, accent, 0.13, true)
		var offset := extent.y * Town.DUEL_PAD_FRACTION
		for dy in [-offset, offset]:
			var pad := Vector2(0, dy)
			draw_circle(pad, 0.72, Color("232f3299"), true, -1.0, true)
			draw_arc(pad, 0.70, 0, TAU, 32, accent, 0.105, true)
			polygon([pad - Vector2(0, 0.29), pad + Vector2(0.22, 0),
				pad + Vector2(0, 0.29), pad - Vector2(0.22, 0)], accent)

	func draw_pagoda() -> void:
		var width := extent.x
		var timber := Color("542d27")
		var tile := Color("27383a")
		draw_rect(Rect2(-width * 0.46, -width * 0.2, width * 0.92, width * 0.2), Color("656258"))
		draw_rect(Rect2(-width * 0.31, -width * 0.61, width * 0.62, width * 0.47), timber)
		for level in 4:
			var base := -width * (0.50 + float(level) * 0.23)
			var span := width * (0.5 - float(level) * 0.086)
			draw_rect(Rect2(-span * 0.63, base - width * 0.18, span * 1.26, width * 0.21), timber)
			for i in [-1, 0, 1]:
				draw_rect(Rect2(i * span * 0.37 - width * 0.033, base - width * 0.15,
					width * 0.066, width * 0.09), Color("bf8e58"))
			polygon([Vector2(-span, base - 0.15), Vector2(-span * 0.7, base - width * 0.07),
				Vector2(-span * 0.45, base - width * 0.17), Vector2(span * 0.45, base - width * 0.17),
				Vector2(span * 0.7, base - width * 0.07), Vector2(span, base - 0.15),
				Vector2(span * 0.91, base + width * 0.04), Vector2(-span * 0.91, base + width * 0.04)], tile)
			line([Vector2(-span, base - 0.15), Vector2(-span * 0.7, base - width * 0.07),
				Vector2(-span * 0.45, base - width * 0.17), Vector2(span * 0.45, base - width * 0.17),
				Vector2(span * 0.7, base - width * 0.07), Vector2(span, base - 0.15)], accent, 0.12)
			draw_circle(Vector2(span * 0.88, base + width * 0.078), width * 0.018, GOLD, true, -1.0, true)
			draw_circle(Vector2(-span * 0.88, base + width * 0.078), width * 0.018, GOLD, true, -1.0, true)
		draw_rect(Rect2(-width * 0.07, -width * 0.31, width * 0.14, width * 0.18), SHADE)
		draw_line(Vector2(0, -width * 1.37), Vector2(0, -width * 1.48), GOLD, 0.12, true)
		draw_circle(Vector2(0, -width * 1.48), width * 0.022, GOLD, true, -1.0, true)

	func draw_boat() -> void:
		draw_set_transform(Vector2.ZERO, 0.34)
		polygon([Vector2(-3.9, -0.44), Vector2(-1.8, -1.37), Vector2(2.42, -1.27),
			Vector2(3.96, -0.27), Vector2(2.06, 1.45), Vector2(-2.44, 1.33)], Color("392f29"))
		polygon([Vector2(-3.76, -0.47), Vector2(-1.65, -1.26), Vector2(2.36, -1.17),
			Vector2(3.73, -0.26), Vector2(2.08, 0.78), Vector2(-2.35, 0.73)], Color("926347"))
		for x in [-2.4, -1.6, 1.35, 2.05]:
			draw_line(Vector2(x, -1.05), Vector2(x, 0.68), Color("b3835b"), 0.15, true)
		polygon([Vector2(-1.3, -0.11), Vector2(-1.07, -1.49), Vector2(-0.52, -1.89),
			Vector2(0.91, -1.89), Vector2(1.30, -1.45), Vector2(1.53, -0.13)], Color("635137"))
		line([Vector2(-1.3, -0.13), Vector2(-1.07, -1.49), Vector2(-0.52, -1.89),
			Vector2(0.91, -1.89), Vector2(1.30, -1.45), Vector2(1.53, -0.13)], Color("b59666"), 0.16)

	func draw_dock() -> void:
		draw_set_transform(Vector2.ZERO, 0.90)
		draw_rect(Rect2(-0.75, 0, 1.5, 6), Color("533e30"))
		for plank in 15:
			var wood := Color("9c7758").lightened(float(plank % 5) * 0.016)
			draw_rect(Rect2(-0.69, plank * 0.39 + 0.02, 1.38, 0.35), wood)
		for x in [-0.73, 0.73]:
			draw_circle(Vector2(x, 5.85), 0.16, Color("553b2b"), true, -1.0, true)


class FieldMarkers extends Node2D:
	var markers: Array[Dictionary] = []
	var units_origin := Vector2.ZERO
	var herbs: Array[AtlasTexture] = []
	var body_art: AtlasTexture
	var beast_remains := {}
	var den_art: AtlasTexture
	var wildlife_sprites: WildlifeSprites

	func _ready() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		for kind in RasterArt.HERB_SPRITES.size():
			var frame := RasterArt.herb_frame(kind)
			# The jade root is still in the ground until it is gathered.
			if kind == 2 and frame != null:
				frame = frame.duplicate() as AtlasTexture
				frame.region.size.y = floorf(frame.region.size.y * 0.54)
			herbs.append(frame)
		body_art = RasterArt.single_frame("res://art/fallen-person.png")
		for species: String in WildlifeSprites.SPECIES:
			beast_remains[species] = RasterArt.single_frame("res://art/fallen-%s.png" % species)
		den_art = RasterArt.single_frame("res://art/animal-den.png")

	func update_visible(items: Array[Dictionary], origin: Vector2) -> void:
		markers = items
		units_origin = origin
		queue_redraw()

	func _draw() -> void:
		for marker in markers:
			var p: Vector2 = marker.point - units_origin
			match marker.type:
				"herb": draw_herb(p, marker.kind, marker.color)
				"loot": draw_loot(p)
				"corpse": draw_corpse(p, marker.get("species", ""))
				"wolf", "bear", "fox":
					if wildlife_sprites == null or not wildlife_sprites.frames.has(marker.type):
						draw_animal(p, marker.type, marker.berserk)
				"den": draw_den(p)

	func draw_sprite(art: AtlasTexture, point: Vector2, width: float, anchor_y: float) -> void:
		var dimensions := art.get_size() * (width / art.get_width())
		draw_texture_rect(art, Rect2(point - dimensions * Vector2(0.5, anchor_y), dimensions), false)

	func draw_herb(p: Vector2, kind: int, color: Color) -> void:
		if herbs[kind] != null:
			draw_sprite(herbs[kind], p, 1.08, 0.88)
			return
		draw_circle(p, 0.39, Color("304638"), true, -1.0, true)
		for dx in [-0.28, 0.0, 0.24]:
			draw_line(p, p + Vector2(dx, -0.52), Color("627139"), 0.08, true)
			draw_circle(p + Vector2(dx, -0.52), 0.12, color, true, -1.0, true)

	func draw_loot(p: Vector2) -> void:
		draw_circle(p - Vector2(0, 0.2), 0.34, Color("b98b51"), true, -1.0, true)
		draw_colored_polygon(PackedVector2Array([p + Vector2(-0.23, -0.66), p + Vector2(0.24, -0.66),
			p + Vector2(0.14, -0.39), p + Vector2(-0.13, -0.39)]), GOLD)
		draw_line(p + Vector2(-0.18, -0.44), p + Vector2(0.17, -0.44), SHADE, 0.08, true)

	func draw_corpse(p: Vector2, species: String) -> void:
		var art: AtlasTexture = beast_remains.get(species) if not species.is_empty() else body_art
		if art != null:
			draw_sprite(art, p, corpse_width(species), 0.53)
			return
		draw_line(p + Vector2(-0.62, 0), p + Vector2(0.35, -0.25), Color("514946"), 0.42, true)
		draw_circle(p + Vector2(0.5, -0.27), 0.24, Color("91817a"), true, -1.0, true)
		draw_line(p + Vector2(-0.48, 0.01), p + Vector2(-0.74, 0.18), Color("a39386"), 0.12, true)

	static func corpse_width(species: String) -> float:
		match species:
			"bear": return 2.7
			"wolf": return 2.05
			"fox": return 1.65
		return 1.95

	func draw_animal(p: Vector2, species: String, berserk: bool) -> void:
		var scales := {"wolf": 1.0, "bear": 1.55, "fox": 0.83}
		var colors := {"wolf": Color("626d77"), "bear": Color("574234"), "fox": Color("a45533")}
		var scale_factor: float = scales[species]
		var fur: Color = colors[species]
		draw_set_transform(p, 0, Vector2.ONE * scale_factor)
		draw_line(Vector2(-0.57, -0.4), Vector2(0.52, -0.45), fur, 0.56, true)
		draw_line(Vector2(-0.57, -0.36), Vector2(-0.6, 0), fur.darkened(0.16), 0.18, true)
		draw_line(Vector2(0.44, -0.36), Vector2(0.51, 0), fur.darkened(0.16), 0.16, true)
		draw_circle(Vector2(0.66, -0.58), 0.28, fur, true, -1.0, true)
		if species == "bear":
			draw_circle(Vector2(0.53, -0.82), 0.12, fur.darkened(0.16), true, -1.0, true)
		else:
			draw_colored_polygon(PackedVector2Array([Vector2(0.45, -0.6), Vector2(0.43, -0.96),
				Vector2(0.68, -0.69)]), fur.darkened(0.16))
			draw_line(Vector2(-0.59, -0.43), Vector2(-1.05, -0.67), fur, 0.16, true)
		var eyes := Color("fb6c56") if berserk else GOLD
		draw_circle(Vector2(0.76, -0.65), 0.075 if berserk else 0.045, eyes, true, -1.0, true)
		draw_set_transform(Vector2.ZERO)

	func draw_den(p: Vector2) -> void:
		if den_art != null:
			draw_sprite(den_art, p, 4.6, 0.84)
			return
		draw_colored_polygon(PackedVector2Array([p + Vector2(-1.5, 0.05), p + Vector2(-0.93, -1.01),
			p + Vector2(-0.19, -1.47), p + Vector2(0.91, -1.25), p + Vector2(1.52, 0.05)]), Color("6b6960"))
		draw_colored_polygon(PackedVector2Array([p + Vector2(-0.69, 0), p + Vector2(-0.55, -0.54),
			p + Vector2(0.05, -0.84), p + Vector2(0.63, -0.56), p + Vector2(0.73, 0)]), SHADE)

class Ridge extends Node2D:
	const SHADED_STONE := Color("394b4f")
	const LIT_STONE := Color("6b7772")
	const BEDROCK := Color("4a5353")
	const TALUS := Color("75786a")
	const SEAM := Color("a5ab99")

	var profile: Array
	var outline: PackedVector2Array
	var crest: PackedVector2Array
	var bounds: Rect2

	func _init(formation: Dictionary, origin: Vector2) -> void:
		profile = formation.profile
		outline = formation.outline
		crest = formation.crest
		bounds = formation.bounds
		position = bounds.position - origin
		name = "MountainRidge"

	func local_points(points: PackedVector2Array) -> PackedVector2Array:
		var shifted := PackedVector2Array()
		for point in points:
			shifted.append(point - bounds.position)
		return shifted

	func _draw() -> void:
		var polygon := local_points(outline)
		draw_colored_polygon(polygon, BEDROCK)
		for index in range(profile.size() - 1):
			var upper: Array = profile[index]
			var lower: Array = profile[index + 1]
			for slope in [0, 2]:
				var light := LIT_STONE if slope == 0 else SHADED_STONE
				var face_tone := light.lerp(TALUS, float((index * 7 + slope) % 4) * 0.065)
				draw_face(upper[1], upper[slope], lower[1], face_tone)
				draw_face(upper[slope], lower[slope], lower[1], face_tone.darkened(0.13))
				for seam in [0.25, 0.52, 0.79]:
					var a: Vector2 = upper[1].lerp(upper[slope], seam)
					var b: Vector2 = lower[1].lerp(lower[slope], seam + 0.04)
					var center := a.lerp(b, 0.53)
					draw_polyline(local_points(PackedVector2Array([a, center + Vector2(0.75, -0.32), b])),
						face_tone.lightened(0.12), 0.25, true)
		draw_gravel()
		var ridge_line := local_points(crest)
		draw_polyline(ridge_line, SHADED_STONE, 0.60, true)
		draw_polyline(ridge_line, SEAM, 0.21, true)
		polygon.append(polygon[0])
		draw_polyline(polygon, Color("313d3b"), 0.24, true)

	func draw_face(a: Vector2, b: Vector2, c: Vector2, color: Color) -> void:
		if absf((b - a).cross(c - a)) > 0.01:
			draw_colored_polygon(local_points(PackedVector2Array([a, b, c])), color)

	func draw_gravel() -> void:
		var random := RandomNumberGenerator.new()
		random.seed = hash(bounds.position)
		for y in range(1, int(bounds.size.y), 2):
			for x in range(1, int(bounds.size.x), 2):
				var point := Vector2(x, y) + Vector2(random.randf_range(-0.9, 0.9), random.randf_range(-0.9, 0.9))
				if not Geometry2D.is_point_in_polygon(point + bounds.position, outline):
					continue
				var size := random.randf_range(0.12, 0.29)
				var stroke := Vector2(size * random.randf_range(1.0, 2.8), size * -0.22)
				var color := SEAM if random.randf() < 0.25 else SHADED_STONE.darkened(0.24)
				draw_line(point - stroke, point + stroke, Color(color, 0.36), size * 0.38, true)


class SurveyMap extends Control:
	const CELL_SIZE := 32.0
	const FOG := Color("111d22")
	const GRID := Color("273a3d")
	const EDGE := Color("71827a")
	const PAPER := Color("1b282c")
	const LAND := Color("6a7e63")
	const PLAYER := Color("9ee8d7")
	const RIDGE_ROCK := Color("575d6b")
	const RIDGE_CREST := Color("aeb7b8")

	var terrain: Terrain
	var town: Town
	var cells: Dictionary = {}
	var hero := Vector2.ZERO
	var chart := Rect2()
	var units_origin := Vector2.ZERO
	var map_scale := 1.0
	var close := Button.new()

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		close.text = "Закрыть · Esc"
		close.focus_mode = Control.FOCUS_NONE
		close.pressed.connect(hide)
		add_child(close)
		resized.connect(fit)

	func fit() -> void:
		var close_size := close.get_minimum_size()
		close.position = Vector2(size.x - close_size.x - 16, 13)
		chart = Rect2(16, 56, size.x - 32, size.y - 113)
		queue_redraw()

	func set_view(generator: Terrain, region_town: Town, revealed: Dictionary, point: Vector2) -> void:
		terrain = generator
		town = region_town
		cells = revealed
		hero = point
		queue_redraw()

	func map_point(point: Vector2) -> Vector2:
		return chart.get_center() + (point - units_origin) * map_scale

	func surveyed(point: Vector2) -> bool:
		return cells.has(Vector2i((point / CELL_SIZE).floor()))

	func _draw() -> void:
		if terrain == null or not chart.has_area():
			return
		var font := ThemeDB.fallback_font
		draw_rect(Rect2(Vector2.ZERO, size), PAPER)
		draw_rect(Rect2(Vector2.ZERO, size).grow(-0.5), EDGE, false)
		draw_string(font, Vector2(16, 34), "Карта местности", HORIZONTAL_ALIGNMENT_LEFT, -1, 23, INK)
		draw_rect(chart, FOG)
		var explored := Rect2(hero, Vector2.ZERO)
		if town != null:
			explored = explored.expand(town.portals[0]).expand(town.portals[1])
		var survey_bounds := explored.grow(180)
		units_origin = survey_bounds.get_center()
		map_scale = minf(chart.size.x / survey_bounds.size.x, chart.size.y / survey_bounds.size.y)
		for offset in range(32, int(chart.size.x), 32):
			var x := chart.position.x + offset
			draw_line(Vector2(x, chart.position.y), Vector2(x, chart.end.y), GRID)
		for offset in range(32, int(chart.size.y), 32):
			var y := chart.position.y + offset
			draw_line(Vector2(chart.position.x, y), Vector2(chart.end.x, y), GRID)
		for cell: Vector2i in cells:
			var origin := Vector2(cell) * CELL_SIZE
			var tile := Rect2(map_point(origin), Vector2.ONE * CELL_SIZE * map_scale).intersection(chart)
			if tile.has_area():
				var midpoint := origin + Vector2.ONE * CELL_SIZE * 0.5
				var on_land := Geometry2D.is_point_in_polygon(midpoint, terrain.coast)
				var tint := LAND if on_land else WATER
				draw_rect(tile, tint.lightened(float(terrain.tile_hash(cell) & 7) * 0.008))
				draw_rect(tile, tint.darkened(0.22), false)
				if terrain.streams != null:
					draw_streams_in_cell(tile)
				if town != null:
					draw_ridges_in_cell(tile)
		if town != null:
			draw_town_routes()
			draw_discovered_towns(font)
		var player := map_point(hero)
		draw_circle(player, 8, FOG, true, -1.0, true)
		draw_circle(player, 5, PLAYER, true, -1.0, true)
		draw_arc(player, 10, 0, TAU, 24, PLAYER, 1.0, true)
		draw_rect(chart, EDGE, false)
		draw_string(font, chart.position + Vector2(12, 21), "С", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)
		draw_circle(Vector2(22, size.y - 31), 4, PLAYER, true, -1.0, true)
		draw_string(font, Vector2(34, size.y - 26), "Ты здесь", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)
		draw_rect(Rect2(113, size.y - 36, 11, 11), FOG)
		draw_rect(Rect2(113, size.y - 36, 11, 11), EDGE, false)
		draw_string(font, Vector2(132, size.y - 26), "Не исследовано", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)
		draw_rect(Rect2(263, size.y - 36, 11, 11), RIDGE_ROCK)
		draw_line(Vector2(265, size.y - 27), Vector2(272, size.y - 34), RIDGE_CREST)
		draw_string(font, Vector2(282, size.y - 26), "Хребет", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)
		var scale_gap := 200.0 * map_scale
		var legend_right := Vector2(size.x - 17, size.y - 31)
		draw_line(legend_right - Vector2(scale_gap, 0), legend_right, GOLD, 2)
		draw_string(font, legend_right - Vector2(scale_gap, 6), "200 м", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, INK)

	func draw_ridges_in_cell(tile: Rect2) -> void:
		var cell := Rect2(units_origin + (tile.position - chart.get_center()) / map_scale, tile.size / map_scale)
		var corners := PackedVector2Array([cell.position, Vector2(cell.end.x, cell.position.y),
			cell.end, Vector2(cell.position.x, cell.end.y)])
		for ridge in town.ridges:
			var bounds: Rect2 = ridge.bounds
			if not bounds.intersects(cell):
				continue
			for piece in Geometry2D.intersect_polygons(ridge.outline, corners):
				draw_colored_polygon(map_points(piece), RIDGE_ROCK)
			for piece in Geometry2D.intersect_polyline_with_polygon(ridge.crest, corners):
				draw_polyline(map_points(piece), RIDGE_CREST, 1.0, true)

	func draw_streams_in_cell(tile: Rect2) -> void:
		var cell := Rect2(units_origin + (tile.position - chart.get_center()) / map_scale, tile.size / map_scale)
		var corners := PackedVector2Array([cell.position, Vector2(cell.end.x, cell.position.y),
			cell.end, Vector2(cell.position.x, cell.end.y)])
		for course in terrain.streams.courses:
			if not course.bounds.intersects(cell):
				continue
			for piece in Geometry2D.intersect_polyline_with_polygon(course.centerline, corners):
				draw_polyline(map_points(piece), WATER.lightened(0.12), maxf(1.0, 4.0 * map_scale), true)

	func map_points(points: PackedVector2Array) -> PackedVector2Array:
		var mapped := PackedVector2Array()
		for point in points:
			mapped.append(map_point(point))
		return mapped

	func draw_town_routes() -> void:
		for street in town.streets:
			for i in range(street.size() - 1):
				var segment_length := street[i].distance_to(street[i + 1])
				var samples := maxi(1, ceili(segment_length / 10.0))
				for step in samples:
					var a := street[i].lerp(street[i + 1], float(step) / samples)
					var b := street[i].lerp(street[i + 1], float(step + 1) / samples)
					if surveyed(a) and surveyed(b) and chart.has_point(map_point(a)) and chart.has_point(map_point(b)):
						draw_line(map_point(a), map_point(b), GOLD, 1.15, true)

	func draw_discovered_towns(font: Font) -> void:
		for city in town.city_areas.size():
			var point := town.portals[city]
			if not surveyed(point) or not chart.has_point(map_point(point)):
				continue
			var p := map_point(point)
			var accent: Color = Town.CITY_COLORS[city]
			draw_circle(p, 4, accent, true, -1.0, true)
			var width := font.get_string_size(Town.CITY_NAMES[city], HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			var label := Vector2(minf(p.x + 14, chart.end.x - width - 8), p.y + 5)
			draw_string_outline(font, label, Town.CITY_NAMES[city], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, FOG)
			draw_string(font, label, Town.CITY_NAMES[city], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)
