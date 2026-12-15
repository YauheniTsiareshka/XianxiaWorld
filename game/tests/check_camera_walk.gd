extends SceneTree

const Generator = preload("res://world_generator.gd")
const View = preload("res://terrain_view.gd")
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	if not ok:
		printerr("FAIL: ", what)
		failed = true

func run() -> void:
	var view := View.new()
	root.add_child(view)
	view.set_physics_process(false)
	view.size = Vector2(1920, 1080)
	var world: Dictionary = JSON.parse_string(JSON.stringify(Generator.generate(41723)))
	view.show_location(world, Vector2(24698, 85452), "Дорога", true)
	view.simulation.hero_point = view.hero_position
	view.ground.update_internals()
	var times := PackedInt64Array()
	var changes := PackedStringArray()
	var max_cells := 0
	var start := view.center
	for i in 720:
		var old := view.painted_tiles
		var anchor := view.ground.position
		var before := view.center
		var t := Time.get_ticks_usec()
		view.advance_hero(Vector2.UP, 1.0 / 60)
		view.ground.update_internals()
		view.features.update_internals()
		var cost := Time.get_ticks_usec() - t
		times.append(cost)
		if view.painted_tiles != old:
			var kept := old.intersection(view.painted_tiles).get_area()
			max_cells = maxi(max_cells, view.painted_tiles.get_area() - kept)
			changes.append("%.2fs=%dµs" % [i / 60.0, cost])
			if changes.size() == 1:
				check((anchor - view.ground.position).distance_to((view.center - before) * view.display_tile()) < 0.02, "Overlapping tiles must keep their local coordinates while walking")
	times.sort()
	print("Camera rebuild at 1080p: median ", times[360], "us, peak ",times[-1],"us, max new cells ",max_cells,". Updates ", ", ".join(changes).left(260))
	check(start.y - view.center.y > 26 and not changes.is_empty(), "Traverse at least four old camera margins")
	check(max_cells <= view.painted_tiles.size.x, "One new row per crossing at walking speed")
	check(view.ground.get_used_cells().size() == view.painted_tiles.get_area(), "No stale ground or holes after a long walk")
	for at in [Vector2(24672, 85661), Vector2(24735, 85302), Vector2(24687, 85584)]:
		view.apply_teleport(at)
		view.walking = true
		for delta in [Vector2(12, -9), Vector2(-14, 11), Vector2(0, 9), Vector2(7, 0)]:
			view.center += delta
			view.rebuild()
			check_against_full(view)
	view.queue_free()
	if not failed:
		print("PASS: bounded terrain updates on a continuous walk")
	quit(1 if failed else 0)

func layer_state(view: View) -> Dictionary:
	var cells := {}
	for layer: TileMapLayer in [view.ground, view.features]:
		for local in layer.get_used_cells():
			var world := view.terrain_window.anchor + local
			var key := Vector3i(world.x, world.y, int(layer == view.features))
			cells[key] = [layer.get_cell_source_id(local), layer.get_cell_atlas_coords(local)]
	return cells

func check_against_full(view: View) -> void:
	var cells := layer_state(view)
	var shore := view.terrain_window.shore.get_data()
	var land := view.terrain_window.land.get_data()
	var transitions := view.shore_transitions.visible
	var cached := 0
	for bucket in view.chunks.values():
		cached += bucket.size()
	check(cached == view.painted_tiles.grow(1).get_area(), "Only the window and shader border are retained")
	view.paint_terrain(view.painted_tiles)
	check(cells == layer_state(view), "No changed tiles or stale decorations after sliding")
	check(shore == view.terrain_window.shore.get_data() and land == view.terrain_window.land.get_data(), "Water and land samples match a fresh render")
	check(transitions == view.shore_transitions.visible, "Material transition visibility matches")
