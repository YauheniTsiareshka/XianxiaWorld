extends SceneTree

const Sim = preload("res://world_simulation.gd")
const Rooms = preload("res://building_interior.gd")
const Generator = preload("res://world_generator.gd")

func _initialize() -> void:
	var sim := Sim.new()
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	var s := sim.society
	var failed := false
	for i in Rooms.ROOM_SIZE.size():
		var room := Rooms.place(i, 10.0, Vector2.ZERO) as Rooms
		if room == null or (room.art != null and room.art.get_size() != Rooms.ROOM_SIZE[i]):
			printerr("Room collision dimensions do not match sprite ", i)
			failed = true
	for city in 3:
		var lord := s.office_holder(city, &"lord")
		s.start_star_search(lord, int(city == 1), 0)
		var outside := false
		for i in 420:
			s.index_gate_traffic()
			s.advance_mountain(lord, 5.0, int(i / 120.0))
			lord.room = sim.town.building_at(lord.point, 0)
			outside = outside or sim.town.city_at(lord.point) < 0
			if lord.mountain_id < 0:
				break
		print(lord.person_name, " left city=", outside, " returned=", lord.room == lord.home_room, " task=", lord.task)
		if not outside or lord.mountain_id >= 0 or lord.room != lord.home_room:
			failed = true
		# A long tick can cross the doorway and finish the route in one go.
		lord.point = sim.town.buildings[lord.home_room].foot + Vector2.DOWN
		lord.room = -1
		lord.mountain_id = 0
		lord.task = &"star_return"
		s.set_route(lord, PackedVector2Array([lord.point + Vector2.UP * 2, s.office_position(lord.home_room)]))
		sim.advance(5.0)
		if lord.mountain_id != -1 or lord.room != lord.home_room:
			printerr("Incorrect room on return ", lord.person_name)
			failed = true
	quit(int(failed))
