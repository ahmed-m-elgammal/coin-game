class_name HeroPerks
extends RefCounted
## What a hero does at level 1, 4 and 7, one function per mechanic (T9.2).
##
## The data says which mechanic a hero has and what its numbers are (`HeroDef.signature`,
## `.passive`, `.active`); this file is the only place those numbers are read. A run with no
## hero, or a hero whose perk kind is not the one asked for, gets the neutral answer: the
## balance's own value, a 1.0 multiplier, or nothing at all. Nothing here branches on a hero id.


## The hero's level 1 mechanic, or null.
static func signature(st: SimState) -> HeroPerk:
	if st == null or st.hero == null:
		return null
	return st.hero.signature


## The hero's level 4 perk, once the hero is level 4 or higher, or null.
static func passive(st: SimState) -> HeroPerk:
	if st == null or st.hero == null or st.hero.passive == null:
		return null
	if st.hero_level < st.bal.hero_passive_level:
		return null
	return st.hero.passive


## The hero's level 7 rule, once the hero is level 7 or higher, or null. This is the active's
## data for a hero whose level 7 is a button, and the rule itself for a hero whose is not: the
## Tinker's trap, which is the one level 7 that has no button because nothing in the simulation
## places, damages or draws a trap yet (`HeroDef.active_button` stays off on that hero).
static func level7(st: SimState) -> HeroPerk:
	if st == null or st.hero == null or st.hero.active == null:
		return null
	if st.hero_level < st.bal.hero_active_level:
		return null
	return st.hero.active


static func param(perk: HeroPerk, i: int, fallback: float = 0.0) -> float:
	if perk == null or i < 0 or i >= perk.params.size():
		return fallback
	return perk.params[i]


## The perk of this kind at this level, or null: `which` is 1 for the signature, 4 for the
## passive and 7 for the level 7 rule.
static func of_kind(st: SimState, which: int, kind: HeroPerk.Kind) -> HeroPerk:
	var perk: HeroPerk = null
	match which:
		1:
			perk = signature(st)
		4:
			perk = passive(st)
		_:
			perk = level7(st)
	if perk == null or perk.kind != kind:
		return null
	return perk


# --- the Tinker ---------------------------------------------------------------------------

## How long a plot must be stood on before payment starts. The Tinker builds faster, and its
## level 4 passive makes it faster still.
static func pad_delay(st: SimState) -> float:
	var base: float = st.bal.player_pad_delay
	var sig: HeroPerk = of_kind(st, 1, HeroPerk.Kind.REPAIR_PULSE)
	if sig == null:
		return base
	var share: float = param(sig, 0)
	var l4: HeroPerk = of_kind(st, 4, HeroPerk.Kind.REPAIR_PULSE)
	if l4 != null:
		share = maxf(share, param(l4, 0, share))
	return base * (1.0 - clampf(share, 0.0, 0.9))


## How fast a plot takes the coins it is handed. The Tinker pays faster than the balance rate.
static func pad_rate_mult(st: SimState) -> float:
	var sig: HeroPerk = of_kind(st, 1, HeroPerk.Kind.REPAIR_PULSE)
	if sig == null:
		return 1.0
	return maxf(1.0, param(sig, 1, 1.0))


## What a plot costs, as a multiplier on the listed price. The Tinker's ring is cheaper.
static func pad_cost_mult(st: SimState) -> float:
	var sig: HeroPerk = of_kind(st, 1, HeroPerk.Kind.REPAIR_PULSE)
	if sig == null:
		return 1.0
	return clampf(1.0 - param(sig, 2), 0.1, 1.0)


## The share of its maximum health the repair pulse gives back, 0 when the hero has no pulse.
static func repair_share(st: SimState) -> float:
	var sig: HeroPerk = of_kind(st, 1, HeroPerk.Kind.REPAIR_PULSE)
	if sig == null:
		return 0.0
	var share: float = param(sig, 4)
	var l4: HeroPerk = of_kind(st, 4, HeroPerk.Kind.REPAIR_PULSE)
	if l4 != null:
		share = maxf(share, param(l4, 1, share))
	return share


