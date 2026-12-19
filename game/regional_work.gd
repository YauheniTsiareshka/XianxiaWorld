extends RefCounted

# A single wholesale account per region, separate from city taxes, caravan
# cargo and the personal purses. Local agents settle orders against this stock.
const C=preload("res://cultivation_state.gd")
const Catalog=preload("res://region_market.gd")
const A=preload("res://alchemy.gd")
const Forge=preload("res://region_workshops.gd")
const Data=preload("res://world_data.gd")
const START=36000
const HERBS=Catalog.HERB_BIDS
const INSIGHT=Catalog.INSIGHT
const FOUNDATION=A.MEDICINES
const JOBS=["Алхимик","Кузнец"]
const PRICES={0:100,4:160,5:1000,6:3000}
const PRODUCTS=[0,4,5,6]
const RECORDS=36
var habitat:Variant=null
var region:int
var name:String
var desk:Vector2
var points:Array[Vector2]=[]
var state:Dictionary
var broker:Dictionary={}
var dealer_day:=-1

func _init(id:int,place:String,at:Vector2,shape:PackedVector2Array=PackedVector2Array()) -> void:
	region=id
	name=place
	desk=at
	# Old caches are shared by all searchers. Generate their positions once.
	for i in 4:
		var offset:=Vector2.from_angle(id*0.73+i*1.57)*(2300+i*950)
		var point:=at+offset
		for attempt in 12:
			if shape.is_empty() or Geometry2D.is_point_in_polygon(point,shape):break
			point=at+offset.rotated(attempt*0.52)*0.6
		if not shape.is_empty() and not Geometry2D.is_point_in_polygon(point,shape):point=at
		points.append(point)
	state={"silver":START,"spent":0,"received":0,"ingredients":zeros(A.MATERIALS.size()),
		"pills":zeros(A.RECIPES.size()),"ore":Forge.Mines.empty(),"parts":Forge.Loot.empty(),
		"gear":Forge.Gear.empty(),"ready":zeros(points.size()),"sales":0,"gathered":0,"mined":0,
		"attempts":0,"brewed":0,"smithing":0,"forged":0,"equipped":0,"hired":0,"taken":0,
		"searches":0,"found":0,"quotes":0,"books":0,"deliveries":0,"fee":0,"bulk":0,
		"apprentices":0,"history":[],"contracts":{}}

static func zeros(size:int) -> PackedInt32Array:
	var result:=PackedInt32Array()
	result.resize(size)
	return result

func restore(data:Variant,day:int) -> bool:
	if not data is Dictionary:return false
	for k in state:
		if typeof(data.get(k))!=typeof(state[k]):return false
		if state[k] is int and (data[k]<0 or data[k]>1000000000):return false
		if state[k] is PackedInt32Array:
			if data[k].size()!=state[k].size():return false
			for n in data[k]:
				if n<0 or n>1000000000 or (k=="ready" and n>day+45):return false
	if data.silver!=START+data.received-data.spent or data.brewed>data.attempts or data.forged>data.smithing:return false
	if data.contracts.size()>6:return false
	for uid in data.contracts:
		if not uid is String or not data.contracts[uid] is int or data.contracts[uid]<0 or data.contracts[uid]>day:return false
	if data.history.size()>RECORDS:return false
	for row in data.history:
		if not row is Array or row.size()!=6 or not row[0] is int or row[0]>day or not row[1] is String or not row[2] is String:return false
	state=data.duplicate(true)
	return true

func record(day:int,p:Dictionary,what:String,amount:int,detail:Variant="") -> void:
	if state.history.size()>=RECORDS:state.history.pop_front()
	state.history.append([day,p.name,what,amount,p.get("wallet",0),detail])

func pay(p:Dictionary,amount:int) -> bool:
	if amount<=0 or state.silver<amount:return false
	state.silver-=amount
	state.spent+=amount
	p.wallet=p.get("wallet",0)+amount
	return true

func charge(p:Dictionary,price:int,remote:=false) -> bool:
	var fee:=ceili(price*0.2) if remote else 0
	if price<=0 or p.get("wallet",0)<price+fee:return false
	if remote:
		if broker.is_empty() or is_same(broker,p):return false
		broker.wallet=broker.get("wallet",0)+fee
		state.fee+=fee
		state.deliveries+=1
	p.wallet-=price+fee
	state.received+=price
	state.silver+=price
	return true

