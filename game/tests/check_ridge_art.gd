extends "res://tests/check_hundred_days.gd"

const Overlay = preload("res://region17_overlay.gd")

func run() -> void:
	sim.load_map(JSON.parse_string(JSON.stringify(Generator.generate(41723))))
	for formation in sim.town.ridges:
		var outline: PackedVector2Array = formation.outline.duplicate()
		var origin := Vector2(24672, 85661)
		var ridge := Overlay.Ridge.new(formation, origin)
		var art: Variant = ridge.get("art")
		check(art is Array and art.size() >= 4, "Cliffs, terraces and scree have separate images")
		if art is Array:
			for frame in art:
				check(frame.get_width() > 350 and frame.get_height() > 200, "Rock art retains detail at walking scale")
				check(frame.atlas.has_alpha(), "Rock silhouettes are transparent")
		check(formation.outline == outline and ridge.position + origin == formation.bounds.position, "Terrain decoration respects the collision footprint")
		ridge.free()
	if not failed:
		print("PASS: ridge artwork and placement on both formations")
	quit(1 if failed else 0)
