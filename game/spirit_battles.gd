extends RefCounted

# A territory holds one encounter. Participants are addressed by their stable
# beast UID or resident social ID, including across saves and movement.
const Bond = preload("res://spirit_companion.gd")
const Loot = preload("res://beast_loot.gd")
const SKILLS := ["Лунный бросок","Каменный панцирь","Лисье пламя"]
const PACK_SIZE := 3
const CORE := 24.0
const LEASH := 46.0
const HERO := -1
const DUEL := -2
const ROUND := 2.0
signal action(kind:String,detail:Dictionary)

static func maximum(b:Bond) -> float:
	return 1200.0 + b.spirit*62.0 + mini(50,b.hunts)*32.0 + [0,1900,-400][b.species]

static func health(a:Dictionary) -> float:
	return maxf(0,maximum(a.beast)-a.get("wounds",0.0))

static func fighting(g:Dictionary,uid:int) -> bool:
	if g.fight.is_empty():
		return false
	return g.ruler==uid or g.fight.rival==uid or (g.fight.target!=DUEL and uid in g.pack)

func log_action(kind:String,i:int,g:Dictionary,uid:int,other:=0,amount:=0.0,skill:=-1) -> void:
	if not action.has_connections():
		return
	action.emit(kind,{"site":i,"uid":uid,"other":other,"ruler":g.ruler,"pack":g.pack.duplicate(),
		"target":g.fight.get("target",DUEL),"rival":g.fight.get("rival",0),"amount":amount,"skill":skill})

func muster(free:Dictionary,g:Dictionary,i:int,day:int) -> void:
	var members := []
	if g.lord:
		for uid in free:
			var a:Dictionary = free[uid]
			if uid==g.ruler or a.guard or a.get("rest_day",0)>day or a.beast.hunts<1:
				continue
			if a.point.distance_to(g.point)<LEASH and health(a)>maximum(a.beast)*0.4:
				members.append(uid)
		members.sort_custom(func(a,b): return free[a].beast.spirit > free[b].beast.spirit)
		if members.size()>PACK_SIZE:
			members.resize(PACK_SIZE)
	if members!=g.pack:
		g.pack=members
		log_action("muster",i,g,g.ruler)

func begin(s,i:int,g:Dictionary,target:int,rival:=0) -> void:
	g.fight={"target":target,"rival":rival,"start":s.now,"next":s.now+1.0,"turn":0}
	if target==DUEL:
		g.pack.erase(rival)
		log_action("challenge",i,g,g.ruler,rival)
		s.event_recorded.emit("%s · поединок за охотничьи угодья."%s.town.RIDGE_NAMES[s.expeditions.RIDGES[i]])
	else:
		log_action("attack",i,g,g.ruler)

func finish(s,i:int,g:Dictionary,reason:String) -> void:
	if g.fight.is_empty():
		return
	log_action(reason,i,g,g.ruler)
	g.fight={}
	g.watch=s.now+45.0

func seek(s,i:int,g:Dictionary,free:Dictionary,speaker) -> void:
	var at:Vector2=free[g.ruler].point
	var target:int=DUEL
	var distance:=CORE*CORE
	var pos:Vector2=s.hero_body
	if pos.is_finite() and pos.distance_squared_to(g.point)<distance and place(s,HERO,speaker).is_finite() and s.loot_reachable(at,pos):
		target=HERO
		distance=pos.distance_squared_to(g.point)
	for p in s.nearby_bodies(g.point,Vector2.ONE*LEASH):
		if p==speaker or not eligible(s,p):
			continue
		s.expeditions.patrols.sense(s,i,g,p)
		var d:float=p.point.distance_squared_to(g.point)
		if d<distance and s.loot_reachable(at,p.point):
			distance=d
			target=p.social_id
	if target!=DUEL:
		begin(s,i,g,target)
		if target==HERO:
			s.event_recorded.emit("%s защищает угодья. Отойди от водопада!"%free[g.ruler].beast.title(0))

func eligible(s,p) -> bool:
	return p.alive and p.cultivation!=null and p.cultivation.active_manual>=0 and p.cultivation.hp>0 and p.room<0 and not p.on_trip and p.task not in s.Mountains.INDOOR_TASKS

func place(s,id:int,speaker) -> Vector2:
	if id==HERO:
		var hero:Dictionary=s.hero_status.call()
		return hero.point if hero.alive and hero.cultivates else Vector2.INF
	var p=s.all_people[id]
	return p.point if p!=speaker and eligible(s,p) else Vector2.INF

func update(s,ranges,free:Dictionary,speaker,sim) -> void:
	for i in ranges.grounds.size():
		var g:Dictionary=ranges.grounds[i]
		if not g.ruler:
			continue
		if g.fight.is_empty():
			if g.lord and s.now>=g.watch:
				g.watch=s.now+2.0
				seek(s,i,g,free,speaker)
			continue
		var f:Dictionary=g.fight
		if s.now-f.start>80.0:
			if f.target==DUEL:
				g.truce=s.last_day+2
			finish(s,i,g,"stalemate" if f.target==DUEL else "escape")
			continue
		while not g.fight.is_empty() and f.next<=s.now:
			var now:float=f.next
			f.next+=ROUND
			f.turn+=1
			if f.target==DUEL:
				duel_round(s,ranges,free,i,g,now)
			else:
				raid_round(s,ranges,free,i,g,now,speaker,sim)

