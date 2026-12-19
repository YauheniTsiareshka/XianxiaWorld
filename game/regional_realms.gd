extends RefCounted
const Traveller=preload("res://traveller_state.gd")

const Domain=preload("res://regional_domains.gd")
const Front=preload("res://regional_sieges.gd")
const HERO:=-1
const LOCAL:=-2
const CAPITAL_BEDS:=12
const CITY_PRICE:=5000
const SCHOOL_PRICE:=3000
const OFFICES:=["city","school"]
var scouts:={}
var stats:={"scouting":0,"warnings":0,"reports":0,"stood_down":0,"deferred":0,"siege_gear":0,
	"pacts":0,"relief":0,"contacts":0,"proxy_raids":0,"subsidies":0,"aid_goods":0,"bribes":0,"ransoms":0,"bribe_goods":0,"ransom_goods":0,
	"battles":0,"army_deaths":0,"army_wounds":0,"student_deaths":0,"student_wounds":0,"band_deaths":0,"band_wounds":0,
	"expeditions":0,"victories":0,"repelled":0,"cancelled":0,"walls":0,"recruits":0,
	"lords":0,"settled":0,"defended":0,"claims":0,"wars":0,"conquests":0,"capitals":0,"dues":0,"hero_cities":0,"hero_schools":0}
var history:=[]
var founders:=[]
var sieges:={}
var wars:={}
var peace:={}
var seat:={}
var next_siege:={}

func event(sim,id:int,kind:String,label:String) -> void:
	stats[kind]+=1
	if history.size()>=512:history.pop_front()
	history.append([sim.migration.day,id,kind,label])
	if id in [1,15,17]:sim.record_world_event("Область №%d · %s"%[id,label])

static func active(s: Dictionary) -> bool:
	return s.city>0 and s.lord!=0

static func pupils(s: Dictionary) -> int:
	var n:=0
	if not s.master or s.owner:return 0
	for p in s.members:
		if p.student:n+=1
	return n

static func strength(v:Dictionary) -> int:
	return v.paid*2+v.guard+mini(6,v.treasury/40)+int(v.capital>0)*4

static func subjects(sites:Array,number:int) -> int:
	var n:=0
	for v in sites:
		if v.patron==number and not v.owner:n+=1
	return n

func daily(sim,id:int,groups:Array) -> void:
	var m=sim.migration
	var day:int=m.day
	var sites:Array=m.growth.areas[id].villages
	for g in groups:
		if g.get("aiding",0) and g.watch<day:g.aiding=0
	Front.diplomacy(sim,id,groups,sites,day)
	for g in groups.duplicate():
		if not g.get("fort",0) or g.members.is_empty():continue
		if g.has("camp") and g.raid_city>=0:continue
		if g.get("phase","camp")!="camp":continue
		if g.wall<3 and day>=g.built+5 and g.labour>=15 and g.supplies>=3:
			g.labour-=15
			g.supplies-=3
			g.wall+=1
			g.built=day
			stats.walls+=1
		if g.aiding or not g.wall or g.garrison<3 or g.tithe<10 or g.supplies<12 or day-g.fort<12:continue
		if g.members.size()<14 or g.wins<2 or sieges.get(id,{}).get("target")==g.id:continue
		if g.has("camp") and g.members.any(func(p):return sim.society.band_trade.pending(p) or p.rival!=null):continue
		proclaim(sim,id,g,groups,sites,day)
	if sites.is_empty():return
	if id==m.CRANE and sim.town!=null:
		for v in sites:
			if v.locals.is_empty():continue
			var s=sim.society
			v.locals=v.locals.filter(func(n):return s.all_people[n].alive)
			if v.lord==LOCAL and (v.locals.is_empty() or s.all_people[v.locals[0]].person_name!=v.lord_name):
				if v.locals.is_empty():v.lord=0
				else:
					var heir=s.all_people[v.locals[0]]
					v.lord_name=heir.person_name
					heir.role="Лорд"
					heir.activity="Управляет городом "+v.name
	campaign(sim,id,sites,groups,day)
	territory(sim,id,sites,day)