func begin_day(day:int) -> void:
	if dealer_day!=day:
		broker={}
		dealer_day=day
		for uid in state.contracts.keys():
			if day-state.contracts[uid]>3:state.contracts.erase(uid)

static func available(p:Dictionary) -> bool:
	if p.has("life") and p.life.death_day>=0:return false
	return p.get("role","")!="Уехал" and p.get("start",-1)<0 and not p.has("journey") and not p.has("hauling")

# Staff belongs to a particular settlement. An apprentice receives the
# workshop's teaching copy and starts at book level one, with their own skill.
func staff(group:Array,day:int,home:=-1,busy:Dictionary={}) -> void:
	begin_day(day)
	var vacancies:=JOBS.duplicate()
	var candidates:=[]
	for p in group:
		if home>=0 and p.home!=home:continue
		if p.has("life") and p.life.death_day>=0:continue
		var role:String=p.get("role",p.get("job",""))
		if role in JOBS:
			vacancies.erase(role)
			continue
		if not available(p) or p.get("student",false) or not p.has("cultivation") or busy.has(p.id):continue
		if p.cultivation.injured or p.cultivation.breaking_through():continue
		if broker.is_empty() and role=="Торговец":broker=p
		if role in ["Житель","Ученик",""] and not p.cultivation.needs_higher_manual() and not p.has("plan"):candidates.append(p)
	for role in vacancies:
		if candidates.is_empty():break
		var chosen:Dictionary=candidates[0]
		var alchemist:bool=role==JOBS[0]
		for p in candidates:
			var c:C=p.cultivation
			if (c.alchemy_level() if alchemist else c.forge_level())>0:
				chosen=p
				break
		candidates.erase(chosen)
		if is_same(chosen,broker):broker={}
		if chosen.has("role"):chosen.role=role
		else:chosen.job=role
		var c:C=chosen.cultivation
		var book:=C.ALCHEMY if alchemist else C.FORGING
		if (c.alchemy_level() if alchemist else c.forge_level())==0:
			c.learn_manual(book)
			state.apprentices+=1
		state.hired+=1
		record(day,chosen,"Назначение",0,role)

func order(p:Dictionary,day:int) -> int:
	# Return an ingredient index, or the end of the recipe array for iron.
	var start:=posmod(p.id+day,5)
	for j in 5:
		var k:=(start+j)%5
		if k==4:
			if state.ore[0]<10:return A.MATERIALS.size()
		elif state.ingredients[k]<([12,24,18,3][k]):return k
	if state.parts[Forge.Loot.Item.WOLF_FANG]<6 or (state.ingredients[4]<3 and p.cultivation.realm()>=Forge.Loot.CORE_REALM):return 4
	return -1

func collect(p:Dictionary,k:int,day:int) -> bool:
	if k<0 or k not in [0,1,2,3,4,A.MATERIALS.size()] or p.cultivation.injured:return false
	if not p.has("bag"):p.bag={}
	if k==A.MATERIALS.size():
		if not p.bag.has("ore"):p.bag.ore=Forge.Mines.empty()
		p.bag.ore[0]+=1
		state.mined+=1
	elif k==4:
		if not p.bag.has("beast_materials"):p.bag.beast_materials=Forge.Loot.empty()
		var core:bool=p.cultivation.realm()>=Forge.Loot.CORE_REALM and state.ingredients[4]<3 and (posmod(day+p.id,5)==0 or state.parts[Forge.Loot.Item.WOLF_FANG]>=6)
		var item:=Forge.Loot.Item.CORE if core else Forge.Loot.Item.WOLF_FANG
		p.bag.beast_materials[item]+=1
	else:
		if k==3 and posmod(day+p.id,7)!=0:return false
		if not p.bag.has("herbs"):p.bag.herbs=zeros(4)
		p.bag.herbs[k]+=1
		state.gathered+=1
	return true

