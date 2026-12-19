extends "res://tests/check_hundred_days.gd"

const P = Sim.Society.Pharmacy
const F = Sim.Factions
const R = Sim.TownResident
const C = Sim.Cultivation
var initial: Dictionary

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	initial = sim.save_state()
	for side in P.SIDES:
		test_delivery(side)
		test_theft(side,P.Choice.HIDE)
		test_theft(side,P.Choice.SELL)
		test_theft(side,P.Choice.FLEE)
		test_player(side)
	test_supply()
	test_core_hunt()
	if not failed:
		print("PASS: both sects, delivery, merit, brewing, storage, allocation, theft, resale, desertion, gathering and saves")
	quit(1 if failed else 0)

func pupil(side: int) -> R:
	for p in sim.society.living:
		if p.office in [&"disciple",&"crimson_pupil"] and F.of(p) == side:
			return p
	return null

func force_roll(expected: int) -> void:
	var rng := sim.society.rng
	for i in 4096:
		var state := rng.state
		if rng.randi_range(0,99) == expected:
			rng.state = state
			return
	check(false,"RNG fixture")

func update() -> void:
	sim.society.campaigns.advance(sim.society,0,1,null)

func test_delivery(side: int) -> void:
	check(sim.restore_state(initial),"Reset delivery")
	var s := sim.society
	var p := pupil(side)
	var master := P.brewer(s,side)
	var id := s.all_people.find(p)
	p.life.goods[4] = 1
	p.point = master.point + Vector2.UP * 8
	check(s.pharmacy.offer(s,p),"Return with fruit")
	update()
	check(p.life.goods[4] == 1 and s.pharmacy.stock[side][8] == 0,"No remote handoff")
	check(sim.restore_state(sim.save_state()),"Save with courier")
	s = sim.society
	master = P.brewer(s,side)
	p = s.all_people[id]
	p.point = master.point
	force_roll(99)
	update()
	update()
	check(p.merits != null and p.merits.earned == 500 and p.merits.balance == 500, "Credit once")
	check(s.pharmacy.stock[side][8] == 1 and p.life.goods[4] == 0,"Personal to communal")
	check(not s.pharmacy.brew(s,side,master) and s.pharmacy.stock[side][8] == 1,"Missing ingredients")
	p.life.goods[3] = 4
	p.beast_materials[P.CORE] = 4
	force_roll(0)
	s.pharmacy.daily(s,1,null)
	check(s.pharmacy.pills[side] == 1 and s.pharmacy.stock[side].count(0) == 9,"Successful brew")
	check(master.merits.balance == 50 and s.economy.books[side].brew_merits == 50,"Master rewarded for longevity pill")
	check(p.life.goods[3] == 1 and p.beast_materials[P.CORE] == 1,"Exact inputs")
	check(sim.restore_state(sim.save_state()),"Save full store and merits")
	s = sim.society
	p = s.all_people[id]
	check(s.pharmacy.pills[side] == 1 and p.merits != null and p.merits.balance == 500,"Load reward")
	s.pharmacy.daily(s,2,null)
	check(s.pharmacy.pills[side] == 1,"Reserve for old age")
	var leader := P.head(s,side)
	leader.life.birth_day = -(leader.life.years(leader.cultivation)-2)*60
	p.life.birth_day = -(p.life.years(p.cultivation)-1)*60
	s.pharmacy.daily(s,3,null)
	check(s.pharmacy.pills[side] == 0 and p.life.extra_days == 1800 and leader.life.extra_days == 0,"Most urgent member first")
	s.pharmacy.pills[side] = 1
	s.pharmacy.daily(s,4,null)
	check(leader.life.extra_days == 1800,"Leader can take next pill")
	s.pharmacy.stock[side] = PackedInt32Array(P.COST)
	force_roll(99)
	check(not s.pharmacy.brew(s,side,P.brewer(s,side)) and s.pharmacy.stock[side].count(0) == 9 and s.pharmacy.pills[side] == 0,"Failure consumes ingredients")
	check(s.economy.books[side].brew_merits == 50,"Failure does not pay again")

