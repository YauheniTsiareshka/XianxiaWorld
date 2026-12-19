extends SceneTree

const Generator=preload("res://world_generator.gd")
const Sim=preload("res://world_simulation.gd")
var w := Sim.new()
var failed := false

func check(ok: bool,reason: String) -> void:
	if not ok:
		failed=true
		printerr("FAIL: ",reason)

func _initialize() -> void:
	w.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var initial := w.save_state()
	player()
	for role in ["envoy","trade"]:
		check(w.restore_state(initial),"reset for ambush")
		robbery(role)
	check(w.restore_state(initial),"reset for trade")
	missions()
	check(w.restore_state(initial),"reset for council")
	cycle()
	check(w.restore_state(initial),"reset for peaceful travellers")
	travel()
	if not failed:
		print("PASS: diplomacy, cooling off, territorial claim, stone barter, loss of a convoy, death of an envoy and a second peace")
	quit(int(failed))

func travel() -> void:
	var link=w.crossing
	var north=w.provinces[1]
	link.repair("Герой",0)
	link.control.transfer(0,north.land.sites[3].name,1,0.0)
	link.control.posts[0]=true
	link.siege.settlement.conclude_peace(w)
	var restored := false
	var seen := {}
	for day in range(1,56):
		north.advance(day,false)
		for step in 4:
			w.elapsed=(day+step/4.0)*w.SECONDS_PER_DAY
			link.siege.clock=w.elapsed/w.SECONDS_PER_DAY
			if link.siege.settlement.update(w,north):
				break
			for id in link.passages:
				var route: Dictionary=link.passages[id]
				if route.get("delegation")=="trade" and not restored:
					var copy=Sim.Province.new(north.land,day)
					check(copy.restore(bytes_to_var(var_to_bytes(north.save_state()))) and copy.crossing.passages[id]==route,"save merchant and physical cargo")
					restored=true
				if route.has("heard"):
					seen[route.delegation]=true
		if w.relations.hostile(17,1):
			break
	check(seen.has("envoy") and seen.has("trade") and restored,"both missions arrived in person")
	check(w.relations.hostile(17,1),"travellers can trigger a real declaration")
	check(link.siege.events.filter(func(e):return e[1]=="war").size()==1,"only one declaration per war")

func clock(day: int) -> void:
	w.elapsed=day*w.SECONDS_PER_DAY
	w.crossing.siege.clock=float(day)

func player() -> void:
	var link=w.crossing
	var north=w.provinces[1]
	var s=w.society
	var d=link.siege.settlement.disputes
	w.hero=Sim.Cultivation.new(21,1.0,false)
	w.silver=3000
	w.hero_point=w.town.portals[0]
	s.factions.hero=0
	var rule=s.factions.rule
	rule.act(w,"lead/0")
	rule.act(w,"region_peace/1")
	d.incident(w,"raid",55,"Тестовый караван")
	rule.act(w,"region_war/1")
	check(not w.relations.hostile(17,1),"no immediate declaration")
	clock(7)
	check(rule.options(w).any(func(item):return item.id=="region_war/1"),"ruler can respond")
	check(not d.tick(w,north,true),"one robbery does not automatically restart the war")
	rule.act(w,"region_war/1")
	check(w.relations.hostile(17,1) and d.grievances.is_empty(),"player declares with cause")
	rule.act(w,"region_peace/1")
	clock(17)
	rule.act(w,"region_war/1")
	check(not w.relations.hostile(17,1),"no reusing old dispute")
	d.incident(w,"stones",30,"Отказ")
	clock(47)
	d.tick(w,north,true)
	check(not d.can_declare(47) and d.pressure()==0,"stale incident expired")

func civilian() -> int:
	for p in w.provinces[1].people:
		if p.home==w.crossing.GATES and p.role=="Житель":
			return p.id
	return -1

func robbery(role: String) -> void:
	var link=w.crossing
	var north=w.provinces[1]
	var t=link.siege.settlement
	t.conclude_peace(w)
	var id := civilian()
	var p=north.people[id]
	var at: Vector2=link.RUIN
	var bandit=w.society.new_traveler(at+Vector2.RIGHT)
	bandit.role="Бандит"
	bandit.cultivation=Sim.Cultivation.new(30)
	bandit.room=-1
	w.society.add_person(bandit)
	var route := {"delegation":role,"ingot":int(role=="trade")}
	link.explorers[id]=0
	link.border.enter(1,id)
	p.cultivation.hp=1.0
	p.cultivation.qi=0.0
	t.disputes.ambush(w,north,id,route,at)
	if role=="envoy":
		check(p.life.death_day>=0 and t.disputes.pressure()==80,"actual murder recorded")
		clock(7)
		check(t.update(w,north),"severe incident after truce")
	else:
		check(bandit.wares[0]==1 and route.ingot==0 and t.disputes.pressure()==55,"physical robbery")
		check(p.life.death_day<0,"robbery does not kill carrier")

func missions() -> void:
	var link=w.crossing
	var north=w.provinces[1]
	var t=link.siege.settlement
	var d=t.disputes
	t.conclude_peace(w)
	var id := civilian()
	var p=north.people[id]
	var acc=north.accounts[p.home]
	acc.crafted[0]=2
	var route := {}
	d.next_envoy=10
	d.assign(north,id,2,route)
	check(route.get("ingot")==1 and acc.crafted[0]==1,"cargo deducted")
	var market: PackedInt32Array=w.society.specialties.stock[0]
	market[0]=0
	market[1]=0
	d.audience(w,north,p,route)
	check(d.pressure()==30 and route.ingot==1,"scarce stones")
	d.deliver(north,id,route)
	check(acc.crafted[0]==2,"unsold goods returned")
	market[1]=2
	route={}
	d.assign(north,id,7,route)
	d.audience(w,north,p,route)
	check(market[1]==0 and market[0]==1 and route.stones==2 and d.pressure()==15,"exchange cools dispute")
	d.deliver(north,id,route)
	check(acc.crafted[1]==2 and acc.crafted[0]==1,"barter credited at home")
	d.audience(w,north,p,{"delegation":"envoy"})
	check(d.pressure()==0,"mediation")

func cycle() -> void:
	var link=w.crossing
	var north=w.provinces[1]
	var t=link.siege.settlement
	link.repair("Герой",0)
	link.border.losses=[53,62]
	link.border.stats.deaths=115
	clock(64)
	link.control.transfer(0,north.land.sites[3].name,1,63.0)
	link.control.posts[0]=true
	t.conclude_peace(w)
	var d=t.disputes
	check(not d.claim.is_empty(),"foreign post raises claim")
	var p=north.people[civilian()]
	clock(70)
	d.audience(w,north,p,{"delegation":"envoy"})
	check(not t.update(w,north),"one claim insufficient")
	var fresh=t.get_script().new()
	check(fresh.restore(bytes_to_var(var_to_bytes(t.save_state())),north,70.0) and fresh.disputes.pressure()==45,"load negotiations")
	clock(80)
	d.audience(w,north,p,{"delegation":"envoy"})
	check(t.update(w,north) and w.relations.hostile(17,1),"unresolved claims restart war")
	clock(81)
	check(t.update(w,north) and t.council<0,"old casualties ignored")
	link.border.losses=[103,112]
	clock(100)
	check(t.update(w,north) and t.council==100,"new war losses count")
	clock(103)
	check(not t.update(w,north) and d.claim.is_empty(),"second peace with no old claims")