# Only the winner of a physical duel can take occupied land. The pack
# does not intervene in succession. A surviving loser can recover and retry.
func duel_round(s,ranges,free:Dictionary,i:int,g:Dictionary,now:float) -> void:
	var rival:int=g.fight.rival
	var leader:int=g.ruler
	var order:=[leader,rival] if g.fight.turn%2==0 else [rival,leader]
	for uid in order:
		var opponent:int=rival if uid==leader else leader
		var target:Dictionary=free[opponent]
		var damage:=swing(s,ranges,i,g,free[uid],target.point,now)
		if damage<=0:
			continue
		var dealt:=wound(s,target,damage,now)
		log_action("duel_hit",i,g,uid,opponent,dealt)
		var hp:=health(target)
		if hp>maximum(target.beast)*0.14:
			continue
		var fallen_lord:bool=g.lord and opponent==leader
		target.rest_day=s.last_day+5
		g.truce=s.last_day+(7 if uid==rival else 4)
		finish(s,i,g,"defend" if uid==leader else "overthrow")
		if uid==rival:
			ranges.take(s,i,free[uid].beast,s.last_day)
		if hp<=0:
			fall(s,ranges,i,g,free,opponent,DUEL,uid,fallen_lord)
		else:
			var away:Vector2=free[uid].point.direction_to(target.point)
			ranges.move(s,target,target.point+away*6.0,6.0)
		return

func swing(s,ranges,i:int,g:Dictionary,a:Dictionary,point:Vector2,now:float) -> float:
	var b:Bond=a.beast
	var distance:float=a.point.distance_to(point)
	var cast:bool=b.stage()==2 and (b.uid==g.ruler or b.uid==g.fight.rival) and now>=a.get("cooldown",0.0)
	var reach:float=[9.0,3.8,12.0][b.species] if cast else 2.4
	if distance>reach:
		var stride:float=[7.5,5.5,7.0][b.species]
		if not ranges.move(s,a,point,minf(stride,distance-1.6)):
			ranges.move(s,a,a.point+a.point.direction_to(point).rotated(1.05)*2.5,2.5)
		return 0.0
	if not s.loot_reachable(a.point,point):
		return 0.0
	var damage:=70.0+b.spirit*4.6+mini(45,b.hunts)*4.0
	damage+=float(posmod(hash(Vector3i(b.uid,int(now),g.fight.turn)),161)-80)
	if cast:
		a.cooldown=now+8.0
		a.skill_at=s.now
		a.aim=point
		match b.species:
			0:
				if distance>1.5:
					ranges.move(s,a,point,distance-1.5)
				damage+=570
			1:
				a.ward=900.0
				a.ward_until=now+5.0
				damage+=200
			2:
				damage+=420
		log_action("skill",i,g,b.uid,0,damage,b.species)
	a.strike=s.now
	a.facing=a.point.direction_to(point)
	s.combat_visual.emit(a.point,point,&"pulse" if cast else &"slash",0.0)
	return maxf(1,damage)

func wound(s,a:Dictionary,amount:float,now:float) -> float:
	var hp:=health(a)
	var damage:=maxf(1,amount-[60,145,35][a.beast.species]*a.beast.stage())
	var shield:float=minf(damage,a.get("ward",0.0)) if a.get("ward_until",0.0)>now else 0.0
	a.ward=a.get("ward",0.0)-shield
	var dealt:=minf(hp,damage-shield)
	a.wounds=a.get("wounds",0.0)+dealt
	if shield>0:
		s.combat_visual.emit(Vector2.INF,a.point,&"qi_impact",shield)
	if dealt>0:
		s.combat_visual.emit(Vector2.INF,a.point,&"impact",dealt)
	return dealt

func raid_round(s,ranges,free:Dictionary,i:int,g:Dictionary,now:float,speaker,sim) -> void:
	var id:int=g.fight.target
	var point:=place(s,id,speaker)
	if not point.is_finite() or point.distance_to(g.point)>LEASH or (id==HERO and sim==null):
		finish(s,i,g,"escape")
		return
	var human=null if id==HERO else s.all_people[id]
	if human!=null:
		s.expeditions.patrols.sense(s,i,g,human)
	var c=sim.hero if id==HERO else human.cultivation
	var closest:=INF
	var enemy:=0
	var attackers:Array=[g.ruler]+g.pack
	for uid in attackers:
		var a:Dictionary=free[uid]
		var damage:=swing(s,ranges,i,g,a,point,now)
		var d:float=a.point.distance_to(point)
		if d<closest:
			closest=d
			enemy=uid
		if damage<=0:
			continue
		var before:float=c.hp+c.qi
		if id==HERO:
			sim.receive_region_hit(damage,a.point,true,false,a.beast.title(0))
		else:
			s.damage_person(human,damage,true,false,a.beast.title(0),a.point)
		log_action("maul",i,g,uid,id,maxf(0,before-c.hp-c.qi))
		if c.hp<=0 or (id!=HERO and not human.alive):
			log_action("slain",i,g,uid,id)
			finish(s,i,g,"victory")
			return
		# A defensive teleport can change the point during the round.
		var new_point:=place(s,id,speaker)
		if not new_point.is_equal_approx(point):
			return
	if human!=null and enemy and not c.breaking_through() and closest<=s.npc_attack_reach(human,2.4) and s.loot_reachable(point,free[enemy].point):
		var target:=marker(free[enemy],i)
		s.attack_target(human,target,human.strength(),10.0,counter.bind(s,i,enemy,id),true)
	if human!=null and not g.fight.is_empty():
		s.expeditions.patrols.support(s,i,g,free,id,self,speaker)

