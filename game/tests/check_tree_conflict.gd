extends "res://tests/check_sect_pharmacy.gd"

const W = Sim.Society.Campaigns.Warrants
const Post = Sim.Society.Post

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	initial = sim.save_state()
	test_wildlife()
	for side in P.SIDES:
		test_market(side)
		test_officer(side)
		test_losses(side)
		test_reinforcements(side)
		test_warrant(side)
	if not failed:
		print("PASS: ancient founders, +30% growth, capture escalation, protected fruit, notices, hero and NPC recovery")
	quit(1 if failed else 0)

func test_wildlife() -> void:
	var w := sim.wildlife
	var ranks: Array[int] = []
	for b in w._beasts.values():
		if b.starting_rank >= 21:
			ranks.append(b.rank)
			check(b.display_name().begins_with("Древний") and b.hp == b.max_hp() and b.qi == b.max_qi(),"Ancient founder")
			check(P.Loot.drops(b.kind,b.rank)[P.CORE] == 1,"Founders yield cores")
	check(ranks == w.ANCIENT_RANKS,"All six founders")
	check(w.rank_for_age(0,23) == 0 and w.rank_for_age(0,24) == 1 and w.rank_for_age(0,300) == 13,"Fractional speed")
	check(w.rank_for_age(11,231) == 21 and w.rank_for_age(30,300) == 30,"Founder advantage and cap")
	for side in P.SIDES:
		var s := sim.society
		s.pharmacy.stock[side][8] = 1
		s.pharmacy.stock[side][7] = 3
		s.pharmacy.expedition(s,side,null)
		check(s.campaigns.groups.any(func(g): return g.side == side and g.kind == "core_hunt"),"Hunt reachable")
	var count := w._beasts.size()
	w.advance(0.0,24)
	check(w.visible_beast(0).rank == 1 and w._beasts.size() == count,"Age before birth cycle")
	w.advance(0.0,30)
	check(w._beasts.size() == count + w._dens.size()*7,"Birth cycle unchanged")

func test_market(side: int) -> void:
	check(sim.restore_state(initial),"Reset market")
	var s := sim.society
	var p := pupil(side)
	p.life.goods[4] = 1
	p.point = P.brewer(s,side).point
	s.market.funds[0] = 100000
	check(not s.free_to_sell_herbs(p,0),"No departure to market")
	s.trade_surplus(p,0,true)
	check(p.life.goods[4] == 1 and s.pharmacy.offer(s,p),"Fruit reserved even on existing sale")

func test_officer(side: int) -> void:
	check(sim.restore_state(initial),"Reset senior recovery")
	var s := sim.society
	for p in s.living:
		if F.of(p) != side or p.office not in [&"elder",&"crimson_elder",&"mentor"] or P.teacher(p):
			continue
		p.life.goods[4] = 1
		p.point = P.brewer(s,side).point
		check(s.pharmacy.offer(s,p),"Senior returns recovered fruit")
		force_roll(0)
		update()
		check(p.life.goods[4] == 0 and p.merits != null and p.merits.balance == P.REWARD,"Officers deposit fruit")
	check(sim.restore_state(sim.save_state()),"Senior merits survive reload")

func test_losses(side: int) -> void:
	check(sim.restore_state(initial),"Reset losses")
	var s := sim.society
	Post.dispatch(s,7,null)
	for g in s.campaigns.groups:
		if g.side == side:
			for id in g.ids.duplicate():
				s.damage_person(s.all_people[id],1e9,true)
			check(s.campaigns.tree_failures[side] == 1,"Wipeout counts once")
			break
	s.factions.set_war(F.CRIMSON,F.BRANCHES,false)
	update()
	var opponent := F.CRIMSON if side == F.BRANCHES else F.BRANCHES
	check(s.campaigns.tree_failures[opponent] == 0,"Truce is not a defeat")

