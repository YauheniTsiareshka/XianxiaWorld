extends RefCounted

signal combat_detected(from: Vector2, to: Vector2)

const Terrain = preload("res://terrain_generator.gd")
const Town = preload("res://region17_town.gd")
const TownResident = preload("res://town_resident.gd")
const BuildingInterior = preload("res://building_interior.gd")
const Cultivation = preload("res://cultivation_state.gd")
const HeroAbilities = preload("res://hero_abilities.gd")
const Market = preload("res://region_market.gd")
const Society = preload("res://region_society.gd")
const Wildlife = preload("res://region_wildlife.gd")
const BeastLoot = preload("res://beast_loot.gd")
const Snapshot = preload("res://snapshot_fields.gd")
const SECONDS_PER_DAY := Society.DAY
const LEGACY_SECONDS_PER_DAY := 60.0
const START_TIME := SECONDS_PER_DAY / 3.0
const FOOT_RADIUS := 0.20
const STARTING_SILVER := Society.ARRIVAL_SILVER
const CITY_CAPACITIES := Society.CAPACITIES
const FOG_CELL_SIZE := 32.0
const REACH := 3.2
const PORTAL_ARRIVAL_OFFSET := Vector2(0, 4.0)
const DUEL_ATTACK_RANGE := 9.5
const DUEL_MIN_SPACING := 4.0
const DUEL_KNOWLEDGE := 10.0
const WORLD_EVENT_LIMIT := 150
const STRIKE_WINDUP := 0.28
const COMBAT_VISUAL_LIFETIME := 0.74
const COMBAT_CUES := [&"windup", &"npc_cast", &"npc_projectile", &"npc_impact", &"npc_guard", &"npc_teleport", &"beast_windup", &"slash", &"pulse",
	&"impact", &"qi_impact", &"hero_impact", &"hero_qi_impact", &"training_hit"]
const SAVE_FIELDS := [
	"elapsed", "hero_point", "hero_meditating", "meditation_ability", "hero_greeted", "hero_notice",
	"silver", "scrolls", "medicines", "herbs", "herb_contract", "qi_pill_chain", "last_qi_pill_at",
	"fog_cells", "last_explored_cell", "duel_city", "next_duel_hit", "recover_hero_at", "guard_counterattacks",
]

var seed := ""
var terrain: Terrain
var town: Town
var region_outline := PackedVector2Array()
var building_interiors: Array[BuildingInterior] = []
var residents: Array[TownResident] = []
var market := Market.new()
var society := Society.new()
var wildlife := Wildlife.new()
var elapsed := START_TIME
var hero := Cultivation.new(1, 1.0, false)
var abilities := HeroAbilities.new()
var hero_point := Vector2(Town.SPAWN)
var hero_meditating := false
var meditation_ability := -1
var hero_greeted := false
var hero_notice := ""
var silver := STARTING_SILVER
var scrolls := PackedInt32Array([1, 0, 0])
var medicines := PackedInt32Array([0, 0, 0, 0])
var herbs := PackedInt32Array([0, 0, 0, 0])
var beast_materials := BeastLoot.empty()
var herb_contract := -1
var herb_contract_kind := Market.Job.COMMON
var qi_pill_chain := 0
var last_qi_pill_at := -INF
var fog_cells := {}
var last_explored_cell := Vector2i(-1, -1)
var duel_opponent: TownResident
var duel_city := -1
var next_duel_hit := 0.0
var recover_hero_at := -1.0
var guard_counterattacks: Array[Dictionary] = []
var world_events: Array[String] = []
var world_events_revision := 0
var pending_strikes: Dictionary[TownResident, Dictionary] = {}
var resident_fights: Dictionary[TownResident, ResidentFight] = {}

class ResidentFight:
	var abilities := HeroAbilities.new()
	var target: Variant
	var hit := Callable()
	var duel := false
	var last_at := 0.0
	var cast_cue := {}
	var projectile_cues := {}
var combat_visuals: Array[Dictionary] = []
var hero_hurt_at := -INF
var hero_hurt_direction := Vector2.ZERO
var hero_strike_at := -INF
var hero_strike_direction := Vector2.ZERO
var rng := RandomNumberGenerator.new()

func load_map(world: Dictionary) -> void:
	terrain = Terrain.new(world)
	town = Town.from_world(world, terrain) as Town
	region_outline.clear()
	building_interiors.clear()
	if town != null:
		for region in world.regions:
			if int(region.id) == Town.REGION:
				region_outline = Terrain.points_in_meters(region.polygon)
				break
		for building in town.buildings:
			building_interiors.append(BuildingInterior.place(building.interior, building.width, building.foot) as BuildingInterior)
	if seed == world.seed:
		return
	seed = world.seed
	rng.seed = int(seed)
	elapsed = START_TIME
	hero = Cultivation.new(1, 1.0, false)
	abilities = HeroAbilities.new()
	market = Market.new()
	society = Society.new()
	wildlife = Wildlife.new()
	hero_point = Vector2(Town.SPAWN)
	hero_meditating = false
	meditation_ability = -1
	hero_greeted = false
	hero_notice = ""
	silver = STARTING_SILVER
	scrolls = PackedInt32Array([1, 0, 0])
	medicines = PackedInt32Array([0, 0, 0, 0])
	herbs = PackedInt32Array([0, 0, 0, 0])
	beast_materials = BeastLoot.empty()
	herb_contract = -1
	herb_contract_kind = Market.Job.COMMON
	qi_pill_chain = 0
	last_qi_pill_at = -INF
	fog_cells.clear()
	last_explored_cell = Vector2i(-1, -1)
	duel_opponent = null
	duel_city = -1
	next_duel_hit = 0.0
	recover_hero_at = -1.0
	guard_counterattacks.clear()
	world_events.clear()
	world_events_revision += 1
	clear_combat_visuals()
	residents = []
	if town != null:
		initialize_region(society, market, wildlife)
		residents = society.living
		bind_combat()
	explore(hero_point)

func initialize_region(population: Society, shops: Market, animals: Wildlife) -> void:
	var raid_targets := PackedVector2Array()
	for gates in town.gates:
		raid_targets.append(gates[0])
	animals.setup(region_outline, is_regional_land, raid_targets, int(seed))
	animals.set_combat(find_wildlife_target, wildlife_target_position, wildlife_hit_target, wildlife_hit_city)
	animals.beast_damage.connect(show_beast_damage)
	animals.beast_defeated.connect(add_beast_remains)
	animals.attack_started.connect(record_beast_windup)
	population.setup(town, shops, animals, is_regional_land, queue_resident_strike, combat_status, int(seed), building_interiors)
	population.npc_attack = queue_npc_attack
	population.npc_guard_bonus = resident_guard_bonus
	population.npc_escape = try_resident_escape
	population.event_recorded.connect(record_world_event)
	population.combat_visual.connect(record_combat_visual)

func bind_combat() -> void:
	abilities.region_targets = region_target
	abilities.region_strike = region_strike
	abilities.region_damage = region_damage

func save_state() -> Dictionary:
	var region := {}
	if town != null:
		region = {"society": society.save_state(), "wildlife": wildlife.save_state(society.all_people)}
	var fields := Snapshot.capture(self, SAVE_FIELDS)
	fields.herb_contract_kind = herb_contract_kind
	return {
		"seed": seed,
		"seconds_per_day": SECONDS_PER_DAY,
		"fields": fields,
		"rng_state": rng.state,
		"hero": hero.save_state(),
		"abilities": abilities.save_state(),
		"market": market.save_state(),
		"beast_materials": beast_materials.duplicate(),
		"world_events": world_events.duplicate(),
		"region": region,
		"black_crane_layout": true,
		"duel_opponent": society.all_people.find(duel_opponent) if duel_opponent != null else -1,
	}

