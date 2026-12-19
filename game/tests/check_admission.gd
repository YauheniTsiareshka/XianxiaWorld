extends SceneTree

const Sim = preload("res://world_simulation.gd")
const Generator = preload("res://world_generator.gd")
const Town = preload("res://region17_town.gd")
const Cultivation = preload("res://cultivation_state.gd")
const Conversation = preload("res://town_conversation.gd")
const Resident = preload("res://town_resident.gd")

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

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var initial := sim.save_state()
	initial.erase("admission")
	var dialogue := Conversation.new()
	root.add_child(dialogue)
	dialogue.simulation = sim
	for branch: int in Cultivation.BRANCHES:
		check(sim.restore_state(initial) and not sim.admission.joined, "Load a legacy visitor")
		var teacher := sim.society.sect.find_member(&"mentor", branch)
		check(not sim.request_admission(teacher, branch), "No remote admission")
		sim.hero_point = teacher.point + Vector2.DOWN
		sim.silver = 0
		sim.scrolls.fill(0)
		check(dialogue.start(teacher), "Speak to mentor")
		dialogue.choose(2)
		check(dialogue.choices.size() == 3, "All three branches available")
		dialogue.choose(Cultivation.BRANCHES.find(branch))
		check(not dialogue.visible and sim.admission.branch == branch and sim.admission.pending(), "Apply without equipment")
		sim.hero_point = Town.SECT_COURT
		sim.toggle_hero_meditation()
		advance(2)
		check(sim.admission.progress == 2, "Trial started")
		sim.stop_hero_meditation("")
		check(sim.admission.progress == 0 and not sim.admission.joined, "Interrupt")
		sim.toggle_hero_meditation()
		advance(2)
		check(sim.restore_state(sim.save_state()) and sim.admission.progress == 2, "Save during trial")
		advance(4)
		check(sim.admission.joined and not sim.hero_meditating and sim.hero.active_manual == branch, "Complete trial")
		check(sim.mentor_text().contains(teacher.person_name), "Correct mentor")
		check(sim.hero.knows_ability(sim.abilities.slotted[0]), "Initial skill")
		var head := sim.society.sect.find_member(&"sect_head")
		sim.hero_point = head.point
		check(not sim.request_admission(head, Cultivation.FIRE), "No second reward")
		sim.hero.learn_manual(0)
		sim.select_hero_manual(0)
		check(sim.restore_state(sim.save_state()) and sim.admission.joined and sim.admission.branch == branch, "Permanent membership")
		if branch == Cultivation.STEEL:
			advance(60)
			teacher = sim.society.sect.find_member(&"mentor", branch)
			sim.hero_point = teacher.point + Vector2.DOWN
			check(dialogue.start(teacher), "Talk to own mentor during class")
			dialogue.choose(2)
			var lesson := Cultivation.ability_id(branch, Cultivation.AbilityType.ATTACK)
			advance(2)
			check(sim.meditation_ability == lesson and sim.hero.ability_progress(lesson) > 0, "Study with mentor")
	dialogue.dismiss()
	check(sim.restore_state(initial), "Fresh town for northern trial")
	check_crimson_trial(dialogue)
	dialogue.queue_free()
	check(sim.restore_state(initial), "Fresh town")
	check_recruit()
	check_bandits()
	if not failed:
		print("PASS: open admission, interruption, mentors, NPC lessons, peaceful loot and migration.")
	quit(1 if failed else 0)

func northern_officer(office: StringName) -> Resident:
	for person in sim.residents:
		if person.office == office:
			return person
	return null

