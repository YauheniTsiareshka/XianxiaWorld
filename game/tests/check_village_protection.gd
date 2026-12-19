extends "res://tests/check_hundred_days.gd"

const W = Sim.Society.Campaigns
const P = W.Protection
const F = Sim.Factions
var initial: Dictionary

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	initial = sim.save_state()
	for side in [F.CRIMSON,F.BRANCHES]:
		contest(side)
	if not failed:
		print("PASS: village control, tribute, reserve, truce, death, recapture, saved guard and claim")
	quit(1 if failed else 0)

func contest(side: int) -> void:
	check(sim.restore_state(initial),"Reset")
	var s := sim.society
	var rival := F.BRANCHES if side == F.CRIMSON else F.CRIMSON
	P.dispatch(s,4,null)
	var first: Dictionary
	var other: Dictionary
	for g in s.campaigns.groups:
		if g.side == side:
			first = g
		elif g.side == rival:
			other = g
	check(first.ids.size() == 2 and other.ids.size() == 2,"Both sects send a pair")
	check(P.watch(s).is_empty(),"No remote claim")
	var captain: int = first.ids[0]
	var challenger: int = other.ids[0]
	s.all_people[captain].point = P.POST
	P.advance(s,first,null)
	check(P.watch(s).is_empty() and first.has("claim_since"),"Hold before claiming")
	check(sim.restore_state(sim.save_state()),"Save ongoing claim")
	s = sim.society
	s.now += s.DAY / 12.0
	sim.elapsed = s.now
	P.advance(s,s.campaigns.duty[s.all_people[captain]],null)
	check(P.watch(s).get("side") == side,"First protector")
	s.village.treasury = P.RESERVE + 500
	var ledger: Dictionary = s.economy.books[side]
	var before: int = ledger.silver
	s.last_day = 5
	s.now = s.DAY * 5.0
	sim.elapsed = s.now
	P.tribute(s,5)
	P.tribute(s,5)
	check(s.village.treasury == P.RESERVE + 450 and ledger.silver == before+50 and ledger.tribute == 50,"Pay once out of the surplus")
	var saved := sim.save_state()
	check(sim.restore_state(saved),"Guard survives reload")
	s = sim.society
	P.tribute(s,5)
	check(s.village.treasury == P.RESERVE + 450 and P.watch(s).get("side") == side,"No duplicate payment after reload")
	var p := s.all_people[challenger]
	p.point = P.POST + Vector2.UP
	other = s.campaigns.duty[p]
	P.advance(s,other,null)
	P.tribute(s,10)
	check(not other.has("claim_since") and s.village.treasury == P.RESERVE + 450,"No capture or tribute while contested")
	s.damage_person(s.all_people[captain],1e9,true)
	check(P.watch(s).is_empty(),"No phantom guard")
	P.advance(s,other,null)
	s.now += s.DAY / 12.0
	P.advance(s,other,null)
	check(P.watch(s).get("side") == rival,"Rival takes control")
	P.tribute(s,15)
	check(s.economy.books[rival].tribute == 45 and s.economy.books[side].tribute == 50,"New owner receives next tribute")
	s.village.treasury = P.RESERVE - 20
	P.tribute(s,20)
	check(s.village.treasury == P.RESERVE - 20,"Do not raid operating reserves")
	check(sim.restore_state(saved),"Restore before peace")
	s = sim.society
	s.factions.set_war(side,rival,false)
	other = s.campaigns.duty[s.all_people[challenger]]
	P.advance(s,other,null)
	check(other.back and P.watch(s).get("side") == side,"Truce recalls challenger")
	for member in s.campaigns.volunteers(s,rival,99,null):
		member.mountain_id = 0
	s.factions.set_war(side,rival,true)
	P.dispatch(s,10,null)
	var leaders := s.campaigns.groups.filter(func(g): return g.kind == P.MISSION and g.side == rival and not g.back)
	check(leaders.size()==1 and leaders[0].ids.size()==1 and s.Post.elder(s.all_people[leaders[0].ids[0]]) and not s.Pharmacy.teacher(s.all_people[leaders[0].ids[0]]),"Free elder can lead when pupils unavailable")
	var invalid := saved.duplicate(true)
	for g in invalid.region.society.campaigns.groups:
		if g.kind == P.WATCH:
			g.goal += Vector2.RIGHT
	check(not sim.restore_state(invalid),"Reject a forged watch position")
