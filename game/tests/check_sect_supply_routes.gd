extends "res://tests/check_hundred_days.gd"

const War = Sim.Society.Campaigns
const E = War.Economy
const S = War.Supplies
const Raids = War.Raids
const RED = Sim.Factions.CRIMSON
const BLUE = Sim.Factions.BRANCHES
var initial: Dictionary

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	initial = sim.save_state()
	for side in E.SIDES:
		test_store(side)
		test_village(side)
	test_scout()
	test_groups()
	test_interception()
	test_replacement()
	if not failed:
		print("PASS: shared brewing, surplus, village purchases, foraging, scouting, two raids, hostile trade cargo and replacements")
	quit(1 if failed else 0)

func test_store(side: int) -> void:
	check(sim.restore_state(initial),"Reset")
	var s := sim.society
	var b: Dictionary = s.economy.books[side]
	var master := s.Pharmacy.brewer(s,side)
	var p := s.campaigns.volunteers(s,side,1,null)[0]
	b.herbs[1] = 0
	p.herbs[1] = 6
	p.cultivation.manual_levels[E.C.ALCHEMY] = 1
	E.award(p,1)
	var before := p.merits.balance
	s.economy.donate(s,side,p)
	s.economy.donate(s,side,p)
	check(b.herbs[1] == 4 and p.herbs[1] == 2 and b.donated == 4 and p.merits.balance > before,"Surplus only, once")
	p.cultivation.manual_levels[E.C.ALCHEMY] = 0
	s.economy.donate(s,side,p)
	check(b.herbs[1] == 6 and p.herbs[1] == 0,"No reserve without alchemy")
	b.pills[4] = 0
	for i in 4096:
		var state := s.rng.state
		if s.rng.randi_range(0,99) == 0:
			s.rng.state = state
			break
	E.award(master,1)
	var old := master.merits.balance
	E.brew(s,master,b,1)
	check(master.merits.balance == old+6 and b.pills[4] == 1 and b.herbs[1] == 4 and b.brewed == 1,"Shared output and merit")
	b.herbs[1] = 0
	b.herbs[0] = 0
	E.brew(s,master,b,2)
	check(master.merits.balance == old+6 and b.brewed == 1,"No pay without ingredients")
	S.dispatch(s,side,null)
	var g := s.campaigns.groups[0]
	check(g.kind == S.FIELD and g.herb == 1,"Prioritise the missing mint")
	p = s.all_people[g.ids[0]]
	p.point = g.goal
	S.advance(s,g,p)
	check(g.units == 1 and b.herbs[1] == 0,"Field pick does not teleport")
	s.campaigns.recall(s,g,"return")
	p.point = War.Council.home(side)
	s.campaigns.advance(s,0,1,null)
	check(b.gathered == 1 and b.herbs[1] == 1,"Receipt at home")

func test_village(side: int) -> void:
	check(sim.restore_state(initial),"Reset")
	var s := sim.society
	s.village.stock[1] = 9
	var cash := s.village.treasury
	var b: Dictionary = s.economy.books[side]
	var bank: int = b.silver
	b.herbs[1] = 0
	S.dispatch(s,side,null)
	var g := s.campaigns.groups[0]
	var id: int = g.ids[0]
	var p := s.all_people[id]
	check(g.kind == S.VILLAGE and s.village.treasury == cash,"No remote purchase")
	p.point = g.goal
	S.advance(s,g,p)
	check(g.back and s.village.stock[1] == 1 and s.village.treasury == cash+80 and b.silver == bank-80-E.TRAVEL,"Village and treasury reconcile")
	check(p.herbs[1] >= 8 and b.herbs[1] == 0,"Goods travel with courier")
	check(sim.restore_state(sim.save_state()),"Reload courier")
	s = sim.society
	p = s.all_people[id]
	p.point = War.Council.home(side)
	s.campaigns.advance(s,0,1,null)
	s.campaigns.advance(s,0,1,null)
	b = s.economy.books[side]
	check(b.herbs[1] == 8 and b.village_units == 8 and p.merits.balance >= E.SERVICE,"Unload once")

