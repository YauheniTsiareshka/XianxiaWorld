extends RefCounted

# A town's position in its region never changes. Offices can change hands.
const World=preload("res://world_data.gd")
const Domain=preload("res://regional_domains.gd")
const COUNT:=World.REGION_COUNT
const TRIBUTE:=4
const ARMY_COST:=32
const CHARTER:=50
var courts:={}
var offensives:={}
var history:=[]
var reigns:=[]
var stats:={"recognitions":0,"refusals":0,"inquiries":0,"exposures":0,"cleared":0,"oaths":0,
	"secessions":0,"tribute":0,"attacks":0,"annexations":0,"repulses":0,"aborted":0,
	"empires":0,"successions":0,"collapses":0,"outlaw_crowns":0,"betrayals":0}

static func key(area:int,index:int) -> int:
	return index*COUNT+area

static func town(m,k:int) -> Dictionary:
	return m.growth.areas[(k-1)%COUNT+1].villages[(k-1)/COUNT]

func event(sim,k:int,kind:String,label:String) -> void:
	stats[kind]+=1
	var day:int=sim.migration.day
	history.append([day,k,kind,label])
	if history.size()>768:history.pop_front()
	if kind in ["empires","successions","collapses"] or (courts[k].area in [1,15,17] and kind in ["annexations","exposures","oaths"]):
		sim.record_world_event(label)

func root(k:int) -> int:
	while courts[k].liege:k=courts[k].liege
	return k

func united(area:int,a:int,b:int) -> bool:
	var x:=key(area,a)
	var y:=key(area,b)
	return courts.has(x) and courts.has(y) and root(x)==root(y)

func adjacent(m,x:int,y:int) -> bool:
	var a:int=courts[x].area
	var b:int=courts[y].area
	return x!=y and (a==b or m.links[a].has(b))

func register(m,area:int,index:int) -> void:
	var k:=key(area,index)
	var v:=town(m,k)
	if not courts.has(k):
		courts[k]={"area":area,"liege":0,"bond":"","since":0,"cool":0,"ruler":0,"name":"","outlaw":false,
			"reputation":0,"legitimacy":0,"recognized":[],"refused":[],"trade":0,"merit":0,"infamy":0,
			"leads":0,"investigator":0,"due":0,"review":0,"exposed":0,"crown":0,"empire":"","tribute":0}
	var c:Dictionary=courts[k]
	var name:=Domain.person(v,v.lord)
	if c.ruler!=v.lord or c.name!=name:
		c.ruler=v.lord
		c.name=name
		c.outlaw=v.lord==-2 or v.members.any(func(p):return p.key==v.lord and p.get("outlaw",false))
		c.recognized.clear()
		c.refused.clear()
		c.leads=0
		if c.investigator:stats.cleared+=1
		c.investigator=0
		c.due=0
		c.exposed=0
		c.infamy=0
		c.since=m.day
		for other in courts.values():
			other.recognized.erase(k)
			other.refused.erase(k)
	if v.sold>c.trade:
		c.merit=mini(50,c.merit+mini(24,c.trade/5+(v.sold-c.trade)/5)-mini(24,c.trade/5))
		c.trade+=5*((v.sold-c.trade)/5)
	update_standing(m,k)

func update_standing(m,k:int) -> void:
	var c:Dictionary=courts[k]
	var v:=town(m,k)
	c.reputation=clampi(c.merit-c.infamy-(15 if c.outlaw else 0),-100,100)
	var tenure:=clampi((m.day-c.since)/2,0,18)
	c.legitimacy=clampi(40+tenure+int(v.capital>0)*12+c.reputation+mini(12,3*c.recognized.size()),0,100) if v.lord else 0

func prestige(k:int,delta:int) -> void:
	if not courts.has(k):return
	var c:Dictionary=courts[k]
	if delta<0:c.infamy=mini(90,c.infamy-delta)
	else:c.merit=mini(50,c.merit+delta)

