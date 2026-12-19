extends RefCounted

signal projectile_launched(shot: Projectile)
signal projectile_ended(shot: Projectile)
signal skill_impact(ability: int, point: Vector2)
signal guard_applied(ability: int, duration: float)
signal teleported(from: Vector2, to: Vector2, ability: int)

const Cultivation = preload("res://cultivation_state.gd")
const Snapshot = preload("res://snapshot_fields.gd")
const SAVE_FIELDS := [
	"slotted", "casting", "cast_remaining", "cast_direction", "guard_bonus", "guard_remaining",
	"guard_ability", "target_hp", "target_reset", "response_remaining", "hit_hero", "beam_remaining",
	"beam_from", "beam_to", "beam_ability", "wave_burst_remaining", "wave_burst_point", "wave_burst_ability",
	"ice_impact_remaining", "ice_target", "basic_cooldown", "basic_impact_remaining", "basic_impact_point",
	"ability_cooldowns", "teleport_destination", "teleport_from", "teleport_to", "teleport_remaining", "teleport_ability",
]
const SHOT_FIELDS := ["kind", "origin", "direction", "speed", "duration", "remaining", "time_to_hit", "damage"]
const TARGET_POINT := Vector2(24676.0, 85659.0)
const TARGET_HP := 360.0
const TARGET_ABSORPTION := 30.0
const RETURN_PRESSURE := 115.0
const RETURN_RANGE := 14.0
const USE_EXPERIENCE := 6.0
const BEAM_DURATION := 0.35
const QI_WAVE := 0
const ICE_NEEDLE := Cultivation.ICE_NEEDLE
const ICE_IMPACT_DURATION := 0.28
const BASIC_ATTACK_RANGE := 10.0
const BASIC_ATTACK_SPEED := 19.0
const BASIC_ATTACK_INTERVAL := 1.0
const BASIC_HIT_RADIUS := 0.76
const BASIC_IMPACT_DURATION := 0.19
const WAVE_SPEED := 15.0
const PROJECTILE_OFFSET := Vector2(0.0, -0.9)
const TARGET_OFFSET := Vector2(0.0, -1.1)
const WAVE_HIT_RADIUS := 0.86
const WAVE_BURST_DURATION := 0.24
const TELEPORT_DURATION := 0.42
const ESCAPE_HEALTH_THRESHOLD := 0.25

enum ProjectileKind { WAVE, BASIC_ATTACK, WATER_WAVE }

class Projectile:
	var kind: ProjectileKind
	var origin: Vector2
	var direction: Vector2
	var speed: float
	var duration: float
	var remaining: float
	var time_to_hit := INF
	var damage: float

	func position() -> Vector2:
		return origin + direction * speed * (duration - remaining)

var slotted := PackedInt32Array([0, -1, -1, -1, -1, -1])
var casting := -1
var cast_remaining := 0.0
var cast_direction := Vector2.ZERO
var guard_bonus := 0.0
var guard_remaining := 0.0
var guard_ability := -1
var counter_remaining := 0.0
var empowered_cast := false
var target_hp := TARGET_HP
var target_reset := 0.0
var response_remaining := 0.0
var hit_hero := false
var beam_remaining := 0.0
var beam_from := Vector2.ZERO
var beam_to := Vector2.ZERO
var beam_ability := -1
var projectiles: Array[Projectile] = []
var wave_burst_remaining := 0.0
var wave_burst_point := Vector2.ZERO
var wave_burst_ability := QI_WAVE
var ice_impact_remaining := 0.0
var ice_target := TARGET_POINT + TARGET_OFFSET
var basic_cooldown := 0.0
var basic_impact_remaining := 0.0
var basic_impact_point := Vector2.ZERO
var ability_cooldowns := PackedFloat64Array()
var teleport_destination := Vector2.INF
var teleport_from := Vector2.ZERO
var teleport_to := Vector2.ZERO
var teleport_remaining := 0.0
var teleport_ability := -1
var region_targets: Callable
var region_strike: Callable
var region_damage: Callable
var area_damage: Callable
var lake := preload("res://lake_spells.gd").new()

func _init() -> void:
	ability_cooldowns.resize(Cultivation.ABILITY_LAYOUT.size())

