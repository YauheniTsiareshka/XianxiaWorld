extends RefCounted

const Snapshot = preload("res://snapshot_fields.gd")
const SAVE_FIELDS := [
	"rank", "talent", "manual_levels", "manual_progress", "ability_levels",
	"ability_experience", "active_manual", "breakthrough", "failed_attempts", "pills",
	"injured", "qi", "hp",
]

const STAGES := ["Сбор Ци", "Заложение Основ", "Создание Ядра"]
const LEVELS_PER_REALM := 10
const QI_BASE := [560.0, 20000.0, 60000.0]
const ATTACK_BASE := [100.0, 3000.0, 8900.0]
const ABILITY_TYPES := ["Атака", "Защита", "Движение", "Побег"]
const ABILITY_UNLOCK_LEVELS := [1, 5, 13, 25]
const MAX_ABILITY_MASTERY := 100
const BASE_CULTIVATION_SPEED := 0.70
const MOVEMENT_BONUS_PERCENT_PER_MANUAL_LEVEL := 0.5
const SAVED_RESOURCE_EPSILON := 0.0001
# The layout preserves the IDs used by the ability bar.
enum AbilityType { ATTACK, DEFENCE, MOVEMENT, ESCAPE }
const ICE_NEEDLE := 2
const WATER_ATTACK := 4
const WATER_DEFENCE := 5
const ICE_MOVEMENT := 6
const WATER_MOVEMENT := 7
const WATER_ESCAPE := 8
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
]
const MANUALS := [
	{
		"name": "Закалка ци", "absorption": 1.0, "ceiling": 10,
		"abilities": [
			{"name": "Волна ци", "description": "Выпускает полумесяц ци в выбранном направлении.", "cost": 22.0, "power": 20.0, "prepare": 0.65, "range": 8.0},
			{"name": "Покров ци", "description": "На время повышает поглощение урона.", "cost": 17.0, "power": 55.0, "prepare": 0.30},
		],
	},
	{
		"name": "Ледяное основание", "absorption": 1.12, "ceiling": 20,
		"abilities": [
			{"name": "Ледяная игла", "description": "Посылает в цель залп ледяных игл.", "cost": 30.0, "power": 35.0, "prepare": 0.75, "range": 9.0},
			{"name": "Ледяная завеса", "description": "Возводит перед культиватором защиту из ледяной ци.", "cost": 24.0, "power": 75.0, "prepare": 0.36},
			{"name": "Ледяной отскок", "description": "Телепортирует в сторону, противоположную курсору, оставляя ледяные осколки.", "cost": 26.0, "prepare": 0.45, "range": 20.0, "cooldown": 5.0},
		],
	},
	{
		"name": "Тихая вода", "absorption": 1.30, "ceiling": 30,
		"abilities": [
			{"name": "Рябь у берега", "description": "Посылает к цели сосредоточенную волну водной ци.", "cost": 40.0, "power": 55.0, "prepare": 0.85, "range": 10.0},
			{"name": "Зеркальный омут", "description": "Окружает культиватора гладью водной ци, на время поглощающей часть урона.", "cost": 32.0, "power": 105.0, "prepare": 0.42},
			{"name": "Обратное течение", "description": "Поток воды телепортирует культиватора в сторону курсора.", "cost": 28.0, "prepare": 0.45, "range": 20.0, "cooldown": 5.0},
			{"name": "Тихая заводь", "description": "Срабатывает, когда удар опускает здоровье до 25% или ниже. Течение уносит культиватора от противника.", "range": 24.0, "cooldown": 30.0},
		],
	},
]
const PILLS := ["Пилюля основания", "Пилюля ядра"]
const BREAKTHROUGH_TARGET := 100.0
const BREAKTHROUGH_GATHER_TIME := 1.10
enum Transition { UNAVAILABLE, FAILED, SUCCEEDED }

var rank: int
var talent: float
var manual_levels := PackedInt32Array([0, 0, 0])
var manual_progress := PackedFloat64Array([0.0, 0.0, 0.0])
var ability_levels := PackedInt32Array()
var ability_experience := PackedFloat64Array()
var active_manual := -1
var breakthrough := 0.0
var breakthrough_finish_at := -1.0
var failed_attempts := 0
var pills := PackedInt32Array([0, 0])
var injured := false
var qi: float
var hp: float

func _init(initial_rank := 1, initial_talent := 1.0, with_manual := true) -> void:
	rank = clampi(initial_rank, 1, 30)
	talent = initial_talent
	if with_manual:
		active_manual = realm()
		manual_levels[0] = 1
		manual_levels[active_manual] = rank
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
	return state

