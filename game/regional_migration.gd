extends RefCounted
const Traveller=preload("res://traveller_state.gd")
# Individually tracked arrivals count toward the host population once.
var housed:={}
const Work=preload("res://regional_work.gd")
var markets:={}
const Habitat=preload("res://province_spirits.gd")
var wilds:={}
var fauna:=preload("res://spirit_frontier.gd").new()

func habitat(sim,id:int) -> Habitat:
	if sim.provinces.has(id):return sim.provinces[id].spirits
	return wilds.get(id)

# Select real local apprentices from the aggregate population, retaining
# their birthdays. No increase to population, capacity or pupil count.
func wilderness_day(sim,id:int) -> void:
	var local:Dictionary=sim.distant.areas[id]
	if day==1 and not housed.has(id):
		var roster:Array=local.lifetimes
		for i in range(roster.size()-1,-1,-1):
			if roster[i].z!=0:continue
			var p:=passenger(id,day)
			p.born=roster[i].y
			p.native=true
			if not Traveller.attach(p,day):continue
			roster.remove_at(i)
			if not housed.has(id):housed[id]=[]
			housed[id].append(p)
			local.named+=1
			if local.named==2:break
		sim.distant.refresh_deadline()
	wilds[id].advance(day)

var bodies:=preload("res://yin_bodies.gd").new()
func release_companions(sim,id:int,p:Dictionary,point:Vector2,criminal:=false) -> void:
	if not p.has("cultivation") and p.has("training"):Traveller.attach(p,day)
	var c=p.get("cultivation")
	bodies.fallen(str(p.get("uid",p.get("key",""))),p.name,c,id,point,day,"набег" if criminal else "в пути",criminal,"","",p.get("born",0))
	if c==null or c.companion.species<0:return
	var den:=habitat(sim,id)
	if den!=null:
		den.release(c,point)
	elif id==CRANE and sim.society!=null:
		var lives=sim.society.expeditions.lives
		lives.register_arrival(c)
		lives.release(sim.society,c,-1,p.name,point)

func encounter_passenger(sim,p:Dictionary) -> void:
	var id:int=p.path.back()
	var den:=habitat(sim,id)
	if den==null:return
	var start:Vector2=centers[p.path[-2]]*1000.0
	var end:Vector2=centers[id]*1000.0
	den.encounter(p,start,end,false,{},p.get("horse",false))


func market(sim,id:int) -> Work:
	if sim.provinces.has(id):return sim.provinces[id].exchange
	return markets[id]


const Data=preload("res://world_data.gd")
const Life=preload("res://lifespan.gd")
const C=preload("res://cultivation_state.gd")
const CRANE:=Data.CRANE_REGION
const NORTH:=Data.WINTER_REGION
const SANDS:=Data.SAND_REGION
const PASSENGERS:=5
const INTERVAL:=3
const WALK_KM:=3.0
const LEGS:=6
const FAMILIES:=["Гао","Тан","Ши","Сунь","Жэнь","У","Лю","Бай","Хэ","Жу"]
const GIVEN:=["Шань","Ци","Хай","Инь","Син","Шу","Фан","Янь","Ли","Сю"]
var crowns:=preload("res://regional_empires.gd").new()
var realms:=preload("res://regional_realms.gd").new()
var domains:=preload("res://regional_domains.gd").new()
var growth:=preload("res://regional_settlements.gd").new()
var gangs:=preload("res://regional_gangs.gd").new()
var ports: Array[int]=[]
var links:={}
var centers:={}
var limits:={}
var day:=0
var serial:=0
var ships:={}
var road: Array[Dictionary]=[]
var settled:={}
var bands:={}
var departures:={}
var trails: Array[Dictionary]=[]
var visits:=0
var natives:=0
var north_settled:=0
var crane_overflow:=0
var arrivals:=0

