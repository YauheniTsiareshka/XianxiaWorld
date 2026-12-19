extends RefCounted

const F = preload("res://regional_factions.gd")
const R = preload("res://town_resident.gd")
const SIDE := F.BRANCHES
const ROAD := "road_watch"
const HUNT := "city_hunt"
const BAND := "band"
const FEES := {ROAD:120,HUNT:200,BAND:300}
const LABEL := {ROAD:"охрана дороги",HUNT:"опасный зверь",BAND:"разгром шайки"}
static var POSTS := F.Roster.city_values("post")

static func friendly(s, city: int) -> bool:
	return not s.economy.books[SIDE].closed and not s.factions.enemies(city,SIDE) and s.office_holder(city,&"lord") != null

static func funded(s, city: int, kind: String) -> bool:
	return friendly(s,city) and s.treasuries[city] >= FEES[kind] + s.GUARD_WAGE * s.guard_count(city)

static func pay(s, city: int, kind: String) -> void:
	var fee: int = FEES[kind]
	s.economy.earn(SIDE,fee)
	s.economy.books[SIDE].fees += fee
	s.event_recorded.emit("Оплата секты · %s · %s · %d серебра." % [R.Town.DESTINATIONS[city],LABEL[kind],fee])

# Existing petitions are settled once, when the joint posting closes.
static func band_won(s, cities: Array) -> void:
	for city in cities:
		if funded(s,city,BAND):
			s.treasuries[city] -= FEES[BAND]
			pay(s,city,BAND)

static func valid(g: Dictionary, now: float) -> bool:
	if g.kind not in [ROAD,HUNT]:
		return true
	if g.side != SIDE or g.ids.size() > 2 or (not g.back and (g.success or g.ids.is_empty())):
		return false
	if g.kind == HUNT:
		return g.get("quarry") is int and g.quarry >= 0
	return g.goal == POSTS[g.city] and (not g.has("watch_start") or (g.watch_start is float and is_finite(g.watch_start) and g.watch_start >= 0 and g.watch_start <= now))

static func dispatch(s, day: int, speaker: R) -> void:
	if day < 4 or day % 5 != 4 or s.campaigns.groups.any(func(g): return g.kind in [ROAD,HUNT] and not g.back):
		return
	var team: Array = s.campaigns.volunteers(s,SIDE,2,speaker)
	if team.size() < 2:
		return
	for offset in POSTS.size():
		var city := (floori(day/5.0)+offset) % POSTS.size()
		if not funded(s,city,ROAD):
			continue
		var goal: Vector2 = POSTS[city]
		var prey = s.wildlife.hunt_target(goal,135.0,func(b): return b.berserk or b.rank >= 3 or b.target != null)
		var hunt := prey != null and funded(s,city,HUNT)
		var kind := HUNT if hunt else ROAD
		var before: int = s.campaigns.groups.size()
		s.campaigns.issue(s,kind,SIDE,city,prey.point if hunt else goal,team,3.0,prey.id if hunt else -1)
		if s.campaigns.groups.size() > before:
			s.treasuries[city] -= FEES[kind]
			s.event_recorded.emit("Заказ лорда · %s · %s · залог %d серебра." % [R.Town.DESTINATIONS[city],LABEL[kind],FEES[kind]])
		return

# City silver stays in escrow until a verified victory or a full watch.
static func settle(s,g: Dictionary) -> void:
	if g.kind not in [ROAD,HUNT]:
		return
	if g.success and friendly(s,g.city):
		pay(s,g.city,g.kind)
	else:
		g.success = false
		s.treasuries[g.city] += FEES[g.kind]

static func victory(s, id: int, attacker: Variant) -> void:
	if not attacker is R or not s.campaigns.duty.has(attacker):
		return
	var g: Dictionary = s.campaigns.duty[attacker]
	if g.kind == HUNT and not g.back and g.quarry == id and s.now < g.until:
		g.success = true
		s.campaigns.recall(s,g,"return")

static func advance(s,g: Dictionary,speaker: R) -> void:
	var hunt: bool = g.kind == HUNT
	var prey = s.wildlife.visible_beast(g.quarry) if hunt else null
	if s.now >= g.until or not friendly(s,g.city) or (hunt and prey == null):
		s.campaigns.recall(s,g,"return")
		return
	if hunt:
		g.goal = prey.point
	var present := 0
	for id in g.ids.duplicate():
		var p: R = s.all_people[id]
		if p == speaker or g.back:
			continue
		var distance := p.point.distance_to(g.goal)
		if hunt:
			if distance <= s.npc_attack_reach(p,s.HUNT_REACH) and s.local_segment_clear(p.point,g.goal):
				p.path.clear()
				p.path_index = 0
				s.hunt_strike(p,prey,s.last_day)
			elif p.path.is_empty() or p.path[-1].distance_to(g.goal) > 2:
				s.route_to(p,g.goal,s.town.city_at(g.goal))
		elif distance > 12:
			if p.path.is_empty():
				s.campaigns.travel(s,p,g)
		else:
			present += 1
			var enemy: R = s.closest_wildlife_person(p.point,12,func(q:R): return q.role == "Бандит" and s.bandit_strike_clear(p.point,q.point))
			if enemy != null:
				if p.point.distance_to(enemy.point) > s.npc_attack_reach(p,s.BANDIT_REACH):
					s.pursue(p,enemy.point)
				else:
					s.attack_target(p,enemy,p.strength()*0.30,s.BANDIT_REACH,func(hit:float,source:Vector2):
						s.damage_person(enemy,hit,false,false,"охрана дороги",source,null,p))
			else:
				var beast = s.wildlife.hunt_target(p.point,s.npc_attack_reach(p,s.HUNT_REACH),func(b): return b.target is R and s.local_segment_clear(p.point,b.point))
				if beast != null:
					s.hunt_strike(p,beast,s.last_day)
	if not hunt:
		if present == 0:
			g.erase("watch_start")
		elif not g.has("watch_start"):
			g.watch_start = s.now
		elif s.now - g.watch_start >= 0.25 * s.DAY:
			g.success = true
			s.campaigns.recall(s,g,"return")
