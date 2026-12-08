extends RefCounted

const TICKS_PER_SECOND := 20
const AGENTS_PER_SITE := 100
const SITE_WIDTH := 48
const WORLD_SIZE_M := 100000
const CELL_WIDTH := 3
const CELLS_PER_AXIS := 16
const CELLS_PER_SITE := CELLS_PER_AXIS * CELLS_PER_AXIS
const ATTACK_RADIUS_SQUARED := 6.25
const MAX_HEALTH := 100

var population: int
var tick := 0
var rng := RandomNumberGenerator.new()
var site_centers := PackedVector2Array()
var site_spacing: int
var position := PackedVector2Array()
var health := PackedInt32Array()
var next_attack := PackedInt32Array()
var meditation := PackedInt32Array()
var route_index := PackedInt32Array()
var routes: Array[PackedVector2Array] = []
var heads := PackedInt32Array()
var links := PackedInt32Array()
var damage := PackedInt32Array()
var navigation := AStarGrid2D.new()
var battle_agents: int
var route_cursor := 0
var alive: int
var moved := 0
var meditation_ticks := 0
var path_queries := 0
var hits := 0

func _init(agent_count: int, seed_value: int, scenario: String) -> void:
	population = agent_count
	alive = agent_count
	if scenario == "combat":
		battle_agents = population
	elif scenario == "mixed":
		@warning_ignore("integer_division")
		battle_agents = (population / (4 * AGENTS_PER_SITE)) * AGENTS_PER_SITE
	rng.seed = seed_value
	@warning_ignore("integer_division")
	var site_count := (population + AGENTS_PER_SITE - 1) / AGENTS_PER_SITE
	var columns := maxi(10, ceili(sqrt(site_count)))
	@warning_ignore("integer_division")
	site_spacing = WORLD_SIZE_M / columns
	@warning_ignore("integer_division")
	var first_site := site_spacing / 4
	for site in range(site_count):
		@warning_ignore("integer_division")
		var row := site / columns
		site_centers.append(Vector2(first_site + site % columns * site_spacing, first_site + row * site_spacing))
	position.resize(population)
	health.resize(population)
	health.fill(MAX_HEALTH)
	next_attack.resize(population)
	meditation.resize(population)
	route_index.resize(population)
	routes.resize(population)
	heads.resize(site_count * CELLS_PER_SITE)
	links.resize(population)
	damage.resize(population)
	build_navigation()
	for agent in range(population):
		if agent < battle_agents:
			@warning_ignore("integer_division")
			var local_row := (agent % AGENTS_PER_SITE) / 10
			position[agent] = Vector2(17.5 + float(agent % 10) * 0.7, 17.5 + float(local_row) * 0.7)
			next_attack[agent] = rng.randi_range(0, 15)
		else:
			position[agent] = Vector2(random_open_cell()) + Vector2(0.5, 0.5)
			assign_route(agent)

func build_navigation() -> void:
	navigation.region = Rect2i(0, 0, SITE_WIDTH, SITE_WIDTH)
	navigation.offset = Vector2(0.5, 0.5)
	navigation.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	navigation.update()
	for y in range(3, SITE_WIDTH - 3):
		if y < 14 or y > 18:
			navigation.set_point_solid(Vector2i(12, y))
		if y < 31 or y > 36:
			navigation.set_point_solid(Vector2i(35, y))

func random_open_cell() -> Vector2i:
	var cell := Vector2i(rng.randi_range(0, SITE_WIDTH - 1), rng.randi_range(0, SITE_WIDTH - 1))
	while navigation.is_point_solid(cell):
		cell = Vector2i(rng.randi_range(0, SITE_WIDTH - 1), rng.randi_range(0, SITE_WIDTH - 1))
	return cell

func assign_route(agent: int) -> void:
	var destination := random_open_cell()
	var origin := Vector2i(position[agent])
	# Include the current cell center so replanning mid-segment stays clear of corners.
	routes[agent] = navigation.get_point_path(origin, destination)
	route_index[agent] = 0
	path_queries += 1

