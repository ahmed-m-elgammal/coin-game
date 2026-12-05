extends SceneTree
## Proves slice 3b of the meta layer (docs/META.md 3): the run's wild offer swaps the last slot
## of that one hand for an owned card outside the deck, and changes nothing otherwise.
##
##   godot --headless --path . --script tests/test_wild_offer.gd
##
## Exit: 0 pass, 1 failure.

var failures := 0
var checks := 0


func _initialize() -> void:
	var reg: DataRegistry = Sim.catalog()
	var all: Array = []
	for k in reg.cards:
		all.append(StringName(k))
	all.sort()
	var deck: Array = all.slice(0, reg.balance.deck_size)
	var rest: Array = all.slice(reg.balance.deck_size)
	_check(rest.size() > 0, "the content has cards outside an eight-card deck")
	var run: RunDef = reg.runs[&"threat"]
	_check(run.wild_offer == 6, "the threat run's wild offer is its sixth")

	var plain := _hand(deck, [], 6)
	var same := _hand(deck, deck, 6)
	var wild := _hand(deck, all, 6)
	_check(_outside(plain, deck) == 0, "nothing owned outside the deck: no wild card")
	_check(plain == same, "owning only the deck leaves the hand as it was")
	_check(_outside(wild, deck) == 1, "the sixth offer holds one owned card outside the deck")
	_check(wild.size() == plain.size(), "the wild card takes a slot, the hand keeps its size")
	_check(wild == _hand(deck, all, 6), "the wild hand is the same for the same seed")
	for n in [1, 2, 3, 4, 5]:
		_check(_outside(_hand(deck, all, n), deck) == 0, "offer %d stays inside the deck" % n)
	_check(_outside(_hand(deck, all, 6, 0), deck) == 0, "wild_offer 0 turns it off")
	var st: SimState = Sim.create(7, 0, deck, null, &"normal", &"threat", null, {}, &"", 1, [], rest)
	_check(st.owned == rest and st.wild_offer == 6, "Sim.create carries the owned set and the run's wild offer")
	print("test_wild_offer: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _hand(deck: Array, owned: Array, offer: int, wild: int = -1) -> Array:
	var st: SimState = Sim.create(2026, 0, deck, null, &"normal", &"threat", null, {}, &"", 1, [], owned)
	if wild >= 0:
		st.wild_offer = wild
	st.offer_index = offer - 1
	st.wave = st.offer_waves[offer - 1]
	Cards.open(st)
	return st.offer_cards.duplicate()


func _outside(hand: Array, deck: Array) -> int:
	var n := 0
	for id in hand:
		if not deck.has(id):
			n += 1
	return n


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + what)
		print("FAIL: " + what)
