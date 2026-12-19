extends RefCounted

# Per-witness observations travel with the witness until a settlement is reached.
const Sense=preload("res://spirit_sense.gd")
const Roster=preload("res://crane_settlements.gd")
const Loot=preload("res://beast_loot.gd")
const TTL:=10
const GUARD:=&"vault_guard"
const HUNT:=&"spirit_hunt"
signal event(kind:String,row:Dictionary)
var reports:={}
var carried:={}
var teams:={}
var group_of:={}
var sent:={}
var fleeing:={}
var next_check:=0.0

func note(kind:String,i:int,id:int,side:int,uid:int,n:=0) -> void:
	event.emit(kind,{"site":i,"id":id,"side":side,"uid":uid,"size":n})

static func side_of(p) -> int:
	var side:=Roster.sect_id(p.faction)
	return side if side>=0 else p.home_city

static func threat(g:Dictionary) -> int:
	return 11+g.pack.size()

static func strength(c) -> int:
	if c==null or c.hp<=0:
		return 0
	var power:=Sense.power(c)+int(c.companion.species>=0)+int(c.gear.active_count>0)
	if c.qi<c.max_qi()*0.35:
		power=power/2
	return power

func known(side:int,i:int,day:int) -> int:
	var a:Dictionary=reports.get(side,{}).get(i,{})
	return a.power if not a.is_empty() and day-a.day<TTL else 0

func remember(p,i:int,g:Dictionary,day:int) -> void:
	var id:int=p.social_id
	if not carried.has(id):
		carried[id]={}
	var packet:Dictionary=carried[id]
	if packet.get(i,{}).get("day",-1)==day:
		return
	packet[i]={"day":day,"uid":g.ruler,"power":threat(g)}
	note("sighting",i,id,side_of(p),g.ruler,threat(g))

static func newer(a:Dictionary,old:Dictionary) -> bool:
	if old.is_empty() or a.day!=old.day:
		return old.is_empty() or a.day>old.day
	# On the same day a confirmed death beats a sighting of that animal.
	return a.uid==old.uid and a.power==0 and old.power>0

func depart(p,city:int) -> void:
	if not reports.has(city):
		return
	var id:int=p.social_id
	if not carried.has(id):
		carried[id]={}
	for i in reports[city]:
		if newer(reports[city][i],carried[id].get(i,{})):
			carried[id][i]=reports[city][i].duplicate()

func arrive(s,p,side:int) -> void:
	var id:int=p.social_id
	if not carried.has(id) or side<0:
		return
	if not reports.has(side):
		reports[side]={}
	for i in carried[id]:
		var a:Dictionary=carried[id][i]
		if s.last_day-a.day>=TTL or not newer(a,reports[side].get(i,{})):
			continue
		var fresh:bool=known(side,i,s.last_day)==0 or reports[side][i].uid!=a.uid
		reports[side][i]=a
		if fresh and a.power>0:
			note("warning",i,id,side,a.uid,a.power)
			var msg:="%s предупреждает об опасности · %s, повелитель зверей, помощников %d."%[p.person_name,s.town.RIDGE_NAMES[s.expeditions.RIDGES[i]],a.power-11]
			if Roster.city(side):
				s.news.report(msg,s.now,side,-1)
			s.event_recorded.emit(msg)
	carried.erase(id)

func group(id:int) -> Dictionary:
	return teams.get(group_of.get(id,-1),{})

func combined(s,p,near:bool) -> int:
	var t:=group(p.social_id)
	var result:=strength(p.cultivation)
	if not t.is_empty() and not t.home:
		for id in t.ids:
			var ally=s.all_people[id]
			if ally!=p and ally.alive and (not near or ally.point.distance_to(p.point)<=18):
				result+=ceili(strength(ally.cultivation)*0.65)
	return result

