extends RefCounted

const Resident = preload("res://town_resident.gd")
const Town = preload("res://region17_town.gd")
const SHIFTS := [&"portal_first", &"portal_second"]
static var NAMES := Town.Roster.city_values("keepers")
const METERS_PER_UNIT := 200.0
const SILVER_PER_UNIT := 20

var town: Town
var crews: Array = []

# Saved as regular residents. Append missing crews after existing IDs in older campaigns.
func setup(layout: Town, people: Array[Resident], add_person: Callable, day: int) -> bool:
	town = layout
	crews.clear()
	for city in town.portals.size():
		crews.append([null, null])
	for person in people:
		if person.office != &"portal":
			continue
		var slot := SHIFTS.find(person.task)
		var city := person.home_city
		if slot < 0 or city < 0 or city >= crews.size() or person.cultivation == null:
			return false
		var previous: Resident = crews[city][slot]
		if previous != null and previous.alive and person.alive:
			return false
		if previous == null or person.alive:
			crews[city][slot] = person
	for city in crews.size():
		for slot in SHIFTS.size():
			if crews[city][slot] != null:
				continue
			var keeper := Resident.new(NAMES[city][slot], "", "Делит дежурства с напарником и посвящает выходные культивации.",
				Vector2.ZERO, slot, -1, Resident.BEGINNER, Color("81c9cc"))
			assign(keeper, city, slot)
			add_person.call(keeper)
		for keeper: Resident in crews[city]:
			if keeper.alive:
				update_shift(keeper, day)
	return true

func assign(person: Resident, city: int, slot: int) -> void:
	crews[city][slot] = person
	person.office = &"portal"
	person.task = SHIFTS[slot]
	person.role = "Управляющий порталом"
	person.home_city = city
	person.market_city = city
	person.point = town.portals[city] + Vector2(-1.85 if slot == 0 else 1.85, 1.2)
	person.room = -1
	person.home_room = -1
	person.path.clear()
	person.path_index = 0
	person.route.clear()
	person.managed = false
	person.moving = false

func on_duty(city: int, day: int) -> Resident:
	if city < 0 or city >= crews.size():
		return null
	var keeper: Resident = crews[city][day % 2]
	if not keeper.alive:
		keeper = crews[city][1 - day % 2]
	return keeper if keeper.alive else null

func update_shift(keeper: Resident, day: int) -> void:
	keeper.meditating = keeper != on_duty(keeper.home_city, day)
	keeper.activity = "Медитирует после смены" if keeper.meditating else "Дежурит у портала"

func distance(origin: int, destination: int) -> float:
	if origin == destination or origin < 0 or origin >= crews.size() or destination < 0 or destination >= crews.size():
		return 0.0
	var path := town.road(origin, destination)
	var length := 0.0
	for i in range(1, path.size()):
		length += path[i - 1].distance_to(path[i])
	return length

func fare(origin: int, destination: int) -> int:
	return distance_fare(distance(origin, destination))

static func distance_fare(meters:float) -> int:
	# Multiples of 20 keep the 90/5/5 split exact in whole silver.
	return SILVER_PER_UNIT * maxi(1, roundi(meters / METERS_PER_UNIT)) if meters > 0 else 0

func distribute(keeper: Resident, fee: int, treasuries: PackedInt32Array) -> void:
	var city := keeper.home_city
	var partner: Resident = crews[city][1 - SHIFTS.find(keeper.task)]
	@warning_ignore("integer_division")
	var share := fee / 20
	treasuries[city] += fee - 2 * share
	keeper.silver += share
	if partner.alive:
		partner.silver += share
	else:
		keeper.silver += share