func save_state() -> Dictionary:
	var state := Snapshot.capture(self, SAVE_FIELDS)
	state.counter_remaining = counter_remaining
	if lake.active():
		state.lake = lake.save_state()
	state.empowered_cast = empowered_cast
	var shots := []
	for projectile in projectiles:
		shots.append(Snapshot.capture(projectile, SHOT_FIELDS))
	state.projectiles = shots
	return state

func restore_state(state: Variant) -> bool:
	if state is Dictionary and state.get("ability_cooldowns") is PackedFloat64Array and state.ability_cooldowns.size() in [9, 21, 26, 30, 40]:
		state = state.duplicate()
		state.ability_cooldowns = state.ability_cooldowns.duplicate()
		state.ability_cooldowns.resize(Cultivation.ABILITY_LAYOUT.size())
	if not Snapshot.valid(self, state, SAVE_FIELDS) or not state.get("projectiles") is Array:
		return false
	for field in ["casting", "guard_ability", "beam_ability", "wave_burst_ability", "teleport_ability"]:
		if field == "teleport_ability" and state[field] >= 0 and state[field] < Cultivation.ABILITY_LAYOUT.size() and Cultivation.ability_kind(state[field]) == Cultivation.AbilityType.ESCAPE:
			continue
		if state[field] != -1 and not Cultivation.is_active_ability(state[field]):
			return false
	for id in state.slotted:
		if id != -1 and not Cultivation.is_active_ability(id):
			return false
	for time in state.ability_cooldowns:
		if not is_finite(time) or time < 0.0:
			return false
	var counter: Variant = state.get("counter_remaining", 0.0)
	var saved_bonus: Variant = state.get("empowered_cast", false)
	if not counter is float or not is_finite(counter) or counter < 0.0 or counter > Cultivation.COUNTER_SECONDS:
		return false
	if not saved_bonus is bool or (saved_bonus and state.casting not in [QI_WAVE, ICE_NEEDLE]):
		return false
	var restored: Array[Projectile] = []
	for shot in state.projectiles:
		var projectile := Projectile.new()
		if not Snapshot.valid(projectile, shot, SHOT_FIELDS):
			return false
		if shot.kind < 0 or shot.kind >= ProjectileKind.size() or shot.speed <= 0.0 or shot.duration <= 0.0 or shot.remaining <= 0.0 or shot.remaining > shot.duration or shot.time_to_hit < 0.0:
			return false
		Snapshot.apply(projectile, shot, SHOT_FIELDS)
		restored.append(projectile)
	Snapshot.apply(self, state, SAVE_FIELDS)
	if not lake.restore(state.get("lake",{})):
		return false
	counter_remaining = counter
	empowered_cast = saved_bonus
	projectiles = restored
	return true

static func requires_aim(id: int) -> bool:
	return id == QI_WAVE or (Cultivation.is_active_ability(id) and Cultivation.ability_kind(id) == Cultivation.AbilityType.MOVEMENT)

func cooldown_remaining(id: int) -> float:
	return ability_cooldowns[id] if id >= 0 and id < ability_cooldowns.size() else 0.0

func assign_slot(hero: Cultivation, slot: int, id: int) -> void:
	if slot < 0 or slot >= slotted.size() or not hero.knows_ability(id) or not Cultivation.is_active_ability(id):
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

func empowered(id: int) -> bool:
	if casting == id:
		return empowered_cast
	if id == QI_WAVE:
		return guard_ability == Cultivation.QI_GUARD and guard_remaining > 0.0
	return id == ICE_NEEDLE and counter_remaining > 0.0

func cast_cost(hero: Cultivation, id: int) -> float:
	var cost := hero.ability_cost(id)
	if id == QI_WAVE and empowered(id):
		cost *= 1.0 - Cultivation.WAVE_DISCOUNT * 0.01
	return cost

func end_guard() -> void:
	guard_remaining = 0.0
	guard_bonus = 0.0
	guard_ability = -1

# Damage here has already passed through passive absorption. Only a hit
# consumes the curtain. UI previews must never call this method.
func guard_hit(damage: float) -> float:
	if lake.active():
		damage = lake.protect(damage)
	if guard_remaining <= 0.0 or damage <= 0.0:
		return damage
	var remaining := maxf(1.0, damage - guard_bonus)
	if guard_ability >= 0 and Cultivation.ability_manual(guard_ability) == Cultivation.PERUN:
		lake.retaliate = true
	if guard_ability == Cultivation.ICE_GUARD:
		end_guard()
		counter_remaining = Cultivation.COUNTER_SECONDS
	return remaining

