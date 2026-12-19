extends "res://tests/check_hundred_days.gd"

const Y=Sim.Yin
const C=Sim.Cultivation

func run() -> void:
	var world=JSON.parse_string(JSON.stringify(Generator.generate(41723)))
	sim.load_map(world)
	var a=Y.branch(sim)
	var y=a.yin
	var b=y.council
	var group=y.community
	var spot:Vector2=y.point+Vector2(350,0)
	for id in [10,11,12,13]:
		var source=a.people[id]
		a.kill(source,"бой",spot)
		var key=source.uid+"@0"
		var corpse=a.bodies.ground[key]
		a.bodies.ground.erase(key)
		var master=y.students[198]
		master.cargo=corpse
		master.due=0
		check(Y.Art.seal(master,a.people[198].cultivation,0,0),"seal")
		if id==13:break
		var v=master.puppet
		v.level=35
		v.hp=5000.0
		y.escape(master,spot,0)
		v.memory.fragments=3
		v.intent="культивация"
		v.energy=y.freedom.capacity(35)
		v.shelter=spot
		y.freedom.uncover(v,y.freedom.lives[key],0)
	group.gather(a,y)
	check(group.members.size()==3,"founding")
	sim.hero_point=spot
	var old=sim.hero.attack()
	check(Y.act(sim,"unbound") and Y.allied(sim) and sim.hero.attack()==old+42,"human oath")
	check(not Y.act(sim,"haven"),"second technique gated")
	sim.hero_point=y.point
	check(not Y.act(sim,"oath"),"exclusive allegiance")
	sim.hero_point=spot
	check(b.enroll(a,y,a.people[14]),"resident joins")
	group.events.append([0,"схватка",group.leader,"hunter",3])
	group.events.append([0,"уничтожение","other","hunter"])
	b.tick(a,y)
	check(b.war and not b.sortie.is_empty(),"war and expedition")
	var data=sim.save_state()
	check(sim.restore_state(bytes_to_var(var_to_bytes(data))),"roster, hero and sortie reload")
	a=Y.branch(sim)
	y=a.yin
	group=y.community
	b=y.council
	check(Y.allied(sim) and Y.act(sim,"depart") and not Y.joined(sim),"leave")
	check(sim.hero.manual_levels[C.UNBOUND]==1,"book retained")
	a.day=1
	b.expedition(a,y)
	check(y.students[198].puppet.is_empty() and b.report().freed==1,"actual rescue")
	var v=y.rogues[0]
	var r=y.freedom.lives[v.body.key]
	var kin=a.people[15]
	r.links["род"]={"uid":kin.uid,"name":kin.name}
	v.point=a.position(kin,1)
	check(b.meet(a,y,v,r,sim) and not b.meet(a,y,v,r,sim) and b.report().reunions==1,"family only once")
	var tr=y.transfers
	var soul={"name":"Test","uid":"probe","rank":32,"key":"probe@1","cause":"бой","day":1,"region":17}
	check(not tr.rescue(soul,C.new(30),-100,0),"no escape before rank 31")
	check(tr.rescue(soul,C.new(32),-100,0) and not tr.rescue(soul,C.new(32),-100,0),"one surviving soul")
	check(tr.report().saved==1 and tr.clients.size()==4,"new client")
	var before=tr.attempts.size()
	sim.provinces[7].kill(sim.provinces[7].people.filter(func(p):return p.cultivation.rank>=31)[0])
	check(tr.attempts.size()==before+1,"foreign death registered")
	var c=C.new(20)
	var base=c.absorption()
	c.learn_manual(C.HAVEN)
	c.select_manual(C.HAVEN)
	check(c.absorption()==base+16 and c.combat_manual()!=C.HAVEN,"passive protection")
	c.select_manual(0)
	check(c.absorption()==base+16,"bonus retained")
	check_rebirth(world)
	if not failed:print("PASS: diplomacy, war, rescue, human oath, family, soul archive and training")
	quit(int(failed))

func check_rebirth(world:Dictionary) -> void:
	var w=Sim.new()
	w.load_map(world)
	var north=Y.branch(w)
	var school=north.yin
	var tr=school.transfers
	# Provide candidates in a fixture and use the actual death pipeline and archive rolls.
	for id in range(8,16):
		var p=north.people[id]
		p.cultivation=C.new(31)
		north.kill(p,"бой")
		if tr.report().saved>0:break
	check(tr.report().saved==1,"one posthumous client")
	if tr.report().saved!=1:return
	var client:Dictionary=tr.clients[3]
	check(north.bodies.ground[client.uid+"@0"].vacant,"vacated corpse")
	check(north.bodies.take(client.uid+"@0",0,north.bodies.ground[client.uid+"@0"].point,true).is_empty(),"body cannot also be sealed")
	north.day=7
	tr.tick(north,school)
	check(tr.pending.has(3),"rescued client reserves a body")
	if not tr.pending.has(3):return
	var id:int=tr.pending[3].id
	north.day=10
	tr.ritual(north,school,3,99)
	check(tr.report().reborn==1 and north.people[id].soul_uid==client.uid,"rescued soul lives in the student's body")
	north.spirits.advance(north.day)
	var copy=Sim.Province.new(north.land,10)
	var saved=north.save_state()
	check(copy.restore(saved) and copy.save_state()==saved,"dynamic soul round trip")
	var total:int=tr.attempts.size()
	north.people[id].cultivation=C.new(32)
	north.kill(north.people[id],"бой")
	check(tr.attempts.size()==total and tr.report().saved==1,"no second migration after death")
