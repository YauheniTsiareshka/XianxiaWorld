extends RefCounted

const STAGES := ["Сбор Ци", "Заложение Основ", "Создание Ядра"]
const QI_BASE := [560.0, 20000.0, 60000.0]
const ATTACK_BASE := [100.0, 3000.0, 8900.0]
const ABILITY_TYPES := ["Атака", "Защита"]
const ABILITY_UNLOCK_LEVELS := [1, 5]
const MAX_ABILITY_MASTERY := 100
const ABILITIES_PER_MANUAL := 2
enum AbilityType { ATTACK, DEFENCE }
const MANUALS := [
	{
		"name": "Закалка ци", "absorption": 1.0, "ceiling": 10,
		"abilities": [
			{"name": "Волна ци", "description": "Посылает волну ци в цель.", "cost": 22.0, "power": 20.0, "prepare": 0.65, "range": 8.0},
			{"name": "Покров ци", "description": "На время повышает поглощение урона.", "cost": 17.0, "power": 55.0, "prepare": 0.30},
		],
	},
	{
		"name": "Ледяное основание", "absorption": 1.12, "ceiling": 20,
		"abilities": [
			{"name": "Ледяная игла", "description": "Поражает цель сгустком ледяной ци.", "cost": 30.0, "power": 35.0, "prepare": 0.75, "range": 9.0},
			{"name": "Ледяная завеса", "description": "Возводит перед культиватором защиту из ледяной ци.", "cost": 24.0, "power": 75.0, "prepare": 0.36},
		],
	},
	{
		"name": "Золотое Ядро", "absorption": 1.30, "ceiling": 30,
		"abilities": [
			{"name": "Золотой импульс", "description": "Высвобождает сосредоточенный удар ци по цели.", "cost": 40.0, "power": 55.0, "prepare": 0.85, "range": 10.0},
			{"name": "Печать ядра", "description": "Укрепляет защиту культиватора на короткое время.", "cost": 32.0, "power": 105.0, "prepare": 0.42},
		],
	},
]
const PILLS := ["Пилюля основания", "Пилюля ядра"]
const BREAKTHROUGH_TARGET := 100.0
enum Transition { UNAVAILABLE, FAILED, SUCCEEDED }

var rank: int
var talent: float
var manual_levels := PackedInt32Array([1, 0, 0])
var manual_progress := PackedFloat64Array([0.0, 0.0, 0.0])
var ability_levels := PackedInt32Array()
var ability_experience := PackedFloat64Array()
var active_manual := 0
var breakthrough := 0.0
var failed_attempts := 0
var pills := PackedInt32Array([0, 0])
var injured := false
var qi: float
var hp: float

func _init(initial_rank := 1, initial_talent := 1.0) -> void:
	rank = clampi(initial_rank, 1, 30)
	talent = initial_talent
	active_manual = realm()
	manual_levels[active_manual] = rank
	ability_levels.resize(MANUALS.size() * ABILITIES_PER_MANUAL)
	ability_levels.fill(1)
	ability_experience.resize(ability_levels.size())
	qi = max_qi()
	hp = max_hp()

func realm() -> int:
	@warning_ignore("integer_division")
	return (rank - 1) / 10

func level() -> int:
	return (rank - 1) % 10 + 1

func title() -> String:
	return "%s · уровень %d" % [STAGES[realm()], level()]

func max_qi() -> float:
	var capacity: float = QI_BASE[realm()] + 700.0 * (level() - 1)
	return capacity * 0.45 if injured else capacity

func max_hp() -> float:
	var stage := realm()
	return 80.0 + 8.0 * rank + 20.0 * talent + 80.0 * stage * stage

func attack() -> float:
	return ATTACK_BASE[realm()] + 100.0 * (level() - 1)

func absorption() -> float:
	return 0.65 * attack() + ice_absorption_bonus()

func ice_absorption_bonus() -> int:
	var ice := manual_levels[1]
	var units := mini(ice, 10) + 2 * maxi(ice - 10, 0)
	return 30 * units

func knowledge_bonus_percent() -> int:
	var levels := 0
	for mastery in manual_levels:
		levels += mastery
	return levels

func knowledge_target(manual_index := -1) -> float:
	return 24.0 + 6.0 * manual_levels[active_manual if manual_index == -1 else manual_index]

func ability_unlocked(manual_index: int, ability_index: int) -> bool:
	return manual_levels[manual_index] >= ABILITY_UNLOCK_LEVELS[ability_index]

static func ability_manual(id: int) -> int:
	@warning_ignore("integer_division")
	return id / ABILITIES_PER_MANUAL

static func ability_kind(id: int) -> int:
	return id % ABILITIES_PER_MANUAL

static func ability_definition(id: int) -> Dictionary:
	return MANUALS[ability_manual(id)].abilities[ability_kind(id)]