## The Tinker's repair pulse: every interval seconds the castle gets back a share of its
## maximum health, and the damaged tower nearest the Tinker gets the same share of its own
## (Balance.tower_hp). The castle half is the prototype's and the tower half is the bible's. A
## run with nothing damaged does nothing and does not restart the clock.
static func repair_tick(st: SimState, dt: float) -> void:
	var sig: HeroPerk = of_kind(st, 1, HeroPerk.Kind.REPAIR_PULSE)
	if sig == null:
		return
	var interval: float = param(sig, 3)
	if interval <= 0.0:
		return
	st.hero_timer += dt
	if st.hero_timer < interval:
		return
	var share: float = repair_share(st)
	if share <= 0.0 or st.base_max <= 0.0:
		return
	var castle_hurt: bool = st.base_hp < st.base_max
	var tower_hurt: bool = false
	for b in st.buildings:
		if b.hp < st.bal.tower_hp:
			tower_hurt = true
			break
	if not castle_hurt and not tower_hurt:
		return
	st.hero_timer = 0.0
	if castle_hurt:
		st.base_hp = minf(st.base_max, st.base_hp + st.base_max * share)
	# the bible asks for the nearest damaged tower: the one closest to the Tinker gets the same
	# share of its health back
	var mend: SimState.BuildingState = null
	var md: float = INF
	for b in st.buildings:
		if b.hp < st.bal.tower_hp:
			var d: float = SimCollision.dist(b.x, b.y, st.player.x, st.player.y)
			if d < md:
				md = d
				mend = b
	if mend != null:
		mend.hp = minf(st.bal.tower_hp, mend.hp + st.bal.tower_hp * share)


# --- the Bannerlord ------------------------------------------------------------------------

## The aura a tower at `b` fires with. The signature states the multiplier and its radius, the
## level 4 passive raises the multiplier, and the level 7 banner widens the radius while it
## flies. A tower outside the radius fires at its own strength.
static func tower_aura(st: SimState, b) -> float:
	var sig: HeroPerk = of_kind(st, 1, HeroPerk.Kind.TOWER_AURA)
	if sig == null:
		return 1.0
	var mult: float = param(sig, 0, 1.0)
	var radius: float = param(sig, 1)
	var l4: HeroPerk = of_kind(st, 4, HeroPerk.Kind.TOWER_AURA)
	if l4 != null:
		mult = maxf(mult, param(l4, 0, mult))
	var l7: HeroPerk = of_kind(st, 7, HeroPerk.Kind.TOWER_AURA)
	if l7 != null and st.hero_banner_t > 0.0:
		mult = maxf(mult, param(l7, 0, mult))
		radius = maxf(radius, param(l7, 1, radius))
	if radius <= 0.0:
		return 1.0
	if SimCollision.dist(b.x, b.y, st.player.x, st.player.y) > radius:
		return 1.0
	return maxf(1.0, mult)


## The level 7 banner: every interval seconds it flies for its duration, and while it flies the
## aura reaches further. The Bannerlord's active raises it on demand as well, which is the same
## timer and not a second one.
static func banner_tick(st: SimState, dt: float) -> void:
	var l7: HeroPerk = of_kind(st, 7, HeroPerk.Kind.TOWER_AURA)
	if l7 == null:
		return
	st.hero_banner_t = maxf(0.0, st.hero_banner_t - dt)
	var interval: float = param(l7, 3)
	if interval <= 0.0:
		return
	st.hero_timer += dt
	if st.hero_timer < interval:
		return
	st.hero_timer = 0.0
	st.hero_banner_t = param(l7, 2, 0.0)


## The Bannerlord's active: the banner goes up now for its own duration, without waiting for the
## interval. False when the hero has no level 7 banner to raise.
static func banner_raise(st: SimState) -> bool:
	var l7: HeroPerk = of_kind(st, 7, HeroPerk.Kind.TOWER_AURA)
	if l7 == null:
		return false
	var duration: float = param(l7, 2, 0.0)
	if duration <= 0.0:
		return false
	st.hero_banner_t = maxf(st.hero_banner_t, duration)
	return true


# --- the Alchemist -------------------------------------------------------------------------

## How often a flask carries a potion: the signature states it, the level 4 passive makes it
## more often, and the level 7 rule more often again. 0 when the hero has no potion cycle.
static func potion_every(st: SimState) -> int:
	var sig: HeroPerk = of_kind(st, 1, HeroPerk.Kind.POTION)
	if sig == null:
		return 0
	var n: int = int(round(param(sig, 0)))
	var l4: HeroPerk = of_kind(st, 4, HeroPerk.Kind.POTION)
	if l4 != null:
		n = mini(n, int(round(param(l4, 0, float(n)))))
	var l7: HeroPerk = of_kind(st, 7, HeroPerk.Kind.POTION)
	if l7 != null:
		n = mini(n, int(round(param(l7, 0, float(n)))))
	return maxi(2, n)


