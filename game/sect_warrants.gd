extends RefCounted

const Resident = preload("res://town_resident.gd")
const F = preload("res://regional_factions.gd")
const BOUNTY := 250

static func review(s, day: int, speaker: Resident) -> void:
	for target: Resident in s.living:
		for side in target.deserted_sects:
			var head: Resident = s.Pharmacy.head(s,side)
			if head == null:
				continue
			var posted := target.wanted_by.has(side)
			if not posted:
				target.wanted_by.append(side)
				s.news_recorded.emit("%s · %s объявляет розыск. Цель — %s. За победу %d заслуг, за доставку плода алхимику ещё %d." % [
					F.NAMES[side],head.person_name,target.person_name,BOUNTY,s.Pharmacy.REWARD],head,-1)
			if (posted and day % 3 != 0) or searching(s,side):
				continue
			var team: Array = s.campaigns.volunteers(s,side,2,speaker)
			s.campaigns.issue(s,"pursuit",side,1,target.point,team,2.0,s.all_people.find(target))

static func searching(s, side: int) -> bool:
	for g in s.campaigns.groups:
		if g.kind == "pursuit" and g.side == side and not g.ids.is_empty():
			return true
	return false

static func bulletin(s, side: int) -> String:
	var names := PackedStringArray()
	for target: Resident in s.living:
		if target.wanted_by.has(side):
			names.append(target.person_name)
	if names.is_empty():
		return "Сейчас в розыске никого нет."
	return "В розыске · %s\nЗа победу +%d заслуг. За передачу плода алхимику +%d." % [
		", ".join(names),BOUNTY,s.Pharmacy.REWARD]

static func resolve(s, target: Resident, hero_book: Resident.Merits, killer: Resident, by_hero: bool) -> void:
	var side: int = s.factions.hero if by_hero else (F.of(killer) if killer != null and killer.alive else F.NONE)
	var paid := target.wanted_by.has(side)
	target.wanted_by.clear()
	if not paid:
		return
	if by_hero:
		if side != F.BRANCHES:
			s.pharmacy.balances[side] += BOUNTY
		else:
			s.Pharmacy.reward(hero_book,BOUNTY)
		s.event_recorded.emit("Розыск · %s побеждён. Получено %d заслуг." % [target.person_name,BOUNTY])
	else:
		if killer.merits == null:
			killer.merits = Resident.Merits.new()
		s.Pharmacy.reward(killer.merits,BOUNTY)
		if killer.office == &"disciple":
			killer.role = killer.merits.title()
		s.news_recorded.emit("%s · %s получает %d заслуг за победу над беглецом %s." % [
			F.NAMES[side],killer.person_name,BOUNTY,target.person_name],killer,-1)
	for g in s.campaigns.groups:
		if g.kind == "pursuit" and not g.back and g.side == side and s.all_people[g.target] == target:
			g.success = killer != null and s.campaigns.duty.get(killer) == g
			g.goal = target.point

static func advance(s, g: Dictionary, speaker: Resident) -> void:
	var target: Resident = s.all_people[g.target]
	if s.now >= g.until or (target.alive and g.ids.size() < 2):
		s.campaigns.recall(s,g,"return" if s.now >= g.until else "retreat")
		return
	if not target.alive:
		# Let the ordinary loot collector pick up the actual fruit, if it is still there.
		if not g.success or not s.remains.any(func(body): return body.point == g.goal and body.longevity[4] > 0):
			s.campaigns.recall(s,g,"return")
			return
	var regroup := true
	for id in g.ids:
		var hunter: Resident = s.all_people[id]
		if hunter == speaker or hunter.rival != null:
			regroup = false
			continue
		var distance := hunter.point.distance_to(target.point)
		if target.alive and distance < 45:
			g.goal = target.point
		if hunter.point.distance_to(g.goal) > (3.0 if target.alive else s.LOOT_REACH):
			regroup = false
			if hunter.path.is_empty() or hunter.path[-1].distance_to(g.goal) > 4:
				s.campaigns.travel(s,hunter,g)
	if regroup and target.alive and target.point.distance_to(g.goal) >= 45:
		s.campaigns.recall(s,g,"return")
