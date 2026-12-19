extends SceneTree

const Cultivation = preload("res://cultivation_state.gd")
const Arts = preload("res://hero_abilities.gd")
const Sim = preload("res://world_simulation.gd")
const Generator = preload("res://world_generator.gd")

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)

func student(manual: int) -> Cultivation:
	var person := Cultivation.new(5)
	person.manual_levels[1] = 5
	person.select_manual(manual)
	return person

func _initialize() -> void:
	var hero := student(0)
	var combat := Arts.new()
	var point := Arts.TARGET_POINT + Vector2(4, 0)
	combat.begin(hero, 1, point, true)
	combat.advance(0.35, hero, point, true)
	var before := hero.qi
	combat.begin(hero, 0, point, true, Vector2.LEFT)
	combat.advance(0.7, hero, point, true)
	if not is_equal_approx(before - hero.qi, 11.0):
		printerr("FAIL: A wave started under Qi Cover should cost 11 qi instead of 22.")
		quit(1)
		return
	check(combat.guard_remaining > 0.0, "Casting waves must preserve the cover.")
	check_cover(point)
	check_ice(point)
	var sim := Sim.new()
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var initial := sim.save_state()
	check_equal_hits(sim)
	check(sim.restore_state(initial), "Reset after basic attack checks.")
	check_parity(sim)
	sim.clear_combat_visuals()
	for manual in [0, 1]:
		check(sim.restore_state(initial), "Start from an identical arena.")
		play_duel(sim, manual)
		sim.clear_combat_visuals()
	if failures == 0:
		print("PASS: Sustained Qi Cover, single-hit Ice Curtain and shared NPC combat.")
	quit(1 if failures else 0)

func check_equal_hits(sim: Sim) -> void:
	# Nonlethal duels stop at one HP. Test both damage paths without regeneration.
	var rival := sim.society.new_traveler(sim.hero_point + Vector2.RIGHT)
	sim.society.add_person(rival)
	for rank in range(1, Cultivation.MAX_RANK + 1):
		sim.hero = Cultivation.new(rank, 1.0, false)
		rival.cultivation = Cultivation.new(rank, 1.0, false)
		var combat := Arts.new()
		if not combat.fire_basic_attack(sim.hero, sim.hero_point, Vector2.RIGHT, false):
			check(false, "Cannot fire at rank %d" % rank)
			return
		var hit := combat.projectiles[0].damage
		for i in range(1, 21):
			sim.receive_region_hit(hit, rival.point, false, true)
			sim.society.damage_person(rival, hit, false, true, "", sim.hero_point)
			if sim.hero.qi != rival.cultivation.qi or sim.hero.hp != rival.health():
				check(false, "Hero and NPC diverged at rank %d, hit %d" % [rank, i])
				return
			if (sim.hero.hp == 1.0) != (i == 20):
				check(false, "Expected defeat on hit 20 at rank %d, hit %d left %.0f HP" % [rank, i, sim.hero.hp])
				return

func check_cover(point: Vector2) -> void:
	var hero := student(0)
	var combat := Arts.new()
	combat.begin(hero, 1, point, true)
	combat.advance(4.2, hero, point, true)
	check(combat.guard_hit(155.0) == 100.0 and combat.guard_hit(155.0) == 100.0, "Cover absorbs repeated hits.")
	hero.qi = 11.0
	check(combat.begin(hero, 0, point, true, Vector2.LEFT).is_empty(), "A discounted wave needs only its actual price.")
	combat.advance(0.7, hero, point, true)
	check(hero.qi == 0.0 and combat.guard_remaining == 0.0 and not combat.projectiles.is_empty(), "Cover can expire during a discounted cast.")
	hero.qi = 100.0
	check(combat.cast_requirement(hero, 1, point, true).contains("Восстановление"), "Guard cooldown must apply.")
	var old := combat.save_state()
	old.erase("counter_remaining")
	old.erase("empowered_cast")
	check(Arts.new().restore_state(old), "Load ability data from before the style update.")
	old.counter_remaining = -1.0
	check(not Arts.new().restore_state(old), "Reject a corrupt counter timer.")

