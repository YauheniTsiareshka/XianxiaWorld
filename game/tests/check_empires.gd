extends "res://tests/check_domains.gd"

const Overview=preload("res://regional_overview.gd")

func city(area:int) -> Dictionary:
	var v:=seed_site(area)
	v.city=1
	v.lord=v.members[0].key
	v.paid=4
	v.guard=6
	v.treasury=130
	v.capital=22
	v.realm="Владение «%s»"%v.name
	sim.migration.realms.stats.capitals+=1
	return v

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var m:=sim.migration
	var c:=m.crowns
	m.day=5
	var village:=seed_site(1)
	for i in 12:m.gangs.join(m,1,m.passenger(1,1))
	var groups:Array=m.bands[1]
	var g:Dictionary=groups[0]
	g.wins=2
	g.labour=100
	g.supplies=80
	m.domains.forge(sim,1,g,m.day)
	g.wall=1
	g.tithe=10
	for i in 2:m.gangs.join(m,1,m.passenger(1,5))
	m.gangs.elect(g)
	m.domains.take(sim,1,g,village,5)
	m.day=18
	m.realms.daily(sim,1,groups)
	var capital:Dictionary=m.growth.areas[1].villages[1]
	for i in 22:m.growth.admit(capital,m.passenger(1,18))
	capital.paid=6
	capital.guard=10
	capital.treasury=250
	var north:=city(1)
	var border:=city(7)
	var seat:=c.key(1,1)
	var a:=c.key(1,2)
	var b:=c.key(7,0)
	m.day=41
	# Keep the village at peace while the test fast-forwards to the city war.
	m.realms.peace[1]=100
	m.realms.territory(sim,1,m.growth.areas[1].villages,41)
	check(capital.capital==41 and capital.lord==g.leader,"former leader still holds the capital")
	c.register(m,1,1)
	c.register(m,1,2)
	c.register(m,7,0)
	var court:Dictionary=c.courts[seat]
	c.recognition(sim,seat)
	check(court.outlaw and court.refused.size()==2,"neighbours initially reject a former gang leader")
	capital.sold=120
	m.day=62
	c.register(m,1,1)
	c.recognition(sim,seat)
	check(court.recognized.size()==2 and court.legitimacy>=50,"trade and tenure restore legitimacy")
	c.bind_city(sim,a,seat,false)
	var money:int=north.treasury+capital.treasury
	var old:int=north.treasury
	m.day=65
	c.fealty(sim,a)
	check(north.treasury==old-c.TRIBUTE and money==north.treasury+capital.treasury and c.united(1,1,2),"vassal pays from actual treasury")
	c.coronations(sim)
	check(c.reigns.is_empty(),"two capitals are insufficient")
	var previous:int=border.lord
	c.offensives[seat]={"target":b,"leader":capital.lord,"due":m.day+2,"power":c.power(m,seat)}
	c.stats.attacks+=1
	border.guard=0
	border.paid=0
	border.treasury=36
	var saved:=m.save_state()
	var loaded:=Sim.Migration.new()
	loaded.setup(sim.region_layout,sim.terrain.coast,sim.distant)
	check(loaded.restore(saved,m.day) and loaded.save_state()==saved,"army in transit restores")
	m.day+=2
	c.resolve(sim,seat)
	check(c.stats.annexations==1 and border.lord!=previous and c.root(b)==seat and border.members.size()==24,"annexation replaces lord without duplicating residents")
	c.coronations(sim)
	c.coronations(sim)
	check(c.stats.empires==1 and c.stats.outlaw_crowns==1 and c.reigns.size()==1,"only one coronation for former outlaw")
	var overview:=Overview.new()
	root.add_child(overview)
	overview.show_region(sim,7)
	check(overview.report.text.contains("император") and overview.report.text.contains("Завоёванный город"),"subject sees emperor")
	overview.queue_free()
	await process_frame
	saved=m.save_state()
	check(loaded.restore(saved,m.day) and loaded.save_state()==saved,"imperial title persists")
	saved.crowns.courts[seat].liege=b
	saved.crowns.courts[seat].bond="oath"
	saved.crowns.courts[seat].crown=0
	check(not loaded.restore(saved,m.day),"cyclic allegiance rejected")
	capital.lord=capital.members[15].key
	c.register(m,1,1)
	c.coronations(sim)
	check(c.stats.successions==1 and not court.outlaw and c.stats.outlaw_crowns==1,"legitimate successor does not inherit criminal background")
	c.courts[b].cool=0
	m.day=70+b%5
	court.exposed=m.day+20
	c.fealty(sim,b)
	c.coronations(sim)
	check(not court.crown and c.stats.collapses==1 and c.root(b)==b,"exposed liege loses a subject and crown")
	capital.lord=g.leader
	c.register(m,1,1)
	border.treasury=80
	border.paid=3
	c.trace(m,g.id,4)
	c.investigate(sim,seat)
	check(court.investigator==b and border.treasury==72,"foreign investigation has a real cost")
	m.day+=4
	c.investigate(sim,seat)
	check(c.stats.exposures==1 and court.exposed>m.day and court.recognized.is_empty(),"evidence damages reputation and recognition")
	if not failed:print("PASS: legitimacy, investigation, oath, conquest, bandit emperor, succession, secession, UI, save")
	quit(int(failed))
