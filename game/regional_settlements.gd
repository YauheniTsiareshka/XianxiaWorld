extends RefCounted
const Trade=preload("res://regional_trade.gd")
const Traveller=preload("res://traveller_state.gd")

const Domains=preload("res://regional_domains.gd")
const Data=preload("res://world_data.gd")
const Life=preload("res://lifespan.gd")
const CRANE:=Data.CRANE_REGION
const NORTH:=Data.WINTER_REGION
const SANDS:=Data.SAND_REGION
const COST:=24
const STEP:=8
const MAX_LEVEL:=3
const FOUND:=36
const PREFIX:=["Янтарный","Белый","Дальний","Зелёный","Тихий","Медный","Золотой","Утренний"]
const SUFFIX:=["Брод","Ключ","Предел","Лог","Дол","Утёс","Ручей","Холм"]
var areas:={}
var shapes:={}
var stats:={"builds":0,"beds":0,"founded":0,"upgrades":0,"deliveries":0,"shipped":0,"old_age":0}

func setup(regions: Array) -> void:
	for region in regions:
		var id:=int(region.id)
		shapes[id]=Data.decode_points(region.polygon)
		areas[id]={"materials":0,"extra":{},"villages":[],"limit":clampi(ceili(region.area_km2/55.0),2,7),"refused":0}

func population(id: int) -> int:
	var result:=0
	for v in areas[id].villages: result+=v.members.size()
	return result

func extra(id: int,home: int) -> int:
	return areas[id].extra.get(home,0)

func apply(s,provinces: Dictionary) -> bool:
	for id in areas:
		var count:=1
		var products:=2
		if provinces.has(id):
			count=provinces[id].accounts.size()
			products=3
		elif id==CRANE and s!=null and s.town!=null:
			count=s.capacity.size()
			products=3
		for home in areas[id].extra:
			if home>=count:return false
		for v in areas[id].villages:
			if v.home>=count or v.product>=products:return false
	if s!=null and s.town!=null:
		for i in s.capacity.size(): s.capacity[i]=s.CAPACITIES[i]+extra(CRANE,i)
	for id in provinces:
		provinces[id].extensions=areas[id].extra
	return true

func vacancies(sim,migration,id: int) -> int:
	if sim.provinces.has(id):return sim.provinces[id].free_beds()
	if sim.distant.areas.has(id):
		return mini(500,migration.limits[id]+extra(id,0))-sim.distant.areas[id].people
	var total:=0
	for n in sim.society.settlement_slots(): total+=n
	return total

func expand(sim,id: int,home: int,count: int) -> void:
	var a: Dictionary=areas[id]
	if a.materials<COST or extra(id,home)>=3*count:return
	a.materials-=COST
	a.extra[home]=extra(id,home)+count
	stats.builds+=1
	stats.beds+=count
	if id==CRANE and sim.town!=null:
		sim.society.capacity[home]+=count
		sim.record_world_event("%s · построены дома на %d мест."%[sim.Town.DESTINATIONS[home],count])

func prepare(sim,migration,id: int) -> void:
	var day: int=migration.day
	var a: Dictionary=areas[id]
	var residents: int
	if sim.provinces.has(id):
		var area=sim.provinces[id]
		area.extensions=a.extra
		residents=area.population
	elif sim.distant.areas.has(id): residents=sim.distant.areas[id].people
	else: residents=sim.society.living.size()
	# Local builders gather stone and timber. Stores are shared between
	# town extensions and the first houses on the frontier.
	a.materials=mini(120,a.materials+mini(4,ceili(residents/60.0)))
	if day%10==0:
		if sim.provinces.has(id):
			var province=sim.provinces[id]
			for i in province.accounts.size():
				var site: Dictionary=province.land.sites[i]
				var account: Dictionary=province.accounts[i]
				if site.kind=="секта" or account.living==0: continue
				if province.room(i)<=1:
					expand(sim,id,i,4 if site.kind=="город" else 2)
		elif sim.distant.areas.has(id):
			if vacancies(sim,migration,id)<=2 and migration.limits[id]+extra(id,0)+STEP<=500:
				expand(sim,id,0,STEP)
		else:
			var slots: PackedInt32Array=sim.society.settlement_slots()
			for i in slots.size():
				if slots[i]<=2 and not sim.society.under_attack(i) and sim.society.population(i)>0: expand(sim,id,i,5)


