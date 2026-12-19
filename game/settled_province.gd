extends RefCounted
const Work=preload("res://regional_work.gd")
var exchange:Work
const Traveller=preload("res://traveller_state.gd")

# A region away from the player runs on settlement days. The renderer samples
# trips at the exact campaign time. No movement ticks or second hero required.
const Cultivation = preload("res://cultivation_state.gd")
const Training = preload("res://npc_cultivation.gd")
const Life = preload("res://lifespan.gd")
const GOODS := ["Травы","Руда","Древесина"]
const PRODUCE := {"Травники":0,"Рудокопы":1,"Лесорубы":2}
const CITY := ["Лорд","Алхимик","Кузнец","Торговец","Управляющий","Стражник","Стражник","Стражник"]
const SCHOOL := ["Глава","Старейшина","Алхимик","Кузнец","Стражник"]
const VILLAGE := ["Староста","Поставщик","Дозорный"]
const FAMILY := ["Сюэ","Чэнь","Лян","Бэй","Юань","Фэн","Ло","Вэй","Лу","Су","Линь","Чжу","Сун","Цзян","Хэ","У"]
const GIVEN := ["Юэ","Шань","Мин","Сюань","Инь","Син","Чжэнь","Чжун","Янь","Цин","Сю","Лань","Цзин","Юнь","Лэй","Фан","Шу","Мэй","Хуа","Бо","Яо"]
const DAILY_METRES := 2700.0
const BATCH := 9
const UNIT_PRICE := 4

const Ecology = preload("res://winter_ecology.gd")
const Crossing = preload("res://interregional_travel.gd")
const Sand = preload("res://sand_economy.gd")
const Sands = preload("res://sand_land.gd")
const Lake=preload("res://belozerye_land.gd")
var lake:=false
var legends:Lake.Legends
const Spirits=preload("res://province_spirits.gd")
var spirits:Spirits
var sand: Sand
var crossing: Crossing
var ecology: Ecology
const Context=preload("res://region_context.gd")
var profile:Dictionary
var land
var day := 0
var people: Array[Dictionary] = []
var accounts: Array[Dictionary] = []
var deliveries := 0
var watch:=preload("res://spirit_watch.gd").new()
var extensions:={}
var population := 0
const Yin=preload("res://yin_branch.gd")
var yin:Yin
var bodies:=preload("res://yin_bodies.gd").new()
var founders := 0
var emigrants := {}
var treasury := 0

