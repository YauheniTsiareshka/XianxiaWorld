extends SceneTree

const Cultivation = preload("res://cultivation_state.gd")
const Abilities = preload("res://hero_abilities.gd")

func _initialize() -> void:
	var failure := check()
	if not failure.is_empty():
		printerr("FAIL: ", failure)
		quit(1)
		return
	print("PASS: cultivation, manual ranks, movement mastery, automatic escape and training combat")
	quit()

func practitioner_without_qi_bonus() -> Cultivation:
	var student := Cultivation.new()
	student.traits.root = Cultivation.Traits.Root.ICE
	student.traits.gift = Cultivation.Traits.Gift.DEXTERITY
	return student

func check() -> String:
	var starting_stats := [Vector3i(560, 100, 36), Vector3i(20000, 3000, 1950), Vector3i(60000, 8900, 5800)]
	var growth := [Vector3i(700, 100, 64), Vector3i(1400, 150, 80), Vector3i(2100, 200, 95)]
	for rank in range(1, 31):
		var student := Cultivation.new(rank, 1.0, false)
		var expected: Vector3i = starting_stats[student.realm()] + growth[student.realm()] * (student.level() - 1)
		if student.max_qi() != expected.x or student.attack() != expected.y or student.absorption() != expected.z:
			return "Wrong base statistics at %s" % student.title()
		if rank == 20:
			student.learn_manual(1)
			student.manual_levels[1] = 20
			student.qi = 26300.0
			if not student.restore_state(student.save_state()) or student.qi != 26300.0 or student.absorption() != 2790:
				return "Previously accumulated qi and passive ice absorption must be preserved."
	var rounded := Cultivation.new()
	rounded.qi = 6.9
	rounded.hp = 1.1
	rounded.take_qi_damage(100.0)
	if rounded.qi != 0.0 or rounded.hp != 0.0:
		return "A lethal blow must leave exactly zero qi and health."
	var legacy := rounded.save_state()
	legacy.hp = -0.00000381469727
	legacy.qi = -0.00000014531781
	if not rounded.restore_state(legacy) or rounded.hp != 0.0 or rounded.qi != 0.0:
		return "Legacy float-rounding residues must load as zero resources."
	legacy.hp = -1.0
	if rounded.restore_state(legacy):
		return "Significantly negative save data must still be rejected."
	if Cultivation.MANUALS[0].abilities.size() != 2 or Cultivation.MANUALS[1].abilities.size() != 3 or Cultivation.MANUALS[2].abilities.size() != 4:
		return "The rank of a manual must define its ability set."
	var rank_failure := check_manual_ranks_and_teleports()
	if not rank_failure.is_empty():
		return rank_failure
	var test_practitioner := practitioner_without_qi_bonus()
	test_practitioner.practice(0.5, 1.0)
	if not is_equal_approx(test_practitioner.manual_progress[0], 24.0 * 0.70 * 1.01 * 0.5):
		return "Base cultivation speed must be thirty percent lower before bonuses."
	var boosted := practitioner_without_qi_bonus()
	boosted.practice(0.5, 1.0, 0.70, 0.20)
	if not is_equal_approx(boosted.manual_progress[0], test_practitioner.manual_progress[0] * 1.90):
		return "Terrain and artifact bonuses must add before multiplying by insight."
	var hero := practitioner_without_qi_bonus()
	if hero.max_hp() != 108.0 or hero.attack() != 100.0 or hero.absorption() != 36.0 or hero.max_qi() != 560.0:
		return "Qi Gathering level 1 must match the starting cultivation statistics."
	hero.qi = 0.0
	var days := 30.0 / (24.0 * Cultivation.BASE_CULTIVATION_SPEED * 1.01)
	hero.practice(days, 1.0)
	if hero.rank != 2 or hero.manual_levels[0] != 2 or hero.max_qi() != 1260.0:
		return "Thirty points of knowledge must raise the starter manual and the personal level."
	if not is_equal_approx(hero.qi, days * 0.4 * 560.0):
		return "Recovery before leveling must use the previous qi maximum."

	hero = Cultivation.new(10)
	hero.manual_levels[Cultivation.STEEL] = 10
	hero.select_manual(Cultivation.STEEL)
	hero.practice(7.0, 1.0)
	if not hero.ready_for_pill() or hero.can_break_through() or not hero.can_break_through(false):
		return "Only the independent route is available without a pill."
	hero.pills[0] = 1
	if hero.attempt_breakthrough(0.75, 0.0) != Cultivation.Transition.FAILED:
		return "The first ordinary pill must have a 50 percent chance."
	if hero.pills[0] != 0 or hero.breakthrough != 0.0 or not is_equal_approx(hero.chance(), 0.6):
		return "Failure must spend the pill, reset progress and raise the next attempt's chance."
	hero.practice(7.0, 1.0)
	hero.pills[0] = 1
	hero.qi = 1000.0
	if hero.attempt_breakthrough(0.59, 0.0) != Cultivation.Transition.SUCCEEDED:
		return "A failed first attempt must improve the next ordinary pill's chance."
	if hero.rank != 11 or hero.qi != 1000.0 or hero.manual_levels[0] != 10 or hero.max_hp() != 268.0:
		return "Moving to Foundation must preserve existing knowledge and absolute qi."
	if not hero.learn_manual(1):
		return "The cultivator must be able to learn another manual."
	hero.select_manual(1)
	hero.practice(1.0, 1.0)
	if hero.rank != 11 or hero.manual_levels[1] < 2:
		return "A new manual must catch up independently from the personal level."

	var veteran := Cultivation.new(20)
	veteran.manual_levels[2] = 20
	veteran.select_manual(2)
	veteran.practice(5.0, 1.0)
	if veteran.ready_for_pill():
		return "Five days of practice must no longer fill the Core threshold."
	veteran.practice(45.0, 1.0)
	veteran.pills[1] = 1
	veteran.attempt_breakthrough(0.8, 0.1)
	if not veteran.injured or not is_equal_approx(veteran.max_qi(), 32600.0 * 0.45):
		return "A failed Core breakthrough can leave a heavy injury and a reduced reserve."
	veteran.qi = 0.0
	veteran.practice(1.0, 1.0)
	if veteran.qi <= 0.0 or veteran.breakthrough != 0.0:
		return "An injured cultivator must recover qi without gaining knowledge or breakthrough progress."
	var student := Cultivation.new()
	if not student.has_method("ability_mastery"):
		return "An opened ability must have its own tracked mastery."
	var initial_cost: float = student.ability_cost(0)
	if student.ability_mastery(0) != 1 or student.ability_mastery(1) != 0:
		return "The starter attack begins at mastery one and the defense remains locked."
	student.train_ability(1, 200.0)
	student.train_ability(0, 20.0)
	if student.ability_mastery(0) <= 1 or student.ability_cost(0) >= initial_cost or student.rank != 1 or student.manual_levels[0] != 1:
		return "Training an ability must improve its casting without raising the rank or manual level."
	student.manual_levels[0] = 5
	if student.ability_mastery(1) != 1:
		return "Experience offered while an ability is locked must not be stored."
	student.qi = 0.0
	student.injured = true
	student.practice_ability(1, 2.0, 1.0)
	if student.qi <= 0.0 or student.ability_mastery(1) != 1:
		return "An injured hero still recovers qi while meditating but cannot gain mastery."
	student.injured = false
	student.practice_ability(1, 2.0, 1.0)
	if student.ability_mastery(1) <= 1 or student.manual_progress[0] != 0.0:
		return "Focused meditation must train the chosen ability and leave manual progress untouched."
	student.train_ability(0, 100000.0)
	if student.ability_mastery(0) != Cultivation.MAX_ABILITY_MASTERY or student.ability_progress(0) != 0.0:
		return "Mastery must stop at its cap and discard excess progress."
	var trained := Cultivation.new(5)
	var combat := Abilities.new()
	var point := Abilities.TARGET_POINT + Vector2(4, 0)
	var far := point + Vector2(50, 0)
	if not combat.begin(trained, 0, far, false, Vector2.LEFT).is_empty():
		return "Qi Wave must accept a direction with no target available."
	var initial_qi := trained.qi
	combat.advance(1.3, trained, far, false)
	if combat.target_hp != Abilities.TARGET_HP or not combat.projectiles.is_empty() or trained.qi >= initial_qi:
		return "A wave cast away from the target must cost qi and end at maximum range."
	combat.begin(trained, 0, point, true, Vector2.LEFT)
	if combat.fire_basic_attack(trained, point, Vector2.LEFT, true):
		return "A basic attack must be blocked during ability preparation."
	combat.advance(0.8, trained, point, true)
	if combat.target_hp != Abilities.TARGET_HP or combat.projectiles.is_empty():
		return "Damage must wait for the wave to reach the target."
	if combat.fire_basic_attack(trained, point, Vector2.LEFT, true):
		return "A basic attack must stay blocked until the wave finishes."
	combat.advance(0.2, trained, point, true)
	if combat.target_hp > 0.0 or combat.response_remaining <= 0.0:
		return "The target must still pulse when an attack depletes it, so higher-level heroes can practice defense."
	combat.begin(trained, 1, point, true)
	var before := trained.qi
	combat.advance(1.1, trained, point, true)
	var expected := trained.ability_cost(1) + 60.0
	if not combat.hit_hero or not is_equal_approx(before - trained.qi, expected):
		return "A defense prepared before the target pulse must absorb it even within one update at level five."
	combat.advance(5.0, trained, point, true)
	if combat.guard_bonus != 0.0 or combat.target_hp != Abilities.TARGET_HP:
		return "The guard must expire and the depleted training target must reset."
	if not combat.projectiles.is_empty() or not combat.fire_basic_attack(trained, point, Vector2.LEFT, true):
		return "A blocked basic attack must not be queued or start a cooldown."
	combat = Abilities.new()
	combat.begin(trained, 1, point, true)
	combat.advance(0.35, trained, point, true)
	if combat.guard_remaining <= 0.0 or not combat.fire_basic_attack(trained, point, Vector2.LEFT, true):
		return "An already applied guard must not block basic attacks."
	var ice_caster := Cultivation.new(11)
	var ice_id := Cultivation.ICE_NEEDLE
	combat = Abilities.new()
	if not combat.begin(ice_caster, ice_id, point, true).is_empty():
		return "An unlocked Ice Needle must target the training dummy."
	var ice_qi := ice_caster.qi
	var prepare := ice_caster.ability_prepare_time(ice_id)
	combat.advance(prepare - 0.01, ice_caster, point, true)
	if combat.target_hp != Abilities.TARGET_HP or ice_caster.qi != ice_qi:
		return "The new Ice Needle animation must preserve cast timing."
	combat.advance(0.02, ice_caster, point, true)
	if combat.target_hp >= Abilities.TARGET_HP or not is_equal_approx(ice_qi - ice_caster.qi, ice_caster.ability_cost(ice_id)):
		return "Ice Needle must preserve one hit and its qi cost."
	if combat.beam_remaining > 0.0 or combat.ice_impact_remaining <= 0.0:
		return "Ice Needle should have a dedicated hit effect instead of starting the beam animation."
	if combat.fire_basic_attack(ice_caster, point, Vector2.LEFT, true):
		return "A basic attack must be blocked through the Ice Needle impact."
	var marksman := Cultivation.new(30)
	combat = Abilities.new()
	var distant := Abilities.TARGET_POINT + Vector2(12, 0)
	if not combat.fire_basic_attack(marksman, distant, Vector2.LEFT, true):
		return "A basic shot must launch without requiring a target in range."
	var flight := 9.9 / Abilities.BASIC_ATTACK_SPEED
	combat.advance(flight, marksman, distant, true)
	if combat.projectiles.size() != 1 or combat.projectiles[0].position().distance_to(combat.projectiles[0].origin) < 9.89:
		return "The basic projectile must travel just under ten meters before expiring."
	combat.advance(0.99 - flight, marksman, distant, true)
	if combat.target_hp != Abilities.TARGET_HP or not combat.projectiles.is_empty():
		return "The basic projectile must expire at ten meters and leave a more distant target unharmed."
	if combat.fire_basic_attack(marksman, distant, Vector2.LEFT, true):
		return "A high-rank hero must still wait the full one-second basic attack cooldown."
	combat.advance(0.01, marksman, distant, true)
	if not combat.fire_basic_attack(marksman, distant, Vector2.LEFT, true):
		return "The basic attack must be available again one second after firing."
	return ""

