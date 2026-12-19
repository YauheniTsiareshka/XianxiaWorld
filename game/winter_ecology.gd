extends RefCounted

const C = preload("res://cultivation_state.gd")
const Gear = C.Equipment
const Calendar = preload("res://world_calendar.gd")
const Land = preload("res://winter_land.gd")
const RESOURCES := ["Снежный лотос","Ледяной женьшень","Вечная мерзлота","Морозное серебро","Кристалл ледяной ци","Плод тысячелетнего льда"]
const REGEN := [4,8,3,4,7,60]
const SOURCES := {"spring":0,"forest":1,"peak":2,"mine":3,"cave":4,"glacier":5}
const DANGER := [0,0,1,1,2,3]
const SPECIES := ["Снежный заяц","Снежный волк","Ледяная лисица","Полярный медведь","Морозный тигр","Ледяной дракон"]
const RANKS := [2,11,21,22,31,42]
const FORECAST := ["Ясно","Снег","Метель"]
const INDUSTRY := ["Согревающие пилюли","Пилюли трансформации","Тёплые одежды","Пилюли долголетия"]
const WARM := 0
const TRANSFORM := 1
const COAT := 2
const LONGEVITY := 3
const EMPTY := [0,0,0,0,0,0]
const TRAVEL := 2400.0
const STATS := ["harvests","hunts","retreats","blocked","mirrors","hearts","breakthroughs","frostbite"]
var nodes: Array[Dictionary] = []
var stores: Array[Dictionary] = []
var trips := {}
var totals := {}
var today := 0
var temperature := 0
var weather := 0

func _init(land: Land,day: int) -> void:
	for key in STATS:
		totals[key]=0
	for site in land.sites:
		stores.append({"stock":EMPTY.duplicate(),"items":[3,0,0,0]})
	for place in land.places:
		if not SOURCES.has(place.kind):
			continue
		var material: int = SOURCES[place.kind]
		var species: int = material
		var id := nodes.size()
		nodes.append({"point":place.point,"resource":material,"kind":species,"rank":RANKS[species]+id%3,
			"ready":0,"respawn":0,"birth":day})
	update_weather(day)

func update_weather(day: int) -> void:
	today=day
	var season := floori(float(day%Calendar.DAYS_PER_YEAR)/Calendar.DAYS_PER_SEASON)
	var roll := posmod(hash(Vector2i(day,41723)),100)
	weather = 2 if roll < [15,5,20,40][season] else (1 if roll<65 else 0)
	temperature = int([-12,-3,-16,-28][season])-weather*6

func cold() -> int:
	return int(temperature<=-20)+int(weather==2)

static func resistance(c: C,coat: bool) -> int:
	return c.realm()+int(coat)+int(c.manual_levels[C.FIRE]>0)+int(c.manual_levels[C.FROST]>0)+2*c.gear.worn[Gear.WINTER_HEART]

func begin_day(day: int) -> void:
	update_weather(day)
	for node in nodes:
		if node.respawn == day:
			node.rank=RANKS[node.kind]
			node.birth=day
		if node.respawn<=day and day>node.birth and (day-node.birth)%12==0:
			node.rank=mini(C.MAX_RANK,node.rank+1)

func has_beast(node: Dictionary) -> bool:
	# During the summer thaw the ancient guardian sleeps, leaving a brief
	# opportunity for a cultivator who has yet to reach the fifth realm.
	return node.respawn<=today and not (node.kind==5 and today%Calendar.DAYS_PER_YEAR in range(18,27))

func prepare(c: C,home: int,zone: int,consume: bool) -> bool:
	var goods: Array = stores[home].items
	var deficit := zone+cold()-resistance(c,goods[COAT]>0)
	if deficit<=0:
		return true
	var dose: bool = goods[WARM]>0
	var cost := maxi(0,deficit-int(dose))*0.18*c.max_qi()
	if cost>c.qi:
		return false
	if consume:
		if dose:
			goods[WARM]-=1
		c.qi-=cost
	return true