func _init(geography, start_day: int) -> void:
	land = geography
	profile=Context.describe(land)
	var hub:Dictionary=land.sites[profile.city_ids[0]] if not profile.city_ids.is_empty() else {}
	exchange=Work.new(land.ID,hub.get("name","Торговый двор"),hub.get("point",Vector2.ZERO),land.polygon)
	spirits=Spirits.new(land,start_day)
	exchange.habitat=spirits
	lake=profile.legends
	if lake:
		legends=Lake.Legends.new()
	if profile.mines:
		sand=Sand.new()
	elif profile.winter:
		crossing = Crossing.new(land)
		ecology = Ecology.new(land,start_day)
	day = start_day
	for home in land.sites.size():
		var site: Dictionary = land.sites[home]
		var village: bool = site.kind == "деревня"
		var school: bool = site.kind == "секта"
		var branch:bool=school and site.trade==Yin.SOURCE
		if branch:yin=Yin.new(home,site.point)
		var roles := VILLAGE if village else (SCHOOL if school else CITY)
		var account := {"silver":300 if village else 6000,"stock":[0,0,0] if village else [18,18,18],
			"crafted":[0,0,0],"pills":0,"living":site.population}
		accounts.append(account)
		treasury += account.silver
		for i in site.population:
			var id := people.size()
			var role: String = roles[i] if i<roles.size() else ("Ученик" if school else ("Житель" if not village else ["Травник","Рудокоп","Лесоруб"][PRODUCE[site.trade]]))
			if branch:role=Yin.ROLES[i] if i<Yin.ROLES.size() else Yin.PUPIL
			var rank := 1+posmod(id*7,9)
			if role=="Глава":
				rank = 31 + id%7
			elif role in ["Старейшина","Лорд"]:
				rank = 21 + id%8
			elif school or role in ["Алхимик","Кузнец","Стражник"]:
				rank = 11 + id%10
			if role=="Алхимик" and school:
				rank=30
			if branch and role==Yin.PUPIL:rank=4+(i-6)*2
			var c := Cultivation.new(rank,0.8+(id%9)*0.05)
			if branch:
				c.learn_manual(Cultivation.YIN)
				c.manual_levels[Cultivation.YIN]=rank
				c.select_manual(Cultivation.YIN)
				if role==Yin.PUPIL:yin.admit(id,c,day,"province/%d/%d"%[land.ID,id])
			if lake and (school or role in ["Стражник","Лорд"]):
				var local_book:int=Lake.Legends.SHOPS[home]
				if rank <= Cultivation.MANUALS[local_book].ceiling:
					c.manual_levels.fill(0)
				c.manual_levels[local_book]=mini(rank,Cultivation.MANUALS[local_book].ceiling)
				c.select_manual(local_book)
				c.hp=c.max_hp()
			if ecology!=null and school and home in [3,6]:
				var manual := Cultivation.FROST if home==3 else Cultivation.ECLIPSE
				c.manual_levels.fill(0)
				c.manual_levels[manual]=rank
				c.select_manual(manual)
			if role in ["Алхимик","Кузнец"]:
				var craft := Cultivation.SOUL_ALCHEMY if role=="Алхимик" else Cultivation.HEAVENLY_FORGE
				c.manual_levels[craft]=rank
				c.select_manual(craft)
			c.traits.assign_resident(("lake/" if lake else ("sand/" if sand!=null else ""))+str(home)+"/"+str(i))
			var life := Life.new()
			var person_name: String = FAMILY[id%FAMILY.size()]+" "+GIVEN[floori(float(id)/FAMILY.size())]
			if sand!=null:
				person_name="Ша "+person_name
			if lake:
				person_name=Lake.local_name(id)
			life.start_resident(person_name,c,day)
			var trip := PackedVector2Array()
			if role == "Поставщик":
				trip = land.graph.get_point_path(home,land.nearest_city(site.point))
			var length := 0.0
			for j in range(1,trip.size()):
				length += trip[j-1].distance_to(trip[j])
			people.append({"id":id,"uid":"province/%d/%d"%[land.ID,id],"bag":{},"wallet":0,"home":home,"name":person_name,"role":role,"cultivation":c,
				"life":life,"route":trip,"duration":maxi(1,ceili(length/DAILY_METRES)),
				"start":-1,"cargo":0,"cash":0,"merits":0})
	population = people.size()
	founders = population

func room(i: int) -> int:
	var site: Dictionary=land.sites[i]
	return 0 if site.kind=="секта" else maxi(0,site.population+ceili(site.population*0.5)+extensions.get(i,0)-accounts[i].living)

func free_beds() -> int:
	var total:=0
	for i in accounts.size():total+=room(i)
	return total

func vacancy() -> int:
	var best:=-1
	var available:=0
	for i in accounts.size():
		var site: Dictionary=land.sites[i]
		if site.kind=="секта": continue
		var slots:=room(i)
		if slots>available:
			best=i
			available=slots
	return best

func receive(m: Dictionary,home: int,restoring:=false) -> bool:
	if home<0 or home>=accounts.size() or land.sites[home].kind=="секта":return false
	if not restoring and room(home)<=0:return false
	var packet:=m.duplicate()
	if not Traveller.attach(packet,day):return false
	var c:Cultivation=packet.cultivation
	var life:Life=packet.life
	if life.last_day(c)<=day:return false
	var site: Dictionary=land.sites[home]
	var role: String="Житель" if site.kind=="город" else ["Травник","Рудокоп","Лесоруб"][PRODUCE[site.trade]]
	people.append({"id":people.size(),"home":home,"name":m.name,"role":role,"cultivation":c,
		"life":life,"route":PackedVector2Array(),"duration":1,"start":-1,"cargo":0,"cash":0,"merits":0,
		"origin":m.origin,"migrant":m.key,"uid":packet.uid,"bag":m.get("bag",{}).duplicate(true),
		"horse":m.get("horse",false),"wallet":m.get("wallet",0)})
	people[-1].merits=m.get("credit",0)
	if m.has("personality"):people[-1].personality=m.personality
	accounts[home].living+=1
	population+=1
	return true