func check_ice(point: Vector2) -> void:
	var hero := student(1)
	var combat := Arts.new()
	var missed := Arts.new()
	missed.begin(hero, 3, point, true)
	missed.advance(2.0, hero, point, true)
	check(missed.guard_hit(155.0) == 155.0 and not missed.empowered(2), "An unbroken curtain expires without an attack bonus.")
	check(combat.begin(hero, 3, point, true).is_empty(), "Prepare Ice Curtain.")
	combat.advance(hero.ability_prepare_time(3), hero, point, true)
	check(is_equal_approx(combat.guard_remaining, 1.5), "Ice Curtain lasts 1.5 seconds at first mastery.")
	var before := hero.qi
	combat.receive_training_hit(hero, point, Callable())
	check(is_equal_approx(before - hero.qi, 115.0 - 75.0), "The first pulse loses 75 damage.")
	check(combat.guard_remaining == 0.0 and combat.cooldown_remaining(3) > 0.0, "The curtain shatters and cannot be refreshed immediately.")
	before = hero.qi
	combat.receive_training_hit(hero, point, Callable())
	check(is_equal_approx(before - hero.qi, 115.0), "A second pulse passes through.")
	var restored := Arts.new()
	check(restored.restore_state(combat.save_state()), "Load a stored counter.")
	combat.advance(3.1, hero, point, true)
	check(not combat.empowered(2), "An unused counter expires.")
	restored.begin(hero, 2, point, true)
	restored.cancel()
	check(restored.empowered(2), "Cancelling preparation should leave the counter available.")
	restored.advance(2.9, hero, point, true)
	check(restored.begin(hero, 2, point, true).is_empty(), "Begin the counter while it is available.")
	var casting := Arts.new()
	check(casting.restore_state(restored.save_state()), "Load a counter in preparation.")
	casting.target_hp = 2000.0
	casting.advance(hero.ability_prepare_time(2), hero, point, true)
	var base := hero.attack() + hero.ability_power(2) - Arts.TARGET_ABSORPTION
	check(is_equal_approx(2000.0 - casting.target_hp, base + 35.0), "Keep a counter started just before expiry through release.")
	var hp := casting.target_hp
	casting.begin(hero, 2, point, true)
	casting.advance(hero.ability_prepare_time(2), hero, point, true)
	check(is_equal_approx(hp - casting.target_hp, base), "Only one needle is empowered.")

func check_parity(sim: Sim) -> void:
	sim.hero = student(0)
	var target = sim.society.new_traveler(sim.hero_point + Vector2(4, 0))
	target.cultivation = student(1)
	target.home_city = 0
	sim.society.add_person(target)
	sim.duel_opponent = target
	sim.duel_city = 0
	sim.next_duel_hit = sim.elapsed + 1.3
	target.hurt_at = sim.elapsed
	sim.queue_resident_strike(target, 0.0, 9.5, true)
	sim.elapsed += 0.4
	sim.resolve_resident_strikes()
	var opponent := sim.resident_fight(target).abilities
	check(opponent.guard_ability == 3, "An ice duelist responds with the curtain.")
	sim.abilities.begin(sim.hero, 3, sim.hero_point, false)
	sim.abilities.advance(0.4, sim.hero, sim.hero_point, false)
	var before := sim.hero.qi
	sim.receive_region_hit(400.0, target.point, false, true)
	sim.society.damage_person(target, 400.0, false, true, "", sim.hero_point)
	check(is_equal_approx(sim.hero.qi, target.cultivation.qi), "Equal costs and incoming losses on both sides.")
	check(is_equal_approx(before - sim.hero.qi, 400.0 - sim.hero.absorption() - 75.0), "Apply the curtain after passive absorption.")
	sim.queue_resident_strike(target, 0.0, 9.5, true)
	check(opponent.casting == 2, "An ice duelist follows the block with a needle.")
	var midway := sim.save_state()
	check(sim.restore_state(midway), "Load with a counter in progress on the other side of a duel.")
	target = sim.duel_opponent
	opponent = sim.resident_fight(target).abilities
	check(opponent.casting == 2 and opponent.empowered_cast and opponent.cooldown_remaining(3) > 0.0, "Preserve the opponent's cast, bonus and cooldown on load.")
	before = sim.hero.qi
	var damage: float = target.cultivation.attack() + target.cultivation.ability_power(2) - Arts.TARGET_ABSORPTION
	sim.elapsed += 0.8
	sim.resolve_resident_strikes()
	check(is_equal_approx(before - sim.hero.qi, damage + 35.0 - sim.hero.absorption()), "NPC counter uses the same damage formula.")
	target.cultivation.select_manual(0)
	sim.queue_resident_strike(target, 0.0, 9.5, true)
	sim.elapsed += 0.4
	sim.resolve_resident_strikes()
	sim.queue_resident_strike(target, 0.0, 9.5, true)
	sim.elapsed += 0.7
	sim.resolve_resident_strikes()
	check(opponent.projectiles.size() == 1, "The covered duelist launched a wave.")
	check(sim.restore_state(sim.save_state()), "Load a projectile in flight.")
	opponent = sim.resident_fight(sim.duel_opponent).abilities
	before = sim.hero.qi
	sim.elapsed += 0.5
	sim.resolve_resident_strikes()
	check(sim.hero.qi < before and opponent.projectiles.is_empty() and opponent.guard_remaining > 0.0, "Restored waves hit once and the cover continues.")

