extends SceneTree

const Sim = preload("res://world_simulation.gd")
const Generator = preload("res://world_generator.gd")
const Market = Sim.Market
const Resident = Sim.TownResident
const ITEM := Market.Item.MEDICINE_FIRST

var sim := Sim.new()
var failed := false

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: ", message)
		failed = true

func _initialize() -> void:
	run.call_deferred()

func tick(seconds := 1.0) -> void:
	sim.elapsed += seconds
	sim.society.now = sim.elapsed

func prices(city: int, empty_days: float, budget := 5000) -> void:
	tick()
	sim.market.shortages[city] = empty_days
	sim.market.funds[city] = budget
	var courier := sim.society.new_traveler(sim.town.portals[city])
	sim.society.add_person(courier)
	var id := sim.society.all_people.find(courier)
	sim.news.depart(id, city, sim.elapsed, 0.0, sim.society.local_quote(city))
	sim.news.arrive(id, 0, 0.0)

func check_choice(merchant: Resident, expected: int, reason: String) -> void:
	var chosen := sim.society.choose_trip(merchant)
	check(chosen.get("city", -1) == expected, reason)
	print(reason, " -> ", chosen.get("city", -1), " daily ", snappedf(chosen.get("daily", 0.0), 0.1))

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	tick()
	var s := sim.society
	var merchant: Resident
	for p in sim.residents:
		if p.task == &"merchant" and p.market_city == 1:
			merchant = p
			break
	var id := s.all_people.find(merchant)
	var initial := sim.save_state()
	check_choice(merchant, 1, "Opening trip before the first news")
	prices(1, 0.0)
	prices(2, 0.0)
	check_choice(merchant, 2, "Equal bids favor the shorter road")
	var near := s.estimate_trip(merchant, 2)
	var far := s.estimate_trip(merchant, 1)
	check(near.margin == far.margin and near.distance < far.distance and near.daily > far.daily, "Rate uses actual road lengths")
	sim.market.shortages[1] = 3.0
	check_choice(merchant, 2, "Unreported price rise stays unknown")
	prices(1, 3.0)
	check_choice(merchant, 2, "Moderate bids cannot cover the longer eastern road")
	prices(1, 5.0)
	check_choice(merchant, 1, "High bids outweigh the distance")
	prices(1, 3.0, 297)
	check(s.estimate_trip(merchant, 1).buy == 1, "Only one unit is affordable to the buyer")
	check_choice(merchant, 2, "A limited buyer budget can outweigh a high bid")
	prices(1, 0.0)
	var witness := s.new_traveler(sim.town.portals[2])
	s.add_person(witness)
	var point := Vector2(24540, 85310)
	s.attack_sites[2] = {"point": point, "until": sim.elapsed + 4 * Sim.SECONDS_PER_DAY}
	witness.point = point
	s.update_body_cell(witness, sim.town.portals[2])
	check_choice(merchant, 2, "An attack is unknown until a witness arrives")
	check(sim.restore_state(sim.save_state()), "Load a warning in transit")
	s = sim.society
	merchant = s.all_people[id]
	witness = s.all_people.back()
	witness.point = sim.town.portals[0]
	s.update_body_cell(witness, point)
	check(sim.news.dangerous(0, 2, sim.elapsed) and not sim.news.dangerous(0, 1, sim.elapsed), "Only the reported road is dangerous")
	check(s.estimate_trip(merchant, 2).risk > 0 and s.estimate_trip(merchant, 1).risk == 0, "Risk enters the comparison")
	check_choice(merchant, 1, "A safer road wins at equal bids")
	var guarded := s.estimate_trip(merchant, 2)
	check(guarded.fee == Sim.Society.ESCORT_FEE and guarded.margin == near.margin - guarded.fee - guarded.risk, "Charge the escort and remaining risk exactly once")
	tick(3.1 * Sim.SECONDS_PER_DAY)
	check_choice(merchant, -1, "Expired quotes cannot launch a trip")
	merchant.point = s.office_holder(0, &"alchemist").point + Sim.Society.SHOP_COUNTER_OFFSET
	merchant.path.clear()
	s.trade_at_shop(merchant)
	check(merchant.medicines[0] == 0 and merchant.silver == 750 and merchant.path.is_empty(), "No speculative purchase when both reports expire")
	tick(Sim.SECONDS_PER_DAY)
	prices(1, 0.0, 0)
	prices(2, 0.0, 0)
	check_choice(merchant, -1, "A buyer who cannot pay gets no shipment")
	prices(1, 0.0)
	prices(2, 0.0)
	check_choice(merchant, 2, "Expired warning no longer affects the route")
	s.trade_at_shop(merchant)
	check(merchant.market_city == 2 and merchant.merchant_destination == 2 and merchant.path[-1] == sim.town.portals[2], "The carrier actually leaves for the chosen city")
	check(merchant.medicines[0] == 4 and sim.market.stock[0][ITEM] == 1 and sim.world_events.back().contains("Нефритовый"), "Only the chosen cargo is bought and announced")
	prices(1, 3.0)
	check(sim.restore_state(sim.save_state()) and sim.society.all_people[id].merchant_destination == 2, "New prices do not divert loaded freight on reload")
	var legacy := initial.duplicate(true)
	legacy.news.warnings = PackedFloat64Array([sim.elapsed + 100.0, 0.0, 0.0])
	check(sim.restore_state(legacy) and sim.news.dangerous(0, 1, sim.elapsed) and sim.news.dangerous(0, 2, sim.elapsed), "Old nonspecific warnings retain the original behavior")
	if not failed:
		print("PASS: voluntary route choice, quotes, distance, route danger, expiry and persistence.")
	quit(1 if failed else 0)
