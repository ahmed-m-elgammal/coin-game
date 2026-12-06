class_name LabelLayer
extends Node3D
## The `Label3D` layer: pad costs, damage numbers, and the write-on-change guard (T5.5).
##
## The prototype's rule (port plan 1.3, `labels.ts`) is that a label's text and its projected
## position are only written when the value actually changed: 214 labels cost 0.6 ms a frame
## against 2.2 ms for the stock renderer. The same two guards are here, plus a hard budget on
## how many text writes a frame may spend, so a wave that damages twenty enemies at once
## cannot turn into a text reshape storm on a phone.
##
## Every label is `billboard = BILLBOARD_ENABLED`, `fixed_size = true` and
## `no_depth_test = true`, which is what makes a pad cost read at every zoom: fixed size means
## the label keeps its pixel height when the orthographic camera's `size` changes, and no
## depth test means a label over a tower is not swallowed by it.
##
## Text is never a literal: the simulation publishes a key and numbers (`SimState.add_text`),
## and this layer translates it. Numbers are formatted here, not concatenated into the string.

## How many labels exist at once. Pad labels take one each for the pads that are on screen and
## unbuilt; the rest are damage numbers. 64 is two pads' worth of labels plus a busy hit.
const MAX_LABELS := 64
## The most text writes one frame may spend. A write reshapes and redraws the label's canvas
## item, which is the cost the prototype measured, so it is capped like the debug readout.
const MAX_WRITES_PER_FRAME := 24
## How long a damage number stays up, in seconds, and how far it rises.
const FLOAT_LIFE := 0.9
const FLOAT_RISE := 1.1
## A number lands with a pop: it starts small, overshoots, and settles over this share of its
## life. Its rise is fast first and slow after, so the eye catches it where it appeared. Sideways
## drift is a fixed cycle of offsets so two numbers born together never sit on one another.
const FLOAT_POP := 0.16
const FLOAT_POP_FROM := 0.55
const FLOAT_POP_PEAK := 1.3
const FLOAT_DRIFT := 0.35
const FLOAT_DRIFT_CYCLE := [0.0, 0.5, -0.5, 0.25, -0.25]
## Font size in pixels at `fixed_size`, and the world height of one pixel.
const FONT_SIZE := 42
const PIXEL_SIZE := 0.0014
## How heavy the shadow behind a glyph is. A damage number wants a thick edge; a price is a
## small glyph and wants a shadow instead, so the two are set apart here.
const OUTLINE_SIZE := 10
const PAD_OUTLINE := 10
## A price is set at the size a damage number is and emboldened, because the prototype's cost
## is the heaviest thing on a plot: 16 px at weight 800 over an 11 px name.
const PAD_FONT_SIZE := 42
## How much the price's glyph is emboldened. The prototype sets the cost at weight 800 and the
## project's own font is not in the repository yet (docs/ASSETS.md 3.2), so the weight comes
## from a `FontVariation` on the engine's fallback font until it is.
const PAD_EMBOLDEN := 0.9
## The prototype's own pair for a price: gold, and green the moment the player can pay it.
## Both are driven above 1 so the tonemap lands them where the prototype's are: a 3D label takes
## the scene's tone curve, and at the shipped ACES exposure the gold came out olive on gold.
## Over-driving the colour is the label's own fix; the curve stays as the look asks.
const PAD_COLOUR := Color(1.7, 1.5, 0.9, 1.0)
const PAD_COLOUR_AFFORDABLE := Color(0.95, 1.75, 0.9, 1.0)

## One entry per pooled label.
var _entries: Array = []
## Entries whose text is dirty and waiting for budget, oldest first.
var _queue: Array = []
## Writes spent this frame and over the run, for the debug draw and the test.
var writes_this_frame := 0
var writes_total := 0
## Labels currently visible.
var visible_count := 0
## Damage numbers shown over the run, which picks each one's drift slot.
var _floats_shown := 0
## The emboldened font a plot's price is drawn with, built once.
static var _pad_font: FontVariation = null


func _ready() -> void:
	_ensure()


## Builds the pool. Called from `_ready`, and again from anything that needs a label before
## the node has entered the tree, so a test or a tool cannot find an empty layer.
func _ensure() -> void:
	if not _entries.is_empty():
		return
	for i in range(MAX_LABELS):
		var label := Label3D.new()
		label.name = "Label%d" % i
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.fixed_size = true
		label.no_depth_test = true
		label.font_size = FONT_SIZE
		label.pixel_size = PIXEL_SIZE
		label.outline_size = OUTLINE_SIZE
		label.outline_modulate = Color(0.0, 0.0, 0.0, 0.85)
		label.modulate = Color(1.0, 1.0, 1.0, 1.0)
		label.visible = false
		add_child(label)
		_entries.append({
			"node": label,
			"want": "",
			"queued": false,
			"kind": &"",
			"key": -1,
			"life": 0.0,
			"age": 0.0,
			"base_y": 0.0,
			"drift": 0.0,
			"pos": Vector3.ZERO,
			"font": FONT_SIZE,
			"outline": OUTLINE_SIZE,
		})


## A pad's price, kept on the pad until it is built. The text is the cost left to pay, which
## is what the prototype shows on a plot.
func set_pad_label(pad_id: int, pos: Vector3, text: String, colour: Color = PAD_COLOUR) -> void:
	_ensure()
	var entry := _find(&"pad", pad_id)
	if entry.is_empty():
		entry = _take(&"pad", pad_id)
		if entry.is_empty():
			return
	var node: Label3D = entry["node"]
	node.visible = true
	if entry["font"] != PAD_FONT_SIZE:
		node.font_size = PAD_FONT_SIZE
		node.outline_size = PAD_OUTLINE
		node.font = pad_font()
		entry["font"] = PAD_FONT_SIZE
		entry["outline"] = PAD_OUTLINE
	if node.modulate != colour:
		node.modulate = colour
	if entry["pos"].distance_squared_to(pos) > 1e-4:
		node.position = pos
		entry["pos"] = pos
	_request(entry, text)


