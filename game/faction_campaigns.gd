extends RefCounted

const F = preload("res://regional_factions.gd")
const Town = preload("res://region17_town.gd")
const Resident = preload("res://town_resident.gd")
const Council = preload("res://sect_council.gd")
const Warrants = preload("res://sect_warrants.gd")
const Economy = preload("res://sect_economy.gd")
const Protection = preload("res://village_protection.gd")
const Supplies = preload("res://sect_supplies.gd")
const Raids = preload("res://crimson_raids.gd")
const Jobs = preload("res://sect_commissions.gd")
const TITLES := {"village_claim":"Поход за покровительство Лунному Лугу","village_watch":"Охраняет Лунный Луг",
	"mine_claim":"Захват шахты", "spring_claim":"Поход к источнику", "siege":"Осада города", "assault":"Штурм обители",
	"trade_scout":"Разведка торгового двора","sect_gather":"Сбор трав для алхимика","sect_purchase":"Закупка трав в Лунном Лугу",
	"road_watch":"Охрана торговой дороги","city_hunt":"Охота по заказу лорда","shop_raid":"Набег на торговый двор","sect_trade":"Торговля секты с городом","pursuit":"Розыск беглеца", "recon":"Разведка у ворот", "sabotage":"Засада на делегацию Вечной Зимы", "intercept":"Перехват каравана", "patrol":"Дорожный дозор",
	"fruit_delivery":"Доставка плода долголетия", "ginseng":"За женьшенем для секты", "forge_hunt":"Охота для кузницы","core_hunt":"Охота за ядром для секты", "fruit_sale":"Тайная продажа плода",
	"tree_watch":"Охраняет дерево долголетия", "harvest":"Поход к дереву долголетия", "envoy":"Просьба о военной помощи", "joint":"Совместный поход"}
const ROAD := Town.Network.EAST_APPROACH
const CROSSING := Town.Network.CENTRE
const NORTH := Town.Network.EAST
const TASK := &"campaign"

signal event(kind: String, data: Array)
var groups: Array[Dictionary] = []
var duty: Dictionary[Resident, Dictionary] = {}
var alerts := {}
var service := {}
var tree_failures := F.Roster.sect_counters()
var reports := {}
var reported_guards := 0
var last_day := -1

func save_state() -> Dictionary:
	return {"day":last_day, "groups":groups.duplicate(true), "alerts":alerts.duplicate(),
		"tree_failures":tree_failures.duplicate(), "service":service.duplicate(), "reports":reports.duplicate(true), "guards":reported_guards}

