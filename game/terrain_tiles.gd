extends RefCounted

const Terrain = preload("res://terrain_generator.gd")
const RasterArt = preload("res://raster_art.gd")
const TILE_PIXELS := 16
const FEATURE_PIXELS := 40
const COAST_SOURCE := 2
const COBBLESTONE_SOURCE := 3
const TEXTURE_PERIOD := 8
const COBBLESTONE_PATH_TINT := Color("bdab89")
const COAST_SHEET := "res://art/coast-materials.png"
const COBBLESTONE_SHEET := "res://art/city-cobblestone.png"
const COAST_SWATCHES := {
	Terrain.Ground.DEEP_WATER: Vector2i(0, 0), Terrain.Ground.SHALLOW_WATER: Vector2i(1, 0),
	Terrain.Ground.BEACH: Vector2i(2, 0), Terrain.Ground.PLAINS: Vector2i(0, 1),
	Terrain.Ground.TROPICS: Vector2i(1, 1), Terrain.Ground.WET_SAND: Vector2i(2, 1),
}
const MATERIAL_COLORS := [
	Color("#254d64"), Color("#438c92"), Color("#c8af7c"), Color("#c3d4d7"),
	Color("#848490"), Color("#517058"), Color("#789357"), Color("#98a268"),
	Color("#af9f64"), Color("#bd915e"), Color("#9b8e79"), Color("#527d69"), Color("#5a8653"), Color("#b39a69"),
	Color("92c9de"), Color("6cabc5"), Color("bca994"), Color("b4c3cb"),
	Color("50bcb1"), Color("adc2c6"), Color("8792a3"),
]

static func create_set() -> TileSet:
	var tile_set := TileSet.new()
	tile_set.tile_size = Vector2i(TILE_PIXELS, TILE_PIXELS)
	var ground := Image.create_empty(TILE_PIXELS * Terrain.VARIANTS, TILE_PIXELS * MATERIAL_COLORS.size(), false, Image.FORMAT_RGBA8)
	for row in MATERIAL_COLORS.size():
		for column in Terrain.VARIANTS:
			draw_ground(ground, Vector2i(column, row), MATERIAL_COLORS[row])
	add_atlas(tile_set, 0, ground, TILE_PIXELS, Vector2i(Terrain.VARIANTS, MATERIAL_COLORS.size()))
	var props := Image.create_empty(FEATURE_PIXELS * Terrain.Feature.size(), FEATURE_PIXELS, false, Image.FORMAT_RGBA8)
	for feature in Terrain.Feature.size():
		draw_feature(props, feature)
	add_atlas(tile_set, 1, props, FEATURE_PIXELS, Vector2i(Terrain.Feature.size(), 1))
	var coast := RasterArt.read_png(COAST_SHEET)
	var span := TILE_PIXELS * TEXTURE_PERIOD
	if coast != null:
		var atlas := Image.create_empty(span, span * COAST_SWATCHES.size(), false, Image.FORMAT_RGBA8)
		var swatch_size := Vector2i(Vector2(coast.get_size()) / Vector2(3, 2))
		for material in COAST_SWATCHES:
			var slot: Vector2i = COAST_SWATCHES[material]
			var swatch := coast.get_region(Rect2i(slot * swatch_size, swatch_size))
			write_periodic_surface(atlas, swatch, (slot.y * 3 + slot.x) * span, span)
		add_atlas(tile_set, COAST_SOURCE, atlas, TILE_PIXELS, Vector2i(TEXTURE_PERIOD, TEXTURE_PERIOD * COAST_SWATCHES.size()))
	var cobblestone := RasterArt.read_png(COBBLESTONE_SHEET)
	if cobblestone != null:
		var paving := Image.create_empty(span, span * 2, false, Image.FORMAT_RGBA8)
		write_periodic_surface(paving, cobblestone, 0, span)
		for y in span:
			for x in span:
				paving.set_pixel(x, y + span, paving.get_pixel(x, y).lerp(COBBLESTONE_PATH_TINT, 0.60))
		add_atlas(tile_set, COBBLESTONE_SOURCE, paving, TILE_PIXELS, Vector2i(TEXTURE_PERIOD, TEXTURE_PERIOD * 2))
	return tile_set

