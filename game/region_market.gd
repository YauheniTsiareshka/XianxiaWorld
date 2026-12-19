extends RefCounted

const Roster = preload("res://crane_settlements.gd")

signal sale_completed(city: int, price: int)

const Cultivation = preload("res://cultivation_state.gd")
const Snapshot = preload("res://snapshot_fields.gd")
const BeastLoot = preload("res://beast_loot.gd")
const SAVE_FIELDS := ["funds", "reserved_jobs", "herb_stock", "stock"]

const HERB_NAMES := ["Кроволист", "Лунная мята", "Нефритовый корень", "Звёздный лотос"]
const Mountains = preload("res://mountain_sites.gd")
const Alchemy = preload("res://alchemy.gd")
const BASE_HERBS := HERB_NAMES + Mountains.HERBS
const TRADE_HERBS := BASE_HERBS + Alchemy.RARE
const LIFE_FIRST := 9
# Maximum prices, in inventory order. Contract rewards are paid separately.
const HERB_BIDS := [24, 44, 32, 700, 200, 150, 600, 4000]
const HUNT_PRICES := {
	BeastLoot.Item.WOLF_HIDE: 40,
	BeastLoot.Item.WOLF_FANG: 25,
	BeastLoot.Item.BEAR_HIDE: 80,
	BeastLoot.Item.BEAR_FANG: 45,
	BeastLoot.Item.FOX_HIDE: 50,
	BeastLoot.Item.FOX_FANG: 20,
	BeastLoot.Item.MOON_FANG: 950,
	BeastLoot.Item.STONE_PLATE: 1050,
	BeastLoot.Item.FLAME_TAIL: 1100,
	BeastLoot.Item.ESSENCE: 600,
}
const CORE_PILL_CITY := 1
const FOUNDATION_PILL_CITY := 1
const FOUNDATION_PILL_OFFER := &"pill_0"
const CORE_LOTUS := 3
const CORE_PILL_INDEX := 1
const CORE_PILL_STOCK_LIMIT := 3
const INSIGHT := 4
const INSIGHT_OFFER := &"medicine_4"
const INSIGHT_LIMIT := 6
const INSIGHT_HELP := "Первая за сутки сразу даёт 30 познания активной технике. Каждая следующая даёт на 3 меньше. С десятой эффекта нет. В полночь штраф исчезает."
const MEDICINE_NAMES := [
	"Лечебная пилюля", "Пилюля ци",
	"Сильная лечебная пилюля", "Сильная пилюля ци", "Пилюля понимания",
]
const MEDICINE_AMOUNTS := [50.0, 3000.0, 100.0, 6000.0]
const QI_TOLERANCE_HOURS := 5.0
const QI_PENALTY_PERCENT := 10
# Preserve numeric IDs for contracts already paid for in old worlds.
enum Job { COMMON, LOTUS, LEGACY, REMEDY, MINT, LEAF, MOON_MINT, ROOT }
const HERB_JOBS := [Job.LEAF, Job.MOON_MINT, Job.ROOT, Job.LOTUS]

const JOBS := [
	{"name": "Обычные травы", "requirements": [2, 2, 2, 0], "reward": 350},
	{"name": "Звёздный лотос", "requirements": [0, 0, 0, 1], "reward": 850},
	{"name": "Травы и звёздный лотос", "requirements": [3, 3, 3, 1], "reward": 1200},
	{"name": "Травы для лечебной пилюли", "requirements": [2, 0, 1, 0], "reward": 80},
	{"name": "Мята и корень", "requirements": [0, 2, 1, 0], "reward": 200},
	{"name": "Кроволист", "requirements": [1, 0, 0, 0], "reward": 42},
	{"name": "Лунная мята", "requirements": [0, 1, 0, 0], "reward": 77},
	{"name": "Нефритовый корень", "requirements": [0, 0, 1, 0], "reward": 56},

]

enum Item { QI_TEMPERING, ICE_FOUNDATION, FOUNDATION_PILL, CORE_PILL, MEDICINE_FIRST }

# The Black Crane shop buys the ordinary remedy from a carrier. Its own
# recipes only make the stronger remedies.
const FREIGHT_BATCH := 4
const LOCAL_RESERVE := 1
const IMPORT_LIMIT := 8
const DELIVERY_PRICE := 170
const IMPORT_PRICE := 200
const MAX_EMPTY_DAYS := 3.0
const SHORTAGE_DAYS := 2.0
const PRICE_STEP := 50