# Polygons are recursively split. A common border may be only a fraction
# of a longer side. An isolated common vertex is not a land crossing.
static func border(a: PackedVector2Array,b: PackedVector2Array) -> Vector2:
	for i in a.size():
		var v:=a[i]-a[i-1]
		var length:=v.length()
		if length<0.001: continue
		var axis:=v/length
		for j in b.size():
			var x:=b[j-1]-a[i-1]
			var y:=b[j]-a[i-1]
			if absf(x.cross(axis))>0.0001 or absf(y.cross(axis))>0.0001: continue
			var start:=maxf(0,minf(x.dot(axis),y.dot(axis)))
			var end:=minf(length,maxf(x.dot(axis),y.dot(axis)))
			if end-start>0.001:
				return a[i-1]+axis*(start+end)*0.5
	return Vector2.INF

func setup(regions: Array,coast_m: PackedVector2Array,remote) -> void:
	growth.setup(regions)
	var coast:=PackedVector2Array()
	for point in coast_m: coast.append(point/1000.0)
	var shapes:={}
	for region in regions:
		var id:=int(region.id)
		var shape:=Data.decode_points(region.polygon)
		centers[id]=Vector2(region.center[0],region.center[1])
		if remote.areas.has(id) or id==CRANE:
			var polygon:=PackedVector2Array()
			for vertex in shape:polygon.append(vertex*1000.0)
			var city:=Vector2(centers[id])*1000.0
			var title:="Торговый двор области №%d"%id
			if id==CRANE and not remote.areas.has(id):
				city=preload("res://region17_town.gd").CITY.get_center()
				title="Белый Журавль"
			markets[id]=Work.new(id,title,city,polygon)
			if remote.areas.has(id):
				wilds[id]=Habitat.new(Habitat.frontier(id,city,polygon),0)
				markets[id].habitat=wilds[id]
		links[id]={}
		ships[id]=0
		settled[id]=0
		departures[id]=0
		bands[id]=[]
		if remote.areas.has(id):
			limits[id]=mini(500,remote.areas[id].people+ceili(region.area_km2/12.0))
		if border(shape,coast).is_finite(): ports.append(id)
		for other in shapes:
			var gate:=border(shape,shapes[other])
			if gate.is_finite():
				var km:=gate.distance_to(centers[other])+gate.distance_to(centers[id])
				var duration:=maxi(1,ceili(km/WALK_KM))
				links[id][other]=duration
				links[other][id]=duration
		shapes[id]=shape
	remote.habitats=wilds

func passenger(origin: int,when: int) -> Dictionary:
	serial+=1
	var title: String=FAMILIES[serial%10]+" "+GIVEN[(serial/10)%10]+" · "+str(serial)
	if origin==Data.LAKE_REGION:
		title=preload("res://belozerye_land.gd").local_name(serial+200)+" · "+str(serial)
	return {"key":serial,"uid":"traveller/%d"%serial,"origin":origin,"name":title,"born":when-(18+posmod(hash(serial),18))*Life.YEAR,
		"start":when,"path":[origin],"due":when,"native":false,"rank":1}

func depart(m: Dictionary,when: int,s=null) -> void:
	var source: int=m.path.back()
	var options: Array=links[source].keys().filter(func(id):return not m.path.has(id))
	# A fresh arrival is likelier to try the road than a weary traveller.
	var risk: int=6+4*(m.path.size()-1)
	if options.is_empty() or m.path.size()>LEGS or posmod(hash([m.key,source,when]),100)<risk:
		if source==CRANE and s!=null:
			recruit(s,m)
		else:
			gangs.join(self,source,m)
		return
	var dest: int=options[posmod(hash([source,m.key,when]),options.size())]
	m.path.append(dest)
	m.due=when+links[source][dest]
	departures[source]+=1
	road.append(m)

func outlaws(id: int) -> int:
	var n:=0
	for group in bands[id]: n+=group.members.size()
	return n

# Check only current owners. Trails and emigrant slots are historical references.
static func claim(owners:Dictionary,pets:Dictionary,uid:String,c) -> bool:
	if uid=="" or owners.has(uid):return false
	owners[uid]=true
	if c==null:return true
	for slot in ["companion","second_companion"]:
		var bond=c.get(slot)
		if bond==null or (bond is Dictionary and not bond.has("uid")) or bond.uid==0:continue
		if pets.has(bond.uid):return false
		pets[bond.uid]=true
	return true