func volunteer() -> Dictionary:
	for id in founders:
		var p: Dictionary=people[id]
		if lake and legends.trips.has(id):
			continue
		if watch.tracks.has(id) or watch.escorts.has(id) or p.has("journey") or p.role!="Житель" or p.life.death_day>=0 or p.cultivation.injured or p.cultivation.breaking_through() or p.cultivation.rank>10:
			continue
		if crossing!=null and (p.home==crossing.GATES or crossing.campaign.recruits.has(id) or crossing.explorers.has(id) or crossing.campaign.jobs.has(id) or ecology.trips.has(id)):
			continue
		if posmod(hash([day,p.name]),5)!=0: continue
		# Keep the stable slot for memories and historical references.
		emigrants[id]=day
		p.role="Уехал"
		accounts[p.home].living-=1
		population-=1
		return p
	return {}

func advance(today: int,war:=true) -> void:
	while day < today:
		begin_day()
		for p in people:
			advance_person(p)
		finish_day(war)

func begin_day() -> void:
	day += 1
	bodies.expire(day)
	if yin!=null:yin.dawn(self)
	exchange.begin_day(day)
	if day%3==1:
		var busy:=watch.escorts.duplicate()
		busy.merge(watch.tracks)
		if crossing!=null:
			for roster in [crossing.explorers,crossing.campaign.jobs,crossing.campaign.recruits,crossing.south_ready,ecology.trips]:
				busy.merge(roster)
		if lake:busy.merge(legends.trips)
		for home in accounts.size():
			if land.sites[home].kind!="деревня":exchange.staff(people,day,home,busy)
	spirits.advance(day)
	if ecology!=null:
		ecology.begin_day(day)

func advance_person(p: Dictionary) -> void:
	var life: Life = p.life
	if life.death_day >= 0 or emigrants.has(p.id):
		return
	life.today = day
	var account: Dictionary = accounts[p.home]
	var c: Cultivation = p.cultivation
	Traveller.recover(p)
	if yin!=null and yin.council.residents.has(p.id):
		if life.last_day(c)<=day:kill(p,"старость")
		else:yin.council.train(self,yin,p)
		return
	if yin!=null and yin.students.has(p.id):
		if life.last_day(c)<=day:kill(p,"старость")
		else:yin.study(self,p)
		return
	if life.last_day(c)>day:
		if watch.escorts.has(p.id) or watch.track(self,p):return
	if p.has("journey") and life.last_day(c)>day:
		exchange.travel(p,day)
		return
	if crossing!=null and (crossing.explorers.has(p.id) or crossing.campaign.jobs.has(p.id)) and life.last_day(c)>day:
		return
	if ecology!=null and not ecology.trips.has(p.id) and p.start<0 and c.injured and account.pills>0:
		account.pills-=1
		c.injury.heal()
	if ecology!=null and not ecology.trips.has(p.id) and p.merits>=15 and account.pills>0 and c.qi<0.8*c.max_qi() and not c.injured and life.last_day(c)>day:
		p.merits-=15
		account.pills-=1
		c.recover_qi(0.5,1.0)
	if ecology!=null and life.last_day(c)>day and not ecology.trips.has(p.id) and p.start<0:
		ecology.workshop(p)
	if life.last_day(c) <= day:
		kill(p)
		return
	if p.start<0 and (ecology==null or not ecology.trips.has(p.id)) and (not lake or not legends.trips.has(p.id)):
		Traveller.use_supplies(p)
		var free:bool=p.role in ["Житель","Травник","Лесоруб","Рудокоп"]
		if crossing!=null and crossing.campaign.civilian(p,crossing.GATES):free=false
		if p.role in ["Стражник","Дозорный","Ученик","Старейшина"] and spirits.hunt(exchange,p,land.sites[p.home].point):return
		if exchange.turn(p,day,land.sites[p.home].point,free):return
	if c.ready_for_pill() and p.start<0 and (ecology==null or not ecology.trips.has(p.id)) and (not lake or not legends.trips.has(p.id)):
		if resolve_training(p):
			return
	var found:=false
	if p.start<0 and (ecology==null or not ecology.trips.has(p.id)) and (not lake or not legends.trips.has(p.id)):
		found=spirits.explore(p,position(p,day),day)
	if lake and (not p.has("plan") or legends.trips.has(p.id)) and legends.step(self,p):
		return
	if ecology!=null and ecology.trips.has(p.id):
		ecology.step_trip(p)
		return
	var leading_ritual:bool=yin!=null and p.home==yin.site and p.role=="Глава" and not yin.transfers.pending.is_empty()
	if not leading_ritual and ecology!=null and p.role in ["Глава","Старейшина","Ученик","Стражник"]:
		ecology.begin_trip(p,land.sites[p.home].point)
	if p.role == "Поставщик":
		supply(p,account)
	if p.start >= 0 or found:
		return
	Traveller.use_supplies(p)
	var duration:=0.45 if p.role=="Ученик" else 0.18
	if Training.beast_student(c) and p.role in ["Глава","Старейшина","Ученик","Лорд","Житель"]:duration=0.7
	Training.practice(c,duration,day)
	if c.ready_for_pill() and (ecology==null or not ecology.trips.has(p.id)):
		if resolve_training(p):
			return
	match p.role:
		"Травник","Рудокоп","Лесоруб":
			var product: int = PRODUCE[land.sites[p.home].trade]
			if sand!=null:
				sand.work(p,account,day,product)
				return
			account.stock[product] = mini(180,account.stock[product]+1)
		"Алхимик":
			if account.stock[0]>=3:
				account.stock[0] -= 3
				account.pills += 1
		"Кузнец":
			if sand!=null:
				sand.forge(account)
				return
			if account.stock[1]>=4 and account.stock[2]>=1:
				account.stock[1] -= 4
				account.stock[2] -= 1
				account.crafted[0] += 1

