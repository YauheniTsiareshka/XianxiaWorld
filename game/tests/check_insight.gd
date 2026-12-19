extends SceneTree

const Sim = preload("res://world_simulation.gd")
const Generator = preload("res://world_generator.gd")
const Cultivation = preload("res://cultivation_state.gd")
const Market = Sim.Market
const FIRST := Market.Item.MEDICINE_FIRST
const DOSE := Market.INSIGHT
const PRODUCT := FIRST + DOSE
var failed := false

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: ", message)
		failed = true

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	check_brewing()
	check_practice()
	check_shopping()
	if "--supply" in OS.get_cmdline_user_args():
		check_supply()
	if not failed:
		print("PASS: blocked supply, recipes, purchases, daily knowledge, NPC use, saves and migration.")
	quit(1 if failed else 0)

func check_supply() -> void:
	var sim := Sim.new()
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var delivered := [0, 0, 0]
	var uses := [0, 0, 0]
	var previous := {}
	var early := 0
	sim.society.freight_delivered.connect(func(city: int, count: int) -> void: delivered[city] += count)
	for day in range(1, 36):
		for tick in 120:
			sim.advance(5.0)
			for p in sim.residents:
				if p.cultivation != null and p.home_city >= 0:
					if p.cultivation.insight_day > previous.get(p, -1):
						uses[p.home_city] += 1
					previous[p] = p.cultivation.insight_day
		if day == 23:
			early = delivered[1] + delivered[2]
		print("Day ", day, " freight ", delivered, " insight uses ", uses,
			" White Crane stock ", sim.market.stock[0].slice(FIRST), " herbs ", sim.market.herb_stock[0],
			" orders ", sim.market.reserved_jobs[0], " + ", sim.market.white_special_jobs)
	check(delivered[1] + delivered[2] > early, "Trade continues beyond the old day 23 cutoff")
	check(not uses.has(0), "Residents use the new medicine in all three cities")
	check(sim.restore_state(sim.save_state()), "Load the full economy after 35 days")

func check_brewing() -> void:
	var market := Market.new()
	check(not market.can_brew(0,0) and not market.batch(0,0,null),"No automatic brewing without an artisan")
	for city in 3:
		var artisan := Cultivation.new(10)
		artisan.manual_levels[Cultivation.ALCHEMY] = 10
		artisan.alchemy.skill = 100
		for id in 7:
			artisan.alchemy.learn(id)
		market.register_artisan(city,artisan)
	# Exact White Crane inventory when deliveries stopped on map 41723.
	market.funds[0] = 2140
	market.stock[0][FIRST] = 1
	market.stock[0][FIRST + 1] = 8
	market.herb_stock[0] = PackedInt32Array([0, 12, 6, 0])
	check(not market.job(0).is_empty() and market.job(0, Market.Job.COMMON).is_empty(), "Independent leaf order")
	var legacy := market.save_state()
	legacy.white_special_jobs[0] = 1
	legacy.funds[0] -= 80
	legacy.erase("herb_orders")
	legacy.erase("order_counts")
	check(market.restore_state(legacy), "Restore legacy remedy contract")
	var saved := market.save_state()
	check(market.cancel_job(0, Market.Job.REMEDY) and market.funds[0] == 2140, "Cancellation releases funds")
	check(market.restore_state(saved) and market.funds[0] == 2060, "Saved payment")
	var leaves := PackedInt32Array([2, 0, 1, 0])
	check(market.deliver(0, leaves, Market.Job.REMEDY) == 80 and market.deliver(0, leaves, Market.Job.REMEDY) == 0, "Fulfil once")
	check(market.stock[0][FIRST] == 2 and market.stock[0][PRODUCT] == 6 and market.herb_stock[0] == PackedInt32Array([0, 6, 3, 0]), "Correct quantities and limits")
	check(not market.job(0).is_empty() and market.buy_freight(500, 4) == 1, "Orders and freight resume")
	market.herb_stock[0] = PackedInt32Array([12, 0, 6, 0])
	market.stock[0][FIRST] = 8
	market.stock[0][PRODUCT] = 0
	legacy = market.save_state()
	legacy.white_special_jobs[1] = 1
	legacy.funds[0] -= 200
	check(market.restore_state(legacy), "Restore legacy mint and root contract")
	check(market.deliver(0, PackedInt32Array([0, 2, 1, 0]), Market.Job.MINT) == 200 and market.stock[0][PRODUCT] == 2, "Resupply insight when bloodleaf is full")
	for city in [1, 2]:
		var qi := FIRST + (3 if city == 1 else 1)
		market.stock[city][FIRST] = 2
		market.stock[city][qi] = 2
		market.brew_daily(city)
		market.brew_daily(city)
		check(market.stock[city][FIRST] == 1 and market.stock[city][qi] == 1 and market.stock[city][PRODUCT] == 3, "Preserve emergency stock after refining imports")
		check(market.find_offer(city, Market.INSIGHT_OFFER).stock == 3, "Product is sold locally")

