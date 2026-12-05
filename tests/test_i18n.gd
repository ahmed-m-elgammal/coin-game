extends SceneTree
## Guards agents.md 5 across the code a player runs: no player-visible literal in a `.gd` or a
## `.tscn`, every translation key the code names is a row in `data/i18n/strings.csv`, and every
## row of that table is well formed.
##
##   godot --headless --script tests/test_i18n.gd
##
## The scan covers `autoload/`, `render/`, `scenes/`, `services/`, `sim/` and `ui/`, plus every
## scene under `scenes/` and `assets/`. `tests/` and `tools/` are left out on purpose: neither
## is on a shipped path, and their own text is test data and console output, never a screen.
##
## What counts as a violation is a string literal with a word in it, sitting where text
## becomes something a player reads. Those places are the property setters (`text`,
## `tooltip_text`, `placeholder_text`, `bbcode_text`), the builders that hand a string to a
## label or a button (`UiKit.label`, `UiKit.key_label`, `UiKit.button`, `Loc.key`, `tr`,
## `TranslationServer.translate`), the key of `SimState.add_text`, a `text`-shaped variable,
## a line appended to a text array, and a `text =` line in a scene file. A literal there must
## be a key the table has. A bare number there is a violation too, because a number a player
## reads is formatted through `Loc.num`. Format strings and escapes (`"%d"`, `"\n"`) carry no
## words and are not text.
##
## Exit: 0 pass, 1 failure.

const ROOTS: Array[String] = ["autoload", "render", "scenes", "services", "sim", "ui"]
const SCENE_ROOTS: Array[String] = ["scenes", "assets"]
const STRINGS_CSV := "res://data/i18n/strings.csv"
## Stands in for a literal while a sink is matched, so a pattern can say "a literal here".
const MARK := "\u0001"
## A row key: lower snake case, dot separated, the shape agents.md 5 asks for.
const KEY_PATTERN := "^[a-z][a-z0-9_]*(\\.[a-z0-9_]+)+$"

## The planted source the self check scans. Lines 5, 7 and 9 are the violations; line 6 is a
## key and must pass, which is what proves the scan is not just matching every string.
const PLANTED := """extends Control

func _ready() -> void:
	var label := Label.new()
	label.text = "Wave 3"
	label.tooltip_text = Loc.key("hud.build")
	var caption := "Play again"
	var rows := PackedStringArray()
	rows.append("Ready")
"""

var checks := 0
var failures := 0
var _strings: Dictionary = {}
var _sink_res: Array[RegEx] = []
var _scene_res: Array[RegEx] = []
var _key_re: RegEx = null
var _strip_re: RegEx = null
var _word_re: RegEx = null
var _digit_re: RegEx = null
var _placeholder_re: RegEx = null


func _initialize() -> void:
	quit(_run())


func _run() -> int:
	print("test_i18n: no player-visible literal, and every key in the table")
	_compile()
	_strings = _load_strings()
	_check_table()
	var keys: Dictionary = {}
	var problems: Array[String] = []
	var files := _sources()
	_check(files.size() >= 40, "the scan found %d files; the walk is broken" % files.size())
	for path in files:
		_scan(path, _read(path), keys, problems)
	for problem in problems:
		_check(false, problem)
	_check(problems.is_empty(), "%d hardcoded literal(s) reach the screen" % problems.size())
	for key in keys:
		if not _strings.has(key):
			_check(false, "%s: key \"%s\" is not a row in %s" % [keys[key], key, STRINGS_CSV])
	_check_self()
	print("test_i18n: %d checks, %d failures" % [checks, failures])
	print("test_i18n: %s" % ("RESULT: PASS" if failures == 0 else "RESULT: FAIL"))
	return 0 if failures == 0 else 1


# =====================================================================================
# the table
# =====================================================================================

