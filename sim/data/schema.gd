class_name DataSchema
extends RefCounted
## The schema version and the category table the registry and the validator share
## (docs/ARCHITECTURE.md 5, 6).
##
## One list, in one order, so a scan is deterministic and a new category is one row here plus
## its class. `dir` is the folder under data/, `script` the Def class every file there must be
## built on, and `key` the registry property the category publishes.

const SCHEMA_VERSION := 1

const DATA_ROOT := "res://data"
const STRINGS_CSV := "res://data/i18n/strings.csv"

## Content categories, in the order the registry publishes them.
const CATEGORIES := [
	{"dir": "cards", "key": "cards", "script": "res://sim/data/defs/card_def.gd", "class": "CardDef"},
	{"dir": "heroes", "key": "heroes", "script": "res://sim/data/defs/hero_def.gd", "class": "HeroDef"},
	{"dir": "enemies", "key": "enemies", "script": "res://sim/data/defs/enemy_def.gd", "class": "EnemyDef"},
	{"dir": "bosses", "key": "bosses", "script": "res://sim/data/defs/boss_def.gd", "class": "BossDef"},
	{"dir": "towers", "key": "towers", "script": "res://sim/data/defs/tower_def.gd", "class": "TowerDef"},
	{"dir": "tools", "key": "tools", "script": "res://sim/data/defs/tool_def.gd", "class": "ToolDef"},
	{"dir": "threats", "key": "threats", "script": "res://sim/data/defs/threat_def.gd", "class": "ThreatDef"},
	{"dir": "runs", "key": "runs", "script": "res://sim/data/defs/run_def.gd", "class": "RunDef"},
	{"dir": "pads", "key": "pads", "script": "res://sim/data/defs/pad_def.gd", "class": "PadDef"},
	{"dir": "quests", "key": "quests", "script": "res://sim/data/defs/quest_def.gd", "class": "QuestDef"},
	{"dir": "audio", "key": "audio", "script": "res://sim/data/defs/audio_def.gd", "class": "AudioDef"},
]

## Single-file resources at the root of data/.
const ROOT_RESOURCES := {
	"balance.tres": "res://sim/data/defs/balance.gd",
}

## Folders under data/ that hold no content definitions.
const NON_CONTENT_DIRS := ["i18n", "theme"]

## Strings every file in a category must declare, non-empty (V2). This is the same table
## tools/check_data.gd enforces before the class cache exists, and the two must agree.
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

## Fields that hold a res:// path to a file, checked by V9.
const ASSET_FIELDS := ["icon_path", "scene_path"]

## A tower's per-level scenes and baked meshes are paths too; V9 checks them through these.
const TOWER_LEVEL_PATH_FIELDS := ["level_scenes", "baked_meshes"]


## The category row for a folder name, or an empty dictionary.
static func category(dir_name: String) -> Dictionary:
	for row in CATEGORIES:
		if row["dir"] == dir_name:
			return row
	return {}


## The category key the registry publishes for a folder name ("" when unknown).
static func key_for(dir_name: String) -> String:
	var row := category(dir_name)
	return String(row.get("key", ""))


## Every content key, in publish order.
static func keys() -> Array[String]:
	var out: Array[String] = []
	for row in CATEGORIES:
		out.append(String(row["key"]))
	return out
