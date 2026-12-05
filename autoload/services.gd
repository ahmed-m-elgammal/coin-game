## Services: the only autoload that talks to the outside world.
##
## Owns the profile save, settings, the leaderboard and telemetry, so no other module needs
## to know about `user://`, `ConfigFile` or `HTTPRequest`.
##
## T7.3 landed settings: `services/settings.gd` holds the four values the settings screen
## shows, this node loads them once at boot, puts them into the engine and the mixer, and
## writes them back whenever a switch moves. A restart therefore sounds and reads like the
## session before it. The profile save is still T13.1, and the leaderboard and telemetry are
## T16.6; until then nothing else is persisted and no request is made.
extends Node

## Emitted after the file is written, so a screen can redraw from the saved values.
signal settings_changed

## The player's settings, loaded at boot. Never null after `_ready`.
var settings: Settings = null

## Emitted after the profile changed and was saved (or could not be), so a screen can redraw.
signal profile_changed

## The saved progress (docs/META.md 6), loaded at boot. Never null after `_ready`.
var profile: Profile = null
## How the load went: a `ProfileStore.Status`. A screen reads it to say why progress may not
## be kept (a newer save, a damaged one).
var profile_status: int = ProfileStore.Status.EMPTY
## False while the file on disk is from a newer build: this session plays on a temporary
## profile and nothing is written over the real one.
var profile_writable: bool = true
var _profile_path: String = ProfileStore.PATH


func _ready() -> void:
	settings = Settings.new()
	settings.load_from()
	apply_settings()
	load_profile(_default_profile_path())


## Put the current settings into the engine and the mixer. `Sfx` is a sibling autoload that
## may not have run its own `_ready` yet (Services comes first in project.godot), so this is
## also called again from `Sfx`; both directions end in the same state.
func apply_settings() -> void:
	settings.apply(_max_fps(), _battery_fps())
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null and sfx.has_method("apply_settings"):
		sfx.apply_settings(settings.to_dict())
	settings_changed.emit()


## Write the file from the live mixer state. `Sfx` owns the switches while the game runs, so
## it is the source for the three it holds; the language and the battery saver come from here.
func save_settings() -> void:
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		settings.muted = bool(sfx.muted)
		settings.music = bool(sfx.music_on)
		settings.haptics = bool(sfx.haptics_on)
		settings.battery_saver = bool(sfx.battery_saver)
	if settings.save():
		settings_changed.emit()


## The language row on the settings screen. Returns false when nothing changed.
func set_language(code: String) -> bool:
	if not settings.set_language(code):
		return false
	apply_settings()
	settings.save()
	settings_changed.emit()
	return true


## Cycle to the next language the build has (D5: English only for now).
func next_language() -> void:
	settings.next_language()
	apply_settings()
	settings.save()
	settings_changed.emit()


## Battery saver: fewer frames and no music, which is where a phone run spends its battery.
func set_battery_saver(on: bool) -> void:
	if settings.battery_saver == on:
		return
	settings.battery_saver = on
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null and sfx.has_method("set_battery_saver"):
		sfx.set_battery_saver(on)
	apply_settings()
	settings.save()
	settings_changed.emit()


## Camera shake: off means the run's camera does not shake (read through `Accessibility`).
func set_shake(on: bool) -> void:
	if settings.shake == on:
		return
	settings.shake = on
	apply_settings()
	settings.save()
	settings_changed.emit()


## Flashing hits: off means hits and deaths do not flash white (read through `Accessibility`).
func set_flashing(on: bool) -> void:
	if settings.flashing == on:
		return
	settings.flashing = on
	apply_settings()
	settings.save()
	settings_changed.emit()


func _max_fps() -> int:
	var data := get_node_or_null("/root/Data")
	if data != null and data.balance != null and data.balance.perf != null:
		return data.balance.perf.max_fps
	return 60


func _battery_fps() -> int:
	var data := get_node_or_null("/root/Data")
	if data != null and data.balance != null and data.balance.perf != null:
		return data.balance.perf.battery_saver_fps
	return 30


## Read the profile file. A test passes another path and gets a fresh load.
func load_profile(path: String = ProfileStore.PATH) -> void:
	_profile_path = path
	var loaded := ProfileStore.load_from(path)
	profile = loaded.profile
	profile_status = loaded.status
	profile_writable = loaded.writable


## Write the profile. Returns false when there is nothing to write or the write failed; a
## newer-version file is never overwritten.
func save_profile() -> bool:
	if profile == null or not profile_writable or profile.pristine:
		return false
	return ProfileStore.write(profile, _profile_path)


