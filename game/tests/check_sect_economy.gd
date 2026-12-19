extends "res://tests/check_hundred_days.gd"

const F = Sim.Factions
const E = Sim.Society.Economy
const B := F.BRANCHES
const RED := F.CRIMSON
var initial: Dictionary

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	initial = sim.save_state()
	allowances()
	caravan(false)
	caravan(true)
	for side in E.SIDES:
		if not initial.region.society.economy[side].closed:
			crisis(side)
	if not failed:
		print("PASS: merits, common inventory, funding, trading and death, insolvency, disbanding and persistence")
	quit(1 if failed else 0)

func allowances() -> void:
	var s := sim.society
	var bank := s.economy
	var stock: Dictionary = bank.books[B]
	var prior: int = stock.silver
	var silver := sim.silver
	var pupil := s.campaigns.volunteers(s,B,1,null)[0]
	var before := pupil.silver
	var points := pupil.merits.balance
	s.factions.hero = B
	bank.daily(s,1)
	bank.daily(s,1)
	check(stock.silver == prior and stock.wages == 0 and stock.allowances > 0,"No silver payroll")
	check(sim.silver == silver and pupil.silver == before and pupil.merits.balance == points+2 and sim.merits.balance == 2,"One allowance per day")
	var p := s.Pharmacy.brewer(s,B)
	sim.hero_point = p.point
	sim.herbs[0] = 2
	var bid := bank.herb_offer(B,0)
	var count: int = stock.herbs[0]
	check(sim.sect_transaction(p,0,bid) and sim.silver == silver+bid and stock.herbs[0]==count+1 and sim.herbs[0]==1,"Funded herb sale")
	sim.beast_materials[s.Pharmacy.CORE] = 4
	check(not sim.sect_transaction(p,4,900),"No demand without fruit")
	s.pharmacy.stock[B][8] = 1
	for i in 3:
		check(sim.sect_transaction(p,4,900),"Purchase missing core")
	check(not sim.sect_transaction(p,4,900) and sim.beast_materials[s.Pharmacy.CORE]==1,"No overbuy")
	var outsider := s.new_traveler(p.point)
	outsider.begin_cultivation(0)
	outsider.life.goods[3] = 1
	s.add_person(outsider,false)
	var purse := outsider.silver
	bank.daily(s,2)
	check(outsider.silver == purse+600 and s.pharmacy.stock[B][7] == 1 and outsider.life.goods[3] == 0,"Independent cultivator sells a root")
	stock.silver = 0
	check(not sim.sect_transaction(p,0,bid) and sim.herbs[0]==1,"No unfunded purchases")
	var head := s.Pharmacy.head(s,B)
	sim.hero_point = head.point
	sim.silver = 200
	check(sim.sect_transaction(head,-1,100) and stock.silver == 100 and sim.silver == 100,"Rescue gift")
	stock.silver = 0
	s.Post.dispatch(s,7,null)
	check(not s.campaigns.groups.any(func(g): return g.side == B),"No funding for expedition")
	check(s.campaigns.groups.any(func(g): return g.side == RED),"Independent rival treasury")