func check_crimson_trial(dialogue: Conversation) -> void:
	var head := northern_officer(&"crimson_head")
	var elder := northern_officer(&"crimson_elder")
	var lord := sim.society.office_holder(0, &"lord")
	sim.hero_point = lord.point
	check(sim.citizenship(lord, true), "Pledge before applying")
	sim.hero_point = elder.point
	check(not dialogue.start(elder) and not sim.request_admission(elder, Cultivation.CRIMSON), "An enemy cannot apply without leaving")
	sim.hero_point = lord.point
	check(sim.citizenship(lord, false), "Renounce citizenship")
	check(not sim.request_admission(head, Cultivation.CRIMSON), "No remote northern admission")
	sim.hero_point = elder.point
	check(not sim.request_admission(elder, Cultivation.FIRE), "No cross-school application")
	sim.silver = 0
	sim.scrolls.fill(0)
	check(dialogue.start(elder), "Elder accepts free applicants")
	dialogue.choose(0)
	dialogue.choose(0)
	check(not dialogue.visible and sim.admission.pending() and sim.admission.crimson(), "Apply through dialogue")
	sim.hero_point = Town.SECT_COURT
	sim.toggle_hero_meditation()
	advance(1)
	check(not sim.hero_meditating and sim.admission.progress == 0, "Only the northern courtyard counts")
	sim.hero_point = Town.CRIMSON_COURT
	sim.toggle_hero_meditation()
	advance(2)
	check(sim.admission.progress == 2, "Trial accepts a mortal without a manual")
	sim.stop_hero_meditation("")
	check(sim.admission.progress == 0, "Interrupted northern trial resets")
	sim.toggle_hero_meditation()
	advance(2)
	check(sim.restore_state(sim.save_state()) and sim.admission.progress == 2, "Resume on the star")
	advance(4)
	check(sim.admission.joined and sim.society.factions.hero == Sim.Factions.CRIMSON, "Northern membership")
	check(sim.hero.active_manual == Cultivation.CRIMSON and sim.hero.knows_ability(sim.abilities.slotted[0]), "Crimson manual and initial skill")
	check(sim.restore_state(sim.save_state()) and sim.society.factions.hero == Sim.Factions.CRIMSON, "Northern allegiance saved")
	head = northern_officer(&"crimson_head")
	check(not sim.hostile_to_hero(head) and sim.hostile_to_hero(sim.society.office_holder(0, &"lord")), "Relations reversed")
	var southern_head := sim.society.sect.find_member(&"sect_head")
	sim.hero_point = southern_head.point
	check(not sim.can_manage_merits(southern_head), "No Three Branches benefits")
	sim.hero_point = head.point
	check(not sim.request_admission(head, Cultivation.CRIMSON), "No duplicate rewards")
	check(sim.leave_sect(head) and sim.hero.manual_levels[Cultivation.CRIMSON] == 1, "Voluntary departure retains technique")
	var candidate := sim.society.new_traveler(Town.CRIMSON_COURT + Vector2(0, 20))
	candidate.silver = 0
	sim.society.add_person(candidate)
	check(sim.society.apply_to_sect(candidate, Cultivation.CRIMSON), "Mortal applies to northern sect")
	advance(35)
	check(candidate.admission.joined and candidate.faction == Town.CRIMSON_NAME and candidate.office == &"crimson_pupil", "NPC becomes a pupil")
	check(candidate.cultivation != null and candidate.cultivation.active_manual == Cultivation.CRIMSON and candidate.meditating, "Pupil resumes cultivation")
	check(sim.restore_state(sim.save_state()), "Save recruited northern NPC")

func check_recruit() -> void:
	var society := sim.society
	var person := society.new_traveler(Town.SECT_PATH[-2])
	person.silver = 0
	society.add_person(person)
	var name := person.person_name
	check(society.apply_to_sect(person, Cultivation.VINE), "Mortal without money may apply")
	advance(2)
	check(person.point != Town.SECT_PATH[-2] and not person.admission.joined, "Walk to court")
	check(sim.restore_state(sim.save_state()), "Save on the road")
	advance(110)
	person = sim.society.sect.members.get(name)
	check(person != null, "Applicant reached sect")
	if person == null:
		return
	check(person.office == &"disciple" and person.admission.joined and person.cultivation.active_manual == Cultivation.VINE, "New pupil joins branch")
	var skill := Cultivation.ability_id(Cultivation.VINE, Cultivation.AbilityType.ATTACK)
	check(person.cultivation.ability_progress(skill) > 0, "Group lesson")
	check(sim.restore_state(sim.save_state()) and sim.society.sect.members.has(name), "Restore expanded roster")
	sim.society.advance_day(2)
	check(sim.residents.any(func(p: Resident) -> bool: return p.admission.pending()), "An autonomous volunteer")

func check_bandits() -> void:
	var society := sim.society
	var band := {"name": "Проверка", "camp": Town.RUINS, "members": [], "raid_city": -1, "last_raid": -600.0, "split_rule": 0}
	society.bands.append(band)
	for i in 2:
		var thief := society.new_traveler(Town.RUINS + Vector2.RIGHT * i)
		society.add_person(thief)
		society.add_bandit(thief, band)
	var a: Resident = band.members[0]
	var b: Resident = band.members[1]
	for rule in 3:
		band.split_rule = rule
		a.silver = 0
		b.silver = 0
		var body := society.add_remains(a.point, "Путник", 100, a.scrolls, a.breakthrough_pills, a.medicines, a.herbs)
		society.share_loot(body, band)
		check(body.silver == 0 and a.silver == [50, 83, 73][rule] and a.silver + b.silver == 100, "Shares unchanged")
		check(a.rival == null and b.rival == null and not b.activity.contains("Спорит"), "Peaceful split")
	a.rival = b
	b.rival = a
	a.activity = "Дерётся из-за добычи"
	b.activity = "Спорит о разделе добычи"
	check(sim.restore_state(sim.save_state()), "Legacy dispute loaded")
	for thief: Resident in sim.society.bands[-1].members:
		check(thief.rival == null and thief.activity == "Делит добычу", "Dispute retired")
	var former: Resident = sim.society.bands[-1].members[0]
	check(sim.society.apply_to_sect(former, Cultivation.FIRE) and former not in sim.society.bands[-1].members, "An outlaw can leave the gang to apply")
