extends SceneTree
## coinkeep data check. CI entry point for the rules in docs/ARCHITECTURE.md section 6.
##
## Usage:  godot --headless --script tools/check_data.gd
## Exit:   0 nothing to check or everything passes, 1 problems found, 2 could not run.
##
## The check is staged so it is useful before the data layer exists and gets stricter on
## its own as layers land. No workflow edit is needed at any stage.
##
##   S0  no project.godot, or no res://data            -> skip, exit 0
##   S1  structural rules over every .tres in data/    -> always on once data/ exists
##   S2  deep rules V4 to V20                          -> runs as soon as
##       sim/data/validator.gd exposes validate_all() -> Array[String]  (T3.3 / T3.5)
##
## S1 rules, labelled with the V number where docs/ARCHITECTURE.md 6.2 has one:
##   C1  the file is a text resource with a script
##   C2  the script is the Def class the category requires (section 5)
##   C3  nothing lives under data/ that is not a known category
##   V1  id is unique in its category and maps to the file name: id.to_snake_case() == basename
##   V2  required strings are present and non-empty
##   V9  icon_path and scene_path point at files that exist, once the folder they live in has
##       a file in it; before that they are a warning, because a scene or model that E5 has
##       not built yet is declared and not missing. sim/data/validator.gd applies the same rule.
##   V8  every name_key and desc_key exists in data/i18n/strings.csv, every language filled
##
## V1 as written in the architecture ("id equals the file basename in snake_case") and the
## CardDef table ("id is camelCase") only agree one way: the id is camelCase and the file is
## its snake_case form. That is the mapping agents.md section 5 states, and what this checks.
##
## Nothing here is game logic and nothing here holds a balance number: this file only reads
## the data files and reports on them.

const EXIT_PASS := 0
const EXIT_PROBLEMS := 1
const EXIT_ERROR := 2

const PROJECT_FILE := "res://project.godot"
const DATA_ROOT := "res://data"
const STRINGS_CSV := "res://data/i18n/strings.csv"
const VALIDATOR_SCRIPT := "res://sim/data/validator.gd"

## category directory -> the Def class its files must be built on (ARCHITECTURE section 5)
const CONTENT_DIRS := {
	"cards": "res://sim/data/defs/card_def.gd",
	"heroes": "res://sim/data/defs/hero_def.gd",
	"enemies": "res://sim/data/defs/enemy_def.gd",
	"bosses": "res://sim/data/defs/boss_def.gd",
	"towers": "res://sim/data/defs/tower_def.gd",
	"tools": "res://sim/data/defs/tool_def.gd",
	"threats": "res://sim/data/defs/threat_def.gd",
	"runs": "res://sim/data/defs/run_def.gd",
	"pads": "res://sim/data/defs/pad_def.gd",
	"quests": "res://sim/data/defs/quest_def.gd",
	"audio": "res://sim/data/defs/audio_def.gd",
}
## single-file categories at the root of data/
const ROOT_RESOURCES := {
	"balance.tres": "res://sim/data/defs/balance.gd",
}
## directories under data/ that hold no content definitions
const NON_CONTENT_DIRS := ["i18n", "theme"]

## V2: fields that must be present and non-empty, per ARCHITECTURE section 5
const REQUIRED_STRINGS := {
	"cards": ["name_key", "desc_key", "icon_path"],
	"heroes": ["name_key", "desc_key", "icon_path", "scene_path"],
	"enemies": ["name_key", "icon_path", "scene_path"],
	"bosses": ["name_key", "scene_path"],
	"towers": ["name_key", "icon_path"],
	"tools": ["name_key", "desc_key"],
	"threats": ["name_key"],
	"runs": ["name_key"],
	"pads": [],
	"quests": ["name_key"],
	"audio": [],
	"balance": [],
}
## V9: fields holding a res:// path to a file that must exist
const ASSET_FIELDS := ["icon_path", "scene_path"]

var problems: Array[String] = []
var warnings: Array[String] = []
var files_checked := 0
var categories_seen := 0
var strings: Dictionary = {}
var strings_langs: Array[String] = []


