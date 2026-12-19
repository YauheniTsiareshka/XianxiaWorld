extends "res://tests/check_hundred_days.gd"

const Craft = preload("res://region_workshops.gd")
const Shops = preload("res://forge_shops.gd")

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	for side in Shops.Roster.COUNT:
		if Shops.Roster.sect(side) and sim.society.economy.books[side].closed:
			continue
		var master := Shops.smith(sim.society,side)
		check(master != null and master.office == &"smith" and master.cultivation.forge_level() > 0,"staffed workshop")
		if Shops.Roster.city(side):
			var keeper := sim.society.trading_post_keeper(side)
			check(master != keeper and not master.is_trading_post_keeper(),"independent merchant")
			check(master.point.distance_to(keeper.point) > 2.0 and sim.town.building_at(master.point,0) == keeper.home_room,"separate counter")
			check(keeper.cultivation == null or keeper.cultivation.forge_level() == 0,"keeper does not automatically forge")
	check_hunter()
	check_disciple()
	check_staff()
	if not failed:
		print("PASS: smith offices, hunter reserves, private ore purchases, merits and succession")
	quit(1 if failed else 0)

func check_hunter() -> void:
	var s := sim.society
	var post := s.trading_post_keeper(0)
	var hunter := s.new_traveler(post.point+Vector2.DOWN*3)
	hunter.begin_cultivation(0)
	hunter.home_city = 0
	hunter.task = &"hunt_trade"
	hunter.silver = 300
	hunter.beast_materials[Craft.FANGS[0]] = 2
	s.add_person(hunter)
	var index := s.all_people.find(hunter)
	s.deliver_hunt_goods(hunter)
	check(hunter.silver == 325 and Craft.fangs(hunter.beast_materials) == 1,"sell extra fang only")
	check(s.smithies.shortage(s,0,0) == 2 and hunter.task == &"hunt_home","ore request without shelf sale")
	s.deliver_hunt_goods(hunter)
	check(hunter.task == &"idle" and hunter.silver == 325,"reserved trophy cannot create a sale loop")
	check(sim.restore_state(bytes_to_var(var_to_bytes(sim.save_state()))),"save a pending order")
	s = sim.society
	hunter = s.all_people[index]
	check(s.smithies.shortage(s,0,0) == 2 and Craft.fangs(hunter.beast_materials) == 1,"pending order survives")
	var master := Shops.smith(s,0)
	master.cultivation.forging.skill = 100
	var purse := master.silver
	var funds := s.mines.funds[0]
	s.mines.stock[0][0] = 1
	s.smithies.shop(s,0,hunter)
	check(hunter.silver == 325 and s.mines.stock[0][0] == 1,"no partial purchase")
	s.mines.stock[0][0] = 2
	s.smithies.shop(s,0,hunter)
	check(hunter.silver == 247 and master.silver == purse+30 and s.mines.funds[0] == funds+48,"pay ore and labour separately")
	check(s.smithies.shortage(s,0,0) == 0,"filled commission clears request")
	check(hunter.cultivation.gear.swords == 1 and s.smithies.shelf[0][0] == 1 and hunter.ore[0] == 0 and s.mines.stock[0][0] == 0,"commission with purchased ore")

func check_disciple() -> void:
	var s := sim.society
	for side in [Shops.Roster.BRANCHES,Shops.Roster.CRIMSON]:
		var master := Shops.smith(s,side)
		var client := s.new_traveler(master.point)
		client.faction = master.faction
		client.begin_cultivation(0)
		client.beast_materials[Craft.HIDES[0]] = 1
		s.Economy.award(client,13)
		s.Economy.award(master,1)
		var balance := master.merits.balance
		var budget := client.silver
		master.cultivation.forging.skill = 100
		s.smithies.materials[side].fill(0)
		var keep := s.smithies.shop(s,side,client)
		check(keep == Craft.Gear.FEATHER and s.smithies.donate_extra(side,client,keep) == 0,"hold hide for own commission")
		s.mines.stock[side][0] = 1
		s.smithies.shop(s,side,client)
		check(client.artifacts[Craft.Gear.FEATHER] == 1 and client.merits.balance == 5 and master.merits.balance == balance+5,"merits for ore and labour")
		check(client.silver == budget and Craft.hides(client.beast_materials) == 0 and not s.mines.stock[side][0],"no silver or duplicate materials")

func check_staff() -> void:
	var s := sim.society
	var merchant := s.trading_post_keeper(0)
	var smith := Shops.smith(s,0)
	var shelf := s.smithies.shelf[0].duplicate()
	s.damage_person(smith,1e8)
	check(Shops.smith(s,0) == null and s.trading_post_keeper(0) == merchant,"death closes only the forge")
	var worker := s.new_traveler(sim.town.portals[0])
	worker.home_city = 0
	worker.task = &"idle"
	s.add_person(worker)
	s.fill_vacancy(0,&"smith")
	var successor := Shops.smith(s,0)
	check(successor != null and successor != smith and successor != merchant and s.smithies.shelf[0] == shelf,"city hires replacement")
	for side in [Shops.Roster.BRANCHES,Shops.Roster.CRIMSON]:
		var previous := Shops.smith(s,side)
		s.damage_person(previous,1e8)
		var pupil := Shops.appoint(s,side)
		check(pupil != null and pupil != previous and pupil.office == &"smith","sect appoints a new smith")
	check(sim.restore_state(bytes_to_var(var_to_bytes(sim.save_state()))),"save and restore replacement smiths")