func sense(s,i:int,g:Dictionary,p) -> void:
	var id:int=p.social_id
	if fleeing.get(id,0.0)>s.now or p.cultivation.breaking_through():
		return
	var a:Dictionary=s.expeditions.lives.free[g.ruler]
	# The lord's aura extends beyond its body. Pawprints around the spring
	# also betray a pack even when its leader is patrolling the far side.
	if not Sense.detects(p.cultivation,p.point,a.point.move_toward(p.point,12.0)) and not Sense.detects(p.cultivation,p.point,g.point.move_toward(p.point,15.0)):
		return
	remember(p,i,g,s.last_day)
	var t:=group(id)
	if not t.is_empty() and not t.home and t.site==i and combined(s,p,false)>=threat(g):
		return
	if strength(p.cultivation)>=threat(g) and p.cultivation.hp>p.cultivation.max_hp()*0.35:
		return
	if not t.is_empty():
		t.home=true
	fleeing[id]=s.now+180.0
	note("flee",i,id,side_of(p),g.ruler)
	if p.task in [&"seek_cub",&"seek_vault",&"mountain_spring",&"mountain_door"]:
		s.expeditions.trials.erase(id)
		if s.expeditions.missions.orders.has(id):
			s.expeditions.missions.home(s,p)
		elif Roster.sect_id(p.faction)>=0:
			return_member(s,p)
		elif p.home_city>=0:
			s.return_from_mountain(p)
	var dir:Vector2=g.point.direction_to(p.point)
	if dir.is_zero_approx():
		dir=Vector2.RIGHT
	# Keep the original route for unrelated jobs. A fleeing NPC remains hittable.
	var tail:PackedVector2Array=p.path.slice(p.path_index)
	if p.task in [&"mountain_home",&"vault_home"]:
		while not tail.is_empty() and tail[0].distance_to(g.point)<40:
			tail.remove_at(0)
		if tail.is_empty() and p.home_city>=0:
			tail.append(s.town.portals[p.home_city])
	for angle in [0.0,0.65,-0.65,1.2,-1.2]:
		var exit:Vector2=g.point+dir.rotated(angle)*52.0
		if s.walkable_land.call(exit) and s.loot_reachable(p.point,exit):
			var way:=PackedVector2Array([exit])
			if not tail.is_empty() and Geometry2D.get_closest_point_to_segment(g.point,exit,tail[0]).distance_to(g.point)<38:
				var turn:=int(signf((exit-g.point).angle_to(tail[0]-g.point)))
				var bend:Vector2=g.point+(exit-g.point).rotated(turn*1.35)
				if s.walkable_land.call(bend) and s.loot_reachable(exit,bend):
					way.append(bend)
			way.append_array(tail)
			s.set_route(p,way)
			break
	p.activity="Спасается от повелителя зверей"

func available(s,p,side:int,speaker) -> bool:
	if not p.alive or p==speaker or p.cultivation==null or p.cultivation.active_manual<0 or side_of(p)!=side or group_of.has(p.social_id) or teams.has(p.social_id):
		return false
	if p.mountain_id>=0 or p.rival!=null or (p.pause>0 and not Roster.sect(side)) or p.room>=0 or p.on_trip or p.pending_fruit() or p.admission.pending() or p.den_order>=0 or p.contract_city>=0:
		return false
	if p.cultivation.injured or p.cultivation.breaking_through() or p.last_mountain_day==s.last_day or p.cultivation.qi<p.cultivation.max_qi()*0.5:
		return false
	if Roster.sect(side):
		return p.office in [&"disciple",&"crimson_pupil",&"elder",&"crimson_elder",&"mentor"] and p.task in [&"sect",&"crimson"] and not s.campaigns.duty.has(p) and (p.merits==null or (p.merits.task<=0 and p.merits.band.is_empty()))
	return Roster.city(side) and s.free_for_trade(p,side)

func candidates(s,side:int,origin:Vector2,speaker) -> Array:
	var people:=[]
	for p in s.living:
		if p.point.distance_squared_to(origin)<60*60 and available(s,p,side,speaker):
			people.append(p)
	people.sort_custom(func(a,b):return strength(a.cultivation)>strength(b.cultivation))
	return people