func test_reinforcements(side: int) -> void:
	check(sim.restore_state(initial),"Reset tree")
	var s := sim.society
	var c := s.campaigns
	for i in 3:
		Post.dispatch(s,7+i*15,null)
		var team: Dictionary = {}
		for g in c.groups:
			if g.side == side and not g.back and not g.ids.is_empty():
				team = g
		check(not team.is_empty() and team.ids.size() == i+2,"Larger assault %d/%d" % [side,i])
		if team.is_empty():
			return
		if i == 2:
			var elder := s.all_people[team.ids[-1]]
			check(Post.elder(elder) and not P.teacher(elder),"Non-brewing elder")
			check(sim.restore_state(sim.save_state()),"Restore escalation and expedition")
			s = sim.society
			c = s.campaigns
			team = c.duty[s.all_people[team.ids[0]]]
			check(c.tree_failures[side] == 2,"Persist losses")
			var guard := s.all_people[team.ids[0]]
			guard.point = team.goal
			Post.station(s,team,guard,false)
			check(c.tree_failures[side] == 0 and Post.owner(s) == side,"Reset after capture")
			return
		c.recall(s,team,"retreat")
		for id in team.ids.duplicate():
			c.release(s,s.all_people[id])
		check(c.tree_failures[side] == i+1,"One defeat per expedition")

func test_warrant(side: int) -> void:
	check(sim.restore_state(initial),"Reset warrant")
	var s := sim.society
	var target := pupil(side)
	var index := s.all_people.find(target)
	target.point = P.brewer(s,side).point
	target.life.birth_day = -(target.life.years(target.cultivation)-1)*60
	target.life.goods[4] = 1
	check(s.pharmacy.offer(s,target),"Offer before flight")
	force_roll(0)
	update()
	check(target.deserted_sects.has(side) and target.wanted_by.is_empty(),"No automatic bounty")
	var head := P.head(s,side)
	var home := head.point
	head.point += Vector2.UP * 100
	W.review(s,1,null)
	check(target.wanted_by.is_empty(),"Leader required")
	head.point = home
	W.review(s,2,null)
	W.review(s,3,null)
	check(target.wanted_by.size() == 1 and W.bulletin(s,side).contains(target.person_name),"Posted once")
	check(s.campaigns.groups.filter(func(g): return g.kind == "pursuit").size() == 1,"One search party")
	var snapshot := sim.save_state()
	check(sim.restore_state(snapshot),"Restore warrant and pursuit")
	s = sim.society
	target = s.all_people[index]
	check(not sim.hostile_to_hero(target),"Neutral outsider")
	s.factions.hero = side
	sim.admission.branch = C.CRIMSON if side == F.CRIMSON else C.FIRE
	sim.admission.joined = true
	sim.hero.learn_manual(sim.admission.branch)
	check(sim.hostile_to_hero(target),"Personal hostility")
	sim.hero_point = target.point
	for i in 2:
		sim.region_damage({"type":"person","person":target},1e9)
	check(not target.alive and target.wanted_by.is_empty(),"Warrant closed")
	check((s.pharmacy.crimson_merits if side == F.CRIMSON else sim.merits.balance) == W.BOUNTY,"Hero credited once")
	check(s.remains[-1].longevity[4] == 1 and s.pharmacy.stock[side][8] == 0,"No remote credit")
	check(sim.restore_state(snapshot),"Reset to NPC pursuit")
	s = sim.society
	target = s.all_people[index]
	var team: Dictionary = s.campaigns.groups.filter(func(g): return g.kind == "pursuit")[0]
	var hunter := s.all_people[team.ids[0]]
	hunter.point = target.point
	s.index_gate_traffic()
	check(s.factions.engage(s,hunter),"Pursuer engages a neutral fugitive")
	s.damage_person(target,1e9,false,false,"",hunter.point,null,hunter)
	check(hunter.merits != null and hunter.merits.earned == W.BOUNTY and team.success,"NPC credited")
	check(sim.restore_state(sim.save_state()),"Save after death")
	s = sim.society
	hunter = s.all_people[team.ids[0]]
	s.credit_loot(hunter,s.take_loot(hunter.point,s.LOOT_REACH))
	check(hunter.life.goods[4] == 1,"Fruit recovered")
	update()
	hunter.point = P.brewer(s,side).point
	update()
	force_roll(99)
	update()
	check(hunter.merits.earned == W.BOUNTY + P.REWARD + Sim.Society.Economy.SERVICE and s.pharmacy.stock[side][8] == 1,"Separate handover reward")