func proclaim(sim,id:int,g:Dictionary,groups:Array,sites:Array,day:int) -> void:
	var m=sim.migration
	var name:String="Застава №%d"%g.id
	var v:Dictionary=m.growth.create_site(sim,m,id,g.point,name,"fort")
	v.city=day
	v.level=3
	v.from_fort=g.id
	v.contact=g.ally
	v.lord_name=g.leader_name
	v.stock=mini(100,g.supplies-12)
	v.since=g.fort
	v.founder=g.leader_name
	v.guard=mini(4,g.members.size()/5)
	if g.has("camp"):
		# The detailed roster remains the sole owner of these actors.
		v.lord=LOCAL
		for p in g.members:
			if p.person_name==v.lord_name:v.locals.push_front(p.social_id)
			else:v.locals.append(p.social_id)
			p.role="Лорд" if p.person_name==v.lord_name else "Стражник"
			p.faction=StringName(name)
			p.task=&""
			p.managed=false
			p.activity=("Управляет городом " if p.role=="Лорд" else "Охраняет город ")+name
			p.path.clear()
			p.path_index=0
			p.meditating=true
			var tax:=mini(p.silver,10)
			p.silver-=tax
			v.treasury+=tax
	else:
		v.lord=g.leader
		for p in g.members:
			v.members.append(Traveller.village_member(p))
		# Same initial household purse as for any other resettled migrant.
		v.treasury=120
		v.cash=20*v.members.size()-120
		stats.settled+=v.members.size()
		m.settled[id]+=v.members.size()
	var holdings:=0
	for village in sites:
		if village.owner!=g.id:continue
		village.owner=0
		village.patron=sites.size()
		village.claimed=day
		holdings+=1
	groups.erase(g)
	m.growth.stats.beds+=Domain.CITY_BEDS
	founders.append({"day":day,"area":id,"gang":g.id,"name":g.leader_name,"town":name,"followers":g.members.size(),"holdings":holdings})
	event(sim,id,"lords","%s провозглашает себя лордом города «%s». Под властью деревень — %d."%[g.leader_name,name,holdings])

func campaign(sim,id:int,sites:Array,groups:Array,day:int) -> void:
	if sieges.has(id):Front.battle(sim,id,sites,groups,day)
	elif scouts.has(id):Front.report(sim,id,sites,groups,day)
	else:Front.launch_scouts(sim,id,sites,groups,day)

func destroy(sim,id:int,sites:Array,g:Dictionary,city:Dictionary,school:Dictionary,day:int) -> void:
	var loot:=mini(g.supplies,Domain.storage_room(city))
	city.stock+=loot
	g.fort=0
	g.wall=0
	g.labour=0
	g.arms=0
	g.supplies=0
	g.garrison=0
	g.ruins=day
	g.built=day
	if g.has("phase"):
		g.phase="camp"
		g.target=-1
		g.spoils=0
		g.due=day+6
	for v in sites:
		if v.owner==g.id:
			v.owner=0
			v.freed=day
			sim.migration.domains.record(sim,id,"liberated","После штурма свободна деревня «%s»."%v.name)
	event(sim,id,"victories","Город «%s» и %s разрушили крепость №%d. Возвращено товаров %d."%[city.name,school.sect,g.id,loot])

func territory(sim,id:int,sites:Array,day:int) -> void:
	var cities:=[]
	var crowns=sim.migration.crowns
	for i in sites.size():
		var v:Dictionary=sites[i]
		if active(v):cities.append(i)
		if v.patron and (v.city or not active(sites[v.patron-1])):v.patron=0
		if v.patron and not v.owner and day%5==0:
			var capital:Dictionary=sites[v.patron-1]
			var due:=mini(4,mini(v.stock/4,Domain.storage_room(capital)))
			v.stock-=due
			capital.stock+=due
			v.dues+=due
			stats.dues+=due
	if wars.has(id):
		var w:Dictionary=wars[id]
		if w.due>day:return
		wars.erase(id)
		var village:Dictionary=sites[w.site]
		if crowns.united(id,w.attacker,w.defender):return
		if village.owner or village.city or village.patron!=w.defender+1 or not cities.has(w.attacker) or not cities.has(w.defender):return
		var attacker:Dictionary=sites[w.attacker]
		var defender:Dictionary=sites[w.defender]
		if strength(attacker)+posmod(hash([id,day,w.site]),13)>strength(defender)+4:
			crowns.prestige(crowns.key(id,w.attacker),3)
			village.patron=w.attacker+1
			village.claimed=day
			event(sim,id,"conquests","Город «%s» отбил у города «%s» деревню «%s»."%[attacker.name,defender.name,village.name])
		else:
			crowns.prestige(crowns.key(id,w.defender),3)
			defender.stock=maxi(0,defender.stock-5)
			event(sim,id,"defended","Город «%s» удержал деревню «%s»."%[defender.name,village.name])
	if cities.is_empty() or day%5!=id%5:return
	for i in sites.size():
		var v:Dictionary=sites[i]
		if v.city or v.owner or v.members.is_empty() or v.unsafe>day:continue
		if not v.patron:
			var nearest:int=cities[0]
			for n in cities:
				if sites[n].point.distance_to(v.point)<sites[nearest].point.distance_to(v.point):nearest=n
			if sites[nearest].paid<2:continue
			v.patron=nearest+1
			v.claimed=day
			event(sim,id,"claims","Деревня «%s» приняла покровительство города «%s»."%[v.name,sites[nearest].name])
		elif cities.size()>1 and day>=peace.get(id,0) and not sieges.has(id) and not scouts.has(id) and not wars.has(id) and day-v.claimed>=10:
			for n in cities:
				var rival:Dictionary=sites[n]
				if n==v.patron-1 or crowns.united(id,n,v.patron-1) or rival.treasury<40 or rival.paid<4:continue
				if subjects(sites,n+1)>subjects(sites,v.patron):continue
				crowns.prestige(crowns.key(id,n),-3)
				rival.treasury-=24
				rival.cash+=24
				wars[id]={"attacker":n,"defender":v.patron-1,"site":i,"due":day+4}
				peace[id]=day+21
				event(sim,id,"wars","Города «%s» и «%s» вступили в войну за «%s»."%[rival.name,sites[v.patron-1].name,v.name])
				break
	for n in cities:
		var city:Dictionary=sites[n]
		if city.capital or city.members.size()+city.locals.size()<36 or city.treasury<120 or day-city.city<20 or not subjects(sites,n+1):continue
		city.capital=day
		city.realm="Владение «%s»"%city.name
		city.treasury-=60
		city.cash+=60
		sim.migration.growth.stats.beds+=CAPITAL_BEDS
		event(sim,id,"capitals","Город «%s» стал столицей государства."%city.name)

