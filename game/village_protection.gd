extends RefCounted

const F = preload("res://regional_factions.gd")
const R = preload("res://town_resident.gd")
const Town = preload("res://region17_town.gd")
const MISSION := "village_claim"
const WATCH := "village_watch"
const POST := Town.VILLAGE + Vector2(0, 3)
const RADIUS := 14.0
const RESERVE := 100
const LIMIT := 60
const INTERVAL := 5

# Only a living guard on duty confers protection. No second ownership record.
static func watch(s) -> Dictionary:
	for g in s.campaigns.groups:
		if g.kind == WATCH and not g.back and not g.ids.is_empty():
			var p: R = s.all_people[g.ids[0]]
			if p.alive and p.point.distance_to(POST) <= RADIUS:
				return g
	return {}

static func enemy_present(s,side: int) -> bool:
	for g in s.campaigns.groups:
		if g.kind not in [MISSION,WATCH] or g.back or not s.factions.enemies(side,g.side):
			continue
		for id in g.ids:
			if s.all_people[id].point.distance_to(POST) <= RADIUS:
				return true
	return false

static func status(s) -> String:
	var g := watch(s)
	if g.is_empty():
		return "Без покровителя"
	var label := "Покровитель · %s\nКараул · %s" % [F.NAMES[g.side],s.all_people[g.ids[0]].person_name]
	if enemy_present(s,g.side):
		label += "\nБой за деревню · дань приостановлена"
	return label

static func tribute(s,day: int) -> void:
	var v = s.village
	if day <= v.last_tribute_day or day % INTERVAL != 0:
		return
	v.last_tribute_day = day
	var g := watch(s)
	if g.is_empty() or v.elder(s) == null or s.economy.books[g.side].closed or enemy_present(s,g.side):
		return
	var amount := clampi(floori((v.treasury-RESERVE)*0.1),0,LIMIT)
	if amount == 0:
		return
	v.treasury -= amount
	s.economy.earn(g.side,amount)
	s.economy.books[g.side].tribute += amount
	var guard: R = s.all_people[g.ids[0]]
	s.campaigns.event.emit("village_tribute",[g.side,amount])
	s.news_recorded.emit("Лунный Луг выплатил дань · %s получила %d серебра." % [F.NAMES[g.side],amount],guard,-1)

static func dispatch(s,day: int,speaker: R) -> void:
	if day % 6 != 4 or s.village.elder(s) == null:
		return
	var w = s.campaigns
	var current := watch(s)
	for side in F.Roster.sect_ids:
		var relief: bool = current.get("side",F.NONE) == side
		if relief and (s.now < current.until or enemy_present(s,side)):
			continue
		if not relief and not current.is_empty() and not s.factions.enemies(side,current.side):
			continue
		if w.groups.any(func(g): return g.kind == MISSION and g.side == side and not g.back and not g.ids.is_empty()):
			continue
		var size := 1 if relief else 2
		var team: Array = w.volunteers(s,side,size,speaker)
		# A senior cultivator may lead a counter-expedition when pupils are away.
		if not relief and not current.is_empty() and team.size() < size and day % 12 == 10:
			for p: R in s.living:
				if p != speaker and F.of(p) == side and s.Post.elder(p) and not s.Pharmacy.teacher(p) and w.Council.available(p,side):
					team.append(p)
					size = team.size()
					break
		if team.size() == size:
			w.issue(s,MISSION,side,Town.VILLAGE_CITY,POST,team,6.0)

static func advance(s,g: Dictionary,speaker: R) -> void:
	var w = s.campaigns
	if g.kind == WATCH:
		var guard: R = s.all_people[g.ids[0]]
		if guard.point.distance_to(POST) > RADIUS:
			w.recall(s,g,"retreat")
		elif guard != speaker and not enemy_present(s,g.side) and not s.village.defend(s,guard,s.last_day):
			guard.activity = w.TITLES[WATCH]
			if guard.point.distance_to(POST) > 2.0 and guard.path.is_empty():
				s.route_to(guard,POST,-1)
		return

	var old := watch(s)
	if old.is_empty():
		for post in w.groups:
			if post.kind == WATCH and not post.back and not post.ids.is_empty():
				w.recall(s,post,"retreat")
	var relief: bool = old.get("side",F.NONE) == g.side
	if s.now >= g.until or s.village.elder(s) == null or (not old.is_empty() and not relief and not s.factions.enemies(g.side,old.side)):
		w.recall(s,g,"return")
		return
	var candidate: R
	for id in g.ids:
		var p: R = s.all_people[id]
		if p == speaker or p.rival != null:
			continue
		if p.point.distance_to(POST) <= 4.0:
			if candidate == null:
				candidate = p
			p.path.clear()
			p.path_index = 0
		elif p.path.is_empty():
			w.travel(s,p,g)
	if candidate == null or enemy_present(s,g.side) or (not relief and not old.is_empty()):
		g.erase("claim_since")
		return
	if relief:
		w.recall(s,old,"return")
	else:
		if not g.has("claim_since"):
			g.claim_since = s.now
		candidate.activity = "Договаривается со старостой о покровительстве"
		if s.now - g.claim_since < s.DAY / 12.0:
			return
	var id: int = s.all_people.find(candidate)
	g.ids.erase(id)
	g.erase("claim_since")
	g.success = true
	var post := {"kind":WATCH,"side":g.side,"city":Town.VILLAGE_CITY,"goal":POST,"ids":[id],
		"until":float(s.now + 12*s.DAY),"back":false,"success":true}
	w.groups.append(post)
	w.duty[candidate] = post
	candidate.activity = w.TITLES[WATCH]
	w.event.emit("village_relief" if relief else "village_claimed",[g.side,id])
	var action := "сменила караул" if relief else "взяла деревню под покровительство"
	s.news_recorded.emit("Лунный Луг · %s %s. На посту %s." % [F.NAMES[g.side],action,candidate.person_name],candidate,-1)
	if g.ids.is_empty():
		w.groups.erase(g)
	else:
		w.recall(s,g,"return")
