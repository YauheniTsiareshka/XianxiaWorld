extends RefCounted

const Bond = preload("res://spirit_companion.gd")
const Sense = preload("res://spirit_sense.gd")
const Ranges = preload("res://spirit_ranges.gd")
var ranges := Ranges.new()
const REACH := 2.8
signal change(event:String,detail:Dictionary)
var serial := 0
var day := 0
var free := {}
var graves := {}

func register_arrival(c) -> void:
	for b in [c.companion,c.second_companion]:
		if b.species>=0 and b.uid>=1<<48:
			b.uid=0
			register(b)

func register(b:Bond) -> void:
	if b.uid == 0:
		serial += 1
		b.uid = serial

func note(event:String,b:Bond,id:int,owner:String,rank:int,mode:String) -> void:
	change.emit(event,{"uid":b.uid,"owner":id,"name":owner,"rank":rank,"species":b.species,"stage":b.stage(),"mode":mode,"spirit":b.spirit})

func release(s,c,id:int,owner:String,point:Vector2) -> void:
	if c == null or c.companion.species < 0:
		return
	var b:Bond = c.companion
	register(b)
	c.companion = c.second_companion
	c.second_companion = Bond.new()
	if c.companion.species >= 0:
		release(s,c,id,owner,point)
	var guard := not graves.has(point) and (b.bond >= 25 or posmod(hash(Vector2i(b.uid,id)),100)<42)
	free[b.uid] = {"beast":b,"point":point,"name":owner,"former":id,"guard":guard,"since":s.last_day}
	if guard:
		graves[point] = b.uid
	note("release",b,id,owner,c.rank,"guard" if guard else "wild")
	s.event_recorded.emit("%s · %s %s." % [owner,b.title(0),"охраняет место гибели хозяина" if guard else "уходит в дикую природу"])

func guarded(body:Dictionary) -> bool:
	if not graves.has(body.point):
		return false
	var a:Dictionary = free[graves[body.point]]
	return a.name == body.name

func train(s,b:Bond,days:int,id:int,owner:String,rank:int,mode:String,bonus:=0.0) -> void:
	register(b)
	var previous := b.stage()
	b.cultivate(days,mode!="bound")
	b.spirit = minf(Bond.FINAL,b.spirit+bonus)
	if b.stage() > previous:
		note("evolve",b,id,owner,rank,mode)
		s.event_recorded.emit("%s · %s → %s." % [owner if mode=="bound" else "Без хозяина",Bond.NAMES[b.species][previous],b.title(0)])

func tick(s,today:int,speaker) -> void:
	var days := today-day
	if days>0:
		day = today
		if s.hero_profile.is_valid():
			var c=s.hero_profile.call()
			if c!=null and c.companion.species>=0:
				train(s,c.companion,days,-1,"Странник",c.rank,"bound")
				if c.second_companion.species>=0:
					train(s,c.second_companion,days,-1,"Странник",c.rank,"bound")
		for p in s.living:
			var c=p.cultivation
			if c!=null and c.companion.species>=0:
				train(s,c.companion,days,p.social_id,p.person_name,c.rank,"bound")
				if c.second_companion.species>=0:
					train(s,c.second_companion,days,p.social_id,p.person_name,c.rank,"bound")
		for a in free.values():
			if a.get("wounds",0.0)>0:
				a.wounds=maxf(0,a.wounds-days*ranges.war.maximum(a.beast)*0.22)
	ranges.sunrise(s,free,today)
	for uid in free.keys():
		var a:Dictionary=free[uid]
		var b:Bond=a.beast
		if days>0 and today>a.since:
			train(s,b,mini(days,today-a.since),-2,a.name,0,"guard" if a.guard else "wild")
		if ranges.busy(uid):
			continue
		if not a.guard:
			ranges.roam(s,self,a,today)
		if today <= a.since or (a.guard and today<a.since+7):
			continue
		for p in s.nearby_bodies(a.point,Vector2.ONE*REACH):
			if p==speaker or p.cultivation==null or p.rival!=null or p.on_trip or not p.cultivation.can_bond():
				continue
			if posmod(hash(Vector3i(uid,p.social_id,today)),100)>=30:
				continue
			if adopt(s,uid,p.cultivation,p.social_id,p.person_name,p.point):
				p.cultivation.gear.auto_equip(p.cultivation)
				break

