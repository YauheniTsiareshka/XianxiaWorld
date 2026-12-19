extends "res://tests/check_hundred_days.gd"

const Jobs = Sim.Society.Campaigns.Jobs
const Bank = Sim.Society.Economy
const F = Sim.Factions
const B := F.BRANCHES
var initial: Dictionary

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	initial = sim.save_state()
	for side in Bank.SIDES:
		exchange(side)
	for success in [true,false]:
		watch_road(success)
		quarry(success)
	check(sim.restore_state(initial),"Reset")
	var s := sim.society
	s.treasuries.fill(0)
	Jobs.dispatch(s,4,null)
	check(s.campaigns.groups.is_empty(),"No unfunded commissioning")
	s.treasuries.fill(5000)
	for city in 3:
		s.factions.set_war(B,city,true)
	Jobs.dispatch(s,4,null)
	check(s.campaigns.groups.is_empty(),"No city hires enemies")
	if not failed:
		print("PASS: escrow, patrol, bounty attribution, cancellation, both merit shops, NPC purchases and saves")
	quit(1 if failed else 0)

func exchange(side: int) -> void:
	check(sim.restore_state(initial),"Reset")
	var s := sim.society
	var b: Dictionary = s.economy.books[side]
	var master := s.Pharmacy.brewer(s,side)
	var red := side == F.CRIMSON
	sim.admission.joined = true
	sim.admission.branch = Sim.Cultivation.CRIMSON if red else Sim.Cultivation.FIRE
	sim.hero.learn_manual(sim.admission.branch)
	s.factions.hero = side
	sim.hero_point = master.point
	var silver := sim.silver
	var coins: int = b.silver
	s.economy.daily(s,1)
	s.economy.daily(s,1)
	check(sim.merit_balance() == 2 and sim.silver == silver and b.silver == coins,"One daily grant, no silver transfer")
	check(not sim.redeem_medicine(master,4),"No credit purchases")
	if red:
		s.pharmacy.crimson_merits += 60
	else:
		sim.merits.earned += 60
		sim.merits.balance += 60
	var stock: int = b.pills[4]
	var dialog := preload("res://town_conversation.gd").new()
	root.add_child(dialog)
	dialog.simulation = sim
	check(dialog.start(master),"Open shop")
	if not red:
		choose(dialog,&"merits")
	choose(dialog,&"rewards")
	choose(dialog,&"medicine",4)
	dialog.free()
	check(sim.merit_balance() == 2 and sim.medicines[4] == 1 and b.pills[4] == stock-1 and sim.silver == silver,"Pills for points")
	check(not sim.redeem_medicine(master,2),"No unsupported rewards")
	var p := s.campaigns.volunteers(s,side,1,null)[0]
	Bank.award(p,60)
	p.cultivation.qi = p.cultivation.max_qi()
	p.medicines[4] = 0
	p.cultivation.insight_day = -1
	b.pills[4] = 2
	var prior := p.merits.balance
	Bank.shop(s,b,p,1)
	check(p.merits.balance == prior-60 and p.cultivation.insight_day == 1 and b.pills[4]==1,"NPC buys and consumes")
	s.last_day = 1
	s.now = s.DAY
	sim.elapsed = s.now
	check(sim.restore_state(sim.save_state()) and sim.merit_balance() == 2,"Save both personal ledgers")
	s = sim.society
	master = s.Pharmacy.brewer(s,side)
	sim.herbs[0] = 1
	var quote := s.economy.supply_merits(s,side,0)
	check(sim.sect_transaction(master,0,quote) and sim.merit_balance() == 2+quote and sim.silver == silver and s.economy.books[side].silver == coins,"Internal supply for merits without spending silver")
	check(not sim.sect_transaction(master,0,quote),"No duplicate delivery")

func choose(dialog,action: StringName,item := -1) -> void:
	for i in dialog.choices.size():
		var choice: Array = dialog.choices[i]
		if choice.size() >= 3 and choice[2] == action and (item < 0 or choice[3] == item):
			dialog.choose(i)
			return
	check(false,"Missing dialogue action " + action)

func watch_road(success: bool) -> void:
	check(sim.restore_state(initial),"Reset")
	var s := sim.society
	s.treasuries[0] = 120 + s.GUARD_WAGE*s.guard_count(0)
	var total := s.treasuries[0]
	Jobs.dispatch(s,4,null)
	check(s.campaigns.groups.size()==1,"Patrol commissioned")
	if s.campaigns.groups.is_empty():
		return
	var g := s.campaigns.groups[0]
	check(g.kind == Jobs.ROAD and s.treasuries[0]==total-120,"Cash in escrow")
	Jobs.advance(s,g,null)
	check(not g.has("watch_start"),"No remote patrol")
	for id in g.ids:
		s.all_people[id].point = g.goal
	Jobs.advance(s,g,null)
	check(sim.restore_state(sim.save_state()),"Restore active patrol")
	s = sim.society
	g = s.campaigns.groups[0]
	if not success:
		s.factions.set_war(B,0,true)
	s.now += s.DAY * 0.26
	Jobs.advance(s,g,null)
	s.campaigns.recall(s,g,"return")
	var fee := 120 if success else 0
	check(g.back and s.treasuries[0] == total-fee and s.economy.books[B].fees == fee,"Exactly one payment or refund")

func quarry(success: bool) -> void:
	check(sim.restore_state(initial),"Reset")
	var s := sim.society
	var beast = sim.wildlife._beasts.values()[0]
	beast.point = Jobs.POSTS[0]
	beast.berserk = true
	beast.rank = 3
	var balance := s.treasuries[0]
	Jobs.dispatch(s,4,null)
	var g := s.campaigns.groups[0]
	check(g.kind == Jobs.HUNT and g.quarry == beast.id,"Nearby dangerous beast selected")
	var attacker := s.all_people[g.ids[0]] if success else s.office_holder(0,&"lord")
	sim.wildlife.strike_target(beast.kind,beast.id,1e9,0,attacker)
	if not g.back:
		Jobs.advance(s,g,null)
	var fee := 200 if success else 0
	check(g.back and s.treasuries[0] == balance-fee and s.economy.books[B].fees == fee,"Only an assigned hunter earns payment")
