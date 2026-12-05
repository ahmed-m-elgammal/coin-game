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
	_check_bow_primary()
	_check_passive()
	_check_active()
	_check_tinker()
	_check_bannerlord()
	_check_alchemist()
	_check_falconer()
	_check_necromancer()
	_check_button()
	_check_ranger()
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


## A hero whose primary weapon is the bow shoots at every range and never swings: an enemy
## inside the sword's reach still draws the bow, and takes nothing until the arrow lands.
func _check_bow_primary() -> void:
	var st := _sim(&"rogue", 1)
	var bow_hero: HeroDef = (reg.heroes[&"rogue"] as HeroDef).duplicate()
	bow_hero.primary = WeaponDef.Kind.BOW
	st.hero = bow_hero
	Sim._apply_hero(st, st.player, bow_hero)
	_clear(st)
	var close := _enemy(st, bow_hero.sword.range - 0.4)
	PlayerSim.update_player(st, DT, 0.0, 0.0)
	_expect(st.player.weapon == &"bow", "a bow-primary hero swung the sword at a target in sword reach")
	_expect(st.shots.size() == 1, "a bow-primary hero spawned %d arrows, expected one" % st.shots.size())
	_expect(close.hp == close.max_hp, "a bow-primary hero hit before the arrow flew")
	# and the level 4 opening strike reaches the arrow: the first hit on a full health enemy
	# lands harder whatever the hit is made with
	st.hero.passive = HeroPerk.new()
	st.hero.passive.kind = HeroPerk.Kind.OPENING_STRIKE
	st.hero.passive.value = 0.5
	st.hero_level = st.bal.hero_passive_level
	_clear(st)
	st.player.cd = 0.0
	var fresh := _enemy(st, 3.0)
	PlayerSim.update_player(st, DT, 0.0, 0.0)
	var arrow = st.shots[0] if st.shots.size() > 0 else null
	_expect(arrow != null, "the opening strike fired no arrow")
	if arrow != null:
		_near(arrow.dmg, st.player.bow_dmg * st.tower_mult * PlayerSim.weapon_mult(st) * 1.5,
			"the opening strike did not reach the arrow")
		fresh.hp = fresh.max_hp - 1.0
		st.shots.clear()
		st.player.cd = 0.0
		PlayerSim.update_player(st, DT, 0.0, 0.0)
		var hurt = st.shots[0] if st.shots.size() > 0 else null
		_expect(hurt != null and is_equal_approx(hurt.dmg, arrow.dmg / 1.5),
			"the opening strike reached an enemy that was already hurt: %s vs %s (hp %s of %s)" % [
				str(hurt.dmg) if hurt != null else "no arrow", str(arrow.dmg / 1.5), str(fresh.hp), str(fresh.max_hp)])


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


# --- the Ranger ---------------------------------------------------------------------------