func step(route_budget: int = 0) -> void:
	tick += 1
	if battle_agents > 0:
		resolve_combat()
	var travelers := population - battle_agents
	if travelers == 0:
		return
	for request in range(route_budget):
		assign_route(battle_agents + (route_cursor + request) % travelers)
	route_cursor = (route_cursor + route_budget) % travelers
	for agent in range(battle_agents, population):
		if agent % 5 == 0 and (tick + agent) % 120 < 32:
			meditation[agent] += 1
			meditation_ticks += 1
			continue
		var path := routes[agent]
		var next_point := route_index[agent]
		if next_point >= path.size():
			assign_route(agent)
			continue
		var waypoint := path[next_point]
		var next_position := position[agent].move_toward(waypoint, 4.0 / TICKS_PER_SECOND)
		if next_position != position[agent]:
			position[agent] = next_position
			moved += 1
		if next_position == waypoint:
			route_index[agent] = next_point + 1

func resolve_combat() -> void:
	heads.fill(-1)
	damage.fill(0)
	for agent in range(battle_agents):
		if health[agent] == 0:
			continue
		@warning_ignore("integer_division")
		var site := agent / AGENTS_PER_SITE
		var cell := Vector2i(position[agent] / CELL_WIDTH)
		var bucket := site * CELLS_PER_SITE + cell.y * CELLS_PER_AXIS + cell.x
		links[agent] = heads[bucket]
		heads[bucket] = agent
	for agent in range(battle_agents):
		if health[agent] == 0 or next_attack[agent] > tick:
			continue
		var target := find_target(agent)
		if target >= 0:
			damage[target] += 7
			hits += 1
			next_attack[agent] = tick + 20
	for agent in range(battle_agents):
		if damage[agent] > 0:
			health[agent] = maxi(0, health[agent] - damage[agent])
			if health[agent] == 0:
				alive -= 1

func find_target(agent: int) -> int:
	@warning_ignore("integer_division")
	var site_offset := (agent / AGENTS_PER_SITE) * CELLS_PER_SITE
	var origin := position[agent]
	var cell := Vector2i(origin / CELL_WIDTH)
	var faction := agent % 2
	var nearest := -1
	var nearest_distance := ATTACK_RADIUS_SQUARED
	for row in range(maxi(0, cell.y - 1), mini(CELLS_PER_AXIS, cell.y + 2)):
		for column in range(maxi(0, cell.x - 1), mini(CELLS_PER_AXIS, cell.x + 2)):
			var candidate := heads[site_offset + row * CELLS_PER_AXIS + column]
			while candidate >= 0:
				if candidate % 2 != faction:
					var distance := origin.distance_squared_to(position[candidate])
					if distance <= nearest_distance:
						nearest_distance = distance
						nearest = candidate
				candidate = links[candidate]
	return nearest

func digest() -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(var_to_bytes([
		tick, rng.state, position, health, next_attack, meditation, route_index, routes,
		route_cursor, alive, moved, meditation_ticks, path_queries, hits,
	]))
	return context.finish().hex_encode()

func visible_agents(center: Vector2i) -> PackedInt32Array:
	var visible := PackedInt32Array()
	var viewport := Rect2(Vector2(center) - Vector2(25, 25), Vector2(50, 50))
	for site in range(site_centers.size()):
		var site_center := site_centers[site]
		var site_start := site_center - Vector2(24, 24)
		if not viewport.intersects(Rect2(site_start, Vector2(SITE_WIDTH, SITE_WIDTH))):
			continue
		var first := site * AGENTS_PER_SITE
		for agent in range(first, mini(first + AGENTS_PER_SITE, population)):
			if health[agent] > 0 and viewport.has_point(site_start + position[agent]):
				visible.append(agent)
	return visible

func counters() -> Dictionary:
	return {"alive": alive, "moved": moved, "meditation_ticks": meditation_ticks, "paths": path_queries, "hits": hits}
