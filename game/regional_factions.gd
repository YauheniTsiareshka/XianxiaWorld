extends RefCounted

const Town = preload("res://region17_town.gd")
const Resident = preload("res://town_resident.gd")
const Cultivation = preload("res://cultivation_state.gd")
const Alchemy = preload("res://alchemy.gd")
const NONE := -1
const BRANCHES := 3
const CRIMSON := 4
const NAMES := [Town.CITY_NAMES[0], Town.CITY_NAMES[1], Town.CITY_NAMES[2], Town.SECT_NAME, Town.CRIMSON_NAME]
const PRICE := 15000
const ROBE := Color("ff8292")
const SEATS := {
	"Сюэ Лин": [&"crimson_head", "Глава Багровой Звезды", 26, 3, Vector2(0, -3)],
	"Чжу Дань": [&"crimson_brewer", "Алхимик Багровой Звезды", 17, 1, Vector2(8, 1)],
	"Ло Янь": [&"crimson_elder", "Старейшина Багровой Звезды", 21, 0, Vector2(-7, 0)],
	"Цзинь Хо": [&"crimson_pupil", "Ученик Багровой Звезды", 12, 5, Vector2(-4, 5)],
	"Мэй Лань": [&"crimson_pupil", "Ученица Багровой Звезды", 11, 1, Vector2(4, 5)],
	"Хань Чи": [&"crimson_scout", "Дозорный Багровой Звезды", 9, 2, Vector2(-2, 9)],
}
var hero := NONE
var wars: Array[Vector2i] = []

func _init() -> void:
	for i in CRIMSON:
		set_war(i, CRIMSON, true)

static func of(person: Resident) -> int:
	if person.faction == Town.CRIMSON_NAME:
		return CRIMSON
	if person.faction == Town.SECT_NAME:
		return BRANCHES
	if person.role == "Бандит" or person.oath.deserted >= 0:
		return NONE
	return person.home_city

func set_war(a: int, b: int, active: bool) -> void:
	if a < 0 or b < 0 or a == b or a >= NAMES.size() or b >= NAMES.size():
		return
	var pair := Vector2i(mini(a, b), maxi(a, b))
	if not active:
		wars.erase(pair)
	elif not wars.has(pair):
		wars.append(pair)

func enemies(a: int, b: int) -> bool:
	return a >= 0 and b >= 0 and a != b and wars.has(Vector2i(mini(a, b), maxi(a, b)))

func save_state() -> Dictionary:
	return {"hero": hero, "wars": wars.duplicate()}

func restore(data: Variant) -> bool:
	if not data is Dictionary or not data.get("hero") is int or data.hero < NONE or data.hero >= NAMES.size() or not data.get("wars") is Array:
		return false
	var restored: Array[Vector2i] = []
	for pair in data.wars:
		if not pair is Vector2i or pair.x < 0 or pair.x >= pair.y or pair.y >= NAMES.size() or restored.has(pair):
			return false
		restored.append(pair)
	hero = data.hero
	wars = restored
	return true

static func populate(add: Callable) -> void:
	for identity: String in SEATS:
		var spec: Array = SEATS[identity]
		var person := Resident.new(identity, spec[1], "Почитает Багровую Звезду.", Town.CRIMSON_COURT + spec[4], spec[3])
		person.office = spec[0]
		person.faction = StringName(Town.CRIMSON_NAME)
		person.tint = ROBE
		person.managed = true
		person.task = &"crimson"
		person.meditating = true
		person.activity = "Медитирует у Багровой Звезды"
		person.silver = 120
		var c := Cultivation.new(spec[2], 1.0, false)
		person.cultivation = c
		c.traits = person.traits
		c.manual_levels[Cultivation.CRIMSON] = c.rank
		c.select_manual(Cultivation.CRIMSON)
		if person.office == &"crimson_head":
			person.scrolls[Cultivation.CRIMSON] = 1
		elif person.office == &"crimson_brewer":
			c.manual_levels[Cultivation.ALCHEMY] = c.rank
			c.alchemy.learn(0)
			c.alchemy.learn(4)
			person.herbs = PackedInt32Array([14, 14, 14, 0])
			person.medicines[0] = 3
			person.medicines[4] = 3
		add.call(person)

