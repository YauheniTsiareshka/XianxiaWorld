extends RefCounted

const C = preload("res://cultivation_state.gd")
# Artwork index, title, foot of the shrine, nearest junction, manuscript, renewal days.
const PLACES := [
	["Капище Перуна",Vector2(38100,32800),1,C.PERUN,40],
	["Курган князя Вышаты",Vector2(42400,43900),4,C.VELES,40],
	["Заповедный дуб",Vector2(39900,38600),0,C.LESHY,20],
	["Громовая секира",Vector2(46400,43300),2,C.PERUN,40],
	["Курган Волхва",Vector2(39000,34900),3,C.VELES,40],
	["Берёза Лешего",Vector2(37300,38800),5,C.LESHY,20]]
const SHOPS := [C.BOGATYR,C.BOGATYR,C.BOGATYR,C.FALCON,C.OAK]
const REACH := 6.0
var ready := PackedInt32Array()
var last := {}
var trips := {}
var sales := 0
var events := PackedStringArray()
var paths := {}

func _init() -> void:
	ready.resize(PLACES.size())

static func storm_in(day:int) -> int:
	return posmod(3-day,7)

func status(i:int,day:int) -> String:
	var row:Array = PLACES[i]
	var name:String = C.MANUALS[row[3]].name
	if ready[i] > day:
		return "%s · найдено (%s) · ещё %d дн." % [name,last.get(i,"странник"),ready[i]-day]
	if row[3] == C.PERUN and storm_in(day) != 0:
		return "%s · гроза через %d дн." % [name,storm_in(day)]
	return name + " · можно изучить"

func discover(c:C,i:int,day:int,who:String) -> bool:
	var row:Array = PLACES[i]
	var book:int = row[3]
	if c.hp <= 0 or c.breaking_through() or day < ready[i] or (book == C.PERUN and storm_in(day) != 0):
		return false
	if not c.learn_manual(book):
		return false
	ready[i] = day + row[4]
	last[i] = who
	return true

func nearby(area,point:Vector2) -> Dictionary:
	for i in PLACES.size():
		if point.distance_to(PLACES[i][1]) <= REACH:
			return {"place":i,"book":PLACES[i][3],"price":0}
	for i in SHOPS.size():
		if point.distance_to(area.land.sites[i].point) <= REACH:
			return {"home":i,"book":SHOPS[i],"price":2000 if i < 3 else 12000}
	return {}

func hint(area,where:Dictionary,c:C) -> String:
	var title:String = C.MANUALS[where.book].name
	if c.manual_levels[where.book] > 0:
		return title + " · уже изучено"
	if where.has("place"):
		return "исследовать · " + status(where.place,area.day)
	return "купить «%s» за %d серебра" % [title,where.price]

func interact(world,area,where:Dictionary) -> String:
	var c:C = world.hero
	if c.breaking_through() or c.hp <= 0:
		return "Сейчас нельзя изучить технику."
	var book:int = where.book
	if c.manual_levels[book] > 0:
		return hint(area,where,c)
	if where.has("place"):
		if not discover(c,where.place,area.day,"Странник"):
			return status(where.place,area.day)
	else:
		if world.silver < where.price:
			return "Не хватает серебра · нужно %d" % where.price
		if not c.learn_manual(book):
			return "Техника уже изучена."
		world.silver -= where.price
		area.accounts[where.home].silver += where.price
		sales += where.price
		area.treasury += where.price
	var source:String = PLACES[where.place][0] if where.has("place") else area.land.sites[where.home].name
	if world.abilities.slotted[0] < 0:
		world.abilities.assign_slot(c,0,C.ability_id(book,C.AbilityType.ATTACK))
	var result := "%s · изучено «%s»" % [source,C.MANUALS[book].name]
	world.record_world_event(result)
	return result

func path(land,home:int,i:int) -> Dictionary:
	var key := Vector2i(home,i)
	if not paths.has(key):
		var route:PackedVector2Array = land.graph.get_point_path(home,PLACES[i][2])
		route.append(PLACES[i][1])
		var length := 0.0
		for j in range(1,route.size()):
			length += route[j-1].distance_to(route[j])
		paths[key] = {"route":route,"length":length,"days":maxi(1,ceili(length/2700.0))}
	return paths[key]

