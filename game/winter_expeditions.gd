extends RefCounted

# A job occupies an existing northern resident for the whole round trip.
# A ward stays at the palace. Scouts and relief columns use the public ring.
const COUNTS := {"blocked":0,"rest":0,"probes":0,"intel":0,"columns":0,"reached":0,"promotions":0,"recruits":0,"scouts":0,"reports":0,"missing":0,"raids":0,"fighters":0,"wards":0,
	"raids_home":0,"scouts_home":0,"crane_raids":0,"crane_missing":0,"searches":0}
var counts := COUNTS.duplicate()
var recruits := {}
var jobs := {}
var pending := []
var overdue := []
var alarms := {}
var rest := {}
var advance_day := 0
var reports := {}
var scout_day := 10
var ward_day := 10
var raid_day := 0
var crane_day := 0
var events := []

func enlist(north) -> void:
	var link=north.crossing
	var slots := 0
	for p in north.people:
		if p.home==link.GATES and p.role=="Житель" and p.life.death_day>=0:
			slots+=1
	for id in recruits:
		if north.people[id].life.death_day<0:
			slots-=1
	if slots<=0 or north.day%3!=0:
		return
	var candidate := -1
	for p in north.people:
		if p.has("journey") or p.role!="Житель" or p.home==link.GATES or p.life.death_day>=0 or recruits.has(p.id) or p.cultivation.injured or p.cultivation.breaking_through():
			continue
		if candidate<0 or p.cultivation.rank>north.people[candidate].cultivation.rank:
			candidate=p.id
	if candidate>=0:
		recruits[candidate]=north.day
		counts.recruits+=1
		events.append([north.day,"recruit",candidate,north.people[candidate].home])

func civilian(p: Dictionary,gate: int) -> bool:
	return p.role=="Житель" and (p.home==gate or recruits.has(p.id))

func assign(north,p: Dictionary,kind: String,stay: int) -> void:
	var link=north.crossing
	var origin: Vector2=north.land.sites[p.home].point
	var walk := maxi(1,ceili(origin.distance_to(link.palace)/north.DAILY_METRES))
	jobs[p.id]={"kind":kind,"origin":origin,"depart":north.day,"walk":walk,"stay":stay,"threat":0}
	if kind!="ward":
		link.explorers[p.id]=north.day
	events.append([north.day,kind,p.id,p.home])

func lost(north,p: Dictionary) -> void:
	if not jobs.has(p.id):
		return
	var job: Dictionary=jobs[p.id]
	jobs.erase(p.id)
	if job.kind!="civil":
		pending.append([job.depart+job.walk*2+job.stay+1+(0 if job.kind=="ward" else north.crossing.Routes.MARCH+2),p.home,p.id])

func returned(north,id: int) -> void:
	if not jobs.has(id):
		return
	var job: Dictionary=jobs[id]
	jobs.erase(id)
	var p: Dictionary=north.people[id]
	if job.kind=="civil":
		return
	rest[id]=north.day+5
	if job.kind=="probe" and job.has("observed"):
		var intel: Dictionary=job.get("intel",{})
		reports[p.home]=[north.day+24,job.observed,intel]
		north.crossing.siege.events.append([float(north.day),"report",0,id,intel])
		counts.intel+=1
	if job.kind=="scout":
		counts.scouts_home+=1
	if job.kind=="raid":
		counts.raids_home+=1
	if job.threat>0:
		alarms[p.home]=maxi(alarms.get(p.home,0),job.threat)
		counts.reports+=1
	events.append([north.day,"return",id,p.home,job.threat])

func assembling(school: int,day: int) -> bool:
	return reports.has(school) and day<reports[school][0]-24+5

func send(north,school: int,kind: String) -> bool:
	if kind!="column" and assembling(school,north.day):
		return false
	var head := false
	var team := []
	var elder := -1
	var reinforcements := []
	for p in north.people:
		if p.home!=school or p.life.death_day>=0:
			continue
		if p.role=="Глава":
			head=true
		if jobs.has(p.id) or north.ecology.trips.has(p.id) or north.day<rest.get(p.id,0) or p.cultivation.breaking_through() or p.cultivation.injured:
			continue
		if p.cultivation.qi<0.8*p.cultivation.max_qi():
			counts.rest+=1
			continue
		if p.role=="Старейшина":
			elder=p.id
			reinforcements.append(p)
		elif p.role=="Ученик":
			team.append(p)
	if not head or team.is_empty():
		return false
	var core: Array=north.crossing.siege.squads[1].get(school,[])
	team.sort_custom(func(a,b):
		if (a.id in core)!=(b.id in core):
			return a.id in core
		return a.cultivation.rank>b.cultivation.rank)
	match kind:
		"probe":
			assign(north,team[0],kind,3)
			counts.probes+=1
		"column":
			if not reports.has(school) or not north.crossing.siege.settlement.occupied[0].is_empty():
				return false
			team=reinforcements+team
			var intel: Dictionary=reports[school][2]
			var wanted: int=north.crossing.siege.force_size(intel,reports[school][1],6)
			if team.size()<wanted and assembling(school,north.day):
				return false
			var size: int=north.crossing.siege.force_size(intel,reports[school][1],team.size())
			if size==0:
				return false
			var ids := []
			for i in size:
				assign(north,team[i],kind,3)
				ids.append(team[i].id)
			north.crossing.siege.deploy(1,float(north.day),jobs,ids,intel)
			counts.columns+=1
			reports.erase(school)
		"scout":
			assign(north,team[0],kind,1)
			counts.scouts+=1
		"ward":
			assign(north,team[0],kind,6)
			counts.wards+=1
		"raid":
			var danger: int=alarms.get(school,0)
			if elder>=0:
				team.push_front(north.people[elder])
			if team.size()<2:
				return false
			var size := mini(team.size(),4 if danger>=21 else 3)
			for i in size:
				assign(north,team[i],kind,4)
			counts.fighters+=size
			counts.raids+=1
			alarms.erase(school)
	return true

