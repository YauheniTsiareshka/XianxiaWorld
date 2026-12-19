extends SceneTree

const Sim = preload("res://world_simulation.gd")
const Generator = preload("res://world_generator.gd")
const Town = preload("res://region17_town.gd")
const Resident = preload("res://town_resident.gd")
const Cultivation = preload("res://cultivation_state.gd")
const Conversation = preload("res://town_conversation.gd")

var sim := Sim.new()
var failed := false

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL: ", message)

func members() -> Array[Resident]:
	return sim.residents.filter(func(p: Resident) -> bool: return p.faction == Town.SECT_NAME)

func advance(seconds: float, speaker: Resident = null) -> void:
	for i in roundi(seconds * 8):
		sim.advance(0.125, speaker)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	if members().size() != 11:
		printerr("FAIL: expected the head, smith and three full branches.")
		quit(1)
		return
	var initial := sim.save_state()
	var students := {}
	var teachers := {}
	var roles := {}
	var dialogue := Conversation.new()
	dialogue.simulation = sim
	root.add_child(dialogue)
	advance(2)
	for p in members():
		check(p.home_city == -1 and p.room == -1 and p.meditating and sim.is_regional_land(p.point), "Morning practice for " + p.person_name)
		var manual := p.cultivation.active_manual
		check((manual == Cultivation.FORGING if p.office == &"smith" else manual in Cultivation.BRANCHES) and p.cultivation.manual_progress[manual] > 0, "Manual progress away from the player.")
		roles[p.office] = roles.get(p.office, 0) + 1
		if p.office == &"disciple":
			students[manual] = p
		if p.office == &"mentor":
			teachers[manual] = p
		check(dialogue.start(p) and dialogue.choices.size() >= 2, "Individual conversation for " + p.person_name)
		dialogue.dismiss()
	check(roles == {&"sect_head": 1, &"elder": 3, &"mentor": 3, &"disciple": 3, &"smith": 1}, "Hierarchy")
	check(students.size() == 3 and teachers.size() == 3, "All three branches must teach.")
	sim.hero_point = Town.SECT_COURT
	advance(66)
	for m in Cultivation.BRANCHES:
		var pupil: Resident = students[m]
		var teacher: Resident = teachers[m]
		var id := Cultivation.ability_id(m, 0)
		check(pupil.point.distance_to(teacher.point) < 3 and pupil.cultivation.ability_progress(id) > 0, "Pair lesson " + pupil.person_name)
		check(teacher.person_name in pupil.activity and pupil.person_name in teacher.activity, "Both partners see the lesson.")
	check(sim.society.sect.active_lessons.size() == 3, "All three lessons are visible.")
	sim.hero_point = Vector2(Town.SPAWN)
	var mentor: Resident = teachers[Cultivation.FIRE]
	var student: Resident = students[Cultivation.FIRE]
	var attack := Cultivation.ability_id(Cultivation.FIRE, 0)
	var points := student.cultivation.ability_progress(attack)
	advance(4, mentor)
	check(is_equal_approx(points, student.cultivation.ability_progress(attack)), "No training while the mentor is busy.")
	check(sim.society.sect.active_lessons.size() == 2, "Interrupt only the occupied branch.")
	advance(3)
	check(student.cultivation.ability_progress(attack) > points, "Resume after conversation.")
	var place := student.point
	var lesson := sim.save_state()
	check(sim.restore_state(lesson) and members().size() == 11, "Save and restore during class.")
	advance(90)
	for p in members():
		if p.person_name == student.person_name:
			check(p.point.distance_to(place) > 1.0 and not p.meditating, "Walk to afternoon duty.")
		check(not Town.SECT_HALL.has_point(p.point), "Stay outside the solid hall.")
	advance(100)
	for p in members():
		check(p.meditating, "Return to evening practice " + p.person_name)
	advance(80)
	for p in members():
		check(not p.meditating and p.path.is_empty() and p.activity == "Отдыхает у зала", "Night rest for " + p.person_name)
	# Check the morning routine before the 07:00 window for expeditions.
	advance(227)
	for p in members():
		check(p.meditating and p.cultivation.manual_progress[p.cultivation.active_manual] > 1, "Resume after night " + p.person_name)
	check(sim.restore_state(initial), "Restore the morning.")
	for p in members():
		if p.person_name == mentor.person_name:
			sim.society.damage_person(p, 1e8)
	check(sim.restore_state(sim.save_state()) and members().size() == 10, "A deceased mentor stays dead.")
	advance(70)
	for p in members():
		if p.person_name == student.person_name:
			check(p.cultivation.ability_progress(attack) == 0, "No phantom mentor.")
	sim.clear_combat_visuals()
	if not failed:
		print("PASS: sect hierarchy, conversations, paired practice, daily movement and persistence.")
	quit(1 if failed else 0)
