extends "res://spirit_nursery.gd"

# Daily equivalent of the real-time hunting grounds. Dens, loose creatures,
# packs and treasure are shared by local households, visitors and the hero.
const Ranges=preload("res://spirit_ranges.gd")
const Fight=preload("res://spirit_battles.gd")
const Sense=preload("res://spirit_sense.gd")
const Vault=preload("res://vault_missions.gd")
const Injury=preload("res://injury.gd")
const HUNT_RADIUS:=600.0
const PERIOD:=12
const WINDOW:=3
const ENTRY:=80
var region:int
var today:int
var free:={}
var grounds:Array[Dictionary]=[]
var vaults:Array[Dictionary]=[]
var ranges:=Ranges.new()
var stats:={"born":0,"roamed":0,"hunts":0,"first":0,"final":0,"crowns":0,"duels":0,
	"changes":0,"fallen":0,"tamed":0,"adopted":0,"released":0,"attacks":0,"repelled":0,
	"orders":0,"hunted":0,"battles":0,"wounded":0,"caravans":0,"lost":0,"attempts":0,"loot":0}
var history:Array=[]

func _init(land,day:int) -> void:
	region=land.ID
	today=day
	for place in land.places:
		if place.kind not in ["forest","dune","spring"]:continue
		var point:Vector2=place.point
		var nearest:Vector2=land.sites[0].point
		for home in land.sites:
			if point.distance_squared_to(home.point)<point.distance_squared_to(nearest):
				nearest=home.point
		var edge:=point.move_toward(nearest,minf(place.radius+2.0,point.distance_to(nearest)*0.85))
		var i:=sites.size()
		var age:=posmod(day-i%INTERVAL,INTERVAL)
		var start:=day-age
		var litter:=floori(float(start)/INTERVAL)
		var present:=start>=0 and age<NEST_DAYS
		sites.append({"point":edge,"name":place.name,"cub_day":start if present else start+INTERVAL,
			"litter":litter if present else litter+1})
		grounds.append({"point":edge,"members":[],"ruler":0,"since":0,"lord":false,"pack":[],
			"hares":Ranges.MAX_HARES,"truce":0,"watch":-1})
		if vaults.size()<3:
			var door:=nearest.move_toward(edge,minf(1200.0,nearest.distance_to(edge)*0.8))
			vaults.append({"point":door,"winner":"","legacy":false,"opened":-1})
		if present:
			birth(i,start)
			for elapsed in age:nursery[i].cultivate(1,true)

static func frontier(id:int,hub:Vector2,polygon:PackedVector2Array) -> Dictionary:
	var places:=[]
	for i in 4:
		var offset:=Vector2.from_angle(id*0.52+i*1.57)*(460.0+330.0*i)
		var pos:=hub+offset
		for attempt in 24:
			if Geometry2D.is_point_in_polygon(pos,polygon):break
			pos=hub+offset.rotated(attempt*0.43)*0.7
		if not Geometry2D.is_point_in_polygon(pos,polygon):pos=Geometry2D.get_closest_point_to_segment(hub,polygon[0],polygon[1]).lerp(polygon[0],0.1*i)
		places.append({"point":pos,"kind":"forest","name":"Духовные угодья №%d"%(i+1),"radius":1.0})
	return {"ID":id,"sites":[{"point":hub}],"places":places}

func born(i:int,b:Companion) -> void:
	b.uid=(region<<48) | ((b.born+1)<<16) | (i+1)
	stats.born+=1

func roam(i:int,b:Companion,day:int) -> void:
	stats.roamed+=1
	add(i,b,day)

func add(i:int,b:Companion,day:int) -> void:
	var g:=grounds[i]
	free[b.uid]={"beast":b,"site":i,"since":day,"point":g.point,"guard":false,"rest_day":0,"wounds":0.0}
	g.members.append(b.uid)

func remove(uid:int) -> void:
	var g:=grounds[free[uid].site]
	g.members.erase(uid)
	g.pack.erase(uid)
	if g.ruler==uid:
		g.erase("bounty")
		g.ruler=0
		g.lord=false
		g.pack.clear()
	free.erase(uid)