func restore_state(state: Variant) -> bool:
	if not state is Dictionary or state.get("seed") != seed or not state.get("rng_state") is int:
		return false
	var saved_day_length := save_seconds_per_day(state)
	if saved_day_length == 0.0:
		return false
	var fields: Variant = state.get("fields")
	if not Snapshot.valid(self, fields, SAVE_FIELDS) or not valid_snapshot_fields(fields):
		return false
	var saved_job: Variant = fields.get("herb_contract_kind", Market.default_saved_job(fields.herb_contract))
	if not saved_job is int or saved_job < Market.Job.COMMON or saved_job > Market.Job.LEGACY:
		return false
	var saved_materials: Variant = BeastLoot.restore_stack(state.get("beast_materials", BeastLoot.empty()))
	if saved_materials == null:
		return false
	var opponent_index: Variant = state.get("duel_opponent")
	if not opponent_index is int or opponent_index < -1:
		return false
	var restored_hero := Cultivation.new()
	var restored_abilities := HeroAbilities.new()
	var restored_market := Market.new()
	if not restored_hero.restore_state(state.get("hero")) or not restored_abilities.restore_state(state.get("abilities")) or not restored_market.restore_state(state.get("market")):
		return false
	var region: Variant = state.get("region")
	if not region is Dictionary:
		return false
	var restored_society := Society.new()
	var restored_wildlife := Wildlife.new()
	if town != null:
		initialize_region(restored_society, restored_market, restored_wildlife)
		if not restored_society.restore_state(region.get("society")) or not restored_wildlife.restore_state(region.get("wildlife"), restored_society.all_people):
			return false
	elif not region.is_empty():
		return false
	if opponent_index >= restored_society.all_people.size() or (opponent_index == -1) != (fields.duel_city == -1):
		return false
	var saved_events: Variant = state.get("world_events", [])
	if not saved_events is Array or saved_events.size() > WORLD_EVENT_LIMIT:
		return false
	for event in saved_events:
		if not event is String or event.is_empty():
			return false
	Snapshot.apply(self, fields, SAVE_FIELDS)
	herb_contract_kind = saved_job
	beast_materials = saved_materials
	clear_combat_visuals()
	world_events.assign(saved_events)
	world_events_revision += 1
	rng.state = state.rng_state
	hero = restored_hero
	abilities = restored_abilities
	market = restored_market
	society = restored_society
	wildlife = restored_wildlife
	if saved_day_length != SECONDS_PER_DAY:
		rescale_saved_clock(SECONDS_PER_DAY / saved_day_length)
	residents = society.living
	duel_opponent = society.all_people[opponent_index] if opponent_index >= 0 else null
	credit_recorded_duel_wins()
	if town != null:
		if not state.get("black_crane_layout", false):
			migrate_black_crane_layout()
		hero_point = clear_map_obstacle(hero_point)
		for person in residents:
			person.point = clear_map_obstacle(person.point)
			var from := person.point
			for index in range(person.path_index, person.path.size()):
				var waypoint := person.path[index]
				if terrain.river_crossed(from, waypoint):
					society.set_route(person, person.path.slice(person.path_index))
					break
				from = waypoint
		society.index_gate_traffic()
		society.plants = society.plants.filter(func(plant: Dictionary) -> bool: return town.city_at(plant.point) < 0)
		bind_combat()
	return true

static func save_seconds_per_day(state: Dictionary) -> float:
	var value: Variant = state.get("seconds_per_day", LEGACY_SECONDS_PER_DAY)
	if value is float or value is int:
		if value == LEGACY_SECONDS_PER_DAY or value == SECONDS_PER_DAY:
			return float(value)
	return 0.0

func rescale_saved_clock(calendar_scale: float) -> void:
	# Calendar deadlines retain their game dates. Short combat timers retain their real duration.
	var runtime_offset := elapsed * (calendar_scale - 1.0)
	elapsed *= calendar_scale
	last_qi_pill_at *= calendar_scale
	if next_duel_hit > 0.0:
		next_duel_hit += runtime_offset
	if recover_hero_at >= 0.0:
		recover_hero_at += runtime_offset
	if hero.breakthrough_finish_at >= 0.0:
		hero.breakthrough_finish_at += runtime_offset
	society.rescale_saved_clock(calendar_scale, runtime_offset)

func migrate_black_crane_layout() -> void:
	hero_point = outside_relocated_building(hero_point)
	for person in residents:
		var point := outside_relocated_building(person.point)
		if point != person.point:
			person.point = point
			person.room = -1
			person.path.clear()
			person.path_index = 0
	var lord := society.office_holder(1, &"lord")
	if lord != null:
		lord.point = society.office_position(Town.BLACK_LORD_HOUSE)
		lord.room = Town.BLACK_LORD_HOUSE
		lord.home_room = Town.BLACK_LORD_HOUSE

func outside_relocated_building(point: Vector2) -> Vector2:
	var building := town.building_at(point, FOOT_RADIUS)
	if building in [Town.BLACK_LORD_HOUSE, Town.BLACK_BARRACKS]:
		return Vector2(town.buildings[building].foot) + Vector2.DOWN * 1.0
	return point

func credit_recorded_duel_wins() -> void:
	if not hero.can_gain_knowledge():
		return
	var known := 0
	for level in hero.manual_levels:
		known += int(level > 0)
	if known != 1:
		return
	# Old journals carried the result but had no reward or historic difficulty.
	var legacy_win := " · Ты победил в поединке."
	for index in world_events.size():
		if not world_events[index].ends_with(legacy_win):
			continue
		var gained := hero.gain_knowledge(DUEL_KNOWLEDGE)
		if gained > 0.0:
			world_events[index] += " Начислено +%s познания (%s)." % [knowledge_amount_text(gained), Cultivation.MANUALS[hero.active_manual].name]

func clear_map_obstacle(point: Vector2) -> Vector2:
	var in_river := terrain.river_crossed(point, point)
	if not in_river and not town.wall_at(point, FOOT_RADIUS) and not town.statue_base_at(point, FOOT_RADIUS):
		return point
	var sample_tile := func(tile: Vector2i) -> int: return terrain.generate_area(tile, Vector2i.ONE)[0]
	var steps := 24 if in_river else 8
	for step in range(1, steps + 1):
		for angle in 16:
			var nearby := point + Vector2.from_angle(angle * TAU / 16.0) * (step * 0.35)
			if has_solid_ground(nearby, sample_tile):
				return nearby
	return point

func valid_snapshot_fields(fields: Dictionary) -> bool:
	if fields.elapsed < 0.0 or fields.silver < 0 or fields.qi_pill_chain < 0:
		return false
	if fields.herb_contract < -1 or fields.herb_contract >= CITY_CAPACITIES.size():
		return false
	if fields.duel_city < -1 or fields.duel_city >= CITY_CAPACITIES.size():
		return false
	if fields.meditation_ability != -1 and not Cultivation.is_active_ability(fields.meditation_ability):
		return false
	if not Rect2(0, 0, 100000, 100000).has_point(fields.hero_point):
		return false
	for cell in fields.fog_cells:
		if not cell is Vector2i or fields.fog_cells[cell] != true:
			return false
	for inventory in [fields.scrolls, fields.medicines, fields.herbs]:
		for count in inventory:
			if count < 0:
				return false
	for counter in fields.guard_counterattacks:
		if not counter is Dictionary or not counter.get("type") is String or not counter.get("id") is int or not counter.get("damage") is float:
			return false
	return true

