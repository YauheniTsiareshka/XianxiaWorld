extends SceneTree

const Sim = preload("res://world_simulation.gd")
const Generator = preload("res://world_generator.gd")
const Resident = Sim.TownResident
const ROAD := Vector2(24672, 85100)

var sim := Sim.new()
var failed := false

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: ", message)
		failed = true

func _initialize() -> void:
	run.call_deferred()

func traveler(city: int) -> Resident:
	var person := sim.society.new_traveler(sim.town.portals[city])
	sim.society.add_person(person)
	return person

# Isolate the gate transitions. check_trade_recovery covers the complete walk.
func move(person: Resident, point: Vector2) -> void:
	var from := person.point
	person.point = point
	sim.society.update_body_cell(person, from)

func tick(seconds := 1.0) -> void:
	sim.elapsed += seconds
	sim.society.now = sim.elapsed

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	tick()
	var initial := sim.save_state()
	var friend := sim.society.office_holder(1, &"alchemist")
	sim.remember_meeting(friend)
	sim.record_news("Знакомый в пути", friend, 1)
	sim.record_news("Первая весть", null, 1)
	sim.market.advance_supply(2.0)
	check(sim.tavern_news(1).contains("Знакомый") and sim.tavern_news(0).contains("пока нет"), "Familiar news stays local")
	var visitor := traveler(1)
	var id := sim.society.all_people.find(visitor)
	move(visitor, ROAD)
	tick()
	sim.record_news("Вторая весть", null, 1)
	sim.market.advance_supply(1.0)
	var halfway := sim.save_state()
	move(visitor, sim.town.portals[1])
	check(sim.news.carried.is_empty() and sim.news.received.is_empty(), "Turning back delivers no foreign reports")
	check(sim.restore_state(halfway), "Load traveler in transit")
	visitor = sim.society.all_people[id]
	check(sim.society.trade_rumor(0).is_empty() and not sim.tavern_news(0).contains("Первая"), "No delivery in transit")
	move(visitor, sim.town.portals[0])
	var heard := sim.tavern_news(0)
	check(heard.contains("Первая") and heard.contains("Знакомый") and heard.contains(visitor.person_name) and not heard.contains("Вторая"), "Only departure stories arrive")
	check(heard.contains("250") and sim.tavern_news(1).contains("350"), "Stale prices can coexist")
	visitor.silver = 1000
	sim.market.stock[0][Sim.Market.Item.MEDICINE_FIRST] = 5
	var margin := sim.society.trade_margin(visitor)
	sim.market.receive_freight(8)
	check(margin > 0 and sim.society.trade_margin(visitor) == margin and sim.tavern_news(0) == heard, "Remote inventory cannot change local plans")
	check(sim.restore_state(sim.save_state()) and sim.tavern_news(0) == heard, "Keep delivered reports on load")
	tick()
	var next := traveler(1)
	move(next, ROAD)
	move(next, sim.town.portals[0])
	check(sim.society.trade_rumor(0).is_empty() and sim.tavern_news(0).contains("Вторая"), "A later trip reports restocking")
	var bad := halfway.duplicate(true)
	bad.news.carried[id].carrier = -1
	check(not sim.restore_state(bad), "Reject a missing carrier")
	check(sim.restore_state(halfway), "Replay delayed delivery")
	visitor = sim.society.all_people[id]
	var fast := traveler(1)
	move(fast, ROAD)
	move(fast, sim.town.portals[0])
	move(visitor, sim.town.portals[0])
	check(sim.tavern_news(0).contains("350") and not sim.tavern_news(0).contains("Первая"), "Older departures do not overwrite fresh reports")
	tick(Sim.SECONDS_PER_DAY * 3.1)
	check(sim.tavern_news(0).contains("пока нет"), "Reports expire three days after delivery")
	check(sim.restore_state(halfway), "Replay expired delivery")
	tick(Sim.SECONDS_PER_DAY * 3.1)
	move(sim.society.all_people[id], sim.town.portals[0])
	var delayed := sim.news.latest(0,1)
	check(sim.tavern_news(0).contains("Первая") and delayed.delivered == sim.elapsed and delayed.at < sim.elapsed - 3*Sim.SECONDS_PER_DAY, "A long journey preserves the observation date and starts a local reading window")
	tick(3.1*Sim.SECONDS_PER_DAY)
	check(sim.tavern_news(0).contains("пока нет") and sim.society.trade_margin(sim.society.all_people[id],1) == 0, "Expired reports cannot launch a trade trip")
	check(sim.restore_state(halfway), "Replay lost delivery")
	visitor = sim.society.all_people[id]
	sim.society.damage_person(visitor, 1000000.0)
	check(not sim.news.carried.has(id) and sim.tavern_news(0).contains("пока нет"), "Dead travelers cannot deliver")
	check(sim.restore_state(initial), "Start reverse route")
	var merchant: Resident
	for p in sim.residents:
		if p.task == &"merchant":
			merchant = p
			break
	sim.record_news("Прибыла лодка", null, 0)
	move(merchant, ROAD)
	sim.society.damage_person(merchant, 1.0)
	check(not sim.tavern_news(1).contains("лодка") and not sim.tavern_news(0).contains("нападения"), "No instant crossing or attack warning")
	move(merchant, ROAD + Vector2.UP)
	move(merchant, sim.town.portals[1])
	check(sim.tavern_news(1).contains("лодка") and sim.tavern_news(1).contains("нападения"), "Merchant carries reports and warnings north")
	check(not sim.tavern_news(0).contains("нападения"), "Only the visited city hears the warning")
	tick(Sim.SECONDS_PER_DAY * Sim.Society.ROAD_WARNING_DAYS)
	check(not sim.tavern_news(1).contains("нападения"), "The warning expires from the time of the attack")
	for key in Sim.WorldNews.ROAD_FIELDS:
		halfway.news.erase(key)
	check(sim.restore_state(halfway) and sim.tavern_news(1).contains("Вторая") and sim.tavern_news(0).contains("пока нет"), "Legacy saves start with local information")
	if not failed:
		print("PASS: travelers, merchants, prices, warnings, lost and delayed rumors and saves.")
	quit(1 if failed else 0)
