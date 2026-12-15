extends RefCounted

const Town = preload("res://region17_town.gd")
const Resident = preload("res://town_resident.gd")
const TASKS := [&"sect_envoy", &"envoy_return"]
const REPORT_DAYS := 4
const RETRY_DAYS := 1
const REPEAT_DAYS := 3

# Physical evidence, witnesses on the road, and the two ends of the postal
# journey have separate knowledge. Only a courier at the court writes inbox.
var tracks := {}
var witnesses := {}
var reports := {}
var letters := {}
var inbox := {}

func mark_road(band: String, point: Vector2, day: int) -> void:
	tracks[band] = {"band": band, "point": point, "day": day, "raid": false}

func observe(person: Resident, people: Array, from: Vector2, city: int, day: int) -> void:
	if tracks.is_empty() and witnesses.is_empty():
		return
	var id := -1
	for trace in tracks.values():
		if day - trace.day >= REPORT_DAYS:
			continue
		var closest := Geometry2D.get_closest_point_to_segment(trace.point, from, person.point)
		if closest.distance_squared_to(trace.point) <= 25.0 * 25.0:
			if id < 0:
				id = people.find(person)
			if id >= 0 and witnesses.get(id, {}).get("day", -1) <= trace.day:
				witnesses[id] = trace
	if city >= 0 and not witnesses.is_empty():
		if id < 0:
			id = people.find(person)
		if witnesses.has(id):
			var trace: Dictionary = witnesses[id]
			witnesses.erase(id)
			if day - trace.day < REPORT_DAYS:
				report(city, trace.band, trace.day, false)

func report(city: int, band: String, day: int, raid: bool) -> void:
	var previous: Dictionary = reports.get(city, {})
	if not previous.is_empty() and (previous.day > day or (previous.day == day and previous.raid)):
		return
	reports[city] = {"band": band, "day": day, "raid": raid}

func expire(day: int) -> void:
	for ledger: Dictionary in [tracks, witnesses, reports]:
		for key in ledger.keys():
			if day - ledger[key].day >= REPORT_DAYS:
				ledger.erase(key)

func needed(city: int, day: int) -> bool:
	if not reports.has(city) or day - reports[city].day >= REPORT_DAYS:
		return false
	if not letters.has(city):
		return true
	var last: Dictionary = letters[city]
	if last.phase in TASKS:
		return false
	if last.phase == &"lost":
		return day - last.sent >= RETRY_DAYS
	var report_item: Dictionary = reports[city]
	return day - last.sent >= REPEAT_DAYS and (report_item.day > last.day or report_item.band != last.band or (report_item.raid and not last.raid))

func dispatch(city: int, lord: String, id: int, day: int) -> void:
	var letter: Dictionary = reports[city].duplicate()
	letter.merge({"lord": lord, "envoy": id, "sent": day, "phase": &"sect_envoy"})
	letters[city] = letter

func deliver(city: int, day: int) -> void:
	var letter: Dictionary = letters[city]
	letter.phase = &"envoy_return"
	inbox[city] = {"lord": letter.lord, "band": letter.band, "raid": letter.raid, "day": day}

func death(person: Resident, id: int) -> void:
	witnesses.erase(id)
	if person.task in TASKS:
		letters[person.home_city].phase = &"lost" if person.task == &"sect_envoy" else &"missing"

func city_reply(city: int, people: Array) -> String:
	if not letters.has(city):
		if reports.has(city):
			return "Нам сообщили о шайке «%s». Ищу посланника для секты." % reports[city].band
		return "Пока не отправляли просьб в секту."
	var letter: Dictionary = letters[city]
	var name: String = people[letter.envoy].person_name
	if letter.phase == &"home":
		return "%s вернулся из секты. Просьба о помощи против шайки «%s» принята к рассмотрению." % [name, letter.band]
	return "Посланник %s отправился в секту просить помощи против шайки «%s». Ждём его возвращения." % [name, letter.band]

func sect_reply(assignees := {}) -> String:
	var lines := PackedStringArray()
	for city in Town.CITY_NAMES.size():
		if inbox.has(city):
			var letter: Dictionary = inbox[city]
			var incident := "штурм города" if letter.raid else "нападение на дороге"
			lines.append("День %d · %s\nЛорд %s просит остановить шайку «%s» · %s." % [letter.day + 1, Town.DESTINATIONS[city], letter.lord, letter.band, incident])
			var verdict := "Ждёт решения главы"
			match letter.get("decision", &"pending"):
				&"declined": verdict = "Отклонено · шайка распалась"
				&"closed": verdict = "Шайка разгромлена"
				&"approved": verdict = "Поручение · " + assignees.get(letter.band, "свободно")
			lines[-1] += "\n" + verdict
	return "\n\n".join(lines) if not lines.is_empty() else "Посланники пока не передавали нам просьб от городов."

func save_state() -> Dictionary:
	return {"tracks": tracks, "witnesses": witnesses, "reports": reports, "letters": letters, "inbox": inbox}.duplicate(true)

func restore_state(data: Variant, people: Array, day: int) -> bool:
	if not data is Dictionary:
		return false
	for key in ["tracks", "witnesses", "reports", "letters", "inbox"]:
		var records: Variant = data.get(key, {})
		if not records is Dictionary:
			return false
		for id in records:
			var r: Variant = records[id]
			if not r is Dictionary or not r.get("band") is String or r.band.is_empty() or not r.get("raid") is bool:
				return false
			if not r.get("day") is int or r.day < 0 or r.day > day:
				return false
			if key in ["tracks", "witnesses"]:
				if not r.get("point") is Vector2 or not r.point.is_finite():
					return false
				if key == "tracks" and id != r.band:
					return false
				if key == "witnesses" and (not id is int or id < 0 or id >= people.size() or not people[id].alive):
					return false
				continue
			if not id is int or id < 0 or id >= Town.CITY_NAMES.size():
				return false
			if key == "reports":
				continue
			if not r.get("lord") is String:
				return false
			if key == "inbox" and r.get("decision", &"pending") not in [&"pending", &"declined", &"closed", &"approved"]:
				return false
			if key == "letters":
				if not r.get("envoy") is int or r.envoy < 0 or r.envoy >= people.size():
					return false
				if not r.get("sent") is int or r.sent < r.day or r.sent > day:
					return false
				if r.get("phase") not in [&"sect_envoy", &"envoy_return", &"home", &"lost", &"missing"]:
					return false
				var p: Resident = people[r.envoy]
				if r.phase in TASKS and (not p.alive or p.home_city != id or p.task != r.phase):
					return false
		set(key, records.duplicate(true))
	for id in people.size():
		var p: Resident = people[id]
		if p.alive and p.task in TASKS:
			var letter: Dictionary = letters.get(p.home_city, {})
			if letter.get("envoy", -1) != id or letter.phase != p.task:
				return false
			if p.task == &"envoy_return" and not inbox.has(p.home_city):
				return false
	return true
