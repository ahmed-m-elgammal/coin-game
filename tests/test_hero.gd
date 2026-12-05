extends SceneTree
## coinkeep T9.1: the hero framework.
##
## Usage:  godot --headless --script tests/test_hero.gd
## Exit:   0 every claim below holds, 1 one of them failed, 2 the harness could not run.
##
## The claims, in the order the task states them:
##
##   data      two heroes load from data/heroes, each with two weapon shapes and a scene, and
##             the start hero is the one with the lowest unlock tier.
##   shape     the two heroes do not play the same: their reaches, damages and cooldowns differ,
##             the run's player carries the hero's numbers, and one hero's sword cleaves while
##             the other's does not.
##   weapon    both shapes actually fire: a melee target takes the sword hit on the hero's own
##             sword cooldown, a target at range takes an arrow for the hero's bow damage.
##   passive   the level 4 passive does nothing at level 3 and changes the fight at level 4:
##             the Rogue's opening strike multiplies a full health target, the Warden's cleave
##             reaches a second enemy.
##   active    the level 7 active fires only at level 7 and only when the hero's data flag is
##             on, spends bal.active_cooldown, does nothing while cooling, and works again when
##             the cooldown is up.
##   button    the active button is one button, in the lower right, inside the screen and clear
##             of the touch stick's rest ring and of the build button, at 375x812.

const DT := 1.0 / 60.0

var problems: Array[String] = []
var checks: int = 0
var reg: DataRegistry = null
var bal: Balance = null


func _initialize() -> void:
	quit(_run())


func _run() -> int:
	print("test_hero: coinkeep T9.1 hero framework")
	reg = Sim.catalog()
	if reg == null or not reg.is_frozen() or reg.balance == null:
		print("test_hero: ERROR the real data set is not playable")
		print("test_hero: RESULT: FAIL")
		return 2
	bal = reg.balance
	_check_data()
	_check_shape()
	_check_weapon()
	_check_passive()
	_check_active()
	_check_tinker()
	_check_button()
	if problems.is_empty():
		print("test_hero: %d checks, %d heroes, 0 problems" % [checks, reg.heroes.size()])
		print("test_hero: RESULT: PASS")
		return 0
	print("test_hero: %d checks, %d problems" % [checks, problems.size()])
	for p in problems:
		print("test_hero: FAIL " + p)
	print("test_hero: RESULT: FAIL")
	return 1


# --- harness ------------------------------------------------------------------------------