func fire_basic_attack(hero: Cultivation, point: Vector2, direction: Vector2, target_available: bool) -> bool:
	if lake.stun > 0 or ability_in_progress() or basic_cooldown > 0.000001 or hero.hp <= 0.0 or not direction.is_finite() or direction.is_zero_approx():
		return false
	var damage := maxf(1.0, hero.attack() + lake.consume_dive() - TARGET_ABSORPTION)
	launch_projectile(point, direction.normalized(), BASIC_ATTACK_RANGE, damage, target_available, ProjectileKind.BASIC_ATTACK)
	basic_cooldown = BASIC_ATTACK_INTERVAL
	return true

func ability_in_progress() -> bool:
	if casting >= 0 or wave_burst_remaining > 0.0 or ice_impact_remaining > 0.0 or teleport_remaining > 0.0:
		return true
	if beam_ability >= 0 and beam_remaining > 0.0:
		return true
	for shot in projectiles:
		if shot.kind != ProjectileKind.BASIC_ATTACK:
			return true
	return false

func cast_requirement(hero: Cultivation, id: int, point: Vector2, target_available: bool) -> String:
	if lake.stun > 0:
		return "Оглушение"
	if not hero.knows_ability(id):
		return "Умение ещё закрыто."
	if not Cultivation.is_active_ability(id):
		return "Пассивное умение срабатывает автоматически."
	if hero.hp <= 0.0:
		return "Культиватор без сил."
	if cooldown_remaining(id) > 0.000001:
		return "Восстановление · %.1f с" % cooldown_remaining(id)
	if hero.qi + 0.000001 < cast_cost(hero, id):
		return "Не хватает ци."
	if id != QI_WAVE and Cultivation.ability_kind(id) == Cultivation.AbilityType.ATTACK:
		if region_targets.is_valid() and not region_targets.call(point, hero.ability_range(id)).is_empty():
			return ""
		if not target_available or point.distance_to(TARGET_POINT) > hero.ability_range(id):
			return "Подойди ближе к противнику или учебной мишени."
		if target_hp <= 0.0:
			return "Мишень восстанавливается."
	return ""

func begin(hero: Cultivation, id: int, point: Vector2, target_available: bool, direction := Vector2.ZERO) -> String:
	if casting >= 0:
		return "Умение уже готовится."
	var reason := cast_requirement(hero, id, point, target_available)
	if reason.is_empty():
		if requires_aim(id) and (not direction.is_finite() or direction.is_zero_approx()):
			return "Укажи направление курсором."
		# Lock the benefit at the start, but pay and consume it only on release.
		empowered_cast = empowered(id)
		casting = id
		cast_direction = direction.normalized() if requires_aim(id) else Vector2.ZERO
		cast_remaining = hero.ability_prepare_time(id)
		if id == ICE_NEEDLE or (Cultivation.ability_manual(id) in Cultivation.BRANCHES + [Cultivation.STAR, Cultivation.CRIMSON, Cultivation.FROST, Cultivation.ECLIPSE] + Cultivation.LAKE_BOOKS and Cultivation.ability_kind(id) == Cultivation.AbilityType.ATTACK):
			var target: Dictionary = region_targets.call(point, hero.ability_range(id)) if region_targets.is_valid() else {}
			ice_target = target.get("point", TARGET_POINT) + TARGET_OFFSET
	return reason

func cancel() -> bool:
	if casting < 0:
		return false
	casting = -1
	cast_remaining = 0.0
	empowered_cast = false
	return true

