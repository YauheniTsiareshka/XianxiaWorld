extends RefCounted

const Snapshot = preload("res://snapshot_fields.gd")
const Traits = preload("res://spiritual_traits.gd")
const Mountains = preload("res://mountain_sites.gd")
const SAVE_FIELDS := [
	"rank", "talent", "manual_levels", "manual_progress", "ability_levels",
	"ability_experience", "active_manual", "breakthrough", "failed_attempts", "pills",
	"injured", "qi", "hp",
]

const STAGES := ["Сбор Ци", "Заложение Основ", "Создание Ядра", "Зарождение Души", "Трансформация Души"]
const MAX_RANK := 50
const HIGHEST_MANUAL_STAGE := 3
const LEVELS_PER_REALM := 10
const QI_BASE := [560.0, 20000.0, 60000.0, 160000.0, 380000.0]
# Equal base stats, full qi and health: the 20th basic projectile defeats the target.
const ABSORPTION_BASE := [36, 1950, 5800, 13900, 30800]
const ATTACK_BASE := [100.0, 3000.0, 8900.0, 22000.0, 50000.0]
const QI_PER_LEVEL := [700.0, 1400.0, 2100.0, 3500.0, 5600.0]
const ATTACK_PER_LEVEL := [100.0, 150.0, 200.0, 350.0, 600.0]
const ABSORPTION_PER_LEVEL := [64, 80, 95, 175, 320]
const ABILITY_TYPES := ["Атака", "Защита", "Движение", "Побег", "По площади"]
const ABILITY_UNLOCK_LEVELS := [1, 5, 13, 25, 31]
const MAX_ABILITY_MASTERY := 100
const BASE_CULTIVATION_SPEED := 0.70
const MOVEMENT_BONUS_PERCENT_PER_MANUAL_LEVEL := 0.5
const SAVED_RESOURCE_EPSILON := 0.0001
# The layout preserves the IDs used by the ability bar.
enum AbilityType { ATTACK, DEFENCE, MOVEMENT, ESCAPE, AREA }
const QI_GUARD := 1
const ICE_NEEDLE := 2
const ICE_GUARD := 3
const WAVE_DISCOUNT := 50
const COUNTER_SECONDS := 3.0
const COUNTER_DAMAGE := 35
const WATER_ATTACK := 4
const WATER_DEFENCE := 5
const ICE_MOVEMENT := 6
const WATER_MOVEMENT := 7
const WATER_ESCAPE := 8
const FIRE := 3
const STEEL := 4
const VINE := 5
const ALCHEMY := 6
const SOUL_ALCHEMY := 7
const STAR := 8
const CRIMSON := 9
const ALCHEMY_BOOKS := [ALCHEMY, SOUL_ALCHEMY]
const DEFAULT_MANUAL := [0, 1, 2, STAR, STAR]
const BRANCHES := [FIRE, STEEL, VINE]
const ABILITY_LAYOUT := [
	Vector2i(0, AbilityType.ATTACK),
	Vector2i(0, AbilityType.DEFENCE),
	Vector2i(1, AbilityType.ATTACK),
	Vector2i(1, AbilityType.DEFENCE),
	Vector2i(2, AbilityType.ATTACK),
	Vector2i(2, AbilityType.DEFENCE),
	Vector2i(1, AbilityType.MOVEMENT),
	Vector2i(2, AbilityType.MOVEMENT),
	Vector2i(2, AbilityType.ESCAPE),
	Vector2i(FIRE, AbilityType.ATTACK),
	Vector2i(FIRE, AbilityType.DEFENCE),
	Vector2i(FIRE, AbilityType.MOVEMENT),
	Vector2i(FIRE, AbilityType.ESCAPE),
	Vector2i(STEEL, AbilityType.ATTACK),
	Vector2i(STEEL, AbilityType.DEFENCE),
	Vector2i(STEEL, AbilityType.MOVEMENT),
	Vector2i(STEEL, AbilityType.ESCAPE),
	Vector2i(VINE, AbilityType.ATTACK),
	Vector2i(VINE, AbilityType.DEFENCE),
	Vector2i(VINE, AbilityType.MOVEMENT),
	Vector2i(VINE, AbilityType.ESCAPE),
	Vector2i(STAR, AbilityType.ATTACK),
	Vector2i(STAR, AbilityType.DEFENCE),
	Vector2i(STAR, AbilityType.MOVEMENT),
	Vector2i(STAR, AbilityType.ESCAPE),
	Vector2i(STAR, AbilityType.AREA),
	Vector2i(CRIMSON, AbilityType.ATTACK),
	Vector2i(CRIMSON, AbilityType.DEFENCE),
	Vector2i(CRIMSON, AbilityType.MOVEMENT),
	Vector2i(CRIMSON, AbilityType.ESCAPE),
]
const MANUALS := [
	{
		"name": "Закалка ци", "purification": 0.50, "ceiling": 10,
		"style": "Серия волн · Под покровом волна стоит вдвое меньше ци.",
		"abilities": [
			{"name": "Волна ци", "description": "Летит к курсору. Под покровом стоит вдвое меньше ци.", "cost": 22.0, "power": 20.0, "prepare": 0.65, "range": 8.0},
			{"name": "Покров ци", "description": "Смягчает каждый удар. Начни «Волну ци» под покровом, чтобы потратить вдвое меньше ци.", "cost": 17.0, "power": 55.0, "prepare": 0.30, "cooldown": 5.0},
		],
	},
	{
		"name": "Ледяное основание", "purification": 0.56, "ceiling": 20,
		"style": "Контрудар · Прими удар завесой и ответь усиленной иглой.",
		"abilities": [
			{"name": "Ледяная игла", "description": "Бьёт по ближайшей цели. После блока завесой наноси ответный удар.", "cost": 30.0, "power": 35.0, "prepare": 0.75, "range": 9.0},
			{"name": "Ледяная завеса", "description": "Ломается от первого удара. Начни «Ледяную иглу» в течение 3 с после блока, чтобы нанести ещё 35 урона.", "cost": 24.0, "power": 75.0, "prepare": 0.36, "cooldown": 5.0},
			{"name": "Ледяной отскок", "description": "Телепортирует в сторону, противоположную курсору, оставляя ледяные осколки.", "cost": 26.0, "prepare": 0.45, "range": 20.0, "cooldown": 5.0},
		],
	},
	{
		"name": "Тихая вода", "purification": 0.65, "ceiling": 30,
		"abilities": [
			{"name": "Рябь у берега", "description": "Посылает к цели сосредоточенную волну водной ци.", "cost": 40.0, "power": 55.0, "prepare": 0.85, "range": 10.0},
			{"name": "Зеркальный омут", "description": "Окружает культиватора гладью водной ци, на время поглощающей часть урона.", "cost": 32.0, "power": 105.0, "prepare": 0.42},
			{"name": "Обратное течение", "description": "Поток воды телепортирует культиватора в сторону курсора.", "cost": 28.0, "prepare": 0.45, "range": 20.0, "cooldown": 5.0},
			{"name": "Тихая заводь", "description": "Срабатывает, когда удар опускает здоровье до 25% или ниже. Течение уносит культиватора от противника.", "range": 24.0, "cooldown": 30.0},
		],
	},
	{
		"name": "Огненный дух", "purification": 0.65, "ceiling": 30,
		"style": "Атака · Сильный дальний удар за высокую цену ци. Защита кратковременна.",
		"abilities": [
			{"name": "Искра солнца", "description": "Сгусток пламени поражает ближайшую цель.", "cost": 68.0, "power": 100.0, "prepare": 0.66, "range": 12.0},
			{"name": "Огненный венец", "description": "Кольцо пламени смягчает каждый удар.", "cost": 27.0, "power": 18.0, "duration": 2.0, "prepare": 0.25, "cooldown": 5.0},
			{"name": "Пламенный шаг", "description": "Рывок к курсору оставляет след искр.", "cost": 34.0, "prepare": 0.32, "range": 18.0, "cooldown": 5.0},
			{"name": "Крылья феникса", "description": "Когда удар снижает здоровье до 25% или ниже, вспышка уносит от врага.", "range": 23.0, "cooldown": 28.0},
		],
	},
	{
		"name": "Стальная кожа", "purification": 0.65, "ceiling": 30,
		"style": "Защита · Прочная чешуя держится долго. Удар и шаг требуют сближения.",
		"abilities": [
			{"name": "Стальной кулак", "description": "Удар сжатой ци поражает ближайшую цель на малой дистанции.", "cost": 32.0, "power": 48.0, "prepare": 0.72, "range": 6.0},
			{"name": "Стальная чешуя", "description": "Пластинки духа надолго смягчают каждый удар.", "cost": 48.0, "power": 145.0, "duration": 5.0, "prepare": 0.58, "cooldown": 7.0},
			{"name": "Тяжёлая поступь", "description": "Короткий шаг к курсору с выбросом стальной ци.", "cost": 25.0, "prepare": 0.5, "range": 14.0, "cooldown": 5.5},
			{"name": "Сброс доспеха", "description": "Когда удар снижает здоровье до 25% или ниже, оболочка раскалывается и отбрасывает тебя от врага.", "range": 18.0, "cooldown": 22.0},
		],
	},
	{
		"name": "Гибкая лоза", "purification": 0.65, "ceiling": 30,
		"style": "Движение · Дальний и частый шаг. Лёгкие удары уступают огню по силе.",
		"abilities": [
			{"name": "Хлёст лозы", "description": "Колючая лоза быстро бьёт ближайшую цель.", "cost": 26.0, "power": 28.0, "prepare": 0.62, "range": 9.0},
			{"name": "Живое плетение", "description": "Сплетённые ветви смягчают каждый удар.", "cost": 29.0, "power": 26.0, "duration": 3.0, "prepare": 0.32, "cooldown": 5.0},
			{"name": "Прыжок лозы", "description": "Лоза тянет тебя к курсору, оставляя след из листьев.", "cost": 19.0, "prepare": 0.24, "range": 28.0, "cooldown": 3.0},
			{"name": "Раскрытие лотоса", "description": "Когда удар снижает здоровье до 25% или ниже, лотос уносит далеко от врага.", "range": 32.0, "cooldown": 25.0},
		],
	},
	{
		"name": "Нефритовый тигель", "purification": 0.56, "ceiling": 20,
		"style": "Алхимия · Приготовление пилюль. Опыт даёт удачная варка.",
		"attack": 50, "absorption": 10, "abilities": [],
	},
	{
		"name": "Печь небесной души", "purification": 0.75, "ceiling": 40,
		"style": "Высшая алхимия · Приготовление пилюль. Мастерство общее для обеих техник.",
		"attack": 60, "absorption": 12, "abilities": [],
	},
	{
		"name": "Звёздная Душа", "purification": 0.75, "ceiling": 40,
		"style": "Созвездие · На 31-м уровне открывается удар по площади.",
		"abilities": [
			{"name": "Звёздный луч", "description": "Свет звезды поражает ближайшую цель в пределах досягаемости.", "cost": 45.0, "power": 55.0, "prepare": 0.75, "range": 10.0},
			{"name": "Звёздная мантия", "description": "Созвездие смягчает каждый удар.", "cost": 35.0, "power": 105.0, "duration": 4.0, "prepare": 0.38, "cooldown": 6.0},
			{"name": "Шаг кометы", "description": "Шаг к курсору оставляет след звёздной пыли.", "cost": 55.0, "prepare": 0.20, "range": 26.0, "cooldown": 3.5},
			{"name": "Уход за горизонт", "description": "При падении здоровья до 25% или ниже звёздный свет уносит от врага.", "range": 36.0, "cooldown": 32.0},
			{"name": "Звёздный дождь", "description": "Поражает всех врагов в круге вокруг культиватора.", "cost": 1200.0, "power": 240.0, "prepare": 1.15, "range": 9.0, "cooldown": 12.0},
		],
	},
	{
		"name": "Сердце Багровой Звезды", "purification": 0.75, "ceiling": 40,
		"style": "Мощный одиночный удар · Высокий расход ци и слабый щит.",
		"abilities": [
			{"name": "Падение звезды", "description": "Сгусток багровой ци пробивает одну цель.", "cost": 90.0, "power": 155.0, "prepare": 0.95, "range": 11.0},
			{"name": "Пепельная вуаль", "description": "Тонкая завеса смягчает каждый удар.", "cost": 35.0, "power": 65.0, "duration": 3.0, "prepare": 0.38, "cooldown": 7.0},
			{"name": "Багровая вспышка", "description": "Мгновенный шаг к курсору.", "cost": 65.0, "prepare": 0.22, "range": 21.0, "cooldown": 4.0},
			{"name": "Последняя искра", "description": "При падении здоровья до 25% или ниже уносит от врага.", "range": 30.0, "cooldown": 38.0},
		],
	},
]
const PILLS := ["Пилюля основания", "Пилюля ядра", "Пилюля зарождения души", "Пилюля трансформации души"]
const BREAKTHROUGH_TARGET := 100.0
const BREAKTHROUGH_GATHER_TIME := 1.10
enum Transition { UNAVAILABLE, FAILED, SUCCEEDED }