func test_theft(side: int, decision: int) -> void:
	check(sim.restore_state(initial),"Reset theft")
	var s := sim.society
	var p := pupil(side)
	var id := s.all_people.find(p)
	p.point = P.brewer(s,side).point
	p.life.birth_day = -(p.life.years(p.cultivation)-1)*60
	p.life.goods[4] = 1
	var city := 1 if side == F.CRIMSON else 0
	s.market.funds[city] = 8000
	check(s.pharmacy.offer(s,p),"Offer before choice")
	var roll := 0 if decision == P.Choice.FLEE else (20 if decision == P.Choice.SELL else 55)
	force_roll(roll)
	update()
	check(s.pharmacy.stock[side][8] == 0 and p.life.goods[4] == 1 and (p.merits == null or p.merits.earned == 0),"No reward for theft")
	check(sim.restore_state(sim.save_state()),"Save theft branch %d/%d" % [side,decision])
	s = sim.society
	p = s.all_people[id]
	match decision:
		P.Choice.HIDE:
			check(p.hidden_fruit == 1 and not s.pharmacy.offer(s,p),"No repeat decision")
			s.trade_surplus(p,city,true)
			check(p.life.goods[4] == 1,"Hide from bulk sale")
			var loot := s.damage_person(p,1e9)
			check(loot.longevity[4] == 1 and p.hidden_fruit == 0,"Stolen fruit drops on death")
		P.Choice.SELL:
			check(s.campaigns.duty.has(p) and s.campaigns.duty[p].kind == "fruit_sale","Actual sale trip")
			var before := p.silver
			p.point = s.office_holder(city,&"alchemist").point + s.SHOP_COUNTER_OFFSET
			update()
			check(s.market.funds[city] < 8000 and p.silver-before == 8000-s.market.funds[city] and s.market.spirit_stock[city][3] == 1 and p.life.goods[4] == 0,"Actual price and real inventory")
		P.Choice.FLEE:
			check(p.deserted_sects.has(side) and p.office.is_empty() and F.of(p) == F.NONE and not p.admission.joined and not s.sect.members.has(p.person_name) and not s.campaigns.duty.has(p),"Desertion clears membership")
	check(sim.restore_state(sim.save_state()),"Save outcome")

func test_player(side: int) -> void:
	check(sim.restore_state(initial),"Reset player")
	var s := sim.society
	var person := P.brewer(s,side)
	sim.admission.branch = C.CRIMSON if side == F.CRIMSON else C.FIRE
	sim.admission.joined = true
	s.factions.hero = side
	sim.hero.learn_manual(sim.admission.branch)
	sim.hero_point = person.point
	sim.hero_life.goods[4] = 1
	var dialogue := preload("res://town_conversation.gd").new()
	dialogue.simulation = sim
	root.add_child(dialogue)
	check(dialogue.start(person),"Talk to brewer")
	var menu := dialogue.choices.find_custom(func(option): return option.size() > 2 and option[2] == &"pharmacy")
	check(menu >= 0,"Pharmacy option")
	if menu >= 0:
		dialogue.choose(menu)
		dialogue.choose(0)
	dialogue.free()
	check(sim.hero_life.goods[4] == 0 and not sim.sect_pharmacy(person,&"fruit"),"Hero donation once")
	check((s.pharmacy.crimson_merits if side == F.CRIMSON else sim.merits.balance) == 500,"Hero merits")
	sim.hero_life.goods[3] = 5
	sim.beast_materials[P.CORE] = 4
	check(sim.sect_pharmacy(person,&"materials") and sim.hero_life.goods[3] == 2 and sim.beast_materials[P.CORE] == 1,"Donate missing items only")
	force_roll(0)
	s.pharmacy.daily(s,1,null)
	var leader := P.head(s,side)
	sim.hero_point = leader.point
	check(not sim.sect_pharmacy(leader,&"request"),"Young hero denied")
	sim.hero_life.birth_day = -(sim.hero_life.years(sim.hero)-1)*60
	check(sim.sect_pharmacy(leader,&"request") and sim.hero_life.goods[2] == 1 and s.pharmacy.pills[side] == 0,"Hero gets real pill")
	check(sim.restore_state(sim.save_state()),"Save after hero donation")

func test_supply() -> void:
	check(sim.restore_state(initial),"Reset supply")
	var s := sim.society
	s.pharmacy.stock[F.BRANCHES][8] = 1
	s.pharmacy.daily(s,3,null)
	var g := s.campaigns.groups[0]
	check(g.kind == "ginseng","Dispatch collector")
	var p := s.all_people[g.ids[0]]
	p.point = g.goal
	update()
	check(p.life.goods[3] == 1 and g.back,"Real root")
	p.point = P.brewer(s,F.BRANCHES).point
	update()
	check(s.pharmacy.stock[F.BRANCHES][7] == 1 and p.life.goods[3] == 0,"Delivery of root")

func test_core_hunt() -> void:
	check(sim.restore_state(initial),"Reset hunt")
	var s := sim.society
	var side := F.CRIMSON
	var master := P.brewer(s,side)
	var hunter := s.campaigns.volunteers(s,side,1,null)[0]
	hunter.cultivation = C.new(21,1.0,false)
	hunter.cultivation.manual_levels[C.CRIMSON] = 21
	hunter.cultivation.select_manual(C.CRIMSON)
	var beast := sim.wildlife.hunt_target(hunter.point,850,func(b): return s.town.city_at(b.point) < 0)
	beast.rank = 21
	beast.hp = 1
	beast.qi = 0
	s.pharmacy.stock[side][8] = 1
	s.pharmacy.stock[side][7] = 3
	s.pharmacy.daily(s,3,null)
	check(s.campaigns.duty.has(hunter) and hunter.hunt_target == beast.id,"Find a real Core Formation beast")
	if not s.campaigns.duty.has(hunter):
		return
	hunter.point = beast.point
	s.npc_attack = Callable()
	update()
	check(hunter.beast_materials[P.CORE] == 1 and s.campaigns.duty[hunter].back,"Collect core from defeated beast")
	hunter.point = master.point
	update()
	check(s.pharmacy.stock[side][4] == 1 and hunter.beast_materials[P.CORE] == 0,"Deposit core on return")