func marker(a:Dictionary,i:int) -> Dictionary:
	return {"type":"spirit","point":a.point,"id":a.beast.uid,"site":i,"label":a.beast.title(0)}

func markers(lives,point:Vector2,radius:float) -> Array:
	var result:=[]
	var ranges=lives.ranges
	for i in ranges.grounds.size():
		var g:Dictionary=ranges.grounds[i]
		if not g.lord or point.distance_to(g.point)>radius+LEASH+6 or (not g.fight.is_empty() and g.fight.target==DUEL):
			continue
		for uid in [g.ruler]+g.pack:
			var a:Dictionary=lives.free[uid]
			if point.distance_to(a.point)<=radius:
				result.append(marker(a,i))
	return result

func target_point(lives,target:Dictionary) -> Vector2:
	var g:Dictionary=lives.ranges.grounds[target.site]
	if g.lord and (g.ruler==target.id or target.id in g.pack) and (g.fight.is_empty() or g.fight.target!=DUEL):
		return lives.free[target.id].point
	return Vector2.INF

func counter(damage:float,source:Vector2,s,i:int,uid:int,id:int) -> float:
	var lives=s.expeditions.lives
	var r=lives.ranges
	var g:Dictionary=r.grounds[i]
	if not g.lord or (g.ruler!=uid and uid not in g.pack) or (not g.fight.is_empty() and g.fight.target==DUEL):
		return 0
	var a:Dictionary=lives.free[uid]
	if not s.loot_reachable(source,a.point):
		return 0
	if g.fight.is_empty():
		begin(s,i,g,id)
	var dealt:=wound(s,a,damage,s.now)
	log_action("counter",i,g,uid,id,dealt)
	if health(a)<=0:
		fall(s,r,i,g,lives.free,uid,id,0)
		if id>=0 and s.all_people[id].alive and s.all_people[id].cultivation!=null:
			s.all_people[id].cultivation.gain_knowledge(10.0)
	return dealt

func fall(s,ranges,i:int,g:Dictionary,free:Dictionary,uid:int,killer:int,other:int,fallen_lord:=false) -> void:
	var a:Dictionary=free[uid]
	var b:Bond=a.beast
	var rank:=1+b.stage()*10
	var body:Dictionary=s.add_remains(a.point,b.title(0),0,s.Cultivation.empty_scrolls(),PackedInt32Array([0,0]),PackedInt32Array([0,0,0,0,0]),PackedInt32Array([0,0,0,0]))
	body.species=Bond.KINDS[b.species]
	body.rank=rank
	body.beast_materials=Loot.drops(body.species,rank)
	action.emit("beast_dead",{"site":i,"uid":uid,"target":killer,"other":other,"ruler":g.ruler,
		"species":b.species,"stage":b.stage(),"hunts":b.hunts,"pack":g.pack.duplicate()})
	if fallen_lord or (uid==g.ruler and g.lord):
		s.expeditions.patrols.fallen(s,i,b,killer,body)
	if uid==g.ruler:
		finish(s,i,g,"repulsed")
	ranges.surrender(b)
	free.erase(uid)
	s.event_recorded.emit("%s · погибает %s."%[s.town.RIDGE_NAMES[s.expeditions.RIDGES[i]],b.title(0)])

func valid(g:Dictionary,free:Dictionary,total_people:int) -> bool:
	if not g.pack is Array or g.pack.size()>PACK_SIZE or (not g.lord and not g.pack.is_empty()):
		return false
	var seen:={}
	for uid in g.pack:
		if not uid is int or not free.has(uid) or uid==g.ruler or free[uid].guard or seen.has(uid):
			return false
		seen[uid]=true
	if not g.watch is float or not is_finite(g.watch) or not g.truce is int or not g.fight is Dictionary:
		return false
	var f:Dictionary=g.fight
	if f.is_empty():
		return true
	if not g.ruler or not f.get("target") is int or f.target<DUEL or f.target>=total_people or not f.get("rival") is int or not f.get("turn") is int or f.turn<0:
		return false
	for k in ["start","next"]:
		if not f.get(k) is float or not is_finite(f[k]) or f[k]<0:
			return false
	if f.target==DUEL:
		return free.has(f.rival) and not free[f.rival].guard and f.rival!=g.ruler and not seen.has(f.rival)
	return g.lord and f.rival==0