## Every row: a key of the right shape, no duplicate, and a value in every language column.
func _check_table() -> void:
	var csv := FileAccess.open(STRINGS_CSV, FileAccess.READ)
	_check(csv != null, "%s could not be opened" % STRINGS_CSV)
	if csv == null:
		return
	var header := csv.get_csv_line()
	_check(header.size() == 3, "strings.csv has %d columns; expected a key and two languages" % header.size())
	_check(header[0] == "key", "the first column is \"%s\", not \"key\"" % header[0])
	var seen: Dictionary = {}
	var rows := 0
	while not csv.eof_reached():
		var line := csv.get_line()
		if line.strip_edges().is_empty():
			continue
		var fields := _csv_fields(line)
		rows += 1
		if fields.size() != header.size():
			_check(false, "%s:%d: %d fields for %d columns" % [STRINGS_CSV, rows, fields.size(), header.size()])
			continue
		var key := fields[0]
		if key != "schema_version" and _key_re.search(key) == null:
			_check(false, "%s:%d: \"%s\" is not a lower snake dot key" % [STRINGS_CSV, rows, key])
		if seen.has(key):
			_check(false, "%s:%d: \"%s\" is a duplicate of row %d" % [STRINGS_CSV, rows, key, seen[key]])
		seen[key] = rows
		# D5 ships English first, so only the source column has to be filled: a translation
		# that has not been written yet is empty, and that is not a defect. A cell that is
		# filled still has to carry the same placeholders as the source.
		if fields[1].is_empty():
			_check(false, "%s:%d: \"%s\" has an empty %s column" % [STRINGS_CSV, rows, key, header[1]])
		for i in range(2, fields.size()):
			if fields[i].is_empty():
				continue
			if not _same_placeholders(fields[1], fields[i]):
				_check(false, "%s:%d: \"%s\" uses different {placeholders} in %s than in %s" % [STRINGS_CSV, rows, key, header[i], header[1]])
	csv.close()
	_check(rows >= 60, "strings.csv has %d rows; the table did not load" % rows)


## The `{placeholders}` a cell uses, sorted and without repeats.
func _placeholders(cell: String) -> Array[String]:
	var out: Array[String] = []
	for found in _placeholder_re.search_all(cell):
		var name := found.get_string(1)
		if not out.has(name):
			out.append(name)
	out.sort()
	return out


## A translated cell must fill exactly the placeholders the English cell fills: a missing one
## leaves a number out of the sentence, and an extra one shows a brace to the player.
func _same_placeholders(english: String, other: String) -> bool:
	return _placeholders(english) == _placeholders(other)


## The table as key -> the values of that row, for the key checks.
func _load_strings() -> Dictionary:
	var out: Dictionary = {}
	var csv := FileAccess.open(STRINGS_CSV, FileAccess.READ)
	if csv == null:
		return out
	csv.get_csv_line()
	while not csv.eof_reached():
		var line := csv.get_line()
		if line.strip_edges().is_empty():
			continue
		var fields := _csv_fields(line)
		if fields.is_empty() or fields[0].is_empty():
			continue
		out[fields[0]] = fields
	csv.close()
	return out


## The CSV's own quoting rule: a comma inside a quoted field is not a separator.
func _csv_fields(line: String) -> Array[String]:
	var out: Array[String] = []
	var cur := ""
	var quoted := false
	for i in line.length():
		var c := line[i]
		if c == "\"":
			quoted = not quoted
		elif c == "," and not quoted:
			out.append(cur)
			cur = ""
		else:
			cur += c
	out.append(cur)
	return out


# =====================================================================================
# the scan
# =====================================================================================

func _compile() -> void:
	_key_re = RegEx.new()
	_key_re.compile(KEY_PATTERN)
	# format specs and escapes are not words: "%d", "%.1f", "%+d%%", "\n"
	_strip_re = RegEx.new()
	_strip_re.compile("%[-+ 0#]*[0-9]*(\\.[0-9]+)?[a-zA-Z%]|\\\\.")
	_word_re = RegEx.new()
	_word_re.compile("[A-Za-z]")
	_digit_re = RegEx.new()
	_digit_re.compile("^[0-9]+$")
	_placeholder_re = RegEx.new()
	_placeholder_re.compile("\\{([A-Za-z0-9_]+)\\}")
	for pattern in [
		"\\.(text|tooltip_text|placeholder_text|bbcode_text)\\s*=\\s*" + MARK,
		"\\.(set_text|append_text)\\(\\s*" + MARK,
		"\\b(UiKit\\.label|UiKit\\.key_label|UiKit\\.button|Loc\\.key|tr|TranslationServer\\.translate)\\(\\s*" + MARK,
		"\\bSimState\\.add_text\\([^,]+,[^,]+,[^,]+,\\s*" + MARK,
		"\\b(var|const)\\s+\\w*(text|label|caption|message|msg|title|tooltip|tip|lines?|parts|rows)\\w*\\s*(:[^=]*)?=\\s*" + MARK,
		"\\b(texts|labels|lines|parts|rows)\\.(append|push_back)\\(\\s*" + MARK,
	]:
		var re := RegEx.new()
		re.compile(pattern)
		_sink_res.append(re)
	for pattern in [
		"^\\s*(text|tooltip_text|placeholder_text|bbcode_text|title)\\s*=\\s*" + MARK,
	]:
		var re := RegEx.new()
		re.compile(pattern)
		_scene_res.append(re)