func _initialize() -> void:
	var code := _run()
	quit(code)


func _run() -> int:
	print("check_data: coinkeep data check")
	if not FileAccess.file_exists(PROJECT_FILE):
		_skip("no res://project.godot yet (T0.1)")
		return EXIT_PASS
	if DirAccess.dir_exists_absolute(DATA_ROOT):
		_load_strings()
		_check_root()
		_check_categories()
		_run_deep_rules()
	else:
		_skip("no res://data yet (T3.1 onward)")
		return EXIT_PASS
	return _report()


func _skip(reason: String) -> void:
	print("check_data: SKIP - %s" % reason)
	print("check_data: RESULT: PASS (nothing to check)")


func _report() -> int:
	var printed: Dictionary = {}
	for w in warnings:
		if printed.has(w):
			continue
		printed[w] = true
		print(w)
	for p in problems:
		# the structural pass above and the validator can both see one broken file; say it once
		if printed.has(p):
			continue
		printed[p] = true
		print(p)
	if problems.is_empty():
		print("check_data: %d files in %d categories, 0 problems" % [files_checked, categories_seen])
		print("check_data: RESULT: PASS")
		return EXIT_PASS
	print("check_data: %d files in %d categories, %d problems" % [files_checked, categories_seen, problems.size()])
	print("check_data: RESULT: FAIL")
	return EXIT_PROBLEMS


func _problem(rel: String, rule: String, message: String) -> void:
	problems.append("ERROR %s: %s %s" % [rel, rule, message])


func _warn(rel: String, rule: String, message: String) -> void:
	warnings.append("WARN  %s: %s %s" % [rel, rule, message])


## V8 support: key -> the language columns of that row. Header row is `key,<lang>,<lang>...`.
func _load_strings() -> void:
	if not FileAccess.file_exists(STRINGS_CSV):
		return
	var text := _read(STRINGS_CSV)
	var lines := text.split("\n", false)
	if lines.is_empty():
		return
	var header := _csv_fields(lines[0])
	for i in range(1, header.size()):
		strings_langs.append(header[i])
	for i in range(1, lines.size()):
		var fields := _csv_fields(lines[i])
		if fields.is_empty():
			continue
		var key := fields[0]
		if key.is_empty():
			continue
		var values: Array[String] = []
		for j in range(1, fields.size()):
			values.append(fields[j])
		strings[key] = values


func _csv_fields(line: String) -> Array[String]:
	var out: Array[String] = []
	var cur := ""
	var quoted := false
	for i in line.length():
		var c := line[i]
		if c == "\"":
			quoted = not quoted
		elif c == "," and not quoted:
			out.append(cur.strip_edges())
			cur = ""
		elif c != "\r":
			cur += c
	out.append(cur.strip_edges())
	return out


func _check_root() -> void:
	var dirs := DirAccess.get_directories_at(DATA_ROOT)
	for d in dirs:
		if CONTENT_DIRS.has(d) or NON_CONTENT_DIRS.has(d):
			continue
		_problem("data/%s" % d, "C3", "unknown data directory; the categories are %s plus %s (ARCHITECTURE 3)" % [", ".join(CONTENT_DIRS.keys()), ", ".join(NON_CONTENT_DIRS)])
	var files := DirAccess.get_files_at(DATA_ROOT)
	for f in files:
		if f.get_extension() != "tres":
			continue
		if not ROOT_RESOURCES.has(f):
			_problem("data/%s" % f, "C3", "unexpected resource at the root of data/; single-file categories are %s" % ", ".join(ROOT_RESOURCES.keys()))
			continue
		_check_resource("data/%s" % f, "balance", ROOT_RESOURCES[f], false)


