extends "res://tests/check_hundred_days.gd"

const C=Sim.Cultivation
const H=Sim.Migration.Habitat
var listened:=0

func pair(_who) -> void:
	listened+=1

func contracts() -> void:
	var lake=sim.provinces[7]
	var p:Dictionary=lake.people[0]
	var c:=C.new(31)
	p.cultivation=c
	c.learn_manual(C.LESHY)
	c.manual_levels[C.LESHY]=29
	var den=lake.spirits
	den.second_bond.connect(pair)
	den.advance(1)
	check(den.tame(c,0,1),"first cub")
	check(not c.can_bond() and not den.tame(c,1,1),"level 29 is insufficient")
	c.manual_progress[C.LESHY]=c.knowledge_target(C.LESHY)-0.01
	var primary:=c.active_manual
	Sim.Province.Training.practice(c,0.2,1)
	check(c.manual_levels[C.LESHY]==30 and primary==c.active_manual,"focused study with a stronger primary")
	var start:=c.qi
	for d in range(1,90):
		lake.day=d
		den.advance(d)
		lake.watch.track(lake,p)
		if listened:break
	check(listened==1 and c.second_companion.species>=0 and c.qi==start-100,"autonomous expedition and second bond")
	var copy:=C.new()
	check(copy.restore_state(c.save_state()) and copy.second_companion.uid==c.second_companion.uid,"two bonds after load")
	var former:=[c.companion.uid,c.second_companion.uid]
	lake.kill(p)
	check(den.free.has(former[0]) and den.free.has(former[1]) and not lake.watch.tracks.has(p.id),"death releases both")
	den.second_bond.disconnect(pair)

func escort() -> void:
	var area=sim.provinces[1]
	var supplier:Dictionary=area.people.filter(func(p):return p.role=="Поставщик")[0]
	var account:Dictionary=area.accounts[supplier.home]
	area.spirits.advance(120)
	var g:Dictionary=area.spirits.grounds.filter(func(item):return item.lord)[0]
	var start:Vector2=g.point
	supplier.route=PackedVector2Array([start,start+Vector2.RIGHT*100])
	area.spirits.free[g.ruler].rest_day=0
	var cash:int=account.silver
	var total:int=area.treasury
	account.silver=0
	area.watch.hire(area,supplier,account)
	check(area.watch.escorts.is_empty(),"insufficient village funds")
	account.silver=cash
	area.watch.hire(area,supplier,account)
	var guard:Dictionary=area.watch.escort(area,supplier)
	check(not guard.is_empty() and guard.wallet==6 and account.silver==cash-6 and area.treasury==total-6,"six silver from source to guard")
	supplier.start=0
	check(area.position(guard,0.5).distance_to(area.position(supplier,0.5))<2,"guard follows supplier")
	area.kill(supplier)
	check(area.watch.escorts.is_empty() and guard.wallet==6,"guard released on loss, no second wage")

func pursuit() -> void:
	var m=sim.migration
	var den=m.wilds[2]
	var shop=m.market(sim,2)
	den.advance(120)
	var g:Dictionary=den.grounds.filter(func(item):return item.lord)[0]
	var a:Dictionary=den.free[g.ruler]
	a.rest_day=0
	var p:={"name":"Купец","uid":"test","cultivation":C.new(1),"wallet":0}
	for i in 100:
		p.uid=str(i)
		if den.encounter(p,g.point,g.point,true):break
	check(g.has("bounty") and den.stats.orders==1,"ambush creates one order")
	var gold:int=shop.state.silver
	den.today+=1
	a.wounds=H.Fight.maximum(a.beast)-1
	p.cultivation=C.new(41)
	for i in 500:
		p.uid=str(i)
		if den.hunt(shop,p,g.point):break
	check(not den.free.has(a.beast.uid) and p.wallet==den.REWARD and shop.state.silver==gold-den.REWARD,"one reward debited from market")
	check(not den.reward(shop,p,g) and den.stats.hunted==1,"no duplicate bounty")

func border() -> void:
	var m=sim.migration
	var from:int=m.links[17].keys()[0]
	var den=m.habitat(sim,from)
	m.day=110
	if den.today<110:den.advance(110)
	var a:Dictionary=den.free.values()[0]
	var uid:int=a.beast.uid
	var hunts:int=a.beast.hunts
	m.fauna.travel(m,den,a,from,17)
	check(not den.free.has(uid) and m.fauna.journeys.size()==1,"one beast on edge")
	var copy=preload("res://spirit_frontier.gd").new()
	var data:Dictionary=m.fauna.save_state()
	check(copy.restore(data,m,110) and copy.save_state()==data,"restore in flight")
	data.journeys[0].due+=1
	check(not copy.restore(data,m,110),"no invalid route time")
	m.day=m.fauna.journeys[0].due
	var lives=sim.society.expeditions.lives
	m.fauna.arrive(sim)
	var incoming:Dictionary=lives.free[lives.serial]
	check(incoming.beast.hunts==hunts and m.fauna.journeys.is_empty(),"one arrival into active region")
	m.fauna.travel(m,lives,incoming,17,from)
	m.day=m.fauna.journeys[0].due
	m.fauna.arrive(sim)
	check(den.free.has(incoming.beast.uid) and not lives.free.has(incoming.beast.uid),"return from active region")

func succession() -> void:
	var m=sim.migration
	m.day=150
	var den=m.wilds[6]
	den.advance(m.day)
	var g:Dictionary=den.grounds.filter(func(t):return t.lord and t.pack.size()>=2)[0]
	var i:int=den.free[g.ruler].site
	var officer:int=g.pack[0]
	var target:Dictionary=den.grounds.filter(func(t):return t!=g)[0]
	var j:int=den.grounds.find(target)
	for k in den.grounds.size():den.grounds[k].truce=0 if k==j else 200
	if target.ruler:den.remove(target.ruler)
	den.free[officer].beast.spirit=C.Companion.FINAL
	m.fauna.expand(sim,6,den,den.grounds,i)
	check(target.ruler==officer and not g.members.has(officer) and den.free[officer].site==j,"lieutenant occupies neighboring territory")
	var b=den.free[g.ruler].beast
	b.hunts=70
	b.born=1
	var before:int=den.free.size()
	check(m.fauna.awaken(sim,6,den,den.free[b.uid]),"awaken")
	var human:Dictionary=m.fauna.humans.back()
	check(den.free.size()==before-1 and not g.ruler and not g.lord and not den.free.has(b.uid),"human ceases to be a wild ruler")
	var found:=0
	var lists:=[m.housed.get(6,[])]
	for v in m.growth.areas[6].villages:lists.append(v.members)
	for group in m.bands[6]:lists.append(group.members)
	for list in lists:
		for p in list:
			if p.get("uid")==human.uid:found+=1
	check(found==1 and human.beast.hunts==70 and human.rank==22,"one named cultivator with provenance")

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	contracts()
	escort()
	pursuit()
	border()
	succession()
	if not failed:print("PASS: second companion, escort wage, bounty, regional transit, territorial expansion and human form")
	quit(int(failed))
