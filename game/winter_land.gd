extends "res://province_land.gd"

# Coordinates on the 41723 continent, in metres. Settlement indices also key
# the road graph and persistent local accounts.
const Data = preload("res://world_data.gd")
const ID := Data.WINTER_REGION
const NAME := Data.WINTER_NAME
const LAYOUT := "winter-2"
const SITES := [
	["Морозная Луна","город","Алхимия и торговля",40210,16961,32],
	["Серебряный Пик","город","Добыча руды и кузницы",33900,17900,26],
	["Северные Врата","город","Транспортный узел",38200,23250,26],
	["Дворец Вечного Льда","секта","Ледяная культивация",44400,11800,16],
	["Секта Снежного Меча","секта","Мастерство артефактов",32000,15900,14],
	["Долина Горячих Источников","секта","Алхимия и восстановление",42600,19400,14],
	["Храм Пожирателей Душ","секта","Еретическая школа",49300,12900,16],
	["Тихий Снег","деревня","Травники",36500,15000,6],
	["Белые Ключи","деревня","Травники",41800,14600,6],
	["Кедровый Бор","деревня","Лесорубы",30700,17500,6],
	["Синяя Жила","деревня","Рудокопы",35300,19800,6],
	["Лунная Падь","деревня","Травники",40800,21100,6],
	["Первая Застава","деревня","Лесорубы",37600,25400,6],
	["Северный Уступ","деревня","Рудокопы",46300,14700,6],
	["Звонкий Лёд","деревня","Лесорубы",38400,19200,6],
	["Секта Трупа Инь","секта","Источник Инь",38300,13350,18],
]
const LINKS := [[0,7],[7,1],[1,4],[4,9],[9,1],[1,10],[10,2],[2,12],[2,11],
	[11,5],[5,0],[0,8],[8,3],[3,6],[6,13],[13,0],[1,14],[14,2],[14,0],[7,4],[13,3],[7,15]]
const RIVER := [Vector2(47000,11200),Vector2(44900,13800),Vector2(42100,15100),
	Vector2(39700,16200),Vector2(38800,18000),Vector2(39000,21000),Vector2(36900,23400)]
const LABELS := {"mine":"Шахта", "spring":"Горячий источник", "cave":"Ледяная пещера",
	"ruin":"Руины дворца", "lake":"Замёрзшее озеро", "glacier":"Вечный ледник", "peak":"Перевал",
	"forest":"Хвойный лес"}
func _init(outline: PackedVector2Array) -> void:
	polygon = outline
	bounds = Rect2(polygon[0],Vector2.ZERO)
	for v in polygon:
		bounds = bounds.expand(v)
	for entry in SITES:
		var point := Vector2(entry[3],entry[4])
		var id := sites.size()
		graph.add_point(id,point)
		sites.append({"name":entry[0],"kind":entry[1],"trade":entry[2],"point":point,"population":entry[5]})
		index_shape("town",point,point,33 if entry[1]=="город" else 21)
	for edge in LINKS:
		# Route the last metres through the same gate the player sees.
		var a: int = gate(edge[0],edge[1])
		var b: int = gate(edge[1],edge[0])
		graph.connect_points(a,b)
		var path := PackedVector2Array([sites[edge[0]].point,graph.get_point_position(a),
			graph.get_point_position(b),sites[edge[1]].point])
		roads.append(path)
		for i in range(1,path.size()):
			index_shape("road",path[i-1],path[i],2.4)
	for i in range(1,RIVER.size()):
		index_shape("river",RIVER[i-1],RIVER[i],42.0)
	add_place("cave",sites[-1].point+Vector2.UP*26,5)
	add_place("glacier",Vector2(46900,11100),980)
	add_place("lake",Vector2(39600,16100),490)
	add_place("lake",Vector2(39000,21000),530)
	add_place("lake",Vector2(33200,16200),380)
	add_place("spring",sites[5].point+Vector2(13,0),5)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4172301
	for group in [["peak",18,360],["forest",32,430],["cave",30,10],["mine",16,10],["spring",14,6],["ruin",12,16]]:
		var left: int = group[1]
		for attempt in 4000:
			if left == 0:
				break
			var point := bounds.position + bounds.size * Vector2(rng.randf(),rng.randf())
			if fits(point,group[2]):
				add_place(group[0],point,group[2])
				left -= 1

func gate(home: int, destination: int) -> int:
	var v: Vector2 = sites[destination].point-sites[home].point
	var side := (0 if v.x>0 else 2) if absf(v.x)>absf(v.y) else (1 if v.y>0 else 3)
	var id := sites.size()+home*4+side
	if not graph.has_point(id):
		var length := 35.0 if sites[home].kind=="город" else 23.0
		graph.add_point(id,sites[home].point+Vector2.RIGHT.rotated(side*PI/2)*length)
		graph.connect_points(home,id)
	return id

func fits(point: Vector2, radius: float) -> bool:
	if not Geometry2D.is_point_in_polygon(point,polygon):
		return false
	var gap := radius + 100.0
	for i in polygon.size():
		if Geometry2D.get_closest_point_to_segment(point,polygon[i-1],polygon[i]).distance_to(point)<gap:
			return false
	for line in roads:
		if Geometry2D.get_closest_point_to_segment(point,line[1],line[2]).distance_to(point)<gap:
			return false
	for i in range(1,RIVER.size()):
		if Geometry2D.get_closest_point_to_segment(point,RIVER[i-1],RIVER[i]).distance_to(point)<gap:
			return false
	for other in places:
		if other.point.distance_to(point) < gap + other.radius:
			return false
	return true

func add_place(kind: String, point: Vector2, radius: float) -> void:
	places.append({"kind":kind,"name":LABELS[kind],"point":point,"radius":radius})
	index_shape(kind,point,point,radius)
