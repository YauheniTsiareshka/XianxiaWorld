extends SceneTree

const Sim = preload("res://world_simulation.gd")
const C = Sim.Cultivation
const Sense = preload("res://spirit_sense.gd")
const Inspection = preload("res://target_inspection.gd")
const Minimap = preload("res://region_minimap.gd")
const Mountains = Sim.Mountains
var failed := false
var warnings := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL: ", message)

func _initialize() -> void:
	check(check_inspection(), "Inspection scenario finished")
	check(check_finds(), "Finds scenario finished")
	check(check_map_and_warning(), "Map scenario finished")
	check(check_wildlife(), "Wildlife scenario finished")
	if not failed:
		print("PASS: spiritual sense, concealment, live map and meditation")
	quit(1 if failed else 0)

func check_inspection() -> bool:
	var observer := C.new(3)
	var peer := C.new(3)
	peer.concealed = true
	var saved := peer.save_state()
	var restored := C.new()
	check(restored.restore_state(saved) and restored.concealed, "Concealment round trip")
	saved.erase("concealed")
	check(restored.restore_state(saved) and not restored.concealed, "Legacy saves start unconcealed")
	var target := {"label": "Путник", "rank": 3, "life": "Предел · 120 лет", "age": "25 лет",
		"point": Vector2(10, 0), "veil": Sense.concealment(peer), "hp": 45, "max_hp": 100}
	var lines := Inspection.lines_for(target, observer.rank, observer, Vector2.ZERO)
	check(lines.has("Аура скрыта") and not lines.has(target.life) and not lines.has(C.rank_title(3)), "Concealed lifespan and level")
	check(not Sense.can_read(observer, 3, target.veil), "Peer cannot pierce concealment")
	observer.gear.owned[Sim.Equipment.CRYSTAL] = 1
	check(observer.gear.equip(observer, Sim.Equipment.CRYSTAL) and Sense.power(observer) == 6, "Relic bonus")
	lines = Inspection.lines_for(target, observer.rank, observer, Vector2.ZERO)
	check(lines.has(C.rank_title(3)) and lines.has(target.life) and lines.has("Здоровье  45 / 100"), "Stronger observer reads the veil")
	target.point = Vector2(19, 0)
	check(not Inspection.lines_for(target, observer.rank, observer, Vector2.ZERO).has(target.life), "Range limits inspection")
	check(Sense.can_read(observer, 10) and not Sense.can_read(observer, 11), "Realm boundary still matters")
	check(Inspection.lines_for({"label": "Цель", "rank": 11}, 10) == PackedStringArray(["Цель", C.STAGES[1]]), "Stage hint")
	check(Sense.power(null) == 0 and not Sense.detects(null, Vector2.ZERO, Vector2.ZERO), "Mortal NPC")
	return true

func check_finds() -> bool:
	var sim := Sim.new()
	var sites := sim.society.manual_sites
	var origin := Vector2(100, 100)
	sites.points.append(origin + Vector2.RIGHT * 10)
	sites.books.append(C.FIRE)
	sim.society.plants.append({"point": origin + Vector2.UP * 5, "kind": 0, "ripe": true})
	check(Sense.finds(sim, origin).is_empty(), "No sense before cultivation")
	sim.hero = C.new(21)
	check(Sense.finds(sim, origin).size() == 2 and sim.fog_cells.is_empty(), "Live supplies do not reveal terrain")
	sites.take(0)
	sim.society.plants[0].ripe = false
	check(Sense.finds(sim, origin).is_empty(), "Loot and plant disappear once collected")
	var door: Vector2 = Mountains.DOORS[0]
	var center: Vector2 = Mountains.CENTERS[0]
	sites.caves.append(C.FIRE)
	check(Sense.finds(sim, door).any(func(site): return site.type == "cave"), "Mountain entrance")
	check(not Sense.detects(sim.hero, door, center), "No sensing through a sealed cave")
	check(Sense.finds(sim, center).size() == 2, "Cave herb and lotus manual")
	sim.mountain_days[Mountains.SPRING_COUNT] = 1
	sites.caves[0] = -1
	check(Sense.finds(sim, center).is_empty(), "Empty altar and regrowing herb")
	sim.elapsed = Sim.SECONDS_PER_DAY
	check(Sense.finds(sim, center).size() == 1, "Herb returns on harvest day")
	return true

