extends RefCounted

const Cultivation = preload("res://cultivation_state.gd")
const Town = preload("res://region17_town.gd")
const WAGE := 16
const FOUNDERS := ["Линь Шоу", "Мо Юнь", "Шэнь Юй"]
const SHIFT := 8.0
const POST_RADIUS := 12.0
const ABSENCES := 3

var city := -1
var book := -1
var price := 0
var debt := 0
var signed := -1
var last_shift := -1
var hours := 0.0
var deserted := -1
var bounty := 0

static func offer(lord) -> Dictionary:
	if lord == null or not lord.alive or lord.office != &"lord" or lord.cultivation == null:
		return {}
	var chosen := -1
	var mastery := 0
	for i in Cultivation.MANUALS.size():
		if Cultivation.MANUALS[i].ceiling < 30:
			continue
		var level: int = lord.cultivation.manual_levels[i]
		if level > mastery or (level == mastery and level > 0 and i == lord.cultivation.active_manual):
			chosen = i
			mastery = level
	if chosen < 0:
		return {}
	# Stable personal terms: no rerolling a quote by reopening the dialogue.
	var cost := 5000
	if chosen != 2 or lord.person_name not in FOUNDERS:
		var premium := 1000 if "расчётливый" in lord.personality else 0
		cost = 3500 + 100 * floori(mastery / 2.0) + premium + 100 * (hash([lord.person_name, chosen]) % 16)
	return {"book": chosen, "price": cost, "name": Cultivation.MANUALS[chosen].name}

func sign(home: int, terms: Dictionary, day: int) -> void:
	city = home
	book = terms.book
	price = terms.price
	debt = price
	signed = day
	last_shift = day

func serving() -> bool:
	return debt > 0 and deserted < 0

func enemy_of(home: int) -> bool:
	return deserted >= 0 and city == home

func serve(day: int) -> void:
	if not serving() or day <= last_shift:
		return
	last_shift = day
	debt = maxi(0, debt - WAGE)
	if debt == 0:
		city = -1

func desert(day: int) -> void:
	if serving():
		deserted = day

func on_watch(point: Vector2, gates: Array, duration: float) -> void:
	if serving() and point.is_finite() and hours < SHIFT:
		for gate: Vector2 in gates[city]:
			if point.distance_to(gate) <= POST_RADIUS:
				hours = minf(SHIFT, hours + duration)
				return

func close_day(day: int) -> void:
	if hours >= SHIFT - 0.00001:
		serve(day)
	elif serving() and day - maxi(signed + 1, last_shift) >= ABSENCES:
		desert(day)
	hours = 0.0

func claim() -> int:
	var reward := maxi(0, bounty)
	if reward > 0:
		bounty = -1
	return reward

func status() -> String:
	if city < 0:
		return ""
	if deserted >= 0:
		var reward := " · награда %d" % bounty if bounty > 0 else ""
		return "Враг города · %s%s" % [Town.CITY_NAMES[city], reward]
	return "Стража · %s · долг %d · у ворот %.1f/8 ч" % [Town.CITY_NAMES[city], debt, hours]

func save_state() -> Dictionary:
	if city < 0:
		return {}
	return {"city": city, "book": book, "price": price, "debt": debt, "signed": signed,
		"last_shift": last_shift, "hours": hours, "deserted": deserted, "bounty": bounty}

func restore(data: Variant, day: int) -> bool:
	if not data is Dictionary:
		return false
	if data.is_empty():
		return true
	for key in ["city", "book", "price", "debt", "signed", "last_shift", "deserted", "bounty"]:
		if not data.get(key) is int:
			return false
	if not data.get("hours") is float or not is_finite(data.hours) or data.hours < 0 or data.hours > SHIFT:
		return false
	if data.city < 0 or data.city >= Town.CITY_NAMES.size() or data.book < 0 or data.book >= Cultivation.MANUALS.size() or Cultivation.MANUALS[data.book].ceiling < 30:
		return false
	if data.price < 3500 or data.price > 7500 or data.debt <= 0 or data.debt > data.price or (data.price - data.debt) % WAGE != 0:
		return false
	if data.signed < 0 or data.last_shift < data.signed or data.last_shift > day or data.deserted > day:
		return false
	if data.deserted != -1 and data.deserted < data.last_shift or data.bounty not in [-1, 0, 500] or data.deserted == -1 and data.bounty != 0:
		return false
	for key in ["city", "book", "price", "debt", "signed", "last_shift", "deserted", "bounty", "hours"]:
		set(key, data[key])
	return true
