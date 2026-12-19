extends "res://tests/check_hundred_days.gd"

const E = Sim.Society.Economy
var started: int
var departures := 0
var escorts_sent := 0

func snapshot(day: int) -> void:
	var s := sim.society
	print("DAY ",day," time ",snappedf((Time.get_ticks_msec()-started)*0.001,0.01)," residents ",s.living.size()," cities ",s.treasuries)
	for side in E.SIDES:
		var b: Dictionary = s.economy.books[side]
		var transit := 0
		for g in s.campaigns.groups:
			if g.side == side and g.kind == E.TRADE and not g.ids.is_empty() and not g.get("settled",false):
				transit += E.WALLET
				for id in g.ids:
					print("    ",s.all_people[id].point," ",s.all_people[id].activity)
				print("  cargo ",g.ids," ",s.all_people[g.ids[0]].point," homebound ",g.back," purse ",g.cash)
		var total := 15000 if side == Sim.Factions.BRANCHES else 12000
		check(b.silver == total + b.income - b.wages - b.travel - b.purchases - b.lost - transit, "Cash reconciliation")
		print("  ",side," ",b.silver," +",b.income," wages ",b.wages," travel ",b.travel," purchases ",b.purchases," lost ",b.lost," transit ",transit," unpaid ",b.unpaid," raids ",b.deliveries," plunder ",b.plunder," raid_cost ",b.raid_cost," fees ",b.get("fees",0)," trips ",b.get("trips",0)," returned ",b.get("returned",0)," sales ",b.get("sales",0)," trade_cost ",b.get("trade_cost",0)," spent_merits ",b.spent_merits," allowances ",b.allowances," closed ",b.closed)

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var s := sim.society
	started = Time.get_ticks_msec()
	s.news_recorded.connect(func(m,_a,_c): log_event(m))
	s.event_recorded.connect(log_event)
	s.campaigns.event.connect(func(kind,data):
		if kind == E.TRADE:
			departures += 1
			escorts_sent += data[2].size()-1)
	snapshot(0)
	for day in range(1,201):
		for tick in int(Sim.SECONDS_PER_DAY / STEP):
			sim.advance(STEP)
		for g in s.campaigns.groups:
			if g.kind == E.TRADE and not g.ids.is_empty() and not g.get("settled",false):
				print("  day ",day," trade ",g.city," next ",s.all_people[g.ids[0]].point," guard ",s.all_people[g.ids[-1]].point," home ",g.back," purse ",g.cash)
		if day % 10 == 0 or day == 95:
			snapshot(day)
	print("departures ",departures," guards ",escorts_sent)
	check(sim.restore_state(bytes_to_var(var_to_bytes(sim.save_state()))),"Reload after 200 days")
	if not failed:
		print("PASS: 200 days")
	quit(1 if failed else 0)

func log_event(m: String) -> void:
	for key in ["Выручка","Торговля секты","посланец","ограбил","вернул добычу","Оплата секты","Заказ лорда","сопровожд","Казна секты"]:
		if key in m:
			print(sim.society.last_day," ",m)
			break