func advance(delta: float, talking_to: TownResident = null) -> void:
	elapsed += delta
	var days := delta / SECONDS_PER_DAY
	var day := int(elapsed / SECONDS_PER_DAY)
	var ability_notice := abilities.advance(delta, hero, hero_point, has_training_target(), teleport_landing, has_training_target_at)
	if abilities.teleport_destination.is_finite():
		hero_point = abilities.teleport_destination
	if abilities.hit_hero:
		stop_hero_meditation("")
		show_hero_impact(HeroAbilities.TARGET_POINT)
		record_combat_visual(HeroAbilities.TARGET_POINT, hero_point, &"training_hit", 0.0)
	if not ability_notice.is_empty():
		hero_notice = ability_notice
	if hero.breaking_through():
		finish_hero_breakthrough()
	if hero_meditating:
		var bonus := hero_terrain_bonus()
		if meditation_ability >= 0:
			hero.practice_ability(meditation_ability, days, 1.0, bonus)
		else:
			var previous_rank := hero.rank
			hero.practice(days, 1.0, bonus)
			if hero.rank > previous_rank:
				record_world_event("Ты достиг ступени «%s»." % hero.title())
	if town != null:
		advance_resident_fights()
		society.advance(delta, elapsed, talking_to)
		wildlife.advance(delta, day)
		for counter in guard_counterattacks:
			wildlife.strike_target(counter.type, counter.id, counter.damage, day)
		guard_counterattacks.clear()
		advance_duel()
		resolve_resident_strikes()
	while not combat_visuals.is_empty():
		var first := combat_visuals.front() as Dictionary
		if elapsed - float(first.at) <= maxf(COMBAT_VISUAL_LIFETIME, first.get("duration", 0.0)):
			break
		combat_visuals.pop_front()
	if recover_hero_at >= 0.0 and elapsed >= recover_hero_at:
		recover_hero_at = -1.0
		hero_point = Vector2(Town.SPAWN)
		hero.hp = hero.max_hp()
		hero.qi = hero.max_qi()
		hero_notice = "Ты вернулся к пристани."
	explore(hero_point)

func clock_text() -> String:
	var day := int(elapsed / SECONDS_PER_DAY) + 1
	var minutes := int(fposmod(elapsed, SECONDS_PER_DAY) * 1440.0 / SECONDS_PER_DAY)
	@warning_ignore("integer_division")
	return "День %d · %02d:%02d" % [day, minutes / 60, minutes % 60]

func record_world_event(message: String) -> void:
	if world_events.size() >= WORLD_EVENT_LIMIT:
		world_events.pop_front()
	world_events.append("%s — %s" % [clock_text(), message])
	world_events_revision += 1

func clear_combat_visuals() -> void:
	pending_strikes.clear()
	for actor: TownResident in resident_fights.keys():
		clear_resident_fight(actor, resident_fights[actor])
	combat_visuals.clear()
	hero_hurt_at = -INF
	hero_hurt_direction = Vector2.ZERO
	hero_strike_at = -INF
	hero_strike_direction = Vector2.ZERO

func record_combat_visual(from: Vector2, to: Vector2, kind: StringName, amount: float, duration := 0.0, actor: TownResident = null) -> Dictionary:
	if combat_visuals.size() >= 256:
		combat_visuals.pop_front()
	var cue := {"from": from, "to": to, "kind": kind, "amount": amount, "at": elapsed, "duration": duration}
	if actor != null:
		cue.actor = actor
	combat_visuals.append(cue)
	if kind in COMBAT_CUES:
		combat_detected.emit(from, to)
	return cue

func record_beast_windup(from: Vector2, to: Vector2) -> void:
	record_combat_visual(from, to, &"beast_windup", 0.0)

func queue_resident_strike(attacker: TownResident, damage: float, reach: float, duel := false) -> void:
	if hero.hp <= 0.0 or not attacker.alive or pending_strikes.has(attacker):
		return
	if attacker.cultivation != null:
		var name := attacker.person_name if duel else "Бандит " + attacker.person_name
		var hit := func(amount: float, source: Vector2) -> void:
			receive_region_hit(amount, source, false, duel, name)
		queue_npc_attack(attacker, &"hero", damage, reach, hit, duel)
		return
	var release := elapsed + STRIKE_WINDUP
	attacker.show_strike(hero_point, release)
	attacker.moving = false
	pending_strikes[attacker] = {"at": release, "damage": damage, "reach": reach, "duel": duel}
	record_combat_visual(attacker.point, hero_point, &"windup", 0.0)

func resolve_resident_strikes() -> void:
	for attacker: TownResident in pending_strikes.keys():
		if not pending_strikes.has(attacker):
			continue
		var strike := pending_strikes[attacker]
		if not attacker.alive or hero.hp <= 0.0 or (strike.duel and attacker != duel_opponent):
			pending_strikes.erase(attacker)
			continue
		if elapsed < strike.at:
			continue
		pending_strikes.erase(attacker)
		if attacker.point.distance_to(hero_point) > strike.reach:
			continue
		if not strike.duel and not society.bandit_strike_clear(attacker.point, hero_point):
			continue
		record_combat_visual(attacker.point, hero_point, &"slash", 0.0)
		var attacker_name := attacker.person_name if strike.duel else "Бандит " + attacker.person_name
		receive_region_hit(strike.damage, attacker.point, false, strike.duel, attacker_name)
	advance_resident_fights()

func queue_npc_attack(actor: TownResident, target: Variant, _damage: float, _reach: float, hit: Callable, duel := false) -> bool:
	var cultivation := actor.cultivation
	var point := resident_target_point(target)
	if not actor.alive or cultivation == null or not point.is_finite() or not hit.is_valid():
		return false
	var fight := resident_fight(actor)
	var combat := fight.abilities
	if combat.casting >= 0 or not combat.projectiles.is_empty():
		return false
	var distance := actor.point.distance_to(point)
	var direction := actor.point.direction_to(point)
	if direction.is_zero_approx():
		direction = Vector2.DOWN
	fight.target = target
	fight.hit = hit
	fight.duel = duel
	var ability := resident_combat_choice(actor, combat, distance)
	if ability >= 0 and combat.begin(cultivation, ability, actor.point, false,
			-direction if Cultivation.ability_kind(ability) == Cultivation.AbilityType.MOVEMENT else direction).is_empty():
		actor.show_strike(point, elapsed + combat.cast_remaining)
		actor.moving = false
		fight.cast_cue = record_combat_visual(actor.point, point, &"npc_cast", float(ability), combat.cast_remaining, actor)
		return true
	if distance > HeroAbilities.BASIC_ATTACK_RANGE or not combat.fire_basic_attack(cultivation, actor.point, direction, false):
		return false
	actor.show_strike(point, elapsed)
	return true

