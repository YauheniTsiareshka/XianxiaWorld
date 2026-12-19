extends RefCounted

const R = preload("res://town_resident.gd")
const Town = preload("res://region17_town.gd")
const F = preload("res://regional_factions.gd")
const Sense = preload("res://spirit_sense.gd")
const WATCH := &"border_watch"
const SWEEP := &"border_sweep"
const ENVOY := &"border_envoy"
const BACK := &"border_back"
const EVAC := &"shelter"
const DEFEND := &"defend_vault"
const TASKS := [WATCH,SWEEP,ENVOY,BACK,EVAC,DEFEND]
var city_alert := 0.0
const RING := Town.ANCIENT_RING
const REWARD := 150
const AVOID := 23.0
var reports := []
var confirmed := []
var wanted := {}
var duty := {}
var alert := 0.0
var retry := 0.0
var petition := 0.0
var next := 0.0
var survey := 0.0
var counts := {"promotions":0,"joint":0,"coalition":0,"rest":0,"patrols":0,"scout_reports":0,"reinforced":0,"witnessed":0,"rumours":0,"reported":0,"anonymous":0,"warnings":0,"alarms":0,
	"guards":0,"posted":0,"requests":0,"accepted":0,"disciples":0,"sweeps":0,"repelled":0,
	"watch_losses":0,"defender_kills":0,"bounties":0,"paid":0,"refunded":0,"detours":0,"delays":0,"rerouted":0}
var loot := preload("res://border_loot.gd").new()

func incident(s,nid: int,point: Vector2,offender: Vector2,cover: int) -> void:
	var witnesses := []
	for p: R in s.nearby_bodies(point,Vector2.ONE*36):
		if p.room>=0 or p.role=="Бандит" or not F.clear_path(s,p.point,offender):
			continue
		if not Sense.detects(p.cultivation,p.point,offender,cover) and (cover>0 or p.point.distance_to(offender)>32):
			continue
		witnesses.append(s.all_people.find(p))
		warn(s,p)
	if not witnesses.is_empty():
		counts.witnessed+=1
	reports.append({"point":point,"time":s.now,"suspect":nid,"known":witnesses,"heard":[]})

func warn(s,p: R) -> void:
	if p.ring_warning<=s.now:
		counts.warnings+=1
	p.ring_warning=s.now+5*s.DAY
	if p.path_index<p.path.size() and p.point.distance_to(RING)<160:
		var rest := p.path.slice(p.path_index)
		var changed := avoid(p,rest,s.now)
		if changed!=rest:
			p.path=changed
			p.path_index=0

# Only the named witnesses and people they speak to can identify a culprit.
# A later passer-by finding a victim can report danger, never a name.
func spread(sim,north,item: Dictionary) -> bool:
	var s=sim.society
	if s.now-item.time>5*s.DAY:
		return true
	if item.heard.is_empty() and item.known.is_empty():
		for p: R in s.nearby_bodies(item.point,Vector2.ONE*12):
			if p.role!="Бандит" and p.room<0 and F.clear_path(s,p.point,item.point):
				item.heard.append(s.all_people.find(p))
				warn(s,p)
	for group in [item.known,item.heard]:
		var named: bool=group==item.known and not item.known.is_empty()
		for id in group.duplicate():
			var p: R=s.all_people[id]
			if not p.alive:
				group.erase(id)
				continue
			if s.town.city_at(p.point)==0 and s.office_holder(0,&"lord")!=null:
				confirm(sim,north,item.suspect if named else -1,p)
				return true
			if group.size()>=12 or p.point.distance_to(RING)>400:
				continue
			for q: R in s.nearby_bodies(p.point,Vector2.ONE*10,p):
				if q.room!=p.room or q.role=="Бандит" or q.point.distance_to(p.point)>10 or not F.clear_path(s,q.point,p.point):
					continue
				var other: int=s.all_people.find(q)
				if not group.has(other):
					group.append(other)
					counts.rumours+=1
					warn(s,q)
					break
	return false

