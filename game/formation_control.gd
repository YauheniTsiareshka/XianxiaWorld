extends RefCounted

# The two ends have independent garrisons. One uncontested quarter-day binds
# a seal. A vacant seal survives five days so relief can reach the post.
const F = preload("res://regional_factions.gd")
const Town = preload("res://region17_town.gd")
const R = preload("res://town_resident.gd")
const FREE := "Свободна"
const STATE := {"owner":FREE,"region":-1,"since":0.0,"last":0.0,"challenger":"","started":0.0,"contested":false}
var ends := [STATE.duplicate(),STATE.duplicate()]
var changes := []
var next := 0.0
const COVER := 500
var posts := [false,false]
var built := [0,0]
var staffed := [-1.0,-1.0]

func cover(index: int,side: int,distance: float) -> int:
	return COVER if posts[index] and ends[index].region==side and distance<=9.0 else 0

func unsafe(side: int) -> bool:
	for seal in ends:
		if seal.contested or seal.region==1-side:
			return true
	return false

func transfer(index: int,who: String,side: int,date: float) -> void:
	var seal: Dictionary=ends[index]
	changes.append([date,index,seal.owner,who,side])
	staffed[index]=-1.0
	posts[index]=false
	seal.owner=who
	seal.region=side
	seal.since=date
	seal.last=date
	seal.challenger=""

func contest(index: int,forces: Array,date: float) -> void:
	var seal: Dictionary=ends[index]
	seal.contested=not forces[0].is_empty() and not forces[1].is_empty()
	var side := 1 if not forces[1].is_empty() else 0
	var present: Dictionary=forces[side]
	if seal.region>=0 and forces[seal.region].has(seal.owner):
		seal.last=date
	if not seal.contested and present.has(seal.owner):
		if staffed[index]<0:
			staffed[index]=date
		if not posts[index] and date-staffed[index]>=1.0:
			posts[index]=true
			built[seal.region]+=1
	else:
		staffed[index]=-1.0
	if seal.contested or present.is_empty():
		seal.challenger=""
		if present.is_empty() and seal.region>=0 and date-seal.last>=(8.0 if posts[index] else 5.0):
			transfer(index,FREE,-1,date)
		return
	if present.has(seal.owner):
		seal.challenger=""
		return
	var winner: String=present.keys()[0]
	for name in present:
		if present[name]>present[winner]:
			winner=name
	if seal.challenger!=winner:
		seal.challenger=winner
		seal.started=date
	elif date-seal.started>=0.25:
		transfer(index,winner,side,date)

func status(index: int) -> String:
	var seal: Dictionary=ends[index]
	var suffix := " · спорная" if seal.contested else (" · захват" if not seal.challenger.is_empty() else "")
	return seal.owner+(" · застава" if posts[index] else "")+suffix

static func contribute(table: Dictionary,who: String,rank: int) -> void:
	table[who]=table.get(who,0)+rank

