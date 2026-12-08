extends RefCounted

const SECTION := "windows"

var path: String
var config := ConfigFile.new()

func _init(file_path := "user://window-layout.cfg") -> void:
	path = file_path
	config.load(path)

func position_for(id: StringName, default_position: Vector2) -> Vector2:
	var saved: Variant = config.get_value(SECTION, String(id), default_position)
	if saved is Vector2 and saved.is_finite():
		return saved
	return default_position

func save_position(id: StringName, point: Vector2) -> void:
	if not point.is_finite():
		return
	var latest := ConfigFile.new()
	if latest.load(path) == OK:
		config = latest
	config.set_value(SECTION, String(id), point)
	var temporary := "%s.%d.tmp" % [path, OS.get_process_id()]
	var result := config.save(temporary)
	if result == OK:
		result = DirAccess.rename_absolute(temporary, path)
	if result != OK:
		push_warning("Could not save the window layout: " + error_string(result))
