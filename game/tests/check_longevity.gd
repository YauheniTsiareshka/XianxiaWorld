extends "res://tests/check_hundred_days.gd"

const C = Sim.Cultivation
const Life = Sim.Life
const Market = Sim.Market
const A = C.Alchemy
const Funds = Sim.Society.Finances
const Scroll = preload("res://wanderer_scroll.gd")
const YEAR = Life.YEAR
const F = Sim.Society.Factions
const Post = Sim.Society.Post

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var initial := sim.save_state()
	test_doses()
	test_grove()
	check(sim.restore_state(initial), "Restore after harvesting")
	test_brew()
	check(sim.restore_state(initial), "Restore before trading")
	test_trade()
	check(sim.restore_state(initial), "Restore before independent brewing")
	test_independent()
	check(sim.restore_state(initial), "Restore before expedition")
	test_expedition()
	check(sim.restore_state(initial), "Restore before lord")
	test_lord()
	if not failed:
		print("PASS: longevity, crafting, stock, priorities, harvest, factions, succession of doses, saving and UI")
	quit(1 if failed else 0)

func test_doses() -> void:
	var l := Life.new()
	l.goods.fill(4)
	var c := C.new(10)
	var before := l.last_day(c)
	for days in [180,90,45,0]:
		check(l.consume(0,c) == days, "Halve in days, stop after three")
	check(l.last_day(c) == before + 315 and l.goods[0] == 1 and l.age(0) == 16, "Extend life without aging")
	c.rank = 21
	check(l.gain(0,c) == 0 and l.gain(1,c) == 300 and l.years(c) == 505, "Core discounts and retention")
	c.rank = 31
	check(l.gain(1,c) == 0 and l.gain(2,c) == 900, "Soul discounts")
	var state := l.save_state()
	check(l.restore(state,0,true) and l.extra_days == 315, "Fractional years persist")
	state.doses[0] = 4
	check(not l.restore(state,0,true), "Reject invalid tolerance")
	var mortal := sim.hero_life
	mortal.goods[0] = 1
	var age := mortal.age(0)
	check(sim.consume_longevity(0) and mortal.age(0) == age, "A mortal can use a pill")
	sim.hero.learn_manual(0)
	check(mortal.years(sim.hero) == 123, "Retain bonus on becoming cultivator")
	sim.hero_life.birth_day = -122 * YEAR
	check(mortal.failure_is_fatal(0, sim.hero), "Last year")
	mortal.goods[0] = 1
	check(sim.consume_longevity(0) and not mortal.failure_is_fatal(0,sim.hero), "Extra time protects last attempt")

func test_grove() -> void:
	var grove := sim.society.grove
	print("Forest sites ",grove.points)
	check(grove.points.size() == grove.ROOTS + 1, "One tree and eight roots")
	for i in grove.points.size():
		sim.hero_point = grove.points[i]
		check(sim.is_regional_land(sim.hero_point) and sim.nearby_longevity() == i and sim.interact_region(), "Reachable forest find")
		check(sim.nearby_longevity() == -1, "No double harvest")
	check(sim.hero_life.goods.slice(3) == PackedInt32Array([8,1]), "Separate material stacks")
	check(sim.restore_state(sim.save_state()), "Save harvest clocks")
	var saved := sim.society.grove
	check(saved.points == grove.points and saved.ready == grove.ready, "Same places and dates")
	for i in [0,1]:
		var days := 300 if i == 0 else 60
		check(saved.nearby(saved.points[i],2,days-1) == -1 and saved.nearby(saved.points[i],2,days) == i, "Exact regrowth date")

func test_brew() -> void:
	var c := C.new(30)
	sim.hero = c
	c.learn_manual(C.SOUL_ALCHEMY)
	c.manual_levels[C.SOUL_ALCHEMY] = 30
	c.alchemy.skill = 100
	sim.herbs = PackedInt32Array([0,3,3,2])
	sim.beast_materials[Sim.BeastLoot.Item.CORE] = 5
	sim.spirit_herbs = PackedInt32Array([1,1])
	sim.hero_life.goods = PackedInt32Array([0,0,0,4,1])
	for i in 3:
		check(c.alchemy.learn(8+i) and sim.brew_pill(8+i) and sim.pill_owned(8+i) == 1, "Brew one of each")
	check(sim.ingredients().count(0) == A.MATERIALS.size(), "Consume exact ingredients")
	var ui := Scroll.new()
	ui.simulation = sim
	root.add_child(ui)
	ui.show_page(Scroll.Page.BACKPACK)
	ui.select_item(ui.occupied_slots.size()-1)
	check(ui.bag_action.visible and not ui.bag_action.disabled, "Pill in bag")
	ui.bag_action.pressed.emit()
	check(sim.hero_life.extra_days == 30*YEAR and sim.hero_life.goods[2] == 0, "Use through backpack")
	ui.free()
	check(sim.restore_state(sim.save_state()), "Persist brewed pills and years")