func create(s,leader,allies:Array,side:int,i:int,uid:int) -> void:
	var id:int=leader.social_id
	var hunt:=uid>0
	var ids:=[id]
	for p in allies:
		ids.append(p.social_id)
	var t:={"ids":ids,"side":side,"site":i,"uid":uid,"day":s.last_day,"home":false,"paid":false}
	teams[id]=t
	for member in ids:
		group_of[member]=id
		if member==id and not hunt:
			continue
		var p=s.all_people[member]
		p.mountain_id=s.expeditions.RIDGES[i]
		p.last_mountain_day=s.last_day
		p.pause=0
		p.task=HUNT if hunt else GUARD
		p.activity="Охота на повелителя" if hunt else "Сопровождает искателя сокровищ"
		s.route_to(p,s.expeditions.cub(i) if hunt else s.expeditions.door(i),-1)
	note("hunt_order" if hunt else "party",i,id,side,uid,ids.size())

func escort(s,p,i:int,speaker) -> void:
	var side:=side_of(p)
	if side<0 or group_of.has(p.social_id) or teams.has(p.social_id):
		return
	var allies:=candidates(s,side,p.point,speaker)
	if allies.is_empty():
		return
	create(s,p,allies.slice(0,2),side,i,0)

func plan(s,day:int,speaker) -> void:
	for id in fleeing.keys():
		if fleeing[id]<=s.now:
			fleeing.erase(id)
	for id in carried.keys():
		var p=s.all_people[id]
		var side:=Roster.sect_id(p.faction)
		if side>=0 and p.point.distance_to(Roster.court(side))<35:
			arrive(s,p,side)
		else:
			for i in carried[id].keys():
				if day-carried[id][i].day>=TTL:
					carried[id].erase(i)
			if carried[id].is_empty():
				carried.erase(id)
	for side in reports:
		for i in reports[side].keys():
			if day-reports[side][i].day>=TTL:
				reports[side].erase(i)
	# A lord's territorial call can be heard locally. More distant news must
	# still be delivered in person. Once a day is enough for patrol planning.
	for side in Roster.sect_ids:
		if s.economy.books[side].closed or day-sent.get(side,-5)<4:
			continue
		if s.now-s.last_day*s.DAY<25.0:
			for i in s.expeditions.lives.ranges.grounds.size():
				var g:Dictionary=s.expeditions.lives.ranges.grounds[i]
				if not g.lord or Roster.court(side).distance_to(g.point)>450 or (day-g.since)%4!=0:
					continue
				var witness=s.Pharmacy.head(s,side)
				if witness!=null and witness.point.distance_to(g.point)<=450:
					remember(witness,i,g,day)
					arrive(s,witness,side)
					note("roar",i,witness.social_id,side,g.ruler)
		if not reports.has(side):
			continue
		var occupied:=false
		for t in teams.values():
			if t.uid and t.side==side:
				occupied=true
				break
		if occupied:
			continue
		var goal:=-1
		var best:=1600.0
		var base:=Roster.court(side)
		for i in reports[side]:
			if known(side,i,day)==0:
				continue
			var d:float=base.distance_to(s.expeditions.cub(i))
			if d<best:
				best=d
				goal=i
		if goal<0:
			continue
		var head=s.Pharmacy.head(s,side)
		if head==null or head==speaker or head.rival!=null:
			continue
		var allies:=candidates(s,side,base,speaker)
		if allies.size()<2:
			continue
		var leader=allies.pop_front()
		allies=allies.slice(0,3)
		var total:=strength(leader.cultivation)
		for helper in allies:
			total+=ceili(strength(helper.cultivation)*0.65)
		if total<known(side,goal,day):
			continue
		sent[side]=day
		create(s,leader,allies,side,goal,reports[side][goal].uid)
		s.event_recorded.emit("%s · %s поручает отряду из %d человек уничтожить повелителя. Цель · %s."%[head.faction,head.person_name,allies.size()+1,s.town.RIDGE_NAMES[s.expeditions.RIDGES[goal]]])

func detach(id:int) -> void:
	if not group_of.has(id):
		return
	var leader:int=group_of[id]
	var t:Dictionary=teams[leader]
	group_of.erase(id)
	t.ids.erase(id)
	if t.ids.is_empty():
		teams.erase(leader)
	elif leader==id and not t.uid:
		t.home=true