func confirm(sim,north,nid: int,p: R) -> void:
	var s=sim.society
	counts.reported+=1
	confirmed.append(s.now)
	if nid<0:
		counts.anonymous+=1
	elif not wanted.has(nid) and north.people[nid].life.death_day<0 and s.treasuries[0]>=REWARD+2*s.GUARD_WAGE*s.guard_count(0):
		s.treasuries[0]-=REWARD
		wanted[nid]=REWARD
		counts.bounties+=1
		sim.record_world_event("%s передаёт весть об убийстве. Белый Журавль назначает %d серебра за голову %s."%[p.person_name,REWARD,north.people[nid].name])
	if confirmed.size()>=2:
		if alert<=s.now:
			counts.alarms+=1
			sim.record_world_event("Лорд Белого Журавля объявляет тревогу у древней формации.")
		alert=s.now+8*s.DAY

func reward(sim,nid: int,id: int) -> void:
	var s=sim.society
	if id>=0 and s.all_people[id].task in [WATCH,SWEEP]:
		counts.defender_kills+=1
	if not wanted.has(nid):
		return
	var prize: int=wanted[nid]
	wanted.erase(nid)
	if id<0:
		sim.silver+=prize
	else:
		s.all_people[id].silver+=prize
	counts.paid+=1
	sim.record_world_event("Награда Белого Журавля · %s получает %d серебра."%["Герой" if id<0 else s.all_people[id].person_name,prize])

func avoid(p: R,path: PackedVector2Array,now: float) -> PackedVector2Array:
	if p.ring_warning<=now or p.task in [WATCH,SWEEP] or (p.paid_guard and p.task!=ENVOY) or p.rival!=null or path.is_empty():
		return path
	var result := PackedVector2Array()
	var a := p.point
	for i in path.size():
		var b := path[i]
		if i<path.size()-1 and b.distance_to(RING)<AVOID and a.distance_to(RING)>=AVOID and path[-1].distance_to(RING)>=AVOID:
			continue
		var nearest := Geometry2D.get_closest_point_to_segment(RING,a,b)
		if nearest.distance_to(RING)<AVOID and a.distance_to(RING)>=AVOID and b.distance_to(RING)>=AVOID:
			var start := (a-RING).angle()
			var arc := angle_difference(start,(b-RING).angle())
			var steps := maxi(1,ceili(absf(arc)/(PI/4)))
			for step in steps+1:
				result.append(RING+Vector2.from_angle(start+arc*step/steps)*(AVOID+3))
			counts.detours+=1
		result.append(b)
		a=b
	return result

func summon_lord(sim) -> void:
	var s=sim.society
	var lord: R=s.office_holder(0,&"lord")
	if lord==null or lord==sim.crossing.speaker or lord.task not in [&"",&"idle"] or lord.mountain_id>=0 or lord.rival!=null or lord.home_room<0:
		return
	if lord.cultivation==null or lord.cultivation.injured or lord.cultivation.breaking_through() or s.town.city_at(lord.point)!=0:
		return
	var door: Vector2=s.town.buildings[lord.home_room].foot
	var post := door+Vector2.DOWN*3
	var id: int=s.all_people.find(lord)
	duty[id]={"role":DEFEND,"post":post,"until":float(s.now+s.DAY),"arrived":false,"danger":false,"old":lord.task,"managed":lord.managed}
	lord.managed=true
	lord.task=DEFEND
	lord.meditating=false
	lord.activity="Защищает казну Белого Журавля"
	if lord.room==lord.home_room:
		s.set_route(lord,PackedVector2Array([door+Vector2.UP,door+Vector2.DOWN,post]))
	else:
		s.route_to(lord,post,0)
	sim.crossing.siege.events.append([sim.elapsed/sim.SECONDS_PER_DAY,"lord",0,id,lord.person_name])
	sim.record_world_event(lord.person_name+" выходит на защиту Белого Журавля.")

func defend(s,p: R,d: Dictionary,war: bool,id: int) -> void:
	var door: Vector2=s.town.buildings[p.home_room].foot
	var home: Vector2=s.office_position(p.home_room)
	var returning: bool=not war or city_alert<=s.now or p.injury().severity!=0
	if returning and (p.point.distance_to(home)<0.6 or s.now>d.until+s.DAY):
		p.managed=d.managed
		p.task=d.old
		s.set_route(p,PackedVector2Array())
		p.activity="Возвращается к управлению городом"
		duty.erase(id)
		return
	if returning and not d.arrived:
		d.arrived=true
		d.until=s.now+s.DAY
		p.activity="Возвращается в резиденцию"
		s.set_route(p,PackedVector2Array([door+Vector2.DOWN,door+Vector2.UP,home]))
	elif not returning and d.arrived:
		d.arrived=false
		s.set_route(p,PackedVector2Array([door+Vector2.DOWN,d.post]))

