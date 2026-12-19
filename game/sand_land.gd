extends "res://province_land.gd"

const Data = preload("res://world_data.gd")
const ID := Data.SAND_REGION
const NAME := Data.SAND_NAME
const LAYOUT := "sands-1"
const GATE := Vector2(52142,57000)
const SITES := [
	["Красный Колодец","город","Караванный двор",52100,57000,28],
	["Медный Полумесяц","город","Плавка руды",50800,63100,24],
	["Янтарные Врата","город","Оружейные мастерские",60300,64000,26],
	["Секта Полуденного Солнца","секта","Закалка металла",51600,52300,18],
	["Секта Песчаного Моря","секта","Охрана рудников",56500,62000,16],
	["Алая Жила","деревня","Рудокопы",53100,55000,8],
	["Горькая Соль","деревня","Рудокопы",48500,62200,8],
	["Пасть Дракона","деревня","Рудокопы",62200,65000,8],
	["Зелёный Ключ","деревня","Травники",50400,58300,6],
	["Финиковая Роща","деревня","Лесорубы",51600,64300,6],
	["Тихий Омут","деревня","Травники",58100,64900,6]
]
const LINKS := [[0,5],[5,3],[0,8],[8,1],[1,6],[1,9],[1,4],[4,0],[4,2],[2,7],[2,10],[10,9]]
var mines := {}

func _init(outline: PackedVector2Array) -> void:
	polygon=outline
	bounds=Rect2(polygon[0],Vector2.ZERO)
	for v in polygon:
		bounds=bounds.expand(v)
	for row in SITES:
		var point:=Vector2(row[3],row[4])
		var id:=sites.size()
		graph.add_point(id,point)
		sites.append({"name":row[0],"kind":row[1],"trade":row[2],"point":point,"population":row[5]})
		index_shape("town",point,point,33 if row[1]=="город" else 21)
		if row[2]=="Рудокопы":
			var mine:=point+Vector2(-160,-210)
			mines[id]=mine
			feature("mine","Рудник «%s»"%row[0],mine,12)
			road(point,mine)
		elif row[1]!="секта":
			var water:=point+Vector2(0,49)
			feature("spring","Оазис «%s»"%row[0],water,14)
			index_shape("oasis",water,water,42)
	for link in LINKS:
		graph.connect_points(link[0],link[1])
		road(sites[link[0]].point,sites[link[1]].point)
	feature("ruin","Огненная арка",GATE,7)
	for point in [Vector2(51700,60400),Vector2(54700,61600),Vector2(55800,64500),Vector2(50200,54500)]:
		feature("dune","Алые барханы",point,315)

func feature(kind: String,title: String,point: Vector2,radius: float) -> void:
	places.append({"kind":kind,"name":title,"point":point,"radius":radius})
	index_shape(kind,point,point,radius)

func road(a: Vector2,b: Vector2) -> void:
	roads.append(PackedVector2Array([a,b]))
	index_shape("road",a,b,2.4)
