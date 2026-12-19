extends RefCounted

# A cursor, not a second copy of the world. The synchronous headless/skip
# path drains the very same operations. A save always drains before capture.
enum Phase { PROVINCES, WILDS, SPIRITS, HOMES, SITES, CROWNS, ROAD, ARRIVALS }
var phase:=Phase.PROVINCES
var date:int
var ids:Array
var index:=0
var cursor:=-1
var visits:=0
var war:=false
var passengers:Array
var town_step:=-1

func _init(sim) -> void:
	date=sim.migration.day+1
	sim.distant.advance(date)
	ids=sim.provinces.keys()

func step(sim) -> bool:
	var m=sim.migration
	if town_step>=0 and town_step<10:
		if town_step==9:sim.society.resettle_waiters()
		else:sim.society.city_task(town_step,date,sim)
		town_step+=1
		return false
	match phase:
		Phase.PROVINCES:
			if index==ids.size():
				m.day=date
				m.bodies.expire(date)
				phase=Phase.WILDS
				ids=m.wilds.keys()
				index=0
				return false
			var id:int=ids[index]
			var area=sim.provinces[id]
			if cursor<0:
				if area.day>=date:
					index+=1
					return false
				visits=area.crossing.south_visits if area.crossing!=null else 0
				war=area.crossing!=null and sim.relations.hostile(m.CRANE,id)
				if area.yin!=null:
					area.yin.roads=m.bodies
					area.yin.freedom.hero_uid=sim.society.families.hero_uid()
					area.yin.freedom.hero_at=sim.hero_point if sim.hero.hp>0 else Vector2.INF
				area.begin_day()
				cursor=0
			elif cursor<area.people.size():
				var stop:=mini(cursor+6,area.people.size())
				while cursor<stop:
					area.advance_person(area.people[cursor])
					cursor+=1
			else:
				area.finish_day(war,sim)
				sim.province_news(area,visits)
				cursor=-1
				index+=1
		Phase.WILDS:
			if index<ids.size():
				m.wilderness_day(sim,ids[index])
				index+=1
			else:
				m.fauna.arrive(sim)
				ids=m.links.keys()
				index=0
				phase=Phase.SPIRITS
		Phase.SPIRITS:
			if index<ids.size():
				m.fauna.region(sim,ids[index])
				index+=1
			else:
				ids=m.housed.keys()
				index=0
				phase=Phase.HOMES
		Phase.HOMES:
			if index==ids.size():
				phase=Phase.SITES
				ids=m.links.keys()
				index=0
				return false
			var id:int=ids[index]
			if cursor<0:
				m.prepare_households(sim,id)
				cursor=m.housed[id].size()
			for i in mini(8,cursor):
				cursor-=1
				m.resident_day(sim,id,cursor)
			if cursor==0:
				index+=1
				cursor=-1
		Phase.SITES:
			if index==ids.size():
				phase=Phase.CROWNS
				return false
			var id:int=ids[index]
			var sites:Array=m.growth.areas[id].villages
			if cursor<0:
				m.growth.prepare(sim,m,id)
				cursor=0
			elif cursor<sites.size():
				m.growth.work(sim,m,id,sites[cursor],date)
				cursor+=1
			else:
				m.local_politics(sim,id)
				cursor=-1
				index+=1
		Phase.CROWNS:
			m.crowns.daily(sim)
			passengers=m.road
			var incoming:Array[Dictionary]=[]
			m.road=incoming
			phase=Phase.ROAD
			index=0
		Phase.ROAD:
			var stop:=mini(index+4,passengers.size())
			while index<stop:
				var p:Dictionary=passengers[index]
				index+=1
				if not m.Traveller.age(p,date):
					var origin:int=p.path[-2]
					m.release_companions(sim,origin,p,m.centers[origin]*1000.0)
					continue
				if p.due<=date:
					m.encounter_passenger(sim,p)
					m.arrive(sim,p)
				else:m.road.append(p)
			if index==passengers.size():phase=Phase.ARRIVALS
		Phase.ARRIVALS:
			if town_step<0:
				m.land_passengers(sim)
				return true
			if town_step==10:m.land_passengers(sim)
			elif town_step==11:sim.society.receive_ferry(date,sim)
			elif town_step<12+sim.town.city_areas.size():sim.society.city_accounts(town_step-12,date)
			else:
				sim.society.finish_city_day(date)
				return true
			town_step+=1
	return false
