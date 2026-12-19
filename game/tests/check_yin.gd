extends "res://tests/check_hundred_days.gd"

const Y=Sim.Yin
const Art=Y.Art
const C=Sim.Cultivation
const PanelArt=preload("res://yin_panel.gd")

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var a=Y.branch(sim)
	var y=a.yin
	check(y.students.size()==12 and y.seals==12 and a.accounts[y.site].living==18,"initial roster")
	check(y.stats.made==0 and a.bodies.ground.is_empty(),"no gifted bodies")
	check(sim.context.region_at(y.point)==a.land.ID,"school territory")
	sim.hero_point=y.point
	sim.society.factions.hero=0
	sim.hero=C.new(31)
	sim.hero.qi=50
	check(not Y.act(sim,"oath") and sim.society.factions.hero==0,"refusal leaves citizenship")
	sim.hero.qi=sim.hero.max_qi()
	check(Y.act(sim,"oath") and Y.joined(sim) and sim.society.factions.hero==-1,"join on consent")
	check(sim.hero.active_manual==C.YIN and sim.hero.manual_levels[C.YIN]==1,"teaching copy")
	var p=a.people[10]
	var where:Vector2=a.position(p,a.day)
	a.kill(p,"проверка")
	sim.hero_point=where
	var found:=Y.nearby(sim)
	check(not found.is_empty(),"body at death point")
	var b:Dictionary=found.body
	b.guarded=true
	check(not Y.act(sim,"steal",where),"grave guardian")
	b.guarded=false
	b.right="кража"
	check(not Y.act(sim,"take",where) and Y.act(sim,"steal",where),"explicit theft")
	check(a.bodies.take(b.key,a.day,where,true).is_empty(),"exclusive body")
	sim.hero_point=y.point
	check(Y.act(sim,"deposit") and y.vault.size()==1 and Y.act(sim,"claim") and y.vault.is_empty(),"finite vault")
	check(Y.act(sim,"prepare") and not Y.act(sim,"finish"),"one day preparation")
	var saved:=sim.save_state()
	check(sim.restore_state(bytes_to_var(var_to_bytes(saved))),"restore coffin")
	a=Y.branch(sim)
	y=a.yin
	var m:Dictionary=y.hero
	check(m.cargo.key==b.key and y.seals==11,"coffin held once")
	check(Art.seal(m,sim.hero,1,0),"seal")
	var v:Dictionary=m.puppet
	check(v.level==1 and not Art.available(m,sim.hero,1),"book caps strength")
	var before:=sim.hero.consciousness()
	check(Y.act(sim,"call") and sim.hero.consciousness()==before-Art.cost(b),"reserve consciousness")
	for k in range(1,4):
		sim.hero.manual_levels[C.YIN]=10*k
		if k==3:v.danger=2
		check(not Art.available(m,sim.hero,k),"locked before threshold")
		sim.hero.manual_levels[C.YIN]+=1
		check(Art.available(m,sim.hero,k),"unlocked on threshold")
	v.danger=0
	check(Y.act(sim,"shield"),"shield cast")
	var health:float=v.hp
	var qi:=sim.hero.qi
	sim.hero.take_qi_damage(100)
	check(v.hp<health and sim.hero.qi==qi and not v.shield,"single interception")
	sim.hero.take_qi_damage(100)
	check(sim.hero.qi==qi-100,"second hit gets through")
	saved=sim.save_state()
	check(sim.restore_state(bytes_to_var(var_to_bytes(saved))),"restore active servant")
	a=Y.branch(sim)
	y=a.yin
	m=y.hero
	v=m.puppet
	check(is_same(sim.hero.yin_guard,v) and sim.hero.yin_cost==Art.cost(b),"restored guard binding")
	var bad=saved.duplicate(true)
	bad.provinces[1].bodies[b.key]=b
	check(not sim.restore_state(bad),"reject duplicate body")
	sim.hero.qi=0
	for i in range(1,5):
		check(Art.night(m,sim.hero,0,false)==i,"four separate stages")
	sim.hero.qi=5000
	check(Art.command(m,sim.hero,3,y.point,0) and v.danger==0,"reverse seal")
	var enemy=sim.society.new_traveler(sim.hero_point+Vector2.RIGHT*2)
	enemy.cultivation=C.new(12)
	enemy.role="Бандит"
	sim.society.add_person(enemy)
	var pool:float=enemy.cultivation.qi
	check(Y.act(sim,"step") and enemy.cultivation.qi<pool and not Y.act(sim,"step"),"strike and cooldown")
	check(Y.act(sim,"rest") and sim.hero.yin_cost==0,"release reserve")
	for i in 5:
		var texture=PanelArt.seal_icon(i).get_image()
		check(texture.get_pixel(0,0).a==0.0 and texture.get_pixel(16,16).a>0,"transparent icon")
	var pupil=a.people[y.students.keys()[0]]
	var state:Dictionary=y.students[pupil.id]
	state.cargo=b.duplicate()
	state.cargo.key="other"
	state.due=0
	check(Art.seal(state,pupil.cultivation,0,0),"npc seal")
	state.puppet.will=100
	a.kill(pupil,"проверка")
	check(y.rogues.size()==1 and not y.students.has(pupil.id),"awakened orphan")
	var rogue:Dictionary=y.rogues[0]
	var nearby:=Y.targets(sim,rogue.point,4.0)
	check(nearby.size()==1 and sim.region_damage(nearby[0],100000)!="" and y.rogues.is_empty(),"rogue target")
	check(Y.act(sim,"release"),"end contract")
	sim.hero_point=Vector2(sim.Town.SPAWN)
	var s=sim.society
	var victim=s.new_traveler(sim.hero_point)
	victim.cultivation=C.new(8)
	victim.silver=79
	s.add_person(victim)
	var body=s.finish_death(victim,false,"тест",null,null,false)
	var found_crane=Y.nearby(sim)
	check(not found_crane.is_empty() and found_crane.body.rank==8,"Crane death ledger")
	found_crane.body.right="договор"
	var money:int=sim.silver
	check(Y.act(sim,"take",victim.point) and sim.silver==money,"no free loot")
	check(body.bag and body.silver==79 and Y.nearby(sim).is_empty(),"body becomes one bag")
	check(s.take_remains_loot(s.remains.find(body)).silver==79 and not s.remains.has(body),"single loot stack")
	var student=C.new(7)
	var trial=Art.swear(student,0,1)
	trial.cargo=found_crane.body
	trial.due=1
	check(Art.seal(trial,student,1,1),"junior ritual")
	student.gear.owned[0]=1
	check(student.gear.equip(student,0) and not Art.command(trial,student,0,Vector2.ZERO),"sword blocks puppet")
	check(student.gear.remove(student,0) and Art.command(trial,student,0,Vector2.ZERO) and not student.gear.equip(student,0),"puppet blocks sword")
	if not failed:print("PASS: oath, custody, ritual, combat, rebellion and reload")
	quit(int(failed))