func resident_combat_choice(actor: TownResident, combat: HeroAbilities, distance: float) -> int:
	var cultivation := actor.cultivation
	if cultivation.active_manual < 0:
		return -1
	var threatened := elapsed - actor.hurt_at <= 1.8
	if threatened and distance < 6.0 and cultivation.qi < cultivation.max_qi() * 0.35:
		var move := Cultivation.ability_id(cultivation.active_manual, Cultivation.AbilityType.MOVEMENT)
		if combat.cast_requirement(cultivation, move, actor.point, false).is_empty():
			return move
	if threatened and distance <= HeroAbilities.BASIC_ATTACK_RANGE and combat.guard_remaining <= 0.0:
		var guard := Cultivation.ability_id(cultivation.active_manual, Cultivation.AbilityType.DEFENCE)
		if combat.cast_requirement(cultivation, guard, actor.point, false).is_empty():
			return guard
	var attack := Cultivation.ability_id(cultivation.active_manual, Cultivation.AbilityType.ATTACK)
	if cultivation.knows_ability(attack) and distance <= cultivation.ability_range(attack):
		return attack
	return -1

func resident_fight(actor: TownResident) -> ResidentFight:
	if resident_fights.has(actor):
		return resident_fights[actor]
	var fight := ResidentFight.new()
	fight.last_at = elapsed
	var combat := fight.abilities
	combat.region_targets = resident_ability_target.bind(actor)
	combat.region_damage = resident_ability_damage.bind(actor)
	combat.region_strike = resident_projectile_hit.bind(actor)
	combat.projectile_launched.connect(show_resident_projectile.bind(actor))
	combat.projectile_ended.connect(hide_resident_projectile.bind(actor))
	combat.skill_impact.connect(show_resident_skill_impact)
	combat.guard_applied.connect(show_resident_guard.bind(actor))
	combat.teleported.connect(show_resident_teleport)
	resident_fights[actor] = fight
	return fight

func resident_target_point(target: Variant) -> Vector2:
	if target is Wildlife.Beast:
		return target.point if wildlife.visible_beast(target.id) == target else Vector2.INF
	if target is Dictionary:
		return wildlife.den_point(target.id)
	return wildlife_target_position(target)

func resident_ability_target(point: Vector2, reach: float, actor: TownResident) -> Dictionary:
	var target := resident_target_point(resident_fights[actor].target)
	return {"point": target} if target.is_finite() and point.distance_to(target) <= reach else {}

func resident_ability_damage(_target: Dictionary, damage: float, actor: TownResident) -> String:
	hit_resident_target(actor, resident_fights[actor], damage)
	return "Попадание"

func resident_projectile_hit(from: Vector2, to: Vector2, radius: float, damage: float, actor: TownResident) -> Dictionary:
	var fight := resident_fights[actor]
	var point := resident_target_point(fight.target)
	if not point.is_finite():
		return {}
	var contact := Geometry2D.get_closest_point_to_segment(point, from, to)
	var hit_radius := radius
	if fight.target is Wildlife.Beast:
		hit_radius += fight.target.hit_radius()
	elif fight.target is Dictionary:
		hit_radius += Wildlife.DEN_HIT_RADIUS
	if contact.distance_squared_to(point) > hit_radius * hit_radius:
		return {}
	hit_resident_target(actor, fight, damage)
	return {"point": contact, "notice": "Попадание"}

func hit_resident_target(actor: TownResident, fight: ResidentFight, damage: float) -> void:
	var target: Variant = fight.target
	fight.hit.call(damage, actor.point)
	if target is TownResident and not target.alive:
		grant_victory_knowledge(actor.cultivation, target.cultivation.rank if target.cultivation != null else 0, DUEL_KNOWLEDGE)
	elif target is Wildlife.Beast and target.hp <= 0.0:
		grant_victory_knowledge(actor.cultivation, target.rank, 10.0 if target.kind == "bear" else 8.0)
	elif target is StringName and target == &"hero" and not fight.duel and hero.hp <= 0.0:
		grant_victory_knowledge(actor.cultivation, hero.rank if hero.active_manual >= 0 else 0, DUEL_KNOWLEDGE)

func advance_resident_fights() -> void:
	for actor: TownResident in resident_fights.keys():
		var fight: ResidentFight = resident_fights.get(actor)
		if fight == null:
			continue
		if not actor.alive:
			clear_resident_fight(actor, fight)
			continue
		if fight.duel and actor != duel_opponent:
			cancel_resident_target(fight)
		if elapsed <= fight.last_at:
			continue
		var combat := fight.abilities
		var delta := elapsed - fight.last_at
		fight.last_at = elapsed
		if combat.casting >= 0 and not resident_target_point(fight.target).is_finite():
			combat.cancel()
		combat.advance(delta, actor.cultivation, actor.point, false, resident_teleport_landing.bind(actor))
		for shot: HeroAbilities.Projectile in fight.projectile_cues:
			fight.projectile_cues[shot].at = elapsed - (shot.duration - shot.remaining)
		if combat.casting < 0 and not fight.cast_cue.is_empty():
			combat_visuals.erase(fight.cast_cue)
			fight.cast_cue = {}
		move_teleporting_resident(actor, combat.teleport_destination)
		if not combat.ability_in_progress() and combat.projectiles.is_empty() and combat.guard_remaining <= 0.0 \
				and combat.basic_cooldown <= 0.0 and combat.ability_cooldowns.count(0.0) == combat.ability_cooldowns.size():
			clear_resident_fight(actor, fight)

func clear_resident_fight(actor: TownResident, fight: ResidentFight) -> void:
	cancel_resident_target(fight)
	resident_fights.erase(actor)

func cancel_resident_target(fight: ResidentFight) -> void:
	combat_visuals.erase(fight.cast_cue)
	for cue: Dictionary in fight.projectile_cues.values():
		combat_visuals.erase(cue)
	fight.cast_cue = {}
	fight.projectile_cues.clear()
	fight.abilities.cancel()
	fight.abilities.projectiles.clear()
	fight.target = null
	fight.hit = Callable()
	fight.duel = false

func resident_guard_bonus(actor: TownResident) -> float:
	var fight: ResidentFight = resident_fights.get(actor)
	return 0.0 if fight == null else fight.abilities.guard_bonus

func try_resident_escape(actor: TownResident, previous_hp: float, threat: Vector2) -> void:
	if actor.cultivation == null or not actor.cultivation.knows_ability(Cultivation.WATER_ESCAPE) or not threat.is_finite():
		return
	var fight := resident_fight(actor)
	if fight.abilities.try_escape(actor.cultivation, actor.point, threat, previous_hp, resident_teleport_landing.bind(actor)):
		move_teleporting_resident(actor, fight.abilities.teleport_destination)

func resident_teleport_landing(from: Vector2, direction: Vector2, distance: float, actor: TownResident) -> Vector2:
	var arena := town.arenas[duel_city].grow(-0.3) if actor == duel_opponent else Rect2()
	while distance >= 0.5:
		var proposed := from + direction * distance
		if arena.has_area() and not arena.has_point(proposed):
			distance -= 0.5
			continue
		var point := teleport_landing(from, direction, distance)
		if not point.is_finite():
			return Vector2.INF
		if society.cultivation_seat_is_open(actor, point) and (not arena.has_area() or arena.has_point(point)):
			return point
		distance = from.distance_to(point) - 0.5
	return Vector2.INF

func move_teleporting_resident(actor: TownResident, destination: Vector2) -> void:
	if not destination.is_finite() or not actor.alive:
		return
	var previous := actor.point
	actor.point = destination
	actor.path.clear()
	actor.path_index = 0
	actor.strike_at = elapsed
	actor.reset_walk_recovery()
	society.update_body_cell(actor, previous)

