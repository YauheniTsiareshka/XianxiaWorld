extends "res://tests/check_hundred_days.gd"

func run() -> void:
	var world = JSON.parse_string(JSON.stringify(Generator.generate(41723)))
	sim.load_map(world)
	var s := sim.society
	var x := s.expeditions
	for i in x.sites.size():
		check(not sim.town.blocks(x.door(i),0.35),"door %d blocked" % i)
		check(not sim.town.blocks(x.cub(i),0.35),"cub %d blocked" % i)
	var caught := {}
	var winners := {}
	var checked := false
	for step in range(0,int(7*s.DAY),5):
		sim.advance(5.0)
		if step%int(s.DAY) == 0:
			print("Day ",step/s.DAY)
			for p in s.living:
				if p.task in [&"seek_cub",&"seek_vault"]:
					print("  ",p.person_name," ",p.task," ",p.point," ",p.mountain_id)
		for p in s.living:
			if p.cultivation != null and p.cultivation.companion.species >= 0 and not caught.has(p.social_id):
				caught[p.social_id] = true
				print("tamed ",p.person_name," ",p.point)
		for a in x.sites:
			if not a.winner.is_empty() and not winners.has(a.winner):
				winners[a.winner] = true
				print("won ",a.winner)
		if not checked and not x.trials.is_empty():
			var loaded := Sim.new()
			loaded.load_map(world)
			check(loaded.restore_state(sim.save_state()),"load NPC trials")
			check(loaded.society.expeditions.trials == x.trials,"trial state")
			checked = true
	print("Tamed ",caught.size()," winners ",winners.size())
	check(not caught.is_empty() and not winners.is_empty() and checked,"NPCs need to tame and loot")
	if not failed: print("PASS: spirit roads")
	quit(int(failed))