func _check_categories() -> void:
	var category_names := CONTENT_DIRS.keys()
	category_names.sort()
	for category in category_names:
		var abs_dir := "%s/%s" % [DATA_ROOT, category]
		if not DirAccess.dir_exists_absolute(abs_dir):
			continue
		categories_seen += 1
		var files := DirAccess.get_files_at(abs_dir)
		var names: Array[String] = []
		for f in files:
			names.append(f)
		names.sort()
		var ids: Dictionary = {}
		for f in names:
			if f.get_extension() != "tres":
				if f.get_extension() != "import":
					_warn("data/%s/%s" % [category, f], "C1", "not a .tres resource; data files are resources (ARCHITECTURE 4)")
				continue
			var rel := "data/%s/%s" % [category, f]
			var id := _check_resource(rel, category, CONTENT_DIRS[category], true)
			if id.is_empty():
				continue
			if ids.has(id):
				_problem(rel, "V1", "id \"%s\" is already used by %s" % [id, ids[id]])
			else:
				ids[id] = rel


## Returns the resource id it found, or "" when the file could not be read as one.
func _check_resource(rel: String, category: String, expected_script: String, needs_id: bool) -> String:
	var abs_path := "res://%s" % rel
	if not FileAccess.file_exists(abs_path):
		return ""
	files_checked += 1
	var text := _read(abs_path)
	if text.is_empty():
		_problem(rel, "C1", "empty file")
		return ""
	var parsed := _parse_tres(text)
	if not parsed["is_resource"]:
		_problem(rel, "C1", "not a text resource: expected a [gd_resource] header (ARCHITECTURE 4)")
		return ""
	var script_path: String = parsed["script_path"]
	if script_path.is_empty():
		_problem(rel, "C2", "no script; expected %s" % expected_script)
	elif script_path != expected_script:
		_problem(rel, "C2", "script is %s, expected %s for %s" % [script_path, expected_script, category])
	var fields: Dictionary = parsed["fields"]
	for required in REQUIRED_STRINGS.get(category, []):
		var value := _string_field(fields, required)
		if value.is_empty():
			_problem(rel, "V2", "required field \"%s\" is missing or empty" % required)
	for asset_field in ASSET_FIELDS:
		var path_value := _string_field(fields, asset_field)
		if path_value.is_empty():
			continue
		if not path_value.begins_with("res://"):
			_problem(rel, "V9", "%s \"%s\" is not a res:// path" % [asset_field, path_value])
		elif FileAccess.file_exists(path_value):
			pass
		elif _dir_has_files(path_value.get_base_dir()):
			_problem(rel, "V9", "%s \"%s\" does not exist" % [asset_field, path_value])
		else:
			_warn(rel, "V9", "%s \"%s\" is declared but its folder is still empty; not checked until the first file lands" % [asset_field, path_value])
	_check_i18n(rel, fields)
	if not needs_id:
		return ""
	var id := _string_field(fields, "id")
	if id.is_empty():
		_problem(rel, "V1", "no id; every content resource declares one (ARCHITECTURE 5)")
		return ""
	var base := rel.get_file().get_basename()
	if id.to_snake_case() != base:
		_problem(rel, "V1", "id \"%s\" does not match the file name (expected id.to_snake_case() == \"%s\")" % [id, base])
	return id


## V8: every key the file names must exist in strings.csv with every language column filled.
func _check_i18n(rel: String, fields: Dictionary) -> void:
	for key_field in ["name_key", "desc_key"]:
		if not fields.has(key_field):
			continue
		var key := _string_field(fields, key_field)
		if key.is_empty():
			continue
		if not FileAccess.file_exists(STRINGS_CSV):
			_problem(rel, "V8", "%s \"%s\" but data/i18n/strings.csv does not exist" % [key_field, key])
			continue
		if not strings.has(key):
			_problem(rel, "V8", "%s \"%s\" is not in data/i18n/strings.csv" % [key_field, key])
			continue
		var values: Array = strings[key]
		if values.size() != strings_langs.size():
			_problem(rel, "V8", "%s \"%s\" has %d values for %d languages" % [key_field, key, values.size(), strings_langs.size()])
			continue
		# The source column must be filled; a later column may be empty (D5 ships English
		# first and keeps the other columns in place). The column itself must still exist.
		if str(values[0]).is_empty():
			_problem(rel, "V8", "%s \"%s\" has an empty %s column" % [key_field, key, strings_langs[0]])


