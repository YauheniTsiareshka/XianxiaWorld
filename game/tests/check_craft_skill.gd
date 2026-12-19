extends "res://tests/check_hundred_days.gd"

const C = Sim.Cultivation
const W = Sim.Society.Workshops

func run() -> void:
	var c := C.new(21)
	c.learn_manual(C.FORGING)
	c.learn_manual(C.ALCHEMY)
	c.alchemy.learn(0)
	check(c.forging.skill == 1 and W.chance(c,0) == 63 and c.alchemy.chance(0,1) == 62,"two novices")
	check(not c.forging.resolve(1,1,63) and c.forging.experience == 0,"roll equals chance")
	for i in 3:
		check(c.forging.resolve(1,1,62),"last successful roll")
	check(c.forging.skill == 2 and W.chance(c,0) == 64 and c.alchemy.skill == 0,"separate skills")
	check(W.chance(c,1) == 0,"grade II minimum")
	c.manual_levels[C.FORGING] = 5
	check(W.chance(c,1) == 52 and W.chance(c,0) == 72,"mastery and grade")
	c.learn_manual(C.HEAVENLY_FORGE)
	c.manual_levels[C.HEAVENLY_FORGE] = 10
	c.select_manual(C.HEAVENLY_FORGE)
	check(W.chance(c,2) == 42 and c.combat_manual() == 2 and C.ability_id(C.FORGING,0) < 0,"best forging book only, combat fallback")
	var stats := [c.attack(),c.absorption(),c.consciousness(),c.movement_bonus_percent()]
	c.select_manual(0)
	check(stats == [c.attack(),c.absorption(),c.consciousness(),c.movement_bonus_percent()] and c.consciousness() == 85,"passives remain")
	var loaded := C.new()
	check(loaded.restore_state(c.save_state()) and W.chance(loaded,2) == 42 and loaded.forging.skill == 2,"restore skill")
	for grade in range(1,6):
		var minimum: int = C.CraftSkill.MIN_LEVEL[grade-1]
		var wins := 0
		for roll in 100:
			var novice := C.CraftSkill.new()
			check(not novice.resolve(grade,minimum-1,roll),"below minimum")
			if novice.resolve(grade,minimum,roll):
				wins += 1
		check(wins == [63,51,41,41,41][grade-1],"exact distribution for grade %d" % grade)
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	for city in 3:
		var artisan := sim.market.artisans[city]
		check(artisan.alchemy.skill == 0 and artisan.alchemy.experience == 0 and artisan.alchemy_level() == 10,"city appointment grants no skill")
		check(artisan.alchemy.chance(0,10) == 80 and artisan.alchemy.chance(4,10) == 60 and artisan.alchemy.chance(6,10) == 40,"starting shop chances")
		print("City ",city," mastery ",artisan.alchemy_level()," skill ",artisan.alchemy.skill," chance by grade ",[artisan.alchemy.chance(0,artisan.alchemy_level()),artisan.alchemy.chance(4,artisan.alchemy_level()),artisan.alchemy.chance(6,artisan.alchemy_level())])
	var original := sim.save_state()
	var legacy := original.duplicate(true)
	var people := [legacy.hero]
	legacy.fields.scrolls.resize(10)
	for side in legacy.region.society.economy.values():
		side.manuals.resize(10)
	for p in legacy.region.society.people:
		p.scrolls.resize(10)
		if p.get("cultivation") is Dictionary:
			people.append(p.cultivation)
	for person in people:
		# Trading post keepers could not select a forging book in this format.
		if person.active_manual in C.FORGE_BOOKS:
			person.active_manual = 0
			person.manual_levels[0] = 1
		person.erase("forging")
		person.manual_levels.resize(10)
		person.manual_progress.resize(10)
	check(sim.restore_state(legacy) and sim.hero.forging.skill == 1 and sim.hero.manual_levels.size() == 12,"ten-book save format")
	var hunter := sim.society.new_traveler(sim.hero_point)
	hunter.begin_cultivation(0)
	hunter.silver = 3000
	var keeper := sim.society.trading_post_keeper()
	var old := keeper.silver
	sim.society.buy_hunter_manual(hunter,keeper)
	check(hunter.cultivation.forge_level() == 1 and hunter.silver == 500 and keeper.silver == old+2500,"hunter buys and studies")
	check_succession()
	if not failed:
		print("PASS: craft skills, rolls, thresholds, book switching, purchases and saves")
	quit(1 if failed else 0)

func check_succession() -> void:
	var s := sim.society
	var teachers := 0
	for p in s.living:
		if Sim.Society.Pharmacy.teacher(p):
			teachers += 1
			check(p.cultivation.alchemy.skill == 0,"sect starts at zero")
	check(teachers == 2,"both teachers")
	var previous := s.office_holder(0,&"alchemist")
	previous.cultivation.alchemy.skill = 47
	s.damage_person(previous,10000000,true)
	check(not previous.alive and sim.market.brewer(0) == null,"empty shop")
	var applicant := s.new_traveler(previous.point)
	applicant.home_city = 0
	applicant.task = &"idle"
	s.add_person(applicant)
	s.fill_vacancy(0,&"alchemist")
	var replacement := s.office_holder(0,&"alchemist")
	check(replacement != null and replacement != previous,"appoint replacement")
	if replacement == null:
		return
	var c := replacement.cultivation
	check(sim.market.brewer(0) == c.alchemy and c.alchemy.skill == 0 and c.alchemy.experience == 0,"no predecessor skill")
	for i in 3:
		check(c.alchemy.attempt(0,c.alchemy_level(),0),"learn by brewing")
	check(c.alchemy.skill == 1 and c.alchemy.experience == 0,"first level after three successful grade I batches")
	check(sim.restore_state(sim.save_state()) and sim.market.brewer(0).skill == 1,"earned progress survives reload")
	var expert := sim.society.new_traveler(previous.point)
	expert.begin_cultivation(C.ALCHEMY)
	expert.cultivation.alchemy.skill = 12
	expert.cultivation.alchemy.experience = 2
	sim.society.train_artisan(expert,0)
	check(expert.cultivation.alchemy.skill == 12 and expert.cultivation.alchemy.experience == 2,"appointment retains personal training")
