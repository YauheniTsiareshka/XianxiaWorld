extends SceneTree

const Generator = preload("res://world_generator.gd")
const WorldData = preload("res://world_data.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var output := WorldData.default_path()
	var seed_value: int = randi()
	var interval := 0
	var count := 0
	for argument in OS.get_cmdline_user_args():
		var parts := argument.split("=", true, 1)
		if parts.size() != 2 or parts[1].is_empty():
			usage()
			return
		match parts[0]:
			"--output": output = WorldData.absolute_path(parts[1])
			"--seed":
				if not parts[1].is_valid_int():
					usage()
					return
				seed_value = int(parts[1])
			"--repeat", "--count":
				if not parts[1].is_valid_int() or int(parts[1]) < 1:
					usage()
					return
				if parts[0] == "--repeat":
					interval = int(parts[1])
				else:
					count = int(parts[1])
			_:
				usage()
				return
	if interval == 0 and count > 1:
		usage()
		return
	var completed := 0
	while true:
		var map := Generator.generate(seed_value)
		if map.is_empty():
			printerr("Could not generate a contiguous continent for seed ", seed_value)
			quit(1)
			return
		var error := write_map(output, map)
		if error != OK:
			printerr("Could not save ", output, ": ", error_string(error))
			quit(1)
			return
		print("Saved world seed ", seed_value, " · ", map.regions.size(), " regions · ", output)
		completed += 1
		if interval == 0 or (count > 0 and completed >= count):
			quit()
			return
		seed_value += 1
		await create_timer(interval).timeout

func write_map(output: String, map: Dictionary) -> Error:
	var directory_error := DirAccess.make_dir_recursive_absolute(output.get_base_dir())
	if directory_error != OK:
		return directory_error
	var temporary := output + "." + str(OS.get_process_id()) + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var written := file.store_string(JSON.stringify(map, "", true, true) + "\n")
	file.close()
	var error := DirAccess.rename_absolute(temporary, output) if written else ERR_FILE_CANT_WRITE
	if error != OK:
		DirAccess.remove_absolute(temporary)
	return error

func usage() -> void:
	printerr("Usage: godot --headless --path game --script res://tools/generate_world.gd -- [--seed=41723] [--output=PATH] [--repeat=SECONDS [--count=GENERATIONS]]")
	quit(2)
