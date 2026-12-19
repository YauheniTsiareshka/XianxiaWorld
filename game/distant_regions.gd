extends RefCounted
var habitats:={}

# Regional accounts use game days, independent of the physics tick and clock scale.
# A region owns one caravan. Goods leave the warehouse on departure; proceeds
# travel back with the caravan. No access to other regions' live stock or cash.
const Workshops = preload("res://region_workshops.gd")
const Data = preload("res://world_data.gd")
const Life = preload("res://lifespan.gd")
const Calendar = preload("res://world_calendar.gd")
const CARGO := 48
const SPEED := 2.0 # metres per game second
const INITIAL_SILVER := 6000
const PRODUCERS := ["forest", "bamboo", "wetlands", "tropics", "plains"]
enum Trip { HOME, OUTBOUND, RETURNING }

const Relations = preload("res://region_relations.gd")
var relations := Relations.new()
var areas := {}
var centers := {}
var destinations := {}
var next_event := INF
var day_seconds := 600.0

func setup(regions: Array, seed_value: int, day: float, seconds: float, detailed: int, settled: Array = []) -> void:
	areas.clear()
	centers.clear()
	destinations.clear()
	day_seconds = seconds
	for region in regions:
		var id := int(region.id)
		if id == detailed or id in settled:
			continue
		centers[id] = Vector2(region.center[0], region.center[1]) * 1000.0
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(Vector2i(seed_value, id))
		var people := rng.randi_range(300, 500)
		var affinity := 0 if region.biome in PRODUCERS else 1
		var demand := ceili(people / 80.0)
		var stock := [demand * 4, demand * 4]
		stock[affinity] += CARGO
		areas[id] = {
			"people": people, "named":0, "pupils": rng.randi_range(40, 100), "trained": 0,
			"product": affinity, "crafted": [0,0,0], "stock": stock, "silver": INITIAL_SILVER,
			"shift": day + id / float(Data.REGION_COUNT + 1), "days": 0,
			"trip": Trip.HOME, "due": 0.0, "to": 0, "goods": 0, "cash": 0,
			"deliveries": 0, "lost": 0, "sold": 0,
		}
		areas[id].lifetimes = make_lifetimes(people, areas[id].pupils, floori(day), rng)
	for id in areas:
		var routes: Array[int] = []
		for other in areas:
			if areas[other].product != areas[id].product:
				routes.append(other)
		var origin: Vector2 = centers[id]
		routes.sort_custom(func(a, b): return origin.distance_squared_to(centers[a]) < origin.distance_squared_to(centers[b]))
		destinations[id] = routes
	refresh_deadline()

# In the regional model pupils are Qi cultivators. Store just the expiration
# day, birth day and realm per person, latest first; only the last entry is
# consulted until the next birthday that changes the population.
static func make_lifetimes(people: int, pupils: int, day: int, rng: RandomNumberGenerator) -> Array[Vector3i]:
	var roster: Array[Vector3i] = []
	for i in people:
		var realm := 0 if i < pupils else -1
		var ages: Vector2i = Life.AGE_RANGES[realm + 1]
		var born := day - rng.randi_range(ages.x * Life.YEAR, (ages.y + 1) * Life.YEAR - 1)
		var limit: int = Life.LIMITS[realm] if realm >= 0 else rng.randi_range(Life.MORTAL_MIN, Life.MORTAL_MAX)
		roster.append(Vector3i(born + limit * Life.YEAR, born, realm))
	roster.sort()
	roster.reverse()
	return roster

static func valid_lifetimes(a: Dictionary, day: float) -> bool:
	if a.people != a.lifetimes.size()+a.get("named",0) or a.people > 500:
		return false
	var pupils := 0
	var previous := INF
	for entry in a.lifetimes:
		if not entry is Vector3i or entry.z < -1 or entry.z >= Life.LIMITS.size():
			return false
		if entry.x > previous or entry.x <= day or entry.y > day:
			return false
		previous = entry.x
		var span: int = entry.x - entry.y
		if entry.z >= 0:
			pupils += 1
			if span != Life.LIMITS[entry.z] * Life.YEAR:
				return false
		elif span % Life.YEAR != 0 or span < Life.MORTAL_MIN * Life.YEAR or span > Life.MORTAL_MAX * Life.YEAR:
			return false
	return pupils+a.get("named",0) == a.pupils

func refresh_deadline() -> void:
	next_event = INF
	for a: Dictionary in areas.values():
		next_event = minf(next_event, a.shift)
		if not a.lifetimes.is_empty():
			next_event = minf(next_event, a.lifetimes[-1].x)
		if a.trip != Trip.HOME:
			next_event = minf(next_event, a.due)

func advance(day: float) -> void:
	# Drain in chronological order, also when a skip crosses several arrivals.
	while day >= next_event:
		var at := next_event
		for a: Dictionary in areas.values():
			while not a.lifetimes.is_empty() and a.lifetimes[-1].x <= at:
				var retired: Vector3i = a.lifetimes.pop_back()
				a.people -= 1
				if retired.z >= 0:
					a.pupils -= 1
		for id in areas:
			var a: Dictionary = areas[id]
			if a.trip != Trip.HOME and a.due <= at:
				arrive(id, a, at)
			if a.shift <= at:
				a.shift += 1.0
				work(id, a, at)
		refresh_deadline()