## The bow hero: the bow at every range, the opening strike at level 4, the volley at level 7.
func _check_ranger() -> void:
	var hero: HeroDef = reg.heroes.get(&"ranger") as HeroDef
	_expect(hero != null, "the roster has no ranger")
	if hero == null:
		return
	_expect(hero.unlock_tier == 5, "the ranger unlocks at tier %d" % hero.unlock_tier)
	_expect(hero.primary == WeaponDef.Kind.BOW, "the ranger does not lead with the bow")
	_expect(hero.sword == null, "the ranger carries a sword it never swings")
	_expect(hero.alt != null and hero.alt.kind == WeaponDef.Kind.BOW, "the ranger's second slot is not a bow")
	_expect(hero.passive != null and hero.passive.kind == HeroPerk.Kind.OPENING_STRIKE,
		"the ranger's level 4 is not the opening strike")
	_expect(hero.active != null and hero.active.kind == HeroPerk.Kind.VOLLEY, "the ranger's level 7 is not the volley")
	_expect(hero.active_button and hero.active.sfx != &"", "the ranger's volley has no button or no cue")
	_expect(hero.speed >= 4.0 and hero.speed <= 4.6, "the ranger's speed is outside the roster's 4.0 to 4.6")
	# the player carries the bow
	var st := _sim(&"ranger", 1)
	_near(st.player.bow_range, hero.alt.range, "the player's bow range is not the ranger's")
	_near(st.player.bow_dmg, hero.alt.damage, "the player's bow damage is not the ranger's")
	# the volley is three arrows at the nearest enemies inside its radius, and they are bow arrows
	var seven := _sim(&"ranger", 7)
	_clear(seven)
	var a := _enemy(seven, 1.0)
	var b := _enemy(seven, 3.0, 1.0)
	var c := _enemy(seven, 5.0, -1.0)
	var out := _enemy(seven, hero.alt.range + 4.0, 0.5)
	seven.shots.clear()
	_expect(PlayerSim.activate(seven), "the ranger's volley did not fire")
	_expect(seven.shots.size() == 3, "the volley fired %d arrows, expected three" % seven.shots.size())
	var ids: Array = []
	for shot in seven.shots:
		ids.append(shot.target_id)
		_expect(shot.type == &"bow", "a volley arrow is not a bow arrow")
	for hit in [a, b, c]:
		_expect(ids.has(hit.id), "the volley skipped an enemy inside its radius")
	_expect(not ids.has(out.id), "the volley reached an enemy outside its radius")
	_expect(seven.player.weapon == &"bow", "the volley did not put the bow in the hero's hands")
	# an empty field fires nothing and spends nothing
	var empty := _sim(&"ranger", 7)
	_clear(empty)
	_expect(not PlayerSim.activate(empty), "the volley fired at nothing")
	_expect(empty.player.active_cd == 0.0, "the volley spent its cooldown on nothing")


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
	# the level 7 rule is the trap pad, and the only level 7 with no button: nothing in the
	# simulation places, damages or draws a trap yet, so a button would resolve and do nothing
	_expect(not tinker.active_button, "the tinker has an active button")
	_expect(tinker.active != null and tinker.active.kind == HeroPerk.Kind.TRAP_PAD, "the tinker's level 7 rule is not the trap pad")
	var t7 := _sim(&"tinker", 7)
	_expect(not PlayerSim.active_ready(t7), "the tinker's active is ready even though it has no button")


# --- the Bannerlord (T9.2) -----------------------------------------------------------------

func _tower(st: SimState, dist: float) -> SimState.BuildingState:
	var b := SimState.BuildingState.new()
	b.id = SimState.take_id(st)
	b.type = &"archer"
	b.x = st.player.x + dist
	b.y = st.player.y
	b.level = 1
	b.start_level = 1
	b.cd = 0.0
	b.stats_dirty = true
	st.buildings.append(b)
	return b