var rank: int
var talent: float
var traits := Traits.new()
var manual_levels := empty_scrolls()
var manual_progress := PackedFloat64Array()
var ability_levels := PackedInt32Array()
var ability_experience := PackedFloat64Array()
var active_manual := -1
var breakthrough := 0.0
var breakthrough_finish_at := -1.0
var natural_attempt := false
var attempt_chance := 0.0
var lotus_insights := 0
var failed_attempts := 0
var pills := PackedInt32Array([0, 0, 0, 0])
const Alchemy = preload("res://alchemy.gd")
var alchemy := Alchemy.new()
const Injury = preload("res://injury.gd")
var injury := Injury.new()
# Legacy saves contain only this flag. Those wounds required treatment.
var injured: bool:
	get: return injury.severity != Injury.Severity.NONE
	set(value):
		if value:
			injury.suffer(Injury.Severity.HEAVY)
		else:
			injury.heal()

# The tenth dose and later doses have no effect until the next calendar day.
const INSIGHT_GAINS := [30, 27, 24, 21, 18, 15, 12, 9, 6]
var insight_day := -1
var insight_count := 0
var qi: float
var hp: float

func _init(initial_rank := 1, initial_talent := 1.0, with_manual := true) -> void:
	manual_progress.resize(MANUALS.size())
	rank = clampi(initial_rank, 1, MAX_RANK)
	talent = initial_talent
	if with_manual:
		active_manual = DEFAULT_MANUAL[realm()]
		manual_levels[0] = 1
		manual_levels[active_manual] = mini(rank, MANUALS[active_manual].ceiling)
	ability_levels.resize(ABILITY_LAYOUT.size())
	for id in ability_levels.size():
		if is_active_ability(id):
			ability_levels[id] = 1
	ability_experience.resize(ability_levels.size())
	qi = max_qi()
	hp = max_hp()

