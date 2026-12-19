extends RefCounted

const VERSION := 1
const REGION_COUNT := 20
const LAKE_REGION := 7
const LAKE_NAME := "Белозерье"
const SAND_REGION := 15
const SAND_NAME := "Область Алых Песков"
const WINTER_REGION := 1
const WINTER_NAME := "Область Вечной Зимы"
const CRANE_REGION := 17
const CRANE_NAME := "Область Журавля"
const BIOMES := {
	"snow": ["Снег", "#e3edf3"],
	"highlands": ["Высокогорье", "#ada1bb"],
	"forest": ["Лес", "#7d9b78"],
	"bamboo": ["Бамбуковые рощи", "#a4bf80"],
	"plains": ["Равнины", "#d2d7a2"],
	"steppe": ["Степь", "#dec88b"],
	"desert": ["Пустыня", "#e6b486"],
	"karst": ["Каменный лес", "#c2af9e"],
	"wetlands": ["Туманные болота", "#91bcb1"],
	"tropics": ["Тропики", "#63a484"],
}

static func default_path() -> String:
	if OS.has_feature("template"):
		return OS.get_executable_path().get_base_dir().path_join("world-data/continent.json")
	return ProjectSettings.globalize_path("res://../world-data/continent.json").simplify_path()

static func absolute_path(path: String) -> String:
	if path.is_absolute_path():
		return ProjectSettings.globalize_path(path).simplify_path()
	return ProjectSettings.globalize_path("res://" + path).simplify_path()

static func encode_points(points: PackedVector2Array) -> Array:
	var result: Array = []
	for point in points:
		result.append([point.x, point.y])
	return result

static func decode_points(raw: Variant) -> PackedVector2Array:
	var result := PackedVector2Array()
	if not raw is Array:
		return result
	for point in raw:
		if not point is Array or point.size() != 2 or not number(point[0]) or not number(point[1]):
			return PackedVector2Array()
		var vector := Vector2(point[0], point[1])
		if not Rect2(0, 0, 100, 100).has_point(vector):
			return PackedVector2Array()
		result.append(vector)
	return result

static func number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))

static func parse(source: String) -> Dictionary:
	var raw: Variant = JSON.parse_string(source)
	if not raw is Dictionary or raw.get("version") != VERSION or not raw.get("seed") is String:
		return {}
	if raw.get("size_km") != [100.0, 100.0] or decode_points(raw.get("coast")).size() < 3:
		return {}
	var regions: Variant = raw.get("regions")
	if not regions is Array or regions.size() != REGION_COUNT:
		return {}
	var ids := {}
	for region in regions:
		if not region is Dictionary or not BIOMES.has(region.get("biome")) or not number(region.get("id")):
			return {}
		var id := int(region.id)
		if id != region.id or id < 1 or id > REGION_COUNT or ids.has(id):
			return {}
		var polygon := decode_points(region.get("polygon"))
		var center := decode_points([region.get("center")])
		if polygon.size() < 3 or Geometry2D.triangulate_polygon(polygon).is_empty() or center.is_empty():
			return {}
		if not Geometry2D.is_point_in_polygon(center[0], polygon):
			return {}
		if not number(region.get("area_km2")) or region.area_km2 <= 0.0:
			return {}
		if id == CRANE_REGION:
			region.name = CRANE_NAME
		elif id == WINTER_REGION and region.biome == "snow":
			region.name = WINTER_NAME
		elif id==LAKE_REGION and region.biome=="forest":
			region.name=LAKE_NAME
		elif id == SAND_REGION and region.biome == "desert":
			region.name = SAND_NAME
		ids[id] = true
	return raw
