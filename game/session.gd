class_name Session
extends RefCounted
## What the player chose in the hub, and the way between the hub and a fight. Static: it survives scene changes.
## The hub writes these and calls `start()`; the duel reads them in `_ready` and calls `to_hub()` when it is left.

const HUB := "res://hub/hub.tscn"
const DUEL := "res://grid/grid_duel.tscn"

## The two ways to fight.
##   "rounds": cut by cut. A wound stops the fight for a moment; three wounds lose a round, three rounds win.
##   "health": one continuous fight. Every hit takes health; the fight goes on until one bar is empty.
const MODES := ["rounds", "health"]
const MODE_NAMES := {"rounds": "CUT BY CUT", "health": "LAST STAND"}
const MODE_BLURB := {
	"rounds": "Three wounds lose a round. Three rounds win the duel.",
	"health": "One unbroken fight. Every cut costs health until one of you falls.",
}

static var mode := "rounds"
static var level := 0              # the rival: 0 novice, 1 adept, 2 master
static var practice := false       # no bout: free practice against a dummy
static var from_hub := false       # true when the fight was started from the hub (so leaving it returns there)
static var last_result := {}       # filled by the duel when a match ends: {"mode", "won", "level", "detail"}


static func start(tree: SceneTree, new_mode: String, new_level: int, is_practice := false) -> void:
	mode = new_mode if new_mode in MODES else "rounds"
	level = clampi(new_level, 0, 2)
	practice = is_practice
	from_hub = true
	tree.change_scene_to_file(DUEL)


static func to_hub(tree: SceneTree) -> void:
	from_hub = false
	tree.paused = false
	Engine.time_scale = 1.0
	tree.change_scene_to_file(HUB)