func sell(p:Dictionary,k:int,day:int) -> bool:
	if not p.has("bag") or k<0 or k not in [0,1,2,3,4,A.MATERIALS.size()]:return false
	var field:="herbs"
	var item:=k
	var price:=0
	var stock:String="ingredients"
	var label:=""
	if k==A.MATERIALS.size():
		field="ore"
		item=0
		stock="ore"
		price=Forge.Mines.BASE[0]
		label=Forge.Mines.NAMES[0]
	elif k==4:
		field="beast_materials"
		stock="parts"
		if not p.bag.has(field):return false
		item=Forge.Loot.Item.CORE if p.bag[field][Forge.Loot.Item.CORE]>0 else Forge.Loot.Item.WOLF_FANG
		price=Catalog.HUNT_PRICES.get(item,60)
		label=Forge.Loot.NAMES[item]
	else:
		price=maxi(1,HERBS[k]-state.ingredients[k])
		label=A.MATERIALS[k]
	var slot:=item
	if field=="beast_materials" and item==Forge.Loot.Item.CORE:
		stock="ingredients"
		slot=4
	if not p.bag.has(field) or p.bag[field][item]<=0 or state[stock][slot]>=50 or not pay(p,price):return false
	p.bag[field][item]-=1
	state[stock][slot]+=1
	state.sales+=1
	record(day,p,"Сдано · "+label,price,state[stock][slot])
	return true

func brew(p:Dictionary,k:int,day:int) -> bool:
	var c:C=p.cultivation
	if k not in PRODUCTS or c.injured or c.alchemy.chance(k,c.alchemy_level())<=0:return false
	if not c.alchemy.knows(k) or state.pills[k]>=6:return false
	for i in A.RECIPES[k].size():
		if A.RECIPES[k][i]>state.ingredients[i]:return false
	for i in A.RECIPES[k].size():state.ingredients[i]-=A.RECIPES[k][i]
	state.attempts+=1
	var ok:=c.alchemy.shop_batch(k,c.alchemy_level(),region)
	var fee:=0
	if ok:
		state.pills[k]+=1
		state.brewed+=1
		if pay(p,20):fee=20
	record(day,p,A.TITLES[k],fee,[ok,c.alchemy.skill,c.alchemy.experience,state.ingredients.duplicate()])
	return true

func forge(p:Dictionary,day:int) -> bool:
	var c:C=p.cultivation
	if c.injured or state.gear[0]>=3 or not Forge.can_forge(region,c,state.parts,0,state.ore):return false
	var rng:=RandomNumberGenerator.new()
	rng.seed=hash(Vector4i(region,day,p.id,state.smithing))
	var ok:=Forge.forge_into(region,c,state.parts,0,rng,state.ore,state.gear)
	state.smithing+=1
	var fee:=0
	if ok:
		state.forged+=1
		if pay(p,25):fee=25
	record(day,p,Forge.COMMON,fee,[ok,c.forging.skill,c.forging.experience])
	return true

func buy_pill(p:Dictionary,k:int,day:int,remote:=false) -> bool:
	var c:C=p.cultivation
	if k not in PRODUCTS or state.pills[k]<=0 or c.hp<=0 or c.breaking_through():return false
	if k==INSIGHT and (not c.can_take_insight(day) or c.insight_day==day):return false
	if k==0 and not c.injured:return false
	if k>=FOUNDATION and (not c.ready_for_pill() or c.realm()!=k-FOUNDATION or c.pills[c.realm()]>0):return false
	var price:int=PRICES[k]
	if not charge(p,price,remote):return false
	state.pills[k]-=1
	var effect:=0.0
	if k==INSIGHT:
		effect=c.take_insight(day)
		if p.has("rank"):p.rank=c.rank
	elif k==0:
		c.injury.heal()
		c.hp=minf(c.max_hp(),c.hp+Catalog.MEDICINE_AMOUNTS[0])
	else:
		c.pills[k-FOUNDATION]+=1
	state.taken+=1
	record(day,p,"Куплено · "+A.TITLES[k],-price,effect)
	return true

func work(p:Dictionary,day:int) -> void:
	var c:C=p.cultivation
	var role:String=p.get("role",p.get("job",""))
	var saving:bool=p.has("plan") and p.plan.kind=="save"
	var pill:bool=c.at_realm_boundary() and not c.needs_higher_manual() and c.realm()<2 and c.pills[c.realm()]==0
	var limit:=6 if pill else 4
	# Keep a supplier employed for a batch instead of distributing one ore
	# per resident. Release a slot after three missed shifts or a purchase.
	if (saving or (pill and p.get("wallet",0)<PRICES[FOUNDATION+c.realm()])) and state.silver>=30 and state.bulk<1000 and (state.contracts.has(p.uid) or state.contracts.size()<limit):
		if collect(p,A.MATERIALS.size(),day) and pay(p,30):
			state.contracts[p.uid]=day
			p.bag.ore[0]-=1
			state.bulk+=1
			record(day,p,"Руда по заказу",30)
			return
	if role==JOBS[0]:
		# Recipes stay in the workplace. Success and experience belong to the artisan.
		for k in PRODUCTS:c.alchemy.learn(k)
		for k in [FOUNDATION,INSIGHT,0,6]:
			if brew(p,k,day):return
	elif role==JOBS[1]:
		if forge(p,day):return
	if not saving and not pill and (posmod(day+p.id,3)!=0 or state.silver<START/2):return
	if state.silver<12:return
	var k:=order(p,day)
	if k>=0 and collect(p,k,day):
		sell(p,k,day)