func save_state() -> Dictionary:
	var state := Snapshot.capture(self, SAVE_FIELDS)
	state.breakthrough_finish_at = breakthrough_finish_at
	if breaking_through():
		state.natural_attempt = natural_attempt
		state.attempt_chance = attempt_chance
	if lotus_insights != 0:
		state.lotus_insights = lotus_insights
	state.traits = traits.save_state()
	state.alchemy = alchemy.save_state()
	state.injury = injury.save_state()
	state.insight_day = insight_day
	state.insight_count = insight_count
	return state

static func empty_scrolls() -> PackedInt32Array:
	var stack := PackedInt32Array()
	stack.resize(MANUALS.size())
	return stack

static func expand_scrolls(data: Variant) -> Variant:
	if data is Dictionary and data.get("scrolls") is PackedInt32Array and data.scrolls.size() in [3, 6, 9]:
		data = data.duplicate()
		data.scrolls = data.scrolls.duplicate()
		data.scrolls.resize(MANUALS.size())
	for key in ["pills", "breakthrough_pills"]:
		if data is Dictionary and data.get(key) is PackedInt32Array and data[key].size() == 2:
			data = data.duplicate()
			data[key] = data[key].duplicate()
			data[key].resize(PILLS.size())
	return data

func restore_state(state: Variant) -> bool:
	# Stage 6 saves used three manuals and nine fixed ability IDs.
	if state is Dictionary and state.get("manual_levels") is PackedInt32Array and state.manual_levels.size() in [3, 6, 9]:
		var old_count: int = state.manual_levels.size()
		var old_abilities: int = {3: 9, 6: 21, 9: 26}[old_count]
		state = state.duplicate()
		for key in ["manual_levels", "manual_progress", "ability_levels", "ability_experience"]:
			var manuals: bool = key.begins_with("manual")
			if typeof(state.get(key)) != typeof(get(key)) or state[key].size() != (old_count if manuals else old_abilities):
				return false
			state[key] = state[key].duplicate()
			state[key].resize(MANUALS.size() if manuals else ABILITY_LAYOUT.size())
		for id in range(old_abilities, ABILITY_LAYOUT.size()):
			if is_active_ability(id):
				state.ability_levels[id] = 1
	state = expand_scrolls(state)
	if not Snapshot.valid(self, state, SAVE_FIELDS) or not alchemy.restore(state.get("alchemy", {})):
		return false
	if state.rank < 1 or state.rank > MAX_RANK or state.talent <= 0.0 or state.hp < -SAVED_RESOURCE_EPSILON or state.qi < -SAVED_RESOURCE_EPSILON:
		return false
	if state.active_manual < -1 or state.active_manual >= MANUALS.size():
		return false
	if state.active_manual >= 0 and state.manual_levels[state.active_manual] == 0:
		return false
	if state.active_manual == -1 and state.manual_levels.count(0) != MANUALS.size():
		return false
	for index in MANUALS.size():
		if state.manual_levels[index] < 0 or state.manual_levels[index] > MANUALS[index].ceiling:
			return false
		if not is_finite(state.manual_progress[index]) or state.manual_progress[index] < 0.0:
			return false
	for id in ABILITY_LAYOUT.size():
		if state.ability_levels[id] < 0 or state.ability_levels[id] > MAX_ABILITY_MASTERY:
			return false
		if not is_finite(state.ability_experience[id]) or state.ability_experience[id] < 0.0:
			return false
	for count in state.pills:
		if count < 0:
			return false
	var finish_at: Variant = state.get("breakthrough_finish_at", -1.0)
	var natural: Variant = state.get("natural_attempt", false)
	var odds: Variant = state.get("attempt_chance", 0.0)
	var discoveries: Variant = state.get("lotus_insights", 0)
	if not natural is bool or not odds is float or not is_finite(odds) or odds < 0.0 or odds > 1.0:
		return false
	if not discoveries is int or discoveries < 0 or discoveries >= (1 << Mountains.CENTERS.size()):
		return false
	if not finish_at is float or not is_finite(finish_at) or (finish_at < 0.0 and finish_at != -1.0):
		return false
	if state.has("traits") and not traits.restore_state(state.traits):
		return false
	var dose_day: Variant = state.get("insight_day", -1)
	var doses: Variant = state.get("insight_count", 0)
	if not dose_day is int or dose_day < -1 or not doses is int or doses < 0 or doses > INSIGHT_GAINS.size():
		return false
	if (doses == 0) != (dose_day == -1):
		return false
	insight_day = dose_day
	insight_count = doses
	Snapshot.apply(self, state, SAVE_FIELDS)
	if state.has("injury") and (not injury.restore_state(state.injury) or injured != state.injured):
		return false
	# Older damage calculations could leave a negative float rounding residue.
	hp = maxf(hp, 0.0)
	qi = maxf(qi, 0.0)
	breakthrough_finish_at = finish_at
	lotus_insights = discoveries
	natural_attempt = natural and breaking_through()
	attempt_chance = odds if breaking_through() else 0.0
	if breaking_through() and attempt_chance == 0.0:
		attempt_chance = natural_chance() if natural_attempt else chance()
	return true

