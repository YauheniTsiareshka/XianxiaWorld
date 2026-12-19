extends SceneTree

const Sim = preload("res://world_simulation.gd")
const Generator = preload("res://world_generator.gd")
const Cultivation = preload("res://cultivation_state.gd")
const Injury = Cultivation.Injury
const DAY := Sim.SECONDS_PER_DAY

var failed := false

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: ", message)
		failed = true

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	check_practice()
	check_breakthrough()
	check_region()
	if not failed:
		print("PASS: light and heavy wounds, time, meditation, medicine, healer, combat, NPCs and saves.")
	quit(1 if failed else 0)

func check_practice() -> void:
	for severity in [Injury.Severity.LIGHT, Injury.Severity.HEAVY]:
		var sim := Sim.new()
		var hero := sim.hero
		hero.learn_manual(0)
		var full := hero.max_qi()
		hero.qi = 0.0
		hero.injury.suffer(severity)
		var light: bool = severity == Injury.Severity.LIGHT
		check(is_equal_approx(hero.max_qi(), full * (0.75 if light else 0.45)), "Reserve penalty")
		sim.start_practice(-1)
		sim.advance(0.25 * DAY)
		check(hero.injured and hero.qi > 0.0 and hero.manual_progress[0] == 0.0, "Recovery without knowledge")
		var saved := hero.save_state()
		var restored := Cultivation.new()
		check(restored.restore_state(saved) and restored.injury.save_state() == hero.injury.save_state(), "Remaining time saved")
		saved.injury.days_left = -1.0
		check(not restored.restore_state(saved), "Reject a negative duration")
		sim.advance(0.25 * DAY)
		check(hero.injured != light and hero.manual_progress[0] == 0.0, "Only light heals at twelve hours")
		sim.advance(1.0)
		check((hero.manual_progress[0] > 0.0) == light, "Only healed meditator learns")
		if not light:
			sim.advance(2 * DAY)
			check(hero.injured, "No timeout for heavy injury")
			sim.medicines[0] = 1
			sim.medicines[1] = 1
			hero.qi = 0
			check(sim.consume_medicine(1) and hero.injured, "Qi medicine is not treatment")
			check(sim.consume_medicine(0) and not hero.injured and sim.medicines[0] == 0, "Treatment even at full health")
			sim.advance(1.0)
			check(hero.manual_progress[0] > 0.0 and hero.max_qi() == full, "Practice resumes after treatment")
		else:
			hero.injury.suffer(Injury.Severity.LIGHT)
			sim.medicines[2] = 1
			check(sim.consume_medicine(2) and not hero.injured, "Strong medicine shortens light recovery")

func check_breakthrough() -> void:
	for roll in [0.10, 0.25, 0.40]:
		var veteran := Cultivation.new(20)
		veteran.manual_levels[2] = 20
		veteran.select_manual(2)
		veteran.practice(50.0, 1.0)
		veteran.pills[1] = 1
		veteran.attempt_breakthrough(0.99, roll)
		var expected := Injury.Severity.HEAVY if roll < 0.15 else (Injury.Severity.LIGHT if roll < 0.35 else Injury.Severity.NONE)
		check(veteran.injury.severity == expected and veteran.qi <= veteran.max_qi(), "Breakthrough severity and qi clamp")
		var legacy := veteran.save_state()
		legacy.erase("injury")
		var restored := Cultivation.new()
		check(restored.restore_state(legacy) and restored.injured == veteran.injured and restored.injury.days_left == 0.0, "Old injury remains treatable")
		veteran.injury.heal()
		check(veteran.breakthrough == 0.0 and veteran.pills[1] == 0 and veteran.failed_attempts == 1, "Treatment never refunds failed attempt")

func check_region() -> void:
	var sim := Sim.new()
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	sim.hero.learn_manual(0)
	var source := sim.hero_point + Vector2.UP
	sim.receive_region_hit(50.0, source)
	check(not sim.hero.injured, "Damage to qi alone")
	sim.hero.qi = 0.0
	sim.receive_region_hit(50000.0, source, false, true)
	check(not sim.hero.injured, "Sparring is safe")
	sim.hero.hp = sim.hero.max_hp()
	var hit := sim.hero.max_hp() * 0.4 + sim.hero.absorption()
	sim.receive_region_hit(hit, source)
	check(sim.hero.injury.severity == Injury.Severity.LIGHT, "Combat light wound")
	sim.receive_region_hit(hit, source)
	check(sim.hero.injury.severity == Injury.Severity.HEAVY, "Combat escalation")
	var person := sim.society.new_traveler(sim.town.portals[0])
	sim.society.add_person(person)
	sim.society.damage_person(person, person.health() * 0.4)
	check(person.injury().severity == Injury.Severity.LIGHT, "Mortal injury")
	check(sim.restore_state(sim.save_state()), "Regional injury save")
	person = sim.society.all_people.back()
	person.begin_cultivation(0)
	check(person.cultivation.injured and person.cultivation.qi <= person.cultivation.max_qi(), "Promotion retains injury")
	person.medicines[0] = 1
	sim.society.use_remedy(person)
	check(not person.cultivation.injured and person.medicines[0] == 0, "NPC treatment")
	sim.heal_hero()
	check(sim.hero.injured, "No remote healing")
	sim.hero_point = sim.society.office_holder(0, &"alchemist").point
	sim.heal_hero()
	check(not sim.hero.injured, "Local healer")