func died(p) -> void:
	detach(p.social_id)
	carried.erase(p.social_id)
	fleeing.erase(p.social_id)

func return_member(s,p) -> void:
	var side:=Roster.sect_id(p.faction)
	if side<0 and p.home_city>=0:
		s.return_from_mountain(p)
	else:
		p.mountain_id=-1
		p.task=&"crimson" if side==Roster.CRIMSON else &"sect"
		p.activity="Возвращается в секту"
		if side>=0:
			s.route_to(p,Roster.court(side),-1)
	detach(p.social_id)

func walk(s,p,day:int) -> void:
	var id:int=p.social_id
	var t:=group(id)
	if t.is_empty():
		return_member(s,p)
		return
	var x=s.expeditions
	var i:int=t.site
	var g:Dictionary=x.lives.ranges.grounds[i]
	if t.uid:
		if not g.lord or g.ruler!=t.uid:
			t.home=true
			if reports.has(t.side) and reports[t.side].get(i,{}).get("uid")==t.uid:
				clear_hunt(t.side,i,t.uid,day)
	else:
		var leader=s.all_people[group_of[id]]
		if not leader.alive or leader.task!=&"seek_vault":
			t.home=true
	if t.home or day-t.day>4 or p.cultivation.injured or side_of(p)!=t.side:
		if t.uid and not t.paid and not t.home:
			note("hunt_abort",i,id,t.side,t.uid)
		return_member(s,p)
		return
	var at:Vector2=x.cub(i) if t.uid else s.all_people[group_of[id]].point
	var nearby:bool=p.point.distance_to(x.cub(i))<=50
	if nearby and g.lord and (t.uid or not g.fight.is_empty()):
		at=x.lives.free[g.ruler].point
	if p.point.distance_to(at)<=2.0:
		p.path.clear()
		p.path_index=0
	elif p.path.is_empty() or (nearby and p.path[-1].distance_to(at)>4):
		s.route_to(p,at,-1)

# Support uses normal, range-checked attacks. No off-screen damage or shared HP.
func support(s,i:int,g:Dictionary,free:Dictionary,victim:int,war,speaker) -> void:
	var t:=group(victim)
	if t.is_empty() or t.home or t.site!=i:
		return
	for id in t.ids.duplicate():
		if id==victim:
			continue
		var p=s.all_people[id]
		if p==speaker or not war.eligible(s,p) or p.cultivation.breaking_through():
			continue
		var distance:float=s.npc_attack_reach(p,2.4)
		var enemy:=0
		for uid in [g.ruler]+g.pack:
			var d:float=p.point.distance_to(free[uid].point)
			if d<=distance and s.loot_reachable(p.point,free[uid].point):
				enemy=uid
				distance=d
		if enemy:
			s.attack_target(p,war.marker(free[enemy],i),p.strength(),10.0,war.counter.bind(s,i,enemy,id),true)

func rally(s,speaker) -> void:
	if s.now<next_check:
		return
	next_check=s.now+2
	var x=s.expeditions
	for leader in teams.keys():
		var t:Dictionary=teams[leader]
		if not t.uid and s.all_people[leader].task!=&"seek_vault":
			detach(leader)
		for id in t.ids.duplicate():
			var p=s.all_people[id]
			if p.task not in [HUNT,GUARD,&"seek_vault"]:
				detach(id)
		if t.home or not t.uid:
			continue
		var g:Dictionary=x.lives.ranges.grounds[t.site]
		if g.ruler!=t.uid or not g.lord or not g.fight.is_empty():
			continue
		for id in t.ids:
			var p=s.all_people[id]
			var at:Vector2=x.lives.free[t.uid].point
			if p!=speaker and p.point.distance_to(at)<10.0 and p.point.distance_to(g.point)<46 and s.loot_reachable(p.point,at):
				x.lives.ranges.war.begin(s,t.site,g,id)
				break

# A confirmed kill supersedes the older sighting carried by returning
# scouts. The dated correction expires like other news, and travels locally.
func clear_hunt(side:int,i:int,uid:int,day:int) -> void:
	if not reports.has(side):
		reports[side]={}
	reports[side][i]={"day":day,"uid":uid,"power":0}

