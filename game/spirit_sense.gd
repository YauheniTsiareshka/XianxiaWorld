extends RefCounted

const Cultivation = preload("res://cultivation_state.gd")
const Mountains = preload("res://mountain_sites.gd")
const Resident = preload("res://town_resident.gd")
const LEVEL_DETAIL_GAP := 5
const CLOSE_RANGE := 3.2
const ALARM_RANGE := 20.0
const ALARM_POWER := 10
const WARNING_INTERVAL := 0.5

# Levels already account for the rise in base consciousness at each stage.
# Only the extra capacity from manuals and relics augments perception.
static func power(c: Cultivation) -> int:
	if c == null or c.active_manual < 0 or c.hp <= 0.0:
		return 0
	var extra: int = c.consciousness() - Cultivation.Equipment.LIMIT[c.realm()]
	return c.rank + floori(extra / 5.0)

static func radius(c: Cultivation) -> float:
	var strength := power(c)
	return 12.0 + strength if strength > 0 else 0.0

static func concealment(c: Cultivation) -> int:
	if c == null or not c.concealed:
		return 0
	var strength := power(c)
	return strength + 1 if strength > 0 else 0

static func detects(c: Cultivation, origin: Vector2, point: Vector2, veil := 0) -> bool:
	var reach := radius(c)
	return reach > 0.0 and origin.distance_squared_to(point) <= reach * reach \
		and (veil <= 0 or power(c) >= veil) and Mountains.cave_at(origin) == Mountains.cave_at(point)

# Physical proximity still gives away a position. Ordinary sight and path checks
# remain with the caller, which also handles its normal pursuit radius.
static func spots(observer: Resident, target: Resident) -> bool:
	var veil := concealment(target.cultivation)
	return veil <= 0 or observer.point.distance_squared_to(target.point) <= CLOSE_RANGE * CLOSE_RANGE \
		or detects(observer.cultivation, observer.point, target.point, veil)

static func can_read(c: Cultivation, rank: int, veil := 0) -> bool:
	var strength := power(c)
	return strength > 0 and strength >= veil and rank <= strength + LEVEL_DETAIL_GAP \
		and Cultivation.realm_of(rank) <= Cultivation.realm_of(strength)

static func beast_threat(world, marker: Dictionary) -> bool:
	var beast = world.wildlife.visible_beast(marker.id)
	return marker.raiding or marker.berserk or (beast != null and beast.target is StringName and beast.target == &"hero")

# Read live stocks only. A map ping never rolls a find, consumes a plant or reveals fog.
static func finds(world, origin: Vector2) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var reach := radius(world.hero)
	if reach <= 0.0:
		return result
	var day := int(world.elapsed / world.SECONDS_PER_DAY)
	var sites = world.society.manual_sites
	var cave := Mountains.cave_at(origin)
	if cave < 0:
		for door: Vector2 in Mountains.DOORS:
			if detects(world.hero, origin, door):
				result.append({"type": "cave", "point": door, "label": "Вход в пещеру"})
		for i in sites.points.size():
			if sites.books[i] >= 0 and detects(world.hero, origin, sites.points[i]):
				result.append({"type": "treasure", "point": sites.points[i], "label": "Мануал и артефакт"})
	elif cave < sites.caves.size() and sites.caves[cave] >= 0 and detects(world.hero, origin, Mountains.CENTERS[cave]):
		result.append({"type": "treasure", "point": Mountains.CENTERS[cave], "label": "Мануал под лотосом"})
	for i in Mountains.SPOTS.size():
		if world.mountain_days[i] <= day and detects(world.hero, origin, Mountains.SPOTS[i]):
			result.append({"type": "herb", "point": Mountains.SPOTS[i], "label": Mountains.HERBS[Mountains.KINDS[i]]})
	var bounds := Rect2(origin - Vector2.ONE * reach, Vector2.ONE * reach * 2.0)
	for marker in world.society.markers(bounds):
		if not detects(world.hero, origin, marker.point):
			continue
		if marker.type in ["herb", "ginseng", "life_tree"] and marker.get("ripe", true):
			result.append({"type": "herb", "point": marker.point, "label": marker.label})
		elif marker.get("lootable", false):
			result.append({"type": "treasure", "point": marker.point, "label": "Добыча · " + marker.label})
	return result

# Run before the first hit. A warning ends practice and interrupts accelerated time
# through the same signal as an incoming attack, without issuing damage or combat cues.
static func check_meditation(world, delta := WARNING_INTERVAL) -> void:
	if not world.hero_meditating or world.hero.hp <= 0.0:
		return
	if floori(world.elapsed / WARNING_INTERVAL) == floori((world.elapsed - delta) / WARNING_INTERVAL):
		return
	var origin: Vector2 = world.hero_point
	var alarm: bool = world.society.abodes.active(-1, 4, origin)
	var reach := radius(world.hero) + (ALARM_RANGE if alarm else 0.0)
	if reach <= 0.0:
		return
	var strength := power(world.hero) + (ALARM_POWER if alarm else 0)
	var cave := Mountains.cave_at(origin)
	var closest := reach * reach
	var point := Vector2.INF
	var source := ""
	for person in world.residents:
		var distance := origin.distance_squared_to(person.point)
		if distance > closest or not person.alive or Mountains.cave_at(person.point) != cave:
			continue
		if world.hostile_to_hero(person) and strength >= concealment(person.cultivation):
			closest = distance
			point = person.point
			source = person.person_name
	if cave < 0:
		for foreign in world.northern_markers(origin,reach):
			var distance := origin.distance_squared_to(foreign.point)
			if distance<=closest:
				closest=distance
				point=foreign.point
				source=foreign.label
		for marker in world.wildlife.markers(Rect2(origin - Vector2.ONE * reach, Vector2.ONE * reach * 2.0)):
			if marker.type == "den" or marker.hp <= 0.0:
				continue
			var distance := origin.distance_squared_to(marker.point)
			if distance <= closest and beast_threat(world, marker):
				closest = distance
				point = marker.point
				source = marker.label
	if point.is_finite():
		var notice := "%s · угроза в %d м · %s. Медитация прервана." % [
			"Сигнальная формация" if alarm else "Духовное чувство", roundi(sqrt(closest)), source]
		world.stop_hero_meditation(notice)
		world.record_world_event(notice)
		world.combat_detected.emit(point, origin)