func offer(c:C) -> int:
	if c.rank<20:return C.BOGATYR if region==Data.LAKE_REGION else 1
	return C.SOUL_ALCHEMY if c.rank<40 else -1

static func price_for(book:int) -> int:
	return A.BOOK_PRICES[1] if book==C.SOUL_ALCHEMY else Catalog.CATALOG[1].price

func purchase(p:Dictionary,day:int,remote:=false) -> bool:
	var c:C=p.cultivation
	var book:=offer(c)
	if book<0 or not c.needs_higher_manual() or c.manual_levels[book]>0 or c.injured or c.breaking_through():return false
	var price:=price_for(book)
	if not charge(p,price,remote):return false
	c.learn_manual(book)
	c.select_manual(book)
	state.books+=1
	record(day,p,"Куплено · "+C.MANUALS[book].name,-price,name)
	return true

func choose(p:Dictionary,day:int,can_travel:bool,remote:bool) -> void:
	var c:C=p.cultivation
	if not c.needs_higher_manual() or c.rank>=40:return
	for i in c.manual_levels.size():
		if c.manual_levels[i]>0 and C.MANUALS[i].ceiling>=c.required_manual_rank():return
	var book:=offer(c)
	var price:=price_for(book)
	if remote:price+=ceili(price*0.2)
	var eager:bool=p.life.desperation(day,c)>0.0 or p.get("personality","").contains("упорн")
	var explore:bool=can_travel and not remote and c.rank<30 and p.get("wallet",0)<price and (eager or posmod(hash(p.uid),100)<48)
	p.plan={"kind":"search" if explore else "ask","book":book,"price":price,"market":name,
		"next":day+1,"region":region,"attempts":0,"rank":c.rank,"review":day+25}

func start_trip(p:Dictionary,day:int,base:Vector2,search:bool) -> void:
	var site:=-1
	var point:=desk
	if search:
		site=posmod(hash([p.uid,p.plan.attempts,day]),points.size())
		point=points[site]
		state.searches+=1
	var days:=maxi(1,ceili(base.distance_to(point)/(4800.0 if p.get("horse",false) else 3000.0)))
	p.journey={"base":base,"point":point,"start":day,"days":days,"site":site,"visited":false}
	record(day,p,"Поиск тайника" if search else "За мануалом",0,point)

static func position(p:Dictionary,at:float) -> Vector2:
	var trip:Dictionary=p.journey
	return trip.base.lerp(trip.point,1.0-absf(1.0-clampf((at-trip.start)/trip.days,0,2)))

func travel(p:Dictionary,day:int) -> void:
	var trip:Dictionary=p.journey
	var c:C=p.cultivation
	if habitat!=null:
		habitat.encounter(p,position(p,day-1),position(p,day),false,{},p.get("horse",false))
	if not trip.visited and day>=trip.start+trip.days:
		trip.visited=true
		var site:int=trip.site
		var plan:Dictionary=p.plan
		if site<0:
			if purchase(p,day):plan.kind="return"
			else:plan.kind="save"
		else:
			plan.attempts+=1
			# One find per cache per renewal, including competing travellers.
			var book:=3+posmod(site+region,3)
			var success:bool=state.ready[site]<=day and not c.injured and c.needs_higher_manual() and C.MANUALS[book].ceiling>=c.required_manual_rank() and posmod(hash([p.uid,site,day]),100)<45
			if success and c.learn_manual(book):
				c.select_manual(book)
				state.ready[site]=day+30
				state.found+=1
				plan.kind="return"
				record(day,p,"Найдено · "+C.MANUALS[book].name,0,site)
			else:
				record(day,p,"Пустой тайник",0,site)
				if plan.attempts>=2:plan.kind="ask"
	if day>=trip.start+2*trip.days:
		p.erase("journey")
		if p.plan.kind=="return":p.erase("plan")
		else:p.plan.next=day+3

