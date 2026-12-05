class_name AudioDef
extends ContentDef
## The audio map (T7.2): what each game event sounds like, how loud, how often, and the bus
## levels the prototype mixes at.
##
## One resource, `data/audio/sfx_map.tres`, because there is one mixer. Nothing in `Sfx`
## names a file or a level: the sound for an event, its gain, its minimum gap between two
## plays and the music for a context all come from here, so a sound is tuned by editing data
## (agents.md 1.1) and a new one needs no code.
##
## The levels are the prototype's own (`src/audio.ts`): `master_gain` is its `out.gain`, the
## one knob the mute button moves; `sfx_gain` is `sfxVolume`, the effects fader under it; and
## `music_gain` is `music.ts`'s `VOLUME`, which goes to the same `out` node. `Sfx` turns each
## into a bus level, which is how the port keeps the prototype's balance without copying a
## number into a script.
##
## `cues` is keyed by sound id: the id a simulation event names, or the id a screen asks for.
## Each row is `{file, gain, gap}`: the WAV under `res://assets/audio/sfx/`, the gain the
## prototype played that sound at, and the minimum time between two plays (the prototype's
## `MIN_GAP`, which is what keeps thirty towers from clipping). A row with no gap may repeat
## as fast as the voice pool allows. A row may also carry `priority`, which lets it take the
## quietest voice when all of them are busy: the front end's sounds are the ones that may, so a
## card offer or a button is never silent because a wave is loud.
##
## `events` maps a structured simulation event type to a sound id, for the events that carry
## no sound name of their own (`boom`, `enemy_died`, `built`, ...). A `sfx` event already
## carries its sound id and is looked up in `cues` directly.
##
## `music` is keyed by context (`menu`, `run`, `boss`): the OGG under
## `res://assets/audio/music/` and its gain relative to `music_gain`.
##
## `ui_press` is the cue a button plays when nothing more specific is said about it. It is a
## row here rather than a name in `Sfx` for the same reason every other sound is: a button's
## sound is a decision about the game, not about the code.

## The prototype's `out.gain`: the overall output the mute button takes to zero.
@export var master_gain: float = 0.5
## The effects fader, the prototype's `sfxVolume`.
@export var sfx_gain: float = 1.0
## The music level, the prototype's `VOLUME`.
@export var music_gain: float = 0.42
## Simultaneous voices. The prototype's `MAX_VOICES`, and ARCHITECTURE 12's audio budget.
@export var max_voices: int = 14
## How far a world sound carries, in tiles (the prototype's `HEAR_RANGE`). Past it, silence.
@export var hear_range: float = 14.0
## Sound id -> {file: String, gain: float, gap: float}.
@export var cues: Dictionary = {}
## Event type -> sound id, for the events with no name of their own.
@export var events: Dictionary = {}
## Context -> {file: String, gain: float}.
@export var music: Dictionary = {}
## Sound id -> music context, for a sound that changes the track (the boss arrival, an end
## screen). Empty for a sound that leaves the music alone.
@export var music_cues: Dictionary = {}
## The cue every button plays unless the map names a different one for it.
@export var ui_press: StringName = &"ui_tap"
## How far a play may be detuned, in semitones either way. The prototype got its variation from
## five recorded takes of every sound; the port has one take and moves it, which is the same
## thing to a player and 40 files cheaper. A cue may override it with its own `pitch`.
@export var pitch_variation: float = 0.35
## How far a play's level may move, in decibels either way. A cue may override it with `db`.
@export var gain_variation_db: float = 1.5
## Button node name -> cue, for a button that is not a tap: the chest opening is the one moment
## on a screen that is not a press. A button the map does not name plays `ui_press`, so a
## screen that is rebuilt with different names loses the special sound and keeps the tap.
@export var button_cues: Dictionary = {}
## Run outcome (`win`, `loss`) -> the stinger that ends it. The music is out from under the
## stinger and the lobby bed returns when it has finished.
@export var outcome_cues: Dictionary = {}
## How long the lobby bed takes to fade in when it comes back after a stinger, in seconds.
@export var music_fade_seconds: float = 0.8


## The cue row for a sound id, or an empty dictionary.
func cue(sound_id: StringName) -> Dictionary:
	return cues.get(sound_id, {})


## The sound id a structured event type plays, or `&""`.
func sound_for(event_type: StringName) -> StringName:
	return events.get(event_type, &"")


## The music context a sound switches to, or `&""`.
func music_for(sound_id: StringName) -> StringName:
	return music_cues.get(sound_id, &"")


## The music row for a context, or an empty dictionary.
func track(context: StringName) -> Dictionary:
	return music.get(context, {})


## The cue a button plays, by the name it carries in the tree.
func cue_for_button(button_name: StringName) -> StringName:
	return button_cues.get(button_name, ui_press)


## The stinger a run's outcome plays, or `&""`.
func outcome_cue(outcome: StringName) -> StringName:
	return outcome_cues.get(outcome, &"")