func check_map_and_warning() -> bool:
	var sim := Sim.new()
	var map := Minimap.new()
	map.fit(Rect2(0, 0, 1040, 790), Rect2(300, 700, 500, 60))
	var enemy := Sim.TownResident.new("Бай", "Бандит", "", sim.hero_point + Vector2.RIGHT * 12, 0)
	enemy.cultivation = C.new(1)
	sim.residents.append(enemy)
	sim.fog_cells[Vector2i((enemy.point / Sim.FOG_CELL_SIZE).floor())] = true
	map.sync(sim, sim.hero_point, 0, -1)
	check(map.dots[Minimap.Side.ENEMY].is_empty(), "Explored cells do not track enemies")
	sim.hero = C.new(1)
	map.sync(sim, sim.hero_point, 0, -1)
	check(map.dots[Minimap.Side.ENEMY].has(enemy.point), "Sense spots bandit")
	enemy.cultivation.concealed = true
	var guard := Sim.TownResident.new("Страж", "Страж", "", sim.hero_point, 0)
	check(not Sense.spots(guard, enemy), "An untrained guard cannot detect a hidden aura")
	guard.cultivation = C.new(2)
	check(Sense.spots(guard, enemy), "A stronger guard pierces concealment")
	guard.cultivation = null
	guard.point = enemy.point + Vector2.UP
	check(Sense.spots(guard, enemy), "Unaided sight at arm's length")
	map.sync(sim, sim.hero_point, 0, -1)
	check(map.dots[Minimap.Side.ENEMY].is_empty(), "Concealed bandit evades minimap")
	sim.combat_detected.connect(func(_from: Vector2, _to: Vector2): warnings += 1)
	sim.start_practice(-1)
	Sense.check_meditation(sim)
	check(sim.hero_meditating and warnings == 0, "Unseen enemy cannot interrupt")
	enemy.cultivation.concealed = false
	var hp := sim.hero.hp
	Sense.check_meditation(sim)
	Sense.check_meditation(sim)
	check(not sim.hero_meditating and sim.hero.hp == hp and warnings == 1 and sim.hero_notice.contains("Бай"), "Warn once before damage")
	enemy.point = sim.hero_point + Vector2.UP * 30
	enemy.cultivation.concealed = true
	sim.society.abodes.owners[-1] = {"point": sim.hero_point, "until": PackedInt32Array([0, 0, 0, 0, 1])}
	sim.start_practice(-1)
	Sense.check_meditation(sim)
	check(warnings == 2 and sim.hero_notice.contains("Сигнальная формация"), "Alarm extends warning range and pierces a weak veil")
	var site := {"owner": -2, "point": sim.hero_point + Vector2.UP * 10, "level": 1, "until": PackedInt32Array([0, 1, 0, 0, 0])}
	sim.society.abodes.sites.append(site)
	map.sync(sim, sim.hero_point, 0, -1)
	check(not map.landmarks.any(func(mark): return mark.type == "abode"), "Concealed abode")
	sim.hero = C.new(11)
	map.sync(sim, sim.hero_point, 0, -1)
	check(map._get_tooltip(map.to_map(site.point)).contains("Покинутая"), "Hidden abode discovered")
	for point: Vector2 in [Sim.Town.RUINS, Sim.Town.HAMLETS[0].point]:
		sim.hero_point = point
		sim.explore(point)
		map.sync(sim, point, 0, -1)
		check(map.landmarks.any(func(mark): return mark.point == point), "Discovered village or ruin")
	map.free()
	return true

func check_wildlife() -> bool:
	var sim := Sim.new()
	sim.hero = C.new(1)
	var den := Sim.Wildlife.Den.new()
	den.kind = "wolf"
	var beast := Sim.Wildlife.Beast.new()
	beast.kind = "wolf"
	beast.point = sim.hero_point + Vector2.RIGHT * 10
	beast.previous = beast.point
	beast.hp = beast.max_hp()
	den.beasts.append(beast)
	sim.wildlife._dens[0] = den
	sim.wildlife._beasts[0] = beast
	sim.start_practice(-1)
	Sense.check_meditation(sim)
	check(sim.hero_meditating, "Calm beast leaves practice uninterrupted")
	beast.target = &"hero"
	Sense.check_meditation(sim)
	check(not sim.hero_meditating and sim.hero_notice.contains("Волк"), "Approaching predator interrupts practice")
	return true