## The weight a price is drawn at: the fallback font, emboldened. One instance for the whole
## layer, so a ring of plots shares it.
static func pad_font() -> FontVariation:
	if _pad_font == null:
		_pad_font = FontVariation.new()
		_pad_font.base_font = ThemeDB.fallback_font
		_pad_font.variation_embolden = PAD_EMBOLDEN
	return _pad_font


## A damage number: it rises, fades and is released.
func show_float(pos: Vector3, text: String, colour: Color) -> void:
	_ensure()
	var entry := _take(&"float", -1)
	if entry.is_empty():
		return
	var node: Label3D = entry["node"]
	node.position = pos
	node.modulate = colour
	node.visible = true
	if entry["font"] != FONT_SIZE:
		node.font_size = FONT_SIZE
		node.outline_size = OUTLINE_SIZE
		node.font = null
		entry["font"] = FONT_SIZE
		entry["outline"] = OUTLINE_SIZE
	entry["pos"] = pos
	entry["base_y"] = pos.y
	entry["drift"] = float(FLOAT_DRIFT_CYCLE[_floats_shown % FLOAT_DRIFT_CYCLE.size()]) * FLOAT_DRIFT
	_floats_shown += 1
	node.pixel_size = PIXEL_SIZE * FLOAT_POP_FROM
	entry["life"] = FLOAT_LIFE
	entry["age"] = 0.0
	# a float is a new value every time, so it writes on the spot and counts against the
	# budget like any other write
	_request(entry, text)


## Drops every pad label whose plot is built or gone, so a finished plot stops paying rent.
func retain_pads(live_ids: Array) -> void:
	for entry in _entries:
		if entry["kind"] == &"pad" and not live_ids.has(entry["key"]):
			_release(entry)


func _process(delta: float) -> void:
	_ensure()
	writes_this_frame = 0
	visible_count = 0
	for entry in _entries:
		if entry["kind"] == &"float" and entry["life"] > 0.0:
			entry["age"] += delta
			entry["life"] -= delta
			var node: Label3D = entry["node"]
			var t: float = clampf(entry["age"] / FLOAT_LIFE, 0.0, 1.0)
			var rise: float = 1.0 - (1.0 - t) * (1.0 - t)
			node.position.y = entry["base_y"] + FLOAT_RISE * rise
			node.position.x = entry["pos"].x + float(entry["drift"]) * rise
			var pop: float = clampf(t / FLOAT_POP, 0.0, 1.0)
			# up to the peak over the first 60% of the pop, then down to full size
			var size_k: float = lerpf(FLOAT_POP_FROM, FLOAT_POP_PEAK, pop / 0.6) if pop < 0.6 else lerpf(FLOAT_POP_PEAK, 1.0, (pop - 0.6) / 0.4)
			node.pixel_size = PIXEL_SIZE * size_k
			node.modulate.a = 1.0 - t * t
			if entry["life"] <= 0.0:
				_release(entry)
		if (entry["node"] as Label3D).visible:
			visible_count += 1
	_flush()


## Spends the frame's write budget on queued text changes. Anything over the budget stays
## queued for the next frame, which is what bounds the update count instead of the frame rate.
func _flush() -> void:
	while writes_this_frame < MAX_WRITES_PER_FRAME and not _queue.is_empty():
		var entry: Dictionary = _queue.pop_front()
		entry["queued"] = false
		var node: Label3D = entry["node"]
		var want: String = entry["want"]
		if node.text != want:
			node.text = want
			writes_this_frame += 1
			writes_total += 1


func _request(entry: Dictionary, text: String) -> void:
	if entry["want"] == text and (entry["node"] as Label3D).text == text:
		return
	entry["want"] = text
	if not entry["queued"]:
		entry["queued"] = true
		_queue.append(entry)


func _find(kind: StringName, key: int) -> Dictionary:
	for entry in _entries:
		if entry["kind"] == kind and entry["key"] == key:
			return entry
	return {}


## An entry for a new (kind, key): a free one, else the oldest float, else nothing.
func _take(kind: StringName, key: int) -> Dictionary:
	for entry in _entries:
		if entry["kind"] == &"":
			entry["kind"] = kind
			entry["key"] = key
			return entry
	if kind == &"float":
		var oldest: Dictionary = {}
		for entry in _entries:
			if entry["kind"] == &"float" and (oldest.is_empty() or entry["age"] > oldest["age"]):
				oldest = entry
		if not oldest.is_empty():
			_release(oldest)
			oldest["kind"] = kind
			oldest["key"] = key
			return oldest
	return {}


func _release(entry: Dictionary) -> void:
	var node: Label3D = entry["node"]
	node.visible = false
	node.text = ""
	node.modulate = Color(1.0, 1.0, 1.0, 1.0)
	node.pixel_size = PIXEL_SIZE
	entry["kind"] = &""
	entry["key"] = -1
	entry["want"] = ""
	entry["queued"] = false
	entry["life"] = 0.0


## Damage numbers arrive as a key and a number from the simulation, never as text.
static func damage_text(amount: float) -> String:
	return TranslationServer.translate("float.damage").format({"n": num(amount)})


## The one number format this layer uses: whole numbers without a decimal tail, everything
## else to one place. A label is read at a glance, so "3" beats "3.0".
static func num(value: float) -> String:
	if absf(value - roundf(value)) < 0.05:
		return "%d" % int(roundf(value))
	return "%.1f" % value
