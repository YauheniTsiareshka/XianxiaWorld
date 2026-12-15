extends "res://tests/check_hundred_days.gd"

const Market = Sim.Market
const Cultivation = Sim.Cultivation

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var s := sim.society
	var camp := Sim.Town.RUINS
	var band := {"name": "Проверка", "camp": camp, "members": [], "raid_city": -1, "last_raid": -s.DAY, "split_rule": 0}
	s.bands.append(band)
	var buyer := s.new_traveler(camp)
	buyer.cultivation = Cultivation.new(10)
	buyer.cultivation.learn_manual(1)
	buyer.cultivation.manual_levels[1] = 10
	buyer.cultivation.select_manual(1)
	buyer.cultivation.breakthrough = Cultivation.BREAKTHROUGH_TARGET
	buyer.silver = 1200
	s.add_person(buyer)
	s.add_bandit(buyer, band)
	var p := s.new_traveler(camp)
	p.task = &"settlement_wait"
	p.silver = 0
	s.add_person(p)
	var item := Market.Item.FOUNDATION_PILL
	sim.market.stock[1][item] = 1
	s.band_trade.recruit(s, null)
	check(p.task == &"broker_meet" and buyer.silver == 1200, "Meet before payment")
	s.decide(p, 0, 9.0)
	check(buyer.silver == 0 and p.silver == 1200 and p.task == &"broker_shop", "20 percent prepaid")
	var prepaid := sim.save_state()
	sim.market.stock[1][item] = 0
	s.decide(p, 0, 9.0)
	check(p.task == &"broker_refund", "Stock ran out")
	s.decide(p, 0, 9.0)
	check(p.silver == 0 and buyer.silver == 1200 and s.band_trade.jobs.is_empty(), "Full refund")
	check(sim.restore_state(prepaid), "Reload payment")
	s = sim.society
	p = s.all_people.back()
	buyer = s.all_people[-2]
	p.point = s.office_holder(1, &"alchemist").point + s.SHOP_COUNTER_OFFSET
	s.decide(p, 0, 9.0)
	check(p.task == &"broker_deliver" and p.silver == 200 and p.breakthrough_pills[0] == 1 and buyer.breakthrough_pills[0] == 0, "Real stock and fee")
	check(s.shop_tax_total[1] == 150 and sim.market.stock[1][item] == 0, "Tax and stock")
	var cargo := sim.save_state()
	check(sim.restore_state(cargo), "Reload cargo")
	s = sim.society
	p = s.all_people.back()
	buyer = s.all_people[-2]
	p.point = buyer.point
	s.decide(p, 0, 9.0)
	check(p.silver == 200 and p.breakthrough_pills[0] == 0 and buyer.breakthrough_pills[0] == 1 and s.band_trade.jobs.is_empty(), "Deliver exactly once")
	check(sim.restore_state(cargo), "Restore before death")
	s = sim.society
	p = s.all_people.back()
	s.damage_person(p, 100000)
	check(s.band_trade.jobs.is_empty() and s.remains.back().pills[0] == 1 and s.remains.back().silver == 200, "Cargo drops only once")
	check(sim.restore_state(sim.save_state()), "Reload after loss")
	if not failed:
		print("PASS: band trade payment, refund, tax, inventory, delivery and loss")
	quit(1 if failed else 0)