func evacuate(sim) -> int:
	var s=sim.society
	var moved := 0
	for p: R in s.living:
		if p==sim.crossing.speaker or (p.cultivation!=null and p.cultivation.rank>=11) or not s.free_for_trade(p,0) or p.on_trip or p.admission.pending() or s.transport.tickets.has(p):
			continue
		var point: Vector2=s.nearest_walkable(0,Town.NORTH_GATE+Vector2(22+moved%7,32+moved%13))
		var id: int=s.all_people.find(p)
		duty[id]={"role":EVAC,"post":point,"until":float(s.now+s.DAY),"arrived":false,"danger":false,"old":p.task,"managed":p.managed}
		p.task=EVAC
		p.managed=true
		p.meditating=false
		p.activity="Укрывается от налёта у восточной стены"
		s.route_to(p,point,0)
		moved+=1
	return moved

func send(s,p: R,job: StringName,post: Vector2) -> void:
	var id: int=s.all_people.find(p)
	duty[id]={"role":job,"post":post,"until":s.now+32*s.DAY,"arrived":false,"danger":false}
	p.task=job
	p.meditating=false
	p.managed=true
	p.activity={WATCH:"Предупреждает путников у северных ворот",SWEEP:"Защищает формацию от северян",ENVOY:"Просит секту защитить формацию"}[job]
	s.route_to(p,post,0 if job==WATCH else -1)

func available(s,p: R) -> bool:
	return p.managed and p.mountain_id<0 and not p.on_trip and not p.guard_defending and p.den_order<0 and p.rival==null and p.injury().severity==0 and not p.admission.pending() and not s.campaigns.duty.has(p) and (p.cultivation==null or not p.cultivation.breaking_through())

func allies(s) -> Array:
	var result := []
	for p: R in s.living:
		if p.office!=&"sect_head":
			continue
		var side := F.of(p)
		if Town.Roster.sect(side) and not s.factions.enemies(0,side):
			result.append(side)
	return result

func dispatch(sim) -> void:
	var s=sim.society
	if s.office_holder(0,&"lord")==null:
		return
	var post := true
	var ask: bool=s.now>=petition
	for d in duty.values():
		if d.role==WATCH:
			post=false
		if d.role==ENVOY:
			ask=false
	var guard: R
	var courier: R
	for p: R in s.living:
		if p.home_city!=0 or not available(s,p) or s.town.city_at(p.point)!=0:
			continue
		if p.paid_guard and p.task==&"idle":
			if guard==null or p.point.distance_to(Town.NORTH_GATE)<guard.point.distance_to(Town.NORTH_GATE):
				guard=p
		elif ask and s.free_for_trade(p,0) and not p.oath.serving() and not p.pending_fruit() and not s.band_trade.pending(p):
			if courier==null or p.strength()>courier.strength():
				courier=p
	if post and guard!=null and s.guard_count(0)>1:
		send(s,guard,WATCH,Town.NORTH_GATE+Vector2(4,5))
		counts.guards+=1
	if ask and courier!=null:
		var schools := allies(s)
		if schools.is_empty():
			return
		var side: int=schools[counts.requests%schools.size()]
		send(s,courier,ENVOY,Town.Roster.court(side)+Vector2(4,1))
		sim.record_world_event("Белый Журавль просит защиты у секты · %s · посланник %s."%[F.NAMES[side],courier.person_name])
		counts.requests+=1
		petition=s.now+10*s.DAY

func audience(sim,at: Vector2) -> void:
	for side in allies(sim.society):
		if at.distance_to(Town.Roster.court(side))<=10:
			if expedition(sim,side,true):
				counts.accepted+=1
			return

