extends "res://tests/check_domains.gd"

const Front=preload("res://regional_sieges.gd")

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var m:=sim.migration
	var r:=m.realms
	var sites:Array=m.growth.areas[1].villages
	var city:=seed_site(1)
	var village:=seed_site(1)
	city.city=1
	city.lord=city.members[0].key
	city.master=city.members[1].key
	city.sect="Хранители"
	city.paid=6
	city.treasury=180
	for p in city.members.slice(2,8):p.student=true
	for i in 22:m.gangs.join(m,1,m.passenger(1,1))
	var groups:Array=m.bands[1]
	var fort:Dictionary=groups[0]
	var mate:Dictionary=groups[1]
	m.day=9
	for g in groups:m.gangs.elect(g)
	fort.wins=2
	fort.labour=100
	fort.supplies=80
	m.domains.forge(sim,1,fort,m.day)
	Front.diplomacy(sim,1,groups,sites,m.day)
	check(fort.ally==mate.id and mate.ally==fort.id and r.stats.pacts==1,"mutual pact")
	m.day=17
	fort.wall=1
	fort.phase="ambush"
	fort.target=1
	fort.distance=4
	fort.due=m.day+3
	Front.alert(fort,m.day,m.day+10)
	check(fort.phase=="return" and fort.due==19,"lookouts recall an ambush")
	Front.send_help(sim,1,fort,m.day,m.day+10)
	check(mate.aiding==fort.id and Front.support(sim,1,fort,m.day).is_empty(),"no instant ally")
	fort.phase="camp"
	fort.target=-1
	m.day=mate.arrival
	check(Front.support(sim,1,fort,m.day)==mate,"reinforcements arrive")
	var commander:Dictionary=Front.patrol(city,false,m.day)[0]
	var before:int=fort.supplies
	var stock:int=city.stock
	for day in 100:
		var score:=posmod(hash([commander.key,fort.id,day,"deal"]),100)
		if score>=64:
			check(not Front.bargain(sim,1,fort,city,commander,day) and fort.supplies==before,"no charge after refusal")
			break
	for day in 100:
		var score:=posmod(hash([commander.key,fort.id,day,"deal"]),100)
		if score<28 and not r.stats.bribes or score>=28 and score<64 and not r.stats.ransoms:
			Front.bargain(sim,1,fort,city,commander,day)
	check(r.stats.bribes==1 and r.stats.ransoms==1,"two distinct bargains")
	check(commander.gifts==6 and city.stock+city.rations-stock==16 and before-fort.supplies==22,"goods conserved")
	# Resolve an unfavourable assault with real defenders on both sides.
	var guards:=Front.patrol(city,false,m.day)
	var monks:=Front.patrol(city,true,m.day)
	var population:int=city.members.size()
	var outlaws:int=m.outlaws(1)
	r.sieges[1]={"target":fort.id,"since":fort.fort,"city":0,"school":0,"power":12,"due":m.day,
		"guards":guards.map(func(p):return p.key),"students":monks.map(func(p):return p.key)}
	r.stats.expeditions+=1
	Front.battle(sim,1,sites,groups,m.day)
	check(r.stats.repelled==1 and r.stats.relief==1 and fort.wins==3,"ally joins the defence")
	check(population-city.members.size()==r.stats.army_deaths and outlaws-m.outlaws(1)==r.stats.band_deaths,"real losses")
	var wounded:int=city.members.filter(func(p):return p.get("hurt",0)>m.day).size()
	check(wounded==r.stats.army_wounds and wounded>0,"injuries recorded on people")
	var fit:=Front.patrol(city,true,m.day)+Front.patrol(city,false,m.day)
	check(fit.all(func(p):return p.get("hurt",0)<=m.day),"wounded sit out")
	var saved:=m.save_state()
	var loaded:=Sim.Migration.new()
	loaded.setup(sim.region_layout,sim.terrain.coast,sim.distant)
	check(loaded.restore(saved,m.day) and loaded.save_state()==saved,"pact, warning, gifts and wounds survive reload")
	# Keep the ally after leaving the gang and redirect its attacks.
	m.day+=14
	mate.aiding=0
	fort.wall=2
	fort.tithe=10
	fort.supplies=90
	m.domains.take(sim,1,fort,village,m.day)
	for i in maxi(0,14-fort.members.size()):m.gangs.join(m,1,m.passenger(1,m.day))
	r.daily(sim,1,groups)
	var former:Dictionary=sites.back()
	check(former.from_fort==fort.id and former.contact==mate.id,"lord remembers ally")
	var goods:int=former.stock+mate.supplies
	m.day+=7
	Front.diplomacy(sim,1,groups,sites,m.day)
	check(r.stats.contacts==1 and r.stats.subsidies==1 and mate.patron_id==fort.id,"actual secret support")
	check(former.stock+mate.supplies==goods and Front.protected_by_lord(mate,sites,village) and Front.protected_by_lord(mate,sites,former),"sponsor and subjects are spared")
	former.lord=0
	Front.diplomacy(sim,1,groups,sites,m.day+1)
	check(not mate.patron_id and not former.contact,"succession ends personal arrangement")
	if not failed:print("PASS: scouts, reinforcements, defence, casualties, bribe, ransom, secret patron, save")
	quit(int(failed))
