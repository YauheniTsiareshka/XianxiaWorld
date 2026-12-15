extends RefCounted

const HERO_SHEET := "res://art/wanderer-idle.png"
const WALK_SHEET := "res://art/wanderer-walk.png"
const HERB_SPRITES := [
	"res://art/herb-bloodleaf.png", "res://art/herb-moonmint.png",
	"res://art/herb-jaderoot.png", "res://art/herb-starlotus.png",
]
static var sprite_sheets := {}

static func read_png(path: String) -> Image:
	if FileAccess.file_exists(path):
		var image := Image.new()
		if image.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) == OK:
			return image
	if ResourceLoader.exists(path, "Texture2D"):
		var texture := ResourceLoader.load(path, "Texture2D") as Texture2D
		if texture != null:
			return texture.get_image()
	return null

static func hero_frames() -> Array[AtlasTexture]:
	var image := read_png(HERO_SHEET)
	if image == null:
		return []
	return cut_sheet(image, 2, [0, floori(image.get_height() * 0.5), image.get_height()])

static func hero_walk_frames() -> Array[AtlasTexture]:
	var image := read_png(WALK_SHEET)
	if image == null:
		return []
	# Cut through the transparent gaps between directions on the supplied 1254 px sheet.
	var rows: Array[int] = []
	for edge in [0, 311, 625, 938, 1254]:
		rows.append(roundi(edge * image.get_height() / 1254.0))
	return cut_sheet(image, 4, rows)

static func horizontal_frames(path: String, columns: int) -> Array[AtlasTexture]:
	return grid_frames(path, columns, 1)

static func single_frame(path: String) -> AtlasTexture:
	var frames := horizontal_frames(path, 1)
	return frames[0] if not frames.is_empty() else null

static func herb_frame(kind: int) -> AtlasTexture:
	return single_frame(HERB_SPRITES[kind])

static func grid_frames(path: String, columns: int, row_count: int, crop := true, inset_x := 0) -> Array[AtlasTexture]:
	var key := [path, columns, row_count, crop, inset_x]
	if sprite_sheets.has(key):
		return sprite_sheets[key]
	var image := read_png(path)
	if image == null:
		return []
	var rows: Array[int] = []
	for row in range(row_count + 1):
		rows.append(roundi(float(row) * image.get_height() / row_count))
	var frames := cut_sheet(image, columns, rows, crop, inset_x)
	if not frames.is_empty():
		sprite_sheets[key] = frames
	return frames

static func cut_sheet(image: Image, columns: int, rows: Array[int], crop := true, inset_x := 0) -> Array[AtlasTexture]:
	image.convert(Image.FORMAT_RGBA8)
	var rgba := image.get_data()
	var width := image.get_width()
	var art := ImageTexture.create_from_image(image)
	var frames: Array[AtlasTexture] = []
	for row in range(rows.size() - 1):
		for column in columns:
			var left := roundi(float(column) * width / columns)
			var right := roundi(float(column + 1) * width / columns)
			var cell := Rect2i(left + inset_x, rows[row], right - left - 2 * inset_x, rows[row + 1] - rows[row])
			var bounds := visible_bounds(rgba, width, cell) if crop else cell
			if not bounds.has_area() or (crop and bounds == cell):
				return []
			var frame := AtlasTexture.new()
			frame.atlas = art
			frame.region = Rect2(bounds)
			frame.filter_clip = true
			frames.append(frame)
	return frames

static func visible_bounds(rgba: PackedByteArray, width: int, cell: Rect2i) -> Rect2i:
	var first := cell.end
	var last := cell.position - Vector2i.ONE
	for y in range(cell.position.y, cell.end.y):
		var alpha := (y * width + cell.position.x) * 4 + 3
		for x in range(cell.position.x, cell.end.x):
			# Ignore the faint matte outside the sprite when aligning the feet.
			if rgba[alpha] > 45:
				first = Vector2i(mini(first.x, x), mini(first.y, y))
				last = Vector2i(maxi(last.x, x), maxi(last.y, y))
			alpha += 4
	if last.x < first.x or last.y < first.y:
		return Rect2i()
	return Rect2i(first, last - first + Vector2i.ONE).grow(1).intersection(cell)