func test_trade() -> void:
	var s := sim.society
	var m := sim.market
	var seller := s.office_holder(1, &"alchemist")
	sim.hero_point = seller.point
	sim.silver = 10000
	check(sim.buy_alchemy(1,8) and sim.hero.alchemy.knows(8), "Recipe from alchemist")
	sim.hero_life.goods[3] = 1
	check(sim.sell_herbs(1,6,1) and m.spirit_stock[1][2] == 1, "Sell ginseng")
	m.herb_stock[1] = PackedInt32Array([0,3,3,0])
	m.spirit_stock[1][1] = 1
	seller.cultivation.alchemy.skill = 100
	m.brew_daily(1)
	check(m.stock[1][Market.LIFE_FIRST] == 1 and m.spirit_stock[1][1] == 0, "Shop produces real supply")
	check(sim.market_buy(1,&"longevity_0") and sim.hero_life.goods[0] == 1, "Buy finished pill")
	check(sim.sell_pill(1,8,m.pill_bid(1,8)) and sim.hero_life.goods[0] == 0, "Sell it back")
	var p := s.new_traveler(seller.point + s.SHOP_COUNTER_OFFSET)
	p.home_city = 1
	p.cultivation = C.new(10)
	p.silver = 1500
	s.add_person(p)
	p.life.birth_day = -118*YEAR
	check(Funds.goal(p,m) == Market.LIFE_FIRST, "Save for time with no advanced manual")
	p.cultivation.manual_levels[1] = 10
	p.cultivation.select_manual(1)
	p.cultivation.breakthrough = 100
	m.stock[1][Market.Item.FOUNDATION_PILL] = 1
	check(Funds.goal(p,m) == Market.Item.FOUNDATION_PILL, "Ready and affordable breakthrough first")
	p.cultivation.breakthrough = 0
	check(s.start_goal_trip(p) and p.life.extra_days == 180 and p.silver == 0, "NPC pays and consumes at counter")
	p.life.goods[4] = 1
	var body := s.damage_person(p,1e9)
	check(body.longevity[4] == 1 and p.life.goods[4] == 0, "Fruit on corpse")
	check(sim.restore_state(sim.save_state()), "Save after death")

func test_independent() -> void:
	var s := sim.society
	var p := s.new_traveler(sim.town.portals[0])
	p.home_city = 0
	p.cultivation = C.new(10)
	p.cultivation.learn_manual(C.ALCHEMY)
	p.cultivation.manual_levels[C.ALCHEMY] = 10
	p.cultivation.alchemy.learn(8)
	p.cultivation.alchemy.skill = 100
	p.herbs = PackedInt32Array([0,6,6,0])
	p.spirit_herbs[1] = 2
	p.silver = 0
	s.add_person(p)
	var m := sim.market
	check(s.Independent.brew(s,p,0,8) and m.stock[0][Market.LIFE_FIRST] == 1 and p.silver == 1200, "Young brewer sells to shop")
	p.life.birth_day = -119 * YEAR
	check(s.Independent.brew(s,p,0,8) and p.life.goods[0] == 1 and s.take_longevity(p), "Elder brewer keeps a dose")
	check(p.life.extra_days == 180 and p.life.doses[0] == 1, "Elder remembers first dose")
	p.silver = 30000
	m.stock[1][Market.LIFE_FIRST+2] = 1
	check(Funds.goal(p,m) == Market.LIFE_FIRST+2, "Less than five percent left, choose the largest affordable gain")
	p.life.goods[3] = 1
	m.funds[0] = 2000
	check(s.trade_surplus(p,0,true) == 600 and p.life.goods[3] == 0 and m.spirit_stock[0][2] == 1, "Sell a rare harvest once")