func location(land,p,at:float) -> Vector2:
	var trip:Dictionary = trips[p.id]
	var track := path(land,p.home,trip.site)
	var progress := clampf((at-trip.start)/track.days,0,1) if at < trip.visit else clampf(1.0-(at-trip.visit)/track.days,0,1)
	var metres:float = progress * track.length
	var route:PackedVector2Array = track.route
	for j in range(1,route.size()):
		var segment := route[j-1].distance_to(route[j])
		if metres < segment:
			return route[j-1].move_toward(route[j],metres)
		metres -= segment
	return route[-1]

func step(area,p) -> bool:
	var day:int = area.day
	var c:C = p.cultivation
	if trips.has(p.id):
		var trip:Dictionary = trips[p.id]
		var i:int = trip.site
		if day == trip.visit and discover(c,i,day,p.name):
			var book:int = PLACES[i][3]
			if c.active_manual<0 or C.MANUALS[book].ceiling >= C.MANUALS[c.active_manual].ceiling:
				c.select_manual(book)
			events.append("Белозерье · %s изучает «%s» · %s" % [p.name,C.MANUALS[book].name,PLACES[i][0]])
		if day >= trip.visit + path(area.land,p.home,i).days:
			trips.erase(p.id)
		return true
	if p.role in ["Поставщик","Алхимик","Кузнец"] or c.injured or c.breaking_through() or c.hp<=0:
		return false
	# Experienced masters seek more often. Villagers can still beat them to a discovery.
	if posmod(hash(Vector2i(day,p.id)),1000) >= 4 + c.rank:
		return false
	var start := posmod(hash(Vector2i(p.id,day)),PLACES.size())
	for offset in PLACES.size():
		var i := (start+offset)%PLACES.size()
		var book:int = PLACES[i][3]
		if c.manual_levels[book] > 0 or ready[i] > day:
			continue
		var visit:int = day + path(area.land,p.home,i).days
		if book == C.PERUN:
			visit += storm_in(visit)
		# Two rivals may race. The exhausted inscription is shared with the player.
		var count := 0
		for other in trips.values():
			if other.site == i and other.visit >= day:
				count += 1
		if count < 2:
			trips[p.id] = {"site":i,"start":day,"visit":visit}
			return true
	return false

func save_state() -> Dictionary:
	return {"ready":ready.duplicate(),"last":last.duplicate(),"trips":trips.duplicate(true),"sales":sales}

func restore(data:Variant,area) -> bool:
	if not data is Dictionary or not data.get("sales") is int or data.sales < 0 or data.sales > 26000 or data.sales%2000 != 0:
		return false
	if not data.get("ready") is PackedInt32Array or data.ready.size() != PLACES.size() or not data.get("last") is Dictionary or not data.get("trips") is Dictionary:
		return false
	for i in PLACES.size():
		if data.ready[i]<0 or data.ready[i]>area.day+PLACES[i][4] or (data.ready[i]>0 and not data.last.get(i) is String):
			return false
	for id in data.trips:
		if not id is int or id<0 or id>=area.people.size() or area.emigrants.has(id) or area.people[id].life.death_day>=0:
			return false
		var trip:Variant = data.trips[id]
		if not trip is Dictionary or not trip.get("site") is int or trip.site<0 or trip.site>=PLACES.size():
			return false
		if not trip.get("start") is int or not trip.get("visit") is int or trip.start<0 or trip.start>area.day:
			return false
		var duration:int = path(area.land,area.people[id].home,trip.site).days
		var arrival:int = trip.start + duration
		if PLACES[trip.site][3] == C.PERUN:
			arrival += storm_in(arrival)
		if trip.visit != arrival or area.day >= arrival+duration:
			return false
	ready = data.ready.duplicate()
	last = data.last.duplicate()
	trips = data.trips.duplicate(true)
	sales = data.sales
	return true
