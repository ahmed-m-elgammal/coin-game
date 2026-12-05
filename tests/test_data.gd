extends SceneTree
## coinkeep E3: the data layer, proved by running it.
##
## Usage:  godot --headless --script tests/test_data.gd
## Exit:   0 every claim below holds, 1 one of them failed, 2 the harness could not run.
##
## Three claims, one per T3 task:
##   1. every Def class loads an empty instance, and every file in data/ loads as the class
##      its folder names, with its id (T3.1, T3.2);
##   2. the registry publishes read-only tables whose id lists are sorted, and the Data
##      autoload hands out those same lists (T3.2);
##   3. a deliberately broken file comes back as a V-numbered problem that names the file,
##      while a clean copy of the same set comes back with no problems at all (T3.3).
##
## The broken files are written into a copy of data/ under user://, so the real set is never
## touched and the test can run anywhere data/ is the only copy.

const TEMP_ROOT := "user://e3_data"

var problems: Array[String] = []


func _initialize() -> void:
	quit(_run())


func _run() -> int:
	print("test_data: coinkeep data layer")
	_check_classes_load_empty()
	_check_real_set()
	_check_published()
	_check_broken_copy()
	if problems.is_empty():
		print("test_data: PASS")
		return 0
	for p in problems:
		print("  FAIL ", p)
	print("test_data: %d problem(s)" % problems.size())
	return 1


# --- claim 1: the classes ----------------------------------------------------------------

## Every category names a Def class, and that class loads an empty instance with the two
## fields every Def has. A class that fails to parse would take the whole registry with it.
func _check_classes_load_empty() -> void:
	for row in DataSchema.CATEGORIES:
		var script_path := String(row["script"])
		var want := String(row["class"])
		var script: Script = load(script_path)
		if script == null:
			_fail("class %s: %s does not load" % [want, script_path])
			continue
		if not script.can_instantiate():
			_fail("class %s: %s cannot be instantiated" % [want, script_path])
			continue
		var empty: Object = script.new()
		if not (empty is ContentDef):
			_fail("class %s: an instance is not a ContentDef" % want)
			continue
		var def := empty as ContentDef
		if def.id != &"":
			_fail("class %s: a new instance has id \"%s\"" % [want, def.id])
		if def.schema_version != DataSchema.SCHEMA_VERSION:
			_fail("class %s: a new instance is schema %d, the schema is %d" % [want, def.schema_version, DataSchema.SCHEMA_VERSION])
		print("  class %s loads empty" % want)
	var bal_script: Script = load(String(DataSchema.ROOT_RESOURCES["balance.tres"]))
	if bal_script == null or not (bal_script.new() is Balance):
		_fail("Balance does not load an empty instance")


# --- claim 1: the real set ---------------------------------------------------------------

## The real data set loads, validates clean, and every file is the class its folder names.
func _check_real_set() -> void:
	var reg := DataRegistry.load_all()
	if reg == null:
		_fail("the registry did not load")
		return
	for p in reg.problems:
		_fail("real set: %s" % p)
	if reg.balance == null:
		_fail("real set: balance is not set")
		return
	if reg.balance.caps == null or reg.balance.perf == null:
		_fail("real set: balance.caps or balance.perf is not set")
	var total := 0
	for row in DataSchema.CATEGORIES:
		var key := String(row["key"])
		var want := String(row["class"])
		var entries: Array = reg.entries.get(key, [])
		total += entries.size()
		for e in entries:
			var def: Resource = e["def"]
			var rel := String(e["path"])
			if def == null:
				_fail("%s did not load" % rel)
				continue
			if not (def is ContentDef):
				_fail("%s is not a ContentDef" % rel)
				continue
			if String(def.get_script().resource_path) != String(row["script"]):
				_fail("%s is not built on %s" % [rel, want])
			if def.id == &"":
				_fail("%s has no id" % rel)
			elif String(def.id).to_snake_case() != rel.get_file().get_basename():
				_fail("%s has id \"%s\", which does not match its file name" % [rel, def.id])
		print("  %-9s %d file(s)" % [key, entries.size()])
	print("  %d Def file(s) in %d categories" % [total, DataSchema.CATEGORIES.size()])


# --- claim 2: the published tables ------------------------------------------------------