func realm() -> int:
	return realm_of(rank)

static func realm_of(cultivation_rank: int) -> int:
	if cultivation_rank <= 0:
		return -1
	@warning_ignore("integer_division")
	return (cultivation_rank - 1) / LEVELS_PER_REALM

func level() -> int:
	return level_of(rank)

static func level_of(cultivation_rank: int) -> int:
	return (cultivation_rank - 1) % LEVELS_PER_REALM + 1

func title() -> String:
	return rank_title(rank)

static func rank_title(cultivation_rank: int) -> String:
	return "%s · уровень %d" % [STAGES[realm_of(cultivation_rank)], level_of(cultivation_rank)]

func technique_name() -> String:
	return MANUALS[active_manual].name if active_manual >= 0 else ""

func max_qi() -> float:
	var stage := realm()
	var capacity: float = QI_BASE[stage] + QI_PER_LEVEL[stage] * (level() - 1)
	return capacity * injury.capacity_multiplier()

func max_hp() -> float:
	var stage := realm()
	return 80.0 + 8.0 * rank + 20.0 * talent + 80.0 * stage * stage

func take_qi_damage(damage: float, minimum_hp := 0.0) -> Vector2:
	var previous_qi := qi
	var previous_hp := hp
	var health_damage := maxf(0.0, damage - qi)
	qi = maxf(0.0, qi - damage)
	hp = maxf(minf(hp, minimum_hp), hp - health_damage)
	return Vector2(previous_qi - qi, previous_hp - hp)

