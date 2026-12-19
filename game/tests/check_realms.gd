extends "res://tests/check_domains.gd"

const CharterPanel=preload("res://path_panel.gd")

func run() -> void:
	var world: Dictionary=JSON.parse_string(JSON.stringify(Generator.generate(41723)))
	crane_proclamation(world)
	for office in ["city","school"]:
		await hero_foundation(world,office)
	sim=Sim.new()
	sim.load_map(world)
	var m:=sim.migration
	var r:=m.realms
	var sites:Array=m.growth.areas[1].villages
	var first:=seed_site(1)
	var village:=seed_site(1)
	var second:=seed_site(1)
	first.city=11
	first.lord=first.members[0].key
	first.master=first.members[1].key
	first.sect="Школа"
	for p in first.members.slice(2,8):p.student=true
	first.treasury=250
	first.paid=6
	first.guard=10
	second.city=1
	second.lord=second.members[0].key
	second.paid=6
	second.guard=9
	second.treasury=200
	for i in 12:
		var p:=m.passenger(1,1)
		m.growth.admit(first,p)
	m.day=21
	r.territory(sim,1,sites,m.day)
	check(village.patron>0,"independent village receives protection")
	village.patron=1
	village.claimed=12
	m.day=31
	r.territory(sim,1,sites,m.day)
	check(first.capital==31 and Domains.capacity(first)==48 and r.stats.capitals==1,"capital expansion")
	check(r.wars.has(1) and second.treasury==176,"territorial war funded")
	first.guard=1
	first.paid=0
	m.day=35
	r.territory(sim,1,sites,m.day)
	check(not r.wars.has(1) and village.patron==3 and r.stats.conquests==1,"successful conquest")
	first.paid=6
	first.guard=10
	for i in 12:m.gangs.join(m,1,m.passenger(1,35))
	var groups:Array=m.bands[1]
	var g:Dictionary=groups[0]
	g.wins=2
	g.labour=100
	g.supplies=80
	m.domains.forge(sim,1,g,m.day)
	m.day=40
	r.daily(sim,1,groups)
	check(g.wall==1,"paid for the first wall")
	m.gangs.join(m,1,m.passenger(1,40))
	check(g.members.size()==13 and r.stats.recruits==1,"recruited above the camp limit")
	m.day=45
	m.domains.take(sim,1,g,village,m.day)
	r.campaign(sim,1,sites,groups,m.day)
	check(r.scouts.has(1) and r.sieges.is_empty(),"scouts go first")
	var recon:=m.save_state()
	var resumed:=Sim.Migration.new()
	resumed.setup(sim.region_layout,sim.terrain.coast,sim.distant)
	check(resumed.restore(recon,m.day) and resumed.save_state()==recon,"reconnaissance reload")
	g.supplies=0
	m.day=r.scouts[1].due
	r.campaign(sim,1,sites,groups,m.day)
	check(r.sieges.has(1) and r.scouts.is_empty(),"joint expedition")
	# Resolve two alternative defences from the same saved expedition.
	var marching:=m.save_state()
	for cancel in [false,true]:
		var alternate:=Sim.Migration.new()
		alternate.setup(sim.region_layout,sim.terrain.coast,sim.distant)
		check(alternate.restore(marching,m.day),"expedition in progress reload")
		sim.migration=alternate
		var copy:=alternate.realms
		var force:Array=alternate.bands[1]
		var towns:Array=alternate.growth.areas[1].villages
		alternate.day=copy.sieges[1].due
		if cancel:towns[0].master=0
		else:
			towns[0].paid=3
			force[0].wall=3
			force[0].arms=13
			copy.sieges[1].power=10
		copy.campaign(sim,1,towns,force,alternate.day)
		check(copy.sieges.is_empty() and force[0].fort>0,"defenders keep their fortress")
		if cancel:check(copy.stats.cancelled==1,"lost support cancels expedition")
		else:check(copy.stats.repelled==1 and force[0].wall==2,"failed expedition damages a wall")
		sim.migration=m
	m.day=r.sieges[1].due
	r.campaign(sim,1,sites,groups,m.day)
	check(not g.fort and g.ruins==m.day and not village.owner and r.stats.victories==1 and not g.arms,"fort demolished and garrison withdrawn")
	m.domains.forge(sim,1,g,m.day)
	check(g.fort==0,"cannot instantly rebuild")
	m.day+=31
	g.labour=100
	g.supplies=80
	m.domains.forge(sim,1,g,m.day)
	g.wall=2
	g.tithe=10
	for i in maxi(1,14-g.members.size()):m.gangs.join(m,1,m.passenger(1,m.day))
	m.domains.take(sim,1,g,village,m.day)
	var leader:int=g.leader
	var n:int=g.members.size()
	m.day+=13
	r.daily(sim,1,groups)
	var former:Dictionary=sites.back()
	check(r.stats.lords==1 and former.lord==leader and former.members.size()==n and groups.is_empty(),"leader and entire group move to town exactly once")
	check(village.patron==sites.size() and village.owner==0 and former.from_fort==g.id,"territory transferred")
	var saved:=m.save_state()
	var loaded:=Sim.Migration.new()
	loaded.setup(sim.region_layout,sim.terrain.coast,sim.distant)
	check(loaded.restore(saved,m.day) and loaded.save_state()==saved,"capital, ruins and proclamations round trip")
	saved.growth.areas[1].villages[1].patron=2000
	check(not loaded.restore(saved,m.day),"invalid ownership rejected")
	if not failed:print("PASS: hero city and school, conquest, state, walls, recruitment, siege, proclamation, succession of territory, saves")
	quit(int(failed))