func check_practice() -> void:
	var sim := Sim.new()
	sim.medicines[DOSE] = 12
	check(not sim.consume_medicine(DOSE), "No wasted dose before learning")
	var hero := sim.hero
	hero.learn_manual(0)
	hero.injured = true
	check(not sim.consume_medicine(DOSE) and sim.medicines[DOSE] == 12, "No wasted dose during injury")
	hero.injured = false
	var reference := Cultivation.new()
	var day := int(sim.elapsed / Sim.SECONDS_PER_DAY)
	for expected in [30, 27, 24, 21, 18, 15, 12, 9, 6]:
		check(hero.insight_value(day) == expected and sim.consume_medicine(DOSE), "Correct daily dose")
		reference.gain_knowledge(expected)
		check(hero.rank == reference.rank and hero.manual_progress == reference.manual_progress, "Immediate progress including level rollover")
		check(hero.manual_knowledge_rate(1.0) == reference.manual_knowledge_rate(1.0), "No practice multiplier")
	check(hero.insight_value(day) == 0 and not sim.consume_medicine(DOSE) and sim.medicines[DOSE] == 3, "Tenth dose would give zero")
	sim.advance(Sim.SECONDS_PER_DAY - sim.elapsed - 1.0)
	check(not sim.consume_medicine(DOSE), "Still capped before midnight")
	sim.advance(1.0)
	check(sim.consume_medicine(DOSE) and hero.insight_count == 1 and hero.insight_day == day + 1, "Reset at midnight")
	reference.gain_knowledge(30)
	check(hero.manual_progress == reference.manual_progress and hero.rank == reference.rank, "New day grants the full amount")
	var veteran := Cultivation.new(10)
	veteran.manual_levels[1] = 10
	veteran.select_manual(1)
	veteran.breakthrough = Cultivation.BREAKTHROUGH_TARGET - 4.0
	check(veteran.take_insight(day) == 4.0 and veteran.ready_for_pill(), "Respect the breakthrough cap")
	check(veteran.take_insight(day) == 0.0 and veteran.insight_count == 1, "No further use at cap")

func check_shopping() -> void:
	var sim := Sim.new()
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var s := sim.society
	var m := sim.market
	var counter := s.office_holder(0, &"alchemist").point + Sim.Society.SHOP_COUNTER_OFFSET
	sim.hero_point = counter
	sim.hero.learn_manual(0)
	sim.silver = 160
	m.herb_stock[0] = PackedInt32Array([0, 2, 1, 0])
	m.brew(0)
	check(sim.market_buy(0, Market.INSIGHT_OFFER) and sim.silver == 0 and sim.consume_medicine(DOSE), "Hero paid at the shop")
	sim.hero.practice(0.125, 1.0)
	var buyer := s.new_traveler(sim.town.portals[0])
	buyer.home_city = 0
	buyer.task = &"idle"
	buyer.begin_cultivation(0)
	buyer.silver = 10000
	s.add_person(buyer)
	s.seek_insight(null)
	check(buyer.task == &"buy_insight" and buyer.medicines[DOSE] == 0 and buyer.silver == 10000, "NPC travels before payment")
	buyer.point = counter
	s.buy_insight(buyer)
	check(buyer.silver == 9840 and buyer.medicines[DOSE] == 0 and m.stock[0][PRODUCT] == 0 and buyer.cultivation.rank == 2, "NPC pays and immediately receives 30 knowledge")
	var saved := sim.save_state()
	check(sim.restore_state(saved) and sim.hero.insight_value(0) == 27, "Persist daily penalty")
	buyer = sim.society.all_people.back()
	buyer.medicines[DOSE] = 1
	sim.society.use_insight(buyer, 0)
	check(buyer.medicines[DOSE] == 1 and buyer.cultivation.insight_count == 1, "NPC waits for a full dose")
	sim.society.use_insight(buyer, 1)
	check(buyer.medicines[DOSE] == 0 and buyer.cultivation.manual_progress[0] == 30, "NPC uses next daily dose")
	var corrupt := saved.duplicate(true)
	corrupt.hero.insight_count = 10
	check(not sim.restore_state(corrupt), "Reject impossible dose count")
	saved.hero.erase("insight_day")
	saved.hero.erase("insight_count")
	saved.fields.medicines.resize(4)
	saved.market.erase("white_special_jobs")
	for row in saved.market.stock:
		row.resize(8)
	for p in saved.region.society.people:
		p.medicines.resize(4)
		if p.cultivation != null:
			p.cultivation.erase("insight_day")
			p.cultivation.erase("insight_count")
	check(sim.restore_state(saved) and sim.hero.insight_value(0) == 30 and sim.medicines[DOSE] == 0 and sim.market.stock[0][PRODUCT] == 0, "Legacy inventories and practice")
