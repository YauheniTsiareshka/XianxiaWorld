extends RefCounted

# One hunting ground at each of the nine springs. Each hare has one position
# and can feed only one hunter. All decisions use the world clock.
const Bond = preload("res://spirit_companion.gd")
const RADIUS := 52.0
const MAX_HARES := 5
const MIN_REIGN := 7
const MIN_HUNTS := 8
signal event(kind:String, detail:Dictionary)
var grounds := []
var war := preload("res://spirit_battles.gd").new()

func busy(uid:int) -> bool:
	for g in grounds:
		if war.fighting(g,uid):
			return true
	return false

func setup(x) -> void:
	for i in x.sites.size():
		grounds.append({"point":x.cub(i),"hares":PackedVector2Array(),"ruler":0,"since":-1,"lord":false,"stocked":-1,"pack":[],"fight":{},"watch":0.0,"truce":0})

func nearest(point:Vector2) -> int:
	var chosen := -1
	var best := RADIUS * RADIUS
	for i in grounds.size():
		var d:float = point.distance_squared_to(grounds[i].point)
		if d < best:
			best = d
			chosen = i
	return chosen

func record(kind:String,i:int,b:Bond,other:=0) -> void:
	event.emit(kind,{"site":i,"uid":b.uid,"species":b.species,"stage":b.stage(),"hunts":b.hunts,"other":other})

func surrender(b:Bond) -> void:
	for i in grounds.size():
		var g:Dictionary = grounds[i]
		g.pack.erase(b.uid)
		if g.ruler == b.uid:
			g.pack.clear()
			g.fight={}
			g.truce=0
			g.ruler = 0
			g.lord = false
			g.since = -1
			record("vacate",i,b)

func lord(uid:int) -> bool:
	for g in grounds:
		if g.lord and g.ruler == uid:
			return true
	return false

func power(b:Bond) -> float:
	return b.spirit + 2.0 * mini(b.hunts,30) + [9,15,5][b.species]

func stock(s,g:Dictionary,i:int,day:int) -> void:
	var count := MAX_HARES if g.stocked < 0 else mini(MAX_HARES,day-g.stocked)
	g.stocked = day
	for k in count:
		if g.hares.size() >= MAX_HARES:
			break
		for attempt in 8:
			var key := posmod(hash(Vector3i(i,day,k*8+attempt)),6283)
			var to:Vector2 = g.point + Vector2.from_angle(key*0.001)*(7+key%18)
			if not s.walkable_land.call(to) or s.town.blocks(to,0.35) or not s.loot_reachable(g.point,to):
				continue
			g.hares.append(to)
			break

func sunrise(s,free:Dictionary,day:int) -> void:
	for i in grounds.size():
		var g:Dictionary = grounds[i]
		if g.stocked == day:
			continue
		stock(s,g,i,day)
		if not g.fight.is_empty():
			continue
		var owner:Bond = free[g.ruler].beast if g.ruler else null
		if owner!=null and not g.lord and owner.stage()==2 and owner.hunts>=MIN_HUNTS and day-g.since>=MIN_REIGN:
			g.lord = true
			record("crown",i,owner)
			s.event_recorded.emit("%s · %s становится повелителем зверей."%[s.town.RIDGE_NAMES[s.expeditions.RIDGES[i]],owner.title(0)])
		war.muster(free,g,i,day)
		if day<g.truce:
			continue
		var candidate:Bond
		var best := -1.0
		for a in free.values():
			var b:Bond = a.beast
			if b.uid==g.ruler or a.guard or a.get("rest_day",0)>day or b.stage()==0 or b.hunts<2:
				continue
			if a.point.distance_squared_to(g.point)>RADIUS*RADIUS or war.health(a)<war.maximum(b)*0.65:
				continue
			var score := power(b) + posmod(hash(Vector2i(b.uid,day)),25)
			if score > best:
				best = score
				candidate = b
		if candidate==null:
			continue
		if owner==null:
			take(s,i,candidate,day)
		elif power(candidate)>=power(owner)*0.80:
			war.begin(s,i,g,war.DUEL,candidate.uid)