static func split_damage(qi_pool: float, health: float, damage: float, minimum_hp := 0.0) -> Vector2:
	var lost_qi := minf(qi_pool, damage)
	var lost_hp := minf(maxf(0.0, health - minimum_hp), damage - lost_qi)
	return Vector2(lost_qi, lost_hp)

func attack() -> float:
	var stage := realm()
	return ATTACK_BASE[stage] + ATTACK_PER_LEVEL[stage] * (level() - 1) + alchemy_bonus("attack")

func absorption() -> float:
	var stage := realm()
	return ABSORPTION_BASE[stage] + ABSORPTION_PER_LEVEL[stage] * (level() - 1) + ice_absorption_bonus() + alchemy_bonus("absorption")

func alchemy_bonus(stat: String) -> int:
	var bonus := 0
	for i in ALCHEMY_BOOKS:
		bonus += manual_levels[i] * int(MANUALS[i][stat])
	return bonus

func combat_manual() -> int:
	if active_manual not in ALCHEMY_BOOKS:
		return active_manual
	var best := -1
	for i in MANUALS.size():
		if manual_levels[i] > 0 and not MANUALS[i].abilities.is_empty() and (best < 0 or manual_levels[i] > manual_levels[best]):
			best = i
	return best

func alchemy_level() -> int:
	return maxi(manual_levels[ALCHEMY], manual_levels[SOUL_ALCHEMY])

func ice_absorption_bonus() -> int:
	var ice := manual_levels[1]
	var units := mini(ice, 10) + 2 * maxi(ice - 10, 0)
	return 4 * units

func knowledge_bonus_percent() -> float:
	return total_manual_levels() + 0.2 * manual_levels[SOUL_ALCHEMY]

func movement_bonus_percent(manual_index := -1) -> float:
	var levels := total_manual_levels() if manual_index == -1 else manual_levels[manual_index]
	var extra := 0.1 * manual_levels[SOUL_ALCHEMY] if manual_index in [-1, SOUL_ALCHEMY] else 0.0
	return levels * MOVEMENT_BONUS_PERCENT_PER_MANUAL_LEVEL + extra

