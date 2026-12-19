extends "res://tests/check_hundred_days.gd"

const F = Sim.Factions
const War = Sim.Society.Campaigns
const Raids = War.Raids
const RED = F.CRIMSON
const R = Sim.TownResident
var initial: Dictionary

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	initial = sim.save_state()
	policy()
	for death in [false,true]:
		test_delivery(death)
	test_shop()
	if not failed:
		print("PASS: isolation, low reserves, peace, escorts, cargo, treasury, loss in transit, shop raids and saves")
	quit(1 if failed else 0)

func policy() -> void:
	var s := sim.society
	check(Raids.priority(s),"No friendly cities")
	s.factions.set_war(RED,0,false)
	check(not Raids.priority(s),"Can trade")
	s.economy.books[RED].silver = 1200
	check(Raids.priority(s),"Low expedition reserve")
	s.campaigns.dispatch(s,4,null)
	check(s.campaigns.has_order("intercept",1),"Earlier expedition when low")
	for i in F.Roster.CITY_COUNT:
		s.factions.set_war(RED,i,false)
	check(not Raids.priority(s),"No hostile cities")
	s.campaigns.advance(s,4,8,null)
	check(s.campaigns.groups.any(func(g): return g.kind == Raids.ROAD and g.back),"Recall on peace")

func test_delivery(death: bool) -> void:
	check(sim.restore_state(initial),"Reset")
	var s := sim.society
	var w := s.campaigns
	w.dispatch(s,5,null)
	var team := w.groups.filter(func(g): return g.kind == Raids.ROAD)
	check(team.size()==1,"One expedition")
	if team.is_empty():
		return
	var g: Dictionary = team[0]
	var carrier: R = s.all_people[g.ids[0]]
	var trader := s.new_traveler(War.ROAD)
	trader.task = &"merchant"
	trader.merchant_destination = 1
	trader.silver = 900
	trader.herbs[1] = 6
	trader.medicines[0] = 3
	s.add_person(trader)
	var escort := s.new_traveler(War.ROAD)
	s.add_person(escort)
	s.escorts[trader] = escort
	carrier.point = War.ROAD + Vector2.UP
	s.index_gate_traffic()
	check(not w.intercept(s,carrier) and trader.silver==900,"Protected")
	s.escorts.erase(trader)
	s.factions.set_war(RED,1,false)
	check(not w.intercept(s,carrier),"No theft after truce")
	s.factions.set_war(RED,1,true)
	var b: Dictionary = s.economy.books[RED]
	var cash: int = b.silver
	var mint: int = b.herbs[1]
	var pills: int = b.pills[0]
	var personal := carrier.silver
	check(w.intercept(s,carrier) and trader.merchant_robbed and trader.silver==600 and trader.herbs[1]==4 and trader.medicines[0]==2,"One third")
	check(not w.intercept(s,carrier) and b.silver==cash and carrier.silver==personal+75 and g.haul.silver==225,"Escrow")
	var snap := sim.save_state()
	check(sim.restore_state(snap),"Reload loot")
	s=sim.society
	carrier=s.all_people[g.ids[0]]
	b=s.economy.books[RED]
	if death:
		var body := s.damage_person(carrier,1e9,true)
		check(b.silver == cash and b.plunder==0 and body.silver==personal+300,"Only the body gets the haul")
		check(body.herbs[1]>=2 and body.medicines[0]>=1,"Cargo returned to world")
	else:
		carrier.point=Sim.Town.CRIMSON_COURT
		s.campaigns.advance(s,5,8,null)
		s.campaigns.advance(s,5,8,null)
		check(b.silver==cash+225 and b.plunder==225 and b.raid_cost==24 and b.deliveries==1,"Exactly one deposit")
		check(b.herbs[1]==mint+2 and b.pills[0]==pills+1,"Restore goods")
	check(sim.restore_state(sim.save_state()),"Reload completed mission")
	for party in snap.region.society.campaigns.groups:
		if party.has("haul"):
			party.haul.carrier = -1
	check(not sim.restore_state(snap),"Reject missing carrier")

func test_shop() -> void:
	check(sim.restore_state(initial),"Reset")
	var s := sim.society
	Raids.dispatch(s,8,null)
	var g := s.campaigns.groups[0]
	check(g.kind == Raids.SHOP and g.city==1,"Trade yard selected")
	var cash := s.business_cash(1)
	cash[1]=1000
	Raids.shop(s,g,null)
	check(cash[1]==1000 and not g.back,"No remote withdrawal")
	for id in g.ids:
		s.all_people[id].point=g.goal+Vector2.RIGHT
	var lord := s.office_holder(1,&"lord")
	lord.point = g.goal
	Raids.shop(s,g,null)
	check(cash[1]==1000,"Local defense")
	for p in s.living:
		if p.home_city==1 and (p.paid_guard or p==lord):
			p.point=Sim.Town.BLACK_NORTH_GATE
	Raids.shop(s,g,null)
	check(cash[1]==700 and g.back and g.success and s.campaigns.alerts.has(1),"Yard pays and city alerted")
	Raids.shop(s,g,null)
	check(cash[1]==700,"No repeat withdrawal on the same raid")
	check(sim.restore_state(sim.save_state()),"Save after yard")