func release(c,point:Vector2) -> void:
	if c==null or c.companion.species<0 or grounds.is_empty():return
	var i:=nearest_site(point)
	for b in [c.companion,c.second_companion]:
		if b.species<0 or b.uid<=0:continue
		add(i,b,today)
		stats.released+=1
	c.companion=Companion.new()
	c.second_companion=Companion.new()

func nearest_site(point:Vector2) -> int:
	var best:=INF
	var found:=-1
	for i in grounds.size():
		var d:=point.distance_squared_to(grounds[i].point)
		if d<best:
			best=d
			found=i
	return found

func advance(day:int) -> void:
	while today<day:
		today+=1
		advance_litters(today,today-1)
		for i in grounds.size():sunrise(i,grounds[i])
		for i in vaults.size():
			var v:=vaults[i]
			if posmod(today-region-i*4,PERIOD)==0:
				v.opened=today
				v.winner=""

func sunrise(i:int,g:Dictionary) -> void:
	g.hares=mini(Ranges.MAX_HARES,g.hares+1)
	if g.members.is_empty():return
	var candidate:=0
	var best:=-1.0
	# Rotate first access to prey. Failed hunts leave it for the next animal.
	for n in g.members.size():
		var uid:int=g.members[(n+today)%g.members.size()]
		var a:Dictionary=free[uid]
		if a.since>=today:continue
		var b:Companion=a.beast
		var was:=b.stage()
		b.cultivate(1,true)
		var roll:=posmod(hash([uid,today]),100)
		a.wounds=maxf(0,a.wounds-Fight.maximum(b)*0.22)
		a.point=g.point+Vector2.from_angle(roll*0.063)*(3+roll%13)
		var chance:int=[58,50,66][b.species]+10*b.stage()+(12 if uid==g.ruler else (6 if uid in g.pack else 0))
		if g.hares>0 and a.rest_day<=today and roll<chance:
			g.hares-=1
			b.hunts+=1
			b.spirit=minf(Companion.FINAL,b.spirit+1.5)
			stats.hunts+=1
		if b.stage()>was:stats["first" if was==0 else "final"]+=1
		if b.stage()==0 or b.hunts<2 or uid==g.ruler or a.rest_day>today:continue
		var power:=ranges.power(b)+roll*0.25
		if power>best:
			best=power
			candidate=uid
	if candidate and today>=g.truce:
		if not g.ruler:take(g,candidate)
		elif ranges.power(free[candidate].beast)>=ranges.power(free[g.ruler].beast)*0.8:
			duel(g,candidate)
	if g.ruler:
		var owner:Companion=free[g.ruler].beast
		if not g.lord and owner.stage()==2 and owner.hunts>=Ranges.MIN_HUNTS and today-g.since>=Ranges.MIN_REIGN:
			g.lord=true
			stats.crowns+=1
		# A beast belongs to one hunting ground even when circles overlap.
		var local:={}
		for uid in g.members:local[uid]=free[uid]
		ranges.war.muster(local,g,i,today)
	# Limited food forces old, isolated beasts to leave crowded territories.
	if g.members.size()>8:
		for uid in g.members:
			if uid!=g.ruler and uid not in g.pack:
				remove(uid)
				stats.fallen+=1
				break

func take(g:Dictionary,uid:int) -> void:
	if g.ruler:stats.changes+=1
	g.erase("bounty")
	g.ruler=uid
	g.since=today
	g.pack.clear()
	g.lord=false

func duel(g:Dictionary,rival:int) -> void:
	var owner:int=g.ruler
	stats.duels+=1
	# Resolve the same contest in rounds with persistent injuries.
	for turn in 24:
		var actor:int=owner if turn%2==0 else rival
		var enemy:int=rival if actor==owner else owner
		var b:Companion=free[actor].beast
		var target:Dictionary=free[enemy]
		var power:float=(140+5*ranges.power(b))*(0.8+posmod(hash([actor,today,turn]),61)*0.01)
		target.wounds+=power
		if Fight.health(target)>0.14*Fight.maximum(target.beast):continue
		if actor==rival:take(g,rival)
		if Fight.health(target)<=0:
			remove(enemy)
			stats.fallen+=1
		else:target.rest_day=today+5
		break
	g.truce=today+(7 if owner!=g.ruler else 4)

