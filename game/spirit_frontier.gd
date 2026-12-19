extends RefCounted

# A traveller has exactly one body, either in one habitat, on one edge,
# or in the population register after taking human form.
const Bond=preload("res://spirit_companion.gd")
const Fight=preload("res://spirit_battles.gd")
const MATURE_DAYS:=120
const REIGN:=35
const HUNTS:=60
const TITLES:=["Волк","Медведь","Лиса"]
var journeys:Array=[]
var humans:Array=[]
var claims:Array=[]
var stats:={"raids":0,"gains":0,"expelled":0,"departed":0,"arrived":0,"eligible_days":0}

func layer(sim,id:int):
	if id==sim.migration.CRANE:
		return sim.society.expeditions.lives if sim.town!=null else null
	return sim.migration.habitat(sim,id)

func detach(area,a:Dictionary) -> void:
	var b:Bond=a.beast
	if a.has("site"):
		area.remove(b.uid)
	else:
		area.ranges.surrender(b)
		area.free.erase(b.uid)

func travel(m,area,a:Dictionary,id:int,to:int) -> void:
	var b:Bond=a.beast
	journeys.append({"from":id,"to":to,"start":m.day,"due":m.day+m.links[id][to],"beast":b.save_state(),"wounds":float(a.get("wounds",0.0))})
	detach(area,a)
	stats.departed+=1

func arrive(sim) -> void:
	var m=sim.migration
	for index in range(journeys.size()-1,-1,-1):
		var j:Dictionary=journeys[index]
		if j.due>m.day:continue
		var den=layer(sim,j.to)
		if den==null:continue
		var b:=Bond.new()
		b.restore(j.beast)
		b.cultivate(m.day-j.start,true)
		var hp:=maxf(0,j.wounds-(m.day-j.start)*Fight.maximum(b)*0.22)
		if j.to==m.CRANE:
			if b.uid>=1<<48:
				b.uid=0
				den.register(b)
			var k:=posmod(hash([j.from,m.day,b.uid]),den.ranges.grounds.size())
			den.free[b.uid]={"beast":b,"name":"","point":den.ranges.grounds[k].point,"former":-2,"guard":false,"since":den.day,"wounds":hp}
		else:
			var k:=0
			for i in den.grounds.size():
				if den.grounds[i].members.size()<den.grounds[k].members.size():k=i
			den.add(k,b,m.day)
			den.free[b.uid].wounds=hp
		journeys.remove_at(index)
		stats.arrived+=1

func awaken(sim,id:int,area,a:Dictionary) -> bool:
	var m=sim.migration
	var b:Bond=a.beast
	if not area.free.has(b.uid) or b.stage()!=2 or b.hunts<HUNTS or m.day-b.born<MATURE_DAYS:return false
	var p:Dictionary=m.passenger(id,m.day)
	p.uid="spirit/%d"%b.uid
	p.name=p.name.get_slice(" · ",0)+" · "+TITLES[b.species]
	p.born=b.born
	p.rank=21+mini(9,(b.hunts-HUNTS)/10)
	if not m.Traveller.attach(p,m.day):return false
	var c=p.cultivation
	c.learn_manual(c.PACT)
	c.hp=c.max_hp()
	c.qi=c.max_qi()
	if not m.accept(sim,id,p):
		if id==m.CRANE:m.recruit(sim.society,p)
		else:m.gangs.join(m,id,p)
	detach(area,a)
	humans.append({"day":m.day,"region":id,"uid":p.uid,"name":p.name,"rank":p.rank,"beast":b.save_state()})
	sim.record_world_event("%s принимает человеческий облик · %s · область №%d"%[b.title(0),p.name,id])
	return true

func candidates(area,g:Dictionary) -> Array:
	if g.has("members"):return g.members
	var list:=[]
	for uid in area.free:
		var a:Dictionary=area.free[uid]
		if not a.guard and a.point.distance_to(g.point)<area.ranges.RADIUS:list.append(uid)
	return list

func disperse(sim,id:int,area,g:Dictionary) -> void:
	var m=sim.migration
	var list:=candidates(area,g)
	if list.size()<5:return
	for uid in list:
		if uid==g.ruler or uid in g.pack or area.ranges.busy(uid):continue
		var a:Dictionary=area.free[uid]
		if a.beast.stage()<1 or a.get("rest_day",0)>m.day or a.since+9>m.day:continue
		var neighbors:Array=m.links[id].keys()
		if neighbors.is_empty():return
		var to:int=neighbors[posmod(hash([uid,m.day]),neighbors.size())]
		if layer(sim,to)!=null:travel(m,area,a,id,to)
		return

