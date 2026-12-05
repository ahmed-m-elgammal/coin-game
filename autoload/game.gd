## Game: the run lifecycle, and the owner of the current SimState.
##
## The UI sends intents here (Game.start_run(run_id, threat_tier, seed), Game.pick_card
## (index), Game.reroll_offer()) and reads nothing else. The simulation lives in sim/ and
## never sees this node, which is what lets the bench play a whole run with no scene tree.
##
## The card sheet, when E6 builds it, is this file's `offer_opened` plus `pick_card` and
## `reroll_offer`. Those two call straight into sim/cards.gd, which is the same pair the
## bench calls, so a hand offered in a played run and a hand offered in a bench run are the
## same hand (T4.2).
##
## E4 built the run lifecycle: start, step, the card sheet's two intents, and the end
## signal. The between-run loop (gold, copies, the chest) is E13 and is not here.
extends Node

## A run was assembled and is ready to step.
signal run_started(state: SimState)
## A card hand is on screen: `cards` are the ids, in the order the sheet shows them.
signal offer_opened(cards: Array)
## The run ended: `outcome` is `win` or `loss` (SimState.outcome).
signal run_ended(outcome: StringName)
## The run was dropped without finishing, so whatever draws it should clear the board.
signal run_abandoned

## The run in progress, or null between runs.
var state: SimState = null

var _offer_shown: bool = false

## What the run that just ended paid into the profile (docs/META.md 2), or null before the
## first one. The end screen reads it; it is set before `run_ended` fires.
var last_payout: Profile.Payout = null


## Assemble a run from its content. Returns false, with the reason pushed as an error, when
## the data set cannot play it (ARCHITECTURE 6.1: no run starts before the registry is whole).
## The hero the next run starts with, and its level (T9.2). The title screen's Play button
## starts a run with no arguments, so this is where the profile's pick reaches the run.
var next_hero: StringName = &""
var next_hero_level: int = 1


func start_run(run_id: StringName = &"threat", threat_tier: int = 0, seed_value: int = 0, deck: Array = [], difficulty: StringName = &"normal", levels: Dictionary = {}, hero_id: StringName = &"", hero_level: int = 1, owned: Array = []) -> bool:
	var reg: DataRegistry = Sim.catalog()
	if reg == null or not reg.is_frozen():
		push_error("game: the data set is not playable; a run cannot start (ARCHITECTURE 6.3)")
		return false
	# a call that names no loadout plays the saved one (docs/META.md 4); a call that names its
	# deck, hero or levels (a test, the bench, a shot) keeps exactly what it named
	var services := get_node_or_null("/root/Services")
	if services != null and deck.is_empty() and hero_id == &"" and levels.is_empty():
		var saved: Dictionary = services.loadout()
		deck = saved["deck"]
		hero_id = saved["hero"]
		hero_level = maxi(hero_level, int(saved["hero_level"]))
		levels = saved["levels"]
		owned = saved["owned"]
	if hero_id == &"":
		hero_id = next_hero
	hero_level = maxi(hero_level, next_hero_level)
	if not reg.runs.has(run_id):
		push_error("game: no run \"%s\" in data/runs" % run_id)
		return false
	if not reg.threats.has(threat_tier):
		push_error("game: no ThreatDef for tier %d in data/threats" % threat_tier)
		return false
	# a run with no seed given is still one run with one seed: it is recorded on the state,
	# so a bug report is still a seed plus a wave number (ARCHITECTURE 7.2)
	if seed_value == 0:
		seed_value = int(Time.get_unix_time_from_system()) ^ int(Time.get_ticks_usec())
	# a run with no deck given opens with the content's starting cards, so a run has offers to
	# show; the profile's deck replaces this when T13.1 lands
	var run_deck: Array = deck
	if run_deck.is_empty():
		run_deck = Cards.starter_deck(reg.cards)
	state = Sim.create(seed_value, threat_tier, run_deck, null, difficulty, run_id, reg, levels, hero_id, hero_level, [], owned)
	jump_to_wave(state, _debug_start_wave())
	_offer_shown = false
	if _debug_offer():
		open_debug_offer(state)
	run_started.emit(state)
	if state.offer_active:
		_announce_offer()
	return true