func restore(data: Variant, people: Array, sites: PackedVector2Array, now: float) -> bool:
	if not data is Dictionary or not data.get("day") is int or not data.get("guards") is int or not data.get("groups") is Array \
			or not data.get("alerts") is Dictionary or not data.get("service") is Dictionary:
		return false
	var intel: Variant = data.get("reports",{})
	if not intel is Dictionary:
		return false
	for city in intel:
		if not F.Roster.city(city) or not Raids.valid_report(intel[city]):
			return false
	reports = intel.duplicate(true)
	for city in data.alerts:
		if not F.Roster.city(city) or not data.alerts[city] is int:
			return false
	for name in data.service:
		if not name is String or not data.service[name] is int or data.service[name] < 0:
			return false
	var failures: Variant = data.get("tree_failures", F.Roster.sect_counters())
	if not failures is Dictionary or failures.size() != F.Roster.SECT_COUNT:
		return false
	for side in F.Roster.sect_ids:
		if not failures.get(side) is int or failures[side] < 0 or failures[side] > 3:
			return false
	tree_failures = failures.duplicate()
	last_day = data.day
	reported_guards = data.guards
	alerts = data.alerts.duplicate()
	service = data.service.duplicate()
	groups.clear()
	duty.clear()
	var has_watch := false
	var village_guard := false
	for g in data.groups.duplicate(true):
		if not g is Dictionary or not TITLES.has(g.get("kind")) \
				or not (F.Roster.sect(g.get("side")) or (g.kind in F.Rule.MISSIONS and F.Roster.city(g.get("side")))) \
				or not F.Roster.city(g.get("city")) or not g.get("goal") is Vector2 or not g.goal.is_finite() \
				or not g.get("until") is float or not is_finite(g.until) or not g.get("back") is bool \
				or not g.get("success") is bool or not g.get("ids") is Array or g.ids.size() > 5:
			return false
		if g.kind in F.Rule.MISSIONS and not F.Rule.valid_mission(g):
			return false
		if g.kind in [Protection.MISSION,Protection.WATCH]:
			if g.goal != Protection.POST or g.city != Town.VILLAGE_CITY or g.ids.size() > (1 if g.kind == Protection.WATCH else 2):
				return false
			if g.kind == Protection.WATCH and not g.back and not g.ids.is_empty():
				if village_guard or not g.success:
					return false
				village_guard = true
		if g.kind in ["harvest","tree_watch"] and (sites.is_empty() or g.goal != sites[0]):
			return false
		if g.kind in ["fruit_delivery","fruit_sale","ginseng","core_hunt","forge_hunt"] and g.ids.size() > 1:
			return false
		if not Supplies.valid(g) or not Raids.valid(g) or not Jobs.valid(g,now):
			return false
		if g.kind == Economy.TRADE and not Economy.valid_cargo(g):
			return false
		if g.kind == "pursuit":
			if not g.get("target") is int or g.target < 0 or g.target >= people.size():
				return false
			var fugitive: Resident = people[g.target]
			if not fugitive.deserted_sects.has(g.side) or (fugitive.alive and not fugitive.wanted_by.has(g.side)):
				return false
		if g.has("tree_attack") and (g.kind != "harvest" or not g.tree_attack is bool):
			return false
		if g.has("claim_since") and ((g.kind not in ["harvest",Protection.MISSION] and g.kind not in F.Rule.MISSIONS) or not g.claim_since is float or not is_finite(g.claim_since) or g.claim_since < 0 or g.claim_since > now):
			return false
		if g.kind == "tree_watch" and not g.back and not g.ids.is_empty():
			if has_watch or g.ids.size() != 1:
				return false
			has_watch = true
		for i in g.ids:
			if not i is int or i < 0 or i >= people.size() or duty.has(people[i]):
				return false
			var p: Resident = people[i]
			if g.kind in F.Rule.MISSIONS and (F.of(p) != g.side or (F.Roster.city(g.side) and not p.paid_guard)):
				return false
			if p.task != TASK or not p.alive or (F.of(p) != g.side and not (p.paid_guard and p.home_city == g.city)):
				return false
			if g.kind in [Protection.MISSION,Protection.WATCH,Raids.SCOUT,Supplies.FIELD,Supplies.VILLAGE,Jobs.ROAD,Jobs.HUNT,Raids.SHOP,Raids.ROAD,Economy.TRADE,"pursuit","harvest","tree_watch","fruit_delivery","fruit_sale","core_hunt","forge_hunt","ginseng"] and F.of(p) != g.side:
				return false
			duty[p] = g
		groups.append(g)
	for p: Resident in people:
		if p.alive and p.task == TASK and not duty.has(p):
			return false
	return true

static func carries(g: Dictionary, people: Array, p: Resident) -> bool:
	return g.get("kind") == Economy.TRADE and not g.get("settled",false) and not g.ids.is_empty() and people[g.ids[0]] == p

func escort(s, client: Resident) -> Resident:
	var g: Dictionary = duty.get(client,{})
	if not carries(g,s.all_people,client):
		return null
	var closest: Resident
	for i in range(1,g.ids.size()):
		var guard: Resident = s.all_people[g.ids[i]]
		if closest == null or guard.point.distance_squared_to(client.point) < closest.point.distance_squared_to(client.point):
			closest = guard
	return closest