# A school can reconnoitre without a city petition. A scout must return in
# person before the council can send reinforcements on their report.
func scout(sim) -> void:
	var schools := allies(sim.society)
	if schools.is_empty():
		return
	for i in schools.size():
		var side: int=schools[(counts.patrols+i)%schools.size()]
		if expedition(sim,side,false):
			counts.patrols+=1
			return

static func team_size(fighters: int) -> int:
	return clampi(ceili(fighters/5.0),2,10)

static func ready(p: R) -> bool:
	return p.cultivation!=null and p.cultivation.hp>0 and not p.cultivation.injured and p.cultivation.qi>=0.8*p.cultivation.max_qi()

# Maintain a shared garrison with actual fighters from compatible courts.
func coalition(sim) -> void:
	var s=sim.society
	var pact := []
	var joined := []
	for side in allies(s):
		if pact.any(func(a): return s.factions.enemies(side,a)):
			continue
		pact.append(side)
	for side in pact:
		if expedition(sim,side,true,true):
			joined.append(F.NAMES[side])
	if joined.size()>1:
		counts.joint+=1
		sim.record_world_event("Общий поход к формации · "+", ".join(joined))

func expedition(sim,side: int,alarm: bool,shared:=false) -> bool:
	var s=sim.society
	var court := Town.Roster.court(side)
	var team := []
	var elders := []
	var fighters := 0
	var deployed := 0
	for p: R in s.living:
		if F.of(p)!=side or p.office not in [&"disciple",&"crimson_pupil",&"crimson_scout",&"elder",&"crimson_elder"]:
			continue
		fighters+=1
		if p.task in [SWEEP,BACK]:
			deployed+=1
		if p.task not in [&"sect",&"crimson"] or p.point.distance_to(court)>36 or not available(s,p) or p.pending_fruit():
			continue
		s.settle_practice(p)
		if not ready(p) or p.cultivation.breaking_through():
			counts.rest+=1
			continue
		if shared and p.cultivation.rank<10:
			continue
		if p.office in [&"elder",&"crimson_elder"]:
			elders.append(p)
		elif p.merits==null or p.merits.task<0:
			team.append(p)
	var core: Array=sim.crossing.siege.squads[0].get(side,[])
	team.sort_custom(func(a,b):
		var first: bool=s.all_people.find(a) in core
		var second: bool=s.all_people.find(b) in core
		return first if first!=second else a.strength()>b.strength())
	var assembling: bool=shared and sim.crossing.front.gathering(floori(s.now/s.DAY))
	if alarm and not elders.is_empty():
		elders.sort_custom(func(a,b):return a.strength()>b.strength())
		team=elders.slice(0,2 if assembling else 1)+team
	for trip in sim.crossing.visitors.values():
		if trip.get("school",-1)==side:
			deployed+=1
	var capacity := team_size(fighters) if alarm else 1
	if shared:
		capacity=maxi(capacity,7 if assembling else core.size())
	var count := mini(team.size(),capacity-deployed)
	if count<=0:
		return false
	sim.record_world_event("%s отправляет %s к формации · бойцов %d."%[F.NAMES[side],"подмогу" if alarm else "дозор",count])
	for i in count:
		var p: R=team[i]
		var close := p.cultivation!=null and p.cultivation.rank>=10
		var angle := (i+deployed)*2.399963+side*1.1
		var offset := Vector2.from_angle(angle)*4.0 if close else RING.direction_to(Town.NORTH_GATE).rotated(sin(angle)*0.45)*26
		send(s,p,SWEEP,RING+offset)
		if shared:
			counts.coalition+=1
			duty[s.all_people.find(p)].garrison=true
			p.activity="Идёт на смену к союзной заставе"
		if not alarm:
			p.activity="Разведывает обстановку у формации"
		counts.disciples+=1
	return true

func recall(s,p: R,d: Dictionary) -> void:
	p.task=BACK
	p.activity="Возвращается с дозора"
	d.until=s.now+32*s.DAY
	d.post=Town.Roster.court(F.of(p))+Vector2(3,1) if d.role==SWEEP else Town.NORTH_GATE+Vector2.DOWN*5
	s.route_to(p,d.post,-1 if d.role==SWEEP else 0)