const CATALOG := [
	{"id": &"manual_0", "kind": &"manual", "index": 0, "name": Cultivation.MANUALS[0].name, "price": 100},
	{"id": &"manual_1", "kind": &"manual", "index": 1, "name": Cultivation.MANUALS[1].name, "price": 2000},
	{"id": FOUNDATION_PILL_OFFER, "kind": &"pill", "index": 0, "name": Cultivation.PILLS[0], "price": 1000},
	{"id": &"pill_1", "kind": &"pill", "index": 1, "name": Cultivation.PILLS[1], "price": 3000},
	{"id": &"medicine_0", "kind": &"medicine", "index": 0, "name": MEDICINE_NAMES[0], "price": 100},
	{"id": &"medicine_1", "kind": &"medicine", "index": 1, "name": MEDICINE_NAMES[1], "price": 125},
	{"id": &"medicine_2", "kind": &"medicine", "index": 2, "name": MEDICINE_NAMES[2], "price": 225},
	{"id": &"medicine_3", "kind": &"medicine", "index": 3, "name": MEDICINE_NAMES[3], "price": 300},
	{"id": INSIGHT_OFFER, "kind": &"medicine", "index": INSIGHT, "name": MEDICINE_NAMES[INSIGHT], "price": 160},
	{"id": &"longevity_0", "kind": &"longevity", "index": 0, "name": Alchemy.LIFE_NAMES[0], "price": 1500},
	{"id": &"longevity_1", "kind": &"longevity", "index": 1, "name": Alchemy.LIFE_NAMES[1], "price": 5000},
	{"id": &"longevity_2", "kind": &"longevity", "index": 2, "name": Alchemy.LIFE_NAMES[2], "price": 20000},
]
const GOODS_BY_PROFILE := [
	[Item.QI_TEMPERING, Item.MEDICINE_FIRST, Item.MEDICINE_FIRST + 1, Item.MEDICINE_FIRST + INSIGHT, LIFE_FIRST, LIFE_FIRST + 1, LIFE_FIRST + 2],
	[Item.QI_TEMPERING, Item.ICE_FOUNDATION, Item.FOUNDATION_PILL, Item.CORE_PILL, Item.MEDICINE_FIRST + 2, Item.MEDICINE_FIRST + 3, Item.MEDICINE_FIRST, Item.MEDICINE_FIRST + INSIGHT, LIFE_FIRST, LIFE_FIRST + 1, LIFE_FIRST + 2],
	[Item.QI_TEMPERING, Item.MEDICINE_FIRST, Item.MEDICINE_FIRST + 1, Item.MEDICINE_FIRST + INSIGHT, LIFE_FIRST, LIFE_FIRST + 1, LIFE_FIRST + 2],
]

const RECIPES_BY_PROFILE := [
	[
		{"item": Item.MEDICINE_FIRST, "herbs": [2, 0, 1, 0], "limit": 8},
		{"item": Item.MEDICINE_FIRST + 1, "herbs": [0, 2, 1, 0], "limit": 8},
	],
	[
		{"item": Item.FOUNDATION_PILL, "herbs": [1, 1, 1, 0], "limit": 3},
		{"item": Item.MEDICINE_FIRST + 2, "herbs": [1, 0, 0, 0], "limit": 8},
		{"item": Item.MEDICINE_FIRST + 3, "herbs": [0, 1, 1, 0], "limit": 8},
	],
	[
		{"item": Item.MEDICINE_FIRST + 1, "herbs": [1, 1, 1, 0], "limit": 8},
	],
]
static var CITY_ITEMS := Roster.CITIES.map(func(c): return GOODS_BY_PROFILE[c.market])
static var RECIPES := Roster.CITIES.map(func(c): return RECIPES_BY_PROFILE[c.market])
const HERB_LIMIT := 50
# Concurrent orders share a guaranteed price until the last one is settled.
const MAX_GATHERERS := 3
var order_counts := Roster.ints(Roster.CITY_COUNT * HERB_JOBS.size())
var herb_orders := Roster.ints(Roster.CITY_COUNT * HERB_JOBS.size())
const UNLIMITED := -1

var funds := PackedInt32Array(Roster.city_values("funds"))
var white_special_jobs := PackedInt32Array([0, 0])
var reserved_jobs := Roster.ints(Roster.CITY_COUNT)
var black_special_jobs := PackedInt32Array([0, 0])
var herb_stock: Array[PackedInt32Array] = []
var spirit_stock: Array[PackedInt32Array] = []
var beast_core_stock := 0
var artisans: Array[Cultivation] = []
var staffed := false

