extends RefCounted

const F = preload("res://regional_factions.gd")
const Resident = preload("res://town_resident.gd")
const Grove = preload("res://longevity_grove.gd")
const Council = preload("res://sect_council.gd")
const Calendar = preload("res://world_calendar.gd")
const RADIUS := 12.0

# The active watch is the title to the tree. Never save an independent owner.
static func watch(s) -> Dictionary:
	for g in s.campaigns.groups:
		if g.kind == "tree_watch" and not g.back and not g.ids.is_empty():
			return g
	return {}

static func owner(s) -> int:
	return watch(s).get("side", F.NONE)

static func contested(s) -> bool:
	var side := owner(s)
	for g in s.campaigns.groups:
		if g.kind != "harvest" or g.back or g.side == side:
			continue
		for id in g.ids:
			if s.all_people[id].point.distance_squared_to(g.goal) <= RADIUS * RADIUS:
				if s.factions.enemies(side, g.side):
					return true
				side = g.side
				break
	return false

static func can_pick(s, side: int) -> bool:
	var holder := owner(s)
	return (holder == F.NONE or side == holder) and not contested(s)

static func status(s) -> String:
	var g := watch(s)
	var title := "Дерево без охраны"
	if not g.is_empty():
		title = "%s · охрана — %s" % [F.NAMES[g.side], s.all_people[g.ids[0]].person_name]
	return ("Бой за дерево · " if contested(s) else "") + title

# Before anyone has secured the tree, two hostile expeditions can still fight.
static func opposed(s, side: int, holder: int) -> bool:
	if holder != F.NONE:
		return s.factions.enemies(side,holder)
	for other in F.Roster.sect_ids:
		if s.factions.enemies(side,other):
			return true
	return false

static func failed_attack(s, g: Dictionary) -> void:
	if g.get("tree_attack",false) and not g.success and opposed(s,g.side,owner(s)):
		var failures: Dictionary = s.campaigns.tree_failures
		failures[g.side] = mini(3,failures[g.side] + 1)

static func elder(p: Resident) -> bool:
	return p.office in [&"elder",&"crimson_elder"]

static func dispatch(s, day: int, speaker: Resident) -> void:
	if day % Calendar.DAYS_PER_SEASON != 7 or s.grove.points.is_empty():
		return
	var holder := owner(s)
	for side in F.Roster.council_order:
		var relief: bool = side == holder
		if not relief and holder != F.NONE and not s.factions.enemies(side,holder):
			continue
		var losses: int = s.campaigns.tree_failures[side]
		var size := 1 if relief else 2 + losses
		var team: Array = s.campaigns.volunteers(s,side,size,speaker)
		if not relief and losses >= 2 and not team.is_empty():
			for p: Resident in s.living:
				if elder(p) and F.of(p) == side and p != speaker and not s.Pharmacy.teacher(p) and Council.available(p,side):
					if team.size() == size:
						team.pop_back()
					team.append(p)
					break
		if team.size() >= (1 if relief else 2):
			s.campaigns.issue(s,"harvest",side,1,s.grove.points[Grove.TREE],team,3.0)

static func advance(s, g: Dictionary, speaker: Resident) -> void:
	if s.grove.points.is_empty() or g.goal != s.grove.points[Grove.TREE]:
		s.campaigns.recall(s,g,"return")
		return
	if g.kind == "tree_watch":
		var guard: Resident = s.all_people[g.ids[0]]
		if guard == speaker:
			return
		var distance := guard.point.distance_to(g.goal)
		if distance > RADIUS:
			s.campaigns.recall(s,g,"retreat")
		elif distance > 1.5:
			if guard.path.is_empty() or guard.path[-1].distance_to(g.goal) > RADIUS:
				s.set_route(guard,PackedVector2Array([g.goal]))
		else:
			guard.activity = s.campaigns.TITLES.tree_watch
			# Leave the morning of a new crop for visiting members of the sect.
			var ripe_day: int = s.grove.ready[Grove.TREE]
			if guard.rival == null and s.now >= (ripe_day + 0.5) * s.DAY:
				s.harvest_longevity(guard,Grove.TREE)
		return

	var old := watch(s)
	var relief: bool = old.get("side",F.NONE) == g.side
	if s.now >= g.until or (not relief and not old.is_empty() and not s.factions.enemies(g.side,old.side)):
		s.campaigns.recall(s,g,"return")
		return
	var candidate: Resident
	var has_pupil := false
	for id in g.ids:
		var p: Resident = s.all_people[id]
		if not elder(p):
			has_pupil = true
		if p == speaker or p.rival != null:
			continue
		if p.point.distance_to(g.goal) <= s.LOOT_REACH and s.loot_reachable(p.point,g.goal):
			if candidate == null and not elder(p):
				candidate = p
			p.path.clear()
			p.path_index = 0
		elif p.path.is_empty():
			s.campaigns.travel(s,p,g)
	if not has_pupil:
		s.campaigns.recall(s,g,"retreat")
		return
	if candidate == null or contested(s) or (not relief and not old.is_empty()):
		g.erase("claim_since")
		return
	if not relief:
		if not g.has("claim_since"):
			g.claim_since = s.now
		candidate.activity = "Закрепляется у дерева долголетия"
		if s.now - g.claim_since < s.DAY / 24.0:
			return
	else:
		s.campaigns.recall(s,old,"return")
	station(s,g,candidate,relief)

static func station(s, g: Dictionary, guard: Resident, relief: bool) -> void:
	var id: int = s.all_people.find(guard)
	g.ids.erase(id)
	g.erase("claim_since")
	g.success = true
	s.campaigns.tree_failures[g.side] = 0
	var post := {"kind":"tree_watch", "side":g.side, "city":g.city, "goal":g.goal,
		"ids":[id], "until":0.0, "back":false, "success":true}
	s.campaigns.groups.append(post)
	s.campaigns.duty[guard] = post
	guard.activity = s.campaigns.TITLES.tree_watch
	var action := "смена караула" if relief else "дерево долголетия под контролем секты"
	s.news_recorded.emit("%s · %s · на посту %s." % [guard.faction,action,guard.person_name],guard,-1)
	s.campaigns.event.emit("tree_relief" if relief else "tree_claim",[g.side,id])
	# A companion at the trunk can carry the harvest home. Otherwise it stays with the guard.
	var picked := false
	for other in g.ids:
		var courier: Resident = s.all_people[other]
		if not elder(courier) and courier.rival == null and s.harvest_longevity(courier,Grove.TREE):
			picked = true
			break
	if not picked and not relief:
		s.harvest_longevity(guard,Grove.TREE)
	if g.ids.is_empty():
		s.campaigns.groups.erase(g)
	else:
		s.campaigns.recall(s,g,"return")
