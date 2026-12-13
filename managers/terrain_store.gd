class_name TerrainStore
extends RefCounted

var directory := "user://terrain_chunks"
var mutex := Mutex.new()
const MAX_BYTES := 1024 * 1024

func digest(raw: PackedByteArray) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(raw)
	return context.finish().hex_encode()

func valid_name(name: String) -> bool:
	if name.length() != 64:
		return false
	for c in name:
		if not c in "0123456789abcdef":
			return false
	return true

func write_entry(entry: Dictionary) -> Dictionary:
	if entry.has("file"):
		var name := str(entry["file"])
		if valid_name(name) and FileAccess.file_exists(directory.path_join(name + ".chunk")):
			return entry
		push_error("A saved terrain chunk is missing or has an invalid filename.")
		return {}
	var raw := var_to_bytes(entry)
	var name := digest(raw)
	var path := directory.path_join(name + ".chunk")
	mutex.lock()
	var error := DirAccess.make_dir_recursive_absolute(directory)
	if error == OK and not FileAccess.file_exists(path):
		var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
		if file == null:
			error = FileAccess.get_open_error()
		else:
			file.store_64(raw.size())
			file.store_buffer(raw.compress(FileAccess.COMPRESSION_ZSTD))
			file.flush()
			error = file.get_error()
			file.close()
			if error == OK:
				error = DirAccess.rename_absolute(path + ".tmp", path)
	mutex.unlock()
	if error != OK:
		push_error("Could not persist edited terrain: " + error_string(error))
		return {}
	var reference := {"file": name}
	if entry.has("k"):
		reference["k"] = entry["k"]
	return reference

func read_entry(entry: Dictionary) -> Dictionary:
	if not entry.has("file"):
		return entry
	var name := str(entry["file"])
	if not valid_name(name):
		push_error("Invalid saved terrain chunk filename.")
		return {}
	var file := FileAccess.open(directory.path_join(name + ".chunk"), FileAccess.READ)
	if file == null:
		push_error("Could not open a saved terrain chunk: " + error_string(FileAccess.get_open_error()))
		return {}
	var size := int(file.get_64())
	if size <= 0 or size > MAX_BYTES or file.get_length() <= 8 or file.get_length() > MAX_BYTES + 8:
		file.close()
		push_error("Invalid saved terrain chunk size.")
		return {}
	var packed := file.get_buffer(file.get_length() - file.get_position())
	file.close()
	var raw := packed.decompress(size, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != size or digest(raw) != name:
		push_error("A saved terrain chunk failed its integrity check.")
		return {}
	var decoded: Variant = bytes_to_var(raw)
	if not decoded is Dictionary or not decoded.has("d") or not decoded.has("m"):
		push_error("Invalid saved terrain chunk data.")
		return {}
	return decoded

func clear() -> Error:
	mutex.lock()
	var error := OK
	if DirAccess.dir_exists_absolute(directory):
		var dir := DirAccess.open(directory)
		if dir == null:
			error = DirAccess.get_open_error()
		else:
			for name in dir.get_files():
				var stem := name.trim_suffix(".tmp").trim_suffix(".chunk")
				if valid_name(stem) and name in [stem + ".chunk", stem + ".chunk.tmp"]:
					error = dir.remove(name)
					if error != OK:
						break
	mutex.unlock()
	return error