func register_artisan(city: int, artisan: Cultivation) -> void:
	staffed = true
	artisans[city] = artisan

func can_brew(city: int, id: int) -> bool:
	var c := artisans[city]
	return c != null and not c.injured and c.alchemy.knows(id) and c.alchemy.chance(id, c.alchemy_level()) > 0

func batch(city: int, id: int, craft: Alchemy) -> bool:
	return craft != null and can_brew(city,id) and craft.shop_batch(id, artisans[city].alchemy_level(), city)

func brewer(city: int) -> Alchemy:
	return artisans[city].alchemy if artisans[city] != null else null

var shortages := PackedFloat64Array()
var stock: Array[PackedInt32Array] = []

func _init() -> void:
	var initial := [
		PackedInt32Array([UNLIMITED, 0, 0, 0, LOCAL_RESERVE + FREIGHT_BATCH, 2, 0, 0, 0, 0, 0, 0]),
		PackedInt32Array([UNLIMITED, UNLIMITED, 1, 0, 0, 0, 2, 2, 0, 0, 0, 0]),
		PackedInt32Array([UNLIMITED, 0, 0, 0, 0, 3, 0, 0, 0, 0, 0, 0]),
	]
	artisans.resize(Roster.CITY_COUNT)
	shortages.resize(Roster.CITY_COUNT)
	for c in Roster.CITIES:
		herb_stock.append(Roster.ints(HERB_NAMES.size()))
		spirit_stock.append(Roster.ints(TRADE_HERBS.size() - HERB_NAMES.size()))
		stock.append(initial[c.market].duplicate())

static func expand_medicines(data: Variant) -> Variant:
	if data is Dictionary and data.get("medicines") is PackedInt32Array and data.medicines.size() == INSIGHT:
		data = data.duplicate()
		data.medicines = data.medicines.duplicate()
		data.medicines.append(0)
	return data

func save_state() -> Dictionary:
	var state := Snapshot.capture(self, SAVE_FIELDS)
	state.spirit_stock = spirit_stock.duplicate(true)
	state.beast_core_stock = beast_core_stock
	state.white_special_jobs = white_special_jobs.duplicate()
	state.herb_orders = herb_orders.duplicate()
	state.order_counts = order_counts.duplicate()
	state.shortages = shortages.duplicate()
	state.black_special_jobs = black_special_jobs.duplicate()
	return state