func release(s, p: Resident) -> void:
	if not duty.has(p):
		return
	var g := duty[p]
	if g.has("haul") and s.all_people[g.haul.carrier] == p:
		Raids.unload(s,g,p)
	if carries(g,s.all_people,p):
		if not g.back:
			recall(s,g,"retreat")
		s.economy.unload(g,p)
		if not p.alive:
			g.success = false
			s.event_recorded.emit("%s · посланец %s погиб. На месте остались груз и %d серебра." % [F.NAMES[g.side],p.person_name,g.cash])
	g.ids.erase(s.all_people.find(p))
	duty.erase(p)
	if g.ids.is_empty() and not g.back:
		if g.kind in [Jobs.ROAD,Jobs.HUNT]:
			recall(s,g,"retreat")
		else:
			s.Post.failed_attack(s,g)
	if g.kind == Protection.WATCH and not g.back:
		s.news_recorded.emit("Лунный Луг · %s потеряла караул." % F.NAMES[g.side],p,-1)
	if g.kind == "tree_watch" and not g.back:
		s.news_recorded.emit("%s · дерево долголетия осталось без охраны." % F.NAMES[g.side],p,-1)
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
	# Founding guards start on scripted routes until their first paid shift.
	if p.paid_guard:
		p.managed = true
	p.task = TASK
	p.activity = TITLES[g.kind]
	if g.has("herb"):
		p.activity += " · " + Resident.Market.HERB_NAMES[g.herb]
	p.meditating = false
	p.reset_walk_recovery()
	travel(s, p, g)

func issue(s, kind: String, side: int, city: int, goal: Vector2, members: Array, days: float, target := -1) -> void:
	if members.size() < (1 if kind in [Protection.MISSION,Raids.SCOUT,Supplies.FIELD,Supplies.VILLAGE,Economy.TRADE,"envoy","harvest","fruit_delivery","ginseng","core_hunt","forge_hunt"] else 2) or members.size() > 5:
		return
	if F.Roster.city(side):
		var cost := members.size()*Economy.TRAVEL
		if kind not in F.Rule.MISSIONS or s.treasuries[side] < cost + s.guard_count(side)*s.GUARD_WAGE:
			return
		s.treasuries[side] -= cost
	elif not s.economy.finance(side,kind,members.size()):
		return
	var g := {"kind":kind, "side":side, "city":city, "goal":goal, "ids":[],
		"until":float(s.now + days * s.DAY), "back":false, "success":false}
	if kind == Raids.SCOUT:
		g.seen = {}
	if kind in F.Rule.MISSIONS:
		g.target = target
	if kind in [Supplies.FIELD,Supplies.VILLAGE]:
		g.herb = target
		g.units = 0
	if kind == Economy.TRADE:
		s.economy.load_cargo(g)
	if kind == Jobs.HUNT:
		g.quarry = target
	if kind == "pursuit":
		g.target = target
	if kind == "harvest":
		g.tree_attack = s.Post.owner(s) != side
	groups.append(g)
	for p in members:
		enlist(s, g, p)
	allow_travel_time(s,g)
	announce(s,g)

func allow_travel_time(s, g: Dictionary) -> void:
	# The mission's time budget starts after the slowest member's estimated walk.
	var longest := 0.0
	for id in g.ids:
		var p: Resident = s.all_people[id]
		var point := p.point
		var distance := 0.0
		for next in p.path:
			distance += point.distance_to(next)
			point = next
		longest = maxf(longest,distance / p.walking_speed())
	g.until += longest

func announce(s, g: Dictionary) -> void:
	var captain: Resident = s.all_people[g.ids[0]]
	event.emit(g.kind, [g.city, g.side, g.ids.duplicate(), g.goal])
	var title: String = TITLES[g.kind]
	if g.kind in F.Rule.MISSIONS:
		title += " · " + F.Rule.target_name(s,g.kind,g.target)
	s.news_recorded.emit("%s · %s · %s, отряд из %d чел." % [
		captain.faction, title, captain.person_name, g.ids.size()], captain, captain.home_city)