func show_resident_projectile(shot: HeroAbilities.Projectile, actor: TownResident) -> void:
	var from := shot.origin - HeroAbilities.PROJECTILE_OFFSET
	var to := from + shot.direction * shot.speed * shot.duration
	var ability := -1
	if shot.kind == HeroAbilities.ProjectileKind.WAVE:
		ability = HeroAbilities.QI_WAVE
	elif shot.kind == HeroAbilities.ProjectileKind.WATER_WAVE:
		ability = Cultivation.WATER_ATTACK
	resident_fights[actor].projectile_cues[shot] = record_combat_visual(from, to, &"npc_projectile", float(ability), shot.duration)

func hide_resident_projectile(shot: HeroAbilities.Projectile, actor: TownResident) -> void:
	var fight := resident_fights[actor]
	combat_visuals.erase(fight.projectile_cues.get(shot, {}))
	fight.projectile_cues.erase(shot)

func show_resident_skill_impact(ability: int, point: Vector2) -> void:
	record_combat_visual(Vector2.INF, point, &"npc_impact", float(ability))

func show_resident_guard(ability: int, duration: float, actor: TownResident) -> void:
	record_combat_visual(actor.point, actor.point, &"npc_guard", float(ability), duration, actor)

func show_resident_teleport(from: Vector2, to: Vector2, ability: int) -> void:
	record_combat_visual(from, to, &"npc_teleport", float(ability), HeroAbilities.TELEPORT_DURATION)

func show_hero_impact(source: Vector2, damage := 0.0, kind := &"hero_impact") -> void:
	hero_hurt_at = elapsed
	hero_hurt_direction = source.direction_to(hero_point)
	if damage > 0.0:
		for index in range(combat_visuals.size() - 1, -1, -1):
			var cue := combat_visuals[index]
			if elapsed - float(cue.at) > 0.10:
				break
			if cue.kind == kind and hero_point.distance_squared_to(cue.to) < 0.09:
				cue.amount += damage
				return
		record_combat_visual(source, hero_point, kind, damage)

func toggle_hero_meditation() -> void:
	if hero.active_manual < 0:
		hero_notice = "Сначала изучи мануал в рюкзаке · B"
		return
	cancel_cast("")
	hero_meditating = not hero_meditating
	meditation_ability = -1
	hero_notice = ""

func meditate_on_ability(id: int) -> void:
	if not hero.knows_ability(id) or not Cultivation.is_active_ability(id) or hero.hp <= 0.0:
		return
	cancel_cast("")
	hero_meditating = not (hero_meditating and meditation_ability == id)
	meditation_ability = id if hero_meditating else -1
	hero_notice = ""

func stop_hero_meditation(reason: String) -> void:
	if hero_meditating:
		hero_meditating = false
		meditation_ability = -1
		hero_notice = reason

func meditation_label() -> String:
	if hero_meditating and meditation_ability >= 0:
		return "Практика: " + Cultivation.ability_definition(meditation_ability).name
	return "Медитация"

func hero_terrain_bonus() -> float:
	return town.terrain_bonus(hero_point) if town != null else 0.0

func hero_knowledge_rate() -> float:
	if not hero_meditating or meditation_ability >= 0:
		return 0.0
	return hero.manual_knowledge_rate(1.0, hero_terrain_bonus())

func knowledge_rate_text() -> String:
	var rate := hero_knowledge_rate()
	return "%.1f / день" % rate if rate > 0.0 else "0"

func has_training_target() -> bool:
	return has_training_target_at(hero_point)

func has_training_target_at(point: Vector2) -> bool:
	return town != null and town.building_at(point, 0.0) == -1

func hero_can_walk_past_bodies(from: Vector2, to: Vector2) -> bool:
	return town == null or (society.hero_step_is_clear(from, to) and wildlife.hero_step_is_clear(from, to, FOOT_RADIUS))

func has_solid_ground(point: Vector2, sample_tile: Callable) -> bool:
	if town != null:
		if town.wall_at(point, FOOT_RADIUS) or town.ridge_at(point, FOOT_RADIUS) or town.statue_base_at(point, FOOT_RADIUS):
			return false
		var index := town.building_at(point, FOOT_RADIUS)
		if index >= 0:
			var interior := building_interiors[index]
			return interior != null and interior.can_walk(point, FOOT_RADIUS)
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var tile := Vector2i((point + corner * FOOT_RADIUS).floor())
		if sample_tile.call(tile) < Terrain.Ground.BEACH * Terrain.VARIANTS:
			return false
	return true

func teleport_landing(from: Vector2, direction: Vector2, distance: float) -> Vector2:
	if terrain == null:
		return Vector2.INF
	var end := from + direction * distance
	var margin := Vector2.ONE * FOOT_RADIUS
	var first := Vector2i((from.min(end) - margin).floor())
	var last := Vector2i((from.max(end) + margin).floor())
	var size := last - first + Vector2i.ONE
	var ground := terrain.generate_area(first, size)
	var sample_tile := func(tile: Vector2i) -> int:
		var offset := tile - first
		return ground[offset.y * size.x + offset.x]
	while distance >= 0.5:
		var candidate := from + direction * distance
		if (town == null or not town.ridge_crossed(from, candidate, FOOT_RADIUS)) and has_solid_ground(candidate, sample_tile):
			return candidate
		distance -= 0.5
	return Vector2.INF

func cast_requirement(id: int) -> String:
	if abilities.casting >= 0:
		return "Умение уже готовится."
	return abilities.cast_requirement(hero, id, hero_point, has_training_target())

func begin_ability(id: int, direction := Vector2.ZERO) -> bool:
	var reason := abilities.begin(hero, id, hero_point, has_training_target(), direction)
	if not reason.is_empty():
		hero_notice = reason
		return false
	stop_hero_meditation("")
	hero_notice = ""
	return true

func fire_basic_attack(direction: Vector2) -> bool:
	if not abilities.fire_basic_attack(hero, hero_point, direction, has_training_target()):
		return false
	hero_strike_at = elapsed
	hero_strike_direction = direction.normalized()
	stop_hero_meditation("")
	hero_notice = ""
	return true

func cancel_cast(reason: String) -> void:
	if abilities.cancel():
		hero_notice = reason

func study_scroll(index: int) -> bool:
	var first_manual := hero.active_manual < 0
	if index >= 0 and index < scrolls.size() and scrolls[index] > 0 and hero.learn_manual(index):
		scrolls[index] -= 1
		record_world_event("Ты изучил мануал «%s»." % Cultivation.MANUALS[index].name)
		hero_notice = "Мануал изучен. Нажми M, чтобы медитировать." if first_manual else "Мануал изучен. Выбери его для медитации."
		return true
	return false

func has_alchemist(city: int) -> bool:
	return town != null and society.office_holder(city, &"alchemist") != null

func at_market(city: int) -> bool:
	if not has_alchemist(city) or hero.hp <= 0.0:
		return false
	var vendor := society.office_holder(city, &"alchemist")
	return hero_point.distance_to(vendor.point) <= 5.0

func at_trading_post(keeper: TownResident) -> bool:
	return town != null and hero.hp > 0.0 and keeper != null and keeper.is_trading_post_keeper() \
		and society.living.has(keeper) and hero_point.distance_to(keeper.point) <= 5.0

