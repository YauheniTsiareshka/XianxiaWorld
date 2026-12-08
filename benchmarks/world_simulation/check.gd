extends SceneTree

const World = preload("res://world.gd")

func _initialize() -> void:
	var failures: PackedStringArray = []
	var world = World.new(100, 17, "everyday")
	var original_state: String = world.digest()
	for tick in range(80):
		world.step(30 if tick == 10 else 0)
	var counters: Dictionary = world.counters()
	if counters.alive != 100 or counters.moved == 0 or world.digest() == original_state:
		failures.append("Population must advance independently of the camera.")
	if counters.meditation_ticks == 0 or counters.paths < 130:
		failures.append("Agents must cultivate and the routing stressor must issue real requests.")
	var detour: PackedVector2Array = world.navigation.get_point_path(Vector2i(11, 10), Vector2i(13, 10))
	if detour.size() <= 3 or detour.has(Vector2(12.5, 10.5)):
		failures.append("Pathfinding must detour around the wall between two open cells.")
	for agent_position in world.position:
		if world.navigation.is_point_solid(Vector2i(agent_position)):
			failures.append("An agent ended its move inside a navigation obstacle.")
			break

	var observed = World.new(100, 17, "combat")
	var distant = World.new(100, 17, "combat")
	var visible: int = 0
	for tick in range(120):
		observed.step()
		distant.step()
		visible += observed.visible_agents(Vector2i(2500, 2500)).size()
		if not distant.visible_agents(Vector2i(90000, 90000)).is_empty():
			failures.append("An empty viewport reported visible agents.")
			break
	if visible == 0 or distant.counters().hits == 0:
		failures.append("The same battle must deal damage both on and off camera.")
	if observed.digest() != distant.digest():
		failures.append("Viewport queries changed the outcome of combat.")

	var large_world = World.new(50000, 17, "combat")
	var map_bounds := Rect2(0, 0, 100000, 100000)
	if large_world.site_centers.size() != 500:
		failures.append("The 50,000-agent test must have 500 sites at the original density.")
	for center in large_world.site_centers:
		var site := Rect2(center - Vector2(24, 24), Vector2(48, 48))
		if not map_bounds.encloses(site):
			failures.append("Every site must fit inside the 100 x 100 km map at 50,000 agents.")
			break

	for failure in failures:
		print("FAIL: ", failure)
	if failures.is_empty():
		print("PASS: movement, cultivation, routing around obstacles, off-camera combat, camera independence")
	quit(0 if failures.is_empty() else 1)