func restore_state(state: Variant) -> bool:
	if state is Dictionary and state.get("funds") is PackedInt32Array and state.funds.size() == 2 and Roster.CITY_COUNT == 3:
		if not state.get("reserved_jobs") is PackedInt32Array or state.reserved_jobs.size() != 2:
			return false
		if not state.get("stock") is Array or not state.get("herb_stock") is Array or state.stock.size() != 2 or state.herb_stock.size() != 2:
			return false
		state = state.duplicate(true)
		state.funds.append(funds[2])
		state.reserved_jobs.append(0)
		state.stock.append(stock[2])
		state.herb_stock.append(herb_stock[2])
	if not Snapshot.valid(self, state, SAVE_FIELDS) or state.funds.size() != funds.size() or state.reserved_jobs.size() != reserved_jobs.size():
		return false
	var saved_prices: Variant = state.get("herb_orders", PackedInt32Array())
	var counts: Variant = state.get("order_counts", PackedInt32Array())
	if state.has("herb_orders") != state.has("order_counts"):
		return false
	if state.has("herb_orders"):
		if not counts is PackedInt32Array or counts.size() != order_counts.size():
			return false
		if not saved_prices is PackedInt32Array or saved_prices.size() != herb_orders.size():
			return false
		for i in saved_prices.size():
			if counts[i] < 0 or counts[i] > MAX_GATHERERS + 1 or (counts[i] == 0) != (saved_prices[i] == 0):
				return false
			if saved_prices[i] < 0 or saved_prices[i] > JOBS[HERB_JOBS[i % 4]].reward:
				return false
			if i % 4 == CORE_LOTUS and i != 4 * CORE_PILL_CITY + CORE_LOTUS and saved_prices[i] != 0:
				return false
		herb_orders = saved_prices.duplicate()
		order_counts = counts.duplicate()
	else:
		herb_orders.fill(0)
		order_counts.fill(0)
	var orders: Variant = state.get("white_special_jobs", PackedInt32Array([0, 0]))
	if not orders is PackedInt32Array or orders.size() != 2:
		return false
	for count in orders:
		if count < 0 or count > 6:
			return false
	white_special_jobs = orders.duplicate()
	var saved_cores: Variant = state.get("beast_core_stock", 0)
	var shortage: Variant = state.get("empty_days", 0.0)
	if not shortage is float or not is_finite(shortage) or shortage < 0.0 or shortage > MAX_EMPTY_DAYS:
		return false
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
		if not state.stock[city] is PackedInt32Array or state.stock[city].size() not in [8, 9, CATALOG.size()]:
			return false
		if not state.herb_stock[city] is PackedInt32Array or state.herb_stock[city].size() != herb_stock[city].size():
			return false
		for count in state.herb_stock[city]:
			if count < 0:
				return false
		for count in state.stock[city]:
			if count < UNLIMITED:
				return false
	var rare: Variant = state.get("spirit_stock")
	if state.has("spirit_stock"):
		if not rare is Array or rare.size() != spirit_stock.size():
			return false
		for stack in rare:
			if not stack is PackedInt32Array or stack.size() not in [Mountains.HERBS.size(), TRADE_HERBS.size() - HERB_NAMES.size()]:
				return false
			for count in stack:
				if count < 0:
					return false
	funds = state.funds.duplicate()
	reserved_jobs = state.reserved_jobs.duplicate()
	beast_core_stock = saved_cores
	var fallback := PackedFloat64Array()
	fallback.resize(stock.size())
	fallback[CORE_PILL_CITY] = shortage
	var restored: Variant = state.get("shortages", fallback)
	if not restored is PackedFloat64Array or restored.size() != stock.size():
		return false
	for days in restored:
		if not is_finite(days) or days < 0.0 or days > MAX_EMPTY_DAYS:
			return false
	shortages = restored.duplicate()
	black_special_jobs = saved_special.duplicate()
	if not state.has("black_special_jobs"):
		reserved_jobs[CORE_PILL_CITY] = 0
	for city in stock.size():
		spirit_stock[city] = rare[city].duplicate() if rare != null else Mountains.empty_stock()
		herb_stock[city] = state.herb_stock[city].duplicate()
		stock[city] = state.stock[city].duplicate()
		stock[city].resize(CATALOG.size())
		spirit_stock[city].resize(TRADE_HERBS.size() - HERB_NAMES.size())
		for i in 3:
			if stock[city][LIFE_FIRST + i] < 0:
				return false
		if stock[city][Item.MEDICINE_FIRST + INSIGHT] < 0:
			return false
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
	return item >= 0 and stock[city][item] != 0 and wallet >= price_at(city, item)

# IDs here follow Alchemy.RECIPES. Only buy goods offered by this shop.
static func pill_item(id: int) -> int:
	if id >= Alchemy.LONGEVITY and id < Alchemy.RECIPES.size():
		return LIFE_FIRST + id - Alchemy.LONGEVITY
	if id < 0 or id >= Alchemy.MEDICINES + 2:
		return -1
	return Item.MEDICINE_FIRST + id if id < Alchemy.MEDICINES else Item.FOUNDATION_PILL + id - Alchemy.MEDICINES

func pill_bid(city: int, id: int) -> int:
	var item := pill_item(id)
	if not valid_city(city) or item < 0 or item not in CITY_ITEMS[city]:
		return 0
	var limit := 3 if id >= Alchemy.MEDICINES else (INSIGHT_LIMIT if id == INSIGHT else IMPORT_LIMIT)
	var held := stock[city][item]
	if held < 0 or held >= limit:
		return 0
	var bid := roundi(price_at(city, item) * (0.8 - 0.4 * held / limit))
	return bid if funds[city] >= bid else 0

func receive_pill(city: int, id: int, expected: int) -> int:
	var bid := pill_bid(city, id)
	if bid <= 0 or bid != expected:
		return 0
	funds[city] -= bid
	stock[city][pill_item(id)] += 1
	if id == 0 and city > 0:
		shortages[city] = maxf(0.0, shortages[city] - 0.5)
	return bid

func sell_alchemy(city: int, id: int, wallet: int) -> int:
	if not valid_city(city) or id not in Alchemy.stock(city):
		return 0
	var cost := Alchemy.price(id)
	if wallet < cost:
		return 0
	funds[city] += cost
	sale_completed.emit(city, cost)
	return cost

