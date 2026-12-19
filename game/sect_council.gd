extends RefCounted

const F = preload("res://regional_factions.gd")
const Resident = preload("res://town_resident.gd")
const Town = preload("res://region17_town.gd")
const Sect = preload("res://three_branches.gd")

static func home(side: int) -> Vector2:
	return Town.Roster.court(side)

static func available(p: Resident, side: int) -> bool:
	return p.alive and not p.pending_fruit() and p.task in [&"sect", &"crimson"] and p.mountain_id < 0 and p.rival == null \
		and p.point.distance_to(home(side)) <= 32.0 and p.injury().severity == 0 \
		and p.cultivation != null and not p.cultivation.breaking_through() \
		and (p.merits == null or p.merits.band.is_empty())

static func appoint(s, p: Resident, office: StringName, title: String) -> void:
	p.office = office
	p.role = title
	s.news_recorded.emit("%s · %s — %s." % [p.faction, p.person_name, title], p, -1)
	s.campaigns.event.emit("appointment", [p.person_name, office])

static func score(s, p: Resident) -> float:
	var service: int = s.campaigns.service.get(p.person_name, 0)
	if p.merits != null:
		service += int(p.merits.earned / 80.0)
	return p.cultivation.rank + minf(2.0, service * 0.1)

static func meet(s, side: int, day: int, speaker: Resident) -> void:
	var red := side == F.CRIMSON
	var head_job := &"crimson_head" if red else &"sect_head"
	var elder_job := &"crimson_elder" if red else &"elder"
	var head_title := "Глава Багровой Звезды" if red else "Глава секты"
	var elder_title := "Старейшина Багровой Звезды" if red else "Старейшина"
	var head: Resident
	var scout: Resident
	var voters: Array[Resident] = []
	var elders := 0
	for p: Resident in s.living:
		if F.of(p) != side:
			continue
		if p.office == head_job:
			head = p
		if p.office == &"crimson_scout":
			scout = p
		if p.office == elder_job:
			elders += 1
		if p != speaker and p.office in [elder_job, &"crimson_scout", &"crimson_pupil", &"disciple"] and available(p, side):
			voters.append(p)
	voters.sort_custom(func(a: Resident,b: Resident): return score(s,a) > score(s,b))
	if head == null and not voters.is_empty():
		head = voters.pop_front()
		if head.office == elder_job:
			elders -= 1
		if head == scout:
			scout = null
		appoint(s, head, head_job, head_title)
	if head == null:
		return
	# The sole emergency seat requires Foundation and proven service.
	if elders < 5:
		for p in voters:
			var veteran: bool= elders==0 and p.cultivation.rank>=11 and ((p.merits!=null and p.merits.earned>=30) or s.campaigns.service.get(p.person_name,0)>=3)
			if p.office != elder_job and (p.cultivation.rank >= 21 or veteran):
				if p == scout:
					scout = null
				appoint(s, p, elder_job, elder_title)
				if s.border_response!=null:
					s.border_response.counts.promotions+=1
				break
	if red and scout == null:
		for p in voters:
			if p.office == &"crimson_pupil":
				appoint(s, p, &"crimson_scout", "Дозорный Багровой Звезды")
				break
	if day % 10 != 0 or head == speaker or not available(head, side):
		return
	for elder in voters:
		if elder.office != elder_job or elder.cultivation.rank < 31 or score(s, elder) <= score(s, head):
			continue
		# A nonlethal contest compares current power, reserves and service.
		var won := contest_power(s, elder) > contest_power(s, head)
		s.campaigns.event.emit("challenge", [elder.person_name, head.person_name, won])
		s.news_recorded.emit("%s оспаривает главенство. В поединке побеждает %s." % [
			elder.person_name, elder.person_name if won else head.person_name], head, -1)
		if won:
			if red:
				elder.scrolls[F.Cultivation.CRIMSON] += head.scrolls[F.Cultivation.CRIMSON]
				head.scrolls[F.Cultivation.CRIMSON] = 0
			appoint(s, head, elder_job, elder_title)
			appoint(s, elder, head_job, head_title)
		break

static func contest_power(s, p: Resident) -> float:
	return score(s, p) * s.combat_strength(p.strength(), p.cultivation, p.health())