func expand(sim,id:int,area,grounds:Array,i:int) -> void:
	var m=sim.migration
	var g:Dictionary=grounds[i]
	var chosen:=-1
	var best:=INF
	for k in grounds.size():
		if k==i:continue
		var t:Dictionary=grounds[k]
		if t.truce>m.day or not t.get("fight",{}).is_empty():continue
		if claims.any(func(o):return o.region==id and o.chief==g.ruler and o.site==k):continue
		var distance:float=g.point.distance_to(t.point)
		if distance<best:
			chosen=k
			best=distance
	if chosen<0:return
	var target:Dictionary=grounds[chosen]
	var uid:int=g.pack[0]
	var a:Dictionary=area.free[uid]
	# The detailed territory registry requires at least two successful hunts.
	if a.beast.stage()<1 or (id==m.CRANE and a.beast.hunts<2) or area.ranges.busy(uid):return
	var b:Bond=a.beast
	var rival:int=target.ruler
	stats.raids+=1
	# A stronger pack can drive away the former owner. The lieutenant
	# stays to defend the new hunting ground, never in two packs at once.
	if rival:
		var defending:Dictionary=area.free[rival]
		var offense:float=area.ranges.power(b)+g.pack.size()*30+posmod(hash([m.day,uid]),45)
		var defense:float=area.ranges.power(defending.beast)+target.pack.size()*30+20
		target.truce=m.day+9
		if offense<defense:
			a.wounds=maxf(a.get("wounds",0.0),Fight.maximum(b)*0.55)
			a.rest_day=m.day+5
			g.pack.erase(uid)
			return
		defending.wounds=maxf(defending.get("wounds",0.0),Fight.maximum(defending.beast)*0.55)
		defending.rest_day=m.day+6
		stats.expelled+=1
	g.pack.erase(uid)
	if id==m.CRANE:
		a.point=target.point
		if rival:area.free[rival].point=g.point
		area.ranges.take(sim.society,chosen,b,area.day)
	else:
		if rival:
			target.members.erase(rival)
			g.members.append(rival)
			area.free[rival].site=i
			area.free[rival].point=g.point
		g.members.erase(uid)
		target.members.append(uid)
		a.site=chosen
		a.point=target.point
		area.take(target,uid)
	claims.append({"region":id,"source":i,"chief":g.ruler,"site":chosen,"guard":uid})
	stats.gains+=1

func region(sim,id:int) -> void:
	var area=layer(sim,id)
	if area==null:return
	var m=sim.migration
	var grounds:Array=area.ranges.grounds if id==m.CRANE else area.grounds
	for i in grounds.size():
		var g:Dictionary=grounds[i]
		if not g.get("fight",{}).is_empty():continue
		if (m.day+i+id)%11==0:disperse(sim,id,area,g)
		if not g.lord or g.ruler==0 or g.truce>m.day:continue
		var a:Dictionary=area.free[g.ruler]
		var b:Bond=a.beast
		if a.get("rest_day",0)>m.day:continue
		if b.stage()==2 and b.hunts>=HUNTS and m.day-b.born>=MATURE_DAYS and m.day-g.since>=REIGN:
			stats.eligible_days+=1
			if posmod(hash([b.uid,m.day,"human"]),180)==0 and awaken(sim,id,area,a):continue
		if g.pack.size()>=2 and (m.day+i+id)%19==0:expand(sim,id,area,grounds,i)
	for k in range(claims.size()-1,-1,-1):
		var o:Dictionary=claims[k]
		if o.region!=id:continue
		if grounds[o.source].ruler!=o.chief or grounds[o.site].ruler!=o.guard:
			claims.remove_at(k)
		elif id!=m.CRANE and grounds[o.site].hares>1 and grounds[o.source].hares<area.Ranges.MAX_HARES:
			grounds[o.site].hares-=1
			grounds[o.source].hares+=1

func save_state() -> Dictionary:
	return {"journeys":journeys.duplicate(true),"humans":humans.duplicate(true),"claims":claims.duplicate(true),"stats":stats.duplicate()}

func restore(data:Variant,m,when:int) -> bool:
	if not data is Dictionary or not data.get("stats") is Dictionary:return false
	for key in stats:
		if not data.stats.get(key) is int or data.stats[key]<0:return false
	for key in ["journeys","humans","claims"]:
		if not data.get(key) is Array:return false
	var seen:={}
	for j in data.journeys:
		if not j is Dictionary or not m.links.has(j.get("from")) or not m.links[j.from].has(j.get("to")):return false
		if not j.get("start") is int or j.start>when or j.start<0 or j.get("due")!=j.start+m.links[j.from][j.to] or j.due<=when:return false
		var b:=Bond.new()
		if not b.restore(j.get("beast")) or b.uid<=0 or b.species<0 or b.born>j.start or seen.has(b.uid):return false
		if not j.get("wounds") is float or not is_finite(j.wounds) or j.wounds<0 or j.wounds>=Fight.maximum(b):return false
		seen[b.uid]=true
	for p in data.humans:
		if not p is Dictionary or not m.links.has(p.get("region")) or not p.get("day") is int or p.day>when:return false
		var b:=Bond.new()
		if not b.restore(p.get("beast")) or b.uid<=0 or b.species<0 or b.stage()!=2 or b.hunts<HUNTS or b.born+MATURE_DAYS>p.day or seen.has(b.uid):return false
		if p.get("uid")!="spirit/%d"%b.uid or not p.get("name") is String or not p.get("rank") is int or p.rank<21 or p.rank>30:return false
		seen[b.uid]=true
	for o in data.claims:
		if not o is Dictionary or not m.links.has(o.get("region")):return false
		for k in ["source","site","guard","chief"]:
			if not o.get(k) is int or o[k]<0:return false
		if o.source==o.site or o.guard==o.chief:return false
	if data.stats.departed!=data.stats.arrived+data.journeys.size():return false
	stats=data.stats.duplicate()
	journeys=data.journeys.duplicate(true)
	humans=data.humans.duplicate(true)
	claims=data.claims.duplicate(true)
	return true