func tally(m) -> Dictionary:
	var counts:=stats.duplicate()
	counts.sieges=sieges.size()
	counts.scouts=scouts.size()
	counts.conflicts=wars.size()
	counts.subjects=0
	counts.state_population=0
	for a in m.growth.areas.values():
		for v in a.villages:
			if v.patron and not v.owner:counts.subjects+=1
			if v.capital:counts.state_population+=v.members.size()+v.locals.size()
	return counts

func save_state() -> Dictionary:
	return {"stats":stats.duplicate(),"history":history.duplicate(true),"founders":founders.duplicate(true),
		"scouts":scouts.duplicate(true),"sieges":sieges.duplicate(true),"wars":wars.duplicate(true),"peace":peace.duplicate(),"next_siege":next_siege.duplicate(),"seat":seat.duplicate()}


func restore(data:Variant,m,day:int) -> bool:
	if not data is Dictionary or not data.get("stats") is Dictionary or not data.get("sieges") is Dictionary:return false
	for k in stats:
		if not data.stats.get(k) is int or data.stats[k]<0:return false
	for key in ["scouts","sieges","wars","peace","next_siege","seat"]:
		if not data.get(key) is Dictionary:return false
		for id in data[key]:
			if key=="seat":break
			if not m.growth.areas.has(id):return false
			var entry:Variant=data[key][id]
			if key in ["peace","next_siege"]:
				if not entry is int or entry<0:return false
				continue
			if not entry is Dictionary or not entry.get("due") is int or entry.due<=day:return false
			var fields:=["city","school"] if key!="wars" else ["attacker","defender","site"]
			for field in fields:
				if not entry.get(field) is int or entry[field]<0 or entry[field]>=m.growth.areas[id].villages.size():return false
			if key=="scouts":
				if not entry.get("warned") is bool or data.sieges.has(id):return false
			if key=="sieges":
				for squad in ["guards","students"]:
					if not entry.get(squad) is Array or entry[squad].is_empty() or entry[squad].size()>6:return false
					for n in entry[squad]:
						if not n is int or n<1 or n>m.serial:return false
			if key!="wars":
				for field in ["target","since","power" if key=="sieges" else "travel"]:
					if not entry.get(field) is int or entry[field]<0:return false
	if not data.get("history") is Array or data.history.size()>512 or not data.get("founders") is Array or data.founders.size()!=data.stats.lords:return false
	for e in data.history:
		if not e is Array or e.size()!=4 or not e[0] is int or e[0]>day or not m.growth.areas.has(e[1]) or not stats.has(e[2]) or not e[3] is String:return false
	for f in data.founders:
		if not f is Dictionary or not f.get("name") is String or not f.get("town") is String:return false
		for field in ["day","area","gang","followers","holdings"]:
			if not f.get(field) is int or f[field]<0:return false
		if not m.growth.areas.has(f.area) or f.day>day:return false
	var offices:=0
	var towns:=0
	var capitals:=0
	for id in m.growth.areas:
		var sites:Array=m.growth.areas[id].villages
		for i in sites.size():
			var v:Dictionary=sites[i]
			if v.patron and (v.patron>sites.size() or v.city or not sites[v.patron-1].city):return false
			if v.capital:capitals+=1
			if v.from_fort:towns+=1
			if v.master==HERO or v.lord==HERO:
				offices+=1
				if data.seat.get("area")!=id or data.seat.get("index")!=i:return false
				if data.seat.get("office")!=("city" if v.lord==HERO else "school"):return false
	if offices!=int(not data.seat.is_empty()) or towns!=data.stats.lords or capitals!=data.stats.capitals:return false
	for field in ["history","stats","scouts","sieges","wars","peace","next_siege","seat","founders"]:
		set(field,data[field].duplicate(true))
	return true


