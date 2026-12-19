extends SceneTree
const Save=preload("res://game_save.gd")
const Sim=preload("res://world_simulation.gd")
const Generator=preload("res://world_generator.gd")

func _initialize() -> void:
	verify.call_deferred()

func verify() -> void:
	var world:Dictionary=JSON.parse_string(JSON.stringify(Generator.generate(41723)))
	for path in OS.get_cmdline_user_args():
		var data:=Save.read(path)
		var sim:=Sim.new()
		sim.load_map(world)
		if data.is_empty() or not sim.restore_state(data):
			printerr("FAIL restore ",path)
			quit(1)
			return
		var m=sim.migration
		var y=sim.provinces[1].yin
		if not m.unique_owners(sim.society,sim.provinces,sim.distant,sim.hero) or y.save_state()!=data.provinces[1].yin:
			printerr("FAIL ownership ",path)
			quit(1)
			return
		var date:int=m.day
		var before:=sim.elapsed
		sim.advance(5.0)
		if sim.elapsed<=before:
			printerr("FAIL resume ",path)
			quit(1)
			return
		print("PASS archive ",date)
	quit()
