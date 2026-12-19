extends RefCounted

const Roster = preload("res://crane_settlements.gd")

const Town = preload("res://region17_town.gd")
const Resident = preload("res://town_resident.gd")
const Cultivation = preload("res://cultivation_state.gd")
const Sense = preload("res://spirit_sense.gd")
const Rule = preload("res://faction_rule.gd")
const NONE := -1
const BRANCHES := Roster.BRANCHES
const CRIMSON := Roster.CRIMSON
static var NAMES := Roster.city_names + Roster.sect_names
const PRICE := 15000
const ROBE := Color("ff8292")
const SEATS := {
	"Сюэ Лин": [&"crimson_head", "Глава Багровой Звезды", 26, 3, Vector2(0, -3)],
	"Чжу Дань": [&"crimson_brewer", "Алхимик Багровой Звезды", 20, 1, Vector2(8, 1)],
	"Ло Янь": [&"crimson_elder", "Старейшина Багровой Звезды", 21, 0, Vector2(-7, 0)],
	"Цзинь Хо": [&"crimson_pupil", "Ученик Багровой Звезды", 12, 5, Vector2(-4, 5)],
	"Мэй Лань": [&"crimson_pupil", "Ученица Багровой Звезды", 11, 1, Vector2(4, 5)],
	"Хань Чи": [&"crimson_scout", "Дозорный Багровой Звезды", 9, 2, Vector2(-2, 9)],
	"Янь То": [&"smith", "Кузнец Багровой Звезды", 15, 3, Vector2(-8, 3)],
}
var rule := Rule.new()
var hero := NONE:
	set(value):
		if hero != value:
			rule.leader = NONE
		hero = value
var wars: Array[Vector2i] = []

func _init() -> void:
	for i in Roster.CITY_COUNT:
		set_war(i, CRIMSON, true)
	set_war(BRANCHES, CRIMSON, true)

static func of(person: Resident) -> int:
	var sect := Roster.sect_id(person.faction)
	if sect >= 0:
		return sect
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
		rule.alliances.erase(pair)
		wars.append(pair)

func enemies(a: int, b: int) -> bool:
	return a >= 0 and b >= 0 and a != b and wars.has(Vector2i(mini(a, b), maxi(a, b)))

func save_state() -> Dictionary:
	return {"roster": Roster.keys.duplicate(), "hero": hero, "wars": wars.duplicate(), "rule": rule.save_state()}

func restore(data: Variant) -> bool:
	if not data is Dictionary or not data.get("hero") is int or data.hero < NONE or data.hero >= NAMES.size() or not data.get("wars") is Array:
		return false
	var layout: Variant = data.get("roster", ["city/white","city/black","city/jade","sect/branches","sect/crimson"])
	if not layout is Array or layout != Roster.keys:
		return false
	var restored: Array[Vector2i] = []
	for pair in data.wars:
		if not pair is Vector2i or pair.x < 0 or pair.x >= pair.y or pair.y >= NAMES.size() or restored.has(pair):
			return false
		restored.append(pair)
	var government := Rule.new()
	if data.has("rule") and not government.restore(data.rule, data.hero, restored):
		return false
	hero = data.hero
	rule = government
	wars = restored
	return true

static func populate(add: Callable) -> void:
	if not Roster.HAS_CRIMSON:
		return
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
		add.call(person)

# Other sects share the ordinary council, shops, campaigns and daily practice.
# A founder entry gives name, office, cultivation rank and offset from the court.
static func populate_schools(add: Callable) -> void:
	for side in Roster.sect_ids:
		if side in [BRANCHES,CRIMSON]:
			continue
		var school: Dictionary = Roster.SECTS[side-Roster.CITY_COUNT]
		for seat: Array in school.founders:
			var p := Resident.new(seat[0], school_title(seat[1]), school.name, school.court + seat[3], 1)
			p.office = seat[1]
			p.faction = StringName(school.name)
			p.tint = school.color
			p.managed = true
			p.task = &"sect"
			p.meditating = true
			p.silver = 120
			p.merits = Resident.Merits.new()
			p.cultivation = Cultivation.new(seat[2], 1.0, false)
			p.cultivation.traits = p.traits
			var manual: int = school.manuals[0]
			p.cultivation.manual_levels[manual] = p.cultivation.rank
			p.cultivation.select_manual(manual)
			add.call(p)

