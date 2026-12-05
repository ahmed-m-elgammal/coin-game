class_name DataRegistry
extends RefCounted
## Scans res://data/, instantiates every resource as its Def class, validates it, freezes the
## result and publishes it (docs/ARCHITECTURE.md 6.1, 6.4).
##
## No Node, no signal, no clock: this is a plain object so the bench, the CI check and the
## editor can all load the same registry without a scene tree (agents.md 4). The Data autoload
## owns one instance and is the only thing that publishes it to the game.
##
## Freezing means two things: the dictionaries the registry publishes are made read-only, so a
## write after boot is an error rather than a mystery, and the registry itself refuses to
## rebuild. Nothing reloads at runtime.

const DEFAULT_ROOT := "res://data"

## The root this registry was scanned from.
var root: String = DEFAULT_ROOT

## category key -> Array of {path: String, id: StringName, def: Resource}, in file-name order.
## The validator reads this; the game reads the dictionaries below.
var entries: Dictionary = {}

var balance: Balance = null
var cards: Dictionary = {}
var heroes: Dictionary = {}
var enemies: Dictionary = {}
var bosses: Dictionary = {}
var towers: Dictionary = {}
var tools: Dictionary = {}
## Keyed by the tier integer, not by id: the lookup everyone uses is the number (6.4).
var threats: Dictionary = {}
var runs: Dictionary = {}
var pads: Dictionary = {}
## The daily quest pool (docs/META.md 7), keyed by id.
var quests: Dictionary = {}
## The one audio map (T7.2), keyed by its id.
var audio: Dictionary = {}

## Everything that stops the registry from being published, in the V-numbered shape of 6.3.
var problems: Array[String] = []
## Problems that do not stop publication, such as a declared path whose folder is still empty.
var warnings: Array[String] = []
var frozen: bool = false

var _ids: Dictionary = {}


## Read and instantiate every file under `scan_root`. Structural checks only (C1, C2): the
## deep rules are the validator's, so the two stages never disagree about a file.
static func scan(scan_root: String = DEFAULT_ROOT) -> DataRegistry:
	var reg := DataRegistry.new()
	reg.root = scan_root
	if not DirAccess.dir_exists_absolute(scan_root):
		return reg
	reg._scan_root()
	for row in DataSchema.CATEGORIES:
		reg._scan_category(String(row["dir"]), String(row["script"]), String(row["class"]))
	return reg


## Scan, validate, and publish when nothing is wrong. A registry with problems publishes
## nothing: `frozen` stays false and every dictionary stays empty, so a caller cannot start a
## run on half a data set (6.3).
static func load_all(load_root: String = DEFAULT_ROOT) -> DataRegistry:
	var reg := scan(load_root)
	var found := DataValidator.validate(reg)
	reg.problems = found["problems"]
	reg.warnings = found["warnings"]
	if reg.problems.is_empty():
		reg._publish()
	return reg


## The names of the resources in one data directory.
##
## An exported pack stores a converted resource under `.godot/exported/` and lists a
## `<name>.remap` sidecar next to it, not `<name>` itself, so a scan of a pack sees the
## sidecar and would otherwise find no data at all. Reading the sidecar name as the
## resource it points at is what makes a pack scan see what a project scan sees; loading
## the plain name works because the pack resolves it through the remap.
static func _resource_names(listed: PackedStringArray) -> PackedStringArray:
	var names := PackedStringArray()
	var seen := {}
	for name in listed:
		var resource: String = name.trim_suffix(".remap") if name.ends_with(".remap") else name
		if seen.has(resource):
			continue
		seen[resource] = true
		names.append(resource)
	return names


func _scan_root() -> void:
	var dirs := DirAccess.get_directories_at(root)
	dirs.sort()
	for d in dirs:
		if DataSchema.key_for(d) != "" or DataSchema.NON_CONTENT_DIRS.has(d):
			continue
		_problem("data/%s" % d, "C3", "unknown data directory; the categories are %s plus %s" % [_join_dirs(), ", ".join(DataSchema.NON_CONTENT_DIRS)])
	var files := _resource_names(DirAccess.get_files_at(root))
	files.sort()
	for f in files:
		if f.get_extension() != "tres":
			continue
		if not DataSchema.ROOT_RESOURCES.has(f):
			_problem("data/%s" % f, "C3", "unexpected resource at the root of data/; single-file categories are %s" % ", ".join(DataSchema.ROOT_RESOURCES.keys()))
			continue
		var path := "%s/%s" % [root, f]
		var res := _load_as(path, String(DataSchema.ROOT_RESOURCES[f]), "balance", "data/%s" % f)
		if res != null:
			balance = res as Balance