## Pay a finished run into the profile and save. `summary` is what `Game` read off the run:
## `run_key`, `won`, `tier`, `waves_cleared`, `boss_died`, `seed`, `deck` and `owned`. Returns
## the payout; `already_banked` is true and nothing changes when the key has paid before.
func bank_run(summary: Dictionary) -> Profile.Payout:
	var bal: Balance = null
	var data := get_node_or_null("/root/Data")
	if data != null:
		bal = data.balance
	if profile == null or bal == null:
		return Profile.Payout.new()
	var key: String = String(summary.get("run_key", ""))
	if profile.has_banked(key):
		var again := Profile.Payout.new()
		again.already_banked = true
		return again
	var tier: int = int(summary.get("tier", 0))
	var won: bool = bool(summary.get("won", false))
	var waves: int = int(summary.get("waves_cleared", 0))
	var boss: bool = bool(summary.get("boss_died", false))
	var first_clear: bool = won and tier > profile.cleared_tier
	var bonus: bool = profile.loss_bonus
	var gold_paid: int = Rewards.gold(bal, waves, boss, tier, first_clear, bonus)
	var total: int = Rewards.copies(bal, waves, boss)
	var split: Dictionary = Rewards.split_copies(bal, total, summary.get("deck", []), summary.get("owned", []), int(summary.get("seed", 0)))
	var payout := profile.bank(key, gold_paid, split, won, tier, first_clear, bonus)
	# the run counts toward the day it ended on; a run that crossed midnight rolls first
	var reg: DataRegistry = Sim.catalog()
	if reg != null:
		refresh_quests()
		Quests.apply_run(profile, reg, summary)
	save_profile()
	profile_changed.emit()
	return payout


## Put the profile on today's quests, rolling them when the date changed. `day` is the device's
## local date unless a test names one. Returns true when it rolled.
func refresh_quests(day: String = "") -> bool:
	var reg: DataRegistry = Sim.catalog()
	if profile == null or reg == null:
		return false
	if day == "":
		day = Time.get_date_string_from_system(false)
	if not Quests.roll(profile, reg, day):
		return false
	save_profile()
	profile_changed.emit()
	return true


## Pay one finished quest. Returns "" when it paid, else the translation key of the reason.
func claim_quest(id: StringName) -> String:
	var reg: DataRegistry = Sim.catalog()
	if profile == null or reg == null:
		return "quest.err.unknown"
	var why := Quests.check_claim(profile, reg, id)
	if why != "":
		return why
	var def := reg.quests[id] as QuestDef
	var split: Dictionary = {}
	if def.copies > 0:
		var deck: Array = profile.deck if not profile.deck.is_empty() else Array(Cards.starter_deck(reg.cards))
		split = Rewards.split_copies(reg.balance, def.copies, deck, Loadout.owned_ids(reg, profile.cleared_tier), (profile.quest_day + String(id)).hash())
	profile.claim_quest(id, def.gold, split)
	save_profile()
	profile_changed.emit()
	return ""


## A headless process is a test or the bench, never a player, so it gets its own file and a run
## that ends in a test cannot pay into a real save.
func _default_profile_path() -> String:
	if DisplayServer.get_name() == "headless":
		return ProfileStore.HEADLESS_PATH
	return ProfileStore.PATH


## Set the deck. Returns the reasons it was refused (`Loadout.check_deck`), or an empty array
## when it was saved. A refused deck changes nothing.
func set_deck(deck: Array) -> Array[Dictionary]:
	var reg: DataRegistry = Sim.catalog()
	if profile == null or reg == null:
		return []
	var reasons := Loadout.check_deck(deck, reg, profile.cleared_tier)
	if not reasons.is_empty():
		return reasons
	profile.deck = deck.duplicate()
	profile.pristine = false
	save_profile()
	profile_changed.emit()
	return reasons


## Pick the hero for the next run. Same contract as `set_deck`.
func set_hero(hero: StringName) -> Array[Dictionary]:
	var reg: DataRegistry = Sim.catalog()
	if profile == null or reg == null:
		return []
	var reasons := Loadout.check_hero(hero, reg, profile.cleared_tier)
	if not reasons.is_empty():
		return reasons
	profile.hero = hero
	profile.pristine = false
	save_profile()
	profile_changed.emit()
	return reasons


## The loadout the next run starts with: the saved deck when it is still legal (a save can hold
## a deck from before a content change), else the starting deck; the saved hero when it is still
## open, else empty so the run uses its default; and the saved levels. One read for `Game`.
func loadout() -> Dictionary:
	var reg: DataRegistry = Sim.catalog()
	var out := {"deck": [], "hero": &"", "hero_level": 1, "levels": {}, "owned": []}
	if profile == null or reg == null:
		return out
	if not profile.deck.is_empty() and Loadout.check_deck(profile.deck, reg, profile.cleared_tier).is_empty():
		out["deck"] = profile.deck.duplicate()
	if profile.hero != &"" and Loadout.check_hero(profile.hero, reg, profile.cleared_tier).is_empty():
		out["hero"] = profile.hero
		out["hero_level"] = profile.level_of(profile.hero)
	out["levels"] = profile.levels.duplicate()
	out["owned"] = Loadout.owned_ids(reg, profile.cleared_tier)
	return out


## Level `id` up one step. Returns the reasons it was refused (`Leveling.check`), or an empty
## array when it was paid for and saved. A refusal takes nothing.
func level_up(id: StringName) -> Array[Dictionary]:
	var reg: DataRegistry = Sim.catalog()
	if profile == null or reg == null:
		return []
	var reasons := Leveling.check(profile, id, reg)
	if not reasons.is_empty():
		return reasons
	var price := Leveling.cost(reg.balance, Leveling.def_of(reg, id), profile.level_of(id))
	if profile.level_up(id, int(price["gold"]), int(price["copies"])):
		save_profile()
		profile_changed.emit()
	return reasons