func unique_owners(s,provinces:Dictionary,remote,hero) -> bool:
	var owners:={}
	var pets:={}
	for uid in s.expeditions.lives.free:pets[uid]=true
	for o in fauna.claims:
		var n:int=s.expeditions.lives.ranges.grounds.size() if o.region==CRANE else (provinces[o.region].spirits.grounds.size() if provinces.has(o.region) else wilds[o.region].grounds.size())
		if o.site>=n or o.source>=n:return false
	for group in [fauna.journeys,fauna.humans]:
		for entry in group:
			if pets.has(entry.beast.uid):return false
			pets[entry.beast.uid]=true
	var habitats:=wilds.values()
	for area in provinces.values():habitats.append(area.spirits)
	for den in habitats:
		for uid in den.free:
			if pets.has(uid):return false
			pets[uid]=true
		for b in den.nursery.values():
			if pets.has(b.uid):return false
			pets[b.uid]=true
	if not claim(owners,pets,"hero",hero):return false
	for p in s.living:
		if not claim(owners,pets,p.uid,p.cultivation):return false
	for area in provinces.values():
		for p in area.people:
			if p.life.death_day<0 and not area.emigrants.has(p.id):
				if not claim(owners,pets,p.uid,p.cultivation):return false
	var lists:=[road]
	for id in remote.areas:
		if remote.areas[id].named!=housed.get(id,[]).size():return false
	for id in housed:
		if not remote.areas.has(id):return false
		lists.append(housed[id])
	for id in links:
		for v in growth.areas[id].villages:lists.append(v.members)
		for g in bands[id]:lists.append(g.members)
	for roster in lists:
		for p in roster:
			if not claim(owners,pets,Traveller.identity(p),p.get("cultivation",p.get("training"))):return false
	return true

# Transfer a free resident at a border. Keep the old social slot for local ties.
# Never turn an active contract, appointment or order into a free trip.
func leave_town(s,p,destination:int) -> bool:
	if not links[CRANE].has(destination) or not s.living.has(p) or not p.alive or not p.managed:return false
	if p.rival!=null or p.mountain_id>=0 or p.admission.pending() or not p.faction.is_empty():return false
	if p.office!=&"" or p.paid_guard or p.contract_city>=0 or p.oath.serving() or p.admission.joined or p.on_trip:return false
	if p.task not in [&"",&"idle",&"camp",&"arrival"] or p.cultivation==null or p.cultivation.breaking_through():return false
	if p.freight_carts or p.wanted_by.size() or p.hidden_fruit or p.merits!=null or p.oath.city>=0:return false
	var m:=passenger(CRANE,day)
	Traveller.pack_town(p,m,CRANE)
	m.path.append(destination)
	m.due+=links[CRANE][destination]
	if not valid_route(m,day):
		serial-=1
		return false
	s.remove_body(p)
	s.living.erase(p)
	p.away=true
	p.alive=false
	p.route.clear()
	p.path.clear()
	p.path_index=0
	p.next_stop=0
	p.moving=false
	p.meditating=false
	p.home_city=-1
	p.home_room=-1
	p.silver=0
	p.travel_credit=0
	p.horse=false
	p.cultivation=null
	for field in Traveller.BAGS:p.get(field).fill(0)
	p.life=Life.new()
	road.append(m)
	departures[CRANE]+=1
	return true

func town_slot(s,m:Dictionary,point:Vector2):
	for p in s.all_people:
		if p.away and p.uid==m.uid:
			p.point=point
			p.away=false
			p.alive=true
			s.living.append(p)
			s.index_body(p)
			return p
	var newcomer=s.new_traveler(point)
	newcomer.uid=m.uid
	s.add_person(newcomer,false)
	return newcomer

func recruit(s,m: Dictionary) -> void:
	if not Traveller.attach(m,day):return
	var city:=posmod(m.key,s.town.city_areas.size())
	var camp: Vector2=s.forest_camp(city)
	var p=town_slot(s,m,camp+Vector2.from_angle(m.key*2.4)*2.0)
	p.person_name=m.name
	p.origin_region=m.origin
	p.role="Изгнанник"
	p.task=&"band_seek"
	p.market_city=city
	p.activity="Ищет шайку после отказа в жилье"
	Traveller.unpack_town(p,m,s)