## Which potion the `n`th flask carries: 0 none, 1 a castle heal, 2 a freeze. They alternate,
## so a run sees a heal and then a freeze and then a heal again.
static func potion_for(st: SimState, n: int) -> int:
	var every: int = potion_every(st)
	if every <= 0 or n <= 0 or n % every != 0:
		return 0
	return 1 if (n / every) % 2 == 1 else 2


## The potion's strength: the level 7 rule multiplies both effects.
static func potion_mult(st: SimState) -> float:
	var l7: HeroPerk = of_kind(st, 7, HeroPerk.Kind.POTION)
	if l7 == null:
		return 1.0
	return maxf(1.0, param(l7, 1, 1.0))


static func potion_heal_share(st: SimState) -> float:
	var sig: HeroPerk = of_kind(st, 1, HeroPerk.Kind.POTION)
	if sig == null:
		return 0.0
	return param(sig, 1) * potion_mult(st)


## The freeze a potion leaves: x seconds, y radius in tiles.
static func potion_freeze(st: SimState) -> Vector2:
	var sig: HeroPerk = of_kind(st, 1, HeroPerk.Kind.POTION)
	if sig == null:
		return Vector2.ZERO
	return Vector2(param(sig, 2) * potion_mult(st), param(sig, 3))


## A potion landing at (x, y): a heal raises the castle, a freeze holds every enemy inside the
## radius still. Called once, where a flask lands.
static func potion_land(st: SimState, potion: int, x: float, y: float) -> void:
	if potion == 1:
		st.base_hp = minf(st.base_max, st.base_hp + st.base_max * potion_heal_share(st))
	elif potion == 2:
		var f: Vector2 = potion_freeze(st)
		for e in st.enemies:
			if SimCollision.dist(e.x, e.y, x, y) < f.y:
				e.freeze_t = maxf(e.freeze_t, f.x)


## The Alchemist's active: one flask, thrown now at the hero's feet, carrying whatever the cycle
## has next. It takes a turn of the cycle like any other flask, so a run that presses the button
## does not get a potion it would not otherwise have thrown, only sooner.
static func potion_throw(st: SimState) -> bool:
	var every: int = potion_every(st)
	if every <= 0:
		return false
	# The button skips the cycle forward to the potion it owes, so it always lands one and two
	# presses alternate heal and freeze. The plain flasks in between are the ones it passes.
	st.player.flask_n = int(ceil(float(st.player.flask_n + 1) / float(every))) * every
	potion_land(st, potion_for(st, st.player.flask_n), st.player.x, st.player.y)
	return true


# --- the Falconer ---------------------------------------------------------------------------

## The Falconer's active: the falcon's mark lands now, on the nearest enemies it can hold, for
## the mark's own seconds. It marks nothing when every enemy already carries the mark.
static func falcon_mark_now(st: SimState) -> bool:
	var targets: int = falcon_mark_targets(st)
	if targets <= 0:
		return false
	var mark: float = falcon_mark(st)
	var marked: int = 0
	while marked < targets:
		var best = null
		var bd: float = INF
		for e in st.enemies:
			if e.dead or e.submerged or e.mark >= mark:
				continue
			var d: float = SimCollision.dist(st.player.x, st.player.y, e.x, e.y)
			if d < bd:
				bd = d
				best = e
		if best == null:
			break
		best.mark = maxf(best.mark, mark)
		best.mark_t = maxf(best.mark_t, st.bal.falcon_mark_seconds)
		marked += 1
	return marked > 0

## The falcon's damage per second: the signature states it and the level 4 passive raises it.
static func falcon_dps(st: SimState) -> float:
	var sig: HeroPerk = of_kind(st, 1, HeroPerk.Kind.FALCON)
	if sig == null:
		return 0.0
	var dps: float = param(sig, 0)
	var l4: HeroPerk = of_kind(st, 4, HeroPerk.Kind.FALCON)
	if l4 != null:
		dps = maxf(dps, param(l4, 0, dps))
	return dps


## The multiplier the falcon's mark puts on what everything else deals to the marked enemy:
## 1 + the signature's bonus, raised by the level 7 rule.
static func falcon_mark(st: SimState) -> float:
	var sig: HeroPerk = of_kind(st, 1, HeroPerk.Kind.FALCON)
	if sig == null:
		return 1.0
	var bonus: float = param(sig, 1)
	var l7: HeroPerk = of_kind(st, 7, HeroPerk.Kind.FALCON)
	if l7 != null:
		bonus = maxf(bonus, param(l7, 1, bonus))
	return 1.0 + maxf(0.0, bonus)