func _check_bannerlord() -> void:
	var hero: HeroDef = reg.heroes.get(&"bannerlord") as HeroDef
	_expect(hero != null, "the bannerlord is missing from data/heroes")
	if hero == null:
		return
	_expect(hero.unlock_tier == 10, "the bannerlord is not behind a threat 10 clear")
	_near(hero.sword.damage, 2.4, "the bannerlord's sword damage is not the bible's")
	_near(hero.sword.range, 1.6, "the bannerlord's sword range is not the bible's")
	_near(hero.alt.damage, 1.0, "the bannerlord's bow damage is not the bible's")
	_near(hero.alt.range, 5.0, "the bannerlord's bow range is not the bible's")
	_near(hero.speed, 4.0, "the bannerlord's speed is not the bible's")
	_near(hero.magnet_radius, 1.8, "the bannerlord's magnet is not the bible's")
	_expect(hero.signature != null and hero.signature.kind == HeroPerk.Kind.TOWER_AURA, "the bannerlord has no tower aura signature")
	var st1 := _sim(&"bannerlord", 1)
	var near_b := _tower(st1, 2.0)
	var far_b := _tower(st1, 4.0)
	_near(HeroPerks.tower_aura(st1, near_b), 1.15, "the bannerlord's aura is not +15% inside its radius")
	_near(HeroPerks.tower_aura(st1, far_b), 1.0, "the bannerlord's aura reached a tower outside its radius")
	var st4 := _sim(&"bannerlord", 4)
	_near(HeroPerks.tower_aura(st4, _tower(st4, 2.0)), 1.22, "the bannerlord's level 4 aura is not +22%")
	var st7 := _sim(&"bannerlord", 7)
	var far7 := _tower(st7, 5.0)
	_near(HeroPerks.tower_aura(st7, far7), 1.0, "the bannerlord's aura reached 5 tiles with no banner")
	var dt: float = 1.0 / 60.0
	for i in range(int(ceil(20.0 / dt)) + 2):
		HeroPerks.banner_tick(st7, dt)
	_expect(st7.hero_banner_t > 0.0, "the banner never flew")
	_near(HeroPerks.tower_aura(st7, far7), 1.3, "the flying banner did not take the aura to +30% at 6 tiles")
	for i in range(int(ceil(6.0 / dt)) + 2):
		HeroPerks.banner_tick(st7, dt)
	_expect(st7.hero_banner_t == 0.0, "the banner never landed")
	_near(HeroPerks.tower_aura(st7, far7), 1.0, "the aura stayed wide after the banner landed")
	var dmg_in := _tower_shot_dmg(_sim(&"bannerlord", 1), 2.0)
	var dmg_out := _tower_shot_dmg(_sim(&"rogue", 1), 2.0)
	_near(dmg_in, dmg_out * 1.15, "the tower's shot did not take the bannerlord's aura", 0.001)
	# the level 7 banner is the active: pressing it raises the banner now
	var st_a := _sim(&"bannerlord", 7)
	var far_a := _tower(st_a, 5.0)
	_near(HeroPerks.tower_aura(st_a, far_a), 1.0, "the bannerlord's aura was wide before the button")
	_expect(PlayerSim.activate(st_a), "the bannerlord's active did not fire")
	_expect(st_a.hero_banner_t > 0.0, "the bannerlord's active raised nothing")
	_near(HeroPerks.tower_aura(st_a, far_a), 1.3, "the raised banner did not widen the aura")
	_near(st_a.player.active_cd, bal.active_cooldown, "the bannerlord's active did not spend the cooldown")
	_expect(hero.active_button, "the bannerlord has no active button")


## One archer tower at `dist`, one enemy in its range, one step: what the shot carries.
func _tower_shot_dmg(st: SimState, dist: float) -> float:
	_clear(st)
	st.shots.clear()
	var b := _tower(st, dist)
	var e := _enemy(st, 0.0)
	e.x = b.x
	e.y = b.y + 2.0
	e.hp = 1000.0
	e.max_hp = 1000.0
	Towers.update_buildings(st, DT)
	var total: float = 0.0
	for s in st.shots:
		total += s.dmg
	return total


# --- the Alchemist (T9.2) ------------------------------------------------------------------