func finish_day(war:bool,sim=null) -> void:
	if yin!=null:yin.dusk(self,sim)
	if crossing!=null:
		crossing.northern_day(self,war)

func resolve_training(p: Dictionary) -> bool:
	Traveller.use_supplies(p)
	if ecology!=null:
		ecology.supply_pill(p)
	var result := Training.daily_attempt(p,day)
	if result==Cultivation.Transition.SUCCEEDED and ecology!=null:
		ecology.totals.breakthroughs+=1
	if result==Cultivation.Transition.FAILED and p.life.last_day(p.cultivation)<=day:
		kill(p)
	return result!=Cultivation.Transition.UNAVAILABLE

func kill(p: Dictionary,cause:="бой",here:=Vector2.INF,killer:="",face:="") -> void:
	if p.life.death_day>=0:
		return
	if not here.is_finite():here=position(p,day)
	if p.life.last_day(p.cultivation)<=day:cause="старость"
	var key:=bodies.fallen(p.get("soul_uid",p.uid),p.name,p.cultivation,land.ID,here,day,cause,yin!=null and yin.is_wanted(p.id),killer,face,p.life.birth_day)
	if yin!=null:
		if key!="":bodies.ground[key].links=yin.community.circle(self,p)
		if yin.council.residents.has(p.id):
			p.role=yin.council.residents[p.id].role
			yin.council.residents.erase(p.id)
		yin.lost(p,here,day)
	if crossing!=null:
		crossing.campaign.lost(self,p)
		ecology.trips.erase(p.id)
	if lake:
		legends.trips.erase(p.id)
	watch.release(p.id)
	p.erase("journey")
	p.erase("plan")
	spirits.release(p.cultivation,land.sites[p.home].point)
	p.cultivation.hp=0.0
	p.life.death_day=day
	population-=1
	accounts[p.home].living-=1
	if p.start>=0:
		return_home(p,accounts[p.home])