func trace(m,gang:int,weight:int) -> void:
	# Leads belong to the patron, including when a client raids across a border.
	if not gang:return
	for k in courts:
		var v:=town(m,k)
		if v.from_fort==gang and v.lord and Domain.person(v,v.lord)==v.founder:
			courts[k].leads=mini(10,courts[k].leads+weight)
			return

func recognition(sim,k:int) -> void:
	var m=sim.migration
	var c:Dictionary=courts[k]
	for n in courts:
		if not adjacent(m,k,n) or not courts[n].ruler:continue
		var threshold:=37+posmod(hash([n,k,"recognize"]),21)
		var opinion:int=c.legitimacy+int(c.liege==n)*12
		if opinion>=threshold and m.day>=c.exposed:
			if n in c.recognized:continue
			c.refused.erase(n)
			c.recognized.append(n)
			event(sim,k,"recognitions","%s признаёт право %s на власть в городе «%s»."%[courts[n].name,c.name,town(m,k).name])
		elif opinion<threshold-4 or m.day<c.exposed:
			if n in c.refused:continue
			c.recognized.erase(n)
			c.refused.append(n)
			event(sim,k,"refusals","%s отказывается признать власть %s в городе «%s»."%[courts[n].name,c.name,town(m,k).name])

func investigate(sim,k:int) -> void:
	var m=sim.migration
	var c:Dictionary=courts[k]
	if c.investigator:
		if c.due>m.day:return
		var spy:int=c.investigator
		c.investigator=0
		c.due=0
		if courts[spy].ruler and c.leads*26+posmod(hash([m.day,k,spy]),65)>=78:
			prestige(k,-25)
			c.exposed=m.day+20
			prestige(spy,3)
			event(sim,k,"exposures","Город «%s» доказал, что %s помогает разбойникам. Соседи пересмотрят признание."%[town(m,spy).name,c.name])
			update_standing(m,k)
			recognition(sim,k)
		else:event(sim,k,"cleared","Следователям не хватило улик против %s."%c.name)
		c.leads=0
		c.review=m.day+12
	elif c.leads and m.day>=c.review:
		for n in courts:
			if not adjacent(m,k,n) or not courts[n].ruler or root(n)==root(k):continue
			var spy:=town(m,n)
			if spy.treasury<35 or spy.paid<2:continue
			spy.treasury-=8
			spy.cash+=8
			c.investigator=n
			c.due=m.day+4
			event(sim,k,"inquiries","Город «%s» расследует связи %s с шайками."%[spy.name,c.name])
			break

func subjects(k:int) -> int:
	var total:=0
	for c in courts.values():
		if c.liege==k and c.ruler:total+=1
	return total

func power(m,k:int) -> int:
	var v:=town(m,k)
	var c:Dictionary=courts[k]
	return v.guard+v.paid*2+mini(6,v.treasury/35)+int(v.capital>0)*6+mini(8,subjects(k)*3)+c.reputation/6+mini(6,v.members.size()/8)

func busy(k:int) -> bool:
	if offensives.has(k):return true
	for order in offensives.values():
		if order.target==k:return true
	return false

func bind_city(sim,k:int,liege:int,annexed:bool) -> void:
	if root(liege)==k or courts[k].liege:return
	var m=sim.migration
	var c:Dictionary=courts[k]
	c.liege=liege
	c.bond="annexed" if annexed else "oath"
	c.cool=m.day+18
	if not annexed:
		prestige(liege,3)
		event(sim,k,"oaths","%s из города «%s» присягает правителю города «%s»."%[c.name,town(m,k).name,town(m,liege).name])

