extends RefCounted

const Town = preload("res://region17_town.gd")
const Land = preload("res://winter_land.gd")
const Goods = preload("res://war_spoils.gd")
const F = preload("res://regional_factions.gd")
const RESERVE := 500
const ESCAPE := 10
const SOUTH := 0
const NORTH := 1
# All cash counters are indexed by the paying side. Only transfers between
# the two city treasuries count towards the northern conservation check.
var indemnity := [0,0]
var ransom := [0,0]
var returned := [0,0]
var trade := false
var exchanges := 0
var opponent := -1
var next_strike := 0
var next_plot := 0
var strikes := 0

func net_north() -> int:
	return indemnity[0]+ransom[0]-indemnity[1]-ransom[1]

func funds(sim,side: int) -> int:
	return sim.society.treasuries[0] if side==SOUTH else sim.provinces[Land.ID].accounts[sim.crossing.GATES].silver

func pay(sim,side: int,amount: int,ledger: Array) -> bool:
	if amount<=0 or funds(sim,side)-amount<RESERVE:
		return false
	var delta := amount if side==SOUTH else -amount
	sim.society.treasuries[0]-=delta
	sim.provinces[Land.ID].accounts[sim.crossing.GATES].silver+=delta
	ledger[side]+=amount
	return true

func peace(sim) -> void:
	var link=sim.crossing
	var siege=link.siege
	var balance: int=link.border.losses[0]-link.border.losses[1]
	var base: Array=siege.settlement.disputes.baseline
	balance-=base[0]-base[1]
	# Only occupations during the current war count, even if the troops
	# have already marched home. A tie carries no indemnity.
	for i in range(siege.events.size()-1,-1,-1):
		var e: Array=siege.events[i]
		if e[1] in ["war","peace"]:
			break
		if e[1]=="occupy":
			balance+=20 if e[2]==SOUTH else -20
	if balance!=0:
		var loser := int(balance<0)
		var due := mini(2000,mini(25*absi(balance),floori(funds(sim,loser)*0.2)))
		var amount := mini(due,funds(sim,loser)-RESERVE)
		if pay(sim,loser,amount,indemnity):
			siege.events.append([siege.clock,"indemnity",loser,amount])
			sim.record_world_event("%s выплачивает контрибуцию · %d серебра."%[siege.TARGET[loser],amount])
	next_plot=floori(siege.clock)+5
	free_prisoners(sim,true)
	restitute(sim)

func restitute(sim) -> void:
	var siege=sim.crossing.siege
	for side in 2:
		var count := 0
		var stores: Array=siege.depots[1-side].values()
		if side==SOUTH:
			stores.append(sim.crossing.border.response.loot.depot)
		for store in stores:
			for bag in ["scrolls","artifacts"]:
				if not store.has(bag):
					continue
				for id in store[bag].size():
					var n: int=store[bag][id]
					if n==0:
						continue
					var taken := restore_stock(sim,side,bag,id,n)
					store[bag][id]-=taken
					count+=taken
		if count>0:
			returned[side]+=count
			siege.events.append([siege.clock,"restitution",side,count])
			sim.record_world_event("По условиям мира %s получает обратно трофеи · %d."%[siege.TARGET[side],count])

func restore_stock(sim,side: int,bag: String,id: int,n: int) -> int:
	if side==NORTH:
		if bag!="artifacts" or id not in [Goods.Gear.MIRROR,Goods.Gear.WINTER_HEART]:
			return 0
		var stock: Dictionary=sim.provinces[Land.ID].ecology.stores[sim.crossing.GATES]
		var key := "mirror" if id==Goods.Gear.MIRROR else "heart"
		stock[key]=stock.get(key,0)+n
		return n
	var s=sim.society
	if bag=="artifacts":
		if id in Goods.Forge.menu(0) and s.smithies.shelf[0][id]==0:
			s.smithies.shelf[0][id]=1
			return 1 if n==1 else 1+entrust(s,bag,id,n-1)
	return entrust(s,bag,id,n)

# A unique book is not a new unlimited shop offer. Entrust it and any
# overflow from the forge to the lord or a surviving city guard.
func entrust(s,bag: String,id: int,n: int) -> int:
	var keeper=s.office_holder(0,&"lord")
	if keeper==null:
		for p in s.living:
			if p.paid_guard and p.home_city==0:
				keeper=p
				break
	if keeper==null:
		return 0
	if bag=="artifacts":
		keeper.receive_artifact(id,n)
	else:
		keeper.scrolls[id]+=n
	return n