func patrol(sim,war: bool) -> void:
	var s=sim.society
	for id in duty.keys():
		var p: R=s.all_people[id]
		var d: Dictionary=duty[id]
		if not p.alive or p.task not in [d.role,BACK]:
			if war and not p.alive and d.role==SWEEP and Town.Roster.sect(F.of(p)):
				sim.crossing.campaign.overdue.append([floori(s.now/s.DAY)+6,F.of(p)])
			duty.erase(id)
			continue
		if d.role==DEFEND:
			defend(s,p,d,war,id)
			continue
		if d.role==EVAC:
			if not war or city_alert<=s.now:
				p.task=d.old
				p.managed=d.managed
				p.activity="Возвращается из укрытия"
				s.set_route(p,PackedVector2Array())
				duty.erase(id)
			elif p.point.distance_to(d.post)<5.0:
				s.set_route(p,PackedVector2Array())
			continue
		var reached := p.point.distance_to(d.post)<5.0
		if p.task==SWEEP and d.post.distance_to(RING)<5.0 and p.point.distance_to(RING)>4.5:
			reached=false
		if p.task==BACK:
			if reached or s.now>=d.until:
				p.task=(&"crimson" if F.of(p)==F.CRIMSON else &"sect") if d.role==SWEEP else &"idle"
				s.set_route(p,PackedVector2Array())
				if d.role==SWEEP:
					p.meditating=true
				duty.erase(id)
				if war and reached and d.role==SWEEP and d.danger and F.of(p) in allies(s):
					counts.scout_reports+=1
					if expedition(sim,F.of(p),true):
						counts.reinforced+=1
			elif p.path.is_empty():
				s.route_to(p,d.post,-1 if d.role==SWEEP else 0)
			continue
		if d.role==SWEEP and p.point.distance_to(RING)<35:
			if p.ring_warning>s.now or p.hurt_at>s.now-6 or p.strike_at>s.now-6:
				d.danger=true
			if not d.danger:
				for guest in sim.northern_markers(p.point,32,false):
					var veil: int=sim.crossing.border.veil(1,guest.id,sim.provinces[1].people[guest.id].cultivation,s.now)
					if (veil==0 or Sense.detects(p.cultivation,p.point,guest.point,veil)) and F.clear_path(s,p.point,guest.point):
						d.danger=true
						break
		if d.arrived and ((d.role==SWEEP and d.danger and p.point.distance_to(RING)>18) or (d.role==WATCH and alert>s.now)):
			for q: R in s.nearby_bodies(p.point,Vector2.ONE*14,p):
				if q.task not in TASKS and q.ring_warning<=s.now and q.role!="Бандит":
					warn(s,q)
		var exhausted: bool= d.role==SWEEP and p.cultivation!=null and p.cultivation.qi<0.35*p.cultivation.max_qi()
		if not war or exhausted or s.now>=d.until or (d.role==WATCH and not p.paid_guard) or p.injury().severity!=0 or (d.role==SWEEP and s.factions.enemies(0,F.of(p))):
			recall(s,p,d)
		elif reached and not d.arrived:
			if d.role==ENVOY:
				audience(sim,d.post)
				recall(s,p,d)
			else:
				d.arrived=true
				d.until=s.now+(8 if d.get("garrison",false) else (4 if d.role==SWEEP else 2))*s.DAY
				if d.role==SWEEP:
					counts.sweeps+=1
					if p.merits!=null:
						p.merits.earned+=10
						p.merits.balance+=10
				else:
					counts.posted+=1
		elif not reached and p.path.is_empty():
			s.route_to(p,d.post,0 if d.role==WATCH else -1)