func caravan(killed: bool) -> void:
	check(sim.restore_state(initial),"Reset")
	var s := sim.society
	var b: Dictionary = s.economy.books[B]
	b.herbs[0] = 0
	for city in F.Roster.CITY_COUNT:
		s.market.herb_stock[city][0] = 20
		s.market.stock[city][s.market.pill_item(0)] = 0
		s.market.funds[city] = 5000
	var cash: int = b.silver
	var count: int = b.pills[0]
	s.economy.dispatch(s,3,null)
	check(not s.campaigns.groups.any(func(g): return g.side == RED),"Red cannot trade with hostile cities")
	check(s.campaigns.groups.filter(func(g): return g.side == B).size() == 1,"One Three Branches convoy")
	if s.campaigns.groups.is_empty():
		return
	var g := s.campaigns.groups[0]
	var travel: int = E.TRAVEL*g.ids.size()
	check(g.ids.size() == 3,"Two guards with valuable cargo")
	check(g.side==B and g.kind==E.TRADE and g.cash == E.WALLET and b.silver == cash-E.WALLET-travel and g.goods[0]+b.pills[0]==count,"Escrow")
	check(s.economy.status(B,s.campaigns.groups).contains("У посланцев · 180"),"Cargo in ledger")
	check(sim.restore_state(sim.save_state()),"Save outbound cargo")
	s = sim.society
	g = s.campaigns.groups[0]
	b = s.economy.books[B]
	var p := s.all_people[g.ids[0]]
	var money := p.silver
	var personal := p.medicines[0]
	var guard := s.all_people[g.ids[1]]
	guard.point = p.point + Vector2.UP
	check(s.intercept_beast(p,p.point,8) == guard,"Guard interposes between beast and courier")
	var saved := guard.silver
	var fallen := s.damage_person(guard,1e9,true)
	check(fallen.silver == saved and b.lost == 0 and g.cash == E.WALLET and not g.settled,"Guard death never duplicates consignment")
	if killed:
		var body := s.damage_person(p,1e9,true)
		check(body.silver == money + E.WALLET and body.medicines[0] == personal + g.goods[0],"Cargo lost on road")
		check(b.silver == cash-E.WALLET-travel and b.lost == E.WALLET and b.pills[0] == count-g.goods[0],"No refund after death")
		check(sim.restore_state(sim.save_state()),"Save lost cargo")
		return
	var city: int = g.city
	var funds: int = s.market.funds[city]
	s.campaigns.advance(s,0,1.0,null)
	check(not g.back and g.sold==0 and s.market.funds[city]==funds,"No remote sale")
	p.point=g.goal
	s.campaigns.advance(s,0,1.0,null)
	check(g.back and g.spent > 0 and g.sold > 0 and s.market.funds[city]+g.cash==funds+E.WALLET,"Conservation at shop")
	check(b.herbs[0]==0 and g.plants[0]>0,"No remote replenishment")
	check(sim.restore_state(sim.save_state()),"Save returning cargo")
	s=sim.society
	g=s.campaigns.groups[0]
	b=s.economy.books[B]
	p=s.all_people[g.ids[0]]
	p.point=E.Council.home(B)
	s.campaigns.advance(s,0,1.0,null)
	check(b.silver == cash-travel+g.sold-g.spent and b.herbs[0]==g.plants[0] and p.silver==money,"Delivery")
	check(sim.restore_state(sim.save_state()),"Restore after return")

func crisis(side: int) -> void:
	check(sim.restore_state(initial),"Reset crisis")
	var s := sim.society
	var b: Dictionary = s.economy.books[side]
	sim.admission.apply(sim.admission.manuals(side)[0],side)
	sim.admission.joined=true
	sim.hero.learn_manual(sim.admission.branch)
	s.factions.hero=side
	s.Post.dispatch(s,7,null)
	b.silver=0
	s.economy.daily(s,1)
	check(b.unpaid==1,"Expedition funding crisis")
	b.silver=1000
	s.economy.daily(s,2)
	check(b.unpaid==0,"Rescued before collapse")
	b.silver=0
	for day in range(3,E.GRACE+3):
		s.last_day=day
		s.now=day*s.DAY
		sim.elapsed=s.now
		s.economy.daily(s,day)
	check(b.closed and not sim.admission.joined and s.factions.hero == F.NONE,"Hero released")
	check(not s.living.any(func(p):return F.of(p)==side),"Free citizens")
	check(not s.campaigns.groups.any(func(g): return g.side == side),"Recall all")
	check(s.remains[-1].bag and s.remains[-1].medicines[0] > 0,"Physical stock")
	check(sim.restore_state(sim.save_state()),"Reload dissolved faction")
	check(sim.society.economy.books[side].closed and not sim.residents.any(func(p):return F.of(p)==side),"No resurrection")