static func cobblestone_tile(tile: Vector2i, path: bool) -> Vector2i:
	return periodic_tile(tile) + (Vector2i(0, TEXTURE_PERIOD) if path else Vector2i.ZERO)

static func periodic_tile(tile: Vector2i) -> Vector2i:
	return Vector2i(posmod(tile.x, TEXTURE_PERIOD), posmod(tile.y, TEXTURE_PERIOD))

static func coast_tile(material: int, tile: Vector2i) -> Vector2i:
	var slot: Vector2i = COAST_SWATCHES[material]
	return periodic_tile(tile) + Vector2i(0, (slot.y * 3 + slot.x) * TEXTURE_PERIOD)

static func write_periodic_surface(output: Image, swatch: Image, origin_y: int, span: int) -> void:
	swatch.resize(span, span, Image.INTERPOLATE_LANCZOS)
	@warning_ignore("integer_division")
	var shift := span / 2
	# Blend to the image's middle at its outer edges so the surface wraps as a unit.
	for y in span:
		var sy := (y + shift) % span
		var wy := 1.0 - smoothstep(0.0, span * 0.18, mini(y, span - 1 - y))
		for x in span:
			var sx := (x + shift) % span
			var wx := 1.0 - smoothstep(0.0, span * 0.18, mini(x, span - 1 - x))
			var top := swatch.get_pixel(x, y).lerp(swatch.get_pixel(sx, y), wx)
			var bottom := swatch.get_pixel(x, sy).lerp(swatch.get_pixel(sx, sy), wx)
			output.set_pixel(x, origin_y + y, top.lerp(bottom, wy))

static func add_atlas(tile_set: TileSet, id: int, image: Image, tile_pixels: int, dimensions: Vector2i) -> void:
	var source := TileSetAtlasSource.new()
	source.texture = ImageTexture.create_from_image(image)
	source.texture_region_size = Vector2i(tile_pixels, tile_pixels)
	for y in dimensions.y:
		for x in dimensions.x:
			source.create_tile(Vector2i(x, y))
	tile_set.add_source(source, id)

static func draw_ground(image: Image, tile: Vector2i, base: Color) -> void:
	var origin := tile * TILE_PIXELS
	@warning_ignore("integer_division")
	var level := tile.x / 2
	var color := base.lerp(Color.WHITE, 0.036 * level)
	image.fill_rect(Rect2i(origin, Vector2i(TILE_PIXELS, TILE_PIXELS)), color)
	var rng := RandomNumberGenerator.new()
	rng.seed = tile.y * 713 + tile.x * 23 + 501
	for i in 23:
		var p := Vector2i(rng.randi_range(0, 15), rng.randi_range(0, 15))
		image.set_pixelv(origin + p, color.lerp(Color.WHITE if i % 2 == 0 else Color.BLACK, 0.075))
	if tile.x == 1 or tile.x == 5:
		if tile.y <= Terrain.Ground.SHALLOW_WATER:
			image.fill_rect(Rect2i(origin + Vector2i(5, 6), Vector2i(5, 1)), color.lightened(0.095))
		elif tile.y >= Terrain.Ground.FOREST and tile.y != Terrain.Ground.DESERT:
			image.fill_rect(Rect2i(origin + Vector2i(5, 7), Vector2i(1, 3)), color.darkened(0.18))
			image.fill_rect(Rect2i(origin + Vector2i(7, 6), Vector2i(1, 4)), color.lightened(0.12))

