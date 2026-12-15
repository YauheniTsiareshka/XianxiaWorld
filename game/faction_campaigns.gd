extends RefCounted

const F = preload("res://regional_factions.gd")
const Town = preload("res://region17_town.gd")
const Resident = preload("res://town_resident.gd")
const Council = preload("res://sect_council.gd")
const TITLES := {"recon":"Разведка у ворот", "intercept":"Перехват каравана", "patrol":"Дорожный дозор",
	"envoy":"Просьба о военной помощи", "joint":"Совместный поход"}
const ROAD := Vector2(24652, 84855)
const CROSSING := Vector2(24652, 85085)
const NORTH := Town.BLACK_NORTH_GATE + Vector2.UP * 6
const SOUTH := Vector2(24672, 84654)
const EAST := Vector2(24736, 84549)
const BEND := Vector2(24736, 84649)
const TASK := &"campaign"

signal event(kind: String, data: Array)
var groups: Array[Dictionary] = []
var duty: Dictionary[Resident, Dictionary] = {}
var alerts := {}
var service := {}
var reported_guards := 0
var last_day := -1

func save_state() -> Dictionary:
	return {"day":last_day, "groups":groups.duplicate(true), "alerts":alerts.duplicate(),
		"service":service.duplicate(), "guards":reported_guards}

func restore(data: Variant, people: Array) -> bool:
	if not data is Dictionary or not data.get("day") is int or not data.get("guards") is int or not data.get("groups") is Array \
			or not data.get("alerts") is Dictionary or not data.get("service") is Dictionary:
		return false
	for city in data.alerts:
		if city not in [0,1,2] or not data.alerts[city] is int:
			return false
	for name in data.service:
		if not name is String or not data.service[name] is int or data.service[name] < 0:
			return false
	last_day = data.day
	reported_guards = data.guards
	alerts = data.alerts.duplicate()
	service = data.service.duplicate()
	groups.clear()
	duty.clear()
	for g in data.groups.duplicate(true):
		if not g is Dictionary or not TITLES.has(g.get("kind")) or g.get("side") not in [3,4] \
				or g.get("city") not in [0,1,2] or not g.get("goal") is Vector2 or not g.goal.is_finite() \
				or not g.get("until") is float or not is_finite(g.until) or not g.get("back") is bool \
				or not g.get("success") is bool or not g.get("ids") is Array or g.ids.size() > 5:
			return false
		for i in g.ids:
			if not i is int or i < 0 or i >= people.size() or duty.has(people[i]):
				return false
			var p: Resident = people[i]
			if p.task != TASK or not p.alive or (F.of(p) != g.side and not (p.paid_guard and p.home_city == g.city)):
				return false
			duty[p] = g
		groups.append(g)
	for p: Resident in people:
		if p.alive and p.task == TASK and not duty.has(p):
			return false
	return true

func release(s, p: Resident) -> void:
	if not duty.has(p):
		return
	var g := duty[p]
	g.ids.erase(s.all_people.find(p))
	duty.erase(p)
	if p.alive and p.task == TASK:
		p.task = &"idle" if p.paid_guard else (&"crimson" if F.of(p) == F.CRIMSON else &"sect")
		p.path.clear()
		p.path_index = 0
		p.reset_walk_recovery()

func has_order(kind: String, city: int) -> bool:
	for g in groups:
		if g.kind == kind and g.city == city and not g.ids.is_empty():
			return true
	return false

func volunteers(s, side: int, limit: int, speaker: Resident) -> Array[Resident]:
	var result: Array[Resident] = []
	var leader := false
	for p: Resident in s.living:
		if F.of(p) != side:
			continue
		if p.office in [&"sect_head", &"crimson_head"]:
			leader = true
		if p.office not in [&"disciple", &"crimson_pupil", &"crimson_scout"] or p == speaker or not Council.available(p, side):
			continue
		if p.cultivation.rank >= 3:
			result.append(p)
	if not leader:
		result.clear()
	result.sort_custom(func(a: Resident,b: Resident):
		if a.office == &"crimson_scout" or b.office == &"crimson_scout":
			return a.office == &"crimson_scout" and b.office != &"crimson_scout"
		return priority(a) > priority(b))
	if result.size() > limit:
		result.resize(limit)
	return result

func priority(p: Resident) -> int:
	return mini(20, p.cultivation.rank) * 2 - int(service.get(p.person_name, 0)) + posmod(hash([p.person_name,last_day]), 8)

func enlist(s, g: Dictionary, p: Resident) -> void:
	g.ids.append(s.all_people.find(p))
	duty[p] = g
	p.task = TASK
	p.activity = TITLES[g.kind]
	p.meditating = false
	p.reset_walk_recovery()
	travel(s, p, g)