func advance(delta: float, hero: Cultivation, point: Vector2, target_available: bool, landing := Callable(), target_at := Callable()) -> String:
	var notices: PackedStringArray = []
	hit_hero = false
	teleport_destination = Vector2.INF
	basic_cooldown = maxf(0.0, basic_cooldown - delta)
	while delta > 0.0:
		# Resolve casts and incoming hits in time order even when they share an update.
		var step := delta
		for timer in [guard_remaining, target_reset, response_remaining, cast_remaining]:
			if timer > 0.0:
				step = minf(step, timer)
		for shot in projectiles:
			step = minf(step, minf(shot.remaining, shot.time_to_hit))
		var restore_target := target_reset > 0.0 and target_reset <= step
		var fire_response := response_remaining > 0.0 and response_remaining <= step
		var release_cast := casting >= 0 and cast_remaining <= step
		beam_remaining = maxf(0.0, beam_remaining - step)
		ice_impact_remaining = maxf(0.0, ice_impact_remaining - step)
		wave_burst_remaining = maxf(0.0, wave_burst_remaining - step)
		basic_impact_remaining = maxf(0.0, basic_impact_remaining - step)
		teleport_remaining = maxf(0.0, teleport_remaining - step)
		for id in ability_cooldowns.size():
			ability_cooldowns[id] = maxf(0.0, ability_cooldowns[id] - step)
		if lake.active():
			lake.advance(step,hero,point)
		guard_remaining = maxf(0.0, guard_remaining - step)
		counter_remaining = maxf(0.0, counter_remaining - step)
		target_reset = maxf(0.0, target_reset - step)
		response_remaining = maxf(0.0, response_remaining - step)
		cast_remaining = maxf(0.0, cast_remaining - step)
		delta -= step
		if guard_remaining <= 0.0 and guard_ability >= 0:
			end_guard()
		if restore_target:
			target_hp = TARGET_HP
		advance_projectiles(step, hero, notices)
		if release_cast:
			var id := casting
			var direction := cast_direction
			notices.append(release(hero, point, id, target_available, direction, landing))
			cancel()
			if teleport_destination.is_finite() and teleport_destination != point:
				point = teleport_destination
				if target_at.is_valid():
					target_available = target_at.call(point)
		if fire_response and target_available and point.distance_to(TARGET_POINT) <= RETURN_RANGE and hero.hp > 0.0:
			notices.append(receive_training_hit(hero, point, landing))
			if teleport_destination.is_finite() and teleport_destination != point:
				point = teleport_destination
				if target_at.is_valid():
					target_available = target_at.call(point)
	return " · ".join(notices)

func release(hero: Cultivation, point: Vector2, id: int, target_available: bool, direction: Vector2, landing: Callable) -> String:
	var reason := cast_requirement(hero, id, point, target_available)
	if not reason.is_empty():
		return reason
	var name: String = Cultivation.ability_definition(id).name
	if Cultivation.ability_kind(id) == Cultivation.AbilityType.MOVEMENT:
		if not teleport(hero, id, point, direction, landing):
			return "Для телепорта нет свободного места."
		hero.qi = maxf(0.0, hero.qi - hero.ability_cost(id))
		return train_use(hero, id, name)
	hero.qi = maxf(0.0, hero.qi - cast_cost(hero, id))
	var power := hero.ability_power(id)
	var damage := maxf(1.0, hero.attack() + power - TARGET_ABSORPTION)
	if Cultivation.ability_kind(id) in [Cultivation.AbilityType.AREA, Cultivation.AbilityType.RITUAL]:
		var radius := hero.ability_range(id)
		ability_cooldowns[id] = hero.ability_cooldown(id)
		wave_burst_point = point
		wave_burst_ability = id
		wave_burst_remaining = WAVE_BURST_DURATION
		skill_impact.emit(id, point)
		var school := Cultivation.ability_manual(id)
		if school == Cultivation.OAK or school == Cultivation.VELES:
			lake.start_field(id,point)
			return train_use(hero,id,name)
		var chain := school == Cultivation.PERUN and Cultivation.ability_kind(id) == Cultivation.AbilityType.AREA
		var hits: int = lake.chain(point, radius, damage) if chain else (area_damage.call(point, radius, damage) if area_damage.is_valid() else 0)
		if (not chain or hits < 5) and target_available and target_hp > 0 and point.distance_to(TARGET_POINT) <= radius:
			damage_target(damage)
			hits += 1
		return train_use(hero, id, "%s · целей %d" % [name, hits]) if hits > 0 else "В круге нет целей."
	if Cultivation.ability_kind(id) == Cultivation.AbilityType.ATTACK:
		damage += lake.consume_dive()
	if id == QI_WAVE:
		launch_projectile(point, direction, hero.ability_range(id), damage, target_available, ProjectileKind.WAVE)
		return name
	var target: Dictionary
	if Cultivation.ability_kind(id) == Cultivation.AbilityType.ATTACK and region_targets.is_valid():
		target = region_targets.call(point, hero.ability_range(id))
	if id == Cultivation.WATER_ATTACK:
		var destination: Vector2 = target.get("point", TARGET_POINT)
		var toward := destination + TARGET_OFFSET - point - PROJECTILE_OFFSET
		launch_projectile(point, toward.normalized(), maxf(hero.ability_range(id), toward.length()), damage, target_available, ProjectileKind.WATER_WAVE)
		return name
	if Cultivation.ability_kind(id) == Cultivation.AbilityType.ATTACK:
		if id == ICE_NEEDLE:
			if empowered(id):
				damage += Cultivation.COUNTER_DAMAGE
				counter_remaining = 0.0
				name += " · ответный удар"
			ice_impact_remaining = ICE_IMPACT_DURATION
			ice_target = target.get("point", TARGET_POINT) + TARGET_OFFSET
		else:
			show_beam(point, target.get("point", TARGET_POINT), id)
		if not target.is_empty() and region_damage.is_valid():
			if Cultivation.ability_manual(id) == Cultivation.VELES:
				lake.mark(hero,target)
			var notice: String = region_damage.call(target, damage)
			skill_impact.emit(id, target.point)
			return train_use(hero, id, "%s · %s" % [name, notice])
		return hit_target(hero, id, damage)
	guard_bonus = power
	guard_remaining = hero.ability_duration(id)
	guard_ability = id
	ability_cooldowns[id] = hero.ability_cooldown(id)
	guard_applied.emit(id, guard_remaining)
	return train_use(hero, id, name)

