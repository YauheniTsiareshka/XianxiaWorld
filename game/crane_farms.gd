extends RefCounted

const Town = preload("res://region17_town.gd")
const Resident = preload("res://town_resident.gd")
const Freight = preload("res://herb_freight.gd")
const TASKS := [&"farm", &"farm_sale", &"farm_return"]
const NAMES := ["Ли Чжао","Чжэн И","Лу Хань","Лу Жо","Тан Юн","Тан Фэй","Сун Лэй","Сун Эр",
	"Шэнь Ань","Шэнь Дэ","Чу Линь","Чу Вань","Фэй Хо","Фэй Лян","Ло Лань","Ло Гуань",
	"Чэнь Гу","Чэнь Вэнь","Ян Бо","Ян Чунь","Жэнь Синь","Жэнь Жу","Цао Гу","Цао Цзин",
	"Гу Юэ","Гу Хуа","Му Е","Му Чжэнь"]

# Farms share the regional plants, villagers' inventories and market accounts.
# Only this index of the live plants needs to be rebuilt on load.
var plots := {}

static func route(center: Vector2, side: int) -> PackedVector2Array:
	var points := PackedVector2Array([center, center+Vector2(11*side,-2)])
	for col in 3:
		points.append(center+Vector2((5+4*col)*side,6))
	return points

func populate(s) -> void:
	for id in Town.HAMLETS.size():
		var farm := Town.HAMLETS[id]
		for i in 2:
			var path := route(farm.point,2*i-1)
			var p := Resident.new(NAMES[2*id+i],"Травник · "+farm.name,s.TEMPERS[id%s.TEMPERS.size()],
				path[1],i,-1,Resident.MORTAL,Color("d3c59a"))
			p.office = &"farmer"
			p.managed = true
			p.market_city = farm.city
			p.route = path
			p.task = &"farm"
			p.activity = "Выращивает травы · "+farm.specialty
			p.silver = 30
			s.add_person(p)
			for point in path.slice(2):
				var plant := {"city":-1, "point":point, "kind":farm.kind, "ripe":true, "ready_on":0}
				s.plants.append(plant)
				plots[point] = plant

func restore(plants: Array[Dictionary], people: Array[Resident]) -> bool:
	plots.clear()
	var expected := {}
	var farms := {}
	for farm in Town.HAMLETS:
		farms[farm.point] = farm
		for side in [-1,1]:
			for point in route(farm.point,side).slice(2):
				expected[point] = farm.kind
	for plant in plants:
		if plant.city != -1 or Town.VILLAGE_BOUNDS.has_point(plant.point):
			continue
		if plots.has(plant.point) or expected.get(plant.point,-1) != plant.kind:
			return false
		plots[plant.point] = plant
	for p in people:
		if p.task not in TASKS and p.office != &"farmer":
			continue
		if p.office != &"farmer" or p.task not in TASKS or not p.managed or p.home_city != -1 or p.route.size() != 5:
			return false
		var center := p.route[0]
		if not farms.has(center) or p.market_city != farms[center].city or p.route not in [route(center,-1),route(center,1)]:
			return false
	return plots.size() == expected.size()

func decide(s, p: Resident, day: int, hour: float) -> void:
	if not p.path.is_empty():
		return
	var city := p.market_city
	if p.task == &"farm_sale":
		var seller: Resident = s.office_holder(city,&"alchemist")
		if seller != null:
			var counter: Vector2 = seller.point + s.SHOP_COUNTER_OFFSET
			if s.town.city_at(p.point) != city or p.point.distance_to(counter) > s.SHOP_COUNTER_REACH:
				s.route_to(p,counter,city)
				return
			var before := p.silver
			Freight.unload(s,p,city)
			if p.silver > before:
				p.last_income_at = s.now
		p.task = &"farm_return"
		p.activity = "Возвращается с рынка"
	if p.task == &"farm_return":
		if p.point.distance_to(p.route[0]) > 1.5:
			s.route_to(p,p.route[0],-1)
			return
		p.task = &"farm"
	if hour >= 6 and hour < 18 and p.last_trip_day < day:
		for index in range(2,p.route.size()):
			var plant: Dictionary = plots[p.route[index]]
			if not plant.ripe or Freight.cargo(p) >= Freight.capacity(p):
				continue
			p.activity = "Собирает урожай · "+Freight.Market.HERB_NAMES[plant.kind]
			if p.point.distance_to(plant.point) > 1.1:
				s.route_to(p,plant.point,-1)
				return
			plant.ripe = false
			plant.ready_on = day+4
			p.herbs[plant.kind] += 1
		if Freight.cargo(p) > 0 and s.office_holder(city,&"alchemist") != null:
			p.last_trip_day = day
			p.task = &"farm_sale"
			p.activity = "Несёт урожай в "+Town.DESTINATIONS[city]
			s.route_to(p,s.office_position(Town.ALCHEMISTS[city])+s.SHOP_COUNTER_OFFSET,city)
			return
	p.activity = "Отдыхает у дома"
	if p.point.distance_to(p.route[1]) > 1.1:
		s.route_to(p,p.route[1],-1)
