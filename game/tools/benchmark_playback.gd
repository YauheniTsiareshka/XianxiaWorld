extends SceneTree

# Fixed workload: one actual game physics update per rendered frame.
# No autosaves, title menu or vsync. Headless mode measures just the simulation.
const View = preload("res://world_view.gd")
const Save = preload("res://game_save.gd")
const DT := 1.0 / 60.0
const STEPS := 600

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("Expected campaign directory [trials]")
		quit(1)
		return
	var midnight := args.has("midnight")
	var rendered := DisplayServer.get_name() != "headless"
	var trials := maxi(1, args[1].to_int()) if args.size() > 1 else 3
	var raw:=args[0].path_join("day200.bin")
	var snapshot:Dictionary=bytes_to_var(FileAccess.get_file_as_bytes(raw)) if FileAccess.file_exists(raw) else Save.read(args[0].path_join("day-200.sav"))
	if rendered:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		root.size = Vector2i(1040, 790)
	print("mode,speed,trial,mean_us,p95_us,p99_us,max_us,over_16ms,frame_mean_us,frame_p95_us,frame_p99_us,frame_over_16ms")
	for trial in trials:
		for speed in ([3] if midnight else [1, 3]):
			var view := View.new()
			view.persistence_enabled = false
			view.source_path = args[0].path_join("continent.json")
			root.add_child(view)
			view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			view.simulation.load_map(view.world_document)
			if not view.simulation.restore_state(snapshot.duplicate(true)):
				printerr("Check day-200.sav and continent.json")
				quit(1)
				return
			view.title_menu.hide()
			view.session_started = true
			view.set_physics_process(false)
			if rendered:
				view.open_starting_shore()
				view.terrain_view.set_physics_process(false)
			view.select_playback_speed(speed)
			if midnight:
				await benchmark_midnight(view,rendered)
				view.free()
				continue
			var steps := PackedInt64Array()
			var frames := PackedInt64Array()
			var start := view.simulation.elapsed
			for i in range(-60, STEPS):
				var t := Time.get_ticks_usec()
				view._physics_process(DT)
				var cpu := Time.get_ticks_usec() - t
				if rendered:
					view.terrain_view._physics_process(DT)
					await process_frame
				if i >= 0:
					steps.append(cpu)
					frames.append(Time.get_ticks_usec() - t)
			if absf(view.simulation.elapsed - start - (STEPS + 60) * DT * speed) > 0.001:
				printerr("Playback stopped")
				quit(1)
				return
			steps.sort()
			frames.sort()
			print("%s,%d,%d,%.1f,%d,%d,%d,%d,%.1f,%d,%d,%d" % [
				DisplayServer.get_name(), speed, trial + 1, mean(steps), steps[569], steps[593],
				steps[-1], slow(steps), mean(frames), frames[569], frames[593], slow(frames)])
			view.free()
	quit()

func mean(times: PackedInt64Array) -> float:
	var total := 0
	for t in times:
		total += t
	return float(total) / times.size()

func slow(times: PackedInt64Array) -> int:
	return times.size() - times.bsearch(16667)

func benchmark_midnight(view,rendered:bool) -> void:
	var sim=view.simulation
	for n in 3:
		var day:int=sim.migration.day+1
		var target:float=day*sim.SECONDS_PER_DAY-2.025
		while sim.elapsed<target and not sim.life_ended():
			sim.advance(minf(5.0,target-sim.elapsed))
		var frames:=PackedInt64Array()
		var worst:=0
		var peak:=0
		var count:=0
		var total:=0
		for i in 300:
			var start:=Time.get_ticks_usec()
			if i==40:
				sim.society.timings.clear()
				sim.timings.clear()
				sim.profile_ticks=true
				sim.society.profile_ticks=true
			view._physics_process(DT)
			var cost:=Time.get_ticks_usec()-start
			if i==40:
				print("cpu ",sim.timings," ",sim.society.timings)
				sim.profile_ticks=false
				sim.society.profile_ticks=false
			if rendered:
				view.terrain_view._physics_process(DT)
				await process_frame
			if i<10:continue
			var frame:=Time.get_ticks_usec()-start
			frames.append(frame)
			if i==40:peak=frame
			if frame>50000:count+=1
			worst=maxi(worst,cost)
			total+=frame
		assert(sim.regional_day==null and sim.migration.day==day and absf(sim.elapsed-target-15.0)<0.001)
		frames.sort()
		print("day ",day," midnight_us ",peak," worst_physics ",worst," worst_frame ",frames[-1]," p95 ",frames[275]," avg ",total/290.0," over_50ms ",count)