func nearby(point:Vector2) -> int:
	for uid in free:
		if point.distance_to(free[uid].point)<=REACH:
			return uid
	return 0

func required_sense(b:Bond) -> int:
	return 16 if ranges.lord(b.uid) else 1+5*b.stage()

func adopt(s,uid:int,c,id:int,owner:String,point:Vector2) -> bool:
	if not free.has(uid) or c==null or ranges.busy(uid):
		return false
	var a:Dictionary=free[uid]
	var b:Bond=a.beast
	if point.distance_to(a.point)>REACH or not s.loot_reachable(point,a.point) or s.last_day<a.since+(7 if a.guard else 1):
		return false
	if Sense.power(c)<required_sense(b) or not c.bond_with(b):
		return false
	if c.second_companion.species>=0:s.expeditions.second_bond.emit(c)
	b.bond=0.0

	ranges.surrender(b)
	free.erase(uid)
	if a.guard:
		graves.erase(a.point)
	if a.former == -2:
		note("tame_wild",b,id,owner,c.rank,"wild")
		s.event_recorded.emit("%s приручает дикого зверя · %s." % [owner,b.title(0)])
	else:
		note("rebind",b,id,owner,c.rank,"guard" if a.guard else "wild")
		s.event_recorded.emit("%s заключает новый контракт · %s. Прежний хозяин · %s." % [owner,b.title(0),a.name])
	return true

func valid_contracts(s,hero) -> bool:
	var seen := {}
	for b in s.expeditions.nursery.values():
		if b.uid<=0 or b.uid>serial or free.has(b.uid) or seen.has(b.uid):
			return false
		seen[b.uid]=true
	var active := [hero.companion,hero.second_companion]
	for p in s.living:
		if p.cultivation != null:
			active.append(p.cultivation.companion)
			active.append(p.cultivation.second_companion)
	for b in active:
		if b.uid == 0:
			continue
		if b.species < 0 or b.uid > serial or free.has(b.uid) or seen.has(b.uid):
			return false
		seen[b.uid] = true
	return true

func save_state() -> Dictionary:
	var records := {}
	for uid in free:
		records[uid]=free[uid].duplicate()
		records[uid].beast=free[uid].beast.save_state()
	return {"day":day,"serial":serial,"records":records,"grounds":ranges.grounds.duplicate(true)}

func restore(data:Variant,s) -> bool:
	if not data is Dictionary or not data.get("records") is Dictionary or not data.get("day") is int or not data.get("serial") is int:
		return false
	if data.day<0 or data.serial<0:
		return false
	day=data.day
	serial=data.serial
	for uid in data.records:
		var a=data.records[uid]
		var b:=Bond.new()
		if not uid is int or uid<1 or uid>serial or not a is Dictionary or not b.restore(a.get("beast")) or b.uid!=uid or b.species<0:
			return false
		if not a.get("point") is Vector2 or not a.point.is_finite() or not a.get("guard") is bool or not a.get("name") is String or not a.get("since") is int or a.since<0 or not a.get("former") is int or a.former < -2 or a.former>=s.all_people.size():
			return false
		if not a.get("attempt",-1) is int or a.get("attempt",-1)>day:
			return false
		for field in ["previous","facing","aim"]:
			if a.has(field) and (not a[field] is Vector2 or not a[field].is_finite()):
				return false
		for field in ["strike","moved","wounds","ward","ward_until","cooldown","skill_at"]:
			if a.has(field) and (not a[field] is float or not is_finite(a[field]) or a[field]<0):
				return false
		if a.get("wounds",0.0)>=ranges.war.maximum(b) or not a.get("rest_day",0) is int:
			return false
		free[uid]=a.duplicate()
		free[uid].beast=b
		if a.guard:
			graves[a.point]=uid
	if ranges.grounds.is_empty() and not data.get("grounds",[]).is_empty():
		ranges.setup(s.expeditions)
	return not data.has("grounds") or ranges.restore(data.grounds,free,day,s.all_people.size())