func fallen(s,i:int,b,killer:int,body:Dictionary) -> void:
	var item:int=Loot.Item.MOON_FANG+b.species
	body.beast_materials[item]=1
	body.beast_materials[Loot.Item.ESSENCE]=1
	var t:=group(killer)
	var side:=-1
	if not t.is_empty() and t.uid==b.uid and t.site==i and not t.home and not t.paid and Roster.sect(t.side) and side_of(s.all_people[killer])==t.side:
		side=t.side
		clear_hunt(side,i,b.uid,s.last_day)
		t.paid=true
		t.home=true
		for id in t.ids:
			var p=s.all_people[id]
			if p.alive and side_of(p)==side and p.point.distance_to(body.point)<50:
				s.economy.award(p,25)
		note("hunt_win",i,killer,side,b.uid,t.ids.size())
		s.news_recorded.emit("%s · поручение выполнено, %s побеждает зверя «%s». Участники получили по 25 заслуг."%[s.all_people[killer].faction,s.all_people[killer].person_name,b.title(0)],s.all_people[killer],-1)
	# A close NPC can take the unique parts. Otherwise they stay on the corpse.
	if killer>=0:
		var p=s.all_people[killer]
		if p.alive and p.point.distance_to(body.point)<=3.0 and s.loot_reachable(p.point,body.point):
			for part in [item,Loot.Item.ESSENCE]:
				body.beast_materials[part]-=1
				p.beast_materials[part]+=1
			note("trophy_taken",i,killer,side,b.uid,item)
	note("trophy",i,killer,side,b.uid,item)

func save_state() -> Dictionary:
	return {"reports":reports.duplicate(true),"carried":carried.duplicate(true),"teams":teams.duplicate(true),
		"sent":sent.duplicate(),"fleeing":fleeing.duplicate(),"next":next_check}

func restore(data:Variant,s,x) -> bool:
	if not data is Dictionary or not data.get("next") is float or not is_finite(data.next):
		return false
	for k in ["reports","carried","teams","sent","fleeing"]:
		if not data.get(k) is Dictionary:
			return false
	for k in ["reports","carried"]:
		for key in data[k]:
			if not key is int or key<0 or key>=(Roster.COUNT if k=="reports" else s.all_people.size()) or not data[k][key] is Dictionary:
				return false
			for i in data[k][key]:
				var rec=data[k][key][i]
				if not i is int or i<0 or i>=x.sites.size() or not rec is Dictionary or not rec.get("power") is int or not rec.get("day") is int or not rec.get("uid") is int:
					return false
				if rec.day<0 or rec.uid<=0 or (rec.power!=0 and (rec.power<11 or rec.power>11+x.lives.ranges.war.PACK_SIZE)):
					return false
	for side in data.sent:
		if not Roster.sect(side) or not data.sent[side] is int:
			return false
	for id in data.fleeing:
		if not id is int or id<0 or id>=s.all_people.size() or not data.fleeing[id] is float or not is_finite(data.fleeing[id]):
			return false
	var index:={}
	for key in data.teams:
		var t=data.teams[key]
		if not key is int or key<0 or key>=s.all_people.size() or not t is Dictionary or not t.get("ids") is Array or t.ids.is_empty() or t.ids.size()>4:
			return false
		for field in ["site","uid","day","side"]:
			if not t.get(field) is int:
				return false
		if t.site<0 or t.site>=x.sites.size() or t.side<0 or t.side>=Roster.COUNT or not t.get("home") is bool or not t.get("paid") is bool:
			return false
		for id in t.ids:
			if not id is int or id<0 or id>=s.all_people.size() or index.has(id) or not s.all_people[id].alive:
				return false
			index[id]=key
	reports=data.reports.duplicate(true)
	carried=data.carried.duplicate(true)
	teams=data.teams.duplicate(true)
	group_of=index
	sent=data.sent.duplicate()
	fleeing=data.fleeing.duplicate()
	next_check=data.next
	return true
