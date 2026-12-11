extends RefCounted

signal sale_completed(city: int, price: int)

const Cultivation = preload("res://cultivation_state.gd")
const Snapshot = preload("res://snapshot_fields.gd")
const BeastLoot = preload("res://beast_loot.gd")
const SAVE_FIELDS := ["funds", "reserved_jobs", "herb_stock", "stock"]

const HERB_NAMES := ["Кроволист", "Лунная мята", "Нефритовый корень", "Звёздный лотос"]
const HUNT_PRICES := {
	BeastLoot.Item.WOLF_HIDE: 40,
	BeastLoot.Item.WOLF_FANG: 25,
	BeastLoot.Item.BEAR_HIDE: 80,
	BeastLoot.Item.BEAR_FANG: 45,
	BeastLoot.Item.FOX_HIDE: 50,
	BeastLoot.Item.FOX_FANG: 20,
}
const CORE_PILL_CITY := 1
const FOUNDATION_PILL_CITY := 1
const FOUNDATION_PILL_OFFER := &"pill_0"
const CORE_LOTUS := 3
const CORE_PILL_INDEX := 1
const CORE_PILL_STOCK_LIMIT := 3
const MEDICINE_NAMES := [
	"Лечебная пилюля", "Пилюля ци",
	"Сильная лечебная пилюля", "Сильная пилюля ци",
]
const MEDICINE_AMOUNTS := [50.0, 3000.0, 100.0, 6000.0]
const QI_TOLERANCE_HOURS := 5.0
const QI_PENALTY_PERCENT := 10
enum Job { COMMON, LOTUS, LEGACY }

const JOBS := [
	{"name": "Обычные травы", "requirements": [2, 2, 2, 0], "reward": 350},
	{"name": "Звёздный лотос", "requirements": [0, 0, 0, 1], "reward": 850},
	{"name": "Травы и звёздный лотос", "requirements": [3, 3, 3, 1], "reward": 1200},
]

enum Item { QI_TEMPERING, ICE_FOUNDATION, FOUNDATION_PILL, CORE_PILL, MEDICINE_FIRST }

const CATALOG := [
	{"id": &"manual_0", "kind": &"manual", "index": 0, "name": Cultivation.MANUALS[0].name, "price": 100},
	{"id": &"manual_1", "kind": &"manual", "index": 1, "name": Cultivation.MANUALS[1].name, "price": 2000},
	{"id": FOUNDATION_PILL_OFFER, "kind": &"pill", "index": 0, "name": Cultivation.PILLS[0], "price": 1000},
	{"id": &"pill_1", "kind": &"pill", "index": 1, "name": Cultivation.PILLS[1], "price": 3000},
	{"id": &"medicine_0", "kind": &"medicine", "index": 0, "name": MEDICINE_NAMES[0], "price": 100},
	{"id": &"medicine_1", "kind": &"medicine", "index": 1, "name": MEDICINE_NAMES[1], "price": 125},
	{"id": &"medicine_2", "kind": &"medicine", "index": 2, "name": MEDICINE_NAMES[2], "price": 225},
	{"id": &"medicine_3", "kind": &"medicine", "index": 3, "name": MEDICINE_NAMES[3], "price": 300},
]
const CITY_ITEMS := [
	[Item.QI_TEMPERING, Item.MEDICINE_FIRST, Item.MEDICINE_FIRST + 1],
	[Item.QI_TEMPERING, Item.ICE_FOUNDATION, Item.FOUNDATION_PILL, Item.CORE_PILL, Item.MEDICINE_FIRST + 2, Item.MEDICINE_FIRST + 3],
]

const RECIPES := [
	[
		{"item": Item.MEDICINE_FIRST, "herbs": [2, 0, 1, 0], "limit": 8},
		{"item": Item.MEDICINE_FIRST + 1, "herbs": [0, 2, 1, 0], "limit": 8},
	],
	[
		{"item": Item.FOUNDATION_PILL, "herbs": [1, 1, 1, 0], "limit": 3},
		{"item": Item.MEDICINE_FIRST + 2, "herbs": [1, 0, 0, 0], "limit": 8},
		{"item": Item.MEDICINE_FIRST + 3, "herbs": [0, 1, 1, 0], "limit": 8},
	],
]
const HERB_LIMITS := [12, 12, 12, 4]
const UNLIMITED := -1

