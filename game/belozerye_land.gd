extends "res://province_land.gd"

const Data=preload("res://world_data.gd")
const ID:=Data.LAKE_REGION
const NAME:=Data.LAKE_NAME
const DAY=preload("res://npc_schedule.gd").DAY
const WALK_SPEED:=1.15
const LAYOUT:="belozerye-1"
const GATE:=Vector2(40500,40314)
const BIRCH:=Vector2(39900,38600)
const PINES:=Vector2(37900,33200)
const Legends=preload("res://lake_legends.gd")
const SITES:=[
	["Белоград","город","Речной торг",40500,40300,32],
	["Сосновец","город","Смолокурни и лесные дворы",37300,32400,26],
	["Златояр","город","Оружейные слободы",46700,44000,28],
	["Обитель Белого Сокола","секта","Школа меча",38600,35400,20],
	["Братство Дубового Щита","секта","Школа защиты",43000,43200,18],
	["Берёзовка","деревня","Травники",37100,38400,9],
	["Смоляная Падь","деревня","Лесорубы",36500,30000,8],
	["Каменка","деревня","Рудокопы",48100,42500,9],
	["Ольховка","деревня","Лесорубы",38200,43900,8],
	["Медовый Лог","деревня","Травники",45800,46100,9],
	["Рудная Горка","деревня","Рудокопы",41900,39200,8]]
const LINKS:=[[0,10],[0,5],[0,8],[5,3],[3,1],[1,6],[5,8],[0,4],[4,2],[4,9],[9,2],[2,7]]
const MALE:=["Ярослав","Богдан","Фёдор","Илья","Глеб","Всеволод","Данила","Иван","Мирон","Святослав","Василий","Матвей","Егор","Степан","Тихон","Никита"]
const FEMALE:=["Василиса","Алёна","Мирослава","Дарья","Ульяна","Ярослава","Варвара","Любава","Злата","Марья","Арина","Анна","Светлана","Ирина","Елена","Лада"]
const SURNAMES:=["Соколов","Морозов","Кузнецов","Зайцев","Ершов","Мельников","Белов","Рябинин","Лебедев","Дроздов","Волков","Рогов","Громов","Лесков","Лукин","Зорин","Бобров","Соловьёв","Рыбаков"]

static func local_name(id:int) -> String:
	var female:=id%2==1
	var index:=id/2
	var family:String=SURNAMES[(index*7+index/16+int(female)*3)%SURNAMES.size()]
	return (FEMALE[index%16] if female else MALE[index%16])+" "+family+("а" if female else "")

# A deterministic local route shared by the world view and minimap.
# People cross a short arc of the square and rest at either end.
static func stroll(home:Vector2, id:int, radius:float, at:float, guard:=false) -> Vector2:
	var metres:=at*DAY*WALK_SPEED
	var angle:=2.4*id
	if guard:
		# Keep the patrol outside the house rows and inside the walls.
		var edge:=19.0 if radius>=16.0 else 13.0
		var along:=fposmod(metres+id*31,edge*8.0)
		var side:=floori(along/(edge*2))
		var corner:=Vector2(-edge,-edge).rotated(side*PI*0.5)
		return home+corner+Vector2.RIGHT.rotated(side*PI*0.5)*fposmod(along,edge*2)
	var stride:=minf(radius,3.8)
	var half_cycle:=stride+WALK_SPEED*(5+posmod(id,9))
	var t:=fposmod(metres+id*7.31,half_cycle*2)
	var offset:=minf(stride,half_cycle-absf(t-half_cycle))-stride*0.5
	return home+Vector2.from_angle(angle+offset/radius)*radius

func _init(outline:PackedVector2Array) -> void:
	polygon=outline
	bounds=Rect2(polygon[0],Vector2.ZERO)
	for v in polygon:
		bounds=bounds.expand(v)
	for row in SITES:
		var point:=Vector2(row[3],row[4])
		graph.add_point(sites.size(),point)
		sites.append({"name":row[0],"kind":row[1],"trade":row[2],"point":point,"population":row[5]})
		index_shape("town",point,point,33 if row[1]=="город" else 23)
	for link in LINKS:
		var a:Vector2=sites[link[0]].point
		var b:Vector2=sites[link[1]].point
		graph.connect_points(link[0],link[1])
		roads.append(PackedVector2Array([a,b]))
		index_shape("road",a,b,2.4)
	for row in [["Белое озеро",40400,42100,760],["Озеро Тихое",37000,35200,555],["Долгое озеро",44600,41800,610],["Щучье озеро",38400,39600,355],["Синяя заводь",40558,40306,20]]:
		feature("lake",row[0],Vector2(row[1],row[2]),row[3])
	feature("forest","Берёзовый перелесок",BIRCH,690)
	feature("forest","Сосновый бор",PINES,490)
	feature("ruin","Врата Белого озера",GATE,4)
	for i in Legends.PLACES.size():
		var shrine:Array=Legends.PLACES[i]
		places.append({"kind":"shrine","name":shrine[0],"point":shrine[1],"radius":7.0,"index":i})

func feature(kind:String,title:String,point:Vector2,radius:float) -> void:
	places.append({"kind":kind,"name":title,"point":point,"radius":radius})
	index_shape(kind,point,point,radius)