func knows_ability(id: int) -> bool:
	return id >= 0 and id < ability_levels.size() and ability_unlocked(ability_manual(id), ability_kind(id))

func ability_mastery(id: int) -> int:
	return ability_levels[id] if knows_ability(id) else 0

func ability_progress(id: int) -> float:
	return ability_experience[id] if knows_ability(id) else 0.0

func ability_mastery_target(id: int) -> float:
	return 12.0 + 4.0 * (ability_mastery(id) - 1)

func ability_cost(id: int) -> float:
	return ability_definition(id).cost * (1.0 - 0.004 * (ability_mastery(id) - 1))

func ability_power(id: int) -> float:
	return ability_definition(id).power + 4.0 * (ability_mastery(id) - 1)

func ability_prepare_time(id: int) -> float:
	return maxf(0.15, ability_definition(id).prepare - 0.004 * (ability_mastery(id) - 1))

func ability_range(id: int) -> float:
	return ability_definition(id).range + 0.06 * (ability_mastery(id) - 1)

func ability_duration(id: int) -> float:
	return 4.0 + 0.05 * (ability_mastery(id) - 1)

func train_ability(id: int, points: float) -> void:
	if not knows_ability(id) or points <= 0.0 or ability_levels[id] >= MAX_ABILITY_MASTERY:
		return
	ability_experience[id] += points
	while ability_levels[id] < MAX_ABILITY_MASTERY:
		var target := ability_mastery_target(id)
		if ability_experience[id] + 0.000000001 < target:
			return
		ability_experience[id] = maxf(0.0, ability_experience[id] - target)
		ability_levels[id] += 1
	ability_experience[id] = 0.0

func practice_ability(id: int, days: float, density: float) -> void:
	if not knows_ability(id) or days <= 0.0 or density <= 0.0 or hp <= 0.0:
		return
	recover_qi(days, density)
	if not injured:
		train_ability(id, days * 24.0 * density * talent * (1.0 + 0.05 * manual_levels[ability_manual(id)]))

func learn_manual(index: int) -> bool:
	if index < 0 or index >= MANUALS.size() or manual_levels[index] > 0:
		return false
	manual_levels[index] = 1
	return true

func select_manual(index: int) -> void:
	if index >= 0 and index < MANUALS.size() and manual_levels[index] > 0:
		active_manual = index

func practice(days: float, density: float) -> void:
	if days <= 0.0 or density <= 0.0:
		return
	var manual := active_manual
	while days > 0.000000001:
		var current := manual_levels[manual]
		if injured or hp <= 0.0:
			if hp > 0.0:
				recover_qi(days, density)
			return
		var rate: float = 24.0 * density * talent * MANUALS[manual].absorption * (1.0 + knowledge_bonus_percent() * 0.01)
		@warning_ignore("integer_division")
		if (current - 1) / 10 < realm():
			rate *= 1.5
		if level() == 10 and current >= rank:
			if realm() < PILLS.size():
				breakthrough = minf(BREAKTHROUGH_TARGET, breakthrough + rate * days)
			recover_qi(days, density)
			return
		if current >= MANUALS[manual].ceiling:
			recover_qi(days, density)
			return
		var needed := knowledge_target() - manual_progress[manual]
		var used := minf(days, needed / rate)
		recover_qi(used, density)
		days -= used
		if rate * used + 0.000000001 < needed:
			manual_progress[manual] += rate * used
			return
		manual_progress[manual] = 0.0
		manual_levels[manual] += 1
		if manual_levels[manual] > rank:
			var health_ratio := hp / max_hp()
			rank += 1
			hp = max_hp() * health_ratio

func recover_qi(days: float, density: float) -> void:
	var capacity := max_qi()
	qi = minf(capacity, qi + 0.4 * capacity * density * days)

func ready_for_pill() -> bool:
	return hp > 0.0 and not injured and realm() < PILLS.size() and level() == 10 and breakthrough >= BREAKTHROUGH_TARGET

func can_break_through() -> bool:
	return ready_for_pill() and pills[realm()] > 0

func chance() -> float:
	return minf(1.0, 0.5 + 0.1 * failed_attempts)

func attempt_breakthrough(roll: float, injury_roll: float) -> Transition:
	if not can_break_through():
		return Transition.UNAVAILABLE
	pills[realm()] -= 1
	breakthrough = 0.0
	manual_progress[active_manual] = 0.0
	var success_chance := chance()
	if success_chance < 1.0 and roll >= success_chance:
		failed_attempts += 1
		if realm() == 1 and injury_roll < 0.35:
			injured = true
			qi = minf(qi, max_qi())
		return Transition.FAILED
	rank += 1
	failed_attempts = 0
	hp = max_hp()
	return Transition.SUCCEEDED
