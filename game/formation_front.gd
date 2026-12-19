extends RefCounted

const F = preload("res://regional_factions.gd")
const R = preload("res://town_resident.gd")
const Town = preload("res://region17_town.gd")
const STATS := {"sorties":0,"scouts":0,"reports":0,"columns":0,"reached":0,"blocked":0}
var stats := STATS.duplicate()
var relief := 0
var intel_until := -1
var threat := 0
var intel := {}
const ASSEMBLY_DAYS := 5
const REPORT_LIFE := 18

func gathering(day: int) -> bool:
	return intel_until>=day and day<intel_until-REPORT_LIFE+ASSEMBLY_DAYS

func plan(sim,war: bool) -> void:
	var link=sim.crossing
	var s=sim.society
	var response=link.border.response
	var day := floori(sim.elapsed/sim.SECONDS_PER_DAY)
	if not war:
		intel_until=-1
		return
	if not link.active():
		return
	if not link.siege.settlement.occupied[1].is_empty():
		intel_until=-1
	if day>=relief:
		relief=day+2
		response.coalition(sim)
	var home: Dictionary=link.control.ends[0]
	if home.region!=0 or home.contested or day<link.campaign.crane_day or response.duty.size()<2:
		return
	var team := []
	for id in response.duty:
		var job: Dictionary=response.duty[id]
		var p: R=s.all_people[id]
		if p.task!=response.SWEEP or not job.arrived or p.point.distance_to(link.RUIN)>link.REACH or p.cultivation==null or p.cultivation.rank<10 or not response.ready(p) or p==link.speaker:
			continue
		if p.strike_at>s.now-30 or p.hurt_at>s.now-30 or p.cultivation.breaking_through():
			continue
		team.append(id)
	if gathering(day):
		var wanted: int=link.siege.force_size(intel,threat,6)
		for id in team:
			var post: Dictionary=response.duty[id]
			post.until=maxf(post.until,(intel_until-REPORT_LIFE+ASSEMBLY_DAYS+1)*s.DAY)
		if team.size()<wanted+1:
			return
	if team.size()<2:
		return
	team.sort_custom(func(a,b): return s.all_people[a].strength()>s.all_people[b].strength())
	# Keep permanent comrades together when they are on the same watch.
	var leader: R=s.all_people[team[0]]
	var unit: Array=link.siege.squads[0].get(F.of(leader),[])
	if team[0] in unit:
		team=team.filter(func(id):return id in unit)+team.filter(func(id):return id not in unit)
	var goal := "hold"
	var size := mini(team.size()-1,2)
	if intel_until>=day or (link.siege.settlement.occupied[1].is_empty() and link.control.ends[1].region==0 and not link.control.ends[1].contested):
		if intel_until>=day:
			goal="column"
			size=link.siege.force_size(intel,threat,team.size()-1)
			if size==0:
				if not link.siege.worth_attacking(intel):
					intel_until=-1
				return
		else:
			goal="scout"
			size=1
			for trip in link.visitors.values():
				if trip.get("mission","")=="scout":
					return
	var sent := 0
	for id in team.slice(0,size):
		var p: R=s.all_people[id]
		if not link.invade(sim,p,id,F.of(p),goal):
			break
		response.duty.erase(id)
		sent+=1
	if sent==0:
		return
	stats.sorties+=1
	link.campaign.crane_day=day+3
	if goal=="scout":
		stats.scouts+=1
	if goal=="column":
		link.siege.deploy(0,sim.elapsed/sim.SECONDS_PER_DAY,link.visitors,team.slice(0,sent),intel)
		stats.columns+=1
		intel_until=-1

# Scouts observe the approaches, then carry their observations back to court.
# The same clock drives the outbound leg, time at the target, and withdrawal.
static func leg(age: float) -> float:
	return clampf(minf(age,3.0-age),0.0,1.0)

func travel(sim,id: int,trip: Dictionary,p: R,withdraw: bool) -> bool:
	var link=sim.crossing
	if trip.get("mission","hold")=="hold":
		return false
	var age: float=sim.elapsed/sim.SECONDS_PER_DAY-trip.start
	if withdraw and not trip.has("turn"):
		trip.turn=age
	var wave: int=trip.get("wave",0)
	var distance: float=link.siege.progress(age,wave)
	if trip.has("turn"):
		distance=maxf(0.0,link.siege.progress(trip.turn,wave)-(age-trip.turn))
	var scout: bool=trip.mission=="scout"
	var target: Vector2=sim.provinces[1].land.sites[link.GATES].point
	var pos: Vector2=link.siege.march_city(distance,link.palace,link.north_gate,target,scout)+Vector2.from_angle(id*2.4)*2.0
	link.set_location(sim.society,p,pos)
	if distance>=1.0 and not trip.has("observed"):
		trip.observed=0
		var north=sim.provinces[1]
		if scout:
			trip.intel=link.siege.Goods.survey(sim.society,north,1)
		for local in north.people:
			if local.life.death_day<0 and north.position(local,sim.elapsed/sim.SECONDS_PER_DAY).distance_to(pos)<85:
				trip.observed=maxi(trip.observed,local.cultivation.rank)
				if scout and local.role in ["Стражник","Лорд"]:
					trip.intel.guards+=1
		stats.reached+=1
	return distance>0.0 or (age<3 and not withdraw)

func report(trip: Dictionary,day: int) -> void:
	if trip.get("mission","")=="scout" and trip.has("observed"):
		stats.reports+=1
		intel_until=day+REPORT_LIFE
		relief=day
		threat=trip.observed
		intel=trip.get("intel",{}).duplicate(true)

func save_state() -> Dictionary:
	return {"stats":stats.duplicate(),"relief":relief,"intel_until":intel_until,"threat":threat,"intel":intel.duplicate(true)}

func restore(data: Variant) -> bool:
	if not data is Dictionary or not data.get("stats") is Dictionary:
		return false
	for key in STATS:
		if not data.stats.get(key) is int or data.stats[key]<0:
			return false
	for name in ["relief","intel_until","threat"]:
		if not data.get(name) is int:
			return false
		set(name,data[name])
	if not preload("res://city_siege.gd").valid_report(data.get("intel",{})):
		return false
	intel=data.get("intel",{}).duplicate(true)
	stats=data.stats.duplicate()
	return true
