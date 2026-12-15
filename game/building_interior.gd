extends RefCounted

const RasterArt = preload("res://raster_art.gd")
const SHEET := "res://art/coastal-interiors.png"
const CITY_SHEET := "res://art/region17-buildings.png"
# Collision rectangles use normalized coordinates within each cropped room sprite.
const FLOOR := Rect2(0.103, 0.353, 0.792, 0.472)
const DOORWAY := Rect2(0.414, 0.793, 0.172, 0.142)
const CITY_FLOOR := Rect2(0.105, 0.415, 0.79, 0.404)
const CITY_DOORWAY := Rect2(0.40, 0.79, 0.20, 0.17)
# Dimensions of the cropped rooms, also used in simulations without textures.
const ROOM_SIZE := [Vector2(811,614), Vector2(812,614), Vector2(474,359), Vector2(474,359), Vector2(473,359)]
const FOOTPRINTS := [
	[Rect2(0.094, 0.339, 0.305, 0.109), Rect2(0.409, 0.335, 0.196, 0.065), Rect2(0.665, 0.339, 0.234, 0.107)],
	[Rect2(0.248, 0.343, 0.493, 0.086), Rect2(0.121, 0.468, 0.251, 0.265), Rect2(0.624, 0.468, 0.255, 0.265)],
	[],
	[Rect2(0.34, 0.415, 0.32, 0.083)],
	[Rect2(0.14, 0.414, 0.20, 0.024), Rect2(0.67, 0.414, 0.20, 0.024)],
]

var art: AtlasTexture
var art_rect: Rect2
var floor_area: Rect2
var doorway: Rect2
var obstacles: Array[Rect2] = []

static func place(index: int, width: float, foot: Vector2) -> RefCounted:
	if index < 0 or index >= FOOTPRINTS.size():
		return null
	var city_room := index >= 2
	var frames := RasterArt.grid_frames(CITY_SHEET, 3, 2) if city_room else RasterArt.horizontal_frames(SHEET, 2)
	var frame := index + 1 if city_room else index
	var texture: AtlasTexture = frames[frame] if frame < frames.size() else null
	return new(texture, width, foot, FOOTPRINTS[index], city_room, ROOM_SIZE[index])

func _init(texture: AtlasTexture, width: float, foot: Vector2, furniture: Array, city_room: bool, dimensions: Vector2) -> void:
	art = texture
	var size := dimensions * (width / dimensions.x)
	var floor_bounds := CITY_FLOOR if city_room else FLOOR
	# The front floor edge meets the same ground point as the exterior facade.
	art_rect = Rect2(foot - size * Vector2(0.5, floor_bounds.end.y), size)
	floor_area = world_rect(floor_bounds)
	doorway = world_rect(CITY_DOORWAY if city_room else DOORWAY)
	for bounds: Rect2 in furniture:
		obstacles.append(world_rect(bounds))

func world_rect(bounds: Rect2) -> Rect2:
	return Rect2(art_rect.position + bounds.position * art_rect.size, bounds.size * art_rect.size)

func can_walk(point: Vector2, radius: float) -> bool:
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var sample := point + corner * radius
		if not reveals_at(sample):
			return false
	for bounds in obstacles:
		if bounds.grow(radius).has_point(point):
			return false
	return true

func reveals_at(point: Vector2) -> bool:
	return floor_area.has_point(point) or doorway.has_point(point)