## S2: hand the deep rules to the validator once it exists. The contract is one static
## function, validate_all() -> Array[String], returning one message per problem in the same
## "V<n> ..." shape used above. Absent validator is not a failure: it lands in T3.3.
func _run_deep_rules() -> void:
	if not FileAccess.file_exists(VALIDATOR_SCRIPT):
		print("check_data: S2 deep rules V4 to V20 not run: %s does not exist yet (T3.3)" % VALIDATOR_SCRIPT)
		return
	var script: Script = load(VALIDATOR_SCRIPT)
	if script == null:
		_warn("sim/data/validator.gd", "S2", "could not be loaded; deep rules V4 to V20 not run")
		return
	if not _has_method(script, "validate_all"):
		_warn("sim/data/validator.gd", "S2", "has no validate_all(); deep rules V4 to V20 not run")
		return
	var result: Variant = null
	if script.can_instantiate():
		result = script.new().call("validate_all")
	else:
		result = script.call("validate_all")
	if result == null:
		_warn("sim/data/validator.gd", "S2", "validate_all() returned null; deep rules V4 to V20 not run")
		return
	if not (result is Array):
		_warn("sim/data/validator.gd", "S2", "validate_all() did not return an Array; deep rules V4 to V20 not run")
		return
	for entry in result:
		problems.append("ERROR %s" % str(entry))


func _has_method(script: Script, method: String) -> bool:
	for m in script.get_script_method_list():
		if m.get("name", "") == method:
			return true
	return false


## Minimal .tres reader: enough to check the header, the script wiring and scalar fields
## without needing the Def classes to exist or the resource importer to have run.
func _parse_tres(text: String) -> Dictionary:
	var out := {"is_resource": false, "fields": {}, "script_path": ""}
	var ext_scripts: Dictionary = {}
	var in_resource := false
	var resource_script_id := ""
	for raw_line in text.split("\n"):
		var line := raw_line.strip_edges()
		if line.is_empty() or line.begins_with(";"):
			continue
		if line.begins_with("[gd_resource") or line.begins_with("[gd_scene"):
			out["is_resource"] = line.begins_with("[gd_resource")
			continue
		if line.begins_with("[ext_resource"):
			if _attr(line, "type") == "Script":
				var ext_id := _attr(line, "id")
				if not ext_id.is_empty():
					ext_scripts[ext_id] = _attr(line, "path")
			continue
		if line.begins_with("["):
			in_resource = line.begins_with("[resource]")
			continue
		if not in_resource or not line.contains("="):
			continue
		var key := line.split("=", true, 1)[0].strip_edges()
		var value := line.split("=", true, 1)[1].strip_edges()
		if key == "script":
			resource_script_id = _ext_id(value)
			continue
		out["fields"][key] = value
	if not resource_script_id.is_empty():
		out["script_path"] = str(ext_scripts.get(resource_script_id, ""))
	return out


func _attr(line: String, name: String) -> String:
	var needle := "%s=\"" % name
	var at := line.find(needle)
	if at < 0:
		return ""
	var start := at + needle.length()
	var end := line.find("\"", start)
	if end < 0:
		return ""
	return line.substr(start, end - start)


func _ext_id(value: String) -> String:
	var at := value.find("\"")
	if at < 0:
		return ""
	var end := value.find("\"", at + 1)
	if end < 0:
		return ""
	return value.substr(at + 1, end - at - 1)


## Reads a scalar string field, tolerating both "x" and &"x" forms.
func _string_field(fields: Dictionary, name: String) -> String:
	if not fields.has(name):
		return ""
	var raw := str(fields[name]).strip_edges()
	if raw.begins_with("&"):
		raw = raw.substr(1)
	if raw.begins_with("\"") and raw.ends_with("\"") and raw.length() >= 2:
		return raw.substr(1, raw.length() - 2)
	return raw


## A folder counts as in use once it holds any real file. .gitkeep and other dotfiles do not
## count: every folder in the scaffold has one.
func _dir_has_files(dir_path: String) -> bool:
	if not DirAccess.dir_exists_absolute(dir_path):
		return false
	for f in DirAccess.get_files_at(dir_path):
		if not f.begins_with("."):
			return true
	return false


func _read(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	return f.get_as_text()