func dispatch(s, day: int, speaker: Resident) -> void:
	last_day = day
	for side in F.Roster.council_order:
		Council.meet(s, side, day, speaker)
	s.Post.dispatch(s,day,speaker)
	s.pharmacy.daily(s,day,speaker)
	Warrants.review(s,day,speaker)
	s.economy.dispatch(s,day,speaker)
	Jobs.dispatch(s,day,speaker)
	var raiding := day > 2 and Raids.priority(s)
	if raiding:
		Raids.dispatch(s,day,speaker)
		Raids.scout(s,day,speaker)
	Protection.dispatch(s,day,speaker)
	var cycle := int(day / 3.0)
	if day % 3 == 2:
		var kind: String = ["recon","intercept","patrol","patrol"][cycle % 4]
		var goal: Vector2 = [NORTH, ROAD, CROSSING, ROAD][cycle % 4]
		if not raiding and s.factions.enemies(F.CRIMSON, 1 if kind != "patrol" else F.BRANCHES):
			var size := clampi(reported_guards + 1, 2, 5) if kind == "intercept" else 2 + cycle % 4
			var team := volunteers(s, F.CRIMSON, size, speaker)
			issue(s, kind, F.CRIMSON, 1, goal, team, 0.6 if kind == "recon" else 2.0)
		if cycle % 2 == 0 and s.factions.enemies(F.BRANCHES, F.CRIMSON):
			issue(s,"patrol",F.BRANCHES,1,CROSSING,volunteers(s,F.BRANCHES,2 + cycle % 3,speaker),2.0)
	for side in Economy.SIDES:
		Supplies.dispatch(s,side,speaker)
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

	s.smithies.hunt_supplies(s,speaker)
	s.factions.rule.daily(s,day,speaker)

func travel(s, p: Resident, g: Dictionary) -> void:
	if g.kind in [Protection.MISSION,Protection.WATCH,Supplies.FIELD,Supplies.VILLAGE]:
		s.route_to(p,Council.home(g.side) if g.back else g.goal,-1)
		return
	if g.back and p.paid_guard:
		s.route_to(p,s.town.portals[p.home_city],p.home_city)
		return
	if not g.back and (g.kind in F.Rule.MISSIONS or g.kind in [Raids.SCOUT,Raids.SHOP,Economy.TRADE,"pursuit"]):
		s.route_to(p,g.goal,s.town.city_at(g.goal))
		return
	if not g.back and g.kind == "fruit_delivery":
		s.set_route(p,PackedVector2Array([g.goal]))
		return
	if not g.back and g.kind == "envoy":
		s.route_envoy(p,false)
		return
	var goal: Vector2 = Council.home(g.side) if g.back else g.goal
	s.route_to(p,goal,s.town.city_at(goal))

func recall(s, g: Dictionary, reason: String) -> void:
	if g.back:
		return
	s.Post.failed_attack(s,g)
	g.back = true
	Jobs.settle(s,g)
	if g.kind in ["core_hunt","forge_hunt"]:
		for id in g.ids:
			s.all_people[id].hunt_target = -1
	g.erase("claim_since")
	if g.kind == Protection.WATCH and reason == "retreat":
		g.success = false
		s.news_recorded.emit("Лунный Луг · караул покинул деревню." ,s.all_people[g.ids[0]],-1)
	if g.kind == "tree_watch" and reason == "retreat":
		g.success = false
		s.news_recorded.emit("%s · караул покинул дерево долголетия." % F.NAMES[g.side],s.all_people[g.ids[0]],-1)
	event.emit(reason,[g.kind, g.side, g.ids.duplicate(), g.success])
	for id in g.ids:
		var p: Resident = s.all_people[id]
		p.activity = "Отступает к своим" if reason == "retreat" else "Возвращается из дозора"
		if g.kind == "harvest" and reason != "retreat":
			p.activity = "Возвращается с плодом долголетия" if p.life.goods[4] > 0 else "Возвращается от дерева долголетия"
		travel(s,p,g)