func check_manual_ranks_and_teleports() -> String:
	var hero := Cultivation.new(30)
	for id in Cultivation.ABILITY_LAYOUT.size():
		var manual := Cultivation.ability_manual(id)
		var threshold: int = Cultivation.unlock_at(id)
		hero.manual_levels[manual] = threshold - 1
		if hero.knows_ability(id):
			return "High personal rank must not open an ability before its own manual reaches the threshold."
		hero.manual_levels[manual] = threshold
		if not hero.knows_ability(id):
			return "An ability must open as soon as its manual reaches the exact threshold."
	var move := Cultivation.WATER_MOVEMENT
	var cast_time := hero.ability_prepare_time(move)
	var cost := hero.ability_cost(move)
	var recovery := hero.ability_cooldown(move)
	if hero.ability_range(move) != 20.0:
		return "Movement must start at twenty meters."
	hero.train_ability(move, 160.0)
	if hero.ability_range(move) <= 20.0 or hero.ability_prepare_time(move) >= cast_time or hero.ability_cost(move) >= cost or hero.ability_cooldown(move) >= recovery:
		return "Movement mastery must improve range, cast time, qi cost and cooldown."
	var combat := Abilities.new()
	var point := Abilities.TARGET_POINT + Vector2.UP * 5.0
	var escape := Cultivation.WATER_ESCAPE
	var clear_landing := func(from: Vector2, direction: Vector2, reach: float) -> Vector2:
		return from + direction * reach
	combat.assign_slot(hero, 1, escape)
	if combat.slotted[1] >= 0 or combat.begin(hero, escape, point, true).is_empty():
		return "Escape must be automatic and excluded from active slots."
	var blocked := func(_from: Vector2, _direction: Vector2, _reach: float) -> Vector2:
		return Vector2.INF
	var qi := hero.qi
	combat.begin(hero, move, point, true, Vector2.UP)
	combat.advance(hero.ability_prepare_time(move), hero, point, true, blocked)
	if combat.teleport_destination.is_finite() or combat.cooldown_remaining(move) != 0.0 or hero.qi != qi:
		return "A blocked landing must leave the hero, qi and cooldown untouched."
	hero.qi = 0.0
	hero.hp = hero.max_hp() * 0.26
	combat.response_remaining = 0.1
	combat.advance(0.1, hero, point, true, clear_landing)
	if combat.teleport_destination != point + Vector2.UP * 24.0 or combat.cooldown_remaining(escape) != 30.0:
		return "A hit crossing the health threshold must move the hero away from danger and start a fixed cooldown."
	hero.hp = hero.max_hp() * 0.26
	combat.response_remaining = 0.1
	combat.advance(0.1, hero, point, true, clear_landing)
	if combat.teleport_destination.is_finite():
		return "An escape cannot trigger again during its cooldown."
	return ""