## How many enemies the falcon's mark can hold at once: one, or the level 7 rule's three.
static func falcon_mark_targets(st: SimState) -> int:
	var sig: HeroPerk = of_kind(st, 1, HeroPerk.Kind.FALCON)
	if sig == null:
		return 0
	var n: int = int(round(param(sig, 2, 1.0)))
	var l7: HeroPerk = of_kind(st, 7, HeroPerk.Kind.FALCON)
	if l7 != null:
		n = maxi(n, int(round(param(l7, 2, float(n)))))
	return maxi(1, n)


## The marks run out on the step: a mark is a timer on the enemy, and this is the only place it
## is lowered.
static func marks_tick(st: SimState, dt: float) -> void:
	for e in st.enemies:
		if e.mark_t <= 0.0:
			continue
		e.mark_t = maxf(0.0, e.mark_t - dt)
		if e.mark_t == 0.0:
			e.mark = 1.0


## Puts a falcon on the run when the hero has one. It is the hero's familiar, so it is created
## once at the start, beside the hero.
static func spawn_falcon(st: SimState) -> void:
	var sig: HeroPerk = of_kind(st, 1, HeroPerk.Kind.FALCON)
	if sig == null:
		return
	for h in st.helpers:
		if h.kind == &"falcon":
			return
	var h := SimState.HelperState.new()
	h.id = SimState.take_id(st)
	h.kind = &"falcon"
	h.x = st.player.x + 0.6
	h.y = st.player.y
	h.home_x = st.player.x
	h.home_y = st.player.y
	h.level = 1
	st.helpers.append(h)


# --- the Necromancer ------------------------------------------------------------------------

## The number of skeletons a run can hold: the signature states it, and the two milestones
## raise it. This is the entity cap the D3 decision asks to be stated.
static func skeleton_cap(st: SimState) -> int:
	var sig: HeroPerk = of_kind(st, 1, HeroPerk.Kind.SKELETONS)
	if sig == null:
		return 0
	var cap: int = int(round(param(sig, 1)))
	var l4: HeroPerk = of_kind(st, 4, HeroPerk.Kind.SKELETONS)
	if l4 != null:
		cap = maxi(cap, int(round(param(l4, 1, float(cap)))))
	var l7: HeroPerk = of_kind(st, 7, HeroPerk.Kind.SKELETONS)
	if l7 != null:
		cap = maxi(cap, int(round(param(l7, 1, float(cap)))))
	return maxi(0, cap)


## How many kills buy one skeleton.
static func skeleton_kills_per(st: SimState) -> int:
	var sig: HeroPerk = of_kind(st, 1, HeroPerk.Kind.SKELETONS)
	if sig == null:
		return 0
	return maxi(1, int(round(param(sig, 0))))


## A skeleton's damage per second and its health, with the level 4 passive applied.
static func skeleton_dps(st: SimState) -> float:
	var sig: HeroPerk = of_kind(st, 1, HeroPerk.Kind.SKELETONS)
	if sig == null:
		return 0.0
	var dps: float = param(sig, 3)
	var l4: HeroPerk = of_kind(st, 4, HeroPerk.Kind.SKELETONS)
	if l4 != null:
		dps = maxf(dps, param(l4, 3, dps))
	return dps


static func skeleton_hp(st: SimState) -> float:
	var sig: HeroPerk = of_kind(st, 1, HeroPerk.Kind.SKELETONS)
	if sig == null:
		return 0.0
	return maxf(0.0, param(sig, 2))


static func skeleton_count(st: SimState) -> int:
	var n: int = 0
	for h in st.helpers:
		if h.kind == &"skeleton":
			n += 1
	return n


## A kill happened: every `kills_per` kills raises one skeleton, up to the cap. The cap is
## enforced here, in the one place a skeleton is created.
static func skeleton_kill(st: SimState) -> void:
	var every: int = skeleton_kills_per(st)
	if every <= 0 or st.hero_kills % every != 0:
		return
	skeleton_raise_now(st)


## One skeleton, raised on the spot, or false when the run already holds its cap. This is the one
## place a skeleton record is created, so the cap is enforced here and nowhere else: a kill calls
## it, and since the Necromancer's level 7 became a button (T10) his active calls it too.
static func skeleton_raise_now(st: SimState) -> bool:
	if skeleton_count(st) >= skeleton_cap(st):
		return false
	var h := SimState.HelperState.new()
	h.id = SimState.take_id(st)
	h.kind = &"skeleton"
	h.x = st.player.x + 0.5
	h.y = st.player.y + 0.5
	h.home_x = st.player.x
	h.home_y = st.player.y
	h.level = 1
	h.max_hp = skeleton_hp(st)
	h.hp = h.max_hp
	st.helpers.append(h)
	return true