func plot(sim,migration,id: int,index: int) -> Dictionary:
	var origin: Vector2=migration.centers[id]*1000.0
	var home:=0
	if sim.provinces.has(id):
		var cities:Array=sim.provinces[id].profile.city_ids
		if cities.is_empty():return {}
		home=cities[index%cities.size()]
		origin=sim.provinces[id].land.sites[home].point
	elif id==CRANE and sim.town!=null:
		home=index%sim.town.portals.size()
		origin=sim.town.portals[home]
	for trial in 80:
		var angle:=posmod(hash([id,index,trial]),6283)*0.001
		var point:=origin+Vector2.from_angle(angle)*(480+posmod(hash([trial,id]),1300))
		if not inside(id,point,40.0):continue
		if areas[id].villages.any(func(v):return v.point.distance_to(point)<350):continue
		if sim.provinces.has(id):
			var land=sim.provinces[id].land
			if land.places.any(func(item):return point.distance_to(item.point)<item.radius+65):continue
			if land.sites.any(func(item):return point.distance_to(item.point)<120):continue
		if id==CRANE and sim.town!=null:
			if sim.town.city_at(point)>=0 or sim.town.is_street(point,35):continue
			if sim.Town.HAMLETS.any(func(item):return point.distance_to(item.point)<110):continue
			var dry:=true
			for dx in [-16,0,16]:
				for dy in [-16,0,16]:
					if not sim.is_regional_land(point+Vector2(dx,dy)):dry=false
			if not dry:continue
		return {"point":point,"hub":origin,"home":home}
	return {}

func inside(id: int,point: Vector2,margin:=0.0) -> bool:
	var p:=point/1000.0
	var poly: PackedVector2Array=shapes[id]
	if not Geometry2D.is_point_in_polygon(p,poly):return false
	for i in poly.size():
		if Geometry2D.get_closest_point_to_segment(p,poly[i-1],poly[i]).distance_to(p)<margin/1000.0:return false
	return true

func create_site(sim,migration,id:int,point:Vector2,name:String,source:String) -> Dictionary:
	var home:=0
	var hub:Vector2=migration.centers[id]*1000.0
	var product:int=areas[id].villages.size()%3
	if sim.provinces.has(id):
		var land=sim.provinces[id].land
		home=land.nearest_city(point)
		hub=land.sites[home].point
	elif sim.distant.areas.has(id):
		product=sim.distant.areas[id].product
	else:
		for i in sim.town.portals.size():
			if point.distance_to(sim.town.portals[i])<point.distance_to(sim.town.portals[home]):home=i
		hub=sim.town.portals[home]
	var v:={"point":point,"hub":hub,"home":home,"name":name,"since":migration.day,"level":1,"product":product,"members":[],
		"stock":0,"works":0,"guard":0,"unsafe":0,"shipped":0,"next":migration.day+5}
	Domains.initialize(v)
	v.source=source
	areas[id].villages.append(v)
	return v