func crane_passengers(sim,when: int) -> int:
	var s=sim.society
	ships[CRANE]+=PASSENGERS
	var beds:=0
	for n in s.settlement_slots(): beds+=n
	var invited:=0
	if realms.seat.get("area")==CRANE:
		var v:=realms.home(self)
		if not v.owner and v.unsafe<=when:
			invited=clampi(growth.Domains.capacity(v)-v.members.size(),0,2)
			for i in invited:
				growth.admit(v,passenger(CRANE,when))
				settled[CRANE]+=1
	var staying:=mini(PASSENGERS-invited,beds)
	for i in range(staying+invited,PASSENGERS):
		crane_overflow+=1
		var m:=passenger(CRANE,when)
		if growth.settle(sim,self,CRANE,m):
			settled[CRANE]+=1
		else:
			depart(m,when,s)
	return staying

func accept(sim,id: int,m: Dictionary) -> bool:
	if not Traveller.attach(m,day) or m.life.last_day(m.cultivation)<=day:return false
	if realms.invitation(self,id,m):return true
	if sim.provinces.has(id):
		var area=sim.provinces[id]
		var home: int=area.vacancy()
		if home<0: return growth.settle(sim,self,id,m)
		return area.receive(m,home)
	if sim.distant.areas.has(id):
		var a: Dictionary=sim.distant.areas[id]
		if growth.vacancies(sim,self,id)<=0: return growth.settle(sim,self,id,m)
		if not housed.has(id):housed[id]=[]
		housed[id].append(m.duplicate(true))
		a.named+=1
		a.people+=1
		a.pupils+=1
		return true
	if id==CRANE and sim.town!=null:
		var s=sim.society
		var slots: PackedInt32Array=s.settlement_slots()
		var city:=slots.find(Array(slots).max())
		if city<0 or slots[city]<=0: return growth.settle(sim,self,id,m)
		return settle_crane(s,m)
	return false

func settle_crane(s,m:Dictionary) -> bool:
	var slots:PackedInt32Array=s.settlement_slots()
	var city:=slots.find(Array(slots).max())
	if city<0 or slots[city]<=0 or not Traveller.attach(m,day):return false
	var gate:Vector2=s.town.gates[city][0]
	var p=town_slot(s,m,gate+Vector2(0,3))
	p.role="Переселенец"
	Traveller.unpack_town(p,m,s)
	p.task=&"arrival"
	p.market_city=city
	s.route_arrival(p)
	return true

# A vacancy in the regional centre is required. Do not silently relocate
# someone into the same village, or drop their record if the town is full.
func move_to_town(sim,id:int,v:Dictionary,index:int) -> bool:
	if not growth.areas.has(id) or v not in growth.areas[id].villages or index<0 or index>=v.members.size():return false
	var member:Dictionary=v.members[index]
	if member.has("hauling") or member.has("journey") or member.key in [v.master,v.lord] or member.get("hurt",0)>day:return false
	if sim.provinces.has(id):
		var area=sim.provinces[id]
		if not area.receive(member,area.vacancy()):return false
	elif id==CRANE and sim.town!=null:
		if Array(sim.society.settlement_slots()).max()<=0:return false
		if not settle_crane(sim.society,member):return false
	else:return false
	v.members.remove_at(index)
	return true

func arrive(sim,m: Dictionary) -> void:
	var dest: int=m.path.back()
	var found_home:=accept(sim,dest,m)
	if found_home: settled[dest]+=1
	if m.path.size()>1: arrivals+=1
	if dest==SANDS and m.origin==NORTH:
		visits+=1
		if m.native: natives+=1
		if found_home: north_settled+=1
		if trails.size()<8 or m.native or (found_home and not trails.any(func(t):return t.housed)):
			var entry:=Traveller.freeze(m)
			entry.housed=found_home
			trails.append(entry)
	if not found_home: depart(m,day,sim.society if sim.town!=null else null)