static func draw_feature(image: Image, feature: int) -> void:
	var origin := Vector2i(feature * FEATURE_PIXELS, 0)
	oval(image, origin + Vector2i(21, 28), Vector2i(11, 5), Color("#182b2980"))
	match feature:
		Terrain.Feature.BIRCH:
			image.fill_rect(Rect2i(origin+Vector2i(18,12),Vector2i(5,19)),Color("484631"))
			image.fill_rect(Rect2i(origin+Vector2i(19,15),Vector2i(3,15)),Color("fff5d5"))
			for j in 4:
				image.fill_rect(Rect2i(origin+Vector2i(18+j%2*2,21+j*2),Vector2i(2,1)),Color("473b32"))
			for j in 7:
				var pos:=origin+Vector2i(20+int(sin(j*2.7)*7),8+(j*7)%13)
				oval(image,pos,Vector2i(6,7),Color("38573a"))
				oval(image,pos-Vector2i(1,2),Vector2i(5,5),Color("89ad4e"))
				oval(image,pos-Vector2i(2,4),Vector2i(3,2),Color("c8d068"))
		Terrain.Feature.PINE:
			image.fill_rect(Rect2i(origin+Vector2i(18,20),Vector2i(4,11)),Color("714a32"))
			for j in 4:
				for y in range(10-j):
					var pos:=origin+Vector2i(19-y,16-5*j+y)
					image.fill_rect(Rect2i(pos,Vector2i(2*y+1,1)),Color("1b4540"))
					if y<8-j:
						image.fill_rect(Rect2i(pos,Vector2i(y+1,1)),Color("477657"))
		Terrain.Feature.TREE:
			image.fill_rect(Rect2i(origin + Vector2i(18, 19), Vector2i(4, 10)), Color("#4a4733"))
			oval(image, origin + Vector2i(18, 16), Vector2i(12, 12), Color("#344f3c"))
			oval(image, origin + Vector2i(15, 13), Vector2i(9, 8), Color("#678453"))
			oval(image, origin + Vector2i(11, 10), Vector2i(4, 3), Color("#859b64"))
		Terrain.Feature.FIR:
			oval(image, origin + Vector2i(21,30), Vector2i(11,4), Color("7393a680"))
			image.fill_rect(Rect2i(origin + Vector2i(18,21),Vector2i(4,11)),Color("514448"))
			for layer in 3:
				var top := 13-layer*6
				for y in range(14-layer*2):
					var width := int(y*0.79)
					var tint := Color("244751") if y >= 10-layer*2 else Color("40716f")
					image.fill_rect(Rect2i(origin+Vector2i(19-width,top+y),Vector2i(2*width+1,1)),tint)
					if y < 9-layer*2:
						image.fill_rect(Rect2i(origin+Vector2i(19-width,top+y),Vector2i(width+1,1)),Color("ecfaff"))
		Terrain.Feature.PALM:
			image.fill_rect(Rect2i(origin + Vector2i(18, 17), Vector2i(3, 12)), Color("#7f7150"))
			for angle in [0.0, 1.05, 2.1, 3.15, 4.2, 5.25]:
				var top := origin + Vector2i(19, 16)
				var offset := Vector2.from_angle(angle) * Vector2(12, 9)
				oval(image, top + Vector2i(offset * 0.53), Vector2i(4, 3), Color("#426b42"))
				oval(image, top + Vector2i(offset), Vector2i(4, 2), Color("#7e9c57"))
			oval(image, origin + Vector2i(19, 16), Vector2i(4, 4), Color("#91aa64"))
		Terrain.Feature.BAMBOO, Terrain.Feature.REEDS:
			var tall := feature == Terrain.Feature.BAMBOO
			for stem in 5:
				var height := (18 if tall else 10) + ((stem * 11) % 8)
				var stalk := origin + Vector2i(12 + stem * 3, 29 - height)
				image.fill_rect(Rect2i(stalk, Vector2i(2, height)), Color("#819f55" if tall else "#65794d"))
				oval(image, stalk + Vector2i(0, 4), Vector2i(4, 2), Color("#a6b974" if tall else "#8c9a5d"))
		Terrain.Feature.ROCK:
			oval(image, origin + Vector2i(19, 24), Vector2i(9, 7), Color("#555959"))
			oval(image, origin + Vector2i(16, 21), Vector2i(6, 4), Color("#96938a"))

static func oval(image: Image, center: Vector2i, radius: Vector2i, color: Color) -> void:
	for y in range(-radius.y, radius.y + 1):
		for x in range(-radius.x, radius.x + 1):
			if Vector2(float(x) / radius.x, float(y) / radius.y).length_squared() <= 1.0:
				image.set_pixelv(center + Vector2i(x, y), color)
