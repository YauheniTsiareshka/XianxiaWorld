extends RefCounted

const Town = preload("res://region17_town.gd")
const MAGIC := 0x58585356
const VERSION := 1
const HASH_SIZE := 32
const FORMAT_SIZE := 8
const HEADER_SIZE := FORMAT_SIZE + HASH_SIZE
const MAX_FILE_SIZE := 128 * 1024 * 1024

static func path_for(directory: String, source: String, seed: String) -> String:
	var map_path := source.simplify_path().replace("\\", "/")
	if OS.get_name() == "Windows":
		map_path = map_path.to_lower()
	if seed == Town.SEED:
		# Keep pre-state campaigns in a separate save slot.
		map_path += "#" + Town.Network.LAYOUT + "-provinces-6"
	return directory.path_join(map_path.sha256_text().left(24)).path_join(seed.sha256_text().left(20) + ".sav")

static func write(path: String, snapshot: Dictionary, rotate_backup := true) -> Error:
	var absolute := ProjectSettings.globalize_path(path)
	var error := DirAccess.make_dir_recursive_absolute(absolute.get_base_dir())
	if error != OK:
		return error
	if has_newer_save(path):
		return ERR_FILE_UNRECOGNIZED
	var payload := var_to_bytes(snapshot)
	if payload.is_empty() or payload.size() > MAX_FILE_SIZE - HEADER_SIZE:
		return ERR_INVALID_DATA
	var temporary := "%s.%d.tmp" % [absolute, OS.get_process_id()]
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var header := format_header(VERSION)
	file.store_buffer(header)
	file.store_buffer(checksum(header, payload))
	file.store_buffer(payload)
	file.flush()
	error = file.get_error()
	file.close()
	if error == OK and rotate_backup and not read(path).is_empty():
		error = update_backup(absolute)
	if error == OK:
		error = DirAccess.rename_absolute(temporary, absolute)
	if error != OK:
		DirAccess.remove_absolute(temporary)
	return error

static func update_backup(absolute: String) -> Error:
	var backup := absolute + ".bak"
	var temporary := "%s.%d.tmp" % [backup, OS.get_process_id()]
	var error := DirAccess.copy_absolute(absolute, temporary)
	if error == OK:
		error = DirAccess.rename_absolute(temporary, backup)
	if error != OK and FileAccess.file_exists(temporary):
		DirAccess.remove_absolute(temporary)
	return error

static func read(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var size := file.get_length()
	if not valid_size(size):
		return {}
	var header := file.get_buffer(FORMAT_SIZE)
	if header.decode_u32(0) != MAGIC or header.decode_u32(4) != VERSION:
		return {}
	var payload := verified_payload(file, header, size)
	if payload.is_empty():
		return {}
	var state: Variant = bytes_to_var(payload)
	return state if state is Dictionary else {}

static func has_newer_save(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or not valid_size(file.get_length()):
		return false
	var header := file.get_buffer(FORMAT_SIZE)
	return header.decode_u32(0) == MAGIC and header.decode_u32(4) > VERSION and not verified_payload(file, header, file.get_length()).is_empty()

static func valid_size(size: int) -> bool:
	return size > HEADER_SIZE and size <= MAX_FILE_SIZE

static func format_header(version: int) -> PackedByteArray:
	var header := PackedByteArray()
	header.resize(FORMAT_SIZE)
	header.encode_u32(0, MAGIC)
	header.encode_u32(4, version)
	return header

static func verified_payload(file: FileAccess, header: PackedByteArray, size: int) -> PackedByteArray:
	var digest := file.get_buffer(HASH_SIZE)
	var payload := file.get_buffer(size - HEADER_SIZE)
	if digest == checksum(header, payload):
		return payload
	return PackedByteArray()

static func checksum(header: PackedByteArray, payload: PackedByteArray) -> PackedByteArray:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(header)
	hash.update(payload)
	return hash.finish()
