extends RefCounted

const CELL := 256.0
var polygon: PackedVector2Array
var bounds: Rect2
var sites: Array[Dictionary] = []
var roads: Array[PackedVector2Array] = []
var places: Array[Dictionary] = []
var graph := AStar2D.new()
var cells := {}

func index_shape(kind: String, a: Vector2, b: Vector2, radius: float) -> void:
	var shape := {"kind":kind,"a":a,"b":b,"r":radius}
	var box := Rect2(a,Vector2.ZERO).expand(b).grow(radius+20)
	var start := Vector2i(box.position/CELL)
	var end := Vector2i(box.end/CELL)
	for x in range(start.x,end.x+1):
		for y in range(start.y,end.y+1):
			var key := Vector2i(x,y)
			if not cells.has(key):
				cells[key] = []
			cells[key].append(shape)

func surface(point: Vector2, noise: float) -> String:
	var nearby: Array = cells.get(Vector2i(point/CELL),[])
	var result := ""
	for shape: Dictionary in nearby:
		var kind: String = shape.kind
		var foot := Geometry2D.get_closest_point_to_segment(point,shape.a,shape.b) if shape.a!=shape.b else Vector2(shape.a)
		var radius: float = shape.r
		if radius > 35:
			radius += noise * 12.0
		if foot.distance_squared_to(point) > radius*radius:
			continue
		if kind == "road":
			if result != "town":
				return "road"
		elif kind == "town":
			var offset := (point-foot).abs()
			result = "road" if minf(offset.x,offset.y)<1.9 else "town"
		elif kind == "spring":
			return kind
		elif result.is_empty():
			result = kind
	return result

func contains(point: Vector2) -> bool:
	return bounds.has_point(point) and Geometry2D.is_point_in_polygon(point,polygon)

func nearest_city(point: Vector2) -> int:
	var best := 0
	for i in sites.size():
		if sites[i].kind == "город" and point.distance_squared_to(sites[i].point)<point.distance_squared_to(sites[best].point):
			best = i
	return best