func sell_hunt_material(keeper: TownResident, item: int) -> bool:
	if not at_trading_post(keeper):
		return false
	var price := Market.sell_hunt_material(beast_materials, item, 1)
	if price == 0:
		return false
	silver += price
	hero_notice = "Продано · %s ×1 · +%d серебра" % [BeastLoot.NAMES[item], price]
	return true

func commission_core_pill(city: int) -> bool:
	if city != Market.CORE_PILL_CITY or not at_market(city):
		return false
	if beast_materials[BeastLoot.Item.CORE] == 0:
		hero_notice = "Для рецепта нужно ядро зверя."
		return false
	var lotus := Market.CORE_LOTUS
	if herbs[lotus] > 0:
		herbs[lotus] -= 1
	elif market.herb_stock[city][lotus] > 0:
		market.herb_stock[city][lotus] -= 1
	else:
		hero_notice = "Для рецепта нужен Звёздный лотос."
		return false
	beast_materials[BeastLoot.Item.CORE] -= 1
	hero.pills[Market.CORE_PILL_INDEX] += 1
	hero_notice = "%s готова и лежит в рюкзаке." % Cultivation.PILLS[Market.CORE_PILL_INDEX]
	return true

func heal_hero() -> void:
	if hero.injured and at_market(0):
		hero.injured = false
		hero_notice = "Алхимик вылечил травму."

func market_buy(city: int, id: StringName) -> bool:
	if not at_market(city):
		hero_notice = "Подойди к алхимику."
		return false
	var offer := market.find_offer(city, id)
	if offer.is_empty():
		return false
	var index: int = offer.index
	if offer.kind == &"manual" and (scrolls[index] > 0 or hero.manual_levels[index] > 0):
		hero_notice = "Этот мануал у тебя уже есть."
		return false
	if market.buy(city, id, silver).is_empty():
		hero_notice = "Недостаточно серебра или товар закончился."
		return false
	silver -= offer.price
	match offer.kind:
		&"manual":
			scrolls[index] += 1
			record_world_event("Ты купил мануал «%s» за %d серебра." % [offer.name, offer.price])
		&"pill": hero.pills[index] += 1
		&"medicine": medicines[index] += 1
	hero_notice = "Куплено: %s · −%d серебра" % [offer.name, offer.price]
	return true

func market_job(city: int, kind := Market.Job.COMMON) -> bool:
	if herb_contract >= 0 or not at_market(city) or not market.accept_job(city, kind):
		hero_notice = "Сейчас нет свободного заказа."
		return false
	herb_contract = city
	herb_contract_kind = kind
	hero_notice = "Заказ принят. Травы растут за стенами. Подойди к ним и нажми E."
	return true

func market_deliver(city: int) -> bool:
	if herb_contract != city or not at_market(city):
		return false
	var requirements: PackedInt32Array = market.active_job(city, herb_contract_kind).get("requirements", PackedInt32Array())
	var reward := market.deliver(city, herbs, herb_contract_kind)
	if reward <= 0:
		hero_notice = "Для заказа нужно больше трав."
		return false
	for index in requirements.size():
		herbs[index] -= requirements[index]
	silver += reward
	herb_contract = -1
	herb_contract_kind = Market.Job.COMMON
	hero_notice = "Травы приняты · +%d серебра" % reward
	return true

func consume_medicine(index: int) -> bool:
	if index < 0 or index >= medicines.size() or medicines[index] <= 0 or hero.hp <= 0.0:
		return false
	var qi_medicine := Market.is_qi_medicine(index)
	if elapsed - last_qi_pill_at >= SECONDS_PER_DAY * Market.QI_TOLERANCE_HOURS / 24.0:
		qi_pill_chain = 0
	var amount := Market.medicine_amount(index, qi_pill_chain)
	var room := hero.max_qi() - hero.qi if qi_medicine else hero.max_hp() - hero.hp
	var restored := minf(room, amount)
	if restored <= 0.0:
		hero_notice = "Пилюля сейчас ничего не восстановит."
		return false
	medicines[index] -= 1
	if qi_medicine:
		hero.qi += restored
		qi_pill_chain += 1
		last_qi_pill_at = elapsed
	else:
		hero.hp += restored
	hero_notice = "%s · +%.0f %s" % [Market.MEDICINE_NAMES[index], restored, "ци" if qi_medicine else "здоровья"]
	return true

func city_population(city: int) -> int:
	return society.population(city) if town != null else 0

func is_regional_land(point: Vector2) -> bool:
	var value := terrain.generate_area(Vector2i(point.floor()), Vector2i.ONE)[0]
	return value >= Terrain.Ground.BEACH * Terrain.VARIANTS and not town.wall_at(point) and not town.blocks(point) and not town.ridge_at(point) and not town.statue_base_at(point)

func explore(point: Vector2) -> void:
	var center := Vector2i((point / FOG_CELL_SIZE).floor())
	if center == last_explored_cell:
		return
	last_explored_cell = center
	fog_cells[center] = true
	for direction in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		fog_cells[center + direction] = true

func use_portal() -> bool:
	if town == null or town.portals.size() < 2 or hero.hp <= 0.0:
		return false
	for city in 2:
		if hero_point.distance_to(town.portals[city]) <= REACH:
			finish_duel()
			stop_hero_meditation("")
			cancel_cast("")
			hero_point = town.portals[1 - city] + PORTAL_ARRIVAL_OFFSET
			explore(hero_point)
			hero_notice = "Ты прошёл через портал."
			return true
	return false

func interact_region() -> bool:
	if town == null or hero.hp <= 0.0:
		return false
	var loot := society.take_loot(hero_point, REACH)
	if not loot.is_empty():
		silver += loot.silver
		for index in scrolls.size():
			scrolls[index] += loot.scrolls[index]
		for index in hero.pills.size():
			hero.pills[index] += loot.pills[index]
		for index in medicines.size():
			medicines[index] += loot.medicines[index]
		for index in herbs.size():
			herbs[index] += loot.herbs[index]
		var found := PackedStringArray()
		if loot.silver > 0:
			found.append("+%d серебра" % loot.silver)
		for index in BeastLoot.NAMES.size():
			var count: int = loot.beast_materials[index]
			beast_materials[index] += count
			if count > 0:
				found.append("%s ×%d" % [BeastLoot.NAMES[index], count])
		hero_notice = "Добыча: %s" % loot.name
		if not found.is_empty():
			hero_notice += " · " + ", ".join(found)
		return true
	var kind := society.collect_herb(hero_point, REACH)
	if kind < 0:
		return false
	herbs[kind] += 1
	hero_notice = "Собрано: %s" % Market.HERB_NAMES[kind]
	return true

func region_markers(bounds: Rect2) -> Array[Dictionary]:
	if town == null:
		return []
	var result := society.markers(bounds)
	result.append_array(wildlife.markers(bounds))
	return result

func try_duel() -> bool:
	if town == null or hero.hp <= 0.0 or duel_opponent != null:
		return false
	for city in town.arenas.size():
		var arena: Rect2 = town.arenas[city]
		if not arena.grow(1.0).has_point(hero_point):
			continue
		var challenger := society.closest_person(hero_point, 70.0, func(person: TownResident) -> bool:
			return person.home_city == city and person.cultivation != null and person.health() > 1.0 and person.office.is_empty() and person.contract_city < 0 and person.rival == null and person.den_order < 0 and not hostile_to_hero(person))
		if challenger == null:
			hero_notice = "На арене пока нет свободного соперника."
			return true
		duel_opponent = challenger
		duel_city = city
		stop_hero_meditation("")
		cancel_cast("")
		hero_point = town.duel_pad(city, false)
		challenger.activity = "Выходит на арену"
		challenger.managed = true
		challenger.task = &"duel"
		society.route_to(challenger, town.duel_pad(city, true), city)
		next_duel_hit = -1.0
		hero_notice = "Дождись %s на противоположной отметке." % challenger.person_name
		return true
	return false