func fealty(sim,k:int) -> void:
	var m=sim.migration
	var c:Dictionary=courts[k]
	if not c.liege:return
	var lord:Dictionary=courts[c.liege]
	var v:=town(m,k)
	var home:=town(m,c.liege)
	var broken:bool=not lord.ruler or not c.ruler
	if not broken and m.day>=c.cool and m.day%5==k%5:
		broken=lord.exposed>m.day or (power(m,k)>power(m,c.liege)+5 and lord.legitimacy<c.legitimacy)
		if broken and lord.exposed<=m.day:
			prestige(k,-10)
			stats.betrayals+=1
	if broken:
		event(sim,k,"secessions","Город «%s» вышел из подчинения города «%s»."%[v.name,home.name])
		c.liege=0
		c.bond=""
		c.cool=m.day+10
	elif m.day%5==0:
		var payment:=clampi(v.treasury-25,0,TRIBUTE)
		v.treasury-=payment
		home.treasury+=payment
		c.tribute+=payment
		stats.tribute+=payment

func offer(sim,k:int) -> void:
	var m=sim.migration
	var c:Dictionary=courts[k]
	var v:=town(m,k)
	if c.liege or c.crown or not c.ruler or v.lord==-1 or m.day<c.cool or busy(k) or m.day-v.city<12:return
	var chosen:=0
	var best:=power(m,k)+(4 if v.capital else 6)
	for n in courts:
		if not adjacent(m,k,n) or courts[n].liege or not town(m,n).capital or busy(n):continue
		if not n in c.recognized or not k in courts[n].recognized or courts[n].legitimacy<52:continue
		var strength:=power(m,n)
		if strength>best:
			chosen=n
			best=strength
	if not chosen:return
	var danger:int=20+mini(40,5*(best-power(m,k)))+int(v.treasury<90)*20
	if posmod(hash([k,chosen,m.day,"oath"]),100)<danger:bind_city(sim,k,chosen,false)

func deputy(m,v:Dictionary) -> int:
	var pick:=0
	var rank:=-1
	for p in v.members:
		if p.has("hauling") or p.student or p.key==v.lord or p.key==v.master or p.get("hurt",0)>m.day:continue
		if p.rank>rank:
			rank=p.rank
			pick=p.key
	return pick

func declare(sim,k:int) -> void:
	var m=sim.migration
	var c:Dictionary=courts[k]
	var v:=town(m,k)
	if not c.ruler or c.liege or m.day<c.cool or busy(k) or not v.capital or v.treasury<85 or v.paid<4:return
	if m.realms.sieges.has(c.area) or m.realms.wars.has(c.area):return
	var target:=0
	var best:=-1000
	for n in courts:
		var rival:Dictionary=courts[n]
		if not adjacent(m,k,n) or rival.liege or not rival.ruler or busy(n) or m.day<rival.cool:continue
		var goal:=town(m,n)
		if m.day-goal.city<14 or not deputy(m,goal):continue
		var scandal:bool=rival.exposed>m.day
		var dispute:bool=c.area==rival.area and (n in c.refused or k in rival.refused or m.realms.peace.has(c.area))
		if not scandal and not dispute and not sim.relations.hostile(c.area,rival.area):continue
		var gap:=power(m,k)-power(m,n)
		if gap< -3:continue
		var value:int=gap+int(goal.capital>0)*10+int(scandal)*14+int(dispute)*3
		if value>best:
			best=value
			target=n
	if not target or posmod(hash([k,m.day,"march"]),100)>=45:return
	var enemy:=town(m,target)
	var travel:=maxi(3,ceili(v.point.distance_to(enemy.point)/4000.0))
	v.treasury-=ARMY_COST
	v.cash+=ARMY_COST
	offensives[k]={"target":target,"due":m.day+travel,"leader":v.lord,"power":power(m,k)}
	c.cool=m.day+travel+15
	courts[target].cool=m.day+travel+10
	if courts[target].exposed<=m.day:prestige(k,-3)
	event(sim,k,"attacks","Город «%s» отправил войско на город «%s» в области №%d."%[v.name,enemy.name,courts[target].area])

