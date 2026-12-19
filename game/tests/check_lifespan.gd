extends SceneTree

const Generator = preload("res://world_generator.gd")
const Sim = preload("res://world_simulation.gd")
const View = preload("res://world_view.gd")
const Life = Sim.Life
const C = Sim.Cultivation
const Resident = Sim.TownResident
const Inspection = preload("res://target_inspection.gd")
const Scroll = preload("res://wanderer_scroll.gd")
const DAY := Sim.SECONDS_PER_DAY
const YEAR := Life.YEAR
var failed := false

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL: ", message)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var sim := Sim.new()
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var initial := sim.save_state()
	check(sim.hero_life.age(0) == 16 and sim.hero_life.age(59) == 16 and sim.hero_life.age(60) == 17, "Age at the new year")
	check(sim.hero_life.years(sim.hero) in range(70, 91), "Mortal hero before learning a manual")
	sim.hero.learn_manual(0)
	check(sim.hero_life.years(sim.hero) == 120, "First manual grants Qi longevity")
	for i in 5:
		var c := C.new(1 + i * 10)
		check(sim.hero_life.years(c) == Life.LIMITS[i], "Realm cap")
		c.select_manual(0)
		check(sim.hero_life.years(c) == Life.LIMITS[i], "Changing books never shortens life")
	var dates := {}
	for p in sim.residents:
		dates[p.life.birth_day] = true
		check(p.life.age(0) >= 16 and p.life.last_day(p.cultivation) > 0, "A living adult")
	check(dates.size() > 20, "Different birthdays")
	var legacy := initial.duplicate(true)
	legacy.erase("hero_life")
	for p in legacy.region.society.people:
		p.erase("life")
	for a in legacy.distant.values():
		a.erase("lifetimes")
	check(sim.restore_state(legacy), "Pre-age campaign")
	check(sim.restore_state(initial), "Initial snapshot")
	var corrupt := initial.duplicate(true)
	corrupt.region.society.people[0].life.birth_day = 1
	check(not sim.restore_state(corrupt), "No future births")
	check(sim.restore_state(initial), "Restore after invalid input")
	test_residents(sim)
	check(sim.restore_state(initial), "Reset before hero checks")
	test_hero(sim)
	check(sim.restore_state(initial), "Reset before calendar checks")
	test_regions(sim)
	check(sim.restore_state(initial), "Reset before skip checks")
	test_skip(sim)
	if not failed:
		print("PASS: aging, lifespan by stage, breakthroughs, vacancy, death, save, UI, distant population and time skip")
	quit(1 if failed else 0)

func test_residents(sim: Sim) -> void:
	var s := sim.society
	var lord := s.office_holder(0, &"lord")
	var successor := Resident.new("Преемник", "Горожанин", "", sim.town.portals[0], 0)
	successor.home_city = 0
	successor.task = &"idle"
	s.add_person(successor)
	var id := s.all_people.find(lord)
	lord.life.birth_day = 1 - lord.life.years(lord.cultivation) * YEAR
	var elder := Resident.new("Старый путник", "Путник", "", sim.town.portals[0], 0)
	s.add_person(elder)
	elder.life.birth_day = 1 - elder.life.mortal_years * YEAR
	var traveler_id := s.all_people.find(elder)
	var saved := sim.save_state()
	check(sim.restore_state(saved), "Load the day before death")
	s = sim.society
	lord = s.all_people[id]
	elder = s.all_people[traveler_id]
	sim.elapsed = DAY - 0.1
	sim.advance(0.05)
	check(lord.alive and elder.alive, "Not before midnight")
	sim.advance(0.1)
	check(not lord.alive and not elder.alive and lord.life.death_day == 1, "Death at the lifespan cap")
	check(lord.life.age(800) == lord.life.years(lord.cultivation), "Age freezes at death")
	check(not s.living.has(lord) and not s.living.has(elder) and s.office_holder(0, &"lord") != null, "Reassign the office")
	check(s.remains.filter(func(body): return body.name == lord.person_name).size() == 1, "One body for the former lord")
	check(sim.world_events.any(func(text): return text.contains("старости")), "Natural cause in chronicle")
	check(sim.restore_state(sim.save_state()), "Save dead residents and the successor")
	check(sim.society.all_people[id].life.death_day == 1, "Keep date of death")
	check(sim.society.lord_died_of_age(0) and not sim.society.lord_died_of_age(1), "Succession can retry in the right city after loading")

