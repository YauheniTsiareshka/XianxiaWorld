extends RefCounted

const Town = preload("res://region17_town.gd")
const Resident = preload("res://town_resident.gd")
const Sect = preload("res://three_branches.gd")
const Merits = preload("res://sect_merits.gd")

const MAX_PARTY := 3
const INFLUENCE_GAIN := 10
const INFLUENCE_LIMIT := 100
var influence := Town.Roster.ints(Town.Roster.CITY_COUNT)

# One posting per named gang, even when several cities petition the head.
# The disciple's existing merit book is the only record of ownership.
var postings := {}
var hero := Merits.new()

static func find_band(bands: Array, target: String) -> Dictionary:
	for group in bands:
		if group.name == target:
			return group
	return {}

static func active(group: Dictionary) -> bool:
	return not group.is_empty() and group.members.any(func(p: Resident): return p.alive)

func assignees(sect: Sect) -> Dictionary:
	var names := {}
	if not hero.band.is_empty():
		names[hero.band] = "ты"
	for p in sect.members.values():
		if p.alive and p.merits != null and not p.merits.band.is_empty():
			var target: String = p.merits.band
			names[target] = (names[target] + ", " if names.has(target) else "") + p.person_name
	return names

func available(sect: Sect, bands: Array, target: String) -> bool:
	return postings.has(target) and not assignees(sect).has(target) and active(find_band(bands, target))

func review(inbox: Dictionary, bands: Array, head: Resident, now: float) -> PackedStringArray:
	var events := PackedStringArray()
	if head == null or head.point.distance_to(Town.SECT_COURT) > 12.0:
		return events
	for city in inbox:
		var letter: Dictionary = inbox[city]
		if letter.get("decision", &"pending") != &"pending":
			continue
		var target: String = letter.band
		if not active(find_band(bands, target)):
			letter.decision = &"declined"
			events.append("Глава %s отклонил просьбу · шайка «%s» уже распалась." % [head.person_name, target])
			continue
		letter.decision = &"approved"
		if not postings.has(target):
			postings[target] = {"city": city, "cities": [city], "issued": now}
			events.append("Глава %s объявил поручение · разгромить шайку «%s»." % [head.person_name, target])
		elif city not in postings[target].cities:
			postings[target].cities.append(city)
	return events

func influence_text(city: int) -> String:
	return "Влияние секты · %d/%d" % [influence[city], INFLUENCE_LIMIT]

func influence_overview() -> String:
	var lines := PackedStringArray()
	for city in Town.DESTINATIONS.size():
		lines.append("%s · %d/%d" % [Town.DESTINATIONS[city], influence[city], INFLUENCE_LIMIT])
	lines.append("\nЗа разгром шайки влияние растёт на %d в каждом городе, который попросил о помощи." % INFLUENCE_GAIN)
	return "\n".join(lines)

func close(target: String, inbox: Dictionary, helped: bool) -> PackedStringArray:
	var events := PackedStringArray()
	if helped:
		for city in postings[target].cities:
			var gain := mini(INFLUENCE_GAIN, INFLUENCE_LIMIT - influence[city])
			if gain > 0:
				influence[city] += gain
				events.append("%s · %s (+%d) за разгром шайки «%s»." % [Town.DESTINATIONS[city], influence_text(city), gain, target])
	postings.erase(target)
	for letter in inbox.values():
		if letter.band == target and letter.get("decision") == &"approved":
			letter.decision = &"closed"
	return events

func participants(sect: Sect, target: String) -> Array[Resident]:
	var party: Array[Resident] = []
	for p in sect.members.values():
		if p.alive and p.merits != null and p.merits.band == target:
			party.append(p)
	return party

func volunteers(sect: Sect, speaker: Resident) -> Array[Resident]:
	var candidates: Array[Resident] = []
	for pupil in sect.members.values():
		if not pupil.alive or pupil == speaker or pupil.office != &"disciple" or pupil.merits == null or pupil.merits.task >= 0:
			continue
		if pupil.task != &"sect" or pupil.cultivation.breaking_through() or pupil.rival != null:
			continue
		if pupil.point.distance_to(Town.SECT_COURT) > 10 or pupil.injury().severity != 0:
			continue
		candidates.append(pupil)
	return candidates

func restore_state(data: Variant, sect: Sect, bands: Array, inbox: Dictionary, now: float, scores: Variant) -> bool:
	if not scores is PackedInt32Array or scores.size() != Town.CITY_NAMES.size():
		return false
	for score in scores:
		if score < 0 or score > INFLUENCE_LIMIT:
			return false
	if not data is Dictionary:
		return false
	data = data.duplicate(true)
	for target in data:
		var job: Variant = data[target]
		if not target is String or find_band(bands, target).is_empty() or not job is Dictionary:
			return false
		if not job.get("city") is int or job.city < 0 or job.city >= Town.CITY_NAMES.size():
			return false
		if not job.get("issued") is float or not is_finite(job.issued) or job.issued < 0 or job.issued > now:
			return false
		if not job.has("cities"):
			job.cities = [job.city]
		if not job.cities is Array or job.city not in job.cities:
			return false
		for city in job.cities:
			if not city is int or city < 0 or city >= scores.size() or job.cities.count(city) != 1:
				return false
	for city in inbox:
		var letter: Dictionary = inbox[city]
		if letter.get("decision") == &"approved":
			if not data.has(letter.band):
				return false
			if city not in data[letter.band].cities:
				data[letter.band].cities.append(city)
	var books := [hero]
	for p in sect.members.values():
		if p.merits != null and not p.merits.band.is_empty():
			if not p.alive:
				return false
			books.append(p.merits)
	var taken := {}
	for book: Merits in books:
		if book.band.is_empty():
			continue
		var group := find_band(bands, book.band)
		var count: int = taken.get(book.band, 0)
		if group.is_empty() or count >= MAX_PARTY or (count > 0 and not book.joint):
			return false
		if book.progress == Merits.BAND_DEFEATED:
			if active(group) or data.has(book.band):
				return false
		elif not data.has(book.band):
			return false
		# A solo assignment occupies the entire posting.
		taken[book.band] = count + 1 if book.joint else MAX_PARTY
	influence = scores.duplicate()
	postings = data
	return true
