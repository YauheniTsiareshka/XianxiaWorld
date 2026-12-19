extends RefCounted
const Traveller=preload("res://traveller_state.gd")

# Public offices refer to migrant keys, never copies of the people.
const CITY_BEDS:=36
const CHARTER_INTERVAL:=45
const GARRISON:=3
const UNION_LIMIT:=30
const TITLES:=["Речной Луны","Девяти Гор","Ясного Неба","Пурпурного Листа","Горного Эха"]
var stats:={"cities":0,"sects":0,"mergers":0,"forts":0,"lost_forts":0,"forged":0,
	"captures":0,"liberated":0,"tribute":0,"trade":0,"tax":0,"wages":0,"disciples":0}
var history:=[]

func record(sim,id: int,kind: String,label: String) -> void:
	stats[kind]+=1
	var day: int=sim.migration.day
	if history.size()>=256:history.pop_front()
	history.append([day,id,kind,label])
	if id in [1,15,17]:
		sim.record_world_event("Область №%d · %s"%[id,label])

static func initialize(v: Dictionary) -> void:
	v.merge({"rations":0,"contact":0,"source":"settler","lord_name":"","locals":[],"from_fort":0,"founder":"","realm":"","capital":0,"patron":0,"dues":0,"claimed":0,"city":0,"lord":0,"treasury":0,"cash":0,"market":0,"sold":0,"paid":0,
		"sect":"","master":0,"owner":0,"taken":0,"tribute":0,"freed":0})

static func storage_room(v: Dictionary) -> int:
	# Leave room for unsold cargo, even if tribute or loot arrives first.
	return maxi(0,100-v.stock-v.get("freight",{}).get("trip",{}).get("cargo",0))

static func capacity(v: Dictionary) -> int:
	return CITY_BEDS+12 if v.capital else (CITY_BEDS if v.city>0 else 8*v.level)

static func title(v: Dictionary) -> String:
	return ("Столица " if v.capital else ("Город " if v.city>0 else "Деревня "))+v.name

static func person(v: Dictionary,key: int) -> String:
	if key==-1:return "Вы"
	if key==-2:return v.lord_name
	for p in v.members:
		if p.key==key:return p.name
	return "—"

static func defense(v: Dictionary) -> int:
	return 2+3*v.guard+v.level+v.paid+int(v.master!=0)*3

