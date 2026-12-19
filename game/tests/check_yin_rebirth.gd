extends "res://tests/check_hundred_days.gd"

const Y=Sim.Yin
const C=Sim.Cultivation

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var a=Y.branch(sim)
	var y=a.yin
	var tr=y.transfers
	a.day=12
	a.spirits.advance(a.day)
	tr.tick(a,y)
	check(tr.pending.size()==1,"only one reserved body")
	if tr.pending.is_empty():
		quit(1)
		return
	var ticket:Dictionary=tr.pending[0]
	var host=a.people[ticket.id]
	var original:String=host.uid
	var money:int=host.wallet
	var n:int=a.population
	var copy=Sim.Province.new(a.land,a.day)
	check(copy.restore(a.save_state()) and copy.yin.transfers.reserved(host.id),"pending survives save")
	var prepaid=copy.yin.students[host.id]
	prepaid.merit=30
	check(copy.yin.archive.redeem(prepaid,13),"buy back")
	copy.yin.transfers.tick(copy,copy.yin)
	check(copy.yin.transfers.report().cancelled==1,"redeemed body blocked")
	copy=Sim.Province.new(a.land,a.day)
	check(copy.restore(a.save_state()),"load for resistance")
	copy.day=15
	copy.yin.transfers.ritual(copy,copy.yin,0,0)
	check(copy.yin.transfers.report().resisted==1 and not copy.people[host.id].has("soul_uid"),"survived")
	a.day=15
	a.spirits.advance(a.day)
	tr.ritual(a,y,0,99)
	check(tr.report().victims==1 and host.uid==original and host.soul_uid==tr.CLIENTS[0].uid,"one real replacement")
	check(host.name==tr.CLIENTS[0].name and host.cultivation.active_manual==tr.CLIENTS[0].manual,"new identity and knowledge")
	check(host.wallet==money and a.population==n and not y.archive.tablets[ticket.cell].held,"no duplicate assets")
	tr.tick(a,y)
	check(tr.pending.is_empty(),"no repeat")
	var saved=a.save_state()
	copy=Sim.Province.new(a.land,a.day)
	check(copy.restore(saved) and copy.people[host.id].name==host.name and copy.save_state()==saved,"occupied body survives save")
	var bad=saved.duplicate(true)
	bad.people[host.id-1].soul_uid=host.soul_uid
	check(not Sim.Province.new(a.land,a.day).restore(bad),"no duplicate soul")

	var camp:Vector2=y.point+Vector2.RIGHT*300
	var outsider
	for person in sim.society.all_people:
		if person.alive and person.cultivation!=null and person.uid!="" and person.task not in person.Mountains.INDOOR_TASKS:
			outsider=person
			break
	check(outsider!=null,"real southern target")
	if outsider==null:
		quit(1)
		return
	for id in [10,11,12]:
		var p=a.people[id]
		a.kill(p,"проверка",camp,outsider.uid,outsider.person_name)
		var b=a.bodies.ground[p.uid+"@15"]
		a.bodies.ground.erase(b.key)
		var owner=Y.Art.swear(C.new(31),0,100+id)
		owner.cargo=b
		owner.due=a.day
		var c=C.new(31)
		c.learn_manual(C.YIN)
		check(Y.Art.seal(owner,c,a.day,0),"sealed")
		var v:Dictionary=owner.puppet
		v.level=30 if id==10 else 12
		v.max=40
		y.escape(owner,camp,a.day)
		v.shelter=camp
		for d in 8:y.freedom.practice(v,16+d)
		y.freedom.uncover(v,y.freedom.lives[b.key],23)
	var lead:Dictionary=y.rogues[0]
	var r:Dictionary=y.freedom.lives[lead.body.key]
	check(r.links.has("род") and r.links.has("друг") and r.links.has("наставник"),"real local ties by uid")
	check(not lead.has("human"),"still core")
	lead.insight=100
	y.freedom.practice(lead,24)
	y.freedom.uncover(lead,r,24)
	y.freedom.uncover(lead,r,25)
	check(lead.get("human",false) and r.human==24 and y.freedom.report().human==1,"one awakening")
	a.day=25
	y.rogues[2].point.y+=90
	y.community.gather(a,y)
	check(y.community.founded<0,"physical quorum")
	y.rogues[2].point=camp
	y.community.gather(a,y)
	check(y.community.leader==lead.body.key and y.community.members.size()==3,"founding")
	var road=sim.crossing
	road.repair("проверка",25)
	lead.point=road.palace
	y.freedom.pursue(lead,25)
	check(y.freedom.march(sim,lead,road.RUIN,25) and sim.region_at(lead.point)==17,"real gate crossing")
	check(y.freedom.report().crossings==1,"count passage")
	lead.point=outsider.point
	outsider.cultivation.hp=1.0
	outsider.cultivation.qi=0.0
	sim.society.last_day=25
	y.freedom.duel(a,y,lead,outsider,sim)
	check(not outsider.alive and r.revenge==25,"cross-border verdict and actual death")
	lead.point=road.RUIN
	check(y.freedom.march(sim,lead,camp,26) and sim.region_at(lead.point)==1,"return north")
	lead.point=camp
	for day in range(30,120):
		a.day=day
		y.community.hunt(a,y)
		if y.community.next_hunt>0:break
	var sent:=false
	for id in y.students.keys():
		var m:Dictionary=y.students[id]
		if m.order.get("kind")!="беглец":continue
		sent=true
		a.day=m.order.end
		y.arrive(a,a.people[id],m)
	check(sent and y.community.report().defended==1,"hunt and collective defence")
	a.spirits.advance(a.day)
	saved=a.save_state()
	copy=Sim.Province.new(a.land,a.day)
	check(copy.restore(saved) and copy.save_state()==saved,"camp, client, memories and hunting saved")
	if y.rogues.has(lead):y.freedom.destroy(y,lead,a.day)
	check(y.community.leader!=lead.body.key and y.community.members.size()==2,"succession")
	if not failed:print("PASS: ritual, resistance, archive, rebirth, links, gate, brotherhood, pursuit, succession")
	quit(int(failed))
