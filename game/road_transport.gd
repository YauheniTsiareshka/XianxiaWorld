extends RefCounted

# A paid seat belongs to a physical wagon on the existing portal-to-portal road.
# Everyone on the same departure travels together. Empty runs are never simulated.
const Town = preload("res://region17_town.gd")
enum Mode { FOOT, HORSE, FLIGHT, WAGON, FREIGHT }
const HERO := -1
const HORSE_PRICE := 300
const HORSE_SPEED := 6.0
const WAGON_SPEED := 4.0
const QI_PER_METRE := 0.1
const INTERVAL := 120
const SEATS := 6
const RIDERS := [&"visit_white",&"visit_black",&"visit_home",&"arrival",&"furnace_shop",&"furnace_home",&"goal_shop",&"goal_return"]
var horse := false
var mode := Mode.FOOT
var groups := {}
var tickets := {}
var receipts := 0
var sold := 0

static func can_fly(c) -> bool:
	return c != null and c.hp > 0 and c.active_manual >= 0 and c.gear.active_count > 0 and not c.breaking_through() and c.qi >= 1.0

static func npc_can_fly(s,p) -> bool:
	var c = p.cultivation
	return can_fly(c) and c.gear.ready_at <= s.now and not s.escorts.has(p) and c.qi > c.max_qi() * 0.25 + 1.0

static func flight_speed(c) -> float:
	return 12.0 + 2.0 * c.realm()

static func ticket_price(service, a: int, b: int) -> int:
	return ceili(service.distance(a,b) / 100.0)

static func departure(now: float) -> int:
	return (floori(now / INTERVAL) + 1) * INTERVAL

func available(a: int,b: int, now: float) -> int:
	var key := Vector3i(a,b,departure(now))
	return SEATS - groups[key].members.size() if groups.has(key) else SEATS

func add_seat(town: Town, who: Variant, key: Vector3i) -> void:
	if not groups.has(key):
		groups[key] = {"members":[], "road":town.road(key.x,key.y), "leg":1, "meters":0.0}
	groups[key].members.append(who)
	tickets[who] = key

func book(s, who: Variant, a: int, b: int, now: float) -> int:
	if not Town.Roster.city(a) or not Town.Roster.city(b) or a == b or tickets.has(who) or available(a,b,now) <= 0:
		return 0
	var key := Vector3i(a,b,departure(now))
	add_seat(s.town,who,key)
	var price := ticket_price(s.portals,a,b)
	s.treasuries[a] += price
	receipts += price
	sold += 1
	return price

func leave(who: Variant) -> void:
	if not tickets.has(who):
		return
	var key: Vector3i = tickets[who]
	tickets.erase(who)
	groups[key].members.erase(who)
	if groups[key].members.is_empty():
		groups.erase(key)
	if who is int:
		mode = Mode.FOOT
	else:
		who.travel_mode = Mode.FOOT

func interrupt(s, p) -> void:
	if not tickets.has(p):
		p.travel_mode = Mode.FOOT
		return
	var key: Vector3i = tickets[p]
	var group: Dictionary = groups[key]
	leave(p)
	if p.path.is_empty() or s.now < key.z:
		return
	# Keep the remaining bends and gates when an attack forces a passenger off.
	var target: Vector2 = p.path[-1]
	locate(group,(s.now-key.z) * WAGON_SPEED)
	var path: PackedVector2Array = group.road.slice(group.leg)
	path.append_array(s.local_path(key.y,group.road[-1],target))
	s.set_route(p,path)

