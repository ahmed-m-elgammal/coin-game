## Data: the content registry, and the only way anything reads content.
##
## Scans res://data/ by category, instantiates every resource as its Def class, validates it
## against the rules in docs/ARCHITECTURE.md section 6, then freezes the registry. Nothing
## reloads at runtime. Game refuses to start a run before the registry is loaded.
##
## The document calls the frozen signal Data.ready; Node already owns a signal of that name,
## so it is `loaded` here, as ARCHITECTURE 6.1 notes.
##
## This node holds no content and no rule: it owns one DataRegistry and republishes it. The
## scan, the validation and the freeze all live in sim/data/, which is why the bench and the
## CI check can load the same data with no scene tree.
extends Node

## Emitted once the registry is loaded, validated and frozen.
signal loaded
## Emitted once, with every problem, when the data set is not playable.
signal failed(problems: Array)

var balance: Balance = null
var cards: Dictionary = {}
var heroes: Dictionary = {}
var enemies: Dictionary = {}
var bosses: Dictionary = {}
var towers: Dictionary = {}
var tools: Dictionary = {}
var threats: Dictionary = {}
var runs: Dictionary = {}
var pads: Dictionary = {}
## The audio map, one resource (T7.2).
var audio: Dictionary = {}

var problems: Array[String] = []
var warnings: Array[String] = []
var registry: DataRegistry = null


func _ready() -> void:
	load_from(DataSchema.DATA_ROOT)


## Load, validate and publish a data root. Returns true when the registry is playable.
func load_from(root: String) -> bool:
	registry = DataRegistry.load_all(root)
	problems = registry.problems
	warnings = registry.warnings
	for w in warnings:
		push_warning("data: %s" % w)
	if not problems.is_empty():
		_fail()
		return false
	var files := 0
	for key in registry.entries:
		files += (registry.entries[key] as Array).size()
	var categories := registry.entries.size()
	if registry.balance != null:
		files += 1
		categories += 1
	print("data: loaded %d files in %d categories" % [files, categories])
	balance = registry.balance
	cards = registry.cards
	heroes = registry.heroes
	enemies = registry.enemies
	bosses = registry.bosses
	towers = registry.towers
	tools = registry.tools
	threats = registry.threats
	runs = registry.runs
	pads = registry.pads
	audio = registry.audio
	_apply_perf()
	loaded.emit()
	return true


## The ids of a category, sorted. Stable across runs (ARCHITECTURE 6.4).
func ids(category: String) -> Array[StringName]:
	if registry == null:
		return []
	return registry.ids(category)


func is_ready() -> bool:
	return registry != null and registry.is_frozen()


## The mobile budget is data (ARCHITECTURE 5.11), so the two settings that have to be right
## before the first frame are applied here rather than left in project.godot.
func _apply_perf() -> void:
	if balance == null or balance.perf == null:
		return
	Engine.max_fps = balance.perf.max_fps
	RenderingServer.directional_shadow_atlas_set_size(balance.perf.shadow_atlas_size, true)


func _fail() -> void:
	for p in problems:
		push_error("data: %s" % p)
	push_error("data: %d problems; the data set is not playable (docs/ARCHITECTURE.md 6.3)" % problems.size())
	# Debug: stop on the problem instead of running with half a data set. A headless run (CI,
	# the bench, the tests) reports and refuses instead of aborting, so the check can print
	# every problem and exit non-zero.
	if OS.is_debug_build() and DisplayServer.get_name() != "headless":
		assert(false, "data: the registry has problems; see the errors above")
	failed.emit(problems)
	if not OS.is_debug_build():
		_show_error_panel()


## Release builds replace the screen with the problems, so a shipped build with bad data tells
## the player and reports the file instead of playing a broken run (ARCHITECTURE 6.3).
func _show_error_panel() -> void:
	if not is_inside_tree():
		return
	var panel := DataErrorPanel.new()
	panel.problems = problems
	get_tree().root.add_child(panel)