func advance_duel() -> void:
	if duel_opponent == null:
		return
	var arena: Rect2 = town.arenas[duel_city]
	if not duel_opponent.alive or not arena.grow(1.0).has_point(hero_point):
		if duel_opponent.alive and next_duel_hit >= 0.0:
			hero_notice = "Ты покинул арену и уступил в поединке."
			record_world_event(duel_opponent.person_name + " · " + hero_notice)
		finish_duel()
		return
	if next_duel_hit < 0.0:
		if duel_opponent.point.distance_to(town.duel_pad(duel_city, true)) > 0.35:
			return
		if hero_point.distance_to(town.duel_pad(duel_city, false)) > 0.35:
			hero_notice = "Встань на южную отметку, чтобы начать поединок."
			return
		next_duel_hit = elapsed + 1.3
		duel_opponent.activity = "Сражается на арене"
		hero_notice = "Поединок начался. Выход за границу означает сдачу."
		record_world_event("Ты начал поединок. Соперник — %s." % duel_opponent.person_name)
	if hero.hp <= 1.0 or duel_opponent.health() <= 1.0:
		if duel_opponent.health() <= 1.0 and hero.hp > 1.0:
			var reward := gain_victory_knowledge(duel_opponent.cultivation.rank)
			hero_notice = "Ты победил в поединке. " + victory_knowledge_text(reward)
		else:
			hero_notice = "Ты уступил в поединке."
			if hero.hp <= 1.0 and duel_opponent.health() > 1.0:
				grant_victory_knowledge(duel_opponent.cultivation, hero.rank if hero.active_manual >= 0 else 0, DUEL_KNOWLEDGE)
		record_world_event(duel_opponent.person_name + " · " + hero_notice)
		finish_duel()
		return
	var distance := duel_opponent.point.distance_to(hero_point)
	if distance < DUEL_MIN_SPACING and duel_opponent.path.is_empty():
		var bounds := arena.grow(-1.0)
		var retreat := duel_opponent.point + hero_point.direction_to(duel_opponent.point) * 5.0
		retreat = retreat.clamp(bounds.position, bounds.end)
		if retreat.distance_to(hero_point) < DUEL_MIN_SPACING + 1.0:
			for corner: Vector2 in [bounds.position, bounds.end, Vector2(bounds.position.x, bounds.end.y), Vector2(bounds.end.x, bounds.position.y)]:
				if corner.distance_squared_to(hero_point) > retreat.distance_squared_to(hero_point):
					retreat = corner
		duel_opponent.path = PackedVector2Array([retreat])
	elif elapsed >= next_duel_hit and distance <= DUEL_ATTACK_RANGE and arena.has_point(duel_opponent.point):
		next_duel_hit = elapsed + 1.3
		queue_resident_strike(duel_opponent, duel_opponent.strength() * 0.24, DUEL_ATTACK_RANGE, true)

func duel_blocks_step(from: Vector2, to: Vector2) -> bool:
	if duel_opponent == null:
		return false
	var distance := to.distance_squared_to(duel_opponent.point)
	return distance < 2.0 * 2.0 and distance < from.distance_squared_to(duel_opponent.point)

func finish_duel() -> void:
	if duel_opponent != null:
		pending_strikes.erase(duel_opponent)
		if resident_fights.has(duel_opponent):
			cancel_resident_target(resident_fights[duel_opponent])
		duel_opponent.task = &"idle"
		duel_opponent.path.clear()
		duel_opponent.path_index = 0
		duel_opponent = null
	duel_city = -1
	next_duel_hit = 0.0

func find_wildlife_target(point: Vector2, radius: float, cultivators_only: bool) -> Variant:
	var person := society.closest_person(point, radius, func(candidate: TownResident) -> bool:
		return not cultivators_only or candidate.cultivation != null)
	if hero.hp > 0.0 and (not cultivators_only or hero.active_manual >= 0) and point.distance_to(hero_point) < radius:
		if person == null or hero_point.distance_squared_to(point) < person.point.distance_squared_to(point):
			return &"hero"
	return person

func wildlife_target_position(target: Variant) -> Vector2:
	if target is StringName and target == &"hero":
		return hero_point if hero.hp > 0.0 else Vector2.INF
	if target is TownResident and target.alive:
		return target.point
	return Vector2.INF

func wildlife_hit_target(target: Variant, damage: float, source: Vector2) -> void:
	if target is StringName and target == &"hero":
		var beast := wildlife.beast_at(source, 1.0)
		var name: String = Wildlife.SPECIES_NAMES.get(beast.get("type"), "Дикий зверь")
		receive_region_hit(damage, source, true, false, name)
	elif target is TownResident:
		if target.paid_guard and target.cultivation == null:
			queue_guard_counterattack(source, target.strength() * 0.3, target)
		society.damage_person(target, damage, true, false, "", source)
		if target.alive and target.cultivation != null and not target.meditating and not target.cultivation.breaking_through():
			queue_guard_counterattack(source, target.strength() * 0.3, target)

func wildlife_hit_city(city: int, damage: float, source: Vector2) -> void:
	var defender := society.closest_person(source, 35.0, func(person: TownResident) -> bool: return person.home_city == city)
	if defender != null:
		society.damage_person(defender, damage, true, false, "", source)
	var guard := society.closest_person(source, 10.0, func(person: TownResident) -> bool: return person.paid_guard and person.home_city == city)
	if guard != null:
		queue_guard_counterattack(source, guard.strength() * 0.3, guard)

func queue_guard_counterattack(source: Vector2, damage: float, guard: TownResident = null) -> void:
	var beast := wildlife.beast_at(source, 1.0)
	if not beast.is_empty():
		if guard != null and guard.cultivation != null:
			var enemy := wildlife.visible_beast(beast.id)
			if enemy != null:
				queue_npc_attack(guard, enemy, damage, HeroAbilities.BASIC_ATTACK_RANGE, func(amount: float, _from: Vector2) -> void:
					wildlife.strike_target(enemy.kind, enemy.id, amount, floori(elapsed / SECONDS_PER_DAY), guard))
			return
		guard_counterattacks.append({"type": beast.type, "id": beast.id, "damage": damage})
		if guard != null:
			society.show_strike(guard, source, guard.point.distance_to(source) > 2.7)

func combat_status() -> Dictionary:
	return {"point": hero_point, "alive": hero.hp > 0.0, "cultivates": hero.active_manual >= 0,
		"combat_strength": Society.combat_strength(hero.attack(), hero, hero.hp)}