func _check_alchemist() -> void:
	var hero: HeroDef = reg.heroes.get(&"alchemist") as HeroDef
	_expect(hero != null, "the alchemist is missing from data/heroes")
	if hero == null:
		return
	_expect(hero.unlock_tier == 8, "the alchemist is not behind a threat 8 clear")
	_near(hero.sword.damage, 1.2, "the alchemist's sword damage is not the bible's")
	_near(hero.sword.range, 1.3, "the alchemist's sword range is not the bible's")
	_near(hero.sword.cooldown, 0.60, "the alchemist's sword cooldown is not the bible's")
	_expect(hero.alt.kind == WeaponDef.Kind.FLASK, "the alchemist does not throw a flask")
	_near(hero.alt.damage, 1.5, "the alchemist's flask damage is not the bible's")
	_near(hero.alt.range, 3.5, "the alchemist's flask range is not the bible's")
	_near(hero.alt.cooldown, 0.90, "the alchemist's flask cooldown is not the bible's")
	_near(hero.alt.splash, 1.2, "the alchemist's splash is not 1.2 tiles")
	_near(hero.speed, 4.2, "the alchemist's speed is not the bible's")
	_expect(hero.signature != null and hero.signature.kind == HeroPerk.Kind.POTION, "the alchemist has no potion cycle")
	# the potion comes every 5th flask, then every 4th at level 4 and every 3rd at level 7
	var st1 := _sim(&"alchemist", 1)
	_expect(HeroPerks.potion_every(st1) == 5, "the alchemist's potion is not every 5th flask")
	_expect(HeroPerks.potion_every(_sim(&"alchemist", 4)) == 4, "the alchemist's level 4 potion is not every 4th flask")
	var st7 := _sim(&"alchemist", 7)
	_expect(HeroPerks.potion_every(st7) == 3, "the alchemist's level 7 potion is not every 3rd flask")
	# they alternate a heal and a freeze
	_expect(HeroPerks.potion_for(st1, 1) == 0, "the first flask carried a potion")
	_expect(HeroPerks.potion_for(st1, 5) == 1, "the fifth flask is not a heal")
	_expect(HeroPerks.potion_for(st1, 10) == 2, "the tenth flask is not a freeze")
	_expect(HeroPerks.potion_for(st1, 15) == 1, "the fifteenth flask is not a heal again")
	# the heal is 3% of the castle, and 4.8% with the level 7 rule
	_near(HeroPerks.potion_heal_share(st1), 0.03, "the potion's heal is not 3%")
	_near(HeroPerks.potion_heal_share(st7), 0.048, "the level 7 potion's heal is not 4.8%")
	st1.base_max = 100.0
	st1.base_hp = 50.0
	HeroPerks.potion_land(st1, 1, st1.player.x, st1.player.y)
	_near(st1.base_hp, 53.0, "the potion healed the wrong share", 0.001)
	# the freeze is 2 s in 2 tiles, and 3.2 s at level 7
	var f1: Vector2 = HeroPerks.potion_freeze(st1)
	_near(f1.x, 2.0, "the potion's freeze is not 2 s")
	_near(f1.y, 2.0, "the potion's freeze is not 2 tiles")
	_near(HeroPerks.potion_freeze(st7).x, 3.2, "the level 7 freeze is not 3.2 s")
	_clear(st1)
	var near_e := _enemy(st1, 1.0)
	var far_e := _enemy(st1, 5.0)
	HeroPerks.potion_land(st1, 2, st1.player.x, st1.player.y)
	_near(near_e.freeze_t, 2.0, "the freeze did not hold the enemy beside it")
	_near(far_e.freeze_t, 0.0, "the freeze reached an enemy outside its radius")
	# a frozen enemy does not move
	var before: float = near_e.x
	for i in range(60):
		Enemies.update_enemies(st1, DT)
	_near(near_e.x, before, "a frozen enemy moved", 0.001)
	# end to end: the alchemist throws a flask, and the fifth one carries a potion
	var st := _sim(&"alchemist", 1)
	_clear(st)
	_enemy(st, 2.0)
	st.player.cd = 0.0
	PlayerSim.update_player(st, DT, 0.0, 0.0)
	_expect(st.shots.size() == 1, "the alchemist did not throw")
	if st.shots.size() == 1:
		_expect(st.shots[0].type == &"flask", "the alchemist's throw is not a flask")
		_near(st.shots[0].splash, 1.2, "the flask carries no splash")
		_expect(st.shots[0].potion == 0, "the first flask carried a potion")
	for i in range(4):
		st.player.cd = 0.0
		PlayerSim.update_player(st, DT, 0.0, 0.0)
	_expect(st.shots.size() == 5, "the alchemist did not throw five flasks")
	if st.shots.size() == 5:
		_expect(st.shots[4].potion == 1, "the fifth flask did not carry a potion")
	# the potion cycle is the active: pressing it lands the potion the cycle owes, at the hero
	var st_a := _sim(&"alchemist", 7)
	_clear(st_a)
	var frozen := _enemy(st_a, 0.5)
	st_a.base_hp = st_a.base_max * 0.5
	_expect(PlayerSim.activate(st_a), "the alchemist's active did not fire")
	_expect(st_a.player.flask_n > 0, "the alchemist's active did not spend a flask")
	_expect(st_a.base_hp > st_a.base_max * 0.5 or frozen.freeze_t > 0.0, "the potion did not land")
	st_a.player.active_cd = 0.0
	var healed: float = st_a.base_hp
	_expect(PlayerSim.activate(st_a), "the alchemist's active did not fire twice")
	_expect(st_a.base_hp > healed or frozen.freeze_t > 0.0, "the second potion did not land")
	_expect(hero.active_button, "the alchemist has no active button")


