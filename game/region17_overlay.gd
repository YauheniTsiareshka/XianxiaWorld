extends RefCounted

const Mines = preload("res://metal_mines.gd")
const MineArt = preload("res://mine_art.gd")
const Factions = preload("res://regional_factions.gd")
const Mountains = preload("res://mountain_sites.gd")
const Landscape = preload("res://crane_landscape.gd")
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
			&"sect_court": draw_sect_court()
			&"crimson_court": draw_crimson_court()
			&"herb_bed": draw_herb_bed()
			&"arena": draw_arena()
			&"pagoda": draw_pagoda()
			&"boat": draw_boat()
			&"dock": draw_dock()

	func polygon(vertices: Array, color: Color) -> void:
		draw_colored_polygon(PackedVector2Array(vertices), color)

	func line(points: Array, color: Color, width: float) -> void:
		draw_polyline(PackedVector2Array(points), color, width, true)

	func draw_herb_bed() -> void:
		var bed := Rect2(-extent * 0.5, extent)
		draw_rect(bed.grow(0.18), Color("9b784d"))
		draw_rect(bed, Color("685139"))
		for i in 5:
			var y := (i - 2) * 0.42
			line([Vector2(bed.position.x, y), Vector2(bed.end.x, y)], Color("866544"), 0.19)
		for x in [-1, 1]:
			for y in [-1, 1]:
				draw_circle(Vector2(x, y) * extent * 0.5, 0.14, Color("c29b63"))
		for i in 15:
			var at := Vector2(i - 7, 1.08)
			line([at, at + Vector2(0.06, -0.22)], accent, 0.08)

	func draw_sect_court() -> void:
		if art != null:
			draw_texture_rect(art, Rect2(-extent * 0.5, extent), false)
		else:
			draw_circle(Vector2.ZERO, Town.COURT_RADIUS, accent)

	func draw_crimson_court() -> void:
		draw_circle(Vector2.ZERO, 5.2, Color("2a1c29"), true, -1, true)
		draw_circle(Vector2.ZERO, 4.9, Color("63303b"), true, -1, true)
		for radius in [4.93, 4.65, 3.9, 1.15]:
			draw_arc(Vector2.ZERO, radius, 0, TAU, 96, accent, 0.065, true)
		var star := PackedVector2Array()
		for i in 16:
			var axis := Vector2.from_angle(i * TAU / 16)
			star.append(axis * (3.85 if i % 2 == 0 else 1.65))
			draw_circle(axis * 4.28, 0.09, accent)
		draw_colored_polygon(star, Color("ad3741"))
		star.append(star[0])
		draw_polyline(star, accent, 0.06, true)
		draw_circle(Vector2.ZERO, 0.75, Color("ffc479"), true, -1, true)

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
	var ruins_art: AtlasTexture
	var sect_art: AtlasTexture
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
		ruins_art = RasterArt.single_frame("res://art/road-ruins.png")
		sect_art = RasterArt.single_frame("res://art/three-branches.png")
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
				"life_tree":
					draw_longevity_tree(p, marker.ripe)
					if marker.holder >= 0 or marker.contested:
						draw_watch_banner(p + Vector2(2.4,0.5),marker.holder,marker.contested)
				"ginseng":
					draw_circle(p, 0.9, Color("f7df782d"))
					for d in [Vector2(-0.55,-0.46), Vector2(0,-0.83), Vector2(0.55,-0.46)]:
						draw_line(p, p + d, Color("396045"), 0.13)
						draw_circle(p + d, 0.25, Color("7fc276"))
						draw_circle(p + d + Vector2.UP * 0.12, 0.14, Color("ff775c"))
					draw_circle(p + Vector2.UP * 1.3, 0.10, GOLD)
				"mine": MineArt.draw(self, p, marker.color, marker.left > 0)
				"herb": draw_herb(p, marker.kind, marker.color)
				"loot": draw_loot(p)
				"sect":
					if sect_art != null:
						draw_sprite(sect_art, p, 23.0, 0.96)
				"ruins":
					if ruins_art != null:
						draw_sprite(ruins_art, p, 8.5, 0.79)
				"corpse":
					if marker.get("disciple", false) and marker.lootable:
						var seal := p + Vector2(1.18, -0.5)
						draw_circle(seal, 0.52, Color(GOLD, 0.24))
						draw_colored_polygon(PackedVector2Array([seal + Vector2.UP * 0.39, seal + Vector2.RIGHT * 0.21,
							seal + Vector2.DOWN * 0.39, seal + Vector2.LEFT * 0.21]), Color("ffdf80"))
						draw_circle(seal, 0.09, Color.WHITE)
					draw_corpse(p, marker.get("species", ""))
				"wolf", "bear", "fox":
					if wildlife_sprites == null or not wildlife_sprites.frames.has(marker.type):
						draw_animal(p, marker.type, marker.berserk)
				"den": draw_den(p)

	func draw_watch_banner(p: Vector2, holder: int, contested: bool) -> void:
		var top := p + Vector2.UP * 3.6
		draw_line(p,top,Color("503625"),0.22)
		draw_line(p,top,GOLD,0.09)
		draw_circle(top,0.16,Color("ffe590"))
		var cloth := PackedVector2Array([top + Vector2(0,-0.01), top + Vector2(1.86,0.14),
			top + Vector2(1.46,0.8),top + Vector2(1.86,1.43),top + Vector2(0,1.28),top + Vector2(0,-0.01)])
		var color := Color("a42341") if holder == Factions.CRIMSON else Color("096864")
		draw_colored_polygon(cloth, color if holder >= 0 else SHADE)
		draw_polyline(cloth,GOLD,0.1)
		var center := top + Vector2(0.8,0.72)
		if contested:
			for dx in [-0.38,0.38]:
				draw_line(center + Vector2(dx,-0.38),center + Vector2(-dx,0.38),Color.WHITE,0.16)
		elif holder == Factions.CRIMSON:
			draw_circle(center,0.32,Color("ffe597"))
		else:
			for dx in [-0.36,0.0,0.36]:
				draw_line(center + Vector2.DOWN * 0.37,center + Vector2(dx,-0.36),Color("fff3bf"),0.13)

	func draw_longevity_tree(p: Vector2, ripe: bool) -> void:
		draw_circle(p, 1.15, Color("29443555"))
		var fork := p + Vector2(-0.3,-1.7)
		draw_line(p, fork, Color("704535"), 0.62)
		draw_line(p + Vector2.RIGHT * 0.1, fork, Color("b88653"), 0.19)
		for d in [Vector2(-1.45,-2.3), Vector2(1.38,-2.64), Vector2(0.18,-3.85), Vector2(-0.12,-2.9)]:
			draw_line(fork, p + d, Color("674739"), 0.31)
			draw_circle(p + d, 1.29, Color("23564e"))
			draw_circle(p + d + Vector2.UP * 0.32, 1.12, Color("408c75"))
			draw_circle(p + d + Vector2(-0.32,-0.69), 0.69, Color("82b564"))
		if ripe:
			var fruit := p + Vector2(0.65,-1.65)
			draw_circle(fruit, 0.95, Color("ffe56946"))
			draw_circle(fruit, 0.42, Color("e68240"))
			draw_circle(fruit + Vector2.UP * 0.1, 0.32, Color("ffe389"))
			draw_circle(fruit + Vector2(-0.12,-0.20), 0.12, Color.WHITE)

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
	const SHEET := "res://art/crane-ridges.png"
	static var atlas: Array[AtlasTexture] = []
	var art: Array[AtlasTexture]
	var bounds: Rect2
	var outline := PackedVector2Array()
	var crest := PackedVector2Array()
	var north := false

	func _init(formation: Dictionary, origin: Vector2) -> void:
		if atlas.is_empty():
			var sheet := RasterArt.read_png(SHEET)
			if sheet != null:
				# The clear gutter runs slightly below the middle of the sheet.
				atlas = RasterArt.cut_sheet(sheet, 2, [0, 664, sheet.get_height()])
		art = atlas
		bounds = formation.bounds
		north = formation.name == Town.RIDGE_NAMES[1]
		for point in formation.outline:
			outline.append(point - bounds.position)
		for point in formation.crest:
			crest.append(point - bounds.position)
		position = bounds.position - origin
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		name = "MountainRidge"

	func _draw() -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(bounds.position)
		var edge := outline.duplicate()
		edge.append(outline[0])
		draw_colored_polygon(outline, Color("364339"))
		if art.is_empty():
			return
		var faces := []
		draw_foothills(rng)
		for i in range(crest.size() - 1):
			var a := crest[i]
			var b := crest[i + 1]
			var mass := rng.randf_range(24.0, 32.0) if north else rng.randf_range(19.0, 24.0)
			for t in [0.30, 0.87]:
				var peak := a.lerp(b, t)
				var scale_factor := clampf(minf(peak.y, bounds.size.y - peak.y) / 22.0, 0.22, 1.0)
				var width := mass * scale_factor
				var foot := peak + Vector2(-width * 0.10, width * 0.46)
				var h := width * rng.randf_range(1.0, 1.32)
				faces.append([foot, Vector2(width * 1.26, h), rng.randi_range(0, 1), 1.0])
		for i in outline.size():
			var a := edge[i]
			var b := edge[i + 1]
			var inward := (b - a).normalized().orthogonal()
			if not Geometry2D.is_point_in_polygon(a.lerp(b, 0.5) + inward, outline):
				inward = -inward
			var distance := a.distance_to(b)
			var cursor := rng.randf_range(0, 1.0)
			while cursor < distance:
				var point := a.lerp(b, cursor / distance)
				var foot := point + inward * rng.randf_range(0.7, 1.5)
				var width := rng.randf_range(8.0, 16.0) * clampf(minf(point.y, bounds.size.y - point.y) / 13.0, 0.25, 1.0)
				var face := 2 if rng.randf() < (0.18 if north else 0.48) else rng.randi_range(0, 1)
				var height := width * rng.randf_range(0.70, 1.18)
				var base := foot + inward * width * 0.43 + Vector2.DOWN * height * 0.26
				faces.append([base, Vector2(width, height), face, rng.randf_range(0.76, 1.0)])
				cursor += width * 0.53
			cursor = 0.0
			while cursor < distance:
				var point := a.lerp(b, cursor / distance)
				var width := rng.randf_range(2.5, 6.5)
				var foot := point + inward * width * 0.27 + Vector2.DOWN * width * 0.28
				faces.append([foot, Vector2(width, width * rng.randf_range(0.43, 0.74)), 3, rng.randf_range(0.68, 0.90)])
				if rng.randf() < 0.74:
					var cluster := point - inward * rng.randf_range(0.1, 0.72)
					faces.append([cluster, Vector2(1.0, 0.63) * rng.randf_range(0.48, 1.72), 3, 0.79])
				cursor += width * rng.randf_range(0.36, 0.60)
		faces.sort_custom(func(a, b): return a[0].y < b[0].y)
		for face in faces:
			var size: Vector2 = face[1]
			var foot: Vector2 = face[0]
			var box := Rect2(foot - size * Vector2(0.5, 0.91), size)
			var tint := Color("c9dded") if north else Color("fff7dc")
			if rng.randf() < 0.36:
				box.size.x = -size.x
			if face[2] == 3:
				var shadow := Rect2(box.position + size * Vector2(0.07, 0.09), box.size)
				draw_texture_rect(art[3], shadow, false, Color("0d192380"))
			draw_texture_rect(art[face[2]], box, false, tint.darkened(1.0 - face[3]))

	# Small, darker formations in the hollows between the main summits.
	func draw_foothills(rng: RandomNumberGenerator) -> void:
		for y in range(3, ceili(bounds.size.y), 4):
			for x in range(2, ceili(bounds.size.x), 5):
				var center := Vector2(x, y) + Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1))
				if not Geometry2D.is_point_in_polygon(center, outline):
					continue
				var radius := 8.0
				for i in outline.size():
					var closest := Geometry2D.get_closest_point_to_segment(center, outline[i - 1], outline[i])
					radius = minf(radius, center.distance_to(closest))
				var extent := Vector2(2.15, 1.85) * maxf(1.6, radius)
				var stone := rng.randi_range(1, 3)
				var tone := Color("778595") if north else Color("8a9380")
				draw_texture_rect(art[stone], Rect2(center - extent * 0.5, extent), false, tone)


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
	var settlements:Array=[]
	var band_sites:Array=[]
	var cells: Dictionary = {}
	var deposits: Mines
	var hero := Vector2.ZERO
	var chart := Rect2()
	var units_origin := Vector2.ZERO
	var map_scale := 1.0
	var close := Button.new()
	var zoom := Button.new()
	var local_view := false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		close.text = "Закрыть · Esc"
		close.focus_mode = Control.FOCUS_NONE
		close.pressed.connect(hide)
		add_child(close)
		zoom.name = "LocalMap"
		zoom.focus_mode = Control.FOCUS_NONE
		zoom.pressed.connect(toggle_zoom)
		add_child(zoom)
		resized.connect(fit)

	func toggle_zoom() -> void:
		local_view = not local_view
		fit()

	func fit() -> void:
		var close_size := close.get_minimum_size()
		close.position = Vector2(size.x - close_size.x - 16, 13)
		zoom.text = "Вся область" if local_view else "Приблизить"
		zoom.reset_size()
		zoom.position = Vector2(close.position.x - zoom.size.x - 10, 13)
		chart = Rect2(16, 56, size.x - 32, size.y - 113)
		if local_view:
			chart.size.x -= 218
		queue_redraw()

	func set_view(generator: Terrain, region_town: Town, revealed: Dictionary, point: Vector2, mines: Mines = null, villages: Array=[], bands: Array=[]) -> void:
		band_sites=bands
		settlements=villages
		deposits = mines
		terrain = generator
		town = region_town
		cells = revealed
		hero = point
		queue_redraw()

	func map_point(point: Vector2) -> Vector2:
		return chart.get_center() + (point - units_origin) * map_scale

	func surveyed(point: Vector2) -> bool:
		return cells.has(Vector2i((point / CELL_SIZE).floor()))

	func local_landmarks() -> Dictionary:
		var places := {}
		if town == null:
			return places
		var nearby := Rect2(hero - Vector2.ONE * 70, Vector2.ONE * 140)
		for i in Mountains.DOORS.size():
			var door: Vector2 = Mountains.DOORS[i]
			if surveyed(door) and nearby.has_point(door):
				places[Mountains.NAMES[i]] = door
		for spring: Vector2 in Mountains.FALLS:
			if surveyed(spring) and nearby.has_point(spring):
				places["Водопад"] = spring
		for i in Mines.POINTS.size():
			var mine: Vector2 = Mines.POINTS[i]
			if nearby.has_point(mine) and surveyed(mine):
				places["Шахта · "+(deposits.title(i) if deposits != null else Mines.TITLES[i])] = mine
		for place in Town.RUIN_SITES:
			if surveyed(place) and nearby.has_point(place):
				places[Town.RUIN_SITES[place]] = place
		for v in settlements:
			if surveyed(v.point) and nearby.has_point(v.point):
				places["%s · жителей %d"%[v.name,v.members.size()+v.locals.size()]]=v.point
		for village in Town.HAMLETS:
			if surveyed(village.point) and nearby.has_point(village.point):
				places[village.name + " · " + village.specialty] = village.point
		for place in Town.SCHOOL_MARKERS:
			if surveyed(place) and nearby.has_point(place):
				places[Town.SCHOOL_MARKERS[place]] = place
		if surveyed(Town.VILLAGE) and nearby.has_point(Town.VILLAGE):
			places[Town.VILLAGE_NAME] = Town.VILLAGE
		for site in Landscape.SITES:
			if nearby.has_point(site.point) and surveyed(site.point):
				places[site.name] = site.point
		for building in town.buildings:
			var point: Vector2 = building.foot
			if surveyed(point) and nearby.has_point(point):
				places[building.name] = point
		for city in town.portals.size():
			var sites := {"Портал": town.portals[city], "Арена": town.arenas[city].get_center(), "Площадь журавля": town.statues[city]}
			for label in sites:
				var point: Vector2 = sites[label]
				if surveyed(point) and nearby.has_point(point):
					places[label] = point
		return places

	func marker_position(anchor: Vector2, occupied: PackedVector2Array) -> Vector2:
		for ring in range(3):
			for i in maxi(1, ring * 8):
				var angle := TAU * i / maxi(1, ring * 8)
				var candidate := anchor + Vector2.UP.rotated(angle) * (22 * ring)
				if not chart.grow(-10).has_point(candidate):
					continue
				var free := true
				for other in occupied:
					if candidate.distance_squared_to(other) < 21 * 21:
						free = false
						break
				if free:
					return candidate
		return anchor

	func draw_local_landmarks(font: Font) -> void:
		var places := local_landmarks()
		var origin := Vector2(chart.end.x + 14, chart.position.y + 20)
		draw_string(font, origin, "Окрестности", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, GOLD)
		if places.is_empty():
			draw_string(font, origin + Vector2(0, 27), "Места ещё не открыты", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)
		var index := 0
		var row := minf(26, (chart.size.y - 48) / maxi(1, places.size()))
		var occupied := PackedVector2Array([map_point(hero)])
		for label in places:
			index += 1
			var anchor := map_point(places[label])
			var point := marker_position(anchor, occupied)
			occupied.append(point)
			var marker := str(index)
			if point != anchor:
				draw_line(anchor, point, GOLD, 1.5, true)
			draw_circle(point, 10, FOG, true, -1, true)
			draw_circle(point, 8, GOLD, true, -1, true)
			draw_string(font, point + Vector2(-9, 4), marker, HORIZONTAL_ALIGNMENT_CENTER, 18, 12, FOG)
			var line := origin + Vector2(0, row * index)
			draw_string(font, line, marker, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, GOLD)
			draw_string(font, line + Vector2(23, 0), label, HORIZONTAL_ALIGNMENT_LEFT, 185, 13, INK)
		draw_string(font, Vector2(origin.x, chart.end.y - 4), "%.3f / %.3f км" % [hero.x / 1000, hero.y / 1000], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, PLAYER)

	func _draw() -> void:
		if terrain == null or not chart.has_area():
			return
		var font := ThemeDB.fallback_font
		draw_rect(Rect2(Vector2.ZERO, size), PAPER)
		draw_rect(Rect2(Vector2.ZERO, size).grow(-0.5), EDGE, false)
		draw_string(font, Vector2(16, 34), Town.REGION_NAME if town != null else "Карта местности", HORIZONTAL_ALIGNMENT_LEFT, -1, 23, INK)
		draw_rect(chart, FOG)
		var explored := Rect2(hero, Vector2.ZERO)
		if town != null:
			for portal in town.portals:
				explored = explored.expand(portal)
		var survey_bounds := explored.grow(180)
		if local_view:
			survey_bounds = Rect2(hero - Vector2.ONE * 76, Vector2.ONE * 152)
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
			for mine: Vector2 in Mines.POINTS:
				if surveyed(mine) and chart.has_point(map_point(mine)):
					draw_mountain_symbol(map_point(mine),true)
			if local_view:
				draw_local_landmarks(font)
			else:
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
		var scale_meters := 20 if local_view else 200
		var scale_gap := scale_meters * map_scale
		var legend_right := Vector2(size.x - 17, size.y - 31)
		if not local_view and legend_right.x - scale_gap > 555:
			draw_mountain_symbol(Vector2(358, size.y - 31), true)
			draw_string(font, Vector2(370, size.y - 26), "Пещера", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)
			draw_mountain_symbol(Vector2(453, size.y - 31), false)
			draw_string(font, Vector2(465, size.y - 26), "Водопад", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)
		if not local_view and legend_right.x - scale_gap > 660:
			draw_landmark_symbol(Vector2(557, size.y - 31))
			draw_string(font, Vector2(569, size.y - 26), "Ориентир", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)
		draw_line(legend_right - Vector2(scale_gap, 0), legend_right, GOLD, 2)
		draw_string(font, legend_right - Vector2(scale_gap, 6), "%d м" % scale_meters, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, INK)

	func draw_ridge_piece(piece: PackedVector2Array, tint: Color) -> void:
		# Triangulate in local metres before scaling small clipped slopes to the map.
		var anchor := piece[0]
		var local := PackedVector2Array()
		for point in piece:
			local.append(point - anchor)
		draw_set_transform(map_point(anchor), 0.0, Vector2.ONE * map_scale)
		draw_colored_polygon(local, tint)
		draw_set_transform(Vector2.ZERO)

	func draw_ridges_in_cell(tile: Rect2) -> void:
		var cell := Rect2(units_origin + (tile.position - chart.get_center()) / map_scale, tile.size / map_scale)
		var corners := PackedVector2Array([cell.position, Vector2(cell.end.x, cell.position.y),
			cell.end, Vector2(cell.position.x, cell.end.y)])
		for ridge in town.ridges:
			var bounds: Rect2 = ridge.bounds
			if not bounds.intersects(cell):
				continue
			for piece in Geometry2D.intersect_polygons(ridge.outline, corners):
				draw_ridge_piece(piece, RIDGE_ROCK)
			# Nested contours follow the actual two slopes and stop at the fog boundary.
			for level in [0.64, 0.30]:
				var band := PackedVector2Array()
				var rows: Array = ridge.profile
				for row in rows:
					band.append(row[1].lerp(row[0], level))
				for i in range(rows.size() - 2, 0, -1):
					band.append(rows[i][1].lerp(rows[i][2], level))
				for piece in Geometry2D.intersect_polygons(band, corners):
					draw_ridge_piece(piece, Color("697883") if level > 0.5 else Color("84939a"))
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

	func draw_mountain_symbol(mark: Vector2, entrance: bool) -> void:
		draw_circle(mark, 4.0, FOG)
		if entrance:
			draw_arc(mark + Vector2.DOWN, 3.0, PI, TAU, 9, GOLD, 2.0, true)
		else:
			draw_circle(mark, 2.6, Color("7ce3f2"))

	func draw_landmark_symbol(p: Vector2) -> void:
		var diamond := PackedVector2Array([p + Vector2.UP * 5, p + Vector2.RIGHT * 4,
			p + Vector2.DOWN * 5, p + Vector2.LEFT * 4, p + Vector2.UP * 5])
		draw_polyline(diamond, FOG, 3.0, true)
		draw_colored_polygon(diamond.slice(0, 4), GOLD)
		draw_circle(p, 1.5, FOG)

	func _get_tooltip(at_position: Vector2) -> String:
		if not local_view and town != null:
			var nearby_mines := PackedStringArray()
			for i in Mines.POINTS.size():
				if surveyed(Mines.POINTS[i]) and at_position.distance_to(map_point(Mines.POINTS[i])) < 9.0:
					nearby_mines.append("Шахта · "+(deposits.title(i) if deposits != null else Mines.TITLES[i]))
			if not nearby_mines.is_empty():
				return "\n".join(nearby_mines)
			for site in Landscape.SITES:
				var mark := map_point(site.point)
				if surveyed(site.point) and chart.grow(-6).has_point(mark) and at_position.distance_to(mark) <= 7:
					return site.name
		return ""

	func draw_discovered_towns(font: Font) -> void:
		for site in Landscape.SITES:
			var mark := map_point(site.point)
			if surveyed(site.point) and chart.grow(-6).has_point(mark):
				draw_landmark_symbol(mark)
		for point: Vector2 in Mountains.DOORS + Mountains.FALLS:
			var mark := map_point(point)
			if not surveyed(point) or not chart.has_point(mark):
				continue
			draw_mountain_symbol(mark, point in Mountains.DOORS)
		var labels := Town.SCHOOL_MARKERS.duplicate()
		labels.merge(Town.RUIN_SITES)
		labels[preload("res://ancient_routes.gd").CRANE_EXIT]="Выход · Забытый храм"
		labels[Town.ANCIENT_RING]="Вход · Уединённая поляна"
		labels[Town.VILLAGE] = Town.VILLAGE_NAME
		for village in Town.HAMLETS:
			labels[village.point] = village.name + " · " + village.specialty
		for v in settlements:
			labels[v.point]=preload("res://regional_domains.gd").title(v)+" · %d"%(v.members.size()+v.locals.size())
			if v.owner:labels[v.point]+=" · шайка №%d"%v.owner
		for g in band_sites:
			if g.get("fort",0):labels[g.camp]="Крепость · %s · стены %d/3"%[g.name,g.wall]
		for place: Vector2 in labels:
			var spot := map_point(place)
			if not surveyed(place) or not chart.has_point(spot):
				continue
			var title: String = labels[place]
			var width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
			var offset := 19.0 if place in Town.RUIN_SITES else -10.0
			var at := Vector2(clampf(spot.x - width * 0.5, chart.position.x, chart.end.x - width), clampf(spot.y + offset, chart.position.y + 14, chart.end.y - 2))
			var color := GOLD if place in Town.RUIN_SITES else Color("87ceb3")
			draw_circle(spot, 3.5, Color("ff7082") if place == Town.CRIMSON_COURT else color)
			draw_string_outline(font, at, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, FOG)
			draw_string(font, at, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK)
		for city in town.city_areas.size():
			var point := town.portals[city]
			if not surveyed(point) or not chart.has_point(map_point(point)):
				continue
			var p := map_point(point)
			var accent: Color = Town.CITY_COLORS[city]
			draw_circle(p, 4, accent, true, -1.0, true)
			var width := font.get_string_size(Town.CITY_NAMES[city], HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			var specialty: String = Town.Roster.CITIES[city].get("specialty","")
			var block := maxf(width,font.get_string_size(specialty,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x)
			var label := Vector2(maxf(chart.position.x+3,minf(p.x+14,chart.end.x-block-8)),clampf(p.y+5,chart.position.y+15,chart.end.y-22))
			if not specialty.is_empty():
				var detail := label + Vector2(0,17)
				draw_string_outline(font,detail,specialty,HORIZONTAL_ALIGNMENT_LEFT,-1,13,4,FOG)
				draw_string(font,detail,specialty,HORIZONTAL_ALIGNMENT_LEFT,-1,13,GOLD)
			draw_string_outline(font, label, Town.CITY_NAMES[city], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, FOG)
			draw_string(font, label, Town.CITY_NAMES[city], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)