func take(s,i:int,b:Bond,day:int) -> void:
	var g:Dictionary=grounds[i]
	var previous:int=g.ruler
	g.ruler=b.uid
	g.lord=false
	g.since=day
	g.pack.clear()
	record("conquer" if previous else "claim",i,b,previous)
	s.event_recorded.emit("%s · %s занимает охотничьи угодья."%[s.town.RIDGE_NAMES[s.expeditions.RIDGES[i]],b.title(0)])

func move(s,a:Dictionary,goal:Vector2,step:float) -> bool:
	var to:Vector2 = a.point.move_toward(goal,step)
	if not s.walkable_land.call(to) or not s.loot_reachable(a.point,to):
		return false
	a.facing = a.point.direction_to(to)
	a.previous = a.point
	a.point = to
	a.moved = s.now
	return true

func roam(s,lives,a:Dictionary,day:int) -> void:
	var b:Bond = a.beast
	var i := nearest(a.point)
	var angle := posmod(hash(Vector2i(b.uid,int(s.now/25.0))),628)*0.01
	var patrol:Vector2 = a.point + Vector2.from_angle(angle)*2.5
	if i<0:
		move(s,a,patrol,2.5)
		return
	var g:Dictionary = grounds[i]
	var index := -1
	var best := INF
	if a.get("attempt",-1)!=day:
		for n in g.hares.size():
			var d:float = a.point.distance_squared_to(g.hares[n])
			if d<best:
				index = n
				best = d
	if index<0:
		if b.uid in g.pack and a.point.distance_to(lives.free[g.ruler].point)>9:
			patrol=lives.free[g.ruler].point
		elif patrol.distance_to(g.point)>RADIUS-4:
			patrol = g.point
		move(s,a,patrol,2.5)
		return
	var target:Vector2 = g.hares[index]
	if best>2.25:
		if not move(s,a,target,3.0+b.stage()):
			move(s,a,patrol,2.5)
		return
	if not s.loot_reachable(a.point,target):
		move(s,a,patrol,2.5)
		return
	a.attempt = day
	a.facing = a.point.direction_to(target)
	a.strike = s.now
	var chance:int = [58,50,66][b.species]+10*b.stage()
	if g.ruler==b.uid:
		chance += 12
	elif b.uid in g.pack:
		chance += 6
	if posmod(hash(Vector3i(i,day,b.uid)),100)>=chance:
		record("miss",i,b)
		return
	g.hares.remove_at(index)
	b.hunts += 1
	record("hunt",i,b)
	lives.train(s,b,0,-2,a.name,0,"wild",1.5)

func restore(data:Variant,free:Dictionary,day:int,total_people:=0) -> bool:
	if not data is Array or data.size()!=grounds.size():
		return false
	var seen := {}
	for i in data.size():
		var g = data[i]
		if not g is Dictionary or g.get("point")!=grounds[i].point or not g.get("hares") is PackedVector2Array or g.hares.size()>MAX_HARES:
			return false
		for point in g.hares:
			if not point.is_finite() or point.distance_to(g.point)>RADIUS:
				return false
		if not g.get("ruler") is int or not g.get("since") is int or not g.get("lord") is bool or not g.get("stocked") is int or g.stocked>day or g.since>day:
			return false
		g.merge({"pack":[],"fight":{},"watch":0.0,"truce":0})
		if not war.valid(g,free,total_people):
			return false
		for uid in g.pack:
			if seen.has(uid):
				return false
			seen[uid]=true
		if not g.fight.is_empty() and g.fight.rival:
			if seen.has(g.fight.rival):
				return false
			seen[g.fight.rival]=true
		if g.ruler==0:
			if g.lord or g.since!=-1:
				return false
		else:
			if seen.has(g.ruler) or not free.has(g.ruler) or free[g.ruler].guard or g.since<0:
				return false
			var b:Bond=free[g.ruler].beast
			if b.stage()<1 or b.hunts<2 or (g.lord and (b.stage()<2 or b.hunts<MIN_HUNTS or day-g.since<MIN_REIGN)):
				return false
			seen[g.ruler]=true
	grounds = data.duplicate(true)
	return true
