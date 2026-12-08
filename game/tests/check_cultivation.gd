extends SceneTree

const Cultivation = preload("res://cultivation_state.gd")

func _initialize() -> void:
	var failure := check()
	if not failure.is_empty():
		printerr("FAIL: ", failure)
		quit(1)
		return
	print("PASS: personal and manual levels, segmented qi recovery, pill consumption, retry chances and injury")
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
	return ""