## The boot loader publishes the same id lists, sorted and stable across loads, and nobody
## can write to them after boot. The autoload is not in the tree in a --script run, so the
## loader is built here and driven directly; that is the same code the autoload runs.
func _check_published() -> void:
	var data: Node = load("res://autoload/data.gd").new()
	if not bool(data.call("load_from", DataSchema.DATA_ROOT)):
		_fail("Data.load_from reported failure: %s" % str(data.get("problems")))
		data.free()
		return
	var registry: DataRegistry = data.get("registry")
	if registry == null or not registry.frozen:
		_fail("the registry is not frozen")
	for row in DataSchema.CATEGORIES:
		var key := String(row["key"])
		var got: Array = data.call("ids", key)
		var want: Array[StringName] = registry.ids(key)
		if got.size() != want.size():
			_fail("Data.ids(\"%s\") has %d ids, the registry has %d" % [key, got.size(), want.size()])
			continue
		for i in range(got.size()):
			if StringName(got[i]) != want[i]:
				_fail("Data.ids(\"%s\") does not match the registry at %d" % [key, i])
				break
			if i > 0 and String(got[i - 1]) > String(got[i]):
				_fail("Data.ids(\"%s\") is not sorted at %d" % [key, i])
				break
	var towers: Dictionary = data.get("towers")
	var enemies: Dictionary = data.get("enemies")
	if not towers.is_read_only():
		_fail("Data.towers is writable after boot")
	if not enemies.is_read_only():
		_fail("Data.enemies is writable after boot")
	if data.get("balance") == null:
		_fail("Data.balance is not published")
	data.free()
	# The same set loaded twice must publish the same id lists: dictionary order is not part
	# of the contract (docs/ARCHITECTURE.md 6.4).
	var again := DataRegistry.load_all()
	var second := DataRegistry.load_all()
	for row2 in DataSchema.CATEGORIES:
		var key2 := String(row2["key"])
		if again.ids(key2) != second.ids(key2):
			_fail("ids(\"%s\") is not stable across loads" % key2)


# --- claim 3: a broken file -------------------------------------------------------------

## A copy of the real set validates clean; then one file at a time is broken and the copy
## must come back with that rule, naming that file.
func _check_broken_copy() -> void:
	_wipe(TEMP_ROOT)
	_copy_tree(DataSchema.DATA_ROOT, TEMP_ROOT)
	var clean := DataValidator.validate_all(TEMP_ROOT)
	if not clean.is_empty():
		_fail("a clean copy of the real set reported %d problem(s): %s" % [clean.size(), str(clean)])
		return
	print("  a clean copy of data/ reports no problems")

	var archer := "%s/towers/archer.tres" % TEMP_ROOT
	_rewrite(archer, "cost = 60", "cost = -5")
	_expect_rule("a negative tower cost", "V3", "data/towers/archer.tres")
	_rewrite(archer, "cost = -5", "cost = 60")

	var warrior := "%s/enemies/warrior.tres" % TEMP_ROOT
	_rewrite(warrior, "id = &\"warrior\"", "id = &\"Warrior_Bad\"")
	_expect_rule("an id that is not a valid id", "V1", "data/enemies/warrior.tres")
	_rewrite(warrior, "id = &\"Warrior_Bad\"", "id = &\"warrior\"")

	var cannon := "%s/towers/cannon.tres" % TEMP_ROOT
	_rewrite(cannon, "icon_path = \"res://assets/icons/towers/tower_cannon.png\"\n", "")
	_expect_rule("a tower with no icon", "V2", "data/towers/cannon.tres")

	var back := DataValidator.validate_all(TEMP_ROOT)
	if back.size() != 1:
		_fail("after the repairs the copy reported %d problem(s), expected the one broken icon: %s" % [back.size(), str(back)])
	_wipe(TEMP_ROOT)


func _expect_rule(label: String, rule: String, rel: String) -> void:
	var found := DataValidator.validate_all(TEMP_ROOT)
	var hit := ""
	for msg in found:
		if msg.begins_with(rel) and msg.contains(": %s " % rule):
			hit = msg
			break
	if hit == "":
		_fail("%s: no %s problem naming %s; got %s" % [label, rule, rel, str(found)])
		return
	print("  %s -> %s" % [label, hit])


# --- files -------------------------------------------------------------------------------

func _rewrite(path: String, from: String, to: String) -> void:
	var text := FileAccess.get_file_as_string(path)
	if not text.contains(from):
		_fail("could not break %s: it has no %s" % [path, from])
		return
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		_fail("could not open %s for writing" % path)
		return
	f.store_string(text.replace(from, to))
	f.close()


func _copy_tree(from: String, to: String) -> void:
	DirAccess.make_dir_recursive_absolute(to)
	for name in DirAccess.get_files_at(from):
		var src := "%s/%s" % [from, name]
		var dst := "%s/%s" % [to, name]
		var err := DirAccess.copy_absolute(src, dst)
		if err != OK:
			_fail("could not copy %s (%d)" % [src, err])
	for dir_name in DirAccess.get_directories_at(from):
		_copy_tree("%s/%s" % [from, dir_name], "%s/%s" % [to, dir_name])


func _wipe(dir_path: String) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	for name in DirAccess.get_files_at(dir_path):
		DirAccess.remove_absolute("%s/%s" % [dir_path, name])
	for dir_name in DirAccess.get_directories_at(dir_path):
		_wipe("%s/%s" % [dir_path, dir_name])
	DirAccess.remove_absolute(dir_path)


func _fail(message: String) -> void:
	problems.append(message)