func begin_trip(p: Dictionary, origin: Vector2) -> void:
	if weather==2 or (today+p.id)%4!=0 or p.cultivation.injured:
		return
	var c: C=p.cultivation
	var choice := -1
	var best := INF
	var wanted := posmod(floori(today/4.0)+p.id,RESOURCES.size())
	for i in nodes.size():
		var node := nodes[i]
		var kind: int = node.resource
		if node.ready>today or (has_beast(node) and node.rank>c.rank+4):
			continue
		if not prepare(c,p.home,DANGER[kind],false):
			continue
		var distance := origin.distance_to(node.point)
		var score := distance + (0 if kind==wanted else 8000)
		if kind==5 and c.rank>=31:
			score-=20000
		if score<best:
			best=score
			choice=i
	if choice<0:
		return
	var destination: Vector2=nodes[choice].point
	trips[p.id]={"node":choice,"start":today,"duration":maxi(1,ceili(origin.distance_to(destination)/TRAVEL)),"cargo":0}

func location(p: Dictionary, origin: Vector2, at: float) -> Vector2:
	var trip: Dictionary=trips[p.id]
	return origin.lerp(nodes[trip.node].point,clampf(1.0-absf(1.0-(at-trip.start)/trip.duration),0.0,1.0))

func step_trip(p: Dictionary) -> void:
	var trip: Dictionary=trips[p.id]
	var node := nodes[trip.node]
	var kind: int=node.resource
	var c: C=p.cultivation
	var elapsed: int=today-trip.start
	if elapsed>=2*trip.duration:
		stores[p.home].stock[kind]+=trip.cargo
		trips.erase(p.id)
		return
	var arrival: bool=elapsed==trip.duration
	if not prepare(c,p.home,DANGER[kind] if arrival else 0,true):
		c.qi=0
		c.injury.suffer(C.Injury.Severity.LIGHT)
		totals.frostbite+=1
	if not arrival or c.injured or node.ready>today:
		return
	if has_beast(node):
		var power: float=c.attack()+c.absorption()
		for item in Gear.ACTIVE:
			if c.gear.worn[item]>0 and c.qi>=Gear.QI[item]:
				power+=Gear.POWER[item]
				c.qi-=Gear.QI[item]
		var stage := C.realm_of(node.rank)
		var threat: float=C.ATTACK_BASE[stage]+C.ATTACK_PER_LEVEL[stage]*(C.level_of(node.rank)-1)
		if power<threat or c.qi<c.max_qi()*0.1:
			totals.retreats+=1
			c.injury.suffer(C.Injury.Severity.LIGHT)
			return
		c.qi-=minf(c.qi,threat*0.25)
		totals.hunts+=1
		# The ancient dragon is unique. Other guards return after a season.
		node.respawn=2147483647 if kind==5 else today+Calendar.DAYS_PER_SEASON
	trip.cargo=1 if kind==5 else 3
	node.ready=today+REGEN[kind]
	totals.harvests+=1