func buy(city: int, id: StringName, wallet: int) -> Dictionary:
	var item := item_id(city, id)
	if item < 0 or stock[city][item] == 0 or wallet < price_at(city, item):
		return {}
	var offer := offer_at(city, item)
	funds[city] += offer.price
	if stock[city][item] > 0:
		stock[city][item] -= 1
		brew(city)
	sale_completed.emit(city, offer.price)
	return offer

func buy_freight(wallet: int, capacity: int) -> int:
	var count := 0
	while count < capacity and stock[0][Item.MEDICINE_FIRST] > LOCAL_RESERVE:
		var sale := buy(0, &"medicine_0", wallet)
		if sale.is_empty():
			break
		wallet -= sale.price
		count += 1
	return count

func advance_supply(days: float) -> void:
	for city in range(1, stock.size()):
		if stock[city][Item.MEDICINE_FIRST] == 0:
			shortages[city] = minf(MAX_EMPTY_DAYS, shortages[city] + days)

func import_price(incoming := 0, city := 1) -> int:
	var surplus := maxi(0, stock[city][Item.MEDICINE_FIRST] + incoming - FREIGHT_BATCH)
	var steps := maxi(0, 1 + floori((shortages[city] - SHORTAGE_DAYS) * 2.0) - incoming)
	return IMPORT_PRICE + steps * PRICE_STEP - surplus * 10

func freight_bid(incoming := 0, city := 1) -> int:
	# The shop retains its sales tax. The next unit is repriced after each delivery.
	return floori(import_price(incoming, city) * float(DELIVERY_PRICE) / IMPORT_PRICE)

func accepts_freight(city := 1) -> bool:
	return stock[city][Item.MEDICINE_FIRST] < IMPORT_LIMIT and funds[city] >= freight_bid(0, city)

# What the buyer can offer today, including the changing price of each unit.
func freight_quote(city := 1) -> Dictionary:
	var bids := PackedInt32Array()
	var cash := funds[city]
	for unit in IMPORT_LIMIT:
		var bid := freight_bid(unit, city)
		if cash < bid or unit + stock[city][Item.MEDICINE_FIRST] >= IMPORT_LIMIT:
			break
		bids.append(bid)
		cash -= bid
	return {"price": import_price(0, city), "bids": bids}

func receive_freight(quantity: int, city := 1) -> int:
	var count := 0
	while count < quantity and accepts_freight(city):
		funds[city] -= freight_bid(0, city)
		stock[city][Item.MEDICINE_FIRST] += 1
		shortages[city] = maxf(0.0, shortages[city] - 0.5)
		count += 1
	return count

func job_kinds(city: int) -> Array[int]:
	var kinds: Array[int] = [Job.LEAF, Job.MOON_MINT, Job.ROOT]
	if city == CORE_PILL_CITY:
		kinds.append(Job.LOTUS)
	return kinds

static func valid_saved_job(city: int, kind: Variant) -> bool:
	if not kind is int or kind < 0 or kind >= JOBS.size():
		return false
	if city < 0:
		return true
	if kind in [Job.LOTUS, Job.LEGACY]:
		return city == CORE_PILL_CITY
	return city == 0 or kind not in [Job.REMEDY, Job.MINT]

static func default_saved_job(city: int) -> int:
	return Job.LEGACY if city == CORE_PILL_CITY else Job.COMMON

func reserved_herbs(city: int, herb: int) -> int:
	if herb >= HERB_NAMES.size():
		return 0
	var count := order_counts[city * 4 + herb] + reserved_jobs[city] * int(JOBS[Job.COMMON].requirements[herb])
	if city == 0:
		count += white_special_jobs[0] * int(JOBS[Job.REMEDY].requirements[herb]) + white_special_jobs[1] * int(JOBS[Job.MINT].requirements[herb])
	if city == CORE_PILL_CITY:
		count += black_special_jobs[1] * int(JOBS[Job.LEGACY].requirements[herb])
		if herb == CORE_LOTUS:
			count += black_special_jobs[0]
	return count

