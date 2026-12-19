extends RefCounted

# Records survive destruction, but never contain a second copy of the body.
const C=preload("res://cultivation_state.gd")
# Updated by the daily scheduler, never copied into the save.
var hero_at:=Vector2.INF
var hero_uid:=""
var lives:={}
var events:=[]

static func remember(v:Dictionary) -> void:
	if not v.has("memory"):
		v.memory={"name":v.body.name,"manual":v.body.get("manual",-1),"place":v.body.point,
			"killer":v.body.get("killer",""),"face":v.body.get("face",""),"fragments":0}

func release(v:Dictionary,day:int) -> void:
	remember(v)
	var key:String=v.body.key
	if lives.has(key):return
	v.memory.fragments=maxi(v.memory.fragments,1)
	v.shelter=Vector2.INF
	v.intent="укрытие"
	v.energy=0.0
	v.insight=0
	v.cool=0
	lives[key]={"name":v.body.name,"killer":v.memory.killer,"face":v.memory.face,"start":day,"initial":v.level,
		"level":v.level,"days":0,"fights":0,"pursuit":false,"revenge":-1,"end":-1,"orphaned":false}
	events.append([day,key,"свобода",v.level])

func destroy(y,v:Dictionary,day:int) -> void:
	if lives.has(v.body.key):
		lives[v.body.key].end=day
		events.append([day,v.body.key,"гибель",v.level])
	y.rogues.erase(v)
	y.community.leave(y,v.body.key,day)
	y.council.on_loss(y,v.body.key,day)

func verdict(v:Dictionary,uid:String,day:int) -> bool:
	if uid=="" or uid!=v.body.get("killer","") or not lives.has(v.body.key):return false
	var record:Dictionary=lives[v.body.key]
	if record.revenge>=0 or record.end>=0 or record.killer!=uid or not record.pursuit:return false
	record.revenge=day
	v.intent="покой"
	events.append([day,v.body.key,"месть",uid])
	return true

static func capacity(level:int) -> float:
	var stage:=C.realm_of(level)
	return C.QI_BASE[stage]+C.QI_PER_LEVEL[stage]*(C.level_of(level)-1)

static func strength(v:Dictionary) -> float:
	var stage:=C.realm_of(v.level)
	return (C.MANUALS[v.book].attack*v.mastery if v.has("book") else 0)+(500 if v.get("human",false) else 0)+C.ATTACK_BASE[stage]+C.ATTACK_PER_LEVEL[stage]*(C.level_of(v.level)-1)

static func absorb(v:Dictionary,harm:float) -> void:
	if v.has("book"):harm=maxf(1,harm-C.MANUALS[v.book].absorption*v.mastery)
	var result:=C.split_damage(v.get("energy",0.0),v.hp,harm)
	v.energy=v.get("energy",0.0)-result.x
	v.hp-=result.y

static func refuge(a,y,v:Dictionary) -> Vector2:
	# Leave the defensive circle. Prefer nearby caves over the exposed road.
	if not a.land.contains(v.point):return v.point
	var best:Vector2=v.point
	var distance:=INF
	for place in a.land.places:
		if place.kind!="cave" or place.point.distance_to(y.point)<50:continue
		var d:float=v.point.distance_to(place.point)
		if d<distance:
			best=place.point
			distance=d
	if best.distance_to(y.point)<50:best=y.point+Vector2.RIGHT*80
	return best

func practice(v:Dictionary,day:int) -> void:
	var r:Dictionary=lives[v.body.key]
	if r.days==0:events.append([day,v.body.key,"практика",v.level])
	r.days+=1
	v.energy=minf(capacity(v.level),v.energy+capacity(v.level)*0.25)
	v.hp=minf(500+150*v.level,v.hp+200)
	v.memory.fragments=mini(3,1+int(r.days/4.0))
	# A free soul can go beyond the former control ceiling through slow practice.
	if v.level>=40:return
	v.insight+=2 if v.level<v.body.rank else 1
	# A remembered lesson helps the first few levels, without granting a new book.
	if r.get("links",{}).has("наставник") and r.days%10==0:v.insight+=1
	var cost:=4+2*C.realm_of(v.level)+(4 if v.level%10==0 else 0)
	if v.insight>=cost:
		v.insight-=cost
		v.level+=1
		v.max=maxi(v.max,v.level)
		v.hp+=150.0
		r.level=v.level
		events.append([day,v.body.key,"рост",v.level])

