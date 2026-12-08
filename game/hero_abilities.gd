extends RefCounted

const Cultivation = preload("res://cultivation_state.gd")
const TARGET_POINT := Vector2(24676.0, 85659.0)
const TARGET_HP := 360.0
const TARGET_ABSORPTION := 30.0
const RETURN_PRESSURE := 115.0
const RETURN_RANGE := 14.0
const USE_EXPERIENCE := 6.0
const BEAM_DURATION := 0.35

var slotted := PackedInt32Array([0, -1, -1, -1, -1, -1])
var casting := -1
var cast_remaining := 0.0
var guard_bonus := 0.0
var guard_remaining := 0.0
var guard_ability := -1
var target_hp := TARGET_HP
var target_reset := 0.0
var response_remaining := 0.0
var hit_hero := false
var beam_remaining := 0.0
var beam_from := Vector2.ZERO
var beam_to := Vector2.ZERO
var beam_ability := -1

func assign_slot(hero: Cultivation, slot: int, id: int) -> void:
	if slot < 0 or slot >= slotted.size() or not hero.knows_ability(id):
		return
	var previous := slotted.find(id)
	if previous >= 0:
		slotted[previous] = slotted[slot]
	slotted[slot] = id

func clear_slot(slot: int) -> void:
	if slot >= 0 and slot < slotted.size():
		slotted[slot] = -1

func effective_absorption(hero: Cultivation) -> float:
	return hero.absorption() + guard_bonus

func cast_requirement(hero: Cultivation, id: int, point: Vector2, target_available: bool) -> String:
	if not hero.knows_ability(id):
		return "Умение ещё закрыто."
	if hero.hp <= 0.0:
		return "Культиватор без сил."
	if hero.qi + 0.000001 < hero.ability_cost(id):
		return "Не хватает ци."
	if Cultivation.ability_kind(id) == Cultivation.AbilityType.ATTACK:
		if not target_available or point.distance_to(TARGET_POINT) > hero.ability_range(id):
			return "Подойди к учебной мишени у берега."
		if target_hp <= 0.0:
			return "Мишень восстанавливается."
	return ""

func begin(hero: Cultivation, id: int, point: Vector2, target_available: bool) -> String:
	if casting >= 0:
		return "Умение уже готовится."
	var reason := cast_requirement(hero, id, point, target_available)
	if reason.is_empty():
		casting = id
		cast_remaining = hero.ability_prepare_time(id)
	return reason

func cancel() -> bool:
	if casting < 0:
		return false
	casting = -1
	cast_remaining = 0.0
	return true

func advance(delta: float, hero: Cultivation, point: Vector2, target_available: bool) -> String:
	var notices: PackedStringArray = []
	hit_hero = false
	while delta > 0.0:
		# Resolve casts and incoming hits in time order even when they share an update.
		var step := delta
		for timer in [guard_remaining, target_reset, response_remaining, cast_remaining]:
			if timer > 0.0:
				step = minf(step, timer)
		var restore_target := target_reset > 0.0 and target_reset <= step
		var fire_response := response_remaining > 0.0 and response_remaining <= step
		var release_cast := casting >= 0 and cast_remaining <= step
		beam_remaining = maxf(0.0, beam_remaining - step)
		guard_remaining = maxf(0.0, guard_remaining - step)
		target_reset = maxf(0.0, target_reset - step)
		response_remaining = maxf(0.0, response_remaining - step)
		cast_remaining = maxf(0.0, cast_remaining - step)
		delta -= step
		if guard_remaining <= 0.0:
			guard_bonus = 0.0
			guard_ability = -1
		if restore_target:
			target_hp = TARGET_HP
		if release_cast:
			var id := casting
			cancel()
			notices.append(release(hero, point, id, target_available))
		if fire_response and target_available and point.distance_to(TARGET_POINT) <= RETURN_RANGE and hero.hp > 0.0:
			notices.append(receive_training_hit(hero, point))
	return " · ".join(notices)

func release(hero: Cultivation, point: Vector2, id: int, target_available: bool) -> String:
	var reason := cast_requirement(hero, id, point, target_available)
	if not reason.is_empty():
		return reason
	hero.qi = maxf(0.0, hero.qi - hero.ability_cost(id))
	var name: String = Cultivation.ability_definition(id).name
	var power := hero.ability_power(id)
	var notice := ""
	if Cultivation.ability_kind(id) == Cultivation.AbilityType.ATTACK:
		var damage := minf(target_hp, maxf(1.0, hero.attack() + power - TARGET_ABSORPTION))
		target_hp -= damage
		show_beam(point, TARGET_POINT, id)
		if target_hp == 0.0:
			target_reset = 2.5
		if response_remaining <= 0.0:
			response_remaining = 1.0
		notice = "%s · %.0f урона мишени" % [name, damage]
	else:
		guard_bonus = power
		guard_remaining = hero.ability_duration(id)
		guard_ability = id
		notice = "%s · +%.0f к поглощению" % [name, guard_bonus]
	var previous := hero.ability_mastery(id)
	hero.train_ability(id, USE_EXPERIENCE)
	if hero.ability_mastery(id) > previous:
		notice += " · мастерство %d" % hero.ability_mastery(id)
	return notice

func receive_training_hit(hero: Cultivation, point: Vector2) -> String:
	# Calibrate the pulse to passive absorption so an unlocked guard always makes a difference.
	var power := hero.absorption() + RETURN_PRESSURE
	var damage := maxf(1.0, power - effective_absorption(hero))
	var lost_qi := minf(hero.qi, damage)
	var lost_hp := minf(maxf(0.0, hero.hp - 1.0), damage - lost_qi)
	hero.qi -= lost_qi
	# A training counterattack cannot knock the hero out.
	hero.hp -= lost_hp
	hit_hero = true
	show_beam(TARGET_POINT, point, -1)
	return "Ответ мишени · потеряно %.0f ци и %.0f ХП" % [lost_qi, lost_hp]

func show_beam(origin: Vector2, destination: Vector2, id: int) -> void:
	beam_from = origin
	beam_to = destination
	beam_ability = id
	beam_remaining = BEAM_DURATION