func daily(north,war: bool) -> void:
	var link=north.crossing
	var day: int=north.day
	for id in jobs.keys():
		var job: Dictionary=jobs[id]
		if job.kind=="ward" and day-job.depart>=job.walk*2+job.stay:
			returned(north,id)
	for id in rest.keys():
		if day>=rest[id]:
			rest.erase(id)
	enlist(north)
	if not war:
		reports.clear()
		alarms.clear()
		pending.clear()
		overdue.clear()
		return
	for i in range(pending.size()-1,-1,-1):
		var message: Array=pending[i]
		if day>=message[0]:
			counts.missing+=1
			alarms[message[1]]=maxi(20,alarms.get(message[1],0))
			events.append([day,"missing",message[2],message[1]])
			pending.remove_at(i)
	if not link.active() or north.ecology.weather==2:
		return
	var schools := []
	for i in north.land.sites.size():
		if north.land.sites[i].kind=="секта":
			schools.append(i)
	for school in schools:
		var candidate: Dictionary={}
		var veteran := false
		for p in north.people:
			if p.home!=school or p.life.death_day>=0:
				continue
			if p.role=="Старейшина":
				veteran=true
				break
			if p.role=="Ученик" and p.cultivation.rank>=11 and not jobs.has(p.id) and not north.ecology.trips.has(p.id) and (candidate.is_empty() or p.cultivation.rank>candidate.cultivation.rank):
				candidate=p
		if not veteran and not candidate.is_empty():
			candidate.role="Старейшина"
			counts.promotions+=1
	if not link.siege.settlement.occupied[0].is_empty():
		reports.clear()
	elif day>=advance_day:
		for school in schools:
			if reports.has(school) and reports[school][0]>=day and send(north,school,"column"):
				advance_day=day+8
				break
		if day>=advance_day and link.control.ends[0].region==1 and not link.control.ends[0].contested:
			for school in schools:
				if north.land.sites[school].name==link.control.ends[0].owner and send(north,school,"probe"):
					advance_day=day+12
					break
	for i in schools.size():
		if day>=ward_day and send(north,schools[(counts.wards+i)%schools.size()],"ward"):
			ward_day=day+6
		if day>=scout_day and send(north,schools[(counts.scouts+i)%schools.size()],"scout"):
			scout_day=day+5
	if day>=raid_day:
		for side in alarms.keys():
			if send(north,side,"raid"):
				raid_day=day+6
				counts.searches+=1
				break

func save_state() -> Dictionary:
	return {"reports":reports.duplicate(true),"advance_day":advance_day,"counts":counts.duplicate(),"recruits":recruits.duplicate(),"jobs":jobs.duplicate(true),
		"pending":pending.duplicate(true),"overdue":overdue.duplicate(true),"alarms":alarms.duplicate(),"rest":rest.duplicate(),
		"scout_day":scout_day,"ward_day":ward_day,"raid_day":raid_day,"crane_day":crane_day,"events":events.duplicate(true)}

func restore(data: Variant,north) -> bool:
	if not data is Dictionary:
		return false
	for k in ["reports","counts","recruits","jobs","alarms","rest"]:
		if not data.get(k) is Dictionary:
			return false
	for k in ["pending","overdue","events"]:
		if not data.get(k) is Array:
			return false
	for school in data.reports:
		var intel: Variant=data.reports[school]
		if not school is int or not intel is Array or intel.size()!=3 or not north.crossing.siege.valid_report(intel[2]) or not intel[0] is int or not intel[1] is int:
			return false
	for k in ["advance_day","scout_day","ward_day","raid_day","crane_day"]:
		if not data.get(k) is int or data[k]<0:
			return false
	for k in COUNTS:
		if not data.counts.get(k) is int or data.counts[k]<0:
			return false
	for id in data.recruits.keys()+data.jobs.keys()+data.rest.keys():
		if not id is int or id<0 or id>=north.people.size():
			return false
	for id in data.recruits:
		if north.people[id].role!="Житель" or not data.recruits[id] is int:
			return false
	for id in data.rest:
		if not data.rest[id] is int:
			return false
	for slot in data.alarms:
		if not slot is int or slot<0 or slot>=north.land.sites.size() or not data.alarms[slot] is int:
			return false
	for alert in data.overdue:
		if not alert is Array or alert.size()!=2 or not alert[0] is int or not alert[1] is int:
			return false
	for msg in data.pending:
		if not msg is Array or msg.size()!=3 or not msg[0] is int or not msg[1] is int or not msg[2] is int:
			return false
	for id in data.jobs:
		var j: Variant=data.jobs[id]
		var p: Dictionary=north.people[id]
		if not j is Dictionary or not north.crossing.siege.valid_report(j.get("intel",{})) or j.get("wave",0) not in [0,1,2] or j.get("kind") not in ["civil","raid","ward","scout","probe","column"] or j.get("origin")!=north.land.sites[p.home].point or p.life.death_day>=0:
			return false
		for k in ["walk","stay","depart","threat"]:
			if not j.get(k) is int or j[k]<0:
				return false
		if j.walk<1 or j.depart>north.day or (j.kind=="civil" and not data.recruits.has(id)) or (j.kind!="civil" and p.role not in ["Ученик","Старейшина"]):
			return false
		if j.kind=="ward":
			if north.crossing.explorers.has(id):
				return false
		elif north.crossing.explorers.get(id,-1)!=j.depart:
			return false
	for key in save_state():
		var v: Variant=data[key]
		set(key,v.duplicate(true) if v is Dictionary or v is Array else v)
	return true
