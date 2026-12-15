extends "res://tests/check_hundred_days.gd"

# Observe combat in the real simulation. No extra random draws, AI calls or spawns.
var checkpoint_dir := ""
var fatalities := 0
var consumed := [0, 0, 0]
var doses := {}
var joined := {}
var strike := {}
var blows := {}
var last_at := {}
var last_tick := {}
var chain := {}
var sources := {}

func watch() -> void:
	super.watch()
	sim.society.news_recorded.connect(on_news)
	sim.wildlife.set_combat(sim.find_wildlife_target, sim.wildlife_target_position, hit_person, hit_city)

func hit_person(target: Variant, damage: float, point: Vector2) -> void:
	if target is Sim.TownResident:
		observe(target, damage, point, -1)
	sim.wildlife_hit_target(target, damage, point)
	strike = {}

func hit_city(city: int, damage: float, point: Vector2) -> void:
	var target := sim.society.closest_person(point, 35.0, func(p): return p.home_city == city)
	if target != null:
		observe(target, damage, point, city)
	sim.wildlife_hit_city(city, damage, point)
	strike = {}

func observe(target: Sim.TownResident, damage: float, point: Vector2, raid: int) -> void:
	var w := sim.wildlife
	var id := sim.society.all_people.find(target)
	if w._clock - last_at.get(id, -INF) > 10:
		blows[id] = 0
		sources[id] = {}
	last_at[id] = w._clock
	blows[id] += 1
	chain[id] = chain.get(id, 0) + 1 if last_tick.get(id) == sim.elapsed else 1
	last_tick[id] = sim.elapsed
	var beast = w._beasts[w.beast_at(point, 0.0).id]
	var den = w._dens[beast.den_id]
	sources[id][beast.id] = true
	strike = {"species": beast.kind, "beast": beast.id, "den": den.id, "beast_rank": beast.rank,
		"berserk": beast.berserk, "raid": den.raid_city, "gate": raid, "hits": blows[id], "attackers": sources[id].size(),
		"same_tick": chain[id], "hp_before": target.health(), "damage": damage, "range": point.distance_to(target.point)}

func on_news(message: String, person: Sim.TownResident, city: int) -> void:
	if message.contains("шайк") or message.contains("Шайка") or message.contains("уходит на заработки") or message.contains("занимает должность"):
		print("REGION ", sim.elapsed - Sim.START_TIME, " ", message)
	if person == null or person.alive or not message.contains(" — гибель"):
		return
	fatalities += 1
	var id := sim.society.all_people.find(person)
	var closest := -1
	var distance := INF
	for i in sim.town.gates.size():
		for gate in sim.town.gates[i]:
			if person.point.distance_to(gate) < distance:
				distance = person.point.distance_to(gate)
				closest = i
	var row := {"id": id, "elapsed": sim.elapsed - Sim.START_TIME, "name": person.person_name, "role": person.role,
		"task": str(person.task), "job": person.activity, "faction": str(person.faction), "guard": person.paid_guard,
		"rank": person.cultivation.rank if person.cultivation != null else 0, "home": person.home_city, "city": city,
		"x": person.point.x, "y": person.point.y, "near": closest, "distance": distance, "message": message,
		"silver": person.silver, "last_income_at": person.last_income_at,
		"hp_max": person.cultivation.max_hp() if person.cultivation != null else Sim.TownResident.MORTAL_MAX_HP}
	if joined.has(id):
		row["observed_seconds"] = sim.elapsed - joined[id]
	if message.contains(" · "):
		var killer_name := message.rsplit(" · ", true, 1)[1].trim_suffix(").")
		for killer in sim.society.all_people:
			if killer.person_name != killer_name:
				continue
			row["attacker_faction"] = str(killer.faction)
			for band in sim.society.bands:
				if killer.faction == band.name:
					row["camp_distance"] = person.point.distance_to(band.camp)
					break
			break
	row.merge(strike)
	print("LOSS ", JSON.stringify(row))

func sample() -> void:
	super.sample()
	var people := sim.society.all_people
	for i in range(joined.size(), people.size()):
		joined[i] = sim.elapsed
	for p in sim.residents:
		if p.cultivation != null and p.cultivation.insight_day >= 0 and p.home_city >= 0:
			var id := people.find(p)
			if p.cultivation.insight_day > doses.get(id, -1):
				consumed[p.home_city] += 1
				doses[id] = p.cultivation.insight_day

func report(day: int) -> void:
	if day == 0:
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--checkpoints="):
				checkpoint_dir = arg.trim_prefix("--checkpoints=")
		sample()
	super.report(day)
	var ranks := [0, 0, 0, 0]
	var tasks := {}
	var wild := {}
	var cities := [0, 0, 0]
	var guards := [0, 0, 0]
	for p in sim.residents:
		if p.home_city >= 0:
			cities[p.home_city] += 1
			if p.paid_guard:
				guards[p.home_city] += 1
		ranks[0 if p.cultivation == null else p.cultivation.realm() + 1] += 1
		tasks[p.task] = tasks.get(p.task, 0) + 1
	for beast in sim.wildlife._beasts.values():
		var key := str(beast.kind, "_", beast.rank, "_", int(beast.berserk))
		wild[key] = wild.get(key, 0) + 1
	check(fatalities == sim.society.all_people.size() - sim.residents.size(), "Death count")
	print("AUDIT ", JSON.stringify({"day": day, "living": sim.residents.size(), "dead": fatalities, "uses": consumed,
		"units": units, "sales": deliveries, "hires": hires, "cases": cases, "healed": recovered, "ranks": ranks,
		"tasks": tasks, "wild": wild, "stock": sim.market.stock[0], "herbs": sim.market.herb_stock[0], "beasts": sim.wildlife._beasts.size(),
		"cities": cities, "guards": guards, "treasuries": sim.society.treasuries}))
	if not checkpoint_dir.is_empty():
		var path := checkpoint_dir.path_join("day-%03d.bin" % day)
		if FileAccess.file_exists(path):
			check(false, "Checkpoint already exists")
			return
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file != null:
			file.store_var(sim.save_state())
			file.close()
		else:
			check(false, "Cannot write checkpoint")