func supply(p: Dictionary, account: Dictionary) -> void:
	var site: Dictionary = land.sites[p.home]
	var kind: int = PRODUCE[site.trade]
	if p.start>=0 and p.cargo>0 and day<=p.start+p.duration and watch.risk(self,p):
		spirits.stats.lost+=p.cargo
		p.cargo=0
		return_home(p,account)
		return
	if p.start < 0:
		if ecology!=null and account.stock[kind] >= BATCH and (ecology.weather==2 or not ecology.prepare(p.cultivation,p.home,0,true)):
			ecology.totals.blocked+=1
			return
		if account.stock[kind] >= BATCH:
			if sand!=null and account.crafted[0]>0:
				account.crafted[0]-=1
			account.stock[kind] -= BATCH
			watch.hire(self,p,account)
			p.cargo = BATCH
			p.start = day
	elif day == p.start + p.duration:
		var buyer: Dictionary = accounts[land.nearest_city(site.point)]
		var units := mini(p.cargo,floori(float(buyer.silver)/UNIT_PRICE))
		if units > 0 and buyer.living > 0:
			p.cash = units*UNIT_PRICE
			buyer.silver -= p.cash
			buyer.stock[kind] += units
			p.cargo -= units
			deliveries += 1
			if sand!=null:
				sand.trade(p,buyer)
	elif day >= p.start + 2*p.duration:
		return_home(p,account)

func return_home(p: Dictionary, account: Dictionary) -> void:
	watch.release(p.id)
	if sand!=null and sand.tools.erase(p.id):
		account.crafted[0]+=1
	account.silver += p.cash
	account.stock[PRODUCE[land.sites[p.home].trade]] += p.cargo
	p.start = -1
	p.cargo = 0
	p.cash = 0

func position(p: Dictionary, at: float) -> Vector2:
	if emigrants.has(p.id): return Vector2.INF
	if yin!=null and yin.council.residents.has(p.id):return yin.council.location(yin,p.id,at)
	if yin!=null and yin.students.has(p.id):return yin.location(p.id,at)
	if watch.escorts.has(p.id) or watch.tracks.has(p.id):return watch.location(self,p,at)
	if p.has("journey"):return Work.position(p,at)
	if lake and legends.trips.has(p.id):
		return legends.location(land,p,at)
	if sand!=null and p.role=="Рудокоп" and sand.shift(p,floori(at)):
		var t:=clampf(4.0*minf(at-floor(at),ceil(at)-at),0.0,1.0)
		return land.sites[p.home].point.lerp(land.mines[p.home],t)+Vector2.from_angle(p.id*2.4)*3
	if crossing!=null and (crossing.explorers.has(p.id) or crossing.campaign.jobs.has(p.id)):
		return crossing.guest_point(p.id,at)
	if ecology!=null and ecology.trips.has(p.id):
		return ecology.location(p,land.sites[p.home].point,at)
	if p.start >= 0:
		var route: PackedVector2Array = p.route
		var progress := clampf((at-p.start)/p.duration,0,2)
		var length := 0.0
		for i in range(1,route.size()):
			length += route[i-1].distance_to(route[i])
		var remaining := length * (1.0-absf(1.0-progress))
		for i in range(1,route.size()):
			var distance := route[i-1].distance_to(route[i])
			if distance >= remaining:
				return route[i-1].move_toward(route[i],remaining)
			remaining -= distance
		return route[-1]
	var site: Dictionary = land.sites[p.home]
	if crossing!=null and crossing.siege.alarms[1]>at and p.home==crossing.GATES and p.role=="Лорд" and not p.cultivation.injured:
		var progress := clampf(minf(at-crossing.siege.started[1],crossing.siege.alarms[1]-at)*8.0,0.0,1.0)
		return site.point+site.point.direction_to(crossing.palace)*(3.0+6.0*progress)
	if crossing!=null and crossing.siege.alarms[1]>at and crossing.siege.shelter(p,crossing.GATES):
		var away := minf(1.0,minf(at-crossing.siege.started[1],crossing.siege.alarms[1]-at)*6.0)
		return site.point+Vector2(float(p.id%10)*2.0-9.0,-52.0-float(p.id%5)*2.0)*maxf(0,away)
	var radius := 3.0+float(p.id%4)*1.25
	if p.role in ["Стражник","Дозорный"]:
		radius = 16.0 if site.kind=="город" else 9.0
	if p.get("origin",land.ID)==Lake.ID:
		var patrol:bool=p.role in ["Стражник","Дозорный"]
		var center:Vector2=site.point if patrol else site.point+Vector2.DOWN*3
		if not patrol and site.kind!="город":
			radius=minf(radius,5.25)
		return Lake.stroll(center,p.id,radius,at,patrol)
	var phase: float = 2.4*p.id + (at*5.0 if p.role in ["Стражник","Дозорный"] else sin(at*TAU+p.id)*0.35)
	return site.point + Vector2.from_angle(phase)*radius