# The village economy circulates settlers' savings. A charter buys materials
# and labour locally. Market purchases transfer cash between communities.
func civic(sim,id: int,v: Dictionary,a: Dictionary,day: int) -> void:
	var shop=sim.migration.market(sim,id) if v.has("point") else null
	if shop!=null and v.members.size()>=8 and day%3==1:
		for p in v.members:
			if not p.has("cultivation"):Traveller.attach(p,day)
		var reserved:={}
		reserved[v.lord]=true
		reserved[v.master]=true
		shop.staff(v.members,day,-1,reserved)
	for i in range(v.members.size()-1,-1,-1):
		var member:Dictionary=v.members[i]
		if member.has("hauling"):
			Traveller.age(member,day)
			continue
		if shop!=null and Traveller.age(member,day) and (member.get("hurt",0)<=day or member.has("journey")):
			Traveller.use_supplies(member)
			var free:bool=member.key not in [v.lord,v.master] and not member.has("job")
			if free and not member.has("journey") and shop.habitat!=null and shop.habitat.explore(member,v.point,day):continue
			if shop.turn(member,day,v.point,free):continue
		var time:=0.45 if member.student else 0.18
		if not Traveller.practice(member,day,0.0 if member.get("hurt",0)>day else time):
			if shop!=null:sim.migration.release_companions(sim,id,member,v.point)
			v.members.remove_at(i)
	var count: int=v.members.size()+v.locals.size()
	var fit:=count
	var lord: Dictionary={}
	var founder: Dictionary={}
	var pupils:=0
	var master_alive:bool=v.master==-1
	for p in v.members:
		if p.key==v.master:master_alive=true
		if p.student:pupils+=1
		if p.key==v.lord:lord=p
		if p.has("hauling") or p.has("journey") or p.get("hurt",0)>day:
			fit-=1
			continue
		if p.key!=v.lord and p.rank>=10 and (founder.is_empty() or p.key<founder.key):
			founder=p
	if v.master and not master_alive:
		v.master=founder.get("key",0)
		if v.master==0:
			v.sect=""
			for p in v.members:p.student=false
			pupils=0
		elif founder.student:
			founder.student=false
			pupils-=1
	if v.owner==0 and day>=v.unsafe:
		if v.city==0 and v.master!=-1 and v.level==3 and count>=24 and day-v.since>=75 and v.works>=200 and v.stock>=60 and a.materials>=48 and v.cash>=120:
			if not a.villages.any(func(site):return site.city>0 and day-site.city<CHARTER_INTERVAL):
				v.city=day
				a.materials-=48
				v.works-=200
				v.stock-=60
				v.cash-=120
				v.treasury=120
				sim.migration.growth.stats.beds+=CITY_BEDS-24
				record(sim,id,"cities","Поселение «%s» получило статус города."%v.name)
		if v.lord!=-1 and not founder.is_empty() and count>=16 and v.stock>=32 and v.master==0 and not a.villages.any(func(site):return site.master!=0):
			v.stock-=32
			v.master=founder.key
			v.sect="Секта "+TITLES[(id+v.master)%TITLES.size()]+" · "+v.name
			record(sim,id,"sects","%s открывает школу «%s»."%[founder.name,v.sect])
	if v.master and pupils<6 and v.stock>=2 and day%3==0:
		for p in v.members:
			if not p.has("hauling") and not p.has("journey") and not p.has("job") and not p.student and p.key!=v.master and p.key!=v.lord and p.rank>=2 and p.get("hurt",0)<=day:
				p.student=true
				v.stock-=2
				stats.disciples+=1
				break
	v.guard=mini(v.level+1,fit/5)
	if v.city==0:return
	if lord.is_empty() and v.lord>=0:
		for p in v.members:
			if p.has("hauling") or p.has("journey") or p.key==v.master or p.student:continue
			if lord.is_empty() or p.rank>lord.rank:lord=p
		v.lord=lord.get("key",0)
	if day%5!=0:
		v.guard+=v.paid
		return
	var tax:=mini(v.cash,count/3) if v.lord else 0
	v.cash-=tax
	v.treasury+=tax
	stats.tax+=tax
	v.paid=mini(6,mini(fit/5,v.treasury/2))
	v.treasury-=2*v.paid
	v.cash+=2*v.paid
	stats.wages+=2*v.paid
	v.guard+=v.paid
	# Imported goods enter the market only when a carrier arrives.
	var sale:=mini(v.market,mini(count/4,v.cash/2))
	v.sold+=sale
	v.market-=sale
	v.cash-=2*sale
	v.treasury+=2*sale

static func camp_fields() -> Dictionary:
	return {"ally":0,"watch":0,"aiding":0,"arrival":0,"patron_id":0,"wall":0,"ruins":0,"built":0,"fort":0,"labour":0,"arms":0,"unions":0,"garrison":0,"tithe":0,"leader_name":""}

static func available(g: Dictionary) -> int:
	return maxi(0,g.members.size()-g.garrison)

static func bonus(g: Dictionary) -> int:
	return mini(g.arms,available(g))+int(g.fort>0)*2

func forge(sim,id: int,g: Dictionary,day: int) -> void:
	if g.members.is_empty():return
	g.labour=mini(200,g.labour+available(g))
	if not g.fort and (not g.ruins or day-g.ruins>=30) and g.members.size()>=10 and g.labour>=40 and (g.wins>0 or g.unions>0):
		g.fort=day
		g.built=day
		g.labour-=40
		record(sim,id,"forts","Отряд №%d построил крепость. Главарь — %s."%[g.id,g.leader_name])
	if not g.fort or g.labour<12 or g.arms>=g.members.size():return
	# A smith can rework spoils or spend more days gathering local ore.
	if g.supplies>=2:
		g.supplies-=2
		g.labour-=12
	elif g.labour>=28:g.labour-=28
	else:return
	g.arms+=1
	stats.forged+=1