func issue(s, kind: String, side: int, city: int, goal: Vector2, members: Array, days: float) -> void:
	if members.size() < (1 if kind == "envoy" else 2) or members.size() > 5:
		return
	var g := {"kind":kind, "side":side, "city":city, "goal":goal, "ids":[],
		"until":float(s.now + days * s.DAY), "back":false, "success":false}
	groups.append(g)
	for p in members:
		enlist(s, g, p)
	announce(s,g)

func announce(s, g: Dictionary) -> void:
	var captain: Resident = s.all_people[g.ids[0]]
	event.emit(g.kind, [g.city, g.side, g.ids.duplicate(), g.goal])
	s.news_recorded.emit("%s · %s · %s, отряд из %d чел." % [
		captain.faction, TITLES[g.kind], captain.person_name, g.ids.size()], captain, captain.home_city)

func dispatch(s, day: int, speaker: Resident) -> void:
	last_day = day
	for side in [F.CRIMSON, F.BRANCHES]:
		Council.meet(s, side, day, speaker)
	var cycle := int(day / 3.0)
	if day % 3 == 2:
		var kind: String = ["recon","intercept","patrol","patrol"][cycle % 4]
		var goal: Vector2 = [NORTH, ROAD, CROSSING, ROAD][cycle % 4]
		if s.factions.enemies(F.CRIMSON, 1 if kind != "patrol" else F.BRANCHES):
			var size := clampi(reported_guards + 1, 2, 5) if kind == "intercept" else 2 + cycle % 4
			var team := volunteers(s, F.CRIMSON, size, speaker)
			issue(s, kind, F.CRIMSON, 1, goal, team, 0.6 if kind == "recon" else 2.0)
		if cycle % 2 == 0 and s.factions.enemies(F.BRANCHES, F.CRIMSON):
			issue(s,"patrol",F.BRANCHES,1,CROSSING,volunteers(s,F.BRANCHES,2 + cycle % 3,speaker),2.0)
	for city in alerts.keys():
		if alerts[city] < day or not s.factions.enemies(city,F.CRIMSON):
			alerts.erase(city)
			continue
		if s.factions.enemies(city,F.BRANCHES) or not s.factions.enemies(F.BRANCHES,F.CRIMSON) \
				or s.office_holder(city,&"lord") == null or s.guard_count(city) < 2 or has_order("joint",city) or has_order("envoy",city):
			continue
		for p: Resident in s.living:
			if not p.paid_guard or p.home_city != city or p.task != &"idle" or p == speaker or p.room >= 0 \
					or p.den_order >= 0 or p.guard_defending or p.oath.serving() or p.contract_city >= 0 \
					or p.rival != null or p.injury().severity != 0 or (p.cultivation != null and p.cultivation.breaking_through()):
				continue
			issue(s,"envoy",F.BRANCHES,city,Town.SECT_COURT,[p],4.0)
			alerts.erase(city)
			break

func travel(s, p: Resident, g: Dictionary) -> void:
	if g.back and p.paid_guard:
		s.route_to(p,s.town.portals[p.home_city],p.home_city)
		return
	if not g.back and g.kind == "envoy":
		s.route_envoy(p,false)
		return
	var red: bool = g.side == F.CRIMSON
	var goal: Vector2 = Council.home(g.side) if g.back else g.goal
	var path := PackedVector2Array()
	var through_city: bool = s.town.city_at(p.point) >= 0
	var outside := p.point
	if through_city:
		s.route_to(p,goal,-1)
		path = p.path.duplicate()
		if not path.is_empty() and path[-1] == goal:
			path.remove_at(path.size()-1)
		if not path.is_empty():
			outside = path[-1]
	if red:
		if outside.y < Town.BLACK_CITY.position.y and goal.y > Town.BLACK_CITY.end.y:
			path.append_array(PackedVector2Array([EAST,BEND,SOUTH]))
		elif outside.y > Town.BLACK_CITY.end.y and goal.y < Town.BLACK_CITY.position.y:
			path.append_array(PackedVector2Array([SOUTH,BEND,EAST]))
		elif outside.y >= Town.BLACK_CITY.position.y and outside.y <= Town.BLACK_CITY.end.y:
			path.append(EAST if goal.y < outside.y else BEND)
	else:
		var road: PackedVector2Array = s.town.intercity_road.duplicate()
		if not g.back:
			road.reverse()
		for pt in road:
			if pt.y > minf(outside.y,goal.y) and pt.y < maxf(outside.y,goal.y) and pt.y <= Town.SECT_PATH[0].y:
				path.append(pt)
	path.append(goal)
	s.set_route(p,path)

func recall(s, g: Dictionary, reason: String) -> void:
	if g.back:
		return
	g.back = true
	event.emit(reason,[g.kind, g.side, g.ids.duplicate(), g.success])
	for id in g.ids:
		var p: Resident = s.all_people[id]
		p.activity = "Отступает к своим" if reason == "retreat" else "Возвращается из дозора"
		travel(s,p,g)