# True means away for this day. Travellers cannot work, train or sell from the road.
func turn(p:Dictionary,day:int,base:Vector2,can_travel:bool,remote:=false) -> bool:
	begin_day(day)
	var c:C=p.cultivation
	if p.has("journey"):
		travel(p,day)
		return true
	if c.breaking_through() or c.hp<=0:return false
	if c.injured:
		buy_pill(p,0,day,remote)
		return false
	if p.has("plan") and (p.plan.region!=region or p.plan.rank!=c.rank or not c.needs_higher_manual()):p.erase("plan")
	if habitat!=null and can_travel and not p.has("job") and habitat.hunt(self,p,base):return true
	if not p.has("plan") and c.needs_higher_manual():choose(p,day,can_travel,remote)
	if p.has("plan"):
		var plan:Dictionary=p.plan
		if day>=plan.next:
			if plan.kind=="save" and day>=plan.review and can_travel and c.rank<30 and not remote and p.get("wallet",0)<plan.price and not state.contracts.has(p.uid):
				plan.kind="search"
				plan.review=day+30
				plan.attempts=0
			if plan.kind=="search" and can_travel and not remote:
				start_trip(p,day,base,true)
				return true
			if plan.kind in ["ask","search"]:
				plan.kind="save"
				plan.next=day+1
				state.quotes+=1
				record(day,p,"Узнал цену · "+C.MANUALS[plan.book].name,0,plan.price)
			elif plan.kind=="save" and p.get("wallet",0)>=plan.price:
				if can_travel and not remote and base.distance_to(desk)>100:
					start_trip(p,day,base,false)
					return true
				if purchase(p,day,remote):p.erase("plan")
	if not remote:work(p,day)
	if p.has("plan"):return false
	if not remote and broker.is_empty() and can_travel and not p.has("journey"):broker=p
	if c.ready_for_pill():
		buy_pill(p,FOUNDATION+c.realm(),day,remote)
	elif p.get("wallet",0)>=PRICES[INSIGHT] and c.rank<9 and posmod(day+p.id,5)==0:
		buy_pill(p,INSIGHT,day,remote)
	elif not remote and p.get("wallet",0)>=180 and c.rank<8 and state.gear[0]>0 and c.gear.owned[0]==0 and charge(p,180):
		state.gear[0]-=1
		state.equipped+=1
		c.gear.owned[0]+=1
		c.gear.auto_equip(c)
		record(day,p,"Куплено · "+Forge.COMMON,-180)
	return false

static func valid(p:Dictionary,day:int) -> bool:
	if not p.get("job","") in ["","Алхимик","Кузнец"]:return false
	if not p.has("plan"):return not p.has("journey")
	var q:Variant=p.plan
	if not q is Dictionary or q.get("kind") not in ["ask","search","save","return"]:return false
	for k in ["region","rank","book","next","review","attempts","price"]:
		if not q.get(k) is int or q[k]<0:return false
	if q.region<1 or q.region>Data.REGION_COUNT or q.book not in [1,C.BOGATYR,C.SOUL_ALCHEMY] or q.rank>C.MAX_RANK or not q.get("market") is String:return false
	var price:=price_for(q.book)
	if q.price not in [price,price+ceili(price*0.2)]:return false
	if not p.has("journey"):return q.kind!="return"
	var j:Variant=p.journey
	if not j is Dictionary or not j.get("visited") is bool:return false
	for k in ["start","days","site"]:
		if not j.get(k) is int:return false
	for k in ["base","point"]:
		if not j.get(k) is Vector2 or not j[k].is_finite():return false
	return j.start>=0 and j.start<=day and j.days>=1 and j.days<=200 and day<j.start+2*j.days and j.site>=-1 and j.site<4

static func description(p:Dictionary) -> String:
	var info:=" · %d серебра"%p.get("wallet",0)
	if p.has("job"):info+=" · "+p.job
	if not p.has("plan"):return info
	var q:Dictionary=p.plan
	if p.has("journey") and p.journey.visited:return info+" · Возвращается"
	if q.kind=="search":return info+" · Ищет тайник"
	if q.kind=="ask":return info+" · Узнаёт цены"
	return info+" · "+("В пути" if p.has("journey") else "Копит")+" · "+C.MANUALS[q.book].name+" · %s (%d)"%[q.market,q.price]