func workshop(p: Dictionary) -> void:
	var depot:=stores[p.home]
	var held: Array=depot.stock
	var items: Array=depot.items
	var c: C=p.cultivation
	var roll := posmod(hash(Vector3i(today,p.id,41723)),100)
	if p.role=="Алхимик":
		if held[5]>0 and held[0]>0 and c.alchemy_level()>=30:
			held[5]-=1
			held[0]-=1
			if c.alchemy.resolve(5,c.alchemy_level(),roll):
				items[TRANSFORM]+=1
		elif held[1]>0 and items[LONGEVITY]<2:
			held[1]-=1
			if c.alchemy.resolve(3,c.alchemy_level(),roll):
				items[LONGEVITY]+=1
		elif held[0]>0 and items[WARM]<12:
			held[0]-=1
			if c.alchemy.resolve(1,c.alchemy_level(),roll):
				items[WARM]+=3
	elif p.role=="Кузнец":
		if held[2]>0 and items[COAT]==0:
			held[2]-=1
			items[COAT]=1
		elif held[3]>=2 and held[4]>=1:
			held[3]-=2
			held[4]-=1
			if c.forging.resolve(3,c.forge_level(),roll):
				depot["mirror"]=depot.get("mirror",0)+1
				totals.mirrors+=1
		elif held[2]>=1 and held[4]>=1:
			held[2]-=1
			held[4]-=1
			if c.forging.resolve(2,c.forge_level(),roll):
				depot["heart"]=depot.get("heart",0)+1
				totals.hearts+=1
	if p.role in ["Глава","Старейшина","Ученик","Лорд","Стражник"]:
		for item in [Gear.MIRROR,Gear.WINTER_HEART]:
			var key := "mirror" if item==Gear.MIRROR else "heart"
			if depot.get(key,0)>0 and c.realm()>=Gear.STAGE[item] and c.gear.owned[item]==0:
				depot[key]-=1
				c.gear.owned[item]+=1
				c.gear.auto_equip(c)
	if items[LONGEVITY]>0 and p.life.needs_pill(c) and p.life.gain(1,c)>0:
		items[LONGEVITY]-=1
		p.life.goods[1]+=1
		p.life.consume(1,c)

func supply_pill(p:Dictionary) -> void:
	var c:C=p.cultivation
	var items:Array=stores[p.home].items
	if c.ready_for_pill() and c.rank==40 and c.pills[3]==0 and items[TRANSFORM]>0:
		items[TRANSFORM]-=1
		c.pills[3]+=1

func save_state() -> Dictionary:
	return {"nodes":nodes.duplicate(true),"stores":stores.duplicate(true),"trips":trips.duplicate(true),"totals":totals.duplicate()}

static func valid_count(value: Variant) -> bool:
	return value is int and value>=0 and value<=2147483647

func restore(data: Variant,people: Array) -> bool:
	if not data is Dictionary or not data.get("nodes") is Array or data.nodes.size()!=nodes.size() or not data.get("stores") is Array or data.stores.size()!=stores.size():
		return false
	if not data.get("trips") is Dictionary or not data.get("totals") is Dictionary:
		return false
	for key in STATS:
		if not valid_count(data.totals.get(key)):
			return false
	for i in nodes.size():
		var node: Variant=data.nodes[i]
		if not node is Dictionary or node.get("point")!=nodes[i].point or node.get("resource")!=nodes[i].resource or node.get("kind")!=nodes[i].kind:
			return false
		for key in ["rank","birth","respawn","ready"]:
			if not valid_count(node.get(key)):
				return false
		if node.rank<1 or node.rank>C.MAX_RANK or node.birth>today:
			return false
	for depot in data.stores:
		if not depot is Dictionary or not depot.get("items") is Array or not depot.get("stock") is Array or depot.items.size()!=4 or depot.stock.size()!=6:
			return false
		for amount in depot.items+depot.stock+[depot.get("mirror",0),depot.get("heart",0)]:
			if not valid_count(amount):
				return false
	for id in data.trips:
		if not valid_count(id) or id>=people.size() or people[id].life.death_day>=0 or people[id].start>=0:
			return false
		var trip: Variant=data.trips[id]
		if not trip is Dictionary:
			return false
		for key in ["node","start","duration","cargo"]:
			if not valid_count(trip.get(key)):
				return false
		if trip.node>=nodes.size() or trip.start>today or trip.duration<1 or trip.duration>20 or trip.start+2*trip.duration<=today or trip.cargo>3:
			return false
	trips=data.trips.duplicate(true)
	totals=data.totals.duplicate()
	for i in nodes.size():
		nodes[i]=data.nodes[i].duplicate()
	for i in stores.size():
		stores[i]=data.stores[i].duplicate()
	return true