func teleport(hero: Cultivation, id: int, point: Vector2, direction: Vector2, landing: Callable) -> bool:
	if not landing.is_valid() or direction.is_zero_approx():
		return false
	var destination: Vector2 = landing.call(point, direction, hero.ability_range(id))
	if not destination.is_finite():
		return false
	teleport_from = point
	teleport_to = destination
	teleport_destination = destination
	teleport_remaining = TELEPORT_DURATION
	teleport_ability = id
	ability_cooldowns[id] = hero.ability_cooldown(id)
	lake.movement(id,point,destination)
	teleported.emit(point, destination, id)
	return true

func launch_projectile(point: Vector2, direction: Vector2, reach: float, damage: float, target_available: bool, kind: ProjectileKind) -> void:
	var shot := Projectile.new()
	shot.kind = kind
	shot.origin = point + PROJECTILE_OFFSET
	shot.direction = direction
	shot.speed = BASIC_ATTACK_SPEED if kind == ProjectileKind.BASIC_ATTACK else WAVE_SPEED
	shot.duration = reach / shot.speed
	shot.remaining = shot.duration
	shot.damage = damage
	if target_available:
		var target := TARGET_POINT + TARGET_OFFSET
		var radius := BASIC_HIT_RADIUS if kind == ProjectileKind.BASIC_ATTACK else WAVE_HIT_RADIUS
		var hit := Geometry2D.segment_intersects_circle(shot.origin, shot.origin + direction * reach, target, radius)
		if shot.origin.distance_squared_to(target) <= radius * radius:
			shot.time_to_hit = 0.0
		elif hit >= 0.0:
			shot.time_to_hit = hit * shot.duration
	projectiles.append(shot)
	projectile_launched.emit(shot)

