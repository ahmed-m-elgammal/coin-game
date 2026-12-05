extends SceneTree
## Proves slice 4 of the meta layer (docs/META.md 3): the loadout power index reproduces the
## bible's 3.14 table within 0.01, is exactly 1 at level 1 so no existing run moves, counts the
## hero at its own level, and reaches the enemy health once, as `PI ^ pi_exponent`.
##
##   godot --headless --path . --script tests/test_power_index.gd
##
## Exit: 0 pass, 1 failure.

# bible 3.14, cards only (the hero at level 1), starter deck, one stack per card
const TABLE := [1.000, 1.030, 1.060, 1.091, 1.121, 1.153, 1.184]

var failures := 0
var checks := 0


func _initialize() -> void:
	var reg: DataRegistry = Sim.catalog()
	var bal: Balance = reg.balance
	var deck: Array = Array(Cards.starter_deck(reg.cards))
	for l in range(1, 8):
		var levels: Dictionary = {}
		for id in deck:
			levels[id] = l
		var pi := PowerIndex.compute(deck, levels, 1, reg.cards, bal)
		_check(absf(pi - TABLE[l - 1]) <= 0.01, "deck level %d: PI %.4f against the bible's %.3f" % [l, pi, TABLE[l - 1]])
	_check(PowerIndex.compute(deck, {}, 1, reg.cards, bal) == 1.0, "every card at level 1 is exactly PI 1.0")
	_check(PowerIndex.compute([], {}, 1, reg.cards, bal) == 1.0, "no deck is PI 1.0, not a divide by zero")
	var l7: Dictionary = {}
	for id in deck:
		l7[id] = 7
	_check(PowerIndex.compute(deck, l7, 7, reg.cards, bal) > PowerIndex.compute(deck, l7, 1, reg.cards, bal), "a level 7 hero adds to the index")
	_check(PowerIndex.compute(deck, {}, 7, reg.cards, bal) > 1.0, "a levelled hero with a level 1 deck still counts")
	# a card that adds no damage adds nothing
	var econ: Dictionary = {&"discount": 7, &"magnet": 7}
	_check(PowerIndex.compute([&"discount", &"magnet"], econ, 1, reg.cards, bal) == 1.0, "economy cards do not move the index")
	# into the run: health follows PI ^ exponent, once
	var plain := Sim.create(7, 0, deck)
	_check(plain.pi == 1.0 and plain.m_t == reg.threats[0].m_t, "a level 1 run keeps the tier's own health multiplier")
	var strong := Sim.create(7, 0, deck, null, &"normal", &"threat", reg, l7, &"", 7)
	var want: float = reg.threats[0].m_t * pow(strong.pi, bal.pi_exponent)
	_check(strong.pi > 1.0 and is_equal_approx(strong.m_t, want), "a levelled run's enemies carry PI ^ %.1f" % bal.pi_exponent)
	_check(BalanceMath.hp_for_wave(bal, 10, &"normal", strong.m_t) > BalanceMath.hp_for_wave(bal, 10, &"normal", plain.m_t), "wave 10 is tougher for the levelled run")
	# the bible's net: PI^0.7 keeps about 5% of a level 7 deck's gain, so a level 7 deck is not a free win
	var net: float = strong.pi / pow(strong.pi, bal.pi_exponent)
	_check(net > 1.0 and net < strong.pi, "the player keeps part of the gain, not all of it and not none (%.3f)" % net)
	# set_hero keeps the same rule
	var swapped := Sim.create(7, 0, deck)
	Sim.set_hero(swapped, &"rogue", 7)
	_check(swapped.pi > 1.0 and is_equal_approx(swapped.m_t, reg.threats[0].m_t * pow(swapped.pi, bal.pi_exponent)), "set_hero moves the index and the health together")
	Sim.set_hero(swapped, &"rogue", 1)
	_check(is_equal_approx(swapped.m_t, reg.threats[0].m_t), "putting the hero back to level 1 puts the health back")
	print("test_power_index: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + what)
		print("FAIL: " + what)