# Prisoners retain their own trip, equipment, lifespan and return destination.
# The border ledger already retires trips on death or disappearance.
func capture(sim,side: int,id: int,at: Vector2) -> void:
	var link=sim.crossing
	if not link.border.retreating(side,id) or link.border.held(side,id):
		return
	var trip: Dictionary=link.border.abroad[side][id]
	var name: String
	var level: int
	if side==NORTH:
		if not link.passages.has(id) or link.passages[id].has("withdraw"):
			return
		var p: Dictionary=sim.provinces[Land.ID].people[id]
		name=p.name
		level=p.cultivation.rank
		var route: Dictionary=link.passages[id]
		route.back=maxi(route.back,ceili(link.siege.clock)+ESCAPE+2)
		route.home_exit=link.destination(link.RUIN,route.back)
	else:
		var p=sim.society.all_people[id]
		name=p.person_name
		level=p.cultivation.rank
		p.meditating=false
		p.activity="В плену в Вечной Зиме"
	trip.captive=floori(link.siege.clock)
	trip.price=150+15*level
	trip.prison=at
	link.siege.events.append([link.siege.clock,"capture",side,id,name,trip.price])
	sim.record_world_event("%s попадает в плен. Выкуп · %d серебра."%[name,trip.price])

func held_ids(link,side: int) -> Array:
	return link.border.abroad[side].keys().filter(func(id):return link.border.held(side,id))

func release(sim,side: int,id: int,reason: String) -> void:
	var link=sim.crossing
	var trip: Dictionary=link.border.abroad[side][id]
	var name: String
	if side==NORTH:
		name=sim.provinces[Land.ID].people[id].name
		link.turn_back(id,floori(link.siege.clock))
	else:
		var p=sim.society.all_people[id]
		name=p.person_name
		p.activity="Освобождён из плена"
	for k in ["captive","price","prison"]:
		trip.erase(k)
	link.siege.events.append([link.siege.clock,"release_captive",side,id,reason,name])
	sim.record_world_event("%s возвращается из плена · %s."%[name,reason])

func buy_back(sim,side: int,id: int) -> bool:
	var link=sim.crossing
	if not link.border.held(side,id):
		return false
	var amount: int=link.border.abroad[side][id].price
	if not pay(sim,side,amount,ransom):
		return false
	release(sim,side,id,"выкуп %d"%amount)
	return true

func free_prisoners(sim,peace_now: bool) -> void:
	var link=sim.crossing
	var ids := [held_ids(link,0),held_ids(link,1)]
	while not ids[0].is_empty() and not ids[1].is_empty():
		for side in 2:
			release(sim,side,ids[side].pop_front(),"обмен")
		exchanges+=1
	for side in 2:
		for id in ids[side]:
			var days: int=floori(link.siege.clock)-link.border.abroad[side][id].captive
			if peace_now:
				release(sim,side,id,"мирный договор")
			elif days>=ESCAPE:
				release(sim,side,id,"побег")
			elif days>=3 and (side==NORTH or sim.society.factions.rule.leader<0):
				buy_back(sim,side,id)

func sign_trade(sim) -> String:
	trade=true
	var siege=sim.crossing.siege
	var d=siege.settlement.disputes
	d.next_trade=mini(d.next_trade,floori(siege.clock)+2)
	siege.events.append([siege.clock,"trade_pact",-1])
	var msg := "Заключено торговое соглашение. Перевозчики могут отправляться раз в два дня."
	sim.record_world_event(msg)
	return msg

func common(sim,id: int) -> bool:
	return sim.distant.areas.has(id) and sim.distant.areas[id].people>0 and sim.relations.hostile(Town.REGION,id) and sim.relations.hostile(Land.ID,id)

func rival(sim) -> int:
	var best := -1
	for id in sim.distant.areas:
		if common(sim,id) and (best<0 or sim.distant.areas[id].pupils>sim.distant.areas[best].pupils):
			best=id
	return best

func ally(sim,id: int) -> String:
	if not trade or opponent!=-1 or not common(sim,id):
		return "Нет общего противника."
	opponent=id
	var siege=sim.crossing.siege
	next_strike=floori(siege.clock)+5
	siege.events.append([siege.clock,"alliance",-1,id])
	var msg := "Журавль и Вечная Зима заключили военный союз против области №%d."%id
	sim.record_world_event(msg)
	return msg

