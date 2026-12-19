extends "res://tests/check_hundred_days.gd"

const Mines = preload("res://metal_mines.gd")
const Roster = Mines.Roster
const Craft = preload("res://region_workshops.gd")

func run() -> void:
	var sheet := preload("res://mine_art.gd").SHEET
	var layers := preload("res://raster_art.gd").grid_frames(sheet, 3, 1, false)
	check(layers.size() == 3, "Mine entrance, lamplight and ore share an atlas")
	for layer in layers:
		check(layer.get_size() == layers[0].get_size() and layer.atlas.has_alpha(), "Mine layers align on transparent canvases")
		var image := layer.get_image()
		check(image != null and image.get_used_rect().has_area(), "Missing mine artwork")
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	for i in Mines.POINTS.size():
		var point: Vector2 = Mines.POINTS[i]
		check(sim.is_regional_land(point) and sim.town.city_at(point) < 0,"mine must be accessible outside walls")
		var counts := Mines.empty()
		for roll in 100:
			counts[Mines.grade(i,roll)] += 1
		if i == Mines.VEIN:
			check(counts[Mines.ROUGH] == 100,"Crystal vein")
		elif i == 7:
			check(not counts.slice(0,5).has(0) and counts[Mines.ROUGH] == 50,"Mixed crystal and metal deposit")
		else:
			check(not counts.slice(0,5).has(0) and counts[Mines.ROUGH] == 0,"all metal grades available")
	check_hero()
	check_order()
	check_crafter()
	check_customers()
	check_sects()
	if not failed:
		print("Metal mines OK")
	quit(1 if failed else 0)

func check_hero() -> void:
	sim.hero_point = Mines.POINTS[0]
	check(sim.interact_region() and sim.mining_site == 0,"start mining")
	sim.advance(2.0)
	sim.hero_point += Vector2.RIGHT*6
	sim.advance(4.0)
	check(sim.ore == Mines.empty() and sim.mining_site < 0,"moving cancels mining")
	sim.hero_point = Mines.POINTS[0]
	sim.interact_region()
	sim.advance(Mines.SECONDS)
	var grade := sim.ore.find(1)
	check(grade >= 0 and sim.society.mines.remaining[0] == Mines.RESERVE-1,"extract one unit")
	if grade < 0:
		return
	check(not sim.trade_ore(grade,false),"no remote sales")
	check(sim.restore_state(bytes_to_var(var_to_bytes(sim.save_state()))),"load active mining shifts")
	var m = sim.society.mines
	check(sim.ore[grade] == 1 and m.remaining[0] == Mines.RESERVE-1,"persist ore and depletion")
	sim.hero_point = sim.society.trading_post_keeper(0).point
	sim.silver = 0
	var bid: int = m.bid(0,grade)
	var funds: int = m.funds[0]
	check(sim.trade_ore(grade,false) and sim.silver == bid and m.funds[0] == funds-bid,"paid in silver")
	check(not sim.trade_ore(grade,false) and not sim.trade_ore(grade,true) and m.stock[0][grade] == 1,"no duplicate sale or overdraft")
	var ask: int = m.ask(0,grade)
	sim.silver = ask
	check(sim.trade_ore(grade,true) and m.stock[0][grade] == 0 and sim.silver == 0 and m.funds[0] == funds-bid+ask,"post receives silver on purchase")
	for i in Mines.RESERVE-1:
		m.extract(0,sim.ore,sim.rng)
	m.refresh(m.today)
	check(m.extract(0,sim.ore,sim.rng) == -1,"no extra ore same day")
	var m2 := Mines.new()
	var data: Dictionary = m.save_state()
	check(m2.restore(data,m.today),"save market")
	data.stock[0][0] = -1
	check(not m2.restore(data,m.today),"reject negative ore")
	m2.refresh(m.today+1)
	check(m2.remaining[0] == Mines.RESERVE,"replenish on next day")