func test_scout() -> void:
	check(sim.restore_state(initial),"Reset")
	var s := sim.society
	Raids.scout(s,3,null)
	var g := s.campaigns.groups[0]
	var p := s.all_people[g.ids[0]]
	s.business_cash(1)[1] = 1700
	p.point = g.goal
	s.index_gate_traffic()
	Raids.observe(s,g,p)
	check(g.back and g.report.cash == 1700 and s.campaigns.reports.is_empty(),"Wait for scout")
	check(sim.restore_state(sim.save_state()),"Reload scout")
	s = sim.society
	s.all_people[g.ids[0]].point = War.Council.home(RED)
	s.campaigns.advance(s,0,1,null)
	check(s.campaigns.reports[1].cash == 1700,"Report returned")
	check(sim.restore_state(sim.save_state()),"Reload reports")
	s = sim.society
	s.campaigns.reports[1].guards = 0
	Raids.dispatch(s,5,null)
	check(s.campaigns.has_order(Raids.SHOP,1),"Good report changes target")

func test_groups() -> void:
	check(sim.restore_state(initial),"Reset")
	var s := sim.society
	var recruit := s.new_traveler(War.Council.home(RED))
	Sim.Factions.admit(recruit)
	recruit.cultivation.rank = 4
	s.add_person(recruit)
	Raids.dispatch(s,5,null)
	var first := s.campaigns.groups[0]
	s.campaigns.recall(s,first,"return")
	Raids.dispatch(s,8,null)
	check(s.campaigns.groups.size() == 2 and s.campaigns.duty.size() == 4,"Returning party does not block a new one")

func test_interception() -> void:
	check(sim.restore_state(initial),"Reset")
	var s := sim.society
	var w := s.campaigns
	var b: Dictionary = s.economy.books[BLUE]
	b.pills[4] = 6
	w.issue(s,E.TRADE,BLUE,1,War.ROAD,w.volunteers(s,BLUE,2,null),4.0)
	var cargo := w.groups[0]
	var client := s.all_people[cargo.ids[0]]
	var guard := s.all_people[cargo.ids[1]]
	Raids.dispatch(s,5,null)
	var raid := w.groups[1]
	var thief := s.all_people[raid.ids[0]]
	client.point = War.ROAD
	guard.point = War.ROAD + Vector2.UP
	thief.point = War.ROAD + Vector2.RIGHT
	s.index_gate_traffic()
	check(not w.intercept(s,thief) and cargo.cash == E.WALLET,"Escort prevents theft")
	guard.point += Vector2.UP*30
	s.factions.set_war(RED,BLUE,false)
	check(not w.intercept(s,thief),"Treaty protects expedition")
	s.factions.set_war(RED,BLUE,true)
	check(s.factions.engage(s,thief) and cargo.cash == 120 and cargo.goods[4] == 2 and raid.haul.goods[4] == 1,"Steal from freight")
	check(E.valid_cargo(cargo) and not Raids.expedition(s,raid,thief,client),"No second theft")
	check(sim.restore_state(sim.save_state()),"Reload both parties")
	s = sim.society
	w = s.campaigns
	w.recall(s,w.groups[0],"return")
	s.all_people[cargo.ids[0]].point = War.Council.home(BLUE)
	s.all_people[raid.ids[0]].point = War.Council.home(RED)
	var stock: int = s.economy.books[RED].pills[4]
	w.advance(s,0,1,null)
	check(s.economy.books[BLUE].lost == 60 and s.economy.books[BLUE].pills[4] == 5,"Settle victim")
	check(s.economy.books[RED].pills[4] == stock+1 and s.economy.books[RED].plunder == 45,"Return stolen goods")

func test_replacement() -> void:
	check(sim.restore_state(initial),"Reset")
	var s := sim.society
	var merchants := func(p): return p.task == &"merchant"
	var old: Sim.TownResident = s.living.filter(merchants)[0]
	s.damage_person(old,1e9,true)
	s.last_day = 2
	s.replace_merchants()
	check(s.living.filter(merchants).size() == 1,"No instant respawn")
	s.last_day = 3
	s.replace_merchants()
	s.replace_merchants()
	check(not old.alive and s.living.filter(merchants).size() == 2,"One replacement per vacancy")
