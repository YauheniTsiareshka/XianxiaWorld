extends SceneTree

const Cultivation = preload("res://cultivation_state.gd")
const Abilities = preload("res://hero_abilities.gd")

func _initialize() -> void:
	var failure := check()
	if not failure.is_empty():
		printerr("FAIL: ", failure)
		quit(1)
		return
	print("PASS: cultivation, qi recovery, breakthroughs, independent mastery and training combat")
	quit()

func check() -> String:
	var hero := Cultivation.new()
	if hero.max_hp() != 108.0 or hero.attack() != 100.0 or hero.absorption() != 65.0 or hero.max_qi() != 560.0:
		return "Qi Gathering level 1 must match the starting cultivation statistics."
	hero.qi = 0.0
	var days := 30.0 / (24.0 * 1.01)
	hero.practice(days, 1.0)
	if hero.rank != 2 or hero.manual_levels[0] != 2 or hero.max_qi() != 1260.0:
		return "Thirty points of knowledge must raise the starter manual and the personal level."
	if not is_equal_approx(hero.qi, days * 0.4 * 560.0):
		return "Recovery before leveling must use the previous qi maximum."

	hero = Cultivation.new(10)
	hero.practice(5.0, 1.0)
	if not hero.ready_for_pill() or hero.can_break_through():
		return "A ready cultivator still needs a pill of the next stage."
	hero.pills[0] = 1
	if hero.attempt_breakthrough(0.75, 0.0) != Cultivation.Transition.FAILED:
		return "The first ordinary pill must have a 50 percent chance."
	if hero.pills[0] != 0 or hero.breakthrough != 0.0 or not is_equal_approx(hero.chance(), 0.6):
		return "Failure must spend the pill, reset progress and raise the next attempt's chance."
	hero.practice(5.0, 1.0)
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
	veteran.practice(5.0, 1.0)
	veteran.pills[1] = 1
	veteran.attempt_breakthrough(0.8, 0.1)
	if not veteran.injured or not is_equal_approx(veteran.max_qi(), 26300.0 * 0.45):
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
	if combat.begin(trained, 0, point + Vector2(50, 0), true).is_empty():
		return "An attack must reject an out-of-range target."
	combat.begin(trained, 0, point, true)
	combat.advance(0.7, trained, point, true)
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
	return ""