func advance_projectiles(step: float, hero: Cultivation, notices: PackedStringArray) -> void:
	for index in range(projectiles.size() - 1, -1, -1):
		var shot := projectiles[index]
		var from := shot.position()
		shot.remaining = maxf(0.0, shot.remaining - step)
		shot.time_to_hit -= step
		var impact: Dictionary
		if region_strike.is_valid():
			var width := BASIC_HIT_RADIUS if shot.kind == ProjectileKind.BASIC_ATTACK else WAVE_HIT_RADIUS
			impact = region_strike.call(from - PROJECTILE_OFFSET, shot.position() - PROJECTILE_OFFSET, width, shot.damage)
		if not impact.is_empty():
			var destination: Vector2 = impact.point + PROJECTILE_OFFSET
			if shot.kind == ProjectileKind.BASIC_ATTACK:
				basic_impact_point = destination
				basic_impact_remaining = BASIC_IMPACT_DURATION
				notices.append("Базовая атака · %s" % impact.notice)
			else:
				wave_burst_point = destination
				wave_burst_remaining = WAVE_BURST_DURATION
				wave_burst_ability = Cultivation.WATER_ATTACK if shot.kind == ProjectileKind.WATER_WAVE else QI_WAVE
				notices.append(train_use(hero, wave_burst_ability, impact.notice))
			skill_impact.emit(-1 if shot.kind == ProjectileKind.BASIC_ATTACK else wave_burst_ability, impact.point)
			projectile_ended.emit(shot)
			projectiles.remove_at(index)
			continue
		if shot.time_to_hit <= 0.0:
			if target_hp > 0.0:
				if shot.kind == ProjectileKind.BASIC_ATTACK:
					basic_impact_point = shot.position()
					basic_impact_remaining = BASIC_IMPACT_DURATION
					notices.append("Базовая атака · %.0f урона мишени" % damage_target(shot.damage))
				else:
					wave_burst_point = shot.position()
					wave_burst_remaining = WAVE_BURST_DURATION
					wave_burst_ability = Cultivation.WATER_ATTACK if shot.kind == ProjectileKind.WATER_WAVE else QI_WAVE
					notices.append(hit_target(hero, wave_burst_ability, shot.damage))
				projectile_ended.emit(shot)
				projectiles.remove_at(index)
				continue
			shot.time_to_hit = INF
		if shot.remaining <= 0.0:
			projectile_ended.emit(shot)
			projectiles.remove_at(index)

func damage_target(damage: float) -> float:
	damage = minf(target_hp, damage)
	target_hp -= damage
	if target_hp == 0.0:
		target_reset = 2.5
	if response_remaining <= 0.0:
		response_remaining = 1.0
	return damage

func hit_target(hero: Cultivation, id: int, damage: float) -> String:
	var name: String = Cultivation.ability_definition(id).name
	return train_use(hero, id, "%s · %.0f урона мишени" % [name, damage_target(damage)])

func train_use(hero: Cultivation, id: int, notice: String) -> String:
	var previous := hero.ability_mastery(id)
	hero.train_ability(id, USE_EXPERIENCE)
	if hero.ability_mastery(id) > previous:
		notice += " · мастерство %d" % hero.ability_mastery(id)
	return notice

func receive_training_hit(hero: Cultivation, point: Vector2, landing: Callable) -> String:
	# Calibrate the pulse to passive absorption so an unlocked guard always makes a difference.
	var damage := guard_hit(RETURN_PRESSURE)
	# A training counterattack cannot knock the hero out.
	var previous_hp := hero.hp
	var losses := hero.take_qi_damage(damage, 1.0)
	hit_hero = true
	show_beam(TARGET_POINT, point, -1)
	var notice := "Ответ мишени · потеряно %.0f ци и %.0f ХП" % [losses.x, losses.y]
	if try_escape(hero, point, TARGET_POINT, previous_hp, landing):
		notice += " · " + Cultivation.ability_definition(teleport_ability).name
	return notice

func try_escape(hero: Cultivation, point: Vector2, threat: Vector2, previous_hp: float, landing: Callable) -> bool:
	var threshold := hero.max_hp() * ESCAPE_HEALTH_THRESHOLD
	var id := hero.escape_id()
	if not hero.knows_ability(id) or hero.hp <= 0.0 or previous_hp <= threshold or hero.hp > threshold or cooldown_remaining(id) > 0.000001:
		return false
	if Cultivation.ability_manual(id) == Cultivation.OAK:
		lake.bastion = 3000.0
		lake.bastion_time = 8.0
		ability_cooldowns[id] = hero.ability_cooldown(id)
		guard_applied.emit(id,8.0)
		return false
	var away := (point - threat).normalized()
	if away.is_zero_approx():
		away = Vector2.UP
	if not teleport(hero, id, point, away, landing):
		return false
	cancel()
	return true

func show_beam(origin: Vector2, destination: Vector2, id: int) -> void:
	beam_from = origin
	beam_to = destination
	beam_ability = id
	beam_remaining = BEAM_DURATION