# --- the Falconer (T9.2) -------------------------------------------------------------------

func _check_falconer() -> void:
	var hero: HeroDef = reg.heroes.get(&"falconer") as HeroDef
	_expect(hero != null, "the falconer is missing from data/heroes")
	if hero == null:
		return
	_expect(hero.unlock_tier == 4, "the falconer is not behind a threat 4 clear")
	_near(hero.sword.damage, 1.2, "the falconer's sword damage is not the bible's")
	_near(hero.sword.range, 1.4, "the falconer's sword range is not the bible's")
	_near(hero.alt.damage, 1.2, "the falconer's bow damage is not the bible's")
	_near(hero.alt.range, 5.0, "the falconer's bow range is not the bible's")
	_near(hero.speed, 4.5, "the falconer's speed is not the bible's")
	_expect(hero.signature != null and hero.signature.kind == HeroPerk.Kind.FALCON, "the falconer has no falcon")
	# the falcon exists from the first step, and only for a hero that has one
	var st1 := _sim(&"falconer", 1)
	var falcons: int = 0
	for h in st1.helpers:
		if h.kind == &"falcon":
			falcons += 1
	_expect(falcons == 1, "the falconer's run does not start with exactly one falcon")
	var r := _sim(&"rogue", 1)
	for h in r.helpers:
		_expect(h.kind != &"falcon", "a rogue run has a falcon")
	# 1.5 dps and a 20% mark, 2.4 dps at level 4, 35% and three targets at level 7
	_near(HeroPerks.falcon_dps(st1), 1.5, "the falcon's damage is not 1.5 dps")
	_near(HeroPerks.falcon_mark(st1), 1.2, "the falcon's mark is not +20%")
	var st4 := _sim(&"falconer", 4)
	_near(HeroPerks.falcon_dps(st4), 2.4, "the level 4 falcon is not 2.4 dps")
	var st7 := _sim(&"falconer", 7)
	_near(HeroPerks.falcon_mark(st7), 1.35, "the level 7 mark is not +35%")
	_expect(HeroPerks.falcon_mark_targets(st1) == 1, "the falcon marks more than one target at level 1")
	_expect(HeroPerks.falcon_mark_targets(st7) == 3, "the level 7 falcon does not mark three targets")
	# it flies at a flyer before anything else, even a farther one
	_clear(st1)
	var ground := _enemy(st1, 1.0)
	ground.fly = 0.0
	var flyer := _enemy(st1, 4.0)
	flyer.fly = 1.0
	flyer.x = st1.player.x - 4.0
	flyer.y = st1.player.y
	var falcon: SimState.HelperState = null
	for h in st1.helpers:
		if h.kind == &"falcon":
			falcon = h
	if falcon == null:
		return
	var falcon_x: float = falcon.x
	Helpers.update_falcon(st1, falcon, DT)
	_expect(falcon.x < falcon_x, "the falcon did not fly at the flyer")
	_expect(not ground.dead and flyer.mark == 1.0, "the falcon struck before it arrived")
	# it strikes what it reaches, marks it, and a marked enemy takes more from the hero
	_clear(st1)
	var prey := _enemy(st1, 0.4)
	falcon.x = prey.x
	falcon.y = prey.y
	var hp_before: float = prey.hp
	Helpers.update_falcon(st1, falcon, 1.0)
	_expect(prey.hp < hp_before, "the falcon did not damage what it reached")
	_near(prey.mark, 1.2, "the falcon did not mark what it reached")
	var plain: float = _sword_hit(_sim(&"falconer", 1), false)
	var marked: float = _sword_hit(_sim(&"falconer", 1), true)
	_near(marked, plain * 1.2, "a marked enemy did not take 20% more from the sword", 0.001)
	# the mark runs out
	prey.mark_t = 0.1
	HeroPerks.marks_tick(st1, 1.0)
	_expect(prey.mark == 1.0, "the mark did not run out")
	# the mark is the active: pressing it marks the nearest enemies now, three of them at level 7
	var st_a := _sim(&"falconer", 7)
	_clear(st_a)
	var m1 := _enemy(st_a, 1.0)
	var m2 := _enemy(st_a, 2.0, 1.0)
	_expect(PlayerSim.activate(st_a), "the falconer's active did not fire")
	_expect(m1.mark > 1.0 and m1.mark_t > 0.0, "the falconer's active marked nothing")
	_expect(m2.mark > 1.0, "the falconer's active marked only one enemy at level 7")
	_expect(hero.active_button, "the falconer has no active button")


