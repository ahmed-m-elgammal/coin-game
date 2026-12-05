class_name ProfileStore
extends RefCounted
## Reads and writes `user://profile.json` (docs/META.md 6). The file is written to a temporary
## name and then renamed over the real one, so a kill in the middle of a write leaves the last
## good file instead of half of a new one.

const PATH := "user://profile.json"
const HEADLESS_PATH := "user://profile_headless.json"
const BAD_PATH := "user://profile.bad.json"

enum Status {
	OK,     ## read and used
	EMPTY,  ## no file: a first run, not an error
	NEWER,  ## written by a newer build: played on a temporary profile, never overwritten
	BAD,    ## not readable: set aside, play on an empty profile
}


class Loaded extends RefCounted:
	var profile: Profile = null
	var status: int = Status.EMPTY
	## False when saving would overwrite a file this build must not touch.
	var writable: bool = true


## Read the file at `path`. Never returns a null profile.
static func load_from(path: String = PATH) -> Loaded:
	var out := Loaded.new()
	out.profile = Profile.new()
	if not FileAccess.file_exists(path):
		return out
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		out.status = Status.BAD
		_set_aside(path)
		return out
	var version: int = int(parsed.get("schema_version", 0))
	if version > DataSchema.SCHEMA_VERSION:
		out.status = Status.NEWER
		out.writable = false
		return out
	if version < 1:
		out.status = Status.BAD
		_set_aside(path)
		return out
	out.profile = Profile.from_dict(_migrate(parsed, version))
	out.status = Status.OK
	return out


## Write `profile` to `path`. Returns false when the write or the rename failed.
static func write(profile: Profile, path: String = PATH) -> bool:
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(profile.to_dict()))
	file.close()
	var dir := DirAccess.open(path.get_base_dir())
	if dir == null:
		return false
	if dir.file_exists(path.get_file()):
		dir.remove(path.get_file())
	return dir.rename(tmp.get_file(), path.get_file()) == OK


## Bring an older save up to the current shape. Version 1 is the first, so there is nothing to
## do yet; each future bump adds one step here, in order.
static func _migrate(d: Dictionary, _from_version: int) -> Dictionary:
	return d


static func _set_aside(path: String) -> void:
	var bad := BAD_PATH if path == PATH else path + ".bad"
	var dir := DirAccess.open(path.get_base_dir())
	if dir == null:
		return
	if dir.file_exists(bad.get_file()):
		dir.remove(bad.get_file())
	dir.rename(path.get_file(), bad.get_file())