func advance(s, day: int, hour: float, speaker: Resident) -> void:
	if day > last_day and hour >= 7:
		dispatch(s,day,speaker)
	for g in groups.duplicate():
		if g.ids.is_empty():
			groups.erase(g)
			continue
		if not g.back and g.kind in F.Rule.MISSIONS:
			s.factions.rule.advance(s,g,speaker)
			continue
		if not g.back and g.kind in [Protection.MISSION,Protection.WATCH]:
			Protection.advance(s,g,speaker)
			continue
		if not g.back and g.kind in ["harvest","tree_watch"]:
			s.Post.advance(s,g,speaker)
			continue
		if not g.back and g.kind in [Jobs.ROAD,Jobs.HUNT]:
			Jobs.advance(s,g,speaker)
			continue
		if not g.back and g.kind == Raids.SCOUT:
			var scout: Resident = s.all_people[g.ids[0]]
			if scout != speaker:
				Raids.observe(s,g,scout)
			continue
		if not g.back and g.kind in [Supplies.FIELD,Supplies.VILLAGE]:
			var worker: Resident = s.all_people[g.ids[0]]
			if worker != speaker:
				Supplies.advance(s,g,worker)
			continue
		if not g.back and g.kind == Raids.SHOP:
			Raids.shop(s,g,speaker)
			continue
		if g.kind == Economy.TRADE and not g.get("settled",false):
			var courier: Resident = s.all_people[g.ids[0]]
			for i in range(1,g.ids.size()):
				var guard: Resident = s.all_people[g.ids[i]]
				if guard != speaker:
					guard.activity = "Охраняет посланника · " + courier.person_name
					s.follow_carrier(guard,courier)
			if not g.back:
				if courier != speaker:
					Economy.trade(s,g,courier)
				continue
		if not g.back and g.kind == "pursuit":
			Warrants.advance(s,g,speaker)
			continue
		if not g.back and g.kind == "forge_hunt":
			var hunter: Resident = s.all_people[g.ids[0]]
			if hunter != speaker and (hunter.point.distance_to(g.goal) < 20.0 or hunter.path.is_empty() or s.now >= g.until):
				s.work_hunt(hunter,s.last_day)
			continue
		if not g.back and g.kind in s.Pharmacy.TASKS:
			var assignee: Resident = s.all_people[g.ids[0]]
			if assignee != speaker:
				s.pharmacy.advance(s,g,assignee)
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
				if g.kind == Economy.TRADE and not g.get("settled",false) and id != g.ids[0]:
					continue
				var home: bool = s.town.city_at(p.point) == p.home_city and not s.inside_gate_passage(p.point) if p.paid_guard else p.point.distance_to(Council.home(g.side)) < 22
				if home:
					if g.kind == Raids.SCOUT and g.success:
						Raids.report_home(s,g,p)
					if g.kind in [Supplies.FIELD,Supplies.VILLAGE]:
						Supplies.deliver(s,g,p)
					if g.kind == "forge_hunt":
						var reward: int = s.smithies.donate_extra(g.side,p,s.smithies.recipe(s,g.side,p))
						Economy.award(p,reward)
						g.success = reward > 0
					if g.kind in ["ginseng","core_hunt"]:
						s.pharmacy.return_supplies(s,g,p)
					if g.success:
						service[p.person_name] = service.get(p.person_name,0) + 1
						if F.of(p) == g.side and F.Roster.sect(g.side):
							Economy.award(p,Economy.SERVICE)
					release(s,p)
					if p.life.goods[4] > p.hidden_fruit:
						s.pharmacy.offer(s,p)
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
					allow_travel_time(s,g)
					announce(s,g)
				else:
					recall(s,g,"return")
				break
			if g.success:
				continue
			if g.kind not in ["intercept","sabotage"]:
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
		elif other == target or (s.factions.enemies(F.of(p), F.of(other)) and (other.paid_guard or F.of(other) >= F.Roster.CITY_COUNT)):
			theirs += s.combat_strength(other.strength(),other.cultivation,other.health())
	if theirs > ours * (2.5 if g.kind == "tree_watch" else 1.4):
		recall(s,g,"retreat")
		return true
	return false

func intercept(s, p: Resident) -> bool:
	var g := duty[p]
	if g.kind != "intercept" or g.success or g.back or g.ids.size() < 2 or not s.factions.enemies(g.side,g.city):
		return false
	var trader: Resident = s.closest_wildlife_person(p.point,14.0,func(m: Resident):
		if m.task not in [&"merchant",TASK] or s.town.city_at(m.point) >= 0 or not F.clear_path(s,p.point,m.point):
			return false
		if m.task == TASK:
			var cargo: Dictionary = duty.get(m,{})
			return carries(cargo,s.all_people,m) and not cargo.get("robbed",false) and s.factions.enemies(g.side,cargo.side)
		return not m.merchant_robbed and s.factions.enemies(F.CRIMSON,m.merchant_destination))
	if trader == null:
		return false
	var protector: Resident = escort(s,trader) if trader.task == TASK else s.escorts.get(trader)
	if protector != null and protector.alive and protector.point.distance_to(trader.point) < 12:
		return false
	if p.point.distance_to(trader.point) > 3:
		s.pursue(p,trader.point)
		return true
	return Raids.expedition(s,g,p,trader) if trader.task == TASK else Raids.merchant(s,g,p,trader)