func settle(sim,migration,id: int,m: Dictionary) -> bool:
	var a: Dictionary=areas[id]
	var place: Dictionary={}
	for v in a.villages:
		if v.owner==0 and v.members.size()+v.locals.size()<Domains.capacity(v) and v.unsafe<=migration.day:
			place=v
			break
	if place.is_empty():
		a.refused=mini(12,a.refused+1)
		var index:int=a.villages.filter(func(v):return v.source=="settler").size()
		if a.refused<4 or a.materials<FOUND or index>=a.limit:return false
		place=plot(sim,migration,id,index)
		if place.is_empty():return false
		var name: String=PREFIX[(id+index)%PREFIX.size()]+" "+SUFFIX[(id*3+index*5)%SUFFIX.size()]
		var product: int=index%3
		if sim.distant.areas.has(id):product=(sim.distant.areas[id].product+1+index)%2
		place.merge({"name":name,"since":migration.day,"level":1,"product":product,"members":[],
			"stock":0,"works":0,"guard":0,"unsafe":0,"shipped":0,"next":migration.day+5})
		Domains.initialize(place)
		a.materials-=FOUND
		a.refused=0
		a.villages.append(place)
		stats.founded+=1
		stats.beds+=STEP
		if sim.provinces.has(id) or (id==CRANE and sim.town!=null):
			sim.record_world_event("Область №%d · %s основал деревню «%s»."%[id,m.name,name])
	admit(place,m)
	return true

static func admit(place:Dictionary,m:Dictionary) -> void:
	# Settlers bring a household purse into the local economy once.
	place.cash+=20
	place.members.append(Traveller.village_member(m))

static func expired(member: Dictionary,day: int) -> bool:
	if member.has("life"):
		return day>=member.life.last_day(member.cultivation)
	if member.has("vitals"):
		var record:=member.duplicate()
		return not Traveller.attach(record,day) or day>=record.life.last_day(record.cultivation)
	return day>=member.born+Life.LIMITS[Life.Cultivation.realm_of(member.rank)]*Life.YEAR

func work(sim,migration,id: int,v: Dictionary,day: int) -> void:
	for i in range(v.members.size()-1,-1,-1):
		if expired(v.members[i],day):
			migration.release_companions(sim,id,v.members[i],v.point)
			v.members.remove_at(i)
			stats.old_age+=1
	if v.has("freight"):Trade.tick(sim,id,v)
	migration.domains.civic(sim,id,v,areas[id],day)
	if not v.city and day%5==0:
		var sold:=mini(v.market,ceili(v.members.size()/4.0))
		v.sold+=sold
		v.market-=sold
	var count: int=v.members.size()
	for p in v.members:
		if p.has("hauling") or p.has("journey") or p.get("hurt",0)>day:count-=1
	if count==0 or day<v.unsafe:return
	var workers: int=maxi(0,count-v.guard)
	v.stock+=mini(Domains.storage_room(v),ceili(workers/4.0))
	v.works=mini(250,v.works+workers)
	if v.level<MAX_LEVEL and count>=v.level*STEP-1 and v.works>=80*v.level and v.stock>=12:
		v.stock-=12
		v.works-=80*v.level
		v.level+=1
		stats.upgrades+=1
		stats.beds+=STEP
	Trade.plan(sim,id,v)
	if v.has("freight"):return
	# Small hamlets still contribute basic provisions to their parent hub.
	if v.owner or day<v.next or v.stock<9:return
	v.next=day+5
	var amount:=0
	if sim.distant.areas.has(id):
		var local: Dictionary=sim.distant.areas[id]
		amount=clampi(4*sim.distant.CARGO-local.stock[v.product],0,6)
		if amount>0 and migration.gangs.intercept(sim,id,v,amount):
			v.stock-=amount
			return
		local.stock[v.product]+=amount
	elif sim.provinces.has(id):
		var city: Dictionary=sim.provinces[id].accounts[v.home]
		amount=clampi(180-city.stock[v.product],0,6)
		if amount>0 and migration.gangs.intercept(sim,id,v,amount):
			v.stock-=amount
			return
		city.stock[v.product]+=amount
	else:
		var market=sim.market
		amount=clampi(market.HERB_LIMIT-market.herb_stock[v.home][v.product]-market.reserved_herbs(v.home,v.product),0,6)
		market.herb_stock[v.home][v.product]+=amount
	if amount>0:
		v.stock-=amount
		v.shipped+=amount
		stats.shipped+=amount
		stats.deliveries+=1

