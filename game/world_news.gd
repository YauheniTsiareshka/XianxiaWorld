extends RefCounted

const Snapshot = preload("res://snapshot_fields.gd")
const Cultivation = preload("res://cultivation_state.gd")
const Town = preload("res://region17_town.gd")
const Market = preload("res://region_market.gd")
const Freight = preload("res://herb_freight.gd")
const FIELDS := ["by_person", "by_city", "sequence", "practice", "summary", "unread"]
const ROAD_FIELDS := ["local_people", "carried", "received", "warnings"]
const RUMOR_DAYS := 3

# One current report per resident and per city. The stable population index also
# identifies deceased residents. The sequence separates events on the same tick.
var by_person := {}
var by_city := {}
var sequence := 0
var practice := {}
var summary := ""
var unread := false

# A report in the chronicle can change while a town still knows the old story.
# Only first-hand local reports go out, so a return trip never refreshes a rumor.
var local_people := []
var carried := {}
var received := {}
# Each town knows individual freight roads. Index 0 holds unspecific legacy warnings.
var warnings := []

func _init() -> void:
	for city in Town.CITY_NAMES.size():
		local_people.append({})
		warnings.append(empty_warnings())

static func empty_warnings() -> PackedFloat64Array:
	var deadlines := PackedFloat64Array()
	deadlines.resize(Town.CITY_NAMES.size())
	return deadlines

func dangerous(city: int, destination: int, now: float) -> bool:
	return now < maxf(warnings[city][0], warnings[city][destination])

func report(text: String, at: float, city: int, person_id: int) -> void:
	sequence += 1
	var item := {"text": text, "at": at, "city": city, "number": sequence}
	if person_id >= 0:
		by_person[person_id] = item
		if city >= 0:
			local_people[city][person_id] = item
	else:
		by_city[city] = item

func depart(id: int, city: int, now: float, since: float, quote: Dictionary, beds := -1) -> void:
	var personal := {}
	for subject in local_people[city]:
		var item: Dictionary = local_people[city][subject]
		if item.at >= since and item.at <= now:
			personal[subject] = item
	var latest: Dictionary = by_city.get(city, {})
	if not latest.is_empty() and (latest.at < since or latest.at > now):
		latest = {}
	carried[id] = {"origin": city, "at": now, "carrier": id, "personal": personal,
		"public": latest, "quote": quote, "beds": beds, "warning": warnings[city].duplicate()}

static func fresh(packet: Dictionary, since: float) -> bool:
	return not packet.is_empty() and packet.get("delivered",packet.at) >= since

func arrive(id: int, city: int, since: float, now := -1.0) -> void:
	if not carried.has(id):
		return
	var packet: Dictionary = carried[id]
	carried.erase(id)
	for route in Town.CITY_NAMES.size():
		warnings[city][route] = maxf(warnings[city][route], packet.warning[route])
	if packet.origin == city or (now < 0 and packet.at < since):
		return
	var key := Vector2i(city, packet.origin)
	if not received.has(key) or packet.at > received[key].at:
		packet.delivered = maxf(now,packet.at)
		received[key] = packet

func latest(city: int, origin: int) -> Dictionary:
	return received.get(Vector2i(city, origin), {})

func delivered_quote(since: float, origin := 1) -> Dictionary:
	var packet := latest(0, origin)
	return packet.quote if fresh(packet,since) else {}

func tavern(city: int, people: Array, since: float, prices := {}, warning := "") -> String:
	# Keep each source independent. A faster road cannot suppress a slower one.
	var known: Dictionary = local_people[city].duplicate()
	var reports := {city: by_city.get(city, {})}
	var sources := [city]
	for origin in Town.CITY_NAMES.size():
		var packet := latest(city, origin)
		if not fresh(packet,since):
			continue
		sources.append(origin)
		reports[origin] = packet.public
		for id in packet.personal:
			if not known.has(id) or packet.personal[id].number > known[id].number:
				known[id] = packet.personal[id]
	var familiar := {}
	var neighbors := {}
	for id in known:
		var item: Dictionary = known[id]
		if item.city == city and item.at < since:
			continue
		if people[id].memory.visits > 0:
			if item.number > familiar.get("number", 0):
				familiar = item
		elif not neighbors.has(item.city) or item.number > neighbors[item.city].number:
			neighbors[item.city] = item
	var lines := PackedStringArray()
	for origin in sources:
		var stories := PackedStringArray()
		if prices.has(origin):
			stories.append(prices[origin])
		if familiar.get("city") == origin:
			stories.append(familiar.text)
		var report: Dictionary = reports[origin]
		if report.is_empty() or (origin == city and report.at < since):
			report = neighbors.get(origin, {})
		if not report.is_empty():
			stories.append(report.text)
		if stories.is_empty():
			continue
		var title := "Городские вести"
		if origin != city:
			var carrier: int = latest(city, origin).carrier
			title = "Из %s · %s" % [Town.FROM_CITY[origin], people[carrier].person_name]
		lines.append(title + "\n" + "\n".join(stories))
	if not warning.is_empty():
		lines.append(warning)
	return "\n\n".join(lines) if not lines.is_empty() else "Свежих вестей пока нет. Загляни позже."