func job(city: int, kind := Job.LEAF) -> Dictionary:
	if not valid_city(city) or kind not in HERB_JOBS or not valid_saved_job(city, kind) or job_count(city, kind) >= MAX_GATHERERS + 1:
		return {}
	var herb := HERB_JOBS.find(kind)
	var held := herb_stock[city][herb] + reserved_herbs(city, herb)
	if held >= HERB_LIMIT:
		return {}
	if kind == Job.LOTUS and black_special_jobs[0] > 0:
		return {}
	var reward := herb_orders[city * 4 + herb]
	if reward == 0:
		reward = roundi(float(JOBS[kind].reward) * herb_bid(herb, held) / HERB_BIDS[herb])
	if funds[city] < reward:
		return {}
	var offer := job_details(kind)
	offer.reward = reward
	return offer

func job_count(city: int, kind: int) -> int:
	if not valid_city(city) or not valid_saved_job(city, kind):
		return 0
	if kind in [Job.REMEDY, Job.MINT]:
		return white_special_jobs[kind - Job.REMEDY]
	if kind == Job.COMMON:
		return reserved_jobs[city]
	if kind == Job.LEGACY:
		return black_special_jobs[1]
	var count := order_counts[city * 4 + HERB_JOBS.find(kind)]
	return count + black_special_jobs[0] if kind == Job.LOTUS else count

func close_job(city: int, kind: int) -> void:
	if kind in [Job.REMEDY, Job.MINT]:
		white_special_jobs[kind - Job.REMEDY] -= 1
	elif kind == Job.COMMON:
		reserved_jobs[city] -= 1
	elif kind == Job.LEGACY or (kind == Job.LOTUS and black_special_jobs[0] > 0):
		black_special_jobs[kind - Job.LOTUS] -= 1
	else:
		var slot := city * 4 + HERB_JOBS.find(kind)
		order_counts[slot] -= 1
		if order_counts[slot] == 0:
			herb_orders[slot] = 0

func active_job(city: int, kind := Job.LEAF) -> Dictionary:
	if job_count(city, kind) == 0:
		return {}
	var offer := job_details(kind)
	var herb := HERB_JOBS.find(kind)
	if herb >= 0 and herb_orders[city * 4 + herb] > 0:
		offer.reward = herb_orders[city * 4 + herb]
	return offer

func accept_job(city: int, kind := Job.LEAF) -> bool:
	var offer := job(city, kind)
	if offer.is_empty():
		return false
	funds[city] -= offer.reward
	var slot := city * 4 + HERB_JOBS.find(kind)
	herb_orders[slot] = offer.reward
	order_counts[slot] += 1
	return true

func cancel_job(city: int, kind := Job.LEAF) -> bool:
	var contract := active_job(city, kind)
	if contract.is_empty():
		return false
	close_job(city, kind)
	funds[city] += contract.reward
	return true

func deliver(city: int, herbs: PackedInt32Array, kind := Job.LEAF) -> int:
	var contract := active_job(city, kind)
	if contract.is_empty() or not has_herbs(herbs, contract.requirements):
		return 0
	close_job(city, kind)
	for index in contract.requirements.size():
		herb_stock[city][index] += contract.requirements[index]
	brew(city)
	return contract.reward


func brew(city: int) -> void:
	beast_core_stock = brew_stock(city, herb_stock[city], stock[city], beast_core_stock, brewer(city))

# Preview and sale use the same recipes, including any brewing between bids.
func brew_stock(city: int, ingredients: PackedInt32Array, goods: PackedInt32Array, cores: int, craft: Alchemy) -> int:
	if city == CORE_PILL_CITY and can_brew(city, 6):
		var room := maxi(0, CORE_PILL_STOCK_LIMIT - goods[Item.CORE_PILL])
		var batches := mini(mini(room, cores), ingredients[CORE_LOTUS])
		cores -= batches
		ingredients[CORE_LOTUS] -= batches
		for i in batches:
			if batch(city, 6, craft):
				goods[Item.CORE_PILL] += 1
	var brewed := true
	while brewed:
		brewed = false
		for recipe in RECIPES[city]:
			var required := PackedInt32Array(recipe.herbs)
			var item: int = recipe.item
			var yield_count := 1
			var limit: int = recipe.limit
			# White Crane refines mint and root once two qi pills are in reserve.
			if city == 0 and item == Item.MEDICINE_FIRST + 1 and goods[item] >= 2 and goods[Item.MEDICINE_FIRST + INSIGHT] <= INSIGHT_LIMIT - 2:
				item = Item.MEDICINE_FIRST + INSIGHT
				yield_count = 2
				limit = INSIGHT_LIMIT
			var id := 5 if item == Item.FOUNDATION_PILL else item - Item.MEDICINE_FIRST
			if goods[item] >= limit or not has_herbs(ingredients, required) or not can_brew(city, id):
				continue
			for index in required.size():
				ingredients[index] -= required[index]
			if batch(city, id, craft):
				goods[item] += yield_count
			brewed = true
	return cores