func _scan_category(dir_name: String, script_path: String, class_name_want: String) -> void:
	var abs_dir := "%s/%s" % [root, dir_name]
	if not DirAccess.dir_exists_absolute(abs_dir):
		return
	var key := DataSchema.key_for(dir_name)
	entries[key] = []
	var files := _resource_names(DirAccess.get_files_at(abs_dir))
	files.sort()
	for f in files:
		if f.get_extension() != "tres":
			if f.get_extension() != "import" and not f.begins_with("."):
				_problem("data/%s/%s" % [dir_name, f], "C1", "not a .tres resource; data files are resources (ARCHITECTURE 4)")
			continue
		var path := "%s/%s" % [abs_dir, f]
		var rel := "data/%s/%s" % [dir_name, f]
		var res := _load_as(path, script_path, class_name_want, rel)
		if res == null:
			continue
		var id: StringName = &""
		if res is ContentDef:
			id = (res as ContentDef).id
		(entries[key] as Array).append({"path": rel, "id": id, "def": res})


## Load one file and check it is the class its category requires (C1, C2).
func _load_as(path: String, script_path: String, class_name_want: String, rel: String) -> Resource:
	# In a pack the resource is not at this path: it is a converted copy under
	# `.godot/exported/` and `path + ".remap"` is what points at it, so FileAccess cannot
	# see it even though ResourceLoader can. Both are asked, and a file that is in neither
	# is the missing file this check is about.
	if not FileAccess.file_exists(path) and not ResourceLoader.exists(path):
		_problem(rel, "C1", "file does not exist")
		return null
	var res := ResourceLoader.load(path)
	if res == null:
		_problem(rel, "C1", "could not be loaded as a resource; is the script parseable?")
		return null
	if not (res is Resource):
		_problem(rel, "C1", "not a resource")
		return null
	var script: Script = res.get_script()
	if script == null:
		_problem(rel, "C2", "no script; expected %s" % script_path)
		return null
	if String(script.resource_path) != script_path:
		_problem(rel, "C2", "script is %s, expected %s for %s" % [script.resource_path, script_path, class_name_want])
		return null
	return res


## Build the published dictionaries and make them read-only. Only called when validation is
## clean, so a published registry is always a whole data set.
func _publish() -> void:
	cards = _dict_of("cards")
	heroes = _dict_of("heroes")
	enemies = _dict_of("enemies")
	bosses = _dict_of("bosses")
	towers = _dict_of("towers")
	tools = _dict_of("tools")
	runs = _dict_of("runs")
	pads = _dict_of("pads")
	quests = _dict_of("quests")
	audio = _dict_of("audio")
	threats = _threats_by_tier()
	for key in DataSchema.keys():
		_ids[key] = _sorted_ids(key)
	for d in [cards, heroes, enemies, bosses, towers, tools, threats, runs, pads, quests, audio]:
		(d as Dictionary).make_read_only()
	for key in _ids.keys():
		(_ids[key] as Array).make_read_only()
	frozen = true


func _dict_of(key: String) -> Dictionary:
	var out := {}
	for e in entries.get(key, []):
		var id: StringName = e["id"]
		if id == &"":
			continue
		out[id] = e["def"]
	return out


func _threats_by_tier() -> Dictionary:
	var out := {}
	for e in entries.get("threats", []):
		var def := e["def"] as ThreatDef
		if def != null:
			out[def.tier] = def
	return out


func _sorted_ids(key: String) -> Array[StringName]:
	var names: Array[String] = []
	for e in entries.get(key, []):
		var id: StringName = e["id"]
		if id != &"":
			names.append(String(id))
	names.sort()
	var out: Array[StringName] = []
	for n in names:
		out.append(StringName(n))
	return out


## The ids of a category, sorted. Stable across runs and machines: dictionary order is not
## part of the contract (6.4).
func ids(category: String) -> Array[StringName]:
	var out: Array[StringName] = []
	for id in _ids.get(category, []):
		out.append(id)
	return out


func get_def(category: String, id: StringName) -> Resource:
	var dict: Dictionary = {
		"cards": cards, "heroes": heroes, "enemies": enemies, "bosses": bosses,
		"towers": towers, "tools": tools, "runs": runs, "pads": pads,
	}.get(category, {})
	if dict.has(id):
		return dict[id]
	# before publish (during validation) the dictionaries are still empty, so fall back to the
	# scanned entries: the rules have to see the data they are checking
	for e in entries.get(category, []):
		if StringName(e["id"]) == id:
			return e["def"]
	return null


## The ThreatDef for a tier. Threats are keyed by the tier integer, not by id, so this reads
## the scanned entries before publication and the published table after it: the validator runs
## before the tables exist and has to see the same data the game will (V7, V11).
func threat_for_tier(tier: int) -> ThreatDef:
	if threats.has(tier):
		return threats[tier] as ThreatDef
	for e in entries.get("threats", []):
		var def := e["def"] as ThreatDef
		if def != null and def.tier == tier:
			return def
	return null


func has(category: String, id: StringName) -> bool:
	return get_def(category, id) != null


func count(category: String) -> int:
	if category == "threats":
		return threats.size()
	var rows: Array = entries.get(category, [])
	return rows.size()


## True once the registry is published. A registry that is not frozen must not be played.
func is_frozen() -> bool:
	return frozen


func _problem(rel: String, rule: String, message: String) -> void:
	problems.append("%s: %s %s" % [rel, rule, message])


func _join_dirs() -> String:
	var out: Array[String] = []
	for row in DataSchema.CATEGORIES:
		out.append(String(row["dir"]))
	return ", ".join(out)
