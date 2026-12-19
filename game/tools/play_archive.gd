extends SceneTree

# The source is read-only. Continue writes to a separate campaign, keyed by archive path.
const Save=preload("res://game_save.gd")
const Generator=preload("res://world_generator.gd")
const Main=preload("res://main.tscn")

func _initialize() -> void:
	open.call_deferred()

func open() -> void:
	var args=OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].is_absolute_path():
		printerr("Expected absolute path to a day-XXXX.sav")
		quit(1)
		return
	var source:String=args[0].simplify_path()
	var data:=Save.read(source)
	if data.get("seed")!="41723":
		printerr("Invalid archive or wrong world seed")
		quit(1)
		return
	var root_path:="user://archive-play/"+source.sha256_text().left(24)
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(root_path))!=OK:
		quit(1)
		return
	var map_path:=root_path.path_join("continent.json")
	var file:=FileAccess.open(map_path,FileAccess.WRITE)
	if not file or not file.store_string(JSON.stringify(Generator.generate(41723))):
		quit(1)
		return
	file.close()
	var slot:=Save.path_for(root_path,map_path,data.seed)
	if not FileAccess.file_exists(slot) or "--restart" in args:
		if Save.write(slot,data)!=OK:
			printerr("Working copy not created")
			quit(1)
			return
	var game=Main.instantiate()
	game.source_path=map_path
	game.save_directory=root_path
	root.add_child(game)
	await process_frame
	game.continue_game()
	await process_frame
	if not game.session_started:
		printerr("Cannot open archive")
		quit(1)
		return
	print("PLAY ",game.simulation.migration.day)
	if "--verify" in args:
		game.persistence_enabled=false
		game.queue_free()
		await process_frame
		quit()