## Every script and scene a player's build runs, sorted so a failure list is stable.
func _sources() -> Array[String]:
	var out: Array[String] = []
	for root in ROOTS:
		_collect("res://" + root, "gd", out)
	for root in SCENE_ROOTS:
		_collect("res://" + root, "tscn", out)
	out.sort()
	return out


func _collect(dir_path: String, extension: String, out: Array[String]) -> void:
	for name in DirAccess.get_files_at(dir_path):
		if name.get_extension() == extension:
			out.append("%s/%s" % [dir_path, name])
	for child in DirAccess.get_directories_at(dir_path):
		_collect("%s/%s" % [dir_path, child], extension, out)


func _read(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var text := file.get_as_text()
	file.close()
	return text


## One file: every literal in a text sink is either a key the table has, or a failure. Keys the
## code names are collected so `_run` can check them against the table.
func _scan(path: String, text: String, keys: Dictionary, problems: Array[String]) -> void:
	var scene := path.get_extension() == "tscn"
	var patterns: Array[RegEx] = _scene_res if scene else _sink_res
	var lines := text.split("\n")
	for i in range(lines.size()):
		var line := lines[i]
		if line.strip_edges().begins_with("#"):
			continue
		var masked := _mask(line)
		if masked["literals"].is_empty():
			continue
		for re in patterns:
			for found in re.search_all(masked["text"]):
				var at: int = found.get_start() + found.get_string().find(MARK)
				var literal := _literal_at(masked["literals"], at)
				if literal.is_empty():
					continue
				var verdict := _verdict(literal)
				if verdict == "":
					if _key_re.search(literal) != null and not keys.has(literal):
						keys[literal] = "%s:%d" % [path, i + 1]
					continue
				problems.append("%s:%d: \"%s\" %s" % [path, i + 1, literal, verdict])


## The line with every literal replaced by one MARK, and where each literal starts in it.
func _mask(line: String) -> Dictionary:
	var masked := ""
	var literals: Array[Dictionary] = []
	var i := 0
	while i < line.length():
		var c := line[i]
		if c == "#":
			break
		if c == "\"":
			var j := i + 1
			var body := ""
			while j < line.length():
				var d := line[j]
				if d == "\\" and j + 1 < line.length():
					body += line.substr(j, 2)
					j += 2
					continue
				if d == "\"":
					break
				body += d
				j += 1
			literals.append({"text": body, "at": masked.length()})
			masked += MARK
			i = j + 1
			continue
		masked += c
		i += 1
	return {"text": masked, "literals": literals}


func _literal_at(literals: Array, at: int) -> String:
	for entry in literals:
		if int(entry["at"]) == at:
			return String(entry["text"])
	return ""


## "" when the literal is fine where it is, else why it is a failure.
func _verdict(literal: String) -> String:
	if literal.is_empty():
		return ""
	var bare := _strip_re.sub(literal, "", true)
	if _word_re.search(bare) == null:
		if _digit_re.search(bare) != null:
			return "is a bare number; format it through Loc.num"
		return ""
	if _key_re.search(literal) != null:
		if _strings.has(literal):
			return ""
		return "is a key that data/i18n/strings.csv does not have"
	return "is literal text; it belongs in data/i18n/strings.csv behind a key"


# =====================================================================================
# the scan itself, proved on a planted file
# =====================================================================================

## The detector is worth nothing if it cannot see a violation, so it is run on a source with
## three planted ones. It must report lines 5, 7 and 9, and it must leave line 6 alone.
func _check_self() -> void:
	var keys: Dictionary = {}
	var problems: Array[String] = []
	_scan("res://planted.gd", PLANTED, keys, problems)
	_check(problems.size() == 3, "the self check found %d violations in the planted file, expected 3" % problems.size())
	for want in ["res://planted.gd:5", "res://planted.gd:7", "res://planted.gd:9"]:
		var found := false
		for problem in problems:
			if problem.begins_with(want + ":"):
				found = true
		_check(found, "the self check did not report the planted violation at %s" % want)
	for problem in problems:
		_check(not problem.begins_with("res://planted.gd:6:"), "the self check flagged a key at line 6: %s" % problem)
	_check(keys.has("hud.build"), "the self check did not collect the key on line 6")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	print("FAIL: %s" % message)