func work(id: int, a: Dictionary, at: float) -> void:
	a.days += 1
	if a.people == 0:
		return
	var product: int = a.product
	var demand := ceili(a.people / 80.0)
	# Forests export herbs, dry regions furnace minerals. Local workshops
	# need both. Training is counted in pupil-days, not individual ranks.
	a.stock[product] = mini(CARGO * 5, a.stock[product] + demand + 6)
	# A workshop makes up to three items per season, resuming after deliveries.
	if a.crafted[0]+a.crafted[1]+a.crafted[2] < production_limit(a.days):
		Workshops.work(id,a)
	var batches := mini(demand, mini(a.stock[0], a.stock[1]))
	a.stock[0] -= batches
	a.stock[1] -= batches
	a.trained += a.pupils - a.named + batches
	if a.trip != Trip.HOME or a.stock[product] < CARGO + demand or destinations[id].is_empty():
		return
	# Only peaceful neighbours accept official trade. An embargo also applies
	# to a caravan that was already en route when a war began.
	var open: Array[int] = []
	for destination in destinations[id]:
		if not relations.hostile(id, destination):
			open.append(destination)
			if open.size() == 3:
				break
	if open.is_empty():
		return
	a.to = open[(id + int(a.deliveries)) % open.size()]
	a.stock[product] -= CARGO
	a.goods = CARGO
	a.trip = Trip.OUTBOUND
	a.due = at + duration(id, a.to)

static func production_limit(days: int) -> int:
	return mini(days,3*ceili(float(days)/Calendar.DAYS_PER_SEASON))

func duration(origin: int, destination: int) -> float:
	var start: Vector2 = centers[origin]
	return maxf(0.01, start.distance_to(centers[destination]) / SPEED / day_seconds)

func arrive(id: int, a: Dictionary, at: float) -> void:
	var item: int = a.product
	if a.trip == Trip.OUTBOUND:
		var buyer: Dictionary = areas[a.to]
		# A longer road increases the chance of losing part of the load.
		var days := duration(id, a.to)
		if posmod(hash(Vector3i(id, a.to, a.days)), 100) < mini(35, ceili(days)):
			var lost := mini(8, a.goods)
			a.goods -= lost
			a.lost += lost
		if habitats.has(id) and a.goods>0:
			var den=habitats[id]
			var i:int=den.route(centers[id],centers[a.to])
			if i>=0:
				var g:Dictionary=den.grounds[i]
				if g.watch<den.today and posmod(hash([id,a.to,a.days,g.ruler]),100)<(36 if g.lord else 12):
					g.watch=den.today
					var cargo:=mini(4+g.pack.size(),a.goods)
					a.goods-=cargo
					a.lost+=cargo
					den.stats.caravans+=1
					den.stats.attacks+=1
					den.stats.lost+=cargo
		var price := 6 if buyer.stock[item] < CARGO else 3
		var quantity := mini(a.goods, mini(maxi(0, CARGO * 2 - buyer.stock[item]), floori(float(buyer.silver) / price)))
		if buyer.people == 0 or a.people == 0 or relations.hostile(id, a.to):
			quantity = 0
		buyer.stock[item] += quantity
		a.goods -= quantity
		a.sold += quantity
		a.cash = price * quantity
		buyer.silver -= a.cash
		a.deliveries += 1
		a.trip = Trip.RETURNING
		a.due = at + days
	else:
		a.silver += a.cash
		a.stock[item] += a.goods
		a.goods = 0
		a.cash = 0
		a.to = 0
		a.due = 0.0
		a.trip = Trip.HOME

func restore(saved: Variant, day: float) -> bool:
	if not saved is Dictionary or saved.size() != areas.size():
		return false
	saved = saved.duplicate(true)
	var total := 0
	for id in areas:
		var a: Variant = saved.get(id)
		if not a is Dictionary:
			return false
		if not a.has("named"):a.named=0
		if not a.has("crafted"):
			a.crafted = [0,0,0]
		if not a.has("lifetimes"):
			a.lifetimes = areas[id].lifetimes
		for key in areas[id]:
			if typeof(a.get(key)) != typeof(areas[id][key]):
				return false
			if a[key] is int and (a[key] < 0 or a[key] > 1000000000):
				return false
		if a.crafted.size() != 3:
			return false
		for i in 3:
			if not a.crafted[i] is int or a.crafted[i] < 0 or a.crafted[i] > a.days or (i >= Workshops.products(id).size() and a.crafted[i] != 0):
				return false
		var total_crafted: int = a.crafted[0]+a.crafted[1]+a.crafted[2]
		if total_crafted > production_limit(a.days):
			return false
		if a.product != areas[id].product or not valid_lifetimes(a, day):
			return false
		if a.stock.size() != 2 or not is_finite(a.shift) or a.shift <= day or a.shift > day + 1.00001:
			return false
		for amount in a.stock:
			if not amount is int or amount < 0 or amount > CARGO * 6:
				return false
		if a.trip == Trip.HOME:
			if a.to != 0 or a.goods != 0 or a.cash != 0 or a.due != 0.0:
				return false
		elif a.trip in [Trip.OUTBOUND, Trip.RETURNING] and a.to in destinations[id]:
			if not is_finite(a.due) or a.due <= day or a.due > day + duration(id, a.to) + 0.00001:
				return false
			if a.goods > CARGO or a.cash > CARGO * 6 or (a.trip == Trip.OUTBOUND and a.cash != 0):
				return false
		else:
			return false
		total += a.silver + a.cash
	if total != areas.size() * INITIAL_SILVER:
		return false
	areas = saved
	refresh_deadline()
	return true

func summary(id: int,rural:=0) -> String:
	var a: Dictionary = areas[id]
	var road := "Дома"
	if a.trip != Trip.HOME:
		road = ("В область %02d" if a.trip == Trip.OUTBOUND else "Из области %02d") % a.to
	var text := "%d жителей · %d учеников\nТравы %d · Минералы %d\nКараван · %s" % [
		a.people+rural, a.pupils, a.stock[0], a.stock[1], road]
	var menu := Workshops.products(id)
	for i in menu.size():
		text += "\n%s ×%d" % [menu[i],a.crafted[i]]
	return text