func play_duel(sim: Sim, manual: int) -> void:
	var arena: Rect2 = sim.town.arenas[0]
	sim.hero = student(manual)
	sim.hero_point = arena.get_center()
	var opponent := sim.society.new_traveler(arena.get_center() + Vector2.UP)
	opponent.home_city = 0
	opponent.cultivation = student(0)
	sim.society.add_person(opponent)
	if not sim.try_duel() or sim.duel_opponent != opponent:
		check(false, "The same challenger must accept both trials.")
		return
	for tick in 400:
		sim.advance(0.05)
		if sim.next_duel_hit >= 0.0:
			break
	check(sim.hostile_to_hero(opponent), "The opponent must reach the starting pad.")
	sim.hero_point = opponent.point + Vector2.DOWN * 6.0
	var combat := sim.abilities
	var attack := Cultivation.ability_id(manual, Cultivation.AbilityType.ATTACK)
	var guard := Cultivation.ability_id(manual, Cultivation.AbilityType.DEFENCE)
	var spent := 0.0
	var unguarded := 0.0
	var time := 0.0
	var empowered := 0
	var enemy_cover := false
	var enemy_wave := false
	for tick in 900:
		if sim.duel_opponent == null:
			break
		var foe := sim.resident_fight(opponent).abilities
		enemy_cover = enemy_cover or foe.guard_ability == 1
		enemy_wave = enemy_wave or (foe.casting == 0 and foe.empowered_cast)
		if not combat.ability_in_progress():
			var ready := combat.guard_remaining <= 0.0 and combat.cooldown_remaining(guard) <= 0.0
			var incoming := foe.casting == 0 or not foe.projectiles.is_empty()
			var block := ready and (manual == 0 or incoming)
			var wait_for_cast := manual == 1 and ready and not incoming and combat.counter_remaining <= 0.0 and sim.next_duel_hit - sim.elapsed < 0.95
			if not wait_for_cast and sim.begin_ability(guard if block else attack, sim.hero_point.direction_to(opponent.point)):
				if combat.empowered_cast:
					empowered += 1
		if combat.casting >= 0 and combat.cast_remaining <= 0.05:
			spent += combat.cast_cost(sim.hero, combat.casting)
		if combat.guard_remaining <= 0.0:
			unguarded += 0.05
		time += 0.05
		sim.advance(0.05)
	print("Duel %s | time %.2f s | unguarded %.2f s | qi spent %.2f | powered casts %d | %s" % [Cultivation.MANUALS[manual].name, time, unguarded, spent, empowered, sim.hero_notice])
	check(sim.duel_opponent == null and sim.hero.hp >= 1.0 and opponent.health() >= 1.0 and (sim.hero.hp == 1.0 or opponent.health() == 1.0), "The duel ends without a death or a forfeit.")
	check(enemy_cover and enemy_wave, "The NPC must combine cover with discounted waves.")
	check(unguarded < time and empowered > 0 and spent > 0, "Both styles must activate their special effect in a real duel.")