## One sword hit's damage on one enemy, marked or not.
func _sword_hit(st: SimState, marked: bool) -> float:
	_clear(st)
	var e := _enemy(st, (reg.heroes[&"falconer"] as HeroDef).sword.range - 0.4)
	e.hp = 1000.0
	e.max_hp = 1000.0
	if marked:
		e.mark = 1.2
		e.mark_t = 5.0
	PlayerSim.update_player(st, DT, 0.0, 0.0)
	return e.max_hp - e.hp


# --- the Necromancer (T9.2, D3) -------------------------------------------------------------

func _check_necromancer() -> void:
	var hero: HeroDef = reg.heroes.get(&"necromancer") as HeroDef
	_expect(hero != null, "the necromancer is missing from data/heroes")
	if hero == null:
		return
	_expect(hero.unlock_tier == 9, "the necromancer is not behind a threat 9 clear")
	_near(hero.sword.damage, 1.2, "the necromancer's sword damage is not the bible's")
	_near(hero.sword.range, 1.5, "the necromancer's sword range is not the bible's")
	_near(hero.alt.damage, 0.7, "the necromancer's bow damage is not the bible's")
	_near(hero.alt.range, 4.5, "the necromancer's bow range is not the bible's")
	_near(hero.speed, 4.3, "the necromancer's speed is not the bible's")
	_near(hero.magnet_radius, 1.9, "the necromancer's magnet is not the bible's")
	_expect(hero.signature != null and hero.signature.kind == HeroPerk.Kind.SKELETONS, "the necromancer raises nothing")
	# the cap D3 names: 6 at level 1, 8 at level 4, 10 at level 7
	var st1 := _sim(&"necromancer", 1)
	_expect(HeroPerks.skeleton_cap(st1) == 6, "the skeleton cap is not 6 at level 1")
	_expect(HeroPerks.skeleton_cap(_sim(&"necromancer", 4)) == 8, "the skeleton cap is not 8 at level 4")
	var st7 := _sim(&"necromancer", 7)
	_expect(HeroPerks.skeleton_cap(st7) == 10, "the skeleton cap is not 10 at level 7")
	_expect(HeroPerks.skeleton_kills_per(st1) == 4, "a skeleton does not cost four kills")
	_near(HeroPerks.skeleton_dps(st1), 0.8, "a skeleton is not 0.8 dps")
	_near(HeroPerks.skeleton_dps(_sim(&"necromancer", 4)), 1.0, "a level 4 skeleton is not 1.0 dps")
	_near(HeroPerks.skeleton_hp(st1), 4.0, "a skeleton does not have 4 health")
	# one skeleton per four kills, and never more than the cap
	var st := _sim(&"necromancer", 1)
	for i in range(40):
		st.hero_kills += 1
		HeroPerks.skeleton_kill(st)
	_expect(HeroPerks.skeleton_count(st) == 6, "ten kills did not raise the cap's worth of skeletons")
	for i in range(40):
		st.hero_kills += 1
		HeroPerks.skeleton_kill(st)
	_expect(HeroPerks.skeleton_count(st) == 6, "the skeletons went past the cap")
	var st10 := _sim(&"necromancer", 7)
	for i in range(400):
		st10.hero_kills += 1
		HeroPerks.skeleton_kill(st10)
	_expect(HeroPerks.skeleton_count(st10) == 10, "the level 7 run did not reach ten skeletons")
	# a skeleton walks at the nearest enemy and cuts it
	var sk: SimState.HelperState = null
	for h in st.helpers:
		if h.kind == &"skeleton":
			sk = h
	if sk == null:
		return
	_clear(st)
	var prey := _enemy(st, 0.2)
	prey.hp = 100.0
	prey.max_hp = 100.0
	sk.x = prey.x
	sk.y = prey.y
	var before: float = prey.hp
	Helpers.update_skeleton(st, sk, 1.0)
	_near(before - prey.hp, 0.8, "a skeleton did not deal its damage", 0.001)
	# T9.3: the enemy side swings back. An enemy standing on a skeleton hits it for its own
	# damage on its own clock, and the skeleton leaves the array when its health is gone.
	_clear(st)
	var biter := _enemy(st, 0.2)
	biter.dmg = 1.5
	sk.hp = 4.0
	sk.max_hp = 4.0
	sk.x = biter.x
	sk.y = biter.y
	var hp0: float = sk.hp
	_expect(Enemies.swing_at_helper(st, biter, 0.0), "an enemy next to a skeleton did not swing at it")
	_near(hp0 - sk.hp, 1.5, "the enemy's hit did not land on the skeleton", 0.001)
	var hp1: float = sk.hp
	_expect(Enemies.swing_at_helper(st, biter, 0.0), "the enemy stopped swinging mid-swing")
	_near(sk.hp, hp1, "the enemy hit twice on one swing", 0.001)
	var guard: int = 0
	while sk.hp > 0.0 and guard < 20:
		Enemies.swing_at_helper(st, biter, biter.atk_rate)
		guard += 1
	_expect(sk.hp <= 0.0, "the skeleton never fell")
	_expect(not st.helpers.has(sk), "a fallen skeleton stayed in the helpers array")
	# only a helper with health is a target, so a dog is walked past
	st.helpers.clear()
	var hound := SimState.HelperState.new()
	hound.id = SimState.take_id(st)
	hound.kind = &"dog"
	hound.x = biter.x
	hound.y = biter.y
	st.helpers.append(hound)
	_expect(not Enemies.swing_at_helper(st, biter, biter.atk_rate), "an enemy swung at a dog")
	# and no other hero raises one
	var r := _sim(&"rogue", 7)
	for i in range(40):
		r.hero_kills += 1
		HeroPerks.skeleton_kill(r)
	_expect(HeroPerks.skeleton_count(r) == 0, "a rogue run raised skeletons")
	# the cap is the rule; the active raises one on the spot and stops at the same cap
	var st_a := _sim(&"necromancer", 7)
	_expect(HeroPerks.skeleton_count(st_a) == 0, "the necromancer started with skeletons")
	_expect(PlayerSim.activate(st_a), "the necromancer's active did not fire")
	_expect(HeroPerks.skeleton_count(st_a) == 1, "the necromancer's active raised nothing")
	for i in range(20):
		st_a.player.active_cd = 0.0
		PlayerSim.activate(st_a)
	_expect(HeroPerks.skeleton_count(st_a) == 10, "the necromancer's active went past the cap")
	st_a.player.active_cd = 0.0
	_expect(not PlayerSim.activate(st_a), "the necromancer's active fired with the cap full")
	_expect(hero.active_button, "the necromancer has no active button")