func movement_speed_multiplier() -> float:
	return 1.0 + movement_bonus_percent() * 0.01

func total_manual_levels() -> int:
	var levels := 0
	for mastery in manual_levels:
		levels += mastery
	return levels

func knowledge_target(manual_index := -1) -> float:
	var index := active_manual if manual_index == -1 else manual_index
	return 0.0 if index < 0 else 24.0 + 6.0 * manual_levels[index]

func ability_unlocked(manual_index: int, kind: int) -> bool:
	return ability_id(manual_index, kind) >= 0 and manual_levels[manual_index] >= ABILITY_UNLOCK_LEVELS[kind]

static func ability_id(manual_index: int, kind: int) -> int:
	return ABILITY_LAYOUT.find(Vector2i(manual_index, kind))

static func ability_manual(id: int) -> int:
	return ABILITY_LAYOUT[id].x

static func ability_kind(id: int) -> int:
	return ABILITY_LAYOUT[id].y

static func ability_definition(id: int) -> Dictionary:
	return MANUALS[ability_manual(id)].abilities[ability_kind(id)]

static func is_active_ability(id: int) -> bool:
	return id >= 0 and id < ABILITY_LAYOUT.size() and ability_kind(id) != AbilityType.ESCAPE

static func aims_away_from_cursor(id: int) -> bool:
	return id == ICE_MOVEMENT

func knows_ability(id: int) -> bool:
	return id >= 0 and id < ABILITY_LAYOUT.size() and ability_unlocked(ability_manual(id), ability_kind(id))

func ability_mastery(id: int) -> int:
	return ability_levels[id] if is_active_ability(id) and knows_ability(id) else 0

func escape_id() -> int:
	# Only one escape responds to a hit. Prefer the selected school.
	var preferred := ability_id(active_manual, AbilityType.ESCAPE)
	if knows_ability(preferred):
		return preferred
	for manual in MANUALS.size():
		var id := ability_id(manual, AbilityType.ESCAPE)
		if knows_ability(id):
			return id
	return -1

func ability_progress(id: int) -> float:
	return ability_experience[id] if is_active_ability(id) and knows_ability(id) else 0.0

func ability_mastery_target(id: int) -> float:
	return 12.0 + 4.0 * (ability_mastery(id) - 1)

func ability_cost(id: int) -> float:
	return ability_definition(id).cost * (1.0 - 0.004 * (ability_mastery(id) - 1))

func ability_power(id: int) -> float:
	return ability_definition(id).power + 4.0 * (ability_mastery(id) - 1)

func ability_prepare_time(id: int) -> float:
	return maxf(0.15, ability_definition(id).prepare - 0.004 * (ability_mastery(id) - 1))

func ability_range(id: int) -> float:
	var base_range: float = ability_definition(id).range
	match ability_kind(id):
		AbilityType.MOVEMENT:
			return base_range + 0.15 * maxi(ability_mastery(id) - 1, 0)
		AbilityType.ESCAPE, AbilityType.AREA:
			return base_range
	return base_range + 0.06 * (ability_mastery(id) - 1)

func ability_cooldown(id: int) -> float:
	var cooldown: float = ability_definition(id).get("cooldown", 0.0)
	if ability_kind(id) == AbilityType.MOVEMENT:
		return maxf(1.0, cooldown - 0.035 * maxi(ability_mastery(id) - 1, 0))
	return cooldown

func ability_duration(id: int) -> float:
	if id == ICE_GUARD:
		return 1.5 + 0.005 * (ability_mastery(id) - 1)
	return ability_definition(id).get("duration", 4.0) + 0.05 * (ability_mastery(id) - 1)

func train_ability(id: int, points: float) -> void:
	if not is_active_ability(id) or not knows_ability(id) or points <= 0.0 or ability_levels[id] >= MAX_ABILITY_MASTERY:
		return
	ability_experience[id] += points
	while ability_levels[id] < MAX_ABILITY_MASTERY:
		var target := ability_mastery_target(id)
		if ability_experience[id] + 0.000000001 < target:
			return
		ability_experience[id] = maxf(0.0, ability_experience[id] - target)
		ability_levels[id] += 1
	ability_experience[id] = 0.0

func practice_ability(id: int, days: float, density: float, terrain_bonus := 0.0, artifact_bonus := 0.0) -> void:
	if not is_active_ability(id) or not knows_ability(id) or days <= 0.0 or density <= 0.0 or hp <= 0.0:
		return
	recover_qi(days, density, terrain_bonus, artifact_bonus)
	if not injured:
		var manual := ability_manual(id)
		var rate := practice_rate(density, terrain_bonus, artifact_bonus, manual, true)
		train_ability(id, days * rate * (1.0 + 0.05 * manual_levels[manual]))