func tick(sim,north,war: bool) -> void:
	var s=sim.society
	if war and s.now<next:
		return
	next=s.now+5.0
	for nid in wanted.keys():
		if not war or north.people[nid].life.death_day>=0:
			s.treasuries[0]+=wanted[nid]
			counts.refunded+=1
			wanted.erase(nid)
	if not war:
		reports.clear()
		confirmed.clear()
		alert=0.0
	patrol(sim,war)
	sim.crossing.front.plan(sim,war)
	var campaign=sim.crossing.campaign
	for i in range(campaign.overdue.size()-1,-1,-1):
		var alert_info: Array=campaign.overdue[i]
		if war and alert_info[0]<=s.now/s.DAY:
			campaign.counts.crane_missing+=1
			if alert_info[1] in allies(s):
				expedition(sim,alert_info[1],true)
			campaign.overdue.remove_at(i)
	if war and s.now>=survey and sim.crossing.active():
		survey=s.now+12*s.DAY
		scout(sim)
	while not confirmed.is_empty() and confirmed.front()<s.now-5*s.DAY:
		confirmed.pop_front()
	for i in range(reports.size()-1,-1,-1):
		if spread(sim,north,reports[i]):
			reports.remove_at(i)
	if alert>s.now and s.now>=retry:
		retry=s.now+60
		dispatch(sim)
		for p: R in s.nearby_bodies(Town.NORTH_GATE,Vector2(55,80)):
			if s.town.city_at(p.point)==0 and p.ring_warning<=s.now:
				warn(s,p)

func snapshot() -> Dictionary:
	var row := counts.duplicate()
	row.wanted=wanted.size()
	row.carriers=loot.packs.size()
	row.taken=loot.taken
	row.delivered=loot.delivered
	row.recovered=loot.recovered
	row.imports=loot.imports
	return row

func save_state() -> Dictionary:
	return {"reports":reports.duplicate(true),"confirmed":confirmed.duplicate(),"wanted":wanted.duplicate(),
		"duty":duty.duplicate(true),"alert":alert,"retry":retry,"petition":petition,"next":next,"survey":survey,
		"counts":counts.duplicate(),"loot":loot.save_state()}

func restore(data: Variant,north) -> bool:
	if data is Dictionary and not data.has("survey") and data.get("counts") is Dictionary and data.get("duty") is Dictionary:
		data=data.duplicate(true)
		data.survey=0.0
		data.counts.merge({"patrols":0,"scout_reports":0,"reinforced":0})
		for d in data.duty.values():
			if d is Dictionary:
				d.danger=false
	if not data is Dictionary or not data.get("reports") is Array or not data.get("confirmed") is Array:
		return false
	for k in ["wanted","duty","counts","loot"]:
		if not data.get(k) is Dictionary:
			return false
	for k in ["alert","retry","petition","next","survey"]:
		if not data.get(k) is float or not is_finite(data[k]) or data[k]<0:
			return false
	for k in counts:
		if not data.counts.get(k) is int or data.counts[k]<0:
			return false
	for stamp in data.confirmed:
		if not stamp is float or not is_finite(stamp):
			return false
	for id in data.wanted:
		if not id is int or id<0 or id>=north.people.size() or data.wanted[id]!=REWARD:
			return false
	if data.counts.bounties!=data.wanted.size()+data.counts.paid+data.counts.refunded:
		return false
	for d in data.duty.values():
		if not d is Dictionary or d.get("role") not in [WATCH,SWEEP,ENVOY,EVAC,DEFEND] or not d.get("arrived") is bool or not d.get("danger") is bool:
			return false
		if d.role in [EVAC,DEFEND] and (not d.get("managed") is bool or d.get("old") not in [&"idle",&""]):
			return false
		if not d.get("post") is Vector2 or not d.post.is_finite() or not d.get("until") is float or not is_finite(d.until):
			return false
	for item in data.reports:
		if not item is Dictionary or not item.get("point") is Vector2 or not item.point.is_finite() or not item.get("time") is float or not is_finite(item.time):
			return false
		if not item.get("suspect") is int or item.suspect<0 or item.suspect>=north.people.size() or not item.get("known") is Array or not item.get("heard") is Array:
			return false
	if not loot.restore(data.loot,north):
		return false
	for key in ["reports","confirmed","wanted","duty","counts"]:
		set(key,data[key].duplicate(true))
	for key in ["alert","retry","petition","next","survey"]:
		set(key,data[key])
	return true

func valid(s) -> bool:
	var ids := duty.keys()
	for item in reports:
		ids.append_array(item.known)
		ids.append_array(item.heard)
	for id in ids:
		if not id is int or id<0 or id>=s.all_people.size():
			return false
	for p: R in s.living:
		if p.task in TASKS and not duty.has(s.all_people.find(p)):
			return false
	return true