func resolve(sim,k:int) -> void:
	var m=sim.migration
	var order:Dictionary=offensives[k]
	if order.due>m.day:return
	offensives.erase(k)
	var n:int=order.target
	var v:=town(m,k)
	var target:=town(m,n)
	var successor:=deputy(m,target)
	var rival:Dictionary=courts[n]
	if v.lord!=order.leader or not target.lord or not successor or courts[k].liege or rival.liege or v.paid<3:
		event(sim,k,"aborted","Войско города «%s» вернулось без боя."%v.name)
		return
	var assault:=mini(order.power,power(m,k))+posmod(hash([k,n,m.day]),15)
	var hold:=power(m,n)+6+posmod(hash([n,k,m.day]),7)
	if assault<=hold:
		prestige(k,-4)
		prestige(n,5)
		event(sim,n,"repulses","Город «%s» отбил наступление города «%s»."%[target.name,v.name])
		return
	var previous:String=rival.name
	if target.lord==-1:m.realms.resign(m)
	if target.lord==-2 and not target.locals.is_empty():
		var former=sim.society.all_people[target.locals[0]]
		former.role="Стражник"
		former.activity="Охраняет город "+target.name
	target.lord=successor
	register(m,rival.area,(n-1)/COUNT)
	bind_city(sim,n,k,true)
	prestige(k,6)
	var loot:=mini(25,target.treasury/4)
	target.treasury-=loot
	v.treasury+=loot
	event(sim,n,"annexations","Город «%s» захватил «%s». Вместо %s назначен %s. Взято серебра %d."%[v.name,target.name,previous,rival.name,loot])

func coronations(sim) -> void:
	var m=sim.migration
	var capitals:={}
	for k in courts:
		if not courts[k].ruler or not town(m,k).capital:continue
		var parent:=root(k)
		if not capitals.has(parent):capitals[parent]=[]
		capitals[parent].append(k)
	for k in courts:
		var c:Dictionary=courts[k]
		if not c.crown and not capitals.has(k):continue
		var states:Array=capitals.get(k,[])
		var qualified:bool=k in states and states.size()>=3 and states.any(func(n):return courts[n].area!=c.area)
		var home:=town(m,k)
		if c.crown and not qualified:
			event(sim,k,"collapses","%s утратила статус империи."%c.empire)
			c.crown=0
			c.empire=""
			continue
		if not qualified:continue
		var kind:="empires"
		if c.crown:
			if not reigns.is_empty():
				var last:Dictionary={}
				for i in range(reigns.size()-1,-1,-1):
					if reigns[i].seat==k:
						last=reigns[i]
						break
				if last.get("ruler")==c.ruler and last.get("name")==c.name:continue
			kind="successions"
		else:
			if home.treasury<CHARTER or c.legitimacy<50 or c.recognized.is_empty() or c.exposed>m.day:continue
			home.treasury-=CHARTER
			home.cash+=CHARTER
			c.crown=m.day
			c.empire="Империя «%s»"%home.name
		reigns.append({"seat":k,"day":m.day,"ruler":c.ruler,"name":c.name,"outlaw":c.outlaw,"empire":c.empire,"states":states.duplicate(),"kind":kind})
		if c.outlaw:stats.outlaw_crowns+=1
		event(sim,k,kind,"%s · на престол вступает %s. Государств под властью — %d."%[c.empire,c.name,states.size()])

func daily(sim) -> void:
	var m=sim.migration
	var day:int=m.day
	for area in m.growth.areas:
		var sites:Array=m.growth.areas[area].villages
		for i in sites.size():
			if sites[i].city:register(m,area,i)
	for k in offensives.keys():resolve(sim,k)
	for k in courts:
		fealty(sim,k)
		if not courts[k].ruler:continue
		investigate(sim,k)
		if day%5==k%5:recognition(sim,k)
	if day%5==0:
		for k in courts:offer(sim,k)
		for k in courts:declare(sim,k)
	coronations(sim)

