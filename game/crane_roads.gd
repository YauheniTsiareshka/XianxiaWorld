extends RefCounted

# Public roads end outside the walls. A route through a junction never enters
# another city, uses its portal or passes through a sect's courtyard.
const LAYOUT := "crane-roads-3"
const Roster = preload("res://crane_settlements.gd")
const VILLAGE := Vector2(23250,83175)
const MEADOW := Vector2(23500,82700)
const SOUTH := Vector2(23900,79800)
const WEST := Vector2(22400,78600)
const CENTRE := Vector2(27600,75000)
const EAST := Vector2(30200,73000)
const FOREST := Vector2(24000,70800)
const RIDGE := Vector2(22200,73400)
const SECT_PATH := [RIDGE, Vector2(21200,72600), Vector2(20530,72380), Vector2(20170,71750),
	Vector2(20100,71618), Roster.SECTS[0].court]
const PORT_APPROACH := Vector2(24698,85460)
const EAST_APPROACH := Vector2(33200,71000)
const WEST_APPROACH := Vector2(21700,77965)
const VILLAGE_SPUR := [VILLAGE, Vector2(23284,83175), Vector2(23284,83110), Vector2(23360,82980), MEADOW]
const BRANCHES := {
	"copper":[Vector2(25700,78500), Vector2(24900,77500), Vector2(24400,76900)],
	"silver":[Vector2(29200,71700), Vector2(30100,70850), Vector2(30500,70100)],
	"azure":[Vector2(24000,81200), Vector2(25200,81600), Vector2(26100,81150)],
	"cloud":[FOREST, Vector2(23000,69900), Vector2(21950,69600)],
	"water":[Vector2(21950,69600), Vector2(22000,69510)],
	"pine":[Vector2(20170,71750), Vector2(20010,71820)],
}
# The last bend keeps traffic clear of the cottages on the north side.
const FARMS := {
	"black":[["Угольный Лог",Vector2(-660,100),0], ["Горная Падь",Vector2(520,115),2], ["Старый Колодец",Vector2(120,870),1]],
	"jade":[["Бамбуковый Дол",Vector2(-520,185),2], ["Чайный Сад",Vector2(-90,795),1]],
	"copper":[["Рыжая Глина",Vector2(-740,165),0], ["Кедровый Бор",Vector2(525,155),1], ["Сосновый Ключ",Vector2(-155,940),2]],
	"silver":[["Жемчужный Ручей",Vector2(-670,185),1], ["Светлые Холмы",Vector2(690,125),2], ["Белые Камни",Vector2(165,845),0]],
	"azure":[["Синий Плёс",Vector2(-720,175),1], ["Тёплый Луг",Vector2(545,160),0], ["Ивовая Тень",Vector2(225,885),2]],
}

var graph := AStar2D.new()
var ids := {}
var lines: Array[PackedVector2Array] = []
var entrances := PackedVector2Array()
var hamlets: Array[Dictionary] = []

func link(vertices: Array) -> void:
	var previous := -1
	for point: Vector2 in vertices:
		if not ids.has(point):
			var id := ids.size()
			ids[point] = id
			graph.add_point(id, point)
		var next: int = ids[point]
		if previous != -1 and next != previous:
			graph.connect_points(previous, next)
		previous = next
	lines.append(PackedVector2Array(vertices))

func _init(portals: PackedVector2Array) -> void:
	link([PORT_APPROACH, Vector2(24698,85265), Vector2(24652,85085), Vector2(24652,84855),
		Vector2(24540,84100), Vector2(23900,83420), MEADOW, Vector2(24000,81200), SOUTH])
	link(VILLAGE_SPUR)
	link([SOUTH, Vector2(23200,79500), WEST])
	link([SOUTH, Vector2(24800,79000), Vector2(25700,78500), Vector2(26300,76900), CENTRE])
	link([WEST, Vector2(22650,77150), Vector2(22500,75600), RIDGE])
	link([Vector2(22500,75600),Vector2(24100,74800),Vector2(26000,74900),CENTRE])
	link([CENTRE,Vector2(28650,73850),EAST])
	link([EAST, Vector2(31700,72000), EAST_APPROACH, portals[1] + Vector2(0,65)])
	link(SECT_PATH)
	link([RIDGE,Vector2(22700,72200),FOREST,Vector2(25900,71200),Vector2(27700,70900),
		Vector2(29200,71700),EAST])
	link([FOREST,Vector2(24900,72600),Vector2(26000,74900)])
	entrances.append(PORT_APPROACH)
	entrances.append(portals[1] + Vector2(0,65))
	if Roster.HAS_JADE:
		# Turn above the fox den on the southern slope.
		link([WEST,Vector2(22100,78030),Vector2(21880,78000),WEST_APPROACH])
		entrances.append(WEST_APPROACH)
	if Roster.HAS_CRIMSON:
		link([Vector2(27700,70900),Vector2(27400,69200),Vector2(27700,67800),Vector2(27100,65800),
			Roster.court(Roster.CRIMSON)])
	for city in range(3,portals.size()):
		var end := portals[city] + Vector2(0,65)
		entrances.append(end)
		var spec: Dictionary = Roster.CITIES[city]
		var roads: Dictionary = spec.get("roads",{})
		if BRANCHES.has(spec.key):
			link(BRANCHES[spec.key] + [end])
		elif roads.is_empty():
			link([nearest(end),end])
		for other in city:
			var key: String = Roster.CITIES[other].key
			if roads.has(key):
				link([entrances[other]] + roads[key] + [end])
	for side in range(Roster.CITY_COUNT + 2, Roster.COUNT):
		var end := Roster.court(side)
		var key: String = Roster.SECTS[side-Roster.CITY_COUNT].key
		link(BRANCHES[key] + [end] if BRANCHES.has(key) else [nearest(end),end])
	for city in portals.size():
		for farm in FARMS.get(Roster.CITIES[city].key,[]):
			var point: Vector2 = portals[city] + farm[1]
			var bend := point - Vector2(signf(farm[1].x)*32,0)
			link([entrances[city],bend,point])
			hamlets.append({"name":farm[0], "point":point, "city":city, "kind":farm[2],
				"specialty":["Кроволист","Лунная мята","Нефритовый корень"][farm[2]]})

func nearest(point: Vector2) -> Vector2:
	return graph.get_point_position(graph.get_closest_point(point))

func path(start: Vector2, finish: Vector2) -> PackedVector2Array:
	return graph.get_point_path(ids[start],ids[finish])

func near_node(point: Vector2) -> Vector2:
	var node := nearest(point)
	return node if node.distance_squared_to(point) <= 80.0 * 80.0 else Vector2.INF
