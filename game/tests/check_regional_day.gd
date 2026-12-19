extends SceneTree
const Sim=preload("res://world_simulation.gd")
const Generator=preload("res://world_generator.gd")

func _initialize():
	var world=JSON.parse_string(JSON.stringify(Generator.generate(41723)))
	var a:=Sim.new()
	var b:=Sim.new()
	a.load_map(world)
	b.load_map(world)
	for day in range(1,5):
		a.elapsed=day*Sim.SECONDS_PER_DAY
		b.elapsed=a.elapsed
		a.advance_regions()
		b.advance_regions(1)
		assert(b.regional_day!=null)
		var count:=0
		while b.regional_day!=null:
			b.advance_regions(1)
			count+=1
			assert(count<10000)
		assert(a.migration.save_state()==b.migration.save_state())
		for id in a.provinces:
			assert(a.provinces[id].save_state()==b.provinces[id].save_state())
	b.elapsed=5*Sim.SECONDS_PER_DAY-0.01
	b.society.last_day=4
	b.advance_frame(0.03)
	assert(b.regional_day!=null)
	var snapshot:=b.save_state()
	assert(b.regional_day==null and b.migration.day==5)
	assert(b.save_state().migration==snapshot.migration)
	var restored:=Sim.new()
	restored.load_map(world)
	assert(restored.restore_state(snapshot))
	assert(restored.migration.save_state()==snapshot.migration)
	print("PASS: sliced day, deterministic regional state and mid-frame save")
	quit()