static func goods(id: int,v: Dictionary) -> String:
	if id==CRANE:return ["Кроволист","Лунная мята","Нефритовый корень"][v.product]
	return ["Травы","Руда","Лес"][v.product]

func save_state() -> Dictionary:
	var snapshot:=areas.duplicate(true)
	for area in snapshot.values():
		for v in area.villages:v.members=Traveller.frozen_list(v.members)
	return {"areas":snapshot,"stats":stats.duplicate()}

static func valid_member(p: Variant,when: int,serial: int,seen: Dictionary) -> bool:
	if not p is Dictionary or not p.get("name") is String or p.name.is_empty():return false
	for k in ["key","origin","born","rank"]:
		if not p.get(k) is int:return false
	if p.key<1 or p.key>serial or seen.has(p.key) or p.origin<1 or p.origin>Data.REGION_COUNT:return false
	if p.born>when or p.rank<1 or p.rank>Life.Cultivation.MAX_RANK or (not p.has("vitals") and expired(p,when)):return false
	if not Traveller.valid(p,when,seen):return false
	if not seen.has(p.key):seen[p.key]=true
	return true

func restore(data: Variant,when: int,serial: int,seen: Dictionary) -> bool:
	if not data is Dictionary or not data.get("areas") is Dictionary or data.areas.size()!=areas.size() or not data.get("stats") is Dictionary:return false
	for k in stats:
		if not data.stats.get(k) is int or data.stats[k]<0:return false
	for id in areas:
		var a: Variant=data.areas.get(id)
		if not a is Dictionary or a.get("limit")!=areas[id].limit or not a.get("extra") is Dictionary or not a.get("villages") is Array:return false
		for k in ["materials","refused"]:
			if not a.get(k) is int or a[k]<0 or a[k]>120:return false
		for home in a.extra:
			if not home is int or home<0 or home>100 or not a.extra[home] is int or a.extra[home]<0 or a.extra[home]>24:return false
		for v in a.villages:
			if not v is Dictionary or not v.get("name") is String or not v.get("point") is Vector2 or not v.get("hub") is Vector2 or not inside(id,v.point) or not v.hub.is_finite():return false
			for k in ["since","home","product","stock","level","works","guard","unsafe","shipped","next"]:
				if not v.get(k) is int or v[k]<0:return false
			if v.since>when or v.level<1 or v.level>MAX_LEVEL or v.stock>100 or v.guard>10 or v.product>2 or v.home>100:return false
			if v.get("source") not in ["settler","fort","hero"] or not v.get("locals") is Array:return false
			if not v.get("lord_name") is String or not v.get("founder") is String or not v.get("realm") is String:return false
			if not v.get("lord") is int or v.lord< -2 or not v.get("master") is int or v.master< -1:return false
			if v.lord<0 and not v.city or v.master==-1 and v.lord==-1:return false
			if v.locals.any(func(n):return not n is int or n<0):return false
			for key in ["rations","contact","capital","patron","dues","claimed","from_fort","city","treasury","cash","market","sold","paid","owner","taken","tribute","freed"]:
				if not v.get(key) is int or v[key]<0:return false
			if not v.get("sect") is String or v.paid>6 or v.city>maxi(1,when) or v.taken>when or v.freed>when:return false
			if v.city and (v.owner or v.level!=3):return false
			if not v.get("members") is Array or v.members.size()+v.locals.size()>Domains.capacity(v):return false
			for person in v.members:
				if not valid_member(person,when,serial,seen) or not person.get("student") is bool or not person.get("outlaw",false) is bool:return false
				for field in ["hurt","gifts"]:
					if not person.get(field,0) is int or person.get(field,0)<0:return false
			for office in [v.master,v.lord]:
				if office>0 and Domains.person(v,office)=="—":return false
		if a.villages.filter(func(v):return v.source=="settler").size()>a.limit:return false
	stats=data.stats.duplicate()
	areas=data.areas.duplicate(true)
	return true