func nearest_cub(point:Vector2,reach:float) -> int:
	var best:=reach*reach
	var found:=-1
	for i in nursery:
		var distance:=point.distance_squared_to(sites[i].point)
		if distance<=best:
			best=distance
			found=i
	return found

func tame(c,i:int,day:int) -> bool:
	if not super.tame(c,i,day):return false
	stats.tamed+=1
	return true

func nearby(point:Vector2,reach:float) -> int:
	var best:=reach*reach
	var found:=0
	for uid in free:
		var d:=point.distance_squared_to(free[uid].point)
		if d<best:
			found=uid
			best=d
	return found

func required(uid:int) -> int:
	var a:Dictionary=free[uid]
	var g:=grounds[a.site]
	return 16 if g.lord and g.ruler==uid else 1+5*a.beast.stage()

func adopt(c,uid:int) -> bool:
	if not free.has(uid) or c.injured:return false
	var a:Dictionary=free[uid]
	if a.since>=today or a.rest_day>today or Sense.power(c)<required(uid) or not c.bond_with(a.beast):return false
	a.beast.bond=0.0
	remove(uid)
	stats.adopted+=1
	if c.second_companion.species>=0:second_bond.emit(c)
	return true

func seek(p:Dictionary,point:Vector2,day:int) -> bool:
	var c=p.cultivation
	var draw:=posmod(hash([p.uid,day]),100)
	if c.manual_levels[Vault.C.LESHY]>=30:draw/=4
	if not seeks_cub(c,draw):return false
	var reach:=1500.0 if c.manual_levels[Vault.C.LESHY]>0 else SEARCH_RADIUS
	var i:=nearest_cub(point,reach)
	if i>=0:return tame(c,i,day)
	if free.is_empty() or posmod(hash([p.uid,day,region]),12)!=0:return false
	return adopt(c,nearby(point,reach))

func opened(i:int) -> bool:
	var a:=vaults[i]
	return a.opened>=0 and today>=a.opened and today<a.opened+WINDOW and a.winner==""

func entrance(at:Vector2,radius:float) -> int:
	for i in vaults.size():
		if opened(i) and at.distance_squared_to(vaults[i].point)<=radius*radius:return i
	return -1

func challenge(i:int) -> int:
	return (i+int(vaults[i].opened/PERIOD))%4

func rune(i:int) -> int:
	return posmod(hash([region,i,vaults[i].opened]),3)

func attempt(i:int,c,name:String,p:Dictionary={},hero=null,choice:=-1) -> String:
	if i<0 or i>=vaults.size() or not opened(i):return "Проход уже закрыт."
	if c.active_manual<0 or c.hp<=0 or c.injured or c.breaking_through() or c.qi<ENTRY:return "Для входа нужен здоровый культиватор и 80 ци."
	var v:=vaults[i]
	var kind:=challenge(i)
	c.qi-=ENTRY
	stats.attempts+=1
	var solved:=choice==rune(i)
	if kind==2:
		var damage:float=c.attack()+c.companion.power(c)+c.second_companion.power(c)
		solved=damage>=600+120*i
	elif kind==3:solved=solved and Sense.power(c)>=8
	elif kind==1 and not solved:c.qi=maxf(0,c.qi-160)
	if not solved:return "Испытание не пройдено."
	var goods:=Vault.treasure(i,v.opened,not v.legacy,region)
	if hero!=null:
		Vault.give(goods,hero,true)
	else:
		if not p.has("bag"):p.bag={}
		var bag:Dictionary=p.bag
		var field:String={"core":"beast_materials","pill":"medicines","book":"scrolls"}.get(goods.kind,"")
		if field!="" and not bag.has(field):
			bag[field]=PackedInt32Array()
			bag[field].resize({"core":Vault.Loot.empty().size(),"pill":5,"book":Vault.C.MANUALS.size()}[goods.kind])
		var recipient:=bag.duplicate()
		recipient.cultivation=c
		recipient.silver=p.get("wallet",0)
		Vault.give(goods,recipient,false)
		if field!="":bag[field]=recipient[field]
		p.wallet=recipient.silver
	v.winner=name
	v.legacy=true
	stats.loot+=1
	c.companion.grow(5)
	c.second_companion.grow(5)
	var label:=Vault.label(goods)
	if history.size()>=24:history.pop_front()
	history.append([today,name,i,label])
	return name+" получает сокровище · "+label