static func school_title(office: StringName) -> String:
	return {&"sect_head":"Глава секты", &"elder":"Старейшина", &"mentor":"Алхимик секты",
		&"smith":"Кузнец секты", &"disciple":"Ученик"}[office]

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

func routine(society, person: Resident, _day: int, hour: float) -> void:
	var school := of(person)
	var post := Roster.court(school)
	if school != CRIMSON and not person.admission.joined:
		for seat: Array in Roster.SECTS[school-Roster.CITY_COUNT].founders:
			if person.person_name == seat[0]:
				post += seat[3]
				break
	elif school == CRIMSON and person.office == &"smith":
		post += SEATS["Янь То"][4]
	elif person.admission.joined:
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
		if person.office == &"smith":
			person.meditating = hour < 10.0 or hour >= 18.0
			person.activity = "Медитирует" if person.meditating else "Работает в кузнице"
			return
		var on_shift := person.office in [&"crimson_brewer",&"mentor"] and hour < 2.0
		person.meditating = not on_shift
		person.activity = "Работает у алхимической печи" if on_shift else ("Медитирует у Багровой Звезды" if school == CRIMSON else "Медитирует в секте")

# Evaluate only fighters on decision ticks, never once per frame per civilian.
func engage(society, person: Resident) -> bool:
	if person.room >= 0 or (not person.paid_guard and Roster.sect_id(person.faction) < 0):
		return false
	var side := of(person)
	var deployed: bool = society.campaigns.duty.has(person)
	if deployed and society.campaigns.duty[person].back:
		return false
	if deployed and society.campaigns.duty[person].kind == society.campaigns.Raids.SCOUT:
		return false
	if deployed and society.campaigns.intercept(society,person):
		return true
	var village_guard: bool = deployed and society.campaigns.duty[person].kind == society.campaigns.Protection.WATCH
	var watch: bool = village_guard or (deployed and society.campaigns.duty[person].kind == "tree_watch")
	var radius: float = society.campaigns.Protection.RADIUS if village_guard else society.Post.RADIUS
	var post: Vector2 = society.campaigns.duty[person].goal if watch else Vector2.ZERO
	var distance := person.point.distance_to(society.hero_body)
	var attack_hero: bool = enemies(side, hero) and distance < 14.0 and clear_path(society, person.point, society.hero_body) \
		and society.sees_hero(person,society.hero_status.call())
	if watch and post.distance_to(society.hero_body) > radius:
		attack_hero = false
	# Reuse the spatial index used by animals. Ignore enemies behind a wall or river.
	var target: Resident = society.closest_wildlife_person(person.point, distance if attack_hero else 14.0,
		func(other: Resident) -> bool:
			var wanted := other.wanted_by.has(side)
			if other.room >= 0 or (not wanted and not enemies(side, of(other))):
				return false
			if watch and post.distance_to(other.point) > radius:
				return false
			if deployed and society.campaigns.duty[person].kind == "intercept" and society.campaigns.carries(society.campaigns.duty.get(other,{}),society.all_people,other):
				var protector: Resident = society.campaigns.escort(society,other)
				if protector != null and protector.point.distance_to(other.point) < 12:
					return false
			if deployed and not wanted and of(other) < Roster.CITY_COUNT and not other.paid_guard and other.task != &"escort":
				return false
			return Sense.spots(person, other) and clear_path(society, person.point, other.point),
		person.faction if Roster.sect(side) else &"")
	if target == null and not attack_hero:
		return false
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
				if target.alive and (target.wanted_by.has(of(person)) or enemies(of(person), of(target))):
					var cause := "розыск беглеца" if target.wanted_by.has(of(person)) else "война фракций"
					society.damage_person(target, hit, false, false, cause + " · " + person.person_name, source, null, person))
	return true

static func clear_path(society, origin: Vector2, target: Vector2) -> bool:
	return society.bandit_strike_clear(origin, target) and not society.town.water_crossed(origin, target)