func pursue(v:Dictionary,day:int) -> void:
	var r:Dictionary=lives[v.body.key]
	if not r.pursuit:
		r.pursuit=true
		events.append([day,v.body.key,"погоня",r.killer])
	v.intent="месть"

func duel(a,y,v:Dictionary,p,sim=null,area=null) -> void:
	var r:Dictionary=lives[v.body.key]
	var local:bool=p is Dictionary
	if local and area==null:area=a
	var uid:String=p.get("soul_uid",p.uid) if local else p.uid
	if uid!=r.killer or r.killer=="" or p.life.death_day>=0:return
	var c=p.cultivation
	r.fights+=1
	# During a staggered region update the target may still be on yesterday's clock.
	var combat_day:int=area.day if local else sim.society.last_day
	events.append([combat_day,v.body.key,"бой",uid,v.level,c.rank])
	var guarded:bool=v.point.distance_to(y.point)<22
	var armor:float=C.ABSORPTION_BASE[C.realm_of(v.level)]+25*v.level
	for turn in 12:
		if local:
			c.take_qi_damage(maxf(10,strength(v)-c.absorption()))
			if c.hp<=0:area.kill(p,"месть марионетки",v.point,"puppet/"+v.body.key,v.body.name)
		else:
			sim.society.damage_person(p,strength(v),false,false,"месть марионетки",v.point)
		if p.life.death_day>=0:
			y.stats.rogue_kills+=1
			verdict(v,uid,p.life.death_day)
			return
		var support:=0.0
		if local and area==a and y.students.has(p.id):
			var servant:Dictionary=y.students[p.id].puppet
			if servant.get("awake",false) and servant.danger<2:support=y.ThreadArt.attack(servant)
		absorb(v,maxf(10,c.attack()+support-armor)+(300 if guarded else 0))
		if v.hp<=0:
			destroy(y,v,a.day)
			return
		if v.energy<capacity(v.level)*0.15 and c.qi>0:break
	v.cool=a.day+8
	v.intent="отступление"

func march(sim,v:Dictionary,to:Vector2,day:int) -> bool:
	if not to.is_finite():return false
	if sim==null or sim.region_at(v.point)==sim.region_at(to):
		v.point=v.point.move_toward(to,1800)
		return true
	var road=sim.crossing
	if road==null or not road.active():return false
	var gates:={1:road.palace,17:road.RUIN,road.Sands.ID:road.Sands.GATE,road.Lake.ID:road.Lake.GATE}
	var source:int=sim.region_at(v.point)
	var dest:int=sim.region_at(to)
	if not gates.has(source) or not gates.has(dest):return false
	var gate:Vector2=gates[source]
	v.point=v.point.move_toward(gate,1800)
	if v.point==gate:
		var exit:Vector2=road.destination(gate,day)
		if source in [1,17] and dest not in [1,17]:exit=gates[dest]
		exit+=Vector2.DOWN*2.5
		if not exit.is_finite() or not sim.is_regional_land(exit):return false
		v.point=exit
		events.append([day,v.body.key,"переход",source,sim.region_at(exit),v.intent])
	return true

func uncover(v:Dictionary,r:Dictionary,day:int) -> void:
	if v.memory.fragments==3 and not r.has("links"):
		r.links=v.body.get("links",{}).duplicate(true)
		v.memory.links=r.links
		for role in r.links:events.append([day,v.body.key,"память",role,r.links[role].uid])
	if v.level>=31 and not r.has("human"):
		r.human=day
		v.human=true
		events.append([day,v.body.key,"облик",v.level])