func combine(sim,id: int,groups: Array,detailed:=false) -> void:
	var waiting: Array=[]
	for g in groups:
		if g.members.is_empty() or g.get("aiding",0) or g.get("watch",0)>0 and g.watch>=sim.migration.day:continue
		if detailed:
			if g.raid_city>=0 or g.members.any(func(p):return not p.alive or p.rival!=null or p.task!=&"outlaw" or sim.society.band_trade.pending(p) or p.point.distance_to(g.camp)>45):continue
		elif g.phase!="camp":continue
		waiting.append(g)
	# No chains of mergers in one day. A fortified group keeps its base.
	waiting.sort_custom(func(x,y):return authority(x)>authority(y))
	var used:={}
	for g in waiting:
		if used.has(g.id) or g.members.size()>=UNION_LIMIT:continue
		for h in waiting:
			if g.id==h.id or used.has(h.id) or h.ally or h.patron_id or h.fort or authority(h)>authority(g):continue
			var total: int=g.members.size()+h.members.size()
			if total<8 or total>UNION_LIMIT or g.point.distance_to(h.point)>4000:continue
			if detailed:
				for p in h.members:p.faction=StringName(g.name)
			g.members.append_array(h.members)
			g.wins+=h.wins
			g.supplies+=h.supplies
			g.unions+=h.unions+1
			g.labour+=h.labour
			g.arms+=h.arms
			groups.erase(h)
			used[g.id]=true
			used[h.id]=true
			record(sim,id,"mergers","Шайки №%d и №%d объединились. Бойцов %d."%[g.id,h.id,total])
			break

static func authority(g: Dictionary) -> int:
	return int(g.fort>0)*10000+g.wins*10+g.members.size()+g.arms

func take(sim,id: int,g: Dictionary,v: Dictionary,day: int) -> void:
	if v.city or v.owner or not g.fort or available(g)<GARRISON+3:return
	v.owner=g.id
	v.taken=day
	g.garrison+=GARRISON
	record(sim,id,"captures","Отряд №%d захватил деревню «%s»."%[g.id,v.name])

func control(sim,id: int,groups: Array,day: int) -> void:
	var sites: Array=sim.migration.growth.areas[id].villages
	var forces:={}
	var aid:=0
	for v in sites:
		if v.owner==0:
			if v.city:aid+=v.paid
			if v.master:aid+=3
	for g in groups:
		if not g.has("id"):continue
		g.garrison=0
		if g.fort and not g.members.is_empty():forces[g.id]=g
	for v in sites:
		if not v.owner:continue
		var g: Dictionary=forces.get(v.owner,{})
		var rescue: bool=day-v.taken>=12 and (day-v.taken)%12==0 and aid>0
		if g.is_empty() or available(g)<GARRISON+2 or (rescue and defense(v)+aid+posmod(hash([day,v.name]),8)>available(g)+bonus(g)+6):
			record(sim,id,"liberated","Деревня «%s» освободилась от шайки №%d."%[v.name,v.owner])
			v.owner=0
			v.freed=day
			continue
		g.garrison+=GARRISON
		if day>v.taken and (day-v.taken)%5==0:
			var amount:=mini(10,v.stock/3)
			g.supplies+=amount
			g.tithe+=amount
			v.stock-=amount
			v.tribute+=amount
			stats.tribute+=amount

func tally(migration) -> Dictionary:
	var counts:=stats.duplicate()
	counts.held=0
	counts.city_population=0
	counts.active_sects=0
	counts.fortresses=counts.forts-counts.lost_forts-migration.realms.stats.victories-migration.realms.stats.lords
	counts.unique=0
	for a in migration.growth.areas.values():
		for v in a.villages:
			if v.owner:counts.held+=1
			if v.taken:counts.unique+=1
			if v.city:counts.city_population+=v.members.size()+v.locals.size()
			if v.master:counts.active_sects+=1
	return counts

static func valid_camp(g: Dictionary) -> bool:
	for k in camp_fields():
		if k=="leader_name":
			if not g.get(k) is String:return false
		elif not g.get(k) is int or g[k]<0:return false
	return g.wall<=3 and g.garrison%GARRISON==0 and (g.fort>0 or g.garrison==0)

static func valid_owners(area: Dictionary,bands: Array) -> bool:
	var posted:={}
	for v in area.villages:
		if v.owner:posted[v.owner]=posted.get(v.owner,0)+GARRISON
	for g in bands:
		if not g.get("fort",0):continue
		if g.garrison!=posted.get(g.id,0):return false
		posted.erase(g.id)
	return posted.is_empty()

func save_state() -> Dictionary:
	return {"stats":stats.duplicate(),"history":history.duplicate(true)}

func restore(data: Variant,day: int) -> bool:
	if not data is Dictionary or not data.get("stats") is Dictionary or not data.get("history") is Array or data.history.size()>256:return false
	for k in stats:
		if not data.stats.get(k) is int or data.stats[k]<0:return false
	for e in data.history:
		if not e is Array or e.size()!=4 or not e[0] is int or e[0]>day or not e[1] is int or not stats.has(e[2]) or not e[3] is String:return false
	stats=data.stats.duplicate()
	history=data.history.duplicate(true)
	return true