func test_hero(sim: Sim) -> void:
	sim.hero = C.new(10)
	sim.hero.manual_levels[1] = 10
	sim.hero.select_manual(1)
	sim.hero_life.birth_day = 1 - 120 * YEAR
	sim.elapsed = DAY - 2
	sim.hero.breakthrough = C.BREAKTHROUGH_TARGET
	sim.hero.pills[0] = 1
	sim.hero.failed_attempts = 5
	check(sim.hero.begin_breakthrough(sim.elapsed, true), "Guaranteed attempt before last midnight")
	sim.advance(2.1)
	check(not sim.life_ended() and sim.hero.rank == 11 and sim.hero_life.age(1) == 120, "Breakthrough keeps elapsed years")
	check(sim.hero_life.last_day(sim.hero) - 1 == 130 * YEAR, "Only remaining years are granted")
	var scroll := Scroll.new()
	scroll.simulation = sim
	root.add_child(scroll)
	scroll.show_page(Scroll.Page.ATTRIBUTES)
	check(scroll.lifespan_text.text.contains("120 лет") and scroll.lifespan_text.text.contains("250 лет") and scroll.lifespan_text.text.contains("130 лет"), "Hero age and time left")
	scroll.free()
	var panel := {"label": "Учитель", "life": "Предел · 250 лет", "age": "120 лет", "rank": 11}
	check(Inspection.lines_for(panel, 11).has(panel.life) and not Inspection.lines_for(panel, 1).has(panel.life), "Respect hidden stages")
	sim.hero_life.birth_day = 3 - 250 * YEAR
	sim.elapsed = 2 * DAY - 0.1
	sim.advance(0.2)
	check(sim.hero_notice.contains("1 дн."), "One day warning")
	sim.elapsed = 3 * DAY - 0.5
	sim.recover_hero_at = sim.elapsed + 8.0
	sim.advance(5.0)
	check(sim.life_ended() and sim.elapsed == 3 * DAY and sim.hero.hp == 0 and sim.recover_hero_at < 0, "No combat resurrection")
	sim.advance(20.0)
	check(sim.elapsed == 3 * DAY and sim.hero.hp == 0, "Terminal state")

func test_regions(sim: Sim) -> void:
	var d := sim.distant
	var a: Dictionary = d.areas[2]
	var population: int = a.people
	var pupils: int = a.pupils
	var old: Vector3i = a.lifetimes.pop_back()
	a.lifetimes.append(Vector3i(1, old.y + 1 - old.x, old.z))
	d.refresh_deadline()
	d.advance(1.0)
	check(a.people == population - 1 and a.pupils == pupils - int(old.z >= 0), "Age at a remote deadline")
	var copy := Sim.Distant.new()
	copy.setup(sim.region_layout, int(sim.seed), 1.0, DAY, 17, sim.provinces.keys())
	check(copy.restore(d.areas, 1.0) and copy.areas[2].people == a.people, "No regeneration at load")

func test_skip(sim: Sim) -> void:
	var view := View.new()
	view.save_directory = OS.get_temp_dir().path_join("xianxia-lifespan-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	view.simulation = sim
	root.add_child(view)
	view.persistence_enabled = true
	view.session_started = true
	view.title_menu.hide()
	sim.hero_life.birth_day = 1 - sim.hero_life.years(sim.hero) * YEAR
	sim.elapsed = DAY - 0.05
	var path := View.GameSave.path_for(view.save_directory, view.source_path, view.seed_text)
	check(view.save_game() and FileAccess.file_exists(path), "Save while the hero is alive")
	var before := FileAccess.get_sha256(path)
	view.start_day_skip()
	view.advance_day_skip()
	check(sim.life_ended() and view.skip_until == -1.0 and view.campaign_paused and view.life_summary.visible, "Stop skipping and display ending")
	check(view.save_game() and FileAccess.get_sha256(path) == before, "Keep the last living save")
	var directory := view.save_directory
	view.free()
	check(sim.restore_state(View.GameSave.read(path)) and not sim.life_ended(), "Resume the living hero after exiting")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(directory)