func save_state() -> Dictionary:
	var roster := []
	for p in people:
		roster.append({"id":p.id,"role":p.role,"life":p.life.save_state(),"cultivation":p.cultivation.save_state(),
			"start":p.start,"cargo":p.cargo,"cash":p.cash,"merits":p.merits,
			"horse":p.get("horse",false),"uid":p.uid,"wallet":p.wallet,"bag":p.bag.duplicate(true)})
		for field in ["plan","journey"]:
			if p.has(field):roster[-1][field]=p[field].duplicate(true)
		if p.has("soul_uid"):roster[-1].soul_uid=p.soul_uid
		if p.has("personality"):roster[-1].personality=p.personality
		if p.id>=founders:
			roster[-1].merge({"home":p.get("former",p.home),"name":p.name,"origin":p.origin,"migrant":p.migrant})
	return {"bodies":bodies.ground.duplicate(true),"yin":yin.save_state() if yin!=null else null,"watch":watch.save_state(),"exchange":exchange.state.duplicate(true),"layout":land.LAYOUT,"habitat":spirits.save_state(),"legends":legends.save_state() if lake else null,"day":day,"accounts":accounts.duplicate(true),
		"people":roster,"emigrants":emigrants.duplicate(),"deliveries":deliveries,"sand":sand.save_state() if sand!=null else null,
		"crossing":crossing.save_state() if crossing!=null else null,"ecology":ecology.save_state() if ecology!=null else null}

