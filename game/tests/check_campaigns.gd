extends SceneTree

const Sim = preload("res://world_simulation.gd")
const Generator = preload("res://world_generator.gd")
const F = preload("res://regional_factions.gd")
const War = preload("res://faction_campaigns.gd")
const Council = preload("res://sect_council.gd")
const Resident = preload("res://town_resident.gd")
const C = preload("res://cultivation_state.gd")
const Town = preload("res://region17_town.gd")
var sim := Sim.new()
var failed := false

func check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL ",label)

func officer(job: StringName) -> Resident:
	for p in sim.residents:
		if p.office == job:
			return p
	return null

func _initialize() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var start := sim.save_state()
	var s := sim.society
	var w := s.campaigns
	w.dispatch(s,2,null)
	var scout := officer(&"crimson_scout")
	check(w.duty.has(scout) and w.duty[scout].ids.size() == 2, "Two-person reconnaissance")
	check(sim.restore_state(sim.save_state()),"Patrol save")
	s = sim.society
	w = s.campaigns
	scout = officer(&"crimson_scout")
	check(w.duty.has(scout) and scout.task == War.TASK,"Patrol restored")
	s.factions.set_war(1,F.CRIMSON,false)
	w.advance(s,2,8,null)
	check(w.groups[0].back, "Ceasefire recalls patrol")
	s.damage_person(scout, 1.0e8)
	Council.meet(s,F.CRIMSON,3,null)
	check(not w.duty.has(scout) and officer(&"crimson_scout") != null and officer(&"crimson_scout") != scout, "Replace fallen scout")
	check(sim.restore_state(start), "Reset")
	s = sim.society
	w = s.campaigns
	# Founding guards start on scripted routes until they take their first shift.
	for guard in s.living:
		if guard.paid_guard and guard.room < 0:
			guard.managed = true
			guard.task = &"idle"
	w.alerts[0] = 9
	w.dispatch(s,1,null)
	check(w.has_order("envoy",0) and not w.has_order("joint",0),"Lord sends a physical messenger")
	if w.has_order("envoy",0):
		var envoy: Resident = s.all_people[w.groups[0].ids[0]]
		envoy.point = Town.SECT_COURT
		w.advance(s,1,11,null)
		check(w.has_order("joint",0) and w.duty[envoy].ids.size() >= 2, "Guard and disciples march together")
		check(sim.restore_state(sim.save_state()), "Joint party save")
	check(sim.restore_state(start), "Reset")
	s = sim.society
	w = s.campaigns
	var team := w.volunteers(s,F.CRIMSON,3,null)
	w.issue(s,"intercept",F.CRIMSON,1,War.ROAD,team,2)
	var trader := s.new_traveler(War.ROAD)
	trader.task = &"merchant"
	trader.merchant_destination = 1
	trader.silver = 100
	s.add_person(trader)
	var raider := team[0]
	raider.point = War.ROAD + Vector2.UP
	s.index_gate_traffic()
	var before := raider.silver
	var treasury: int = s.economy.books[F.CRIMSON].silver
	check(w.intercept(s,raider) and trader.silver == 67 and raider.silver == before+8 and s.economy.books[F.CRIMSON].silver == treasury and trader.merchant_robbed, "Loot in transit")
	check(not w.intercept(s,raider) and trader.silver == 67,"No double payment")
	raider.point = Town.CRIMSON_COURT
	w.advance(s,0,1,null)
	check(s.economy.books[F.CRIMSON].silver == treasury+25,"Deposit at home")
	check(sim.restore_state(start),"Reset")
	s = sim.society
	w = s.campaigns
	team = w.volunteers(s,F.BRANCHES,2,null)
	w.issue(s,"patrol",F.BRANCHES,1,War.ROAD,team,2)
	var foe := officer(&"crimson_head")
	foe.point = team[0].point + Vector2.DOWN
	check(w.retreat_if_outmatched(s,team[0],foe) and w.duty[team[1]].back,"Outnumbered in strength, whole party withdraws")
	check(sim.restore_state(start),"Reset")
	s = sim.society
	var pupil := s.new_traveler(Town.CRIMSON_COURT)
	s.add_person(pupil)
	check(s.apply_to_sect(pupil,C.CRIMSON),"New pupil")
	pupil.point = Town.CRIMSON_COURT
	pupil.moving = false
	s.advance_applicant(pupil,10)
	pupil.cultivation = C.new(40,1.0,false)
	pupil.cultivation.traits = pupil.traits
	pupil.cultivation.manual_levels[C.CRIMSON] = 40
	pupil.cultivation.select_manual(C.CRIMSON)
	var head := officer(&"crimson_head")
	Council.meet(s,F.CRIMSON,9,null)
	check(pupil.office == &"crimson_elder","Core or higher can become elder")
	Council.meet(s,F.CRIMSON,10,null)
	check(pupil.office == &"crimson_head" and head.office == &"crimson_elder" and head.alive,"Challenge changes leadership")
	check(pupil.scrolls[C.CRIMSON] == 1 and head.scrolls[C.CRIMSON] == 0,"Single school scroll")
	var successor := pupil.person_name
	check(sim.restore_state(sim.save_state()) and officer(&"crimson_head").person_name == successor,"Succession persists")
	s = sim.society
	var old_head := s.sect.find_member(&"sect_head")
	s.damage_person(old_head,1.0e8)
	Council.meet(s,F.BRANCHES,11,null)
	check(s.sect.find_member(&"sect_head") != null and sim.restore_state(sim.save_state()),"Three Branches succession")
	check(sim.restore_state(start), "Reset before crowded departure")
	check_departure()
	print("Campaign checks ", "FAILED" if failed else "passed")
	quit(int(failed))

func check_departure() -> void:
	var s := sim.society
	var scout := officer(&"crimson_scout")
	var origin := Town.CRIMSON_COURT + Vector2(0, 18)
	scout.point = origin
	scout.task = War.TASK
	s.set_route(scout, PackedVector2Array([War.NORTH]))
	# All full-length steps end on another pupil, but short steps can pass.
	var stride := Vector2.DOWN * scout.walking_speed() * 5.0
	for angle in [0.0, 0.57, -0.57, 1.11, -1.11, 1.52, -1.52]:
		s.add_person(s.new_traveler(origin + stride.rotated(angle)))
	s.index_gate_traffic()
	s.move_person(scout, 5.0)
	check(scout.point.distance_to(origin) > 1.0, "Patrol leaves a crowded courtyard on a long tick")
