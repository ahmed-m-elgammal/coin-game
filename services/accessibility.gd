class_name Accessibility
extends RefCounted
## The two accessibility switches the run's effects read: camera shake and flashing hits.
##
## This is one global, static state, set by `Services` from the saved settings and read by
## whatever draws shake or a white flash. The run never reads the settings screen or the
## settings file, so there is one place that decides and one value to read. Both default to
## on (the effect plays); the player turns an effect off in settings.
##
## Usage in the run: multiply a shake amount by `shake_scale()` (0.0 when off, 1.0 when on),
## and skip or zero a flash when `flash_scale()` is 0.0.

static var shake_on: bool = true
static var flashing_on: bool = true


## 1.0 when camera shake is on, 0.0 when it is off.
static func shake_scale() -> float:
	return 1.0 if shake_on else 0.0


## 1.0 when flashing hits are on, 0.0 when they are off.
static func flash_scale() -> float:
	return 1.0 if flashing_on else 0.0
