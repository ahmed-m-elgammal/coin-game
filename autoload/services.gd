## Services: the only autoload that talks to the outside world.
##
## Owns the profile save, settings, the leaderboard and telemetry, so no other module
## needs to know about user://, ConfigFile or HTTPRequest.
##
## Stub. Profile save is T13.1, settings T7.3, leaderboard and telemetry T16.6. Until
## then nothing is persisted and no request is made.
extends Node