func check_order() -> void:
	var s := sim.society
	var keeper := s.office_holder(0,&"smith")
	var funds := s.mines.funds[0]
	var purse := keeper.silver
	var swords := sim.hero.gear.owned[0]
	var fang: int = Craft.FANGS[0]
	var fee := s.Smithies.fee(0,0)
	var price := s.Smithies.price(0,0)
	sim.beast_materials[fang] = 1
	sim.silver = fee
	sim.ore[0] = 1
	s.mines.stock[0][0] = 2
	check(not sim.smith_trade(0,true) and sim.silver == fee and sim.beast_materials[fang] == 1,"no incomplete orders")
	sim.ore[0] = 2
	keeper.cultivation.forging.skill = 100
	check(sim.smith_trade(0,true) and sim.hero.gear.owned[0] == swords+1,"deliver to client")
	check(sim.silver == 0 and keeper.silver == purse+fee and s.mines.funds[0] == funds,"fee goes to smith")
	check(sim.beast_materials[fang] == 0 and sim.ore[0] == 0 and s.mines.stock[0][0] == 2,"use only client materials")
	check(s.smithies.shelf[0][0] == 1 and not sim.smith_trade(0,false),"commission leaves shelf intact and no free sales")
	sim.ore[0] = 2
	sim.beast_materials[fang] = 1
	sim.silver = fee
	keeper.cultivation.forging.skill = 1
	var probe := RandomNumberGenerator.new()
	probe.seed = 123
	var start := probe.state
	while probe.randi_range(0,99) < Craft.chance(keeper.cultivation,0):
		start = probe.state
	s.rng.state = start
	check(sim.smith_trade(0,true) and sim.hero.gear.owned[0] == swords+1,"failed commission gives no item")
	check(sim.silver == 0 and sim.ore[0] == 0 and sim.beast_materials[fang] == 0,"failed attempt still paid")
	sim.silver = price*2
	s.mines.stock[0][0] = 0
	check(sim.smith_trade(0,false) and sim.silver == price and s.mines.funds[0] == funds+price,"cash sale")
	check(not sim.smith_trade(0,false) and sim.silver == price and sim.hero.gear.owned[0] == swords+2,"no duplicate sale")
	check(s.smithies.shortage(s,0,0) == 2 and s.smithies.shortage(s,1,0) == 0,"local order after sale")
	sim.ore[0] = 2
	check(sim.trade_ore(0,false) and s.smithies.shortage(s,0,0) == 1,"partial delivery")
	check(sim.restore_state(bytes_to_var(var_to_bytes(sim.save_state()))),"save partially filled order")
	s = sim.society
	keeper = s.office_holder(0,&"smith")
	check(s.smithies.shortage(s,0,0) == 1 and s.smithies.shelf[0][0] == 0,"restore shelf and missing ore")
	check(sim.trade_ore(0,false) and s.smithies.wanted(s,0) == -1,"order fulfilled")
	keeper.cultivation.forging.skill = 100
	s.smithies.restock(s,0,keeper)
	check(s.smithies.shelf[0][0] == 1 and s.mines.stock[0][0] == 0 and Craft.fangs(s.smithies.materials[0]) == 3,"physical restock")
	s.mines.stock[0][0] = 2
	s.smithies.restock(s,0,keeper)
	check(s.mines.stock[0][0] == 2 and s.smithies.shelf[0][0] == 1,"full shelf stops production")
	var damaged := s.smithies.save_state()
	damaged.shelf[0][0] = 2
	check(not s.Smithies.new().restore(damaged) and s.smithies.shelf[0][0] == 1,"reject invalid shelf")

func check_crafter() -> void:
	var s := sim.society
	for side in [0,Roster.BRANCHES,Roster.CRIMSON]:
		var p := s.new_traveler(sim.hero_point if side == 0 else Roster.court(side))
		if side == 0:
			p.home_city = 0
		else:
			p.faction = StringName(Roster.sect_names[side-Roster.CITY_COUNT])
			s.Economy.award(p,20)
		p.begin_cultivation(0)
		p.begin_cultivation(Sim.Cultivation.FORGING)
		p.cultivation.forging.skill = 100
		p.beast_materials[Craft.FANGS[0]] = 1
		p.ore[0] = 1
		p.silver = 100
		s.mines.stock[side][0] = 1
		var price := s.mines.ask(side,0)
		check(s.craft_equipment(p) and p.artifacts[0] == 1,"NPC forges with local stock")
		check(p.ore[0] == 0 and s.mines.stock[side][0] == 0,"use personal and bought ore")
		check(p.silver == 100-price if side == 0 else (p.silver == 100 and p.merits.balance == 20-price),"pay in local currency")