static func progress(hero: Cultivation, ability: int) -> String:
	if ability >= 0:
		return "%s · Ур. %d · Опыт %s" % [Cultivation.ability_definition(ability).name, hero.ability_mastery(ability), amount(hero.ability_progress(ability))]
	var manual := hero.active_manual
	if manual < 0:
		return ""
	var score := "Прорыв %s%%" % amount(hero.breakthrough) if hero.awaiting_breakthrough() else "Познание %s" % amount(hero.manual_progress[manual])
	return "%s · Ур. %d · %s" % [Cultivation.MANUALS[manual].name, hero.manual_levels[manual], score]

static func amount(value: float) -> String:
	return ("%.2f" % value).trim_suffix("0").trim_suffix("0").trim_suffix(".").replace(".", ",")

func checkpoint(now: float, hero: Cultivation, ability: int, meditating: bool) -> Dictionary:
	return {"started": now, "number": sequence, "before": progress(hero, ability) if meditating else "", "ability": ability}

func finish(start: Dictionary, now: float, day_length: float, hero: Cultivation, people: Array, title: String) -> void:
	if start.is_empty() or now <= start.started:
		return
	var minutes := floori((now - start.started) * 1440.0 / day_length + 0.000001)
	var duration := "%d ч %02d мин" % [floori(minutes / 60.0), minutes % 60] if minutes > 0 else "меньше минуты"
	var sections := PackedStringArray([title + " · " + duration])
	if not start.before.is_empty():
		sections.append("До · " + start.before + "\nПосле · " + progress(hero, start.ability))
		if start.has("modifiers"):
			sections[-1] += "\n" + start.modifiers
	var personal: Array = []
	var public_news: Array = []
	for item in by_city.values():
		if item.number > start.number:
			public_news.append(item)
	for id in by_person:
		var item: Dictionary = by_person[id]
		if item.number <= start.number:
			continue
		if people[id].memory.visits > 0:
			personal.append(item)
		else:
			public_news.append(item)
	if not personal.is_empty():
		sections.append("Знакомые\n" + headlines(personal))
	if not public_news.is_empty():
		sections.append(Town.REGION_NAME + "\n" + headlines(public_news))
	if personal.is_empty() and public_news.is_empty():
		sections.append("В Области Журавля без важных новостей.")
	summary = "\n\n".join(sections)
	unread = true

static func headlines(items: Array) -> String:
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.number > b.number)
	var lines := PackedStringArray()
	for i in mini(items.size(), 3):
		lines.append(items[i].text)
	if items.size() > 3:
		lines.append("Ещё новостей — %d" % (items.size() - 3))
	return "\n".join(lines)

func save_state() -> Dictionary:
	return Snapshot.capture(self, FIELDS + ROAD_FIELDS)

