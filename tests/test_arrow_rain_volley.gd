extends SceneTree
## The archer tower's volley: a deck with no Arrow Rain fires the baseline volley, and a deck
## holding the card fires the card's own numbers instead.
##
## Usage:  godot --headless --script tests/test_arrow_rain_volley.gd
## Exit:   0 every claim below holds, 1 one of them failed, 2 the harness could not run.
##
## The claims:
##   baseline  a deck with no Arrow Rain fires one arrow a shot and one extra on every fourth
##             shot, so four shots put five arrows in the air. That is
##             `Balance.arrow_rain_baseline_shots`, the floor the tower was tuned at.
##   card      a deck holding Arrow Rain fires the card's own count on the volley shot instead,
##             three every fourth at level 1 and five every third at level 7.
##   interval  the volley is a volley: the shots before it fire one arrow each.

const DT := 1.0 / 60.0
## A probe card's own id. It never touches data/cards, so no registry has it.
const PROBE := &"arrowRainVolleyProbe"

var checks: int = 0
var problems: Array[String] = []
var bal: Balance = null


func _initialize() -> void:
	quit(_run())


func _run() -> int:
	print("test_arrow_rain_volley: the archer tower's volley")
	var reg: DataRegistry = Sim.catalog()
	if reg == null or not reg.is_frozen() or reg.balance == null:
		print("test_arrow_rain_volley: ERROR the real data set is not playable")
		print("test_arrow_rain_volley: RESULT: FAIL")
		return 2
	bal = reg.balance
	var none: CardMods = CardMods.from_counts({}, {}, {}, bal)
	# the baseline: four shots are three arrows and then the shot plus one extra
	_expect_near(_arrows_over(none, 1), 1.0, "a deck with no card fired more than one arrow on a plain shot")
	_expect_near(_arrows_over(none, 3), 3.0, "a deck with no card fired a volley before the fourth shot")
	_expect_near(_arrows_over(none, 4), 5.0, "a deck with no card did not fire the baseline volley on the fourth shot")
	_expect_near(_arrows_over(none, 8), 10.0, "a deck with no card did not fire the baseline volley twice in eight shots")
	# the card states its own numbers: three arrows every fourth shot at level 1
	var l1: CardMods = _mods(bal, 3.0, 4.0)
	_expect_near(_arrows_over(l1, 4), 6.0, "Arrow Rain at level 1 did not fire three arrows on the fourth shot")
	_expect_near(_arrows_over(l1, 3), 3.0, "Arrow Rain at level 1 fired a volley before the fourth shot")
	# and at level 7, five arrows every third shot
	var l7: CardMods = _mods(bal, 5.0, 3.0)
	_expect_near(_arrows_over(l7, 3), 7.0, "Arrow Rain at level 7 did not fire five arrows on the third shot")
	# the baseline is a number in Balance, not a literal in the tower
	_expect(bal.arrow_rain_baseline_shots >= 2, "the baseline volley is %d arrows, which is not a volley" % bal.arrow_rain_baseline_shots)
	if problems.is_empty():
		print("test_arrow_rain_volley: %d checks, 0 problems" % checks)
		print("test_arrow_rain_volley: RESULT: PASS")
		return 0
	for p in problems:
		print("  FAIL ", p)
	print("test_arrow_rain_volley: %d checks, %d problems" % [checks, problems.size()])
	print("test_arrow_rain_volley: RESULT: FAIL")
	return 1


func _expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		problems.append(message)


func _expect_near(got: float, want: float, message: String) -> void:
	checks += 1
	if absf(got - want) > 1e-6:
		problems.append("%s: got %s want %s" % [message, got, want])


## A card with the two volley fields at the amounts a level states.
func _mods(b: Balance, shots: float, every: float) -> CardMods:
	var a := CardEffect.new()
	a.field = &"arrow_rain_shots"
	a.mode = EffectFields.mode_of(&"arrow_rain_shots")
	a.l1 = shots
	a.l7 = shots
	var e := CardEffect.new()
	e.field = &"arrow_rain_every"
	e.mode = EffectFields.mode_of(&"arrow_rain_every")
	e.l1 = every
	e.l7 = every
	var card := CardDef.new()
	card.id = PROBE
	card.effects = [a, e]
	return CardMods.from_counts({PROBE: 1}, {}, {PROBE: card}, b)


## A run with the given mods on it, and one archer tower in reach of one enemy.
func _state(mods: CardMods) -> SimState:
	var st: SimState = Sim.create(2026, 0, [], bal)
	st.mods = mods
	var tower := SimState.BuildingState.new()
	tower.type = &"archer"
	tower.x = st.bal.base_x + 2.0
	tower.y = st.bal.base_y
	tower.level = 1
	tower.stats_dirty = true
	st.buildings.append(tower)
	var enemy := SimState.EnemyState.new()
	enemy.id = 1
	enemy.kind = &"warrior"
	enemy.x = st.bal.base_x + 2.0
	enemy.y = st.bal.base_y + 1.0
	enemy.hp = 100000.0
	enemy.max_hp = 100000.0
	enemy.r = 0.3
	enemy.speed = 0.0
	enemy.vuln = 1.0
	st.enemies.append(enemy)
	return st


## Arrows in the air after `shots` shots from that tower.
func _arrows_over(mods: CardMods, shots: int) -> float:
	var st: SimState = _state(mods)
	var tower: SimState.BuildingState = st.buildings[0]
	for i in range(shots):
		tower.cd = 0.0
		Towers.update_buildings(st, DT)
	return float(st.shots.size())