func test_expedition() -> void:
	var s := sim.society
	s.campaigns.dispatch(s,7,null)
	var expeditions := s.campaigns.groups.filter(func(g): return g.kind == "harvest")
	check(expeditions.size() == 2, "Two sects compete for one fruit")
	if expeditions.size() < 2:
		return
	check(sim.restore_state(sim.save_state()), "Save during contest")
	s = sim.society
	var red: int = expeditions[0].ids[0]
	var courier: int = expeditions[0].ids[1]
	var green: int = expeditions[1].ids[0]
	var tree := s.grove.points[0]
	var hour := s.DAY / 24.0
	s.all_people[red].point = tree
	tick_post(0)
	tick_post(hour * 0.75)
	s.all_people[green].point = tree
	tick_post(hour)
	check(Post.contested(s) and Post.owner(s) == F.NONE and s.grove.ready[0] == 0, "Rival interrupts occupation")
	sim.hero_point = tree
	check(sim.interact_region() and sim.hero_life.goods[4] == 0, "No picking during contest")
	s.all_people[green].point += Vector2.UP * 20
	s.all_people[courier].point = tree
	tick_post(0)
	tick_post(hour * 0.5)
	check(Post.owner(s) == F.NONE, "Interrupted progress was lost")
	check(sim.restore_state(sim.save_state()), "Save during occupation")
	s = sim.society
	tick_post(hour * 0.5)
	check(Post.owner(s) == F.CRIMSON and s.all_people[courier].life.goods[4] == 1 and s.campaigns.duty[s.all_people[courier]].back, "Guard stays, companion returns with harvest")
	var regrowth := s.grove.ready[0]
	check(regrowth == s.last_day + 300 and s.all_people[red].life.goods[4] == 0, "Only one fruit")
	check(sim.restore_state(sim.save_state()), "Save after capture")
	s = sim.society
	var guard := s.all_people[red]
	check(Post.owner(s) == F.CRIMSON and sim.tree_hint().contains(guard.person_name), "Guard and banner owner persist")
	s.all_people[green].point = tree + Vector2.UP * 13
	s.index_gate_traffic()
	check(not s.factions.engage(s,guard), "Guard will not chase beyond the post")
	s.all_people[green].point = tree
	tick_post(hour * 2)
	check(Post.contested(s) and Post.owner(s) == F.CRIMSON, "Cannot take a defended post")
	s.damage_person(guard,1e9)
	check(Post.owner(s) == F.NONE, "Death releases post immediately")
	tick_post(0)
	tick_post(hour)
	check(Post.owner(s) == F.BRANCHES and s.grove.ready[0] == regrowth, "Recapture between harvests without resetting clock")
	check(sim.restore_state(sim.save_state()), "Save after recapture")
	s = sim.society
	s.factions.set_war(F.CRIMSON,F.BRANCHES,false)
	s.campaigns.dispatch(s,22,null)
	var relief := s.campaigns.groups.filter(func(g): return g.kind == "harvest" and not g.back)
	check(relief.size() == 1 and relief[0].side == F.BRANCHES and relief[0].ids.size() == 1, "Only relief travels in peace")
	if relief.size() != 1:
		return
	var replacement := s.all_people[relief[0].ids[0]]
	var prior := s.all_people[green]
	check(Post.watch(s).ids[0] == green, "Old guard waits for relief")
	replacement.point = tree
	tick_post(0)
	check(s.campaigns.duty[prior].back and s.campaigns.duty[replacement].kind == "tree_watch", "Handover on arrival")
	check(sim.restore_state(sim.save_state()), "Save during rotation")
	s = sim.society
	s.last_day = regrowth
	sim.elapsed = regrowth * s.DAY + 8 * hour
	tick_post(0)
	check(not s.harvest_longevity(s.all_people[courier],0), "Outsider NPC cannot take fruit")
	check(sim.interact_region() and sim.hero_life.goods[4] == 0 and s.grove.ready[0] == regrowth, "Neutral hero denied")
	s.factions.hero = F.BRANCHES
	tick_post(0)
	check(sim.interact_region() and sim.hero_life.goods[4] == 1, "Faction member may pick")
	s.last_day = s.grove.ready[0]
	sim.elapsed = s.last_day * s.DAY + 12 * hour
	tick_post(0)
	check(s.all_people[Post.watch(s).ids[0]].life.goods[4] == 1, "Guard picks next crop at midday")

func tick_post(seconds: float) -> void:
	sim.elapsed += seconds
	sim.society.now = sim.elapsed
	sim.society.campaigns.advance(sim.society,sim.society.campaigns.last_day,9,null)

func test_lord() -> void:
	var s := sim.society
	var lord := s.office_holder(1,&"lord")
	lord.life.birth_day = -495 * YEAR
	var reserve := s.guard_count(1)*s.GUARD_WAGE*s.FURNACE_RESERVE_DAYS
	s.market.stock[1][Market.LIFE_FIRST+1] = 1
	s.treasuries[1] = reserve + 4999
	check(s.lord_longevity_order(lord).is_empty(), "Guard payroll protected")
	s.treasuries[1] += 1
	s.seek_star_manuals(1,10,null)
	check(lord.task == &"life_exit", "Lord leaves home")
	for i in 5000:
		if i % 20 == 0:
			s.index_gate_traffic()
		s.move_person(lord,0.2)
		lord.room = sim.town.building_at(lord.point,0.0)
		s.decide(lord,1,10)
		if lord.task in [&"idle",&""]:
			break
	check(lord.life.extra_days == 5*YEAR and s.treasuries[1] >= reserve and lord.room == lord.home_room, "Lord pays, gains five years and returns")