func tally(m) -> Dictionary:
	var s:=stats.duplicate()
	s.merge({"vassals":0,"occupied":0,"independent":0,"active":0,"outlaw_emperors":0,"imperial_cities":0,"imperial_states":0,"pending":offensives.size(),"under_review":0})
	for k in courts:
		var c:Dictionary=courts[k]
		if c.investigator:s.under_review+=1
		if c.liege:
			if c.bond=="annexed":s.occupied+=1
			else:s.vassals+=1
		elif c.ruler:s.independent+=1
		if c.crown:
			s.active+=1
			if c.outlaw:s.outlaw_emperors+=1
		if courts[root(k)].crown:
			s.imperial_cities+=1
			if town(m,k).capital:s.imperial_states+=1
	return s

func save_state() -> Dictionary:
	return {"courts":courts.duplicate(true),"offensives":offensives.duplicate(true),"stats":stats.duplicate(),"history":history.duplicate(true),"reigns":reigns.duplicate(true)}

func restore(data:Variant,m,day:int) -> bool:
	if not data is Dictionary or not data.get("courts") is Dictionary or not data.get("offensives") is Dictionary:return false
	if not data.get("stats") is Dictionary or not data.get("history") is Array or not data.get("reigns") is Array:return false
	for field in stats:
		if not data.stats.get(field) is int or data.stats[field]<0:return false
	for k in data.courts:
		if not k is int or k<=0:return false
		var c:Variant=data.courts[k]
		if not c is Dictionary or c.get("area")!=(k-1)%COUNT+1 or not m.growth.areas.has(c.area):return false
		if (k-1)/COUNT>=m.growth.areas[c.area].villages.size() or not town(m,k).city:return false
		for field in ["liege","since","cool","legitimacy","trade","merit","infamy","leads","investigator","due","review","exposed","crown","tribute"]:
			if not c.get(field) is int or c[field]<0:return false
		if not c.get("reputation") is int or absi(c.reputation)>100 or c.legitimacy>100 or c.crown>day or c.since>day:return false
		if not c.get("ruler") is int or not c.get("name") is String or not c.get("outlaw") is bool or not c.get("empire") is String:return false
		if c.get("bond") not in ["","oath","annexed"] or (c.liege==0)!=(c.bond==""):return false
		if c.crown and (c.liege or not town(m,k).capital or c.empire.is_empty()):return false
		if c.investigator and (not data.courts.has(c.investigator) or c.due<=day):return false
		for list in ["recognized","refused"]:
			if not c.get(list) is Array:return false
			for n in c[list]:
				if not n is int or n==k or not data.courts.has(n):return false
	for k in data.courts:
		var n:int=k
		var chain:={}
		while n:
			if not data.courts.has(n) or chain.has(n):return false
			chain[n]=true
			n=data.courts[n].liege
	for k in data.offensives:
		var order:Variant=data.offensives[k]
		if not order is Dictionary or not data.courts.has(k) or not data.courts.has(order.get("target")) or k==order.target:return false
		if not order.get("due") is int or order.due<=day or not order.get("leader") is int or not order.get("power") is int:return false
	for e in data.history:
		if not e is Array or e.size()!=4 or not e[0] is int or e[0]>day or not data.courts.has(e[1]) or not stats.has(e[2]) or not e[3] is String:return false
	if data.reigns.size()!=data.stats.empires+data.stats.successions:return false
	for h in data.reigns:
		if not h is Dictionary or not data.courts.has(h.get("seat")) or not h.get("ruler") is int or not h.get("name") is String:return false
		if not h.get("outlaw") is bool or not h.get("day") is int or h.day>day or not h.get("states") is Array:return false
		if not h.get("empire") is String or h.get("kind") not in ["empires","successions"]:return false
		for n in h.states:
			if not data.courts.has(n):return false
	for field in ["courts","offensives","history","stats","reigns"]:set(field,data[field].duplicate(true))
	return true
