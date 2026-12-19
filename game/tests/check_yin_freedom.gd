extends "res://tests/check_hundred_days.gd"

const Y=Sim.Yin
const Art=Y.Art
const C=Sim.Cultivation

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var a=Y.branch(sim)
	var y=a.yin
	sim.hero_point=y.point
	sim.hero=C.new(21)
	check(Y.act(sim,"oath"),"oath")
	var m:Dictionary=y.hero
	var t:Dictionary=y.archive.tablets[m.cell]
	check(t.held and t.uid=="hero","unique tablet")
	y.archive.review(m,sim.hero,0)
	check(t.secret==1,"first clue")
	var person=a.people[10]
	var attacker=a.people[6]
	var uid:String=attacker.uid
	var name1:String=attacker.name
	person.cultivation=C.new(10)
	var at:Vector2=a.position(person,0)
	a.kill(person,"охота",at,uid,name1)
	sim.hero_point=at
	check(Y.act(sim,"steal",at),"take real remains")
	var key:String=m.cargo.key
	check(m.cargo.killer==uid and m.cargo.face==name1,"source attribution")
	sim.hero_point=y.point
	var quote:int=y.archive.quote(m.cargo,0)
	check(quote>0 and Y.act(sim,"deposit") and m.merit==quote and y.archive.completed==1,"rank order")
	check(y.archive.bonus(10,0)==0 and y.archive.bonus(11,0)>0,"independent orders")
	check(Y.act(sim,"claim") and Y.act(sim,"deposit") and m.merit==quote and y.archive.completed==1,"no repeat reward")
	check(Y.act(sim,"claim"),"can still craft")
	var saved:=sim.save_state()
	check(sim.restore_state(bytes_to_var(var_to_bytes(saved))),"archive load")
	a=Y.branch(sim)
	y=a.yin
	m=y.hero
	check(y.archive.quote(m.cargo,0)==0 and y.archive.paid==quote,"no repeat after load")
	var bad=saved.duplicate(true)
	bad.provinces[1].yin.archive.tablets[m.cell].uid="another"
	check(not sim.restore_state(bad),"reject substituted tablet")
	check(not Y.act(sim,"redeem"),"insufficient merit")
	m.merit=30
	check(Y.act(sim,"redeem") and not y.archive.tablets[m.cell].held and m.merit==0 and y.archive.tablets[m.cell].secret==2,"buy back tablet")
	check(not Y.act(sim,"redeem"),"only one original")
	var npc:Dictionary=y.students.values()[0]
	var overdue:Dictionary=y.archive.tablets[npc.cell]
	y.archive.review(npc,C.new(9),600)
	check(overdue.warned and overdue.debt==10 and not overdue.closed,"missed deadline is nonlethal")
	check(Y.act(sim,"prepare"),"prepare")
	check(Art.seal(m,sim.hero,1,0),"seal")
	var v:Dictionary=m.puppet
	v.will=100
	check(Y.act(sim,"release"),"release")
	check(v.memory.killer==uid and v.memory.name==v.body.name,"identity across ownership")
	var mem:Dictionary=y.freedom.lives[key]
	for day in 8:y.freedom.practice(v,day+1)
	check(v.memory.fragments==3 and v.level>mem.initial and mem.days==8,"practice and memory")
	var same_name=a.people[7]
	same_name.name=name1
	y.freedom.pursue(v,9)
	y.freedom.duel(a,y,v,same_name)
	check(same_name.life.death_day<0 and mem.fights==0 and not y.freedom.verdict(v,same_name.uid,9),"names are not identity")
	attacker=a.people[6]
	attacker.cultivation.qi=0
	attacker.cultivation.hp=1
	v.point=a.position(attacker,0)
	y.freedom.duel(a,y,v,attacker)
	check(attacker.life.death_day==a.day and mem.revenge==a.day,"lethal revenge on actual killer")
	check(not y.freedom.verdict(v,uid,1) and y.freedom.report().avenged==1,"cannot claim twice")
	var owner=Art.swear(C.new(9),0,777)
	var other:Dictionary=v.duplicate(true)
	other.body.key="unknown"
	other.body.killer=""
	other.erase("memory")
	owner.puppet=other
	y.escape(owner,y.point,0)
	check(not y.freedom.verdict(other,uid,1),"unknown killer never guessed")
	y.archive.renew(10)
	check(y.archive.bonus(10,10)>0,"next order period")
	if not failed:print("PASS: valuable deliveries, one payout, order renewal, tablets, independent growth and exact revenge")
	quit(int(failed))
