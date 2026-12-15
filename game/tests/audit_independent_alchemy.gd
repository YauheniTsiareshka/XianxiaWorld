extends SceneTree

# Run with -- <continent.json> <output folder> [days]. Never writes to the player's save slot.
const Sim = preload("res://world_simulation.gd")
const C = preload("res://cultivation_state.gd")
const Save = preload("res://game_save.gd")
const STEP := 5.0
const A = preload("res://alchemy.gd")
var sim := Sim.new()
var brewed := 0
var made := 0
var sales := 0
var income := 0
var artisans := {}
var start := 0
var last := 0
var output := ""
var stats: FileAccess
var events: FileAccess

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		quit(1)
		return
	output = args[1]
	var days := int(args[2]) if args.size() > 2 else 200
	DirAccess.make_dir_recursive_absolute(output)
	stats = FileAccess.open(output.path_join("stats.jsonl"), FileAccess.WRITE)
	events = FileAccess.open(output.path_join("events.jsonl"), FileAccess.WRITE)
	sim.load_map(JSON.parse_string(FileAccess.get_file_as_string(args[0])))
	if args.size() > 3 and not sim.restore_state(Save.read(args[3])):
		printerr("Cannot open the supplied starting world")
		quit(1)
		return
	var s := sim.society
	s.pill_brewed.connect(on_batch)
	s.event_recorded.connect(on_event)
	s.news_recorded.connect(func(message: String, _p, _city): on_event(message))
	print("manuals ", s.manual_sites.books, " caves ", s.manual_sites.caves, " positions ", s.manual_sites.points)
	start = Time.get_ticks_msec()
	last = start
	report(0)
	for day in range(1, days + 1):
		for step in int(Sim.SECONDS_PER_DAY / STEP):
			sim.advance(STEP)
		if day % 10 == 0 or day == days:
			report(day)
		elif day % 2 == 0:
			print("progress ", day, " wall ", (Time.get_ticks_msec()-start)/1000.0)
	print("COMPLETE ", days, " days · ", (Time.get_ticks_msec()-start)/1000.0, " s")
	quit()

func on_event(message: String) -> void:
	if message.contains("найден мануал") or message.contains("купил рецепт") or message.contains("Звёздная Душа") or message.contains("Печь небесной души"):
		events.store_line(JSON.stringify([sim.clock_text(), message]))
		events.flush()

func on_batch(p, id: int, success: bool, paid: int) -> void:
	brewed += 1
	made += int(success)
	sales += int(paid > 0)
	income += paid
	if not artisans.has(p.person_name):
		artisans[p.person_name] = [0,0,0,0]
	var a: Array = artisans[p.person_name]
	a[0] += 1
	a[1] += int(success)
	a[2] += int(paid > 0)
	a[3] += paid
	events.store_line(JSON.stringify([sim.clock_text(),p.person_name,A.TITLES[id],success,paid,p.cultivation.alchemy.skill]))
	events.flush()

func report(day: int) -> void:
	var s := sim.society
	var money := 0
	var people := s.living.size()
	var realms := [0,0,0,0,0,0]
	var waiting := 0
	var guards := 0
	var bandits := 0
	var adepts := []
	var high := 0
	var invalid := 0
	for p in s.living:
		money += p.silver
		waiting += int(p.task == &"settlement_wait")
		guards += int(p.paid_guard)
		bandits += int(p.role == "Бандит")
		invalid += int(not p.point.is_finite() or p.silver < 0 or p.health() <= 0)
		var c := p.cultivation
		realms[0 if c == null else c.realm()+1] += 1
		if c == null:
			continue
		high = maxi(high, c.rank)
		if c.alchemy_level() > 0 and p.office != &"alchemist":
			adepts.append([p.person_name,p.role,p.task,c.alchemy_level(),c.alchemy.skill,p.silver,c.alchemy.learned,p.herbs])
	var wall := Time.get_ticks_msec()
	var row := {"day":day,"alive":people,"dead":s.all_people.size()-people,"waiting":waiting,"bandits":bandits,"guards":guards,
		"animals":sim.wildlife._beasts.size(),"ranks":realms,"high":high,"avg":snappedf(float(money)/people,0.01),
		"treasury":s.treasuries,"funds":sim.market.funds,"stock":sim.market.stock,"looted":s.manual_sites.books.count(-1),
		"adepts":adepts,"artisans":artisans,"attempts":brewed,"made":made,"sold":sales,"revenue":income,
		"seconds":(wall-start)/1000.0,"interval":(wall-last)/1000.0,"invalid":invalid}
	last = wall
	stats.store_line(JSON.stringify(row))
	stats.flush()
	print("DAY ",day," pop ",people," beasts ",row.animals," brew ",brewed," success ",made," sold ",sales," income ",income," elapsed ",row.seconds," interval ",row.interval," invalid ",invalid)
	var err := Save.write(output.path_join("day-%d.sav" % day),sim.save_state())
	if err != OK:
		push_error("Checkpoint failed: "+str(err))