func tick(sim,north,link,war: bool) -> void:
	if sim.elapsed<next:
		return
	next=sim.elapsed+5.0
	var date: float=sim.elapsed/sim.SECONDS_PER_DAY
	var sites := [[{},{}],[{},{}]]
	var s=sim.society
	var before := changes.size()
	if war and link.active():
		for i in 2:
			var center: Vector2=link.RUIN if i==0 else link.palace
			for p: R in s.nearby_bodies(center,Vector2.ONE*9):
				var side := F.of(p)
				if (p.task==link.VISIT and link.border.retreating(0,s.all_people.find(p))) or not Town.Roster.sect(side) or p.cultivation==null or p.point.distance_to(center)>9 or p.cultivation.injured or p.task not in [link.VISIT,link.border.response.SWEEP]:
					continue
				contribute(sites[i][0],F.NAMES[side],p.cultivation.rank)
			if s.factions.hero>=0 and sim.hero.hp>0 and sim.hero_point.distance_to(center)<=link.REACH:
				contribute(sites[i][0],F.NAMES[s.factions.hero],sim.hero.rank)
		for id in link.campaign.jobs:
			var job: Dictionary=link.campaign.jobs[id]
			var p: Dictionary=north.people[id]
			if p.life.death_day>=0 or p.cultivation.injured or link.border.retreating(1,id):
				continue
			var age: float=date-job.depart-(0 if job.kind=="ward" else link.Routes.MARCH)
			if age<job.walk or age>=job.walk+job.stay:
				continue
			if job.kind in ["probe","column"] and age>=job.walk+1 and not job.has("observed"):
				var at: Vector2=link.guest_point(id,date)
				job.observed=0
				if job.kind=="probe":
					job.intel=link.siege.Goods.survey(s,north,0)
				for r: R in s.nearby_bodies(at,Vector2.ONE*85):
					if r.cultivation!=null and r.point.distance_to(at)<=85:
						job.observed=maxi(job.observed,r.cultivation.rank)
						if job.kind=="probe" and (r.paid_guard or r.office==&"lord"):
							job.intel.guards+=1
				link.campaign.counts.reached+=1
			if job.kind in ["raid","ward"]:
				var index := int(job.kind=="ward")
				contribute(sites[index][1],north.land.sites[p.home].name,p.cultivation.rank)
			if job.kind in ["scout","raid"]:
				for r: R in s.nearby_bodies(link.RUIN,Vector2.ONE*22):
					if r.cultivation!=null and r.point.distance_to(link.RUIN)<=18 and F.clear_path(s,link.guest_point(id,date),r.point):
						job.threat=maxi(job.threat,r.cultivation.rank)
	for i in 2:
		if not war and ends[i].region>=0:
			transfer(i,FREE,-1,date)
		var had_post: bool=posts[i]
		contest(i,sites[i],date)
		if posts[i] and not had_post:
			sim.record_world_event("%s возводит заставу · %s"%[ends[i].owner,"Уединённая поляна" if i==0 else "Руины дворца"])
		if changes.size()>before:
			sim.record_world_event("%s · контроль — %s"%["Уединённая поляна" if i==0 else "Руины дворца",ends[i].owner])
			before=changes.size()

func save_state() -> Dictionary:
	return {"ends":ends.duplicate(true),"changes":changes.duplicate(true),"next":next,"posts":posts.duplicate(),"built":built.duplicate(),"staffed":staffed.duplicate()}

func restore(data: Variant) -> bool:
	if not data is Dictionary or not data.get("ends") is Array or data.ends.size()!=2 or not data.get("changes") is Array or not data.get("next") is float or not is_finite(data.next):
		return false
	for seal in data.ends:
		if not seal is Dictionary:
			return false
		for k in STATE:
			if typeof(seal.get(k))!=typeof(STATE[k]):
				return false
		if seal.region not in [-1,0,1] or not is_finite(seal.since) or not is_finite(seal.last) or not is_finite(seal.started):
			return false
	var owners := [FREE,FREE]
	for entry in data.changes:
		if not entry is Array or entry.size()!=5 or not entry[0] is float or entry[1] not in [0,1] or not entry[3] is String or entry[4] not in [-1,0,1] or entry[2]!=owners[entry[1]]:
			return false
		owners[entry[1]]=entry[3]
	if owners!=[data.ends[0].owner,data.ends[1].owner]:
		return false
	for key in ["posts","built","staffed"]:
		if not data.get(key) is Array or data[key].size()!=2:
			return false
	for i in 2:
		if not data.posts[i] is bool or (data.posts[i] and data.ends[i].region<0) or not data.built[i] is int or data.built[i]<0 or not data.staffed[i] is float or not is_finite(data.staffed[i]):
			return false
	posts=data.posts.duplicate()
	built=data.built.duplicate()
	staffed=data.staffed.duplicate()
	ends=data.ends.duplicate(true)
	changes=data.changes.duplicate(true)
	next=data.next
	return true