func prepare_households(sim,id:int) -> void:
	var members:Array=housed[id]
	var shop:=market(sim,id)
	if day%3==1 and members.size()>=4:
		for resident in members:
			if not resident.has("cultivation"):Traveller.attach(resident,day)
		shop.staff(members,day)

func resident_day(sim,id:int,i:int) -> void:
	var members:Array=housed[id]
	var shop:=market(sim,id)
	var a:Dictionary=sim.distant.areas[id]
	var p:Dictionary=members[i]
	if Traveller.age(p,day):
		if not p.has("journey") and not p.has("job") and wilds[id].explore(p,shop.desk,day):return
		if shop.turn(p,day,shop.desk,not p.has("job")):return
	if not Traveller.practice(p,day,0.18):
		if p.has("cultivation"):release_companions(sim,id,p,shop.desk)
		members.remove_at(i)
		a.people-=1
		a.pupils-=1
		a.named-=1

func local_politics(sim,id:int) -> void:
	if id!=CRANE or sim.town==null:
		gangs.daily(sim,self,id)
	else:
		gangs.crane_domain(sim,self)
	realms.daily(sim,id,sim.society.bands if id==CRANE and sim.town!=null else bands[id])

func land_passengers(sim) -> void:
	if day%INTERVAL!=0: return
	seek_shelter(sim)
	for id in ports:
		if id==CRANE and sim.town!=null: continue
		ships[id]+=PASSENGERS
		for i in PASSENGERS:
			arrive(sim,passenger(id,day))
		send_volunteer(sim,id)
	for id in sim.provinces:
		if id not in ports and not links[id].is_empty():send_volunteer(sim,id)

# Use actual vacancies. A displaced civilian can seek refuge at a local
# centre. A homeless free cultivator can take an open neighbouring route.
func seek_shelter(sim) -> void:
	for id in links:
		if not sim.provinces.has(id) and (id!=CRANE or sim.town==null):continue
		for v in growth.areas[id].villages:
			if v.city or v.unsafe<=day or v.members.is_empty():continue
			if growth.vacancies(sim,self,id)<=0:break
			for i in range(v.members.size()-1,-1,-1):
				if not v.members[i].student and move_to_town(sim,id,v,i):break
	if sim.town==null or growth.vacancies(sim,self,CRANE)>0:return
	for p in sim.society.living:
		if p.task!=&"camp" or p.home_city>=0 or p.cultivation==null:continue
		for dest in links[CRANE]:
			if growth.vacancies(sim,self,dest)>0 and leave_town(sim.society,p,dest):return

func send_volunteer(sim,id:int) -> void:
	# A local without an office may compete for work abroad, too.
	if sim.provinces.has(id) and sim.provinces[id].vacancy()<0:
		var worker: Dictionary=sim.provinces[id].volunteer()
		if not worker.is_empty():
			var m:=passenger(id,day)
			Traveller.pack_province(worker,m,id)
			depart(m,day)

func save_state() -> Dictionary:
	var groups:=bands.duplicate(true)
	for region in groups.values():
		for g in region:g.members=Traveller.frozen_list(g.members)
	var settlers:={}
	for id in housed:settlers[id]=Traveller.frozen_list(housed[id])
	var trade:={}
	for id in markets:trade[id]=markets[id].state.duplicate(true)
	var habitats:={}
	for id in wilds:
		# Standalone migration saves may be taken after a calendar jump.
		wilds[id].advance(day)
		habitats[id]=wilds[id].save_state()
	return {"bodies":bodies.ground.duplicate(true),"frontier":self.fauna.save_state(),"wilds":habitats,"trade":trade,"housed":settlers,"crowns":crowns.save_state(),"realms":realms.save_state(),"domains":domains.save_state(),"growth":growth.save_state(),"gangs":gangs.save_state(),"day":day,"serial":serial,"ships":ships.duplicate(),"road":Traveller.frozen_list(road),
		"settled":settled.duplicate(),"departures":departures.duplicate(),"bands":groups,
		"visits":visits,"natives":natives,"north_settled":north_settled,"trails":trails.duplicate(true),
		"crane_overflow":crane_overflow,"arrivals":arrivals}