var funds := PackedInt32Array([1750, 8400])
var reserved_jobs := PackedInt32Array([0, 0])
var black_special_jobs := PackedInt32Array([0, 0])
var herb_stock: Array[PackedInt32Array] = [
	PackedInt32Array([0, 0, 0, 0]),
	PackedInt32Array([0, 0, 0, 0]),
]
var beast_core_stock := 0
var stock: Array[PackedInt32Array] = [
	PackedInt32Array([UNLIMITED, 0, 0, 0, 2, 2, 0, 0]),
	PackedInt32Array([UNLIMITED, UNLIMITED, 1, 0, 0, 0, 2, 2]),
]

func save_state() -> Dictionary:
	var state := Snapshot.capture(self, SAVE_FIELDS)
	state.beast_core_stock = beast_core_stock
	state.black_special_jobs = black_special_jobs.duplicate()
	return state

func restore_state(state: Variant) -> bool:
	if not Snapshot.valid(self, state, SAVE_FIELDS):
		return false
	var saved_cores: Variant = state.get("beast_core_stock", 0)
	var saved_special: Variant = state.get("black_special_jobs", PackedInt32Array([0, state.reserved_jobs[1]]))
	if not saved_cores is int or saved_cores < 0:
		return false
	if not saved_special is PackedInt32Array or saved_special.size() != 2 or saved_special[0] < 0 or saved_special[1] < 0:
		return false
	if state.herb_stock.size() != herb_stock.size() or state.stock.size() != stock.size():
		return false
	for city in stock.size():
		if state.funds[city] < 0 or state.reserved_jobs[city] < 0:
			return false
		if not state.stock[city] is PackedInt32Array or state.stock[city].size() != stock[city].size():
			return false
		if not state.herb_stock[city] is PackedInt32Array or state.herb_stock[city].size() != herb_stock[city].size():
			return false
		for count in state.herb_stock[city]:
			if count < 0:
				return false
		for count in state.stock[city]:
			if count < UNLIMITED:
				return false
	funds = state.funds.duplicate()
	reserved_jobs = state.reserved_jobs.duplicate()
	beast_core_stock = saved_cores
	black_special_jobs = saved_special.duplicate()
	if not state.has("black_special_jobs"):
		reserved_jobs[CORE_PILL_CITY] = 0
	for city in stock.size():
		herb_stock[city] = state.herb_stock[city].duplicate()
		stock[city] = state.stock[city].duplicate()
	if not state.has("black_special_jobs"):
		stock[CORE_PILL_CITY][Item.QI_TEMPERING] = UNLIMITED
	return true

