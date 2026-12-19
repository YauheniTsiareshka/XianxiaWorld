extends "res://tests/check_hundred_days.gd"

const Work=Sim.Province.Work
const C=Sim.Cultivation
const Traveller=Sim.Migration.Traveller

func village_market() -> void:
	var area:Sim.Province=sim.provinces[7]
	var shop:=area.exchange
	var s:=shop.state
	var artisan:Dictionary=area.people[1]
	var smith:Dictionary=area.people[2]
	var buyer:Dictionary=area.people[8]
	check(artisan.role=="Алхимик" and smith.role=="Кузнец" and buyer.role=="Житель","Belograd market")
	var cash:int=area.accounts[0].silver
	var start:int=s.silver
	shop.work(artisan,0)
	check(s.attempts==0 and s.brewed==0,"no production without supplies")
	var c:C=artisan.cultivation
	var old_skill:=c.alchemy.skill
	var batch:=0
	while s.pills[Work.INSIGHT]==0 and batch<10:
		batch+=1
		for k in [1,1,2]:
			var purse:int=buyer.wallet
			check(shop.collect(buyer,k,0) and shop.sell(buyer,k,0) and buyer.wallet>purse and buyer.bag.herbs[k]==0,"harvest, pay supplier and remove sold herb")
			check(not shop.sell(buyer,k,0),"no double sale")
		check(shop.brew(artisan,Work.INSIGHT,0) and s.ingredients[1]==0 and s.ingredients[2]==0,"exact recipe even on failure")
	check(s.brewed==1 and s.pills[Work.INSIGHT]==1 and (c.alchemy.skill>old_skill or c.alchemy.experience>0),"named pill, skill and inventory")
	# Buy with the proceeds of actual deliveries.
	for i in 4:
		if buyer.wallet>=160:break
		shop.collect(buyer,1,0)
		shop.sell(buyer,1,0)
	var wallet:int=buyer.wallet
	var progress:float=buyer.cultivation.manual_progress[0]
	check(shop.buy_pill(buyer,Work.INSIGHT,0) and buyer.wallet==wallet-160 and s.pills[Work.INSIGHT]==0,"personal purchase")
	check(buyer.cultivation.manual_progress[0]>progress and buyer.cultivation.insight_count==1 and not shop.buy_pill(buyer,Work.INSIGHT,0),"real effect once")
	check(s.silver+buyer.wallet+artisan.wallet==start and area.accounts[0].silver==cash,"cash conserved, city treasury untouched")
	print("Белоград · ",buyer.name," · ",shop.state.history)
	var started:=0
	while s.forged==0 and started<12:
		started+=1
		for i in 2:
			shop.collect(buyer,Work.A.MATERIALS.size(),0)
			shop.sell(buyer,Work.A.MATERIALS.size(),0)
		for attempt in 2:
			if s.parts[Work.Forge.Loot.Item.WOLF_FANG]>0:break
			shop.collect(buyer,4,attempt)
			shop.sell(buyer,4,0)
		check(shop.forge(smith,0) and s.ore[0]==0,"forge with mined ore")
	check(s.gear[0]==1 and smith.cultivation.forging.experience>0,"artifact and forge experience")
	var hunter:Dictionary=area.people[0]
	check(shop.collect(hunter,4,0) and shop.sell(hunter,4,0) and s.ingredients[4]==1 and s.parts[Work.Forge.Loot.Item.CORE]==0,"one core reaches the recipe stock")
	check(shop.collect(buyer,3,6) and shop.sell(buyer,3,0),"lotus order")
	check(shop.brew(artisan,6,0) and s.ingredients[4]==0 and s.ingredients[3]==0,"core pill uses both ingredients once")
	area.kill(artisan)
	shop.staff(area.people,0,0)
	var active=area.people.filter(func(p):return p.home==0 and p.life.death_day<0 and p.role=="Алхимик")
	check(active.size()==1 and active[0]!=artisan and active[0].cultivation.alchemy.skill==0 and active[0].cultivation.alchemy_level()>0,"replacement starts with own skill")
	var snap=bytes_to_var(var_to_bytes(area.save_state()))
	var copy:=Sim.Province.new(area.land,area.day)
	var loaded:=copy.restore(snap)
	if not loaded or copy.save_state()!=snap:
		print("restore ",loaded," differing ",snap.keys().filter(func(k):return snap[k]!=copy.save_state()[k]))
		for i in area.people.size():
			if copy.people[i].cultivation.save_state()!=area.people[i].cultivation.save_state():print("person ",i)
	check(loaded and copy.save_state()==snap,"workshop and replacement restored")
	snap.exchange.silver+=1
	check(not Sim.Province.new(area.land,0).restore(snap),"reject forged market funds")