# An expedition out and back consumes the daily action, up to 3 km on foot.
func explore(p:Dictionary,point:Vector2,day:int) -> bool:
	var c=p.cultivation
	if c.active_manual<0 or c.injured or c.breaking_through() or c.hp<=0:return false
	if c.can_bond() and seek(p,point,day):return true
	if c.qi<ENTRY or posmod(hash([day,p.uid,"vault"]),100)>=9:return false
	var i:=entrance(point,2400.0 if p.get("horse",false) else 1500.0)
	if i<0:return false
	if encounter(p,point,vaults[i].point):return true
	var draw:=posmod(hash([p.uid,i,day]),100)
	var choice:=rune(i) if draw<mini(93,36+Sense.power(c)*3) else (rune(i)+1)%3
	attempt(i,c,p.name,p,null,choice)
	return true

func route(a:Vector2,b:Vector2) -> int:
	var best:=HUNT_RADIUS*HUNT_RADIUS
	var site:=-1
	for i in grounds.size():
		var g:=grounds[i]
		if not g.ruler or free[g.ruler].rest_day>today:continue
		var near:=a if a==b else Geometry2D.get_closest_point_to_segment(g.point,a,b)
		var d:float=g.point.distance_squared_to(near)
		if d<=best:
			best=d
			site=i
	return site

func encounter(p:Dictionary,a:Vector2,b:Vector2,trade:=false,escort:Dictionary={},mounted:=false) -> bool:
	var i:=route(a,b)
	if i<0:return false
	var g:=grounds[i]
	if g.watch>=today:return false
	var roll:=posmod(hash([p.uid,g.ruler,today]),100)
	var danger:int=(32 if g.lord else 12)+5*g.pack.size()-(7 if mounted else 0)
	if roll>=danger:return false
	g.watch=today
	stats.attacks+=1
	if trade:stats.caravans+=1
	var owner:Dictionary=free[g.ruler]
	var c=p.cultivation
	var offense:float=c.attack()+c.companion.power(c)+c.second_companion.power(c)
	if not escort.is_empty():offense+=escort.cultivation.attack()+escort.cultivation.absorption()
	var defence:float=offense+c.absorption()*2+posmod(hash([p.uid,today,region]),350)
	var threat:float=150+4*ranges.power(owner.beast)+150*g.pack.size()
	if defence>=threat:
		stats.repelled+=1
		owner.wounds+=offense
		if Fight.health(owner)<=0:
			remove(g.ruler)
			stats.fallen+=1
		else:owner.rest_day=today+2
		return false
	stats.wounded+=1
	if g.lord and not g.has("bounty"):
		g.bounty=today
		stats.orders+=1
	c.injury.suffer(Injury.Severity.HEAVY if threat>defence*2.0 else Injury.Severity.LIGHT)
	c.hp=maxf(1,c.hp-(threat-defence)*0.25)
	c.qi=maxf(0,c.qi-40.0)
	return true

const REWARD:=36

func reward(shop,p:Dictionary,g:Dictionary) -> bool:
	if not g.has("bounty") or not shop.pay(p,REWARD):return false
	g.erase("bounty")
	shop.record(today,p,"Охота на повелителя",REWARD)
	stats.hunted+=1
	return true

# The notice is tied to the actual ruler. A dead, displaced or tamed
# leader cannot earn a second payout. One hunter spends one daily action.
func hunt(shop,p:Dictionary,point:Vector2) -> bool:
	if stats.orders==0 or shop.state.silver<REWARD or posmod(hash([p.uid,today,"hunt"]),8)!=0:return false
	var c=p.cultivation
	if c.injured or c.hp<=0 or c.breaking_through() or c.active_manual<0:return false
	var strength:float=c.attack()+c.companion.power(c)+c.second_companion.power(c)
	for g in grounds:
		if not g.has("bounty") or g.bounty>=today or not g.lord:continue
		if point.distance_to(g.point)>(2400 if p.get("horse",false) else 1500):continue
		var owner:Dictionary=free[g.ruler]
		var enemy:int=800+150*g.pack.size()
		if strength+2*c.absorption()<enemy*0.75:continue
		stats.battles+=1
		owner.wounds+=strength
		if Fight.health(owner)<=0:
			reward(shop,p,g)
			remove(g.ruler)
			stats.fallen+=1
		elif strength+2*c.absorption()<enemy*1.25:
			c.injury.suffer(Injury.Severity.LIGHT)
		else:owner.rest_day=today+2
		return true
	return false

