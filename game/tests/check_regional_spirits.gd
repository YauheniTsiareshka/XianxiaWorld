extends "res://tests/check_hundred_days.gd"

const H=Sim.Migration.Habitat
const C=Sim.Cultivation
const Trade=preload("res://regional_trade.gd")

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var m=sim.migration
	check(m.wilds.size()+sim.provinces.size()==19,"daily wilderness in every background region")
	for id in m.links:
		if id==17:continue
		var den=m.habitat(sim,id)
		check(den!=null and not den.sites.is_empty() and not den.vaults.is_empty(),"grounds and vault in %d"%id)
		for site in den.sites:check(sim.context.region_at(site.point)==id,"nest inside region %d"%id)
		for v in den.vaults:check(sim.context.region_at(v.point)==id,"vault inside region %d"%id)
	var polygon:=PackedVector2Array([Vector2(-3000,-3000),Vector2(-3000,3000),Vector2(3000,3000),Vector2(3000,-3000)])
	var land:=H.frontier(6,Vector2.ZERO,polygon)
	var h:=H.new(land,0)
	var c:=C.new(10)
	var owner:={"name":"Путник","cultivation":c}
	check(h.tame(c,0,0) and not h.tame(C.new(10),0,0),"one living cub, one bond")
	var uid:=c.companion.uid
	h.release(c,h.sites[0].point)
	check(h.free.has(uid) and c.companion.species<0 and not h.adopt(c,uid),"released without immediate recapture")
	h.advance(6)
	check(h.adopt(c,uid) and not h.adopt(C.new(10),uid) and not h.free.has(uid),"one new owner")
	h.attempt(0,c,owner.name,owner,null,h.rune(0))
	check(owner.get("bag",{}).has("scrolls") and c.manual_levels[C.PACT]>0 and owner.bag.scrolls[C.PACT]==0,"winner learns first treasure directly")
	var save:=h.save_state()
	var copy:=H.new(land,6)
	check(copy.restore_world(save) and not copy.opened(0),"exclusive prize on reload")
	var qi:=c.qi
	copy.attempt(0,c,owner.name,owner,null,h.rune(0))
	check(c.qi==qi and copy.stats.loot==1 and c.manual_levels[C.PACT]>0 and owner.bag.scrolls[C.PACT]==0,"second attempt costs and grants nothing")
	h.advance(155)
	copy.advance(155)
	check(copy.save_state()==h.save_state(),"daily replay including duels and regrowth")
	var info:=h.census()
	check(info.first>=info.final and info.final>0 and info.hunts>0 and info.duels>0 and info.packs>0,"wild life and territorial battles")
	var g:Dictionary=h.grounds.filter(func(a):return a.lord and not a.pack.is_empty())[0]
	var damaged:=h.save_state()
	damaged.grounds[h.free[g.ruler].site].members.append(g.ruler)
	check(not H.new(land,155).restore_world(damaged),"reject duplicate wild animal")
	var p:={"uid":"merchant","cultivation":C.new(1)}
	var at:Vector2=g.point
	h.free[g.ruler].rest_day=0
	for k in 100:
		p.uid=str(k)
		if posmod(hash([p.uid,g.ruler,h.today]),100)<30:break
	var before:=h.save_state()
	check(h.encounter(p,at-Vector2(700,0),at+Vector2(700,0),true) and p.cultivation.injured,"weak trader wounded along path")
	check(not h.encounter(p,at,at,true) and h.stats.caravans==1,"one encounter per pack per day")
	var guarded:=H.new(land,155)
	check(guarded.restore_world(before),"restore violent territory")
	p.cultivation=C.new(1)
	check(not guarded.encounter(p,at,at,true,{"cultivation":C.new(40)}) and guarded.stats.repelled==1,"escort beats the same attack")
	var lake=sim.provinces[7].spirits
	lake.advance(7)
	sim.hero=C.new(20)
	sim.hero_point=lake.vaults[0].point
	var x=sim.society.expeditions
	check(x.hint(sim).contains("тайное") and not x.actions(sim).is_empty(),"hero sees a regional trial")
	x.act(sim,"vault"+str(lake.rune(0)))
	check(lake.stats.loot==1 and not lake.opened(0),"hero beats NPCs to local treasure")
	lake.advance(135)
	var home:Dictionary=lake.grounds.filter(func(t):return t.lord)[0]
	sim.hero_point=lake.free[home.ruler].point
	var target:Dictionary=lake.markers(sim.hero_point,0.5)[0]
	lake.free[home.ruler].rest_day=0
	lake.watch_hero(sim)
	check(lake.free[home.ruler].has("strike"),"lord can attack the hero")
	var restored:=H.new(sim.provinces[7].land,135)
	check(restored.restore_world(lake.save_state()),"combat state survives reload")
	sim.hero_point=lake.free[target.id].point
	lake.counter(sim,target,10000000.0)
	check(not lake.free.has(target.id) and not lake.target_point(target).is_finite(),"hero counterattack resolves once")
	var remote=m.wilds[6]
	m.release_companions(sim,6,owner,remote.sites[0].point)
	check(remote.free.has(uid) and c.companion.species<0,"release across ownership boundaries")
	check_delivery(m)
	if not failed:print("PASS: habitats, hunts, succession, contracts, vaults, travel, hero combat, saves")
	quit(1 if failed else 0)

func check_delivery(m) -> void:
	var den=m.wilds[8]
	den.advance(100)
	var g:Dictionary=den.grounds.filter(func(a):return a.lord)[0]
	m.day=100
	den.free[g.ruler].rest_day=0
	var p:={"key":1,"rank":1,"cultivation":C.new(1)}
	for k in 100:
		p.uid=str(k)
		if posmod(hash([p.uid,g.ruler,100]),100)<30:break
	var v:={"members":[p],"point":g.point}
	Trade.open(v)
	var f:Dictionary=v.freight
	f.trip={"to":8,"site":-1,"mode":2,"days":2,"due":101,"carrier":1,"guard":0,"back":false,"cargo":6}
	Trade.tick(sim,8,v)
	check(f.trip.cargo==6 and den.stats.caravans==0,"flight over a pack is safe")
	f.trip.mode=0
	Trade.tick(sim,8,v)
	check(f.trip.cargo==2 and f.beast_loss==4 and not f.robbed and den.stats.lost==4,"goods come from manifest and are not counted as bandit losses")
	check(f.warning.to==8 and f.warning.until==118,"trade route learns of the pack")
	Trade.tick(sim,8,v)
	check(f.trip.cargo==2 and den.stats.caravans==1,"one loss per pack per day")
