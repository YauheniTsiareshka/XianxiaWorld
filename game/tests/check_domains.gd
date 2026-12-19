extends "res://tests/check_hundred_days.gd"

const Atlas=preload("res://winter_view.gd")
const Domains=preload("res://regional_domains.gd")

func seed_site(id: int) -> Dictionary:
	var m:=sim.migration
	var a: Dictionary=m.growth.areas[id]
	a.materials=36
	a.refused=3
	for i in 24:
		var p:=m.passenger(id,m.day)
		p.rank=10 if i==0 else 3
		check(m.growth.settle(sim,m,id,p),"village receives actual households")
		if i==0:a.villages[-1].level=3
	var v: Dictionary=a.villages[-1]
	v.works=200
	v.stock=96
	return v

func run() -> void:
	var world: Dictionary=JSON.parse_string(JSON.stringify(Generator.generate(41723)))
	sim.load_map(world)
	var m:=sim.migration
	var d:=m.domains
	var a: Dictionary=m.growth.areas[1]
	var town:=seed_site(1)
	var village:=seed_site(1)
	a.materials=96
	m.day=74
	d.civic(sim,1,town,a,m.day)
	check(town.city==0 and town.master==town.members[0].key and town.stock==64,"independent master pays to found a sect")
	m.day=75
	var money: int=town.cash+village.cash
	d.civic(sim,1,town,a,m.day)
	d.civic(sim,1,village,a,m.day)
	check(town.lord!=0 and town.lord!=town.master and town.city==75 and d.stats.cities==1 and village.city==0,"charter and separate offices")
	check(d.stats.disciples==1 and village.master==0 and d.stats.sects==1,"students join only one local school")
	check(town.guard>4 and town.sold==0 and d.stats.wages>0 and d.stats.tax>0 and d.stats.trade==0,"tax, paid guards and no instant transfer between markets")
	check(town.cash+town.treasury+village.cash==money and a.materials==48,"coin and building costs")
	check(Domains.capacity(town)==36 and m.growth.settle(sim,m,1,m.passenger(1,75)) and town.members.size()==25,"new city beds accept arrivals")
	for i in 20:
		var p:=m.passenger(1,m.day)
		p.rank=6
		m.gangs.join(m,1,p)
	var groups:Array=m.bands[1]
	check(groups.size()==2,"two camps")
	groups[0].wins=1
	groups[0].labour=60
	groups[0].supplies=4
	groups[1].supplies=2
	d.combine(sim,1,groups)
	var g:Dictionary=groups[0]
	check(groups.size()==1 and g.members.size()==20 and g.supplies==6,"union preserves people and goods")
	d.forge(sim,1,g,m.day)
	check(g.fort==75 and g.arms==1 and g.supplies==4,"fort and forge paid")
	d.take(sim,1,g,town,m.day)
	check(not town.owner,"city cannot be annexed by village occupation")
	m.day=79
	m.gangs.at_camp(sim,m,1,g,m.day)
	check(g.phase=="march" and g.target==1,"prefer a village over a guarded city")
	m.day=g.due
	m.gangs.raid(sim,m,1,g,m.day)
	m.gangs.elect(g)
	check(village.owner==g.id and g.garrison==3 and d.stats.captures==1 and g.spoils>0,"victory and garrison")
	var loot:int=g.supplies
	var stock:int=village.stock
	m.day+=5
	d.control(sim,1,groups,m.day)
	check(village.tribute>0 and village.stock+village.tribute==stock and g.supplies-loot==village.tribute,"tribute conserves goods")
	var state:=m.save_state()
	var loaded:=Sim.Migration.new()
	loaded.setup(sim.region_layout,sim.terrain.coast,sim.distant)
	check(loaded.restore(state,m.day) and loaded.save_state()==state,"institutions and occupation persist")
	var broken:=state.duplicate(true)
	broken.growth.areas[1].villages[1].owner=200000
	check(not loaded.restore(broken,m.day),"invalid owner rejected")
	broken=state.duplicate(true)
	broken.growth.areas[1].villages[0].lord=200000
	check(not loaded.restore(broken,m.day),"invalid office rejected")
	var atlas:=Atlas.new()
	root.add_child(atlas)
	atlas.size=Vector2(1280,720)
	atlas.bind(sim.provinces[1],a.villages,groups)
	atlas.sync(town.point,20,m.day)
	await process_frame
	atlas.toggle()
	await process_frame
	check(atlas.frontier_info(town).contains("казна") and atlas.frontier_info(g).contains("Крепость") and atlas.frontier_info(village).contains("дань"),"new map labels")
	atlas.queue_free()
	var overview:=preload("res://regional_overview.gd").new()
	root.add_child(overview)
	overview.show_region(sim,1)
	await process_frame
	check(overview.visible and overview.report.text.contains(town.sect) and overview.report.text.contains("Владения") and overview.report.text.contains("лорд"),"region summary and controls")
	overview.hide()
	overview.queue_free()
	g.members.resize(5)
	m.day=village.taken+12
	d.control(sim,1,groups,m.day)
	check(village.owner==0 and g.garrison==0 and d.stats.liberated==1,"relief force frees the village")
	check(d.tally(m).unique==1 and d.tally(m).held==0,"history survives liberation")
	check_crane(world)
	if not failed:print("PASS: city, school, union, fortress, forge, battle, garrison, tribute, liberation and save")
	quit(int(failed))


func check_crane(world: Dictionary) -> void:
	var local:=Sim.new()
	local.load_map(world)
	var s:=local.society
	var m:=local.migration
	var spot:=s.forest_camp(0)
	for i in 2:
		var group:={"name":"Дозор %d"%i,"members":[],"raid_city":-1,"camp":spot,"last_raid":-10*s.DAY,"split_rule":0}
		s.bands.append(group)
		for j in 6:
			var p:=s.new_traveler(spot)
			s.add_person(p)
			s.add_bandit(p,group)
	var n:=s.all_people.size()
	for day in range(1,7):
		m.day=day
		m.gangs.crane_domain(local,m)
	check(s.bands.size()==1 and s.bands[0].members.size()==12 and s.all_people.size()==n,"Crane union retains actors")
	var united:Dictionary=s.bands[0]
	check(united.fort>0 and united.members.all(func(p):return p.faction==StringName(united.name)),"Crane fort and faction change")
	var saved:Dictionary=s.save_state().bands[0]
	var restored:=s.restore_band(saved,s.all_people)
	check(restored.fort==united.fort and restored.id==united.id and restored.members==united.members,"Crane fort reload")
