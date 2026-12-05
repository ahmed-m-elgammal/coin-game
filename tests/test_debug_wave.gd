extends SceneTree
## The debug wave jump: `?wave=N` starts a run at wave N (ARCHITECTURE 7.2).
##
## Usage:  godot --headless --script tests/test_debug_wave.gd
## Exit:   0 every claim below holds, 1 one of them failed, 2 the harness could not run.
##
## The claims:
##   jump     a run asked for wave 3 is set up as if wave 2 had just ended, and the next step
##            starts wave 3 with its spawns, so the run is the run and not a dressed-up state.
##   offer    wave 3 is the first card offer, so a jump to 3 reaches the card sheet without
##            playing to it: the offer opens when wave 3 is cleared.
##   query    the page's search string is read for one value, and nothing is invented.

const DT := 1.0 / 60.0

var problems: Array[String] = []
var game: Node = null
var checks: int = 0


func _initialize() -> void:
	quit(_run())


func _run() -> int:
	print("test_debug_wave: the wave jump")
	game = root.get_node_or_null("Game")
	if game == null:
		print("test_debug_wave: RESULT: SKIP (no Game autoload)")
		return 2
	var reg: DataRegistry = Sim.catalog()
	if reg == null or not reg.is_frozen():
		print("test_debug_wave: RESULT: SKIP (the catalog did not load)")
		return 2

	var st: SimState = _fresh()
	_expect(not game.jump_to_wave(st, 1), "wave 1 counted as a jump")
	_expect(not game.jump_to_wave(st, st.waves_total + 1), "a wave past the last one counted as a jump")
	_expect(game.jump_to_wave(st, 3), "wave 3 did not jump")
	_expect(st.wave == 2, "a jump to wave 3 did not set the run up at the end of wave 2")
	_expect(st.wave_logged == 2, "a jump to wave 3 left the wave log behind")
	Sim.step(st, DT, 0.0, 0.0)
	_expect(st.wave == 3, "the step after a jump to wave 3 did not start wave 3")
	_expect(st.spawn_left > 0, "wave 3 started with nothing to spawn")

	var offer: SimState = _fresh()
	game.jump_to_wave(offer, 3)
	# the offer pauses the run, so this loop stops the moment it opens instead of picking
	var dir: PackedFloat64Array = PackedFloat64Array([0.0, 0.0])
	for i in range(200000):
		if offer.offer_active:
			break
		SimAutopilot.steer(offer, dir)
		Sim.step(offer, DT, dir[0], dir[1])
		SimAutopilot.economy(offer)
		if offer.over:
			break
	_expect(offer.offer_active, "the offer never opened after a jump to wave 3")
	_expect(offer.offer_cards.size() > 0, "the offer opened with no cards in it")

	_expect(game._query_value("?wave=6", "wave") == "6", "the query reader missed its only value")
	_expect(game._query_value("?seed=2&wave=9&x=1", "wave") == "9", "the query reader missed a later value")
	_expect(game._query_value("?seed=2", "wave") == "", "the query reader invented a value")
	_expect(game._query_value("", "wave") == "", "the query reader read something out of nothing")

	for p in problems:
		print("test_debug_wave: FAIL: %s" % p)
	print("test_debug_wave: %d checks, %d failed" % [checks, problems.size()])
	print("test_debug_wave: RESULT: %s" % ("PASS" if problems.is_empty() else "FAIL"))
	return 0 if problems.is_empty() else 1


func _fresh() -> SimState:
	var reg: DataRegistry = Sim.catalog()
	var deck: Array = Cards.starter_deck(reg.cards)
	return Sim.create(7, 0, deck, null, &"normal", &"threat", reg, {}, &"", 1, [], [])


func _expect(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		problems.append(what)