func home(m) -> Dictionary:
	return {} if seat.is_empty() else m.growth.areas[seat.area].villages[seat.index]

func invitation(m,id:int,p:Dictionary) -> bool:
	if seat.get("area")!=id:return false
	var v:=home(m)
	if v.owner or v.unsafe>m.day or v.members.size()>=Domain.capacity(v):return false
	if v.members.size()>=8 and p.key%2!=0:return false
	m.growth.admit(v,p)
	return true

static func hero_region(sim) -> int:
	var m=sim.migration
	for id in m.links:
		if m.growth.inside(id,sim.hero_point,35):return id
	return 0

static func site_problem(sim,id:int) -> String:
	var p:Vector2=sim.hero_point
	if id==0 or not sim.terrain.is_land_tile(Vector2i(p)):return "Нужен сухой участок в глубине области."
	var sites:Array=sim.migration.growth.areas[id].villages
	if sites.any(func(v):return v.point.distance_to(p)<150):return "Отойди от поселения на 150 м."
	var groups:Array=sim.society.bands if id==17 and sim.town!=null else sim.migration.bands[id]
	if groups.any(func(g):return not g.members.is_empty() and g.get("camp",g.get("point",p)).distance_to(p)<100):return "Рядом разбойничий лагерь."
	if sim.provinces.has(id):
		var land=sim.provinces[id].land
		if land.sites.any(func(v):return v.point.distance_to(p)<150) or land.places.any(func(v):return p.distance_to(v.point)<v.radius+30):return "Выбери участок вдали от поселений и природных объектов."
	elif id==17 and sim.town!=null:
		if sim.town.city_at(p)>=0 or sim.town.is_street(p,18) or sim.Town.HAMLETS.any(func(v):return v.point.distance_to(p)<120):return "Выбери участок за городом вдали от дороги и деревень."
		for x in [-12,0,12]:
			for y in [-12,0,12]:
				if not sim.is_regional_land(p+Vector2(x,y)):return "Нужна свободная площадка для строительства."
	return ""

func founding_problem(sim,office:String) -> String:
	if not seat.is_empty():return "Ты уже основал владение."
	if sim.Yin.joined(sim) or sim.society.factions.hero!=-1 or sim.admission.joined or sim.admission.pending() or sim.society.hero_oath.serving():return "Сначала покинь фракцию и заверши обязательства."
	if sim.hero.hp<=0 or sim.hero.breaking_through() or sim.life_ended():return "Сейчас основать владение нельзя."
	if office not in OFFICES:return "Неизвестный тип владения."
	if office=="city" and sim.hero.rank<11:return "Для города требуется Заложение Основ."
	if office=="school" and sim.hero.rank<21:return "Для секты требуется Создание Ядра."
	if sim.silver<(CITY_PRICE if office=="city" else SCHOOL_PRICE):return "Недостаточно серебра."
	return site_problem(sim,hero_region(sim))

func found(sim,office:String,name:String) -> String:
	var issue:=founding_problem(sim,office)
	if not issue.is_empty():return issue
	var m=sim.migration
	var id:=hero_region(sim)
	var sites:Array=m.growth.areas[id].villages
	name=name.strip_edges()
	if name.is_empty() or name.length()>28 or name.contains("[") or name.contains("]") or name.contains("\n"):return "Название должно содержать от 1 до 28 знаков без скобок."
	if sites.any(func(v):return v.name==name or v.sect==name):return "В этой области уже есть такое название."
	var city:=office=="city"
	var cost:=CITY_PRICE if city else SCHOOL_PRICE
	sim.silver-=cost
	seat={"area":id,"index":sites.size(),"office":office}
	var v:Dictionary=m.growth.create_site(sim,m,id,sim.hero_point,name,"hero")
	v.founder="Герой"
	v.stock=40
	v.cash=cost/10
	v.level=3 if city else 2
	if city:
		v.lord=HERO
		v.city=maxi(1,m.day)
		v.treasury=cost/5
	else:
		v.master=HERO
		v.sect=name
	m.growth.stats.beds+=Domain.capacity(v)
	var message:=("Основан город «%s»." if city else "Основана секта «%s».")%name
	event(sim,id,"hero_cities" if city else "hero_schools",message)
	return message+" Переселенцы могут занять свободные места."

func resign(m) -> String:
	if seat.is_empty():return "Нет владения."
	var v:=home(m)
	if seat.office=="city":
		v.lord=0
	else:
		v.master=0
		for p in v.members:
			if p.student:
				v.master=p.key
				p.student=false
				break
		if not v.master:v.sect=""
	seat={}
	return "Ты оставил пост. Поселение сохранено."