func valid_route(m: Variant,when: int) -> bool:
	if not m is Dictionary or not m.get("path") is Array or m.path.size()<2 or m.path.size()>LEGS+1: return false
	if not m.get("key") is int or m.key<1 or m.key>serial or not m.get("name") is String or m.name=="": return false
	if not m.get("start") is int or m.start<0 or m.start>when or not m.get("born") is int or m.born>m.start: return false
	if not m.get("rank") is int or m.rank<1 or m.rank>C.MAX_RANK or not m.get("native") is bool: return false
	if not Traveller.valid(Traveller.freeze(m) if m.has("cultivation") else m,when): return false
	if not links.has(m.get("origin")) or (not m.native and (m.origin!=m.path[0] or m.origin not in ports)): return false
	var due: int=m.start
	var seen:={}
	for i in m.path.size():
		var id: Variant=m.path[i]
		if not id is int or not links.has(id) or seen.has(id):return false
		seen[id]=true
		if i>0:
			var length: int=links[m.path[i-1]].get(id,0)
			if length<=0 or (i==m.path.size()-1 and due>when): return false
			due+=length
	return m.get("due")==due

func restore(data: Variant,when: int) -> bool:
	if not data is Dictionary or data.get("day")!=when or not data.get("road") is Array or not data.get("trails") is Array: return false
	if not bodies.restore(data.get("bodies",{})):return false
	for field in ["serial","visits","natives","north_settled","arrivals","crane_overflow"]:
		if not data.get(field) is int or data[field]<0: return false
		set(field,data[field])
	if natives>visits or north_settled>visits: return false
	for field in ["ships","settled","departures","bands"]:
		if not data.get(field) is Dictionary or data[field].size()!=links.size():return false
		for id in links:
			var v: Variant=data[field].get(id)
			if field=="bands":
				if not v is Array:return false
			elif not v is int or v<0:return false
		set(field,data[field].duplicate(true))
	var seen:={}
	if data.has("frontier") and not fauna.restore(data.frontier,self,when):return false
	if data.has("wilds") and (not data.wilds is Dictionary or data.wilds.size()!=wilds.size()):return false
	for id in wilds:
		var shape:=PackedVector2Array()
		for vertex in growth.shapes[id]:shape.append(vertex*1000.0)
		var den:=Habitat.new(Habitat.frontier(id,markets[id].desk,shape),when)
		if data.has("wilds") and not den.restore_world(data.wilds.get(id)):return false
		wilds[id]=den
		markets[id].habitat=den
	if data.has("trade"):
		if not data.trade is Dictionary or data.trade.size()!=markets.size():return false
		for id in markets:
			if not markets[id].restore(data.trade.get(id),when):return false
	var incoming:Variant=data.get("housed",{})
	if not incoming is Dictionary:return false
	for id in incoming:
		if not limits.has(id) or not incoming[id] is Array:return false
		for member in incoming[id]:
			if not growth.valid_member(member,when,serial,seen):return false
	housed=incoming.duplicate(true)
	if not domains.restore(data.get("domains"),when):return false
	if not growth.restore(data.get("growth"),when,serial,seen):return false
	for id in links:
		for v in growth.areas[id].villages:
			if not growth.Trade.valid(self,id,v,when):return false
	if not realms.restore(data.get("realms"),self,when):return false
	if not gangs.restore(data.get("gangs"),self,when,seen):return false
	if not crowns.restore(data.get("crowns"),self,when):return false
	for m in data.road:
		if not m is Dictionary or m.has("cultivation") or not valid_route(m,when) or m.due<=when or seen.has(m.key):return false
		seen[m.key]=true
	for m in data.trails:
		if not m is Dictionary or m.has("cultivation") or not valid_route(m,m.due if m is Dictionary and m.get("due") is int else when) or m.due>when or m.origin!=NORTH or m.path.back()!=SANDS or not m.get("housed") is bool:return false
	day=when
	road.assign(data.road.duplicate(true))
	trails.assign(data.trails.duplicate(true))
	for residents in housed.values():Traveller.activate(residents,seen)
	for id in links:
		for v in growth.areas[id].villages:Traveller.activate(v.members,seen)
		for g in bands[id]:Traveller.activate(g.members,seen)
	return true