func restore_state(state: Variant) -> bool:
	if not Snapshot.valid(self, state, SAVE_FIELDS):
		return false
	if state.rank < 1 or state.rank > 30 or state.talent <= 0.0 or state.hp < -SAVED_RESOURCE_EPSILON or state.qi < -SAVED_RESOURCE_EPSILON:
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
	if not finish_at is float or not is_finite(finish_at) or (finish_at < 0.0 and finish_at != -1.0):
		return false
	Snapshot.apply(self, state, SAVE_FIELDS)
	# Older damage calculations could leave a negative float rounding residue.
	hp = maxf(hp, 0.0)
	qi = maxf(qi, 0.0)
	breakthrough_finish_at = finish_at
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
	var capacity: float = QI_BASE[realm()] + 700.0 * (level() - 1)
	return capacity * 0.45 if injured else capacity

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
	return ATTACK_BASE[realm()] + 100.0 * (level() - 1)

func absorption() -> float:
	return 0.65 * attack() + ice_absorption_bonus()

func ice_absorption_bonus() -> int:
	var ice := manual_levels[1]
	var units := mini(ice, 10) + 2 * maxi(ice - 10, 0)
	return 30 * units

func knowledge_bonus_percent() -> int:
	return total_manual_levels()

func movement_bonus_percent(manual_index := -1) -> float:
	var levels := total_manual_levels() if manual_index == -1 else manual_levels[manual_index]
	return levels * MOVEMENT_BONUS_PERCENT_PER_MANUAL_LEVEL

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
		AbilityType.ESCAPE:
			return base_range
	return base_range + 0.06 * (ability_mastery(id) - 1)

func ability_cooldown(id: int) -> float:
	var cooldown: float = ability_definition(id).get("cooldown", 0.0)
	if ability_kind(id) == AbilityType.MOVEMENT:
		return maxf(1.0, cooldown - 0.035 * maxi(ability_mastery(id) - 1, 0))
	return cooldown

func ability_duration(id: int) -> float:
	return 4.0 + 0.05 * (ability_mastery(id) - 1)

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
	recover_qi(days, density)
	if not injured:
		train_ability(id, days * practice_rate(density, terrain_bonus, artifact_bonus) * (1.0 + 0.05 * manual_levels[ability_manual(id)]))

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

func practice_rate(density: float, terrain_bonus: float, artifact_bonus: float) -> float:
	return 24.0 * BASE_CULTIVATION_SPEED * density * talent * maxf(0.0, 1.0 + terrain_bonus + artifact_bonus) * (1.0 + knowledge_bonus_percent() * 0.01)

func awaiting_breakthrough() -> bool:
	return active_manual >= 0 and level() == 10 and manual_levels[active_manual] >= rank

func manual_knowledge_rate(density: float, terrain_bonus := 0.0, artifact_bonus := 0.0) -> float:
	if density <= 0.0 or not can_gain_knowledge():
		return 0.0
	var current := manual_levels[active_manual]
	var rate: float = practice_rate(density, terrain_bonus, artifact_bonus) * MANUALS[active_manual].absorption
	@warning_ignore("integer_division")
	return rate * (1.5 if (current - 1) / 10 < realm() else 1.0)

func can_gain_knowledge() -> bool:
	if active_manual < 0 or injured or hp <= 0.0:
		return false
	if awaiting_breakthrough():
		return realm() < PILLS.size() and breakthrough < BREAKTHROUGH_TARGET
	return manual_levels[active_manual] < MANUALS[active_manual].ceiling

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
				recover_qi(days, density)
			return
		if awaiting_breakthrough():
			breakthrough = minf(BREAKTHROUGH_TARGET, breakthrough + rate * days)
			recover_qi(days, density)
			return
		var needed := knowledge_target() - manual_progress[manual]
		var used := minf(days, needed / rate)
		recover_qi(used, density)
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

func recover_qi(days: float, density: float) -> void:
	var capacity := max_qi()
	qi = minf(capacity, qi + 0.4 * capacity * density * days)

func ready_for_pill() -> bool:
	return active_manual >= 0 and hp > 0.0 and not injured and realm() < PILLS.size() and level() == 10 and breakthrough >= BREAKTHROUGH_TARGET

func can_break_through() -> bool:
	return not breaking_through() and ready_for_pill() and pills[realm()] > 0

func breaking_through() -> bool:
	return breakthrough_finish_at >= 0.0

func breakthrough_charge(now: float) -> float:
	return clampf(1.0 - (breakthrough_finish_at - now) / BREAKTHROUGH_GATHER_TIME, 0.0, 1.0)

func begin_breakthrough(now: float) -> bool:
	if not can_break_through():
		return false
	breakthrough_finish_at = now + BREAKTHROUGH_GATHER_TIME
	return true

func cancel_breakthrough() -> void:
	breakthrough_finish_at = -1.0

func finish_breakthrough(now: float, rng: RandomNumberGenerator) -> Transition:
	if not breaking_through() or now < breakthrough_finish_at:
		return Transition.UNAVAILABLE
	cancel_breakthrough()
	return attempt_breakthrough(rng.randf(), rng.randf())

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