func restore_state(data: Variant, people: Array, now: float, meditating: bool, ability: int) -> bool:
	var population := people.size()
	if not Snapshot.valid(self, data, FIELDS) or data.sequence < 0 or (data.unread and data.summary.is_empty()):
		return false
	if not valid_reports(data.by_person, population, now, data.sequence, false) or not valid_reports(data.by_city, Town.CITY_NAMES.size(), now, data.sequence, true):
		return false
	var start: Dictionary = data.practice
	if not start.is_empty():
		if not start.get("modifiers", "") is String:
			return false
		if not meditating or not start.get("started") is float or not is_finite(start.started) or start.started < 0.0 or start.started > now:
			return false
		if not start.get("number") is int or start.number < 0 or start.number > data.sequence or not start.get("before") is String or start.get("ability") != ability:
			return false
	Snapshot.apply(self, data, FIELDS)
	if not data.has("local_people"):
		for id in by_person:
			var city: int = by_person[id].city
			if city >= 0:
				local_people[city][id] = by_person[id]
		return true
	if not data.local_people is Array or not (data.get("warnings") is Array or data.get("warnings") is PackedFloat64Array):
		return false
	data = data.duplicate(true)
	if data.warnings is PackedFloat64Array:
		data.warnings = Array(data.warnings)
	if Town.Roster.CITY_COUNT == 3 and data.local_people.size() == 2 and data.warnings.size() == 2:
		data.local_people.append({})
		data.warnings.append(0.0)
	if data.warnings.size() != Town.CITY_NAMES.size():
		return false
	if not Snapshot.valid(self, data, ROAD_FIELDS) or data.local_people.size() != Town.CITY_NAMES.size():
		return false
	for city in data.local_people.size():
		data.warnings[city] = restored_warnings(data.warnings[city])
		if not valid_personal(data.local_people[city], city, population, now) or data.warnings[city].is_empty():
			return false
	for id in data.carried:
		var packet: Variant = data.carried[id]
		if not valid_packet(packet, population, now) or packet.carrier != id or not people[id].alive:
			return false
	var inbox := {}
	for key in data.received:
		var packet: Variant = data.received[key]
		if not valid_packet(packet, population, now) or not (key is int or key is Vector2i):
			return false
		var delivered: Variant = packet.get("delivered",packet.at)
		if not delivered is float or not is_finite(delivered) or delivered < packet.at or delivered > now:
			return false
		var city: int = key if key is int else key.x
		if city < 0 or city >= Town.CITY_NAMES.size() or city == packet.origin:
			return false
		if key is Vector2i and key.y != packet.origin:
			return false
		inbox[Vector2i(city, packet.origin)] = packet
	data = data.duplicate()
	data.received = inbox
	Snapshot.apply(self, data, ROAD_FIELDS)
	return true

func valid_personal(items: Variant, city: int, population: int, now: float) -> bool:
	if not items is Dictionary or not valid_reports(items, population, now, sequence, false):
		return false
	for item in items.values():
		if item.city != city:
			return false
	return true

static func restored_warnings(value: Variant) -> PackedFloat64Array:
	if value is float:
		var old := empty_warnings()
		old[0] = value
		value = old
	if not value is PackedFloat64Array or value.size() != Town.CITY_NAMES.size():
		return PackedFloat64Array()
	for deadline in value:
		if not is_finite(deadline) or deadline < 0.0:
			return PackedFloat64Array()
	return value

func valid_packet(packet: Variant, population: int, now: float) -> bool:
	if not packet is Dictionary or not packet.get("origin") is int or packet.origin < 0 or packet.origin >= Town.CITY_NAMES.size():
		return false
	if not packet.get("carrier") is int or packet.carrier < 0 or packet.carrier >= population:
		return false
	if not packet.get("beds", -1) is int or packet.get("beds", -1) < -1:
		return false
	packet.warning = restored_warnings(packet.get("warning"))
	if packet.warning.is_empty() or not packet.get("at") is float or not is_finite(packet.at) or packet.at < 0 or packet.at > now:
		return false
	if not valid_personal(packet.get("personal"), packet.origin, population, packet.at) or not packet.get("public") is Dictionary:
		return false
	if not packet.public.is_empty() and not valid_reports({packet.origin: packet.public}, Town.CITY_NAMES.size(), packet.at, sequence, true):
		return false
	var quote: Variant = packet.get("quote")
	if not quote is Dictionary:
		return false
	if quote.is_empty():
		return true
	if quote.has("guild"):
		var ad: Variant = quote.guild
		if not ad is Dictionary or not ad.get("available") is bool or not ad.get("profit") is int:
			return false
		for field in ["units","budget","paid"]:
			if not ad.get(field) is int or ad[field]<0 or ad[field]>2147483647:
				return false
	if not Freight.valid(quote) or not preload("res://city_specialties.gd").valid_quote(packet.origin,quote):
		return false
	if packet.origin == 0:
		return quote.has("herb_bids") and not quote.has("price") and not quote.has("bids")
	if not quote.get("price") is int or quote.price < 1 or not quote.get("bids") is PackedInt32Array or quote.bids.size() > Market.IMPORT_LIMIT:
		return false
	for bid in quote.bids:
		if bid <= 0 or bid > quote.price:
			return false
	return true

static func valid_reports(reports: Dictionary, limit: int, now: float, last: int, cities: bool) -> bool:
	for id in reports:
		var item: Variant = reports[id]
		if not id is int or id < 0 or id >= limit or not item is Dictionary:
			return false
		if not item.get("text") is String or item.text.is_empty() or not item.get("number") is int or item.number < 1 or item.number > last:
			return false
		if not item.get("at") is float or not is_finite(item.at) or item.at < 0.0 or item.at > now:
			return false
		if not item.get("city") is int or item.city < -1 or item.city >= Town.CITY_NAMES.size() or (cities and id != item.city):
			return false
	return true