func try_depart(s, p, a: int, b: int) -> bool:
	if p.freight_cart or p.horse or npc_can_fly(s,p) or (p.task not in RIDERS and p.task != &"merchant"):
		return false
	var reserve: int = maxi(30,s.Finances.reserve(p,s.market))
	if p.task == &"merchant":
		reserve += s.Market.FREIGHT_BATCH * s.market.price_at(0,s.Market.Item.MEDICINE_FIRST) + 2 * s.MERCHANT_ENTRY_DUTY + s.ESCORT_FEE
	if p.silver >= reserve + HORSE_PRICE:
		p.horse = true
		p.silver -= HORSE_PRICE
		s.treasuries[a] += HORSE_PRICE
		s.event_recorded.emit("%s · покупка лошади в городе %s · %d серебра" % [p.person_name,Town.DESTINATIONS[a],HORSE_PRICE])
		return false
	# Cargo and its hired guard must stay together on the road.
	if p.task == &"merchant" or (p.task == &"arrival" and p.migration_day < 0):
		return false
	var fee := ticket_price(s.portals,a,b)
	if p.silver < reserve + fee * (2 if p.task in [&"visit_white",&"visit_black"] else 1):
		return false
	if book(s,p,a,b,s.now) == 0:
		return false
	p.silver -= fee
	p.travel_mode = Mode.WAGON
	p.moving = false
	p.meditating = false
	p.pending_walk = 0.0
	p.activity = "Караван · " + Town.DESTINATIONS[b]
	return true

# Advance from absolute time. Saving halfway along a leg cannot repeat a toll
# or erase the remaining journey. A large time step visits each road corner.
static func locate(group: Dictionary, meters: float) -> Vector2:
	var road: PackedVector2Array = group.road
	while group.leg < road.size():
		var a := road[group.leg-1]
		var b := road[group.leg]
		var length := a.distance_to(b)
		if meters < group.meters + length:
			return a.move_toward(b,meters-group.meters)
		group.meters += length
		group.leg += 1
	return road[-1]

func advance(s, sim, now: float) -> void:
	if groups.is_empty():
		return
	for key: Vector3i in groups.keys():
		if now < key.z:
			continue
		var group: Dictionary = groups[key]
		var point := locate(group,(now-key.z) * WAGON_SPEED)
		var arrived: bool = group.leg >= group.road.size()
		for who in group.members.duplicate():
			if who is int:
				if sim == null:
					continue
				sim.hero_point = point
				sim.explore(point)
				if arrived:
					leave(who)
					sim.hero_notice = "Караван прибыл · " + Town.DESTINATIONS[key.y]
					sim.record_world_event(sim.hero_notice)
				continue
			if not who.alive or who.path.is_empty() or who.task not in RIDERS:
				leave(who)
				continue
			var previous: Vector2 = who.point
			who.point = point
			who.moving = not arrived
			who.face_direction(point-previous)
			s.update_body_cell(who,previous)
			if arrived:
				var target: Vector2 = who.path[-1]
				leave(who)
				s.set_route(who,s.local_path(key.y,point,target))
				who.activity = "Прибыл с караваном"

func save_state(indices: Dictionary) -> Dictionary:
	var manifest := {}
	for who in tickets:
		manifest[HERO if who is int else indices[who]] = tickets[who]
	return {"horse":horse, "mode":mode, "manifest":manifest, "receipts":receipts, "sold":sold}

func restore(data: Variant, s) -> bool:
	if not data is Dictionary or not data.get("horse") is bool or not data.get("mode") is int or data.mode not in [Mode.FOOT,Mode.HORSE,Mode.FLIGHT,Mode.WAGON]:
		return false
	if not data.get("manifest") is Dictionary or not data.get("sold") is int or data.sold < data.manifest.size() or not data.get("receipts") is int or data.receipts < 0:
		return false
	if (data.mode == Mode.WAGON) != data.manifest.has(HERO) or (data.mode == Mode.HORSE and not data.horse):
		return false
	for id in data.manifest:
		var key: Variant = data.manifest[id]
		if not id is int or id < HERO or id >= s.all_people.size() or not key is Vector3i:
			return false
		if not Town.Roster.city(key.x) or not Town.Roster.city(key.y) or key.x == key.y or key.z <= 0 or key.z % INTERVAL != 0 or key.z > departure(s.now):
			return false
		if (s.now-key.z)*WAGON_SPEED >= s.portals.distance(key.x,key.y) or (groups.has(key) and groups[key].members.size() >= SEATS):
			return false
		var who: Variant = HERO if id == HERO else s.all_people[id]
		if id != HERO:
			if not who.alive or who.path.is_empty() or who.task not in RIDERS or s.town.city_at(who.path[-1]) != key.y:
				return false
			who.travel_mode = Mode.WAGON
		add_seat(s.town,who,key)
	horse = data.horse
	mode = data.mode
	receipts = data.receipts
	sold = data.sold
	return true
