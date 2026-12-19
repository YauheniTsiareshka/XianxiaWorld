extends SceneTree

const Sim = preload("res://world_simulation.gd")
const Generator = preload("res://world_generator.gd")
const F = preload("res://regional_factions.gd")
const R = F.Roster
const Resident = preload("res://town_resident.gd")
var w := Sim.new()
var failed := false

func check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL: ",label)

func act(id: String) -> String:
	return w.society.factions.rule.act(w,id)

func restore() -> bool:
	return w.restore_state(bytes_to_var(var_to_bytes(w.save_state())))

func _initialize() -> void:
	w.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	w.hero = Sim.Cultivation.new(21,1.0,false)
	w.silver = 3000
	var initial := w.save_state()
	check(restore(),"initial state")
	city()
	check(w.restore_state(initial),"reset for springs")
	spring()
	check(w.restore_state(initial),"reset for founding")
	founding()
	check(w.restore_state(initial),"reset for siege")
	siege()
	if not failed:
		print("PASS: diplomacy, lordship, capture, siege, founding, rebuilding, succession and saves")
	quit(1 if failed else 0)

func city() -> void:
	var s := w.society
	var f := s.factions
	var r := f.rule
	w.hero_point = w.town.portals[0]
	check(not r.status(w).is_empty() and not r.options(w).is_empty(),"founding described")
	f.hero = 0
	var before := s.treasuries[0]
	act("lead/0")
	check(r.leader == 0 and s.treasuries[0] == before+1000 and w.silver == 2000,"lord invests")
	act("lead/0")
	check(w.silver == 2000,"stale button")
	act("ally/1")
	r.treaty(s,"war",2,0)
	check(r.allied(1,0) and f.enemies(1,2) and f.enemies(2,0),"defense treaty")
	act("peace/2")
	check(not f.enemies(0,2),"peace")
	act("break/1")
	act("war/1")
	var result := act("mine_claim/1")
	check(r.deployed(s,0),result)
	if not r.deployed(s,0):
		return
	var g: Dictionary = s.campaigns.groups.back()
	check(restore(),"city deployment")
	s = w.society
	g = s.campaigns.groups.back()
	act("peace/1")
	s.campaigns.advance(s,0,1.0,null)
	check(g.back and s.mines.owners[1] == 1,"ceasefire recalled guards")
	s.factions.hero = -1
	check(s.factions.rule.leader == -1,"membership clears office")

func spring() -> void:
	var s := w.society
	var rule := s.factions.rule
	rule.council(s)
	check(rule.allied(0,1),"autonomous defensive pact")
	rule.daily(s,5,null)
	check(rule.deployed(s,0),"first autonomous mission")
	if not rule.deployed(s,0):
		return
	var g: Dictionary = s.campaigns.groups.back()
	check(g.kind == "spring_claim","city chose a spring")
	s.index_gate_traffic()
	for tick in 240:
		w.elapsed += 1.0
		s.now = w.elapsed
		for id in g.ids:
			s.move_person(s.all_people[id],1.0)
		s.campaigns.advance(s,0,1.0,null)
		if g.back:
			break
	check(g.success,"guards walk to the spring and hold it")
	var site: int = g.target
	check(rule.springs[site] == 0,"city claimed a spring")
	check(restore(),"spring rights persisted")
	s = w.society
	var cash := s.treasuries[0]
	s.factions.rule.daily(s,6,null)
	check(s.treasuries[0] == cash + F.Rule.YIELD,"spring provides income")

func hold(g: Dictionary) -> void:
	var s := w.society
	for id in g.ids:
		s.all_people[id].point = g.goal
	s.index_gate_traffic()
	s.campaigns.advance(s,0,1.0,null)
	check(g.has("claim_since") and not g.back,"hold must take time")
	w.elapsed += s.DAY/8.0
	s.now = w.elapsed
	s.campaigns.advance(s,0,1.0,null)
	check(g.back and g.success,"sustained occupation")