func resident() -> Dictionary:
	var p:=sim.migration.passenger(7,0)
	p.rank=10
	p.wallet=0
	Traveller.attach(p,0)
	return p

func routes() -> void:
	var shop:=Work.new(7,"Белоград",Vector2(6000,0))
	var p:=resident()
	shop.choose(p,0,false,false)
	check(p.plan.kind=="ask","learn where to buy")
	shop.turn(p,1,Vector2.ZERO,false)
	check(p.plan.kind=="save" and p.plan.book==C.BOGATYR and p.plan.price==2000,"local quote")
	for day in range(2,68):
		shop.turn(p,day,Vector2.ZERO,true)
		Traveller.practice(p,day,0.18)
	check(p.wallet>=2000 and p.cultivation.manual_levels[C.BOGATYR]==0,"saved on iron orders, no remote purchase")
	check(p.cultivation.ability_levels[0]>1 and p.rank==10,"practise abilities while waiting")
	shop.turn(p,68,Vector2.ZERO,true)
	check(p.has("journey") and Work.position(p,69)==Vector2(3000,0),"real travel time")
	var snap:=Traveller.freeze(p)
	check(Traveller.valid(snap,69) and Traveller.attach(snap,69),"restore route")
	var old:int=snap.wallet
	shop.turn(snap,70,Vector2.ZERO,true)
	shop.turn(snap,72,Vector2.ZERO,true)
	check(snap.wallet==old-2000 and snap.cultivation.manual_levels[C.BOGATYR]==1 and shop.state.books==1,"one copy and one payment")
	shop.turn(snap,73,Vector2.ZERO,true)
	check(not snap.has("journey") and not snap.has("plan"),"return home")
	var seeker:=resident()
	shop.choose(seeker,0,true,false)
	seeker.plan.kind="search"
	shop.start_trip(seeker,1,Vector2.ZERO,true)
	var trip:Dictionary=seeker.journey
	shop.state.ready[trip.site]=30
	shop.travel(seeker,trip.start+trip.days)
	check(seeker.cultivation.active_manual==0 and shop.state.found==0,"depleted cache")
	for i in 80:
		var candidate:=resident()
		shop.choose(candidate,0,true,false)
		candidate.plan.kind="search"
		shop.start_trip(candidate,40,Vector2.ZERO,true)
		var j:Dictionary=candidate.journey
		shop.travel(candidate,40+j.days)
		if candidate.cultivation.active_manual!=0:
			check(shop.state.ready[j.site]==70+j.days and candidate.wallet==0,"cache cooldown and no debit")
			break
	check(shop.state.found==1,"successful expedition")
	var bandit:=resident()
	bandit.wallet=2400
	shop.broker={}
	check(not shop.purchase(bandit,75,true) and bandit.wallet==2400,"no intermediary")
	var agent:=resident()
	shop.broker=agent
	check(shop.purchase(bandit,75,true) and agent.wallet==400 and bandit.wallet==0,"20 percent is paid to a real intermediary")

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	village_market()
	routes()
	if not failed:print("PASS: named goods, wages, accounting, succession, paths, skills and fees")
	quit(int(failed))