func offers(city: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if valid_city(city):
		for item in CITY_ITEMS[city]:
			result.append(offer_at(city, item))
	return result

func find_offer(city: int, id: StringName) -> Dictionary:
	var item := item_id(city, id)
	return offer_at(city, item) if item >= 0 else {}

func can_buy(city: int, id: StringName, wallet: int) -> bool:
	var item := item_id(city, id)
	return item >= 0 and stock[city][item] != 0 and wallet >= CATALOG[item].price

func buy(city: int, id: StringName, wallet: int) -> Dictionary:
	var item := item_id(city, id)
	if item < 0 or stock[city][item] == 0 or wallet < CATALOG[item].price:
		return {}
	var offer := offer_at(city, item)
	funds[city] += offer.price
	if stock[city][item] > 0:
		stock[city][item] -= 1
		brew(city)
	sale_completed.emit(city, offer.price)
	return offer

func job_kinds(city: int) -> Array[int]:
	var kinds: Array[int] = [Job.COMMON]
	if city == CORE_PILL_CITY:
		kinds.append(Job.LOTUS)
	return kinds

func job(city: int, kind := Job.COMMON) -> Dictionary:
	if not valid_city(city) or not kind in job_kinds(city) or funds[city] < JOBS[kind].reward:
		return {}
	var requirements: Array = JOBS[kind].requirements
	var projected := herb_stock[city].duplicate()
	for index in projected.size():
		projected[index] += JOBS[Job.COMMON].requirements[index] * reserved_jobs[city]
		if city == CORE_PILL_CITY:
			projected[index] += JOBS[Job.LOTUS].requirements[index] * black_special_jobs[0]
			projected[index] += JOBS[Job.LEGACY].requirements[index] * black_special_jobs[1]
		if requirements[index] > 0 and projected[index] + requirements[index] > HERB_LIMITS[index]:
			return {}
	if kind == Job.LOTUS:
		return job_details(kind) if stock[city][Item.CORE_PILL] < CORE_PILL_STOCK_LIMIT else {}
	for recipe in RECIPES[city]:
		if stock[city][recipe.item] < recipe.limit:
			return job_details(kind)
	if projected[0] < 6 and projected[1] < 6 and projected[2] < 6:
		return job_details(kind)
	return {}

static func default_saved_job(city: int) -> int:
	return Job.LEGACY if city == CORE_PILL_CITY else Job.COMMON

func job_count(city: int, kind: int) -> int:
	if not valid_city(city):
		return 0
	if kind == Job.COMMON:
		return reserved_jobs[city]
	if city == CORE_PILL_CITY and kind >= Job.LOTUS and kind <= Job.LEGACY:
		return black_special_jobs[kind - Job.LOTUS]
	return 0

func change_job_count(city: int, kind: int, amount: int) -> void:
	if kind == Job.COMMON:
		reserved_jobs[city] += amount
	else:
		black_special_jobs[kind - Job.LOTUS] += amount

func active_job(city: int, kind := Job.COMMON) -> Dictionary:
	return job_details(kind) if job_count(city, kind) > 0 else {}

func accept_job(city: int, kind := Job.COMMON) -> bool:
	var offer := job(city, kind)
	if offer.is_empty():
		return false
	funds[city] -= offer.reward
	change_job_count(city, kind, 1)
	return true

func cancel_job(city: int, kind := Job.COMMON) -> bool:
	if job_count(city, kind) == 0:
		return false
	change_job_count(city, kind, -1)
	funds[city] += JOBS[kind].reward
	return true

func deliver(city: int, herbs: PackedInt32Array, kind := Job.COMMON) -> int:
	if job_count(city, kind) == 0:
		return 0
	var requirements: Array = JOBS[kind].requirements
	if not has_herbs(herbs, PackedInt32Array(requirements)):
		return 0
	change_job_count(city, kind, -1)
	for index in requirements.size():
		herb_stock[city][index] += requirements[index]
	brew(city)
	return JOBS[kind].reward

func brew(city: int) -> void:
	if city == CORE_PILL_CITY:
		var room := maxi(0, CORE_PILL_STOCK_LIMIT - stock[city][Item.CORE_PILL])
		var batches := mini(mini(room, beast_core_stock), herb_stock[city][CORE_LOTUS])
		beast_core_stock -= batches
		herb_stock[city][CORE_LOTUS] -= batches
		stock[city][Item.CORE_PILL] += batches
	var brewed := true
	while brewed:
		brewed = false
		for recipe in RECIPES[city]:
			var required := PackedInt32Array(recipe.herbs)
			var item: int = recipe.item
			if stock[city][item] >= recipe.limit or not has_herbs(herb_stock[city], required):
				continue
			for index in required.size():
				herb_stock[city][index] -= required[index]
			stock[city][item] += 1
			brewed = true

func receive_beast_cores(count: int) -> void:
	beast_core_stock += count
	brew(CORE_PILL_CITY)

static func sell_hunt_material(inventory: PackedInt32Array, item: int, limit: int) -> int:
	var price: int = HUNT_PRICES.get(item, 0)
	if price <= 0:
		return 0
	var count := mini(limit, inventory[item])
	inventory[item] -= count
	return count * price

func item_id(city: int, id: StringName) -> int:
	if valid_city(city):
		for item in CITY_ITEMS[city]:
			if CATALOG[item].id == id:
				return item
	return -1

func offer_at(city: int, item: int) -> Dictionary:
	var offer: Dictionary = CATALOG[item].duplicate()
	offer.stock = stock[city][item]
	return offer

func job_details(kind: int) -> Dictionary:
	return {"name": JOBS[kind].name, "requirements": PackedInt32Array(JOBS[kind].requirements), "reward": JOBS[kind].reward}

static func valid_city(city: int) -> bool:
	return city >= 0 and city < CITY_ITEMS.size()

static func has_herbs(herbs: PackedInt32Array, required: PackedInt32Array) -> bool:
	if herbs.size() < required.size():
		return false
	for index in required.size():
		if herbs[index] < required[index]:
			return false
	return true

static func is_qi_medicine(index: int) -> bool:
	return index == 1 or index == 3

static func medicine_amount(index: int, consecutive_qi_count: int) -> float:
	if index < 0 or index >= MEDICINE_AMOUNTS.size():
		return 0.0
	var amount: float = MEDICINE_AMOUNTS[index]
	if is_qi_medicine(index):
		var percent := clampi(100 - QI_PENALTY_PERCENT * consecutive_qi_count, 0, 100)
		amount *= percent / 100.0
	return amount