func advance(s, day: int, hour: float, speaker: Resident) -> void:
	if day > last_day and hour >= 7:
		dispatch(s,day,speaker)
	for g in groups.duplicate():
		if g.ids.is_empty():
			groups.erase(g)
			continue
		var threat: int = g.city if g.side == F.CRIMSON and g.kind != "patrol" else (F.BRANCHES if g.side == F.CRIMSON else F.CRIMSON)
		if not g.back and (s.now >= g.until or not s.factions.enemies(g.side,threat) or
				(g.kind in ["envoy","joint"] and (s.factions.enemies(g.city,F.BRANCHES) or not s.factions.enemies(g.city,F.CRIMSON)))):
			recall(s,g,"return")
		if not g.back and g.kind != "envoy" and g.ids.size() < 2:
			recall(s,g,"retreat")
		for id in g.ids.duplicate():
			var p: Resident = s.all_people[id]
			if p == speaker:
				continue
			if g.back:
				var home: bool = s.town.city_at(p.point) == p.home_city and not s.inside_gate_passage(p.point) if p.paid_guard else p.point.distance_to(Council.home(g.side)) < 22
				if home:
					if g.success:
						service[p.person_name] = service.get(p.person_name,0) + 1
					release(s,p)
				elif p.path.is_empty():
					travel(s,p,g)
				continue
			if p.point.distance_to(g.goal) > 10:
				if p.path.is_empty():
					travel(s,p,g)
				continue
			if g.kind != "envoy" and not p.path.is_empty() and p.path[-1] == g.goal and p.point.distance_to(g.goal) < 3.0:
				p.path.clear()
				p.path_index = 0
			if g.kind == "envoy":
				var team := volunteers(s,F.BRANCHES,3,speaker)
				if not team.is_empty():
					g.kind = "joint"
					g.goal = ROAD
					g.until = s.now + 2.5 * s.DAY
					p.activity = TITLES.joint
					travel(s,p,g)
					for pupil in team:
						enlist(s,g,pupil)
					announce(s,g)
				else:
					recall(s,g,"return")
				break
			if g.success:
				continue
			if g.kind != "intercept":
				g.success = true
				event.emit("arrival",[g.kind,g.side])
			if g.kind == "recon":
				var count := 0
				for other: Resident in s.living:
					if other.paid_guard and other.home_city == g.city and other.point.distance_to(p.point) < 22:
						count += 1
				reported_guards = count
				event.emit("intel",[g.city,count])
				s.news_recorded.emit("%s разведал ворота. Стражников поблизости — %d." % [p.person_name,count],p,-1)
				g.until = minf(g.until,s.now + 0.2 * s.DAY)

func retreat_if_outmatched(s, p: Resident, target: Resident) -> bool:
	var g := duty[p]
	if g.back or g.kind == "envoy":
		return true
	var ours := 0.0
	var theirs := 0.0
	for other: Resident in s.living:
		if other.room >= 0 or other.point.distance_squared_to(p.point) > 20.0 * 20.0:
			continue
		if duty.has(other) and is_same(duty[other],g):
			ours += s.combat_strength(other.strength(),other.cultivation,other.health())
		elif s.factions.enemies(F.of(p), F.of(other)) and (other.paid_guard or F.of(other) >= F.BRANCHES or other == target):
			theirs += s.combat_strength(other.strength(),other.cultivation,other.health())
	if theirs > ours * 1.4:
		recall(s,g,"retreat")
		return true
	return false

func intercept(s, p: Resident) -> bool:
	var g := duty[p]
	if g.kind != "intercept" or g.success or g.back:
		return false
	var trader: Resident = s.closest_wildlife_person(p.point,14.0,func(m: Resident):
		return m.task == &"merchant" and not m.merchant_robbed and s.town.city_at(m.point) < 0 \
			and s.factions.enemies(F.CRIMSON,m.merchant_destination) and F.clear_path(s,p.point,m.point))
	if trader == null:
		return false
	var escort: Resident = s.escorts.get(trader)
	if escort != null and escort.alive and escort.point.distance_to(trader.point) < 12:
		return false
	if p.point.distance_to(trader.point) > 3:
		s.pursue(p,trader.point)
		return true
	var take := mini(100, floori(trader.silver * 0.2))
	if take <= 0:
		return false
	trader.silver -= take
	p.silver += take
	trader.merchant_robbed = true
	g.success = true
	alerts[trader.merchant_destination] = s.last_day + 7
	event.emit("seized",[p.person_name,trader.person_name,take])
	s.news_recorded.emit("%s перехватил караван. %s отдал %d серебра." % [p.person_name,trader.person_name,take],trader,-1)
	recall(s,g,"return")
	return true