func learn_manual(index: int) -> bool:
	if index < 0 or index >= MANUALS.size() or manual_levels[index] > 0:
		return false
	manual_levels[index] = 1
	if active_manual < 0:
		active_manual = index
	return true

func select_manual(index: int) -> void:
	if index >= 0 and index < MANUALS.size() and manual_levels[index] > 0:
		active_manual = index

const DAILY_INTAKE := 0.8

func natural_qi_rate(density: float, terrain_bonus := 0.0, artifact_bonus := 0.0) -> float:
	return DAILY_INTAKE * max_qi() * maxf(0.0, density) * maxf(0.0, 1.0 + terrain_bonus + artifact_bonus)

func purified_qi_rate(density: float, terrain_bonus := 0.0, artifact_bonus := 0.0) -> float:
	if active_manual < 0:
		return 0.0
	return natural_qi_rate(density, terrain_bonus, artifact_bonus) * MANUALS[active_manual].purification

func practice_rate(density: float, terrain_bonus: float, artifact_bonus: float, manual: int, skill: bool) -> float:
	var base := 24.0 * BASE_CULTIVATION_SPEED * talent
	# Manual practice uses all qi processed, even when the reserve is full.
	# Skill study keeps its own aptitude and is independent of the selected school.
	var flow := natural_qi_rate(density, terrain_bonus, artifact_bonus) / (DAILY_INTAKE * max_qi())
	if not skill:
		flow *= MANUALS[manual].purification / MANUALS[0].purification
	var affinity := 1.0 + traits.practice_bonus(manual, skill) * 0.01
	return base * flow * (1.0 + knowledge_bonus_percent() * 0.01) * affinity

func practice_modifiers(ability: int, terrain_bonus: float) -> String:
	var manual := ability_manual(ability) if ability >= 0 else active_manual
	var effect := traits.practice_text(manual, ability >= 0)
	return effect + " · Место %+.0f%%" % (terrain_bonus * 100.0)

func at_realm_boundary() -> bool:
	return level() == LEVELS_PER_REALM and realm() + 1 < STAGES.size()

# At the boundary the active technique must cover the first rank beyond it.
func required_manual_rank() -> int:
	return rank + 1 if at_realm_boundary() else rank

func needs_higher_manual() -> bool:
	return active_manual >= 0 and MANUALS[active_manual].ceiling < required_manual_rank()

func manual_requirement() -> String:
	var target := required_manual_rank()
	var stage: String = STAGES[realm_of(target)]
	return "Нужна техника стадии «%s» или выше. Освой её до уровня %d." % [stage, rank]

func awaiting_breakthrough() -> bool:
	return at_realm_boundary() and active_manual >= 0 and not needs_higher_manual() and manual_levels[active_manual] >= rank

func catching_up(manual: int) -> bool:
	return manual >= 0 and manual_levels[manual] > 0 and manual_levels[manual] < rank \
		and manual_levels[manual] < MANUALS[manual].ceiling

func manual_knowledge_rate(density: float, terrain_bonus := 0.0, artifact_bonus := 0.0) -> float:
	if density <= 0.0 or not can_gain_knowledge():
		return 0.0
	var rate := practice_rate(density, terrain_bonus, artifact_bonus, active_manual, false)
	return rate * (1.5 if catching_up(active_manual) else 1.0)

func can_gain_knowledge() -> bool:
	if active_manual < 0 or injured or hp <= 0.0:
		return false
	if awaiting_breakthrough():
		return realm() < PILLS.size() and breakthrough < BREAKTHROUGH_TARGET
	return manual_levels[active_manual] < MANUALS[active_manual].ceiling

func insight_value(day: int) -> int:
	var taken := insight_count if day == insight_day else 0
	return INSIGHT_GAINS[taken] if taken < INSIGHT_GAINS.size() else 0

func can_take_insight(day: int) -> bool:
	return insight_value(day) > 0 and can_gain_knowledge() and not breaking_through()

func take_insight(day: int) -> float:
	if not can_take_insight(day):
		return 0.0
	var gained := gain_knowledge(insight_value(day))
	if gained > 0.0:
		insight_count = insight_count + 1 if day == insight_day else 1
		insight_day = day
	return gained

func lotus_insight(id: int) -> float:
	if id < 0 or id >= Mountains.CENTERS.size() or (lotus_insights & (1 << id)) != 0 or breaking_through():
		return 0.0
	var gained := gain_knowledge(30.0)
	if gained > 0.0:
		lotus_insights |= 1 << id
	return gained