func tick(a,y,sim=null) -> void:
	if y.rogues.is_empty():return
	var index:={}
	var wanted:={}
	for v in y.rogues:
		var uid:String=v.body.get("killer","")
		if uid!="":wanted[uid]=true
	if not wanted.is_empty():
		for area in ([a] if sim==null else sim.provinces.values()):
			for p in area.people:
				var uid:String=p.get("soul_uid",p.uid)
				if area.emigrants.has(p.id):continue
				if wanted.has(uid):index[uid]=[area,p]
				if p.uid!=uid and wanted.has(p.uid):index[p.uid]=[area,p]
		if sim!=null:
			for p in sim.society.all_people:
				if wanted.has(p.uid) and not p.away:index[p.uid]=[null,p]
	for v in y.rogues.duplicate():
		var key:String=v.body.key
		if not lives.has(key):release(v,a.day)
		var r:Dictionary=lives[key]
		if a.day<=r.start:continue
		uncover(v,r,a.day)
		if not v.shelter.is_finite():v.shelter=refuge(a,y,v)
		if y.council.sortie.get("party",[]).has(key):
			v.intent="освобождение"
			continue
		var pair:Array=index.get(r.killer,[])
		var ready:bool=r.revenge<0 and not r.orphaned and v.memory.fragments==3 and a.day>=v.cool and v.energy>=capacity(v.level)*0.8
		if ready and hero_uid!="" and r.killer==hero_uid and hero_at.is_finite():
			pursue(v,a.day)
			if march(sim,v,hero_at,a.day):continue
		if not pair.is_empty() and r.revenge<0 and not r.orphaned:
			var area=pair[0]
			var target=pair[1]
			if target.life.death_day>=0 or (area!=null and target.get("soul_uid",target.uid)!=r.killer):
				r.orphaned=true
				events.append([a.day,key,"цель погибла",r.killer])
			elif ready and target.cultivation!=null and (v.level>=target.cultivation.rank or target.cultivation.injured or r.days>=60):
				var to:Vector2=target.point if area==null else area.position(target,area.day)
				if to.is_finite():
					pursue(v,a.day)
					if march(sim,v,to,a.day):
						if v.point.distance_to(to)<4:duel(a,y,v,target,sim,area)
						continue
		if y.council.meet(a,y,v,r,sim):continue
		v.intent="укрытие"
		march(sim,v,v.shelter,a.day)
		if v.point.distance_to(v.shelter)<4:
			v.intent="культивация"
			practice(v,a.day)
			uncover(v,r,a.day)

func report() -> Dictionary:
	var out:={"freed":lives.size(),"practising":0,"grown":0,"gains":0,"peak":0,"remembered":0,"seeking":0,"duels":0,"avenged":0,"destroyed":0,"target_dead":0}
	out.human=0
	out.links=0
	out.crossings=0
	for e in events:
		if e[2]=="переход":out.crossings+=1
	for r in lives.values():
		if r.has("human"):out.human+=1
		out.links+=r.get("links",{}).size()
		if r.days>0:out.practising+=1
		if r.level>r.initial:out.grown+=1
		out.gains+=r.level-r.initial
		out.peak=maxi(out.peak,r.level)
		if r.killer!="" and r.days>=8:out.remembered+=1
		if r.pursuit:out.seeking+=1
		out.duels+=r.fights
		if r.revenge>=0:out.avenged+=1
		if r.end>=0:out.destroyed+=1
		if r.orphaned:out.target_dead+=1
	return out

func restore(data:Variant,rogues:Array,day:int) -> bool:
	if not data is Dictionary or not data.get("lives") is Dictionary or not data.get("events") is Array:return false
	var active:={}
	for key in data.lives:
		var r=data.lives[key]
		if not r is Dictionary or not r.get("killer") is String or not r.get("start") is int or r.start>day or not r.get("end") is int or r.end>day:return false
		if not r.get("days") is int or r.days<0 or not r.get("level") is int or not r.get("initial") is int or r.level<r.initial:return false
		if not r.get("revenge") is int or r.revenge>day or (r.revenge>=0 and (r.killer=="" or not r.get("pursuit",false))):return false
		if r.end<0:active[key]=r
	for v in rogues:
		var record:Dictionary=active.get(v.body.key,{})
		if record.is_empty() or record.level!=v.level or record.killer!=v.body.get("killer",""):return false
		if not v.get("memory") is Dictionary or v.memory.get("killer")!=record.killer or not v.get("shelter") is Vector2 or not v.get("energy") is float or v.energy<0:return false
		if v.get("human",false)!=record.has("human") or (record.has("human") and (record.level<31 or record.human>day)):return false
		active.erase(v.body.key)
	if not active.is_empty():return false
	lives=data.lives.duplicate(true)
	events=data.events.duplicate(true)
	return true