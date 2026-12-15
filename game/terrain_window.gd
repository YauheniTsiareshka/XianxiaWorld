extends RefCounted

const Terrain = preload("res://terrain_generator.gd")
const Tiles = preload("res://terrain_tiles.gd")
const Town = preload("res://region17_town.gd")
const LAND_CHANNELS := {Terrain.Ground.BEACH: 0, Terrain.Ground.PLAINS: 1, Terrain.Ground.TROPICS: 2}

class Cell:
	var value: int
	var material: int
	var street := false
	var cobblestone := false

# Cache only the painted rectangle and the one-cell shader border. TileMap
# coordinates stay relative to the original anchor during continuous walking.
var chunks := {}
var anchor := Vector2i.ZERO
var counts := {}
var shore: Image
var land: Image

func value_at(tile: Vector2i, terrain: Terrain) -> int:
	var key := Terrain.chunk_coordinate(tile)
	if chunks.has(key) and chunks[key].has(tile):
		return chunks[key][tile].value
	return terrain.generate_area(tile, Vector2i.ONE)[0]

# Non-overlapping strips of outer not covered by the other rectangle.
static func strips(outer: Rect2i, other: Rect2i) -> Array[Rect2i]:
	var result: Array[Rect2i] = []
	if not outer.has_area():
		return result
	var shared := outer.intersection(other)
	if not shared.has_area():
		result.append(outer)
		return result
	if outer.position.y < shared.position.y:
		result.append(Rect2i(outer.position, Vector2i(outer.size.x, shared.position.y - outer.position.y)))
	if shared.end.y < outer.end.y:
		result.append(Rect2i(outer.position.x, shared.end.y, outer.size.x, outer.end.y - shared.end.y))
	if outer.position.x < shared.position.x:
		result.append(Rect2i(outer.position.x, shared.position.y, shared.position.x - outer.position.x, shared.size.y))
	if shared.end.x < outer.end.x:
		result.append(Rect2i(shared.end.x, shared.position.y, outer.end.x - shared.end.x, shared.size.y))
	return result

static func shifted(source: Image, old: Rect2i, area: Rect2i) -> Image:
	var image := Image.create_empty(area.size.x, area.size.y, false, Image.FORMAT_RGB8)
	var overlap := area.intersection(old)
	if overlap.has_area():
		image.blit_rect(source, Rect2i(overlap.position - old.position, overlap.size), overlap.position - area.position)
	return image

func sample_strip(rect: Rect2i, origin: Vector2i, terrain: Terrain, town: Town, paving: bool) -> void:
	var values := terrain.generate_area(rect.position, rect.size)
	for y in rect.size.y:
		for x in rect.size.x:
			var tile := rect.position + Vector2i(x, y)
			var key := Terrain.chunk_coordinate(tile)
			if not chunks.has(key):
				chunks[key] = {}
			var cell := Cell.new()
			chunks[key][tile] = cell
			cell.value = values[y * rect.size.x + x]
			@warning_ignore("integer_division")
			cell.material = cell.value / Terrain.VARIANTS
			if town != null and cell.material >= Terrain.Ground.BEACH:
				var point := Vector2(tile) + Vector2(0.5, 0.5)
				cell.cobblestone = paving and town.city_at(point) >= 0
				cell.street = town.is_street(point) if cell.cobblestone else town.paved_at(point)
				if cell.street and not cell.cobblestone:
					cell.material = Terrain.Ground.BEACH
			var material := -1 if cell.cobblestone else cell.material
			counts[material] = counts.get(material, 0) + 1
			var solid := cell.material >= Terrain.Ground.BEACH
			var wet := cell.material == Terrain.Ground.WET_SAND
			var shallow := cell.material == Terrain.Ground.SHALLOW_WATER
			shore.set_pixelv(tile - origin, Color(float(solid), float(solid and not wet), float(shallow)))
			var channel: int = LAND_CHANNELS.get(material, -1)
			if channel >= 0:
				var color := Color.BLACK
				color[channel] = 1.0
				land.set_pixelv(tile - origin, color)

func discard_strip(rect: Rect2i) -> void:
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var tile := Vector2i(x, y)
			var key := Terrain.chunk_coordinate(tile)
			var cell: Cell = chunks[key][tile]
			var material := -1 if cell.cobblestone else cell.material
			counts[material] -= 1
			if counts[material] == 0:
				counts.erase(material)
			chunks[key].erase(tile)
			if chunks[key].is_empty():
				chunks.erase(key)

func paint(terrain: Terrain, town: Town, ground: TileMapLayer, features: TileMapLayer, bounds: Rect2i, previous: Rect2i) -> bool:
	var padded := bounds.grow(1)
	var old := Rect2i()
	if previous.has_area():
		old = previous.grow(1)
		for strip in strips(previous, bounds):
			for y in range(strip.position.y, strip.end.y):
				for x in range(strip.position.x, strip.end.x):
					var local := Vector2i(x, y) - anchor
					ground.erase_cell(local)
					features.erase_cell(local)
		for strip in strips(old, padded):
			discard_strip(strip)
	else:
		anchor = bounds.position
		ground.clear()
		features.clear()
		counts.clear()
		chunks.clear()
	shore = shifted(shore, old, padded)
	land = shifted(land, old, padded)
	var coast := ground.tile_set.has_source(Tiles.COAST_SOURCE)
	var paving := ground.tile_set.has_source(Tiles.COBBLESTONE_SOURCE)
	for strip in strips(padded, old):
		sample_strip(strip, padded.position, terrain, town, paving)
	for strip in strips(bounds, previous):
		for y in range(strip.position.y, strip.end.y):
			for x in range(strip.position.x, strip.end.x):
				var tile := Vector2i(x, y)
				var local := tile - anchor
				var cell: Cell = chunks[Terrain.chunk_coordinate(tile)][tile]
				if cell.cobblestone:
					ground.set_cell(local, Tiles.COBBLESTONE_SOURCE, Tiles.cobblestone_tile(tile, cell.street))
				elif coast and Tiles.COAST_SWATCHES.has(cell.material):
					ground.set_cell(local, Tiles.COAST_SOURCE, Tiles.coast_tile(cell.material, tile))
				else:
					ground.set_cell(local, 0, Vector2i(cell.value % Terrain.VARIANTS, cell.material))
				if not cell.cobblestone and not cell.street:
					var feature := terrain.feature_at(tile, cell.material)
					if feature >= 0 and (town == null or not town.has_landscape(Vector2(tile) + Vector2(0.5, 0.5))):
						features.set_cell(local, 1, Vector2i(feature, 0))
	var shore_edge := counts.has(Terrain.Ground.WET_SAND) and counts.size() > 1
	var shoal := counts.has(Terrain.Ground.DEEP_WATER) and counts.has(Terrain.Ground.SHALLOW_WATER)
	var types := 0
	for material in LAND_CHANNELS:
		types += int(counts.has(material))
	return coast and (shore_edge or shoal or types >= 2)

func upload(shader: ShaderMaterial, name: StringName, image: Image) -> void:
	var texture: ImageTexture = shader.get_shader_parameter(name)
	if texture != null and Vector2i(texture.get_size()) == image.get_size():
		texture.update(image)
	else:
		shader.set_shader_parameter(name, ImageTexture.create_from_image(image))