# The visible pack uses the same skill and wound calculations as Crane.
# Strategic decisions remain daily, individual strikes use the combat clock.
var next_watch:=0.0

func markers(at:Vector2,radius:float) -> Array:
	var result:=[]
	for i in grounds.size():
		var g:=grounds[i]
		if not g.lord or at.distance_to(g.point)>radius+Fight.LEASH:continue
		for uid in [g.ruler]+g.pack:
			var a:Dictionary=free[uid]
			if at.distance_to(a.point)<=radius:
				var entry:=ranges.war.marker(a,i)
				entry.region=region
				result.append(entry)
	return result

func target_point(target:Dictionary) -> Vector2:
	if not free.has(target.id):return Vector2.INF
	var a:Dictionary=free[target.id]
	var g:=grounds[a.site]
	if g.lord and target.site==a.site and (g.ruler==target.id or target.id in g.pack):
		return a.point
	return Vector2.INF

func watch_hero(sim) -> void:
	if next_watch>sim.elapsed or sim.hero.hp<=0 or sim.current_cave()>=0 or sim.duel_opponent!=null:return
	next_watch=sim.elapsed+0.4
	var point:Vector2=sim.hero_point
	for i in grounds.size():
		var g:=grounds[i]
		if not g.lord or g.point.distance_to(point)>Fight.CORE:continue
		if free[g.ruler].rest_day>today:continue
		next_watch=sim.elapsed+Fight.ROUND
		var active:=g.duplicate()
		active.fight={"target":Fight.HERO,"rival":0,"turn":int(sim.elapsed/Fight.ROUND)}
		for uid in [g.ruler]+g.pack:
			var a:Dictionary=free[uid]
			if a.rest_day>today:continue
			var damage:=ranges.war.swing(sim.society,ranges,i,active,a,point,sim.elapsed)
			if damage>0:
				sim.receive_region_hit(damage,a.point,true,false,a.beast.title(0))
				if sim.hero.hp<=0 or point!=sim.hero_point:return
		return

func counter(sim,target:Dictionary,damage:float) -> String:
	var point:=target_point(target)
	if not point.is_finite() or not sim.society.loot_reachable(sim.hero_point,point):return ""
	var a:Dictionary=free[target.id]
	var b:Companion=a.beast
	var dealt:=ranges.war.wound(sim.society,a,damage,sim.elapsed)
	if Fight.health(a)>0:return "%s · −%d"%[b.title(0),roundi(dealt)]
	var hunter:={"name":"Странник","wallet":0}
	if reward(sim.migration.market(sim,region),hunter,grounds[a.site] if grounds[a.site].ruler==b.uid else {}):
		sim.silver+=hunter.wallet
		sim.record_world_event("За голову повелителя получено %d серебра"%REWARD)
	remove(b.uid)
	stats.fallen+=1
	var rank:=1+10*b.stage()
	var body:Dictionary=sim.society.add_remains(point,b.title(0),0,Vault.C.empty_scrolls(),PackedInt32Array([0,0]),PackedInt32Array([0,0,0,0,0]),PackedInt32Array([0,0,0,0]))
	body.species=Companion.KINDS[b.species]
	body.rank=rank
	body.beast_materials=Vault.Loot.drops(body.species,rank)
	return sim.record_outdoor_victory(b.title(0),rank,10.0)

func census() -> Dictionary:
	var result:=stats.duplicate()
	result.merge({"free":free.size(),"cubs":nursery.size(),"dens":grounds.size(),"lords":0,"packs":0,"mature":0,"adult":0,"rulers":0})
	for g in grounds:
		result.lords+=int(g.lord)
		result.packs+=int(not g.pack.is_empty())
		result.rulers+=int(g.ruler!=0)
	for a in free.values():
		result.mature+=int(a.beast.stage()==2)
		result.adult+=int(a.beast.stage()==1)
	return result

func claimed(day:int) -> PackedInt32Array:
	var result:=PackedInt32Array()
	for i in sites.size():
		var age:int=day-(sites[i].cub_day-INTERVAL)
		if age>=0 and age<NEST_DAYS and sites[i].litter>0:result.append(i)
	return result