static func brew(person: Resident, day: int, rng: RandomNumberGenerator) -> void:
	var id := 4 if day % 2 == 0 else 0
	if person.medicines[id] >= 6:
		return
	var recipe: Array = Alchemy.RECIPES[id]
	for i in person.herbs.size():
		if person.herbs[i] < recipe[i]:
			return
	for i in person.herbs.size():
		person.herbs[i] -= recipe[i]
	var c := person.cultivation
	if c.alchemy.attempt(id, c.manual_levels[Cultivation.ALCHEMY], rng.randi_range(0, 99)):
		person.medicines[id] += 1

static func admit(person: Resident) -> void:
	person.begin_cultivation(Cultivation.CRIMSON)
	person.cultivation.select_manual(Cultivation.CRIMSON)
	person.office = &"crimson_pupil"
	person.faction = StringName(Town.CRIMSON_NAME)
	person.role = "Ученик Багровой Звезды"
	person.task = &"crimson"
	person.activity = "Принят в секту Багровой Звезды"
	person.meditating = false
	person.tint = ROBE

func routine(society, person: Resident, _day: int, _hour: float) -> void:
	var post := Town.CRIMSON_COURT
	if person.admission.joined:
		# Leave the five-metre trial circle clear for the next candidates.
		var slot: int = society.all_people.find(person)
		var side := 1 if slot % 2 == 0 else -1
		post += Vector2(side * (6.0 + 1.6 * (floori(slot / 2.0) % 6)), 8.5 + 1.6 * (floori(slot / 12.0) % 8))
	elif SEATS.has(person.person_name):
		post += SEATS[person.person_name][4]
	else:
		return
	if person.point.distance_to(post) > 1.2:
		if person.path.is_empty() or person.path[-1] != post:
			society.set_route(person, PackedVector2Array([post]))
		person.activity = "Возвращается в обитель"
	else:
		person.path.clear()
		person.path_index = 0
		person.meditating = true
		person.activity = "Медитирует у Багровой Звезды"

# Evaluate only fighters on decision ticks, never once per frame per civilian.
func engage(society, person: Resident) -> bool:
	if person.room >= 0 or (not person.paid_guard and person.faction != Town.SECT_NAME and person.faction != Town.CRIMSON_NAME):
		return false
	var side := of(person)
	var deployed: bool = society.campaigns.duty.has(person)
	if deployed and society.campaigns.duty[person].back:
		return false
	var distance := person.point.distance_to(society.hero_body)
	var attack_hero := enemies(side, hero) and distance < 14.0 and clear_path(society, person.point, society.hero_body)
	# Reuse the spatial index used by animals. Ignore enemies behind a wall or river.
	var target: Resident = society.closest_wildlife_person(person.point, distance if attack_hero else 14.0,
		func(other: Resident) -> bool:
			if other.room >= 0 or not enemies(side, of(other)):
				return false
			if deployed and of(other) < BRANCHES and not other.paid_guard and other.task != &"escort":
				return false
			return clear_path(society, person.point, other.point),
		person.faction if side == BRANCHES or side == CRIMSON else &"")
	if target == null and not attack_hero:
		return deployed and society.campaigns.intercept(society,person)
	if deployed and target != null and society.campaigns.retreat_if_outmatched(society,person,target):
		return false
	var aim: Vector2 = target.point if target != null else society.hero_body
	person.meditating = false
	person.activity = "Защищает фракцию · " + NAMES[side]
	if person.point.distance_to(aim) > society.npc_attack_reach(person, society.BANDIT_REACH):
		society.pursue(person, aim)
		return true
	person.path.clear()
	person.path_index = 0
	if society.now - person.strike_at < society.GUARD_STRIKE_PERIOD:
		return true
	if target == null:
		society.hero_hit.call(person, person.strength() * 0.30, society.BANDIT_REACH)
	else:
		society.attack_target(person, target, person.strength() * 0.30, society.BANDIT_REACH,
			func(hit: float, source: Vector2):
				if target.alive and enemies(of(person), of(target)):
					society.damage_person(target, hit, false, false, "война фракций · " + person.person_name, source, null, person))
	return true

static func clear_path(society, origin: Vector2, target: Vector2) -> bool:
	return society.bandit_strike_clear(origin, target) and not society.town.water_crossed(origin, target)
