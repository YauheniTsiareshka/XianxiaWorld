extends RefCounted

# Guards remain residents. The village pays a single wage out of its own
# account and releases the escort when the round trip is over.
const WAGE:=6
var escorts:={}
var tracks:={}
var hired:=0
var defended:=0
var failed:=0

func idle(area,p:Dictionary) -> bool:
	if p.life.death_day>=0 or area.emigrants.has(p.id) or escorts.has(p.id) or tracks.has(p.id):return false
	if p.start>=0 or p.has("journey") or p.cultivation.injured or p.cultivation.breaking_through():return false
	if area.lake and area.legends.trips.has(p.id):return false
	if area.crossing!=null:
		for roster in [area.crossing.explorers,area.crossing.campaign.jobs,area.crossing.campaign.recruits,area.ecology.trips]:
			if roster.has(p.id):return false
	return true

func hire(area,carrier:Dictionary,account:Dictionary) -> void:
	if account.silver<WAGE or carrier.route.size()<2:return
	var risky:=false
	for k in range(1,carrier.route.size()):
		if area.spirits.route(carrier.route[k-1],carrier.route[k])>=0:
			risky=true
			break
	if not risky:return
	var selected:Dictionary={}
	for p in area.people:
		if p.home!=carrier.home or p.role not in ["Стражник","Дозорный","Травник","Лесоруб","Рудокоп","Житель"]:continue
		if not idle(area,p) or p.cultivation.rank<3:continue
		if selected.is_empty() or p.cultivation.attack()>selected.cultivation.attack():selected=p
	if selected.is_empty():return
	escorts[selected.id]=carrier.id
	account.silver-=WAGE
	area.treasury-=WAGE
	selected.wallet+=WAGE
	hired+=1

func release(id:int) -> void:
	escorts.erase(id)
	escorts.erase(escorts.find_key(id))
	tracks.erase(id)

func escort(area,p:Dictionary) -> Dictionary:
	var id=escorts.find_key(p.id)
	if id==null or area.people[id].cultivation.injured:return {}
	return area.people[id]

func risk(area,p:Dictionary) -> bool:
	var guard:=escort(area,p)
	var den=area.spirits
	var n:int=den.stats.caravans
	var hit:bool=den.encounter(p,area.position(p,area.day-1),area.position(p,area.day),true,guard)
	if not guard.is_empty() and n<den.stats.caravans:
		if hit:failed+=1
		else:defended+=1
	return hit

func location(area,p:Dictionary,at:float) -> Vector2:
	if escorts.has(p.id):return area.position(area.people[escorts[p.id]],at)+Vector2(1.5,0)
	var t:Dictionary=tracks[p.id]
	return area.land.sites[p.home].point.lerp(area.spirits.sites[t.site].point,1.0-absf(1.0-clampf((at-t.start)/t.days,0,2)))

func track(area,p:Dictionary) -> bool:
	var c=p.cultivation
	var d:int=area.day
	var den=area.spirits
	if not tracks.has(p.id):
		if c.manual_levels[area.Cultivation.LESHY]==0 or not c.can_bond() or c.qi<100 or p.role=="Поставщик":return false
		if not idle(area,p) or posmod(hash([p.uid,d,"track"]),8)!=0:return false
		var point:Vector2=area.land.sites[p.home].point
		var best:=-1
		var cost:=INF
		for i in den.sites.size():
			var km:float=point.distance_to(den.sites[i].point)
			var days:=maxi(1,ceili(km/area.DAILY_METRES))
			var age:int=d+days-den.sites[i].cub_day
			var nest:bool=age>=0 and age<den.NEST_DAYS
			if not nest and den.grounds[i].members.is_empty():continue
			var score:=km+(0 if nest else 8000)
			if score<cost:
				cost=score
				best=i
		if best<0:return false
		tracks[p.id]={"site":best,"start":d,"days":maxi(1,ceili(point.distance_to(den.sites[best].point)/area.DAILY_METRES))}
	var t:Dictionary=tracks[p.id]
	var spot:=location(area,p,d)
	var attacked:bool=den.encounter(p,location(area,p,d-1),spot)
	if d==t.start+t.days and not attacked and not c.injured:
		if not den.tame(c,t.site,d):
			for uid in den.grounds[t.site].members.duplicate():
				if den.adopt(c,uid):break
	if d>=t.start+2*t.days:tracks.erase(p.id)
	return true

func save_state() -> Dictionary:
	return {"escorts":escorts.duplicate(),"tracks":tracks.duplicate(true),"hired":hired,"defended":defended,"failed":failed}

func restore(data:Variant,area) -> bool:
	if not data is Dictionary or not data.get("escorts") is Dictionary or not data.get("tracks") is Dictionary:return false
	for k in ["hired","defended","failed"]:
		if not data.get(k) is int or data[k]<0 or data[k]>10000000:return false
		set(k,data[k])
	var seen:={}
	for id in data.escorts:
		var carrier:Variant=data.escorts[id]
		if not carrier is int or carrier<0 or carrier>=area.people.size() or seen.has(carrier):return false
		var p:Dictionary=area.people[carrier]
		if not id is int or id<0 or id>=area.people.size() or not idle(area,area.people[id]):return false
		if p.start<0 or p.role!="Поставщик" or area.people[id].home!=p.home:return false
		seen[carrier]=true
		escorts[id]=carrier
	if hired<escorts.size():return false
	for id in data.tracks:
		if not id is int or id<0 or id>=area.people.size() or escorts.has(id):return false
		var t:Variant=data.tracks[id]
		if not t is Dictionary or not t.get("site") is int or t.site<0 or t.site>=area.spirits.sites.size():return false
		if not t.get("start") is int or not t.get("days") is int or t.days<=0 or t.start<0 or t.start>area.day or area.day>=t.start+2*t.days:return false
		var p:Dictionary=area.people[id]
		if p.life.death_day>=0 or area.emigrants.has(id) or p.start>=0 or p.has("journey"):return false
		tracks[id]=t.duplicate()
	return true