func dissolve(sim) -> void:
	if opponent!=-1:
		sim.crossing.siege.events.append([sim.crossing.siege.clock,"dissolve",-1,opponent])
		sim.record_world_event("Союз против области №%d распущен."%opponent)
		opponent=-1

func mobilize(sim) -> void:
	trade=false
	dissolve(sim)
	for g in sim.society.campaigns.groups:
		if g.kind=="sabotage" and not g.back:
			sim.society.campaigns.recall(sim.society,g,"return")

func cooperation(sim,north,day: int) -> void:
	var link=sim.crossing
	var siege=link.siege
	var d=siege.settlement.disputes
	if opponent!=-1 and not common(sim,opponent):
		dissolve(sim)
		return
	if opponent==-1:
		if trade and sim.society.factions.rule.leader<0 and day>=d.peace_day+15 and d.pressure()==0:
			ally(sim,rival(sim))
		return
	if day<next_strike:
		return
	next_strike=day+5
	var target: Dictionary=sim.distant.areas[opponent]
	var stock: PackedInt32Array=sim.society.specialties.stock[0]
	var gate: Dictionary=north.accounts[link.GATES]
	var loss := mini(12,target.stock[target.product])
	if loss==0 or stock[0]<1 or gate.crafted[0]<1:
		return
	stock[0]-=1
	gate.crafted[0]-=1
	target.stock[target.product]-=loss
	strikes+=1
	siege.events.append([siege.clock,"joint_strike",-1,opponent,loss])
	sim.record_world_event("Совместный удар по области №%d уничтожил %d ед. припасов."%[opponent,loss])

func plot(sim,day: int) -> void:
	var s=sim.society
	var link=sim.crossing
	if not Town.Roster.HAS_CRIMSON or day<next_plot or not link.active() or s.factions.rule.leader==F.CRIMSON:
		return
	if not s.factions.enemies(F.CRIMSON,0) or s.campaigns.has_order("sabotage",0):
		return
	next_plot=day+3
	var book: Dictionary=s.economy.books[F.CRIMSON]
	if book.closed or (book.silver>=1500 and book.plunder==0):
		return
	var team: Array=s.campaigns.volunteers(s,F.CRIMSON,2,link.speaker)
	if team.size()<2:
		return
	s.campaigns.issue(s,"sabotage",F.CRIMSON,0,link.RUIN,team,12.0)
	if s.campaigns.has_order("sabotage",0):
		next_plot=day+30
		link.siege.events.append([link.siege.clock,"plot",0,F.CRIMSON])
		sim.record_world_event("Багровая Звезда направила отряд сорвать мир у древнего круга.")

func status(link) -> String:
	var text := ""
	if indemnity[0]+indemnity[1]>0:
		text+="\nВыплачено контрибуций · Журавль %d · Зима %d"%indemnity
	if returned[0]+returned[1]>0:
		text+="\nВернули трофеев · Журавль %d · Зима %d"%returned
	var captives := [held_ids(link,0).size(),held_ids(link,1).size()]
	if captives[0]+captives[1]>0:
		text+="\nВ плену · из Журавля %d · из Зимы %d"%captives
	if exchanges+ransom[0]+ransom[1]>0:
		text+="\nОбменов %d · выкуп уплачен %d / %d"%[exchanges,ransom[0],ransom[1]]
	if trade:
		text+="\nТорговый договор действует"
	if opponent!=-1:
		text+=" · военный союз против области №%d"%opponent
	return text

func save_state() -> Dictionary:
	return {"indemnity":indemnity.duplicate(),"ransom":ransom.duplicate(),"returned":returned.duplicate(),"trade":trade,
		"exchanges":exchanges,"opponent":opponent,"next_strike":next_strike,"next_plot":next_plot,"strikes":strikes}

func restore(data: Variant) -> bool:
	if not data is Dictionary or not data.get("trade") is bool:
		return false
	for key in ["indemnity","ransom","returned"]:
		if not data.get(key) is Array or data[key].size()!=2 or data[key].any(func(v):return not v is int or v<0 or v>1000000000):
			return false
	for key in ["exchanges","next_strike","next_plot","strikes"]:
		if not data.get(key) is int or data[key]<0:
			return false
	if not data.get("opponent") is int or (data.opponent!=-1 and (not data.trade or data.opponent in [Town.REGION,Land.ID] or data.opponent<1 or data.opponent>preload("res://world_data.gd").REGION_COUNT)):
		return false
	for key in save_state():
		set(key,data[key].duplicate() if data[key] is Array else data[key])
	return true
