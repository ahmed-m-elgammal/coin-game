class_name SimFixtures
extends RefCounted
## Loads the recorded prototype runs under tests/fixtures/ and compares doubles.
##
## The fixtures were produced by running the prototype's own simulation (src/game/sim.ts from
## github.com/pablitofernandez/coinkeep) under a seeded generator, one process per scenario so
## its entity ids start at 1. tools/reference/ holds the recorder and says how to regenerate
## them. They are evidence, not tuning: nothing in data/ comes from them.


static func load_json(rel_path: String) -> Dictionary:
	var f := FileAccess.open(rel_path, FileAccess.READ)
	if f == null:
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed


static func near(a: float, b: float, tol: float) -> bool:
	return absf(a - b) <= tol


static func fmt(v: float) -> String:
	return "%.9f" % v
