extends "res://tests/check_hundred_days.gd"

const PathPanel = preload("res://path_panel.gd")
const C = Sim.Cultivation
const Mountains = Sim.Mountains

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var initial := sim.save_state()
	test_home()
	check(sim.restore_state(initial),"Reset")
	test_legacy()
	check(sim.restore_state(initial),"Reset")
	test_mentors()
	if not failed:
		print("PASS: home, formation fuel and expiry, path panel, rebirth, legacy, wills and pupils")
	quit(1 if failed else 0)

func test_home() -> void:
	var a=sim.society.abodes
	sim.hero=C.new(21)
	sim.silver=150
	sim.hero_point=sim.town.portals[0]
	a.act(sim,"build")
	check(a.sites.is_empty(),"No construction inside cities")
	sim.hero_point=Mountains.CENTERS[0]
	var density:=sim.hero_terrain_bonus()
	print(a.act(sim,"build"))
	check(a.sites.size()==1 and sim.silver==50,"One abode at paid cost")
	a.act(sim,"veil")
	sim.ore[Sim.Mines.ROUGH]=2
	a.act(sim,"cut")
	check(sim.wares[1]==1 and sim.ore[Sim.Mines.ROUGH]==0,"Cut stones")
	a.act(sim,"array0")
	a.act(sim,"array2")
	check(sim.hero_terrain_bonus()==density+0.5 and not a.active(-1,2,sim.hero_point),"Only charged formations work")
	sim.wares[1]=9
	for i in range(1,5):
		a.act(sim,"array%d"%i)
	check(a.shield(-1,sim.hero_point,sim.hero_point)==250 and a.shield(-1,sim.hero_point,Vector2.INF)==150,"Protect and suppress use actual radius")
	check(a.active(-1,4,sim.hero_point) and not a.active(-1,4,sim.hero_point+Vector2(7,0)),"Alarm circle")
	a.act(sim,"imprint")
	check(sim.wares[1]==0 and a.owners[-1].imprint,"Charge imprint")
	check(sim.restore_state(sim.save_state()),"Home reload")
	a=sim.society.abodes
	check(sim.hero.concealed and a.active(-1,1,sim.hero_point),"Concealment persisted")
	var panel:=PathPanel.new()
	root.add_child(panel)
	panel.present(sim)
	check(panel.visible and panel.actions.get_child_count()>4,"Path actions")
	panel.open_tab(1)
	check(panel.text.text.length()>0,"Politics page")
	panel.free()
	a.daily(sim.society,15)
	check(sim.hero_terrain_bonus()==density,"Charges expire after one season")
	sim.hero_point=Vector2(Sim.Town.SPAWN)
	sim.end_life()
	check(not sim.life_ended() and sim.hero_point==Mountains.CENTERS[0] and sim.hero.qi==0,"One rebirth at home")
	sim.wares[1]=5
	a.act(sim,"imprint")
	sim.end_life()
	check(sim.life_ended() and sim.wares[1]==5,"No second rebirth")

func citizen(s,location: Vector2) -> Sim.TownResident:
	var p: Sim.TownResident=s.new_traveler(location)
	p.task=&"idle"
	p.begin_cultivation(0)
	p.cultivation=C.new(11)
	p.silver=750
	s.add_person(p)
	return p

func test_legacy() -> void:
	var s:=sim.society
	var p:=citizen(s,Mountains.CENTERS[2])
	p.scrolls[1]=2
	p.wares[1]=1
	p.silver=5000
	s.abodes.visit(s,p)
	check(s.abodes.sites.size()==1 and p.silver==4900 and p.wares[1]==0,"NPC paid for home and formation")
	p.cultivation.hp=0
	var body:=s.finish_death(p,false,"старость",null,null,false)
	check(body.silver==0 and body.scrolls[1]==0 and s.abodes.sites[0].owner==-2,"Inheritance removed from corpse")
	check(sim.restore_state(sim.save_state()),"Abandoned cave reload")
	s=sim.society
	sim.hero.learn_manual(0)
	sim.hero_point=Mountains.CENTERS[2]
	var before:=sim.silver
	s.abodes.act(sim,"claim")
	s.abodes.act(sim,"claim")
	check(sim.silver==before+4900 and sim.scrolls[1]==3 and s.abodes.sites.is_empty(),"Two scrolls and a copy of the active technique, claimed once")

func test_mentors() -> void:
	var s:=sim.society
	var pupil:=citizen(s,sim.hero_point+Vector2.RIGHT)
	var id:=s.all_people.find(pupil)
	sim.hero=C.new(21)
	sim.hero.learn_manual(2)
	sim.hero.manual_levels[2]=10
	sim.hero.select_manual(2)
	s.abodes.act(sim,"pupil%d"%id)
	s.abodes.act(sim,"teach%d"%id)
	check(pupil.cultivation.manual_levels[2]==1,"Mentor transfers technique")
	var teacher:=citizen(s,pupil.point)
	s.abodes.wills[s.all_people.find(teacher)]=id
	teacher.cultivation.hp=0
	var body:=s.finish_death(teacher,false,"старость",null,null,false)
	check(body.silver==0 and pupil.silver==1500,"Named beneficiary inherits once")