## Starts a run at wave `n` instead of wave 1, so a screen that only appears later, like the first
## card offer at wave 3, can be reached without playing to it. It sets the run up as if wave `n-1`
## had just ended, so the next step starts wave `n` the ordinary way; it grants no coins, so it is a
## way to look at a run, not a way to win one. Returns true when it jumped.
static func jump_to_wave(st: SimState, n: int) -> bool:
	if st == null or n <= 1 or n > st.waves_total:
		return false
	st.wave = n - 1
	st.wave_logged = n - 1
	st.wave_timer = 0.0
	st.spawn_left = 0
	st.enemies.clear()
	# the offers of the waves the jump flies over are behind the run, so the next one it owes is
	# the first at or after the wave it lands on. Without this the run still owes the run's first
	# offer, a wave it has already passed, `Cards.due` never matches again, and a jumped run opens
	# no hand for the rest of the run: the sheet at wave 6 or 9 could not be reached at all.
	st.offer_index = offers_passed(st.offer_waves, n)
	return true


## How many of `offer_waves` come before `wave`: the offers a jump to `wave` leaves behind. The
## one at `wave` itself is not counted, so landing on an offer wave still owes that offer when
## the wave clears, the way a run that played to it would.
static func offers_passed(offer_waves: Array[int], wave: int) -> int:
	var count := 0
	for offer_wave in offer_waves:
		if offer_wave < wave:
			count += 1
	return count


## A hand at run start, for `?offer=1` on the web page or `--offer` on the command line: the
## sheet opens without a wave to clear, so it can be captured and tapped in a build nobody has
## played to wave 3 yet. It is the run's own hand out of the run's own generator, and the offer
## the run would have owed next is left owed, so a run opened this way still gets its offers in
## order afterwards. Returns true when a hand opened.
static func open_debug_offer(st: SimState) -> bool:
	if st == null or st.offer_active:
		return false
	var owed: int = st.offer_index
	var opened := Cards.open(st)
	st.offer_index = owed
	return opened


## The wave a debug jump asked for: `?wave=N` on the web page, or `--wave N` on the command line
## (which is what a shot script uses). 0 means no jump. This is a debug hook and it ships in the
## web build as asked; it is read once, at run start, and it changes nothing else.
func _debug_start_wave() -> int:
	return _debug_int("wave")


## True when the page asked for a hand at run start: `?offer=1`, or `--offer` on the command
## line. Read once, at run start, like the wave jump and by the same reader.
func _debug_offer() -> bool:
	return _debug_int("offer") > 0


## One debug number off the command line (`--key=N` or `--key N`) or, in the web build, off the
## page's query string (`?key=N`). 0 when it is not there or is not a number, so a hook nobody
## asked for reads as off.
func _debug_int(key: String) -> int:
	var raw: String = ""
	var argv: PackedStringArray = OS.get_cmdline_user_args()
	var flag := "--" + key
	for i in range(argv.size()):
		if argv[i].begins_with(flag + "="):
			raw = argv[i].substr(flag.length() + 1)
		elif argv[i] == flag and i + 1 < argv.size():
			raw = argv[i + 1]
	if raw == "" and OS.has_feature("web"):
		raw = _query_value(String(JavaScriptBridge.eval("location.search", true)), key)
	return int(raw) if raw.is_valid_int() else 0


## One value out of a query string like `?wave=6&seed=2`. Empty when the key is not there.
static func _query_value(query: String, key: String) -> String:
	var q: String = query.trim_prefix("?")
	for part in q.split("&", false):
		var kv: PackedStringArray = part.split("=", true, 1)
		if kv.size() == 2 and kv[0] == key:
			return kv[1]
	return ""