func _expect(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		problems.append(what)


func _near(a: float, b: float, what: String, tol: float = 0.0001) -> void:
	_expect(absf(a - b) <= tol, "%s (got %f, want %f)" % [what, a, b])


# --- a run to poke at ---------------------------------------------------------------------

func _sim(hero_id: StringName, level: int) -> SimState:
	return Sim.create(7, 0, [], bal, &"normal", &"threat", reg, {}, hero_id, level)


## One enemy, standing still, at a distance from the player.
func _enemy(st: SimState, dist: float, angle: float = 0.0) -> SimState.EnemyState:
	var e := SimState.EnemyState.new()
	e.id = SimState.take_id(st)
	e.kind = &"grunt"
	e.x = st.player.x + cos(angle) * dist
	e.y = st.player.y + sin(angle) * dist
	e.hp = 100.0
	e.max_hp = 100.0
	e.speed = 0.0
	e.r = 0.3
	e.value = 1.0
	e.dmg = 0.0
	e.atk_rate = 1.0
	st.enemies.append(e)
	return e


func _clear(st: SimState) -> void:
	st.enemies.clear()
	st.shots.clear()


# --- data ---------------------------------------------------------------------------------

func _check_data() -> void:
	var rogue: HeroDef = reg.heroes.get(&"rogue") as HeroDef
	var warden: HeroDef = reg.heroes.get(&"warden") as HeroDef
	_expect(reg.heroes.size() >= 2, "the roster has fewer than two heroes")
	_expect(rogue != null and warden != null, "rogue or warden is missing from data/heroes")
	if rogue == null or warden == null:
		return
	for h in [rogue, warden]:
		_expect(h.sword != null, "%s has no sword" % h.id)
		_expect(h.alt != null, "%s has no alt weapon" % h.id)
		_expect(h.name_key != "" and h.desc_key != "", "%s has no name or description key" % h.id)
		_expect(h.scene_path.begins_with("res://") and ResourceLoader.exists(h.scene_path), "%s scene does not exist" % h.id)
		_expect(h.speed >= 4.0 and h.speed <= 4.6, "%s speed is outside the roster's 4.0 to 4.6" % h.id)
		if h.sword != null:
			_expect(h.sword.damage > 0.0 and h.sword.range > 0.0 and h.sword.cooldown > 0.0, "%s sword has a zero" % h.id)
		if h.alt != null:
			_expect(h.alt.damage > 0.0 and h.alt.range > 0.0 and h.alt.cooldown > 0.0, "%s alt has a zero" % h.id)
	_expect(rogue.unlock_tier == -1, "the rogue is not the start hero")
	_expect(warden.unlock_tier > rogue.unlock_tier, "the warden is not behind the rogue")
	# the run with no hero asked for takes the start hero
	var st := _sim(&"", 1)
	_expect(st.hero != null and st.hero.id == &"rogue", "a run with no hero id did not start on the rogue")


# --- shape --------------------------------------------------------------------------------

func _check_shape() -> void:
	var rogue: HeroDef = reg.heroes[&"rogue"] as HeroDef
	var warden: HeroDef = reg.heroes[&"warden"] as HeroDef
	# the rogue is the duelist: a strong fast sword, a light bow, no cleave
	_expect(rogue.sword.damage > rogue.alt.damage, "the rogue's sword is not stronger than its bow")
	_expect(rogue.sword.cooldown < rogue.alt.cooldown, "the rogue's sword is not faster than its bow")
	_expect(rogue.sword.cleave_radius <= 0.0, "the rogue's sword cleaves")
	# the warden is the crowd hero: a heavier slower sword that cleaves, a shorter weaker bow
	_expect(warden.sword.damage > rogue.sword.damage, "the warden's sword does not hit harder")
	_expect(warden.sword.cooldown > rogue.sword.cooldown, "the warden's sword is not slower")
	_expect(warden.sword.cleave_radius > 0.0, "the warden's sword has no cleave")
	_expect(warden.alt.range < rogue.alt.range, "the warden's bow is not shorter than the rogue's")
	_expect(warden.alt.damage < rogue.alt.damage, "the warden's bow is not weaker than the rogue's")
	# the player carries the hero's numbers, not the balance's single pair
	var st := _sim(&"warden", 1)
	var p: SimState.PlayerState = st.player
	_expect(p.hero_id == &"warden", "the run's player does not know its hero")
	_near(p.sword_range, warden.sword.range, "the player's sword range is not the warden's")
	_near(p.bow_range, warden.alt.range, "the player's bow range is not the warden's")
	_near(p.sword_cd, warden.sword.cooldown, "the player's sword cooldown is not the warden's")
	_near(p.bow_cd, warden.alt.cooldown, "the player's bow cooldown is not the warden's")
	_near(p.cleave_radius, warden.sword.cleave_radius, "the player's cleave is not the warden's")
	_near(p.speed, warden.speed, "the player's speed is not the warden's")
	_near(p.magnet_radius, warden.magnet_radius, "the player's magnet is not the warden's")
	var st2 := _sim(&"rogue", 1)
	_near(st2.player.sword_range, rogue.sword.range, "the rogue run's sword range is not the rogue's")


# --- both shapes fire ---------------------------------------------------------------------

func _check_weapon() -> void:
	var rogue: HeroDef = reg.heroes[&"rogue"] as HeroDef
	# melee: an enemy inside the sword's reach takes the sword hit and starts the sword cooldown
	var st := _sim(&"rogue", 1)
	_clear(st)
	var close := _enemy(st, rogue.sword.range - 0.4)
	PlayerSim.update_player(st, DT, 0.0, 0.0)
	_expect(st.player.weapon == &"sword", "a target in sword reach did not draw the sword")
	_expect(close.hp < close.max_hp, "a sword hit did not damage the target")
	_near(st.player.cd, rogue.sword.cooldown, "the sword cooldown is not the hero's", 0.02)
	# ranged: an enemy outside the sword's reach but inside the bow's fires an arrow
	var st3 := _sim(&"rogue", 1)
	_clear(st3)
	var far := _enemy(st3, rogue.sword.range + 1.0)
	PlayerSim.update_player(st3, DT, 0.0, 0.0)
	_expect(st3.player.weapon == &"bow", "a target past sword reach did not draw the bow")
	_expect(st3.shots.size() == 1, "the bow did not spawn exactly one arrow")
	if st3.shots.size() == 1:
		_near(st3.shots[0].dmg, rogue.alt.damage * st3.tower_mult, "the arrow is not the hero's bow damage")
		_near(st3.player.cd, rogue.alt.cooldown, "the bow cooldown is not the hero's", 0.02)
	_expect(far.hp == far.max_hp, "the arrow hit before it flew")


# --- the level 4 passive ------------------------------------------------------------------

func _check_passive() -> void:
	var rogue: HeroDef = reg.heroes[&"rogue"] as HeroDef
	# the plain hit at a level, from the numbers the run itself carries
	var low := _sim(&"rogue", 3)
	_clear(low)
	var a := _enemy(low, rogue.sword.range - 0.4)
	PlayerSim.update_player(low, DT, 0.0, 0.0)
	_expect(a.hp < a.max_hp, "the plain sword hit did nothing")
	var plain: float = low.player.sword_dmg * low.tower_mult * PlayerSim.weapon_mult(low)
	_near(a.max_hp - a.hp, plain, "a level 3 hit is not the plain sword hit")
	# at level 4 the opening strike multiplies a full health target
	var high := _sim(&"rogue", 4)
	_clear(high)
	var b := _enemy(high, rogue.sword.range - 0.4)
	PlayerSim.update_player(high, DT, 0.0, 0.0)
	var base4: float = high.player.sword_dmg * high.tower_mult * PlayerSim.weapon_mult(high)
	_near(b.max_hp - b.hp, base4 * (1.0 + rogue.passive.value), "the opening strike did not multiply a full health hit")
	# and it does not multiply a hit on a wounded target
	var hurt := _sim(&"rogue", 4)
	_clear(hurt)
	var c := _enemy(hurt, rogue.sword.range - 0.4)
	c.hp = c.max_hp * 0.5
	PlayerSim.update_player(hurt, DT, 0.0, 0.0)
	_near(c.max_hp * 0.5 - c.hp, base4, "the opening strike multiplied a wounded target")
	# the warden's cleave: a second enemy inside the sword's reach plus the cleave takes a share
	var warden: HeroDef = reg.heroes[&"warden"] as HeroDef
	var w3 := _sim(&"warden", 3)
	_clear(w3)
	var main3 := _enemy(w3, warden.sword.range - 0.4)
	var side3 := _enemy(w3, 0.0)
	side3.x = w3.player.x
	side3.y = w3.player.y + 2.5
	PlayerSim.update_player(w3, DT, 0.0, 0.0)
	_expect(main3.hp < main3.max_hp, "the warden's sword did not hit its target")
	_expect(side3.hp < side3.max_hp, "the warden's cleave did not reach the second enemy")
	_expect(main3.max_hp - main3.hp > side3.max_hp - side3.hp, "the cleave dealt more than the sword hit")
	# at level 4 the cleave reaches further: an enemy outside the level 3 reach takes the share
	var w4 := _sim(&"warden", 4)
	_clear(w4)
	_enemy(w4, warden.sword.range - 0.4)
	var far_side := _enemy(w4, 0.0)
	far_side.x = w4.player.x
	far_side.y = w4.player.y + 3.1
	PlayerSim.update_player(w4, DT, 0.0, 0.0)
	_expect(far_side.hp < far_side.max_hp, "the warden's level 4 cleave does not reach further")
	# and the rogue's sword does not cleave at all
	var r4 := _sim(&"rogue", 4)
	_clear(r4)
	_enemy(r4, rogue.sword.range - 0.4)
	var rside := _enemy(r4, 0.0)
	rside.x = r4.player.x
	rside.y = r4.player.y + 2.0
	PlayerSim.update_player(r4, DT, 0.0, 0.0)
	_expect(rside.hp == rside.max_hp, "the rogue's sword cleaved")


# --- the level 7 active -------------------------------------------------------------------

func _check_active() -> void:
	var rogue: HeroDef = reg.heroes[&"rogue"] as HeroDef
	_expect(bal.active_cooldown > 0.0, "the active cooldown is zero")
	# not at level 6
	var six := _sim(&"rogue", 6)
	_expect(not PlayerSim.active_ready(six), "the active is ready at level 6")
	_expect(not PlayerSim.activate(six), "the active fired at level 6")
	# at level 7 it fires, spends the cooldown, and will not fire again until it is up
	var st := _sim(&"rogue", 7)
	_clear(st)
	var target := _enemy(st, 3.0)
	var start_x: float = st.player.x
	_expect(PlayerSim.active_ready(st), "the active is not ready at level 7")
	_expect(PlayerSim.activate(st), "the active did not fire at level 7")
	_near(st.player.active_cd, bal.active_cooldown, "the active did not spend bal.active_cooldown")
	_expect(not PlayerSim.active_ready(st), "the active is still ready while cooling")
	_expect(not PlayerSim.activate(st), "the active fired while cooling")
	# the rogue's dash moved the hero toward the enemy, up to the perk's tiles
	var moved: float = absf(st.player.x - start_x)
	_near(moved, minf(rogue.active.value, 3.0), "the dash did not step the perk's tiles", 0.01)
	_expect(st.player.boost > 1.0, "the dash did not load the next slash")
	# and the next slash spends the boost
	st.player.cd = 0.0
	PlayerSim.update_player(st, DT, 0.0, 0.0)
	_expect(st.player.boost == 0.0, "the next slash did not spend the dash boost")
	_expect(target.hp < target.max_hp, "the boosted slash did not land")
	# the cooldown runs down on the step and the active comes back
	var steps: int = int(ceil(bal.active_cooldown / DT)) + 1
	for i in range(steps):
		st.player.cd = 0.0
		PlayerSim.update_player(st, DT, 0.0, 0.0)
	_expect(st.player.active_cd == 0.0, "the active cooldown did not run out on the step")
	_expect(PlayerSim.active_ready(st), "the active did not come back after its cooldown")
	# the data flag is what decides whether the run has the control at all
	var off := _sim(&"rogue", 7)
	var copy: HeroDef = rogue.duplicate()
	copy.active_button = false
	off.hero = copy
	_expect(not PlayerSim.active_ready(off), "the active is ready with the hero's data flag off")
	_expect(not PlayerSim.activate(off), "the active fired with the hero's data flag off")
	# the warden's active is a different perk and it slows what it reaches
	var w := _sim(&"warden", 7)
	_clear(w)
	var near_e := _enemy(w, 2.0)
	var far_e := _enemy(w, 8.0)
	_expect(PlayerSim.activate(w), "the warden's active did not fire")
	_expect(near_e.slow_t > 0.0, "the warden's shout did not slow the enemy beside it")
	_expect(far_e.slow_t == 0.0, "the warden's shout slowed an enemy out of its radius")
	_near(near_e.slow, 1.0 - (reg.heroes[&"warden"] as HeroDef).active.value, "the shout's slow is not the perk's value")


# --- the button ---------------------------------------------------------------------------

func _check_button() -> void:
	var size := Vector2(375.0, 812.0)
	var active: Rect2 = Hud.active_rect(size)
	var stick: Rect2 = TouchStick.rest_zone(size)
	var build := Rect2(size.x - 132.0, size.y - 112.0, 108.0, 88.0)
	_expect(active.position.x > 0.0 and active.position.y > 0.0, "the active button starts off screen")
	_expect(active.end.x <= size.x and active.end.y <= size.y, "the active button runs off the screen")
	_expect(active.position.x >= size.x * 0.5, "the active button is not in the right half of the screen")
	_expect(not active.intersects(stick), "the active button overlaps the touch stick's rest ring")
	_expect(not active.intersects(build), "the active button overlaps the build button")
	print("test_hero: active button %s, stick rest ring %s, build button %s" % [active, stick, build])


# --- the Tinker (T9.2) ---------------------------------------------------------------------

func _check_tinker() -> void:
	var tinker: HeroDef = reg.heroes.get(&"tinker") as HeroDef
	_expect(tinker != null, "the tinker is missing from data/heroes")
	if tinker == null:
		return
	# the bible's numbers, tier 1
	_expect(tinker.unlock_tier == 1, "the tinker is not behind a threat 1 clear")
	_near(tinker.sword.damage, 1.4, "the tinker's sword damage is not the bible's")
	_near(tinker.sword.range, 1.4, "the tinker's sword range is not the bible's")
	_near(tinker.sword.cooldown, 0.40, "the tinker's sword cooldown is not the bible's")
	_near(tinker.alt.damage, 0.8, "the tinker's bow damage is not the bible's")
	_near(tinker.alt.range, 4.5, "the tinker's bow range is not the bible's")
	_near(tinker.alt.cooldown, 0.60, "the tinker's bow cooldown is not the bible's")
	_near(tinker.speed, 4.5, "the tinker's speed is not the bible's")
	_near(tinker.magnet_radius, 2.0, "the tinker's magnet is not the bible's")
	_expect(tinker.signature != null and tinker.signature.kind == HeroPerk.Kind.REPAIR_PULSE, "the tinker has no repair pulse signature")
	# the signature at level 1: a plot stands 0.24 s and pays 1.4x, and the ring is 10% cheaper
	var t1 := _sim(&"tinker", 1)
	_near(HeroPerks.pad_delay(t1), 0.24, "the tinker's plot standing time is not 0.24", 0.001)
	_near(HeroPerks.pad_rate_mult(t1), 1.4, "the tinker's payment rate is not 1.4x")
	_near(HeroPerks.pad_cost_mult(t1), 0.9, "the tinker's plots are not 10% cheaper")
	_near(Pads.cost_of(t1, 100.0), 90.0, "the tinker's plot price is not 90 for a 100 plot", 0.001)
	# the level 4 passive: 0.18 s and a 30% repair
	var t4 := _sim(&"tinker", 4)
	_near(HeroPerks.pad_delay(t4), 0.18, "the tinker's level 4 standing time is not 0.18", 0.001)
	_near(HeroPerks.repair_share(t4), 0.3, "the tinker's level 4 repair share is not 30%")
	# the pulse: a damaged castle gets 20% of its maximum back every 6 s, and 30% at level 4
	for case in [[t1, 0.2], [t4, 0.3]]:
		var st: SimState = case[0]
		st.base_max = 100.0
		st.base_hp = 50.0
		var dt: float = 1.0 / 60.0
		var steps: int = int(ceil(6.0 / dt)) + 2
		for i in range(steps):
			Towers.update_buildings(st, dt)
		_near(st.base_hp, 50.0 + 100.0 * float(case[1]), "the repair pulse did not heal its share", 0.001)
	# and a full castle is left alone
	t1.base_max = 100.0
	t1.base_hp = 100.0
	for i in range(400):
		Towers.update_buildings(t1, 1.0 / 60.0)
	_near(t1.base_hp, 100.0, "the repair pulse overfilled the castle")
	# the rogue has none of it
	var r := _sim(&"rogue", 7)
	_near(HeroPerks.pad_delay(r), bal.player_pad_delay, "the rogue's plot standing time is not the balance's")
	_near(HeroPerks.pad_cost_mult(r), 1.0, "the rogue's plots are discounted")
	r.base_max = 100.0
	r.base_hp = 50.0
	for i in range(400):
		Towers.update_buildings(r, 1.0 / 60.0)
	_near(r.base_hp, 50.0, "the rogue's castle was repaired")
	# the level 7 rule is data with no button: the trap pad, and the flag keeps the control off
	_expect(not tinker.active_button, "the tinker has an active button")
	_expect(tinker.active != null and tinker.active.kind == HeroPerk.Kind.TRAP_PAD, "the tinker's level 7 rule is not the trap pad")
	var t7 := _sim(&"tinker", 7)
	_expect(not PlayerSim.active_ready(t7), "the tinker's active is ready even though it has no button")