func check_customers() -> void:
	var s := sim.society
	var keeper := s.office_holder(0,&"smith")
	var customer := s.new_traveler(keeper.point)
	customer.home_city = 0
	customer.begin_cultivation(0)
	customer.silver = 130
	customer.ore[0] = 2
	customer.beast_materials[Craft.FANGS[0]] = 1
	var before := keeper.silver
	s.mines.stock[0][0] = 2
	var stock: PackedInt32Array = s.mines.stock[0].duplicate()
	s.smithies.shop(s,0,customer)
	check(customer.silver == 100 and keeper.silver == before+30,"NPC orders with own materials")
	check(customer.cultivation.gear.swords == 1 and customer.ore[0] == 0 and Craft.fangs(customer.beast_materials) == 0,"NPC receives and equips order")
	check(s.smithies.shelf[0][0] == 1 and stock == s.mines.stock[0],"NPC commission leaves market alone")
	var buyer := s.new_traveler(keeper.point)
	buyer.home_city = 0
	buyer.begin_cultivation(0)
	buyer.silver = 280
	s.smithies.shop(s,0,buyer)
	check(buyer.silver == 100 and buyer.cultivation.gear.swords == 1 and s.smithies.shelf[0][0] == 0,"NPC buys a finished item")
	check(s.smithies.wanted(s,0) == -1,"no ore requested when fully supplied")
	keeper.cultivation.forging.skill = 1
	var probe := RandomNumberGenerator.new()
	probe.seed = 123
	var start := probe.state
	while probe.randi_range(0,99) < Craft.chance(keeper.cultivation,0):
		start = probe.state
	s.rng.state = start
	s.smithies.restock(s,0,keeper)
	check(s.smithies.shelf[0][0] == 0 and s.smithies.shortage(s,0,0) == 2,"failed restock reopens exact ore order")
	# The depletion test used all of today’s ore. Recruit on the following morning.
	s.mines.refresh(s.last_day+1)
	var worker := s.new_traveler(sim.town.portals[0])
	worker.home_city = 0
	worker.task = &"idle"
	s.add_person(worker)
	s.mines.recruit(s,s.last_day+1,10.0,null)
	check(s.living.any(func(p): return p.home_city == 0 and p.task == &"mine_trip"),"ore request hires a miner")
	check(s.smithies.wanted(s,1) == -1,"full shop needs no smith order")

func check_sects() -> void:
	for side in [Roster.BRANCHES,Roster.CRIMSON]:
		sim.hero_point = Roster.court(side)
		sim.society.factions.hero = side
		sim.admission.branch = Sim.Cultivation.BRANCHES[0] if side == Roster.BRANCHES else Sim.Cultivation.CRIMSON
		sim.admission.joined = true
		sim.ore[0] = 2
		var silver := sim.silver
		var balance := sim.merit_balance()
		check(sim.trade_ore(0,false) and sim.trade_ore(0,false) and sim.merit_balance() == balance+4,"sect awards merits")
		check(sim.trade_ore(0,true) and sim.merit_balance() == balance+1 and sim.silver == silver,"sect accepts merits")
		var s := sim.society
		var master := s.Smithies.smith(s,side)
		check(master != null,"sect smith present")
		if master == null:
			continue
		s.Economy.award(master,1)
		var before := master.merits.balance
		var purse := master.silver
		if side == Roster.BRANCHES:
			sim.merits.balance = 100
		else:
			s.pharmacy.crimson_merits = 100
		master.cultivation.forging.skill = 100
		sim.ore[0] = 1
		sim.beast_materials[Craft.HIDES[0]] = 1
		check(sim.smith_trade(Craft.Gear.FEATHER,true) and sim.merit_balance() == 95 and master.merits.balance == before+5,"commission paid to sect smith in merits")
		check(sim.smith_trade(1,false) and sim.merit_balance() == 41 and s.smithies.shortage(s,side,1) == 3,"sect shelf orders correct grade")
		s.mines.stock[side][1] = 3
		s.smithies.restock(s,side,master)
		check(s.smithies.shelf[side][1] == 1 and master.merits.balance == before+17 and sim.silver == silver and master.silver == purse,"replenishment earns merits only")