## One fixed step of the run in progress. The world scene calls this from its physics tick;
## the argument is the stick vector, in world axes.
func step(dt: float, dir_x: float, dir_y: float) -> void:
	if state == null:
		return
	var was_over: bool = state.over
	Sim.step(state, dt, dir_x, dir_y)
	if state.offer_active and not _offer_shown:
		_announce_offer()
	if state.over and not was_over:
		last_payout = _bank_run()
		run_ended.emit(state.outcome)


## The player tapped a card. Returns false when the index is not in the open hand.
func pick_card(index: int) -> bool:
	if state == null or not Cards.pick(state, index):
		return false
	_offer_shown = false
	return true


## The player paid for a new hand. Returns false when the run cannot afford it, which is the
## sheet's "not enough coins" case rather than an error.
func reroll_offer() -> bool:
	if state == null:
		return false
	return Cards.reroll(state)


## What the next reroll of the open hand costs, for the sheet's button.
func reroll_price() -> float:
	if state == null:
		return 0.0
	return Cards.reroll_price(state)


## Drop the run without finishing it (a scene change, or the title screen).
func abandon_run() -> void:
	state = null
	_offer_shown = false
	run_abandoned.emit()


## A tap on a plot (T6.5): the hero walks there and the standing rule pays for it. Returns
## false for a plot that is not open, so a tap on a finished tower does nothing.
func tap_pad(pad_id: int) -> bool:
	if state == null or state.over or state.offer_active:
		return false
	for pad in state.pads:
		if pad.id == pad_id:
			if not pad.active or pad.done:
				return false
			PlayerSim.set_walk_goal(state, pad.x, pad.y)
			return true
	return false


## The build button's intent (port plan 3.2): walk to the nearest plot the run can pay for
## right now. Returns false when every plot is built or none is affordable.
func build_nearest() -> bool:
	if state == null or state.over or state.offer_active:
		return false
	var p: SimState.PlayerState = state.player
	var best: SimState.PadState = null
	var best_d: float = INF
	for pad in state.pads:
		if not pad.active or pad.done or pad.cool > 0.0:
			continue
		if pad.cost - pad.paid > p.coins:
			continue
		var d: float = SimCollision.dist(p.x, p.y, pad.x, pad.y)
		if d < best_d:
			best_d = d
			best = pad
	if best == null:
		return false
	PlayerSim.set_walk_goal(state, best.x, best.y)
	return true


func is_running() -> bool:
	return state != null and not state.over


func _announce_offer() -> void:
	_offer_shown = true
	offer_opened.emit(state.offer_cards.duplicate())


## Read the finished run into the plain summary `Services.bank_run` takes. Waves cleared is the
## whole run on a win and the waves before the one in progress on a loss.
func _bank_run() -> Profile.Payout:
	var services := get_node_or_null("/root/Services")
	if services == null or state == null:
		return null
	var won: bool = state.outcome == &"win"
	var cleared: int = state.waves_total if won else maxi(0, state.wave - 1)
	var reg: DataRegistry = Sim.catalog()
	var cleared_before: int = services.profile.cleared_tier
	var payout: Profile.Payout = services.bank_run({
		"run_key": "%s:%d:%d" % [state.run_id, state.threat_tier, state.seed_value],
		"won": won,
		"tier": state.threat_tier,
		"waves_cleared": cleared,
		"boss_died": state.stats.final_boss,
		"seed": state.seed_value,
		"kills": _kills_of(state),
		"deck": state.deck.duplicate(),
		"owned": Loadout.owned_ids(reg, cleared_before),
	})
	payout.outcome = state.outcome
	payout.tier = state.threat_tier
	payout.waves_cleared = cleared
	if not payout.already_banked:
		var before: Array = Loadout.owned_ids(reg, cleared_before)
		for id in Loadout.owned_ids(reg, payout.cleared_tier_after):
			if not before.has(id):
				payout.unlocked.append(id)
	return payout


## Enemies killed this run, whatever killed them, for the quests (docs/META.md 7).
func _kills_of(run: SimState) -> int:
	var total := 0.0
	for source in run.stats.kills:
		total += float(run.stats.kills[source])
	return int(total)