func receive_region_hit(damage: float, source: Vector2, from_animals := false, nonlethal := false, attacker := "") -> void:
	if hero.hp <= 0.0:
		return
	var before := hero.hp
	var reduced := maxf(1.0, damage - abilities.effective_absorption(hero) * 0.12)
	var losses := hero.take_qi_damage(reduced, 1.0 if nonlethal else 0.0)
	if losses.x > 0.0:
		show_hero_impact(source, losses.x, &"hero_qi_impact")
	if losses.y > 0.0:
		show_hero_impact(source, losses.y)
	stop_hero_meditation("")
	hero_notice = "Потеряно " + damage_text(losses)
	if not attacker.is_empty():
		hero_notice = attacker + " · −" + damage_text(losses)
	if hero.hp > 0.0 and not nonlethal and abilities.try_escape(hero, hero_point, source, before, teleport_landing):
		hero_point = abilities.teleport_destination
		hero_notice = "Тихая заводь"
	if hero.hp > 0.0:
		return
	finish_duel()
	cancel_cast("")
	hero.cancel_breakthrough()
	var body := society.add_remains(hero_point, "Странник", silver, scrolls, hero.pills, medicines, herbs, from_animals)
	body.rank = hero.rank if hero.active_manual >= 0 else 0
	body.technique = hero.technique_name()
	body.beast_materials = beast_materials.duplicate()
	silver = 0
	scrolls.fill(0)
	hero.pills.fill(0)
	medicines.fill(0)
	herbs.fill(0)
	beast_materials.fill(0)
	hero_notice = "Ты погиб. Скоро вернёшься к пристани." if attacker.is_empty() else "Ты погиб. Последний удар: %s." % attacker
	var cause := "Ты погиб от нападения зверя" if from_animals else "Ты погиб в бою"
	record_world_event(cause + (". Последний удар: %s." % attacker if not attacker.is_empty() else "."))
	recover_hero_at = elapsed + 8.0

func hostile_to_hero(person: TownResident) -> bool:
	return (person == duel_opponent and next_duel_hit >= 0.0) or person.role == "Бандит"

func region_target(point: Vector2, radius: float) -> Dictionary:
	var best := radius * radius
	var selected := {}
	var opponent := society.closest_person(point, radius, hostile_to_hero)
	if opponent != null:
		best = point.distance_squared_to(opponent.point)
		selected = {"type": "person", "person": opponent, "point": opponent.point}
	for candidate in wildlife.markers(Rect2(point - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)):
		if candidate.type == "den":
			continue
		var distance := point.distance_squared_to(candidate.point)
		if distance < best:
			best = distance
			selected = candidate
	return selected

func region_strike(from: Vector2, to: Vector2, width: float, damage: float) -> Dictionary:
	var target := wildlife.target_in_segment(from, to, width)
	var first := INF if target.is_empty() else from.distance_squared_to(target.point)
	for person in residents:
		if not person.alive or not hostile_to_hero(person):
			continue
		var collision := Geometry2D.get_closest_point_to_segment(person.point, from, to)
		var distance := from.distance_squared_to(collision)
		if person.point.distance_squared_to(collision) <= width * width and distance < first:
			first = distance
			target = {"type": "person", "person": person, "point": person.point}
	if target.is_empty():
		return {}
	var notice := region_damage(target, damage)
	return {"point": target.point, "notice": notice} if not notice.is_empty() else {}

func region_damage(target: Dictionary, damage: float) -> String:
	var day := int(elapsed / SECONDS_PER_DAY)
	if target.type == "person":
		var person: TownResident = target.person
		if not person.alive or not hostile_to_hero(person):
			return ""
		var duel := person == duel_opponent
		var before := person_resources(person)
		society.damage_person(person, damage, false, duel, "атака странника", hero_point)
		if not person.alive:
			var rank := person.cultivation.rank if person.cultivation != null else 0
			return record_outdoor_victory(person.person_name, rank, DUEL_KNOWLEDGE)
		return "%s · −%s" % [person.person_name, damage_text(before - person_resources(person))]
	var beast := wildlife.visible_beast(target.id) if target.type != "den" else null
	var before := Vector2(beast.qi, beast.hp) if beast != null else Vector2.ZERO
	if not wildlife.strike_target(target.type, target.id, damage, day):
		return ""
	if beast == null:
		return "%s · %.0f урона" % [target.get("label", "Логово"), damage]
	if beast.hp <= 0.0:
		return record_outdoor_victory(beast.display_name(), beast.rank, 10.0 if beast.kind == "bear" else 8.0)
	return "%s · −%s" % [beast.display_name(), damage_text(before - Vector2(beast.qi, beast.hp))]

func show_beast_damage(point: Vector2, losses: Vector2) -> void:
	if losses.x > 0.0:
		record_combat_visual(Vector2.INF, point, &"qi_impact", losses.x)
	if losses.y > 0.0:
		record_combat_visual(Vector2.INF, point, &"impact", losses.y)

func add_beast_remains(beast: Wildlife.Beast) -> void:
	var body := society.add_remains(beast.point, beast.display_name(), 0, PackedInt32Array([0, 0, 0]),
		PackedInt32Array([0, 0]), PackedInt32Array([0, 0, 0, 0]), PackedInt32Array([0, 0, 0, 0]))
	body.rank = beast.rank
	body.technique = Wildlife.BEAST_HEART if beast.rank > 0 else ""
	body.species = beast.kind
	body.beast_id = beast.id
	body.beast_materials = BeastLoot.drops(beast.kind, beast.rank)

func gain_victory_knowledge(opponent_rank: int, base := DUEL_KNOWLEDGE) -> float:
	return grant_victory_knowledge(hero, opponent_rank, base)

static func grant_victory_knowledge(cultivator: Cultivation, opponent_rank: int, base: float) -> float:
	return cultivator.gain_knowledge(clampf(base + (opponent_rank - cultivator.rank) * 2.0, 2.0, 20.0))

func record_outdoor_victory(opponent: String, rank: int, base: float) -> String:
	var learned := gain_victory_knowledge(rank, base)
	var notice := "Победа · %s. %s" % [opponent, victory_knowledge_text(learned)]
	record_world_event(notice)
	return notice

func victory_knowledge_text(amount: float) -> String:
	if amount > 0.0:
		return "+%s познания (%s)." % [knowledge_amount_text(amount), hero.technique_name()]
	if hero.active_manual < 0:
		return "Изучи мануал, чтобы получать познание."
	if hero.injured:
		return "Травма мешает получать познание."
	return "Сейчас эта техника не может получить познание."

static func person_resources(person: TownResident) -> Vector2:
	return Vector2(person.cultivation.qi if person.cultivation != null else 0.0, person.health())

static func damage_text(losses: Vector2) -> String:
	if losses.x > 0.0 and losses.y > 0.0:
		return "%.0f ци и %.0f ХП" % [losses.x, losses.y]
	return "%.0f ци" % losses.x if losses.x > 0.0 else "%.0f ХП" % losses.y

static func knowledge_amount_text(amount: float) -> String:
	return String.num(amount, 1).trim_suffix(".0").replace(".", ",")

func break_through() -> void:
	if not hero.begin_breakthrough(elapsed):
		return
	stop_hero_meditation("")
	cancel_cast("")
	hero_notice = ""

func finish_hero_breakthrough() -> void:
	var result := hero.finish_breakthrough(elapsed, rng)
	if result == Cultivation.Transition.SUCCEEDED:
		record_combat_visual(Vector2.INF, hero_point, &"breakthrough_success", float(hero.realm()))
		hero_notice = "Прорыв удался. " + hero.title()
		record_world_event("Ты совершил прорыв · %s." % hero.title())
	elif result == Cultivation.Transition.FAILED:
		record_combat_visual(Vector2.INF, hero_point, &"breakthrough_failed", float(hero.realm()))
		hero_notice = "Прорыв не удался. Ло Вэнь может помочь с травмой." if hero.injured \
			else "Прорыв не удался. Продолжи медитацию, чтобы подготовиться заново."