func save_state() -> Dictionary:
	var records:={}
	for uid in free:
		records[uid]=free[uid].duplicate()
		records[uid].beast=free[uid].beast.save_state()
	return {"day":today,"taken":claimed(today),"records":records,"grounds":grounds.duplicate(true),
		"vaults":vaults.duplicate(true),"stats":stats.duplicate(),"history":history.duplicate(true)}

func restore(taken:Variant) -> bool:
	if not taken is PackedInt32Array:return false
	for i in taken:
		if not nursery.has(i):return false
		leave(i,nursery[i])
	return true

func restore_world(data:Variant) -> bool:
	if not data is Dictionary or data.get("day")!=today or not restore(data.get("taken")):return false
	if not data.get("records") is Dictionary or not data.get("stats") is Dictionary:return false
	if not data.get("history") is Array or data.history.size()>24:return false
	for row in data.history:
		if not row is Array or row.size()!=4 or not row[0] is int or row[0]>today or not row[1] is String or not row[2] is int or row[2]<0 or row[2]>=vaults.size() or not row[3] is String:return false
	for key in stats:
		if key in ["orders","hunted","battles"] and not data.stats.has(key):continue
		if not data.stats.get(key) is int or data.stats[key]<0:return false
	if not data.get("grounds") is Array or data.grounds.size()!=grounds.size():return false
	if not data.get("vaults") is Array or data.vaults.size()!=vaults.size():return false
	var seen:={}
	for b in nursery.values():seen[b.uid]=true
	for i in grounds.size():
		var g:Variant=data.grounds[i]
		if not g is Dictionary or g.get("point")!=grounds[i].point or not g.get("members") is Array or not g.get("lord") is bool or not g.get("pack") is Array:return false
		for k in ["ruler","since","hares","truce","watch"]:
			if not g.get(k) is int:return false
		if g.has("bounty") and (not g.lord or not g.bounty is int or g.bounty<0 or g.bounty>today):return false
		if g.since>today or g.watch>today or g.hares<0 or g.hares>Ranges.MAX_HARES or g.pack.size()>Fight.PACK_SIZE:return false
		if g.ruler and not g.members.has(g.ruler) or g.lord and not g.ruler or not g.lord and not g.pack.is_empty():return false
		for uid in g.members:
			if not uid is int or uid<=0 or seen.has(uid):return false
			seen[uid]=true
			var a:Variant=data.records.get(uid)
			var b:=Companion.new()
			if not a is Dictionary or a.get("site")!=i or not b.restore(a.get("beast")) or b.uid!=uid or b.species<0 or b.born>today:return false
			if not a.get("point") is Vector2 or not a.point.is_finite() or a.get("guard")!=false or not a.get("wounds") is float or not is_finite(a.wounds) or a.wounds<0:return false
			if not a.get("since") is int or a.since>today or not a.get("rest_day") is int:return false
			for field in ["strike","moved","ward","ward_until","cooldown","skill_at"]:
				if a.has(field) and (not a[field] is float or not is_finite(a[field])):return false
			for field in ["aim","facing","previous"]:
				if a.has(field) and (not a[field] is Vector2 or not a[field].is_finite()):return false
			if a.has("moved") and not a.has("previous"):return false
			free[uid]=a.duplicate()
			free[uid].beast=b
		var enlisted:={}
		for uid in g.pack:
			if not g.members.has(uid) or uid==g.ruler or enlisted.has(uid):return false
			enlisted[uid]=true
	if free.size()!=data.records.size():return false
	for i in vaults.size():
		var v:Variant=data.vaults[i]
		if not v is Dictionary or v.get("point")!=vaults[i].point or not v.get("winner") is String or not v.get("legacy") is bool:return false
		if not v.get("opened") is int or v.opened>today or v.opened< -1:return false
		if not v.winner.is_empty() and (not v.legacy or v.opened<0):return false
		if v.opened>=0 and posmod(v.opened-region-i*4,PERIOD)!=0:return false
	grounds.assign(data.grounds.duplicate(true))
	vaults.assign(data.vaults.duplicate(true))
	history=data.history.duplicate(true)
	stats.merge(data.stats,true)
	return true