func gain_knowledge(amount: float) -> float:
	var remaining := amount
	while remaining > 0.000000001 and can_gain_knowledge():
		if awaiting_breakthrough():
			var gained := minf(remaining, BREAKTHROUGH_TARGET - breakthrough)
			breakthrough += gained
			remaining -= gained
			break
		var needed := knowledge_target() - manual_progress[active_manual]
		var gained := minf(remaining, maxf(0.0, needed))
		manual_progress[active_manual] += gained
		remaining -= gained
		if gained >= needed:
			advance_manual_level(active_manual)
	return amount - remaining

func practice(days: float, density: float, terrain_bonus := 0.0, artifact_bonus := 0.0) -> void:
	if active_manual < 0 or days <= 0.0 or density <= 0.0:
		return
	var manual := active_manual
	while days > 0.000000001:
		var rate := manual_knowledge_rate(density, terrain_bonus, artifact_bonus)
		if rate <= 0.0:
			if hp > 0.0:
				recover_qi(days, density, terrain_bonus, artifact_bonus)
			return
		if awaiting_breakthrough():
			breakthrough = minf(BREAKTHROUGH_TARGET, breakthrough + rate * days)
			recover_qi(days, density, terrain_bonus, artifact_bonus)
			return
		var needed := knowledge_target() - manual_progress[manual]
		var used := minf(days, needed / rate)
		recover_qi(used, density, terrain_bonus, artifact_bonus)
		days -= used
		if rate * used + 0.000000001 < needed:
			manual_progress[manual] += rate * used
			return
		advance_manual_level(manual)

func advance_manual_level(manual: int) -> void:
	manual_progress[manual] = 0.0
	manual_levels[manual] += 1
	if manual_levels[manual] > rank:
		var health_ratio := hp / max_hp()
		rank += 1
		hp = max_hp() * health_ratio

func recover_qi(days: float, density: float, terrain_bonus := 0.0, artifact_bonus := 0.0) -> void:
	qi = minf(max_qi(), qi + purified_qi_rate(density, terrain_bonus, artifact_bonus) * days)

func ready_for_pill() -> bool:
	return awaiting_breakthrough() and hp > 0.0 and not injured and realm() < PILLS.size() and breakthrough >= BREAKTHROUGH_TARGET

func can_break_through(use_pill := true) -> bool:
	if breaking_through() or not ready_for_pill():
		return false
	return not use_pill or pills[realm()] > 0

func breaking_through() -> bool:
	return breakthrough_finish_at >= 0.0

func breakthrough_charge(now: float) -> float:
	return clampf(1.0 - (breakthrough_finish_at - now) / BREAKTHROUGH_GATHER_TIME, 0.0, 1.0)

func begin_breakthrough(now: float, use_pill := true, at_lotus := false) -> bool:
	if not can_break_through(use_pill):
		return false
	natural_attempt = not use_pill
	attempt_chance = chance(at_lotus) if use_pill else natural_chance(at_lotus)
	breakthrough_finish_at = now + BREAKTHROUGH_GATHER_TIME
	return true

func cancel_breakthrough() -> void:
	breakthrough_finish_at = -1.0
	natural_attempt = false
	attempt_chance = 0.0

func finish_breakthrough(now: float, rng: RandomNumberGenerator) -> Transition:
	if not breaking_through() or now < breakthrough_finish_at:
		return Transition.UNAVAILABLE
	var use_pill := not natural_attempt
	var odds := attempt_chance
	cancel_breakthrough()
	return resolve_breakthrough(rng.randf(), rng.randf(), use_pill, odds)

func chance(at_lotus := false) -> float:
	return minf(1.0, 0.5 + 0.1 * failed_attempts + (0.1 if at_lotus else 0.0))

func natural_chance(at_lotus := false) -> float:
	return (10.0 + 0.5 * traits.root_bonus(active_manual) + (10.0 if at_lotus else 0.0)) / 100.0

func attempt_breakthrough(roll: float, injury_roll: float, use_pill := true) -> Transition:
	return resolve_breakthrough(roll, injury_roll, use_pill, chance() if use_pill else natural_chance())

func resolve_breakthrough(roll: float, injury_roll: float, use_pill: bool, success_chance: float) -> Transition:
	if not can_break_through(use_pill):
		return Transition.UNAVAILABLE
	if use_pill:
		pills[realm()] -= 1
	breakthrough = 0.0
	manual_progress[active_manual] = 0.0
	if success_chance < 1.0 and roll >= success_chance:
		if use_pill:
			failed_attempts += 1
		if realm() == 1 and injury_roll < 0.35:
			injury.suffer(Injury.Severity.HEAVY if injury_roll < 0.15 else Injury.Severity.LIGHT)
			qi = minf(qi, max_qi())
		return Transition.FAILED
	rank += 1
	failed_attempts = 0
	hp = max_hp()
	return Transition.SUCCEEDED
