class_name SimRng
extends RefCounted
## The run's only source of randomness (ARCHITECTURE 7.2 and 7.3).
##
## mulberry32, advanced once per draw. The reference harness drives the prototype with the
## same generator, which is what lets a recorded prototype run replay here value for value.
## Nothing else in sim/ may draw a random number: tests/test_determinism.gd fails the build
## on a global RNG call.

const UINT32 := 0xFFFFFFFF
const MASK16 := 0xFFFF
const STEP := 0x6D2B79F5

var _state: int = 0
## How many draws have been taken. Diagnostic only: it never feeds the simulation.
var draws: int = 0


func _init(seed_value: int = 0) -> void:
	_state = seed_value & UINT32
	draws = 0


## The next draw in [0, 1), the one value everything else is built from.
func next_float() -> float:
	draws += 1
	_state = (_state + STEP) & UINT32
	var t: int = _imul(_state ^ (_state >> 15), 1 | _state)
	t = ((t + _imul(t ^ (t >> 7), 61 | t)) & UINT32) ^ t
	return float((t ^ (t >> 14)) & UINT32) / 4294967296.0


## A draw in [a, b).
func next_range(a: float, b: float) -> float:
	return a + next_float() * (b - a)


## The 32-bit state, for a test that wants to compare two generators.
func get_state() -> int:
	return _state


## Low 32 bits of a product, without overflowing a 64-bit int.
static func _imul(a: int, b: int) -> int:
	var a_lo: int = a & MASK16
	var a_hi: int = (a >> 16) & MASK16
	return ((a_lo * b) + (((a_hi * b) & MASK16) << 16)) & UINT32