func crane_proclamation(world:Dictionary) -> void:
	sim=Sim.new()
	sim.load_map(world)
	var s:=sim.society
	var m:=sim.migration
	var spot:=s.forest_camp(0)
	var village:=seed_site(17)
	var band:={"name":"Лесное братство","members":[],"raid_city":-1,"camp":spot,"last_raid":-10*s.DAY,"split_rule":0}
	s.bands.append(band)
	for i in 14:
		var actor:=s.new_traveler(spot)
		s.add_person(actor)
		s.add_bandit(actor,band)
	var total:=s.all_people.size()
	m.day=1
	m.gangs.crane_domain(sim,m)
	band.wins=2
	band.labour=100
	band.supplies=80
	m.domains.forge(sim,17,band,1)
	band.wall=1
	band.tithe=10
	m.domains.take(sim,17,band,village,1)
	m.day=14
	m.realms.daily(sim,17,s.bands)
	var town:Dictionary=m.growth.areas[17].villages.back()
	check(s.bands.is_empty() and town.lord==m.realms.LOCAL and town.locals.size()==14,"Crane actors leave their gang")
	check(s.all_people.size()==total and town.members.is_empty() and m.growth.population(17)==24,"no duplicate local residents")
	check(town.locals.all(func(n):return s.all_people[n].task!=&"outlaw"),"former outlaws stop ambushes")
	check(s.all_people[town.locals[0]].person_name==town.lord_name,"actual leader keeps the title")
	var next:int=town.locals[1]
	s.all_people[town.locals[0]].alive=false
	m.realms.daily(sim,17,s.bands)
	check(town.locals[0]==next and town.lord_name==s.all_people[next].person_name and s.all_people[next].role=="Лорд","local succession after death")

func hero_foundation(world: Dictionary,office:String) -> void:
	sim=Sim.new()
	sim.load_map(world)
	var m:=sim.migration
	var r:=m.realms
	var spot:Dictionary=m.growth.plot(sim,m,17,0)
	sim.hero_point=spot.point
	sim.silver=8000
	check(not r.founding_problem(sim,office).is_empty(),"rank gate")
	sim.hero=Sim.Cultivation.new(21)
	sim.society.factions.hero=0
	check(not r.founding_problem(sim,office).is_empty(),"one faction")
	sim.society.factions.hero=-1
	var panel:=CharterPanel.new()
	root.add_child(panel)
	panel.present(sim)
	panel.open_tab(1)
	panel.choose("domain_"+office)
	await process_frame
	check(panel.found_dialog.visible,"founding dialog opens "+panel.reply.text)
	panel.charter_name.text="Ясный Камень"
	panel.found_dialog.hide()
	panel.found_dialog.confirmed.emit()
	var city:=office=="city"
	var cost:=r.CITY_PRICE if city else r.SCHOOL_PRICE
	check(not r.seat.is_empty() and sim.silver==8000-cost,"deduct only once "+panel.reply.text)
	if not r.seat.is_empty():
		var own:=r.home(m)
		check(own.point==spot.point and own.name=="Ясный Камень" and (own.lord==-1 if city else own.master==-1),"hero leads at chosen site")
		r.found(sim,office,"Повтор")
		check(sim.silver==8000-cost,"second founding blocked")
		panel.choose("domain_fund")
		check(sim.silver==7900-cost,"funding")
		check(sim.restore_state(sim.save_state()),"hero office reload")
		m=sim.migration
		r=m.realms
		check(not r.seat.is_empty() and sim.society.factions.rule.options(sim).is_empty(),"restored hero authority and incompatible offices blocked")
		var landing:=m.crane_passengers(sim,3)
		check(landing==3 and r.home(m).members.size()==2,"two settlers redirected without creating extra people")
		r.resign(m)
		check(r.seat.is_empty() and m.growth.areas[17].villages.size()==1,"resign without removing settlement")
	panel.queue_free()
	await process_frame