static func herb_bid(kind: int, held: int) -> int:
	var half_stock := 6 if kind < CORE_LOTUS else 2
	return maxi(1, roundi(float(HERB_BIDS[kind] * half_stock) / (half_stock + held)))

func herb_quote(city: int, kind: int, quantity: int) -> Dictionary:
	return herb_trade(city, kind, quantity, false)

func receive_herbs(city: int, kind: int, quantity: int, expected := -1) -> int:
	var trade := herb_trade(city, kind, quantity, true, expected)
	return trade.get("total", 0)

func herb_trade(city: int, kind: int, quantity: int, commit: bool, expected := -1) -> Dictionary:
	if not valid_city(city) or kind < 0 or kind >= HERB_BIDS.size() or quantity < 0:
		return {}
	var rare := kind >= HERB_NAMES.size()
	var index := kind - HERB_NAMES.size() if rare else kind
	var ingredients := spirit_stock[city].duplicate() if rare else herb_stock[city].duplicate()
	var goods := stock[city].duplicate()
	var cores := beast_core_stock
	var artisan := brewer(city)
	var preview: Alchemy
	if artisan != null and not rare:
		preview = Alchemy.new()
		preview.restore(artisan.save_state())
	var held := ingredients[index]
	var count := 0
	var total := 0
	var space := HERB_LIMIT - reserved_herbs(city, kind)
	while count < quantity and ingredients[index] < space:
		var bid := herb_bid(kind, ingredients[index])
		if total + bid > funds[city] or ingredients[index] == 2147483647:
			break
		ingredients[index] += 1
		total += bid
		count += 1
		if not rare:
			cores = brew_stock(city, ingredients, goods, cores, preview)
	if commit:
		if count == 0 or count != quantity or (expected != -1 and expected != total):
			return {}
		funds[city] -= total
		if rare:
			spirit_stock[city] = ingredients
		else:
			herb_stock[city] = ingredients
			stock[city] = goods
			beast_core_stock = cores
			if preview != null:
				artisan.restore(preview.save_state())
	return {"unit": herb_bid(kind, held), "held": held, "count": count, "total": total}

func brew_longevity(city: int) -> void:
	var craft := brewer(city)
	if craft == null:
		return
	for i in [2, 1, 0]:
		var id: int = Alchemy.LONGEVITY + i
		if stock[city][LIFE_FIRST + i] >= 2 or not can_brew(city, id):
			continue
		var bag := herb_stock[city].duplicate()
		bag.append(beast_core_stock if city == CORE_PILL_CITY else 0)
		bag.append_array(spirit_stock[city])
		if not craft.blocked(id, artisans[city].alchemy_level(), bag).is_empty():
			continue
		var cost: Array = Alchemy.RECIPES[id]
		for k in 4:
			herb_stock[city][k] -= cost[k]
			spirit_stock[city][k] -= cost[5 + k]
		beast_core_stock -= cost[4]
		if batch(city, id, craft):
			stock[city][LIFE_FIRST + i] += 1

func brew_daily(city: int) -> void:
	brew_longevity(city)
	# Refine surplus imports once at the start of each new day.
	if city > 0:
		var qi := Item.MEDICINE_FIRST + (3 if city == CORE_PILL_CITY else 1)
		var goods := stock[city]
		if can_brew(city, INSIGHT) and goods[Item.MEDICINE_FIRST] > LOCAL_RESERVE and goods[qi] > 1 and goods[Item.MEDICINE_FIRST + INSIGHT] <= INSIGHT_LIMIT - 3:
			goods[Item.MEDICINE_FIRST] -= 1
			goods[qi] -= 1
			if batch(city, INSIGHT, brewer(city)):
				goods[Item.MEDICINE_FIRST + INSIGHT] += 3
	brew(city)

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

func price_at(city: int, item: int) -> int:
	return import_price(0, city) if city > 0 and item == Item.MEDICINE_FIRST else CATALOG[item].price

func offer_at(city: int, item: int) -> Dictionary:
	var offer: Dictionary = CATALOG[item].duplicate()
	offer.price = price_at(city, item)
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