# Only called on a fresh instance. Never mutate the running province on failure.
func restore(data: Variant) -> bool:
	if not data is Dictionary or data.get("layout")!=land.LAYOUT or data.get("day")!=day:
		return false
	if not bodies.restore(data.get("bodies",{})):return false
	if yin!=null and not yin.restore(data.get("yin"),self,data.get("people",[])):return false
	if data.has("exchange") and not exchange.restore(data.exchange,day):return false
	if not data.get("accounts") is Array or data.accounts.size()!=accounts.size() or not data.get("people") is Array or data.people.size()<founders:
		return false
	if not data.get("deliveries") is int or data.deliveries<0:
		return false
	if data.has("habitat"):
		if not spirits.restore_world(data.habitat):return false
	elif not spirits.restore(data.get("contracts",PackedInt32Array())):
		return false
	if sand!=null and not sand.restore(data.get("sand"),self):
		return false
	deliveries = data.deliveries
	var moved: Variant=data.get("emigrants",{})
	if not moved is Dictionary: return false
	for id in moved:
		if not id is int or id<0 or id>=founders or people[id].role!="Житель" or not moved[id] is int or moved[id]<0 or moved[id]>day: return false
		emigrants[id]=moved[id]
		people[id].role="Уехал"
		accounts[people[id].home].living-=1
		population-=1
	var keys:={}
	for id in range(founders,data.people.size()):
		var rec: Variant=data.people[id]
		if not rec is Dictionary or not rec.get("home") is int or rec.home<0 or rec.home>=accounts.size() or land.sites[rec.home].kind=="секта": return false
		if not rec.get("name") is String or rec.name=="" or not rec.get("origin") is int or rec.origin<1 or rec.origin>20: return false
		if not rec.get("migrant") is int or rec.migrant<1 or keys.has(rec.migrant): return false
		keys[rec.migrant]=true
		if not receive({"rank":1,"born":day,"name":rec.name,"origin":rec.origin,"key":rec.migrant},rec.home,true):return false
	if yin!=null:
		for id in yin.students.keys()+yin.applications.keys():
			if id<0 or id>=people.size():return false
			if yin.students.has(id) and (data.people[id].get("role")!=Yin.PUPIL or data.people[id].get("life",{}).get("death_day")!=-1):return false
	var total := 0
	for p in people:
		var record: Variant = data.people[p.id]
		if not record is Dictionary or record.get("id") != p.id or not record.get("life") is Dictionary:
			return false
		if not Traveller.valid_assets(record) or not Work.valid(record,day):return false
		for field in ["plan","journey"]:
			if record.has(field):p[field]=record[field].duplicate(true)
		p.uid=record.get("uid",p.uid)
		if record.has("soul_uid"):
			if yin==null:return false
			p.soul_uid=record.soul_uid
			for client in yin.transfers.clients:
				if client.uid==p.soul_uid:p.name=client.name
		p.horse=record.get("horse",false)
		p.wallet=record.get("wallet",0)
		p.bag=record.get("bag",{}).duplicate(true)
		if record.has("personality"):p.personality=record.personality
		if yin!=null and record.get("role")==Yin.PUPIL and p.role!=Yin.PUPIL:
			if p.role not in Yin.FREE or emigrants.has(p.id):return false
			yin.transfer(self,p)
		if yin!=null and yin.council.residents.has(p.id):
			if p.role not in Yin.FREE:return false
			p.role=yin.council.ROLE
		if record.get("role",p.role)!=p.role:
			if not (p.role=="Ученик" and record.role=="Старейшина") and not (p.role in ["Житель","Ученик"] and record.role in Work.JOBS):return false
			p.role=record.role
		var alive: bool = record.life.get("death_day")==-1
		if not p.life.restore(record.life,day,alive) or not p.cultivation.restore_state(record.get("cultivation")):
			return false
		if yin!=null and alive and p.role==Yin.PUPIL:
			if not yin.students.has(p.id) or p.cultivation.manual_levels[Cultivation.YIN]<1:return false
			if yin.archive.tablets[yin.students[p.id].cell].uid!=p.uid:return false
			yin.ThreadArt.bind(p.cultivation,yin.students[p.id].puppet)
		if emigrants.has(p.id) and not alive: return false
		if alive != (p.life.last_day(p.cultivation)>emigrants.get(p.id,day) and p.cultivation.hp>0):
			return false
		if not alive:
			population -= 1
			accounts[p.home].living -= 1
		if not record.get("merits",0) is int or record.get("merits",0)<0:
			return false
		p.merits=record.get("merits",0)
		for k in ["start","cargo","cash"]:
			if not record.get(k) is int:
				return false
			p[k] = record[k]
		if p.start == -1:
			if p.cargo!=0 or p.cash!=0:
				return false
		else:
			if not alive or p.route.is_empty() or p.start<0 or p.start>day or day>=p.start+2*p.duration:
				return false
			if p.cargo<0 or p.cargo>BATCH or p.cash<0 or p.cash+(Sand.TOOL_PRICE if sand!=null and sand.tools.has(p.id) else 0)!=(BATCH-p.cargo)*UNIT_PRICE or (day<p.start+p.duration and p.cash!=0):
				return false
		total += p.cash
	if data.has("watch") and not watch.restore(data.watch,self):return false
	treasury-=watch.hired*watch.WAGE
	for i in accounts.size():
		var a: Variant = data.accounts[i]
		if not a is Dictionary or a.get("living") != accounts[i].living:
			return false
		for key in ["silver","pills","living"]:
			if not a.get(key) is int or a[key]<0 or a[key]>1000000000:
				return false
		for key in ["stock","crafted"]:
			if not a.get(key) is Array or a[key].size()!=3:
				return false
			for value in a[key]:
				if not value is int or value<0 or value>1000000000:
					return false
		total += a.silver
		accounts[i] = a.duplicate(true)
	if lake:
		if data.has("legends") and not legends.restore(data.legends,self):
			return false
		treasury += legends.sales
		return total==treasury and data.get("ecology")==null and data.get("crossing")==null
	if sand!=null:
		return total==treasury and sand.valid_trips(self)
	if crossing==null:
		return total==treasury and data.get("crossing")==null and data.get("ecology")==null
	if data.has("crossing") and not crossing.restore(data.crossing,self):
		return false
	# Money exits the northern accounts at breach and enters only on delivery.
	var raids := crossing.siege.stats
	var expected: int=treasury+crossing.border.response.loot.imports+raids.banked[0]-raids.stolen[1]
	expected+=crossing.siege.settlement.terms.net_north()
	expected+=crossing.siege.settlement.tribute[0]-crossing.siege.settlement.tribute[1]
	return total==expected and (not data.has("ecology") or ecology.restore(data.ecology,people))