func founding() -> void:
	var side := R.keys.find("sect/water")
	var s := w.society
	check(s.economy.books[side].closed,"vacant school")
	act("found/%d" % side)
	check(s.economy.books[side].closed,"must visit court")
	w.hero_point = R.court(side)
	act("found/%d" % side)
	check(s.factions.rule.leader == side and w.admission.joined and s.economy.books[side].silver == 1500,"new sect")
	check(restore(),"school round trip")
	s = w.society
	check(s.factions.rule.leader == side,"leadership restored")
	act("war/0")
	var result := act("mine_claim/0")
	check(s.factions.rule.deployed(s,side),result)
	if not s.factions.rule.deployed(s,side):
		return
	hold(s.campaigns.groups.back())
	check(s.mines.owners[0] == side and not s.mines.accessible(s,0,0),"enemy locked out")
	check(restore(),"sect mine rights persisted")
	s = w.society
	act("peace/0")
	var miner := s.new_traveler(s.Mines.POINTS[0])
	miner.home_city = 0
	miner.task = &"mine_trip"
	s.add_person(miner)
	var bank: int = s.economy.books[side].silver
	s.mines.shift_day[0] = 0
	s.mines.work(s,miner,0)
	s.now += s.Mines.SECONDS*s.Mines.JOB_SIZE
	s.mines.work(s,miner,0)
	check(s.economy.books[side].silver == bank+s.Mines.ROYALTY*s.Mines.JOB_SIZE,"royalties to monastery")
	var snapshot := s.factions.save_state()
	snapshot.rule.leader = 0
	check(not F.new().restore(snapshot),"bad office rejected")
	snapshot = s.factions.save_state()
	snapshot.rule.alliances.append(s.factions.wars[0])
	check(not F.new().restore(snapshot),"allied enemy rejected")

func siege() -> void:
	var s := w.society
	var f := s.factions
	f.hero = F.CRIMSON
	f.rule.leader = F.CRIMSON
	var cash := s.treasuries[1]
	var result := act("siege/1")
	check(f.rule.deployed(s,F.CRIMSON),result)
	if not f.rule.deployed(s,F.CRIMSON):
		return
	var g: Dictionary = s.campaigns.groups.back()
	hold(g)
	check(s.treasuries[1] < cash and not f.enemies(F.CRIMSON,1),"siege ends with tribute")
	for id in g.ids:
		s.all_people[id].point = R.court(F.CRIMSON)
	s.campaigns.advance(s,0,1.0,null)
	result = act("assault/%d" % F.BRANCHES)
	check(f.rule.deployed(s,F.CRIMSON),result)
	if not f.rule.deployed(s,F.CRIMSON):
		return
	g = s.campaigns.groups.back()
	for id in g.ids:
		s.all_people[id].point = g.goal
	s.index_gate_traffic()
	s.campaigns.advance(s,0,1.0,null)
	check(not g.has("claim_since"),"defenders block assault")
	for p: Resident in s.living:
		if F.of(p) == F.BRANCHES:
			p.point += Vector2(70,0)
	s.index_gate_traffic()
	hold(g)
	check(s.economy.books[F.BRANCHES].closed and not f.enemies(F.BRANCHES,F.CRIMSON),"siege disbanded sect")
	f.hero = -1
	check(restore(),"ruins persisted")
	w.hero_point = R.court(F.BRANCHES)
	act("found/%d" % F.BRANCHES)
	check(w.admission.three_branches_member() and restore(),"rebuilt Three Branches saved")
	act("resign/%d" % F.BRANCHES)
	act("lead/%d" % F.BRANCHES)
	check(w.society.factions.rule.leader == -1,"merits needed")
	w.merits.earned = 100
	act("lead/%d" % F.BRANCHES)
	check(w.society.factions.rule.leader == F.BRANCHES,"promoted to head")
