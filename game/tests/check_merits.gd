extends SceneTree

const Sim = preload("res://world_simulation.gd")
const Generator = preload("res://world_generator.gd")
const Conversation = preload("res://town_conversation.gd")
const Town = Sim.Town
const Task = Sim.Merits.Task
const Cultivation = Sim.Cultivation

var sim := Sim.new()
var failed := false

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: ", message)
		failed = true

func advance(seconds: float) -> void:
	for i in roundi(seconds * 8):
		sim.advance(0.125)

func _initialize() -> void:
	run.call_deferred()

func formation_rotation() -> void:
	var s := sim.society
	var sect := s.sect
	var apprentices: Array[Sim.TownResident] = []
	for i in 36:
		var pupil := s.new_traveler(Town.SECT_COURT)
		pupil.admission.joined = true
		pupil.admission.branch = Cultivation.BRANCHES[i % 3]
		sect.admit(pupil)
		apprentices.append(pupil)
		pupil.merits.accept(Task.COURT, 3)
	var visitor: Vector2 = Town.SECT_COURT + sect.FORMATION_SPOTS[0]
	var outer = apprentices.back()
	check(not outer.admission.on_mosaic(sect.station(outer, sect.Period.PRACTICE, visitor)), "Ordinary back row is outside the mosaic")
	for shift in 3:
		sect.plan_formation(8.0,visitor)
		var taken := {}
		for pupil in apprentices:
			pupil.point = sect.station(pupil, sect.Period.PRACTICE, visitor)
			check(not taken.has(pupil.point) and pupil.point.distance_to(visitor) > 0.85, "Distinct stations clear of hero")
			taken[pupil.point] = true
			pupil.meditating = true
			s.advance_disciple_merits(pupil, 20.0, 3)
	for pupil in apprentices:
		check(pupil.merits.earned == 20 and pupil.merits.task == -1, "Back rows can claim once and resume work")
	sect.plan_formation(13.0, visitor)
	check(sect.formation.is_empty(), "Release seats for the lesson")

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var mentor := sim.society.sect.find_member(&"mentor", Cultivation.FIRE)
	sim.hero_point = mentor.point + Vector2.DOWN
	check(not sim.take_sect_task(mentor, Task.COURT), "Guests cannot take tasks")
	check(sim.request_admission(mentor, Cultivation.FIRE), "Apply")
	sim.toggle_hero_meditation()
	advance(7)
	var legacy := sim.save_state()
	legacy.erase("merits")
	for person in legacy.region.society.people:
		person.erase("merits")
	check(sim.restore_state(legacy) and sim.admission.joined and sim.merits.earned == 0, "Legacy member starts at zero")
	mentor = sim.society.sect.find_member(&"mentor", Cultivation.FIRE)
	var student := sim.society.sect.find_member(&"disciple", Cultivation.FIRE)
	check(not sim.take_sect_task(student, Task.COURT), "Only officers give tasks")
	var menu := Conversation.new()
	root.add_child(menu)
	menu.simulation = sim
	check(menu.start(mentor), "Open dialogue")
	for action in [3, 0, 0, 0]:
		menu.choose(action)
	check(not menu.visible and sim.merits.task == Task.COURT, "Accept through dialogue")
	check(not sim.take_sect_task(mentor, Task.HERBS), "Only one active task")
	sim.hero_point = Town.SECT_COURT + Vector2.RIGHT * 8
	sim.toggle_hero_meditation()
	advance(2)
	check(sim.merits.progress == 0, "No court credit when away")
	sim.hero_point = Town.SECT_COURT
	advance(11)
	sim.stop_hero_meditation("")
	check(sim.restore_state(sim.save_state()) and sim.merits.progress == 11, "Partial practice survives save and interruption")
	sim.toggle_hero_meditation()
	advance(9)
	sim.stop_hero_meditation("")
	var elder := sim.society.sect.find_member(&"elder", Cultivation.VINE)
	check(not sim.turn_in_sect_task(elder), "No remote hand-in")
	sim.hero_point = elder.point
	check(menu.start(elder), "Cross-branch turn-in")
	menu.choose(3)
	menu.choose(0)
	check(sim.merits.balance == 20 and sim.merits.earned == 20 and not sim.turn_in_sect_task(elder), "Claim once")
	menu.dismiss()
	check(not sim.take_sect_task(elder, Task.COURT), "Daily lock")
	check(sim.redeem_medicine(elder, 1) and sim.medicines[1] == 1 and sim.merits.balance == 0, "Medicine added")
	check(not sim.redeem_medicine(elder, 0) and sim.merits.earned == 20, "No overspend or rank loss")
	check(sim.take_sect_task(elder, Task.PATROL), "Patrol")
	var ruin := sim.ruin_manual
	sim.hero_point = Town.RUINS
	advance(0.25)
	check(sim.ruin_manual == ruin and sim.merits.ready(sim.herbs), "Visit without looting")
	sim.hero_point = elder.point
	check(sim.turn_in_sect_task(elder) and sim.merits.balance == 30, "Report patrol")
	check(sim.take_sect_task(elder, Task.HERBS), "Herb delivery")
	sim.herbs = PackedInt32Array([1, 0, 2, 1])
	check(not sim.turn_in_sect_task(elder) and sim.herbs[0] == 1, "No partial hand-in")
	check(menu.start(elder), "Cancel through dialogue")
	for action in [3, 0, 1]:
		menu.choose(action)
	menu.dismiss()
	check(sim.merits.task == -1 and sim.take_sect_task(elder, Task.HERBS), "Retry after cancellation")
	sim.herbs[1] = 1
	check(sim.turn_in_sect_task(elder) and sim.herbs == PackedInt32Array([0, 0, 1, 1]), "Exact herb consumption")
	check(sim.merits.inner() and sim.merits.earned == 100 and sim.merits.balance == 80, "Promotion uses earned merits")
	check(sim.restore_state(sim.save_state()) and sim.merits.inner() and not sim.merits.available(Task.PATROL, 0), "Rank and locks persist")
	elder = sim.society.sect.find_member(&"elder", Cultivation.VINE)
	check(not sim.study_library_manual(elder, Cultivation.FIRE) and sim.merits.balance == 80, "No duplicate manual charge")
	check(menu.start(elder), "Library dialogue")
	for action in [3, 1, 2, 0]:
		menu.choose(action)
	check(sim.hero.manual_levels[Cultivation.STEEL] == 1 and sim.merits.balance == 0, "Study second branch")
	check(sim.admission.branch == Cultivation.FIRE and sim.hero.active_manual == Cultivation.FIRE, "Original branch preserved")
	menu.queue_free()
	var invalid := sim.save_state()
	invalid.merits.balance = 101
	check(not sim.restore_state(invalid) and sim.merits.balance == 0, "Invalid balance rejected atomically")
	sim.elapsed = Sim.SECONDS_PER_DAY
	check(sim.take_sect_task(elder, Task.PATROL), "Midnight resets completed tasks")
	student = sim.society.sect.find_member(&"disciple", Cultivation.FIRE)
	check(student.merits.earned == 20, "Autonomous pupil earned merits")
	for day in range(1, 5):
		sim.society.advance_disciple_merits(student, 20.0, day)
		sim.society.advance_disciple_merits(student, 20.0, day)
	check(student.merits.earned == 100 and student.role == "Внутренний ученик", "NPC promotion once per day")
	formation_rotation()
	if not failed:
		print("PASS: merit tasks, save migration, daily limits, rewards, library and promotions.")
	quit(1 if failed else 0)
