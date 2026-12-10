class_name Bout
extends RefCounted
## The bout: wounds lose a round, rounds win the match (docs/design/spec_match_structure.md).
## No engine nodes. grid_duel.gd owns one, feeds it the fight's dt and the wounds, and reads `events`.
##
##   INTRO --> FIGHT --wound--> BREAK --> FIGHT
##               +--third wound, or time out--> ROUND_END --> INTRO (next round) | MATCH_END --confirm--> INTRO
##
## Two ways to fight (the names are Session.MODES, game/session.gd); `mode` is given to _init:
##   "rounds"  the bout above, cut by cut.
##   "health"  LAST STAND: one continuous fight, no clock and no break. Each fighter has HEALTH; every hit that lands
##             takes DAMAGE by its kind (a touch too), staggers the victim for STAGGER and is followed by MERCY, in which
##             that fighter cannot be hit again. A guard that breaks (posture empty) opens its owner for the time the
##             duel names: the next hit landed in that opening does BREAK_MULT times its damage. The fight ends when a
##             bar is empty:  INTRO --> FIGHT --a bar is empty--> MATCH_END --confirm--> INTRO

enum { INTRO, FIGHT, BREAK, ROUND_END, MATCH_END }
const PHASE_NAMES := ["INTRO", "FIGHT", "BREAK", "ROUND_END", "MATCH_END"]
const WOUNDS_TO_LOSE := 3
const HEAVY_WOUNDS := 2        # a heavy cut counts as two wounds
const ROUNDS_TO_WIN := 3
const ROUND_TIME := 60.0       # counts only during FIGHT
const INTRO_TIME := 1.6
const BREAK_TIME := 1.1
const ROUND_END_TIME := 2.4
const START_GAP := 3.2
const EDGE_MARGIN := 0.6
const POSTURE_FLOOR := 0.5
const POSTURE_EDGE := 0.1      # time out, level on wounds: this much more posture wins
const SUDDEN_TIME := 30.0      # sudden death lasts this long, then the fighter nearer the centre wins
const ARENA := GridSwordsman.ARENA
# --- the health mode
const HEALTH := 100.0
const DAMAGE := {"touch": 5.0, "cut": 25.0, "heavy": 40.0, "thrust": 12.0}
const BREAK_MULT := 1.5        # the next hit landed while a broken guard stands open
const STAGGER := {"touch": 0.18, "cut": 0.35, "heavy": 0.60, "thrust": 0.40}     # the victim can do nothing for this long
                               # (a touch: a stumble of that length: slowed and the grip shaken, but the sword stays in hand)
const MERCY := 0.10            # ... and cannot be hit again until this long after it (a guard thrown up as the stagger ends holds)
const KNOCK := {"touch": 2.0, "cut": 5.5, "heavy": 8.5, "thrust": 6.5}           # m/s away from the attacker: a tenth of it in metres
const TOUCH_POSTURE := 0.10    # a touch knocks this much off the victim's posture
const END_BEAT := 1.2          # the last blow is watched for this long before the end screen comes up

var phase := INTRO
var t := 0.0                   # seconds in the current phase
var clock := ROUND_TIME
var round_no := 1
var rounds: Array[int] = [0, 0]      # rounds won
var wounds: Array[int] = [0, 0]      # wounds taken this round
var sudden := false
var sudden_t := 0.0
var winner := -1               # the match's winner, once MATCH_END
var last_round := -1           # winner of the round just ended (-1 drawn)
var ignored := 0               # wound() calls outside FIGHT (should stay 0 in a real fight: blades are dead)
## round_start {round}, begin, wound {victim, heavy, wounds}, break_end {victims}, sudden,
## round_end {winner, why: wounds|time|posture|position|draw}, match_end {winner}
## health mode: round_start {round: 1}, begin, hit {victim, kind, damage, broken, health}, match_end {winner (-1: both fell)}
var events: Array[Dictionary] = []
var mode := "rounds"
var health: Array[float] = [HEALTH, HEALTH]
var hits: Array[int] = [0, 0]              # hits taken (touches included)
var open_t: Array[float] = [0.0, 0.0]      # the guard is broken and stands open for this long yet
var mercy_t: Array[float] = [0.0, 0.0]     # just hit: cannot be hit again for this long
var fight_time := 0.0                      # seconds of FIGHT so far (the health mode has no clock; this only counts up)

var _fresh := false            # a wound was recorded since the last step: same-tick wounds still count
var _hit: Array[bool] = [false, false]
var _victims: Array[int] = []


func _init(game := "rounds") -> void:
	mode = "health" if game == "health" else "rounds"
	_start_round()


func is_health() -> bool:
	return mode == "health"


func _start_round() -> void:
	phase = INTRO
	t = 0.0
	clock = ROUND_TIME
	wounds = [0, 0]
	sudden = false
	sudden_t = 0.0
	_fresh = false
	_hit = [false, false]
	_victims = []
	health = [HEALTH, HEALTH]
	hits = [0, 0]
	open_t = [0.0, 0.0]
	mercy_t = [0.0, 0.0]
	fight_time = 0.0
	events.append({"type": "round_start", "round": round_no})


## Advance by the fight's dt (zero while paused or in hit-stop: then nothing happens).
func step(dt: float, posture: Array[float], pos: Array[Vector3]) -> void:
	if dt <= 0.0:
		return
	if mode == "health":
		_step_health(dt)
		return
	if _fresh:
		# the wound(s) of this tick are settled first, then the clock
		_fresh = false
		var out0 := wounds[0] >= WOUNDS_TO_LOSE or (sudden and _hit[0])
		var out1 := wounds[1] >= WOUNDS_TO_LOSE or (sudden and _hit[1])
		_hit = [false, false]
		if out0 and out1:
			_end_round(-1, "draw")
		elif out0:
			_end_round(1, "wounds")
		elif out1:
			_end_round(0, "wounds")
		return
	t += dt
	match phase:
		INTRO:
			if t >= INTRO_TIME:
				phase = FIGHT
				t = 0.0
				events.append({"type": "begin"})
		FIGHT:
			if sudden:
				sudden_t += dt
				if sudden_t >= SUDDEN_TIME:
					var d0 := Vector2(pos[0].x, pos[0].z).length()
					var d1 := Vector2(pos[1].x, pos[1].z).length()
					if is_equal_approx(d0, d1):
						_end_round(-1, "draw")
					else:
						_end_round(0 if d0 < d1 else 1, "position")
			else:
				clock = maxf(0.0, clock - dt)
				if clock <= 0.0:
					if wounds[0] != wounds[1]:
						_end_round(0 if wounds[0] < wounds[1] else 1, "time")
					elif absf(posture[0] - posture[1]) >= POSTURE_EDGE - 0.00001:
						_end_round(0 if posture[0] > posture[1] else 1, "posture")
					else:
						sudden = true
						sudden_t = 0.0
						events.append({"type": "sudden"})
		BREAK:
			if t >= BREAK_TIME:
				phase = FIGHT
				t = 0.0
				events.append({"type": "break_end", "victims": _victims.duplicate()})
		ROUND_END:
			if t >= ROUND_END_TIME:
				if last_round >= 0 and rounds[last_round] >= ROUNDS_TO_WIN:
					phase = MATCH_END
					t = 0.0
					winner = last_round
					events.append({"type": "match_end", "winner": winner})
				else:
					if last_round >= 0:
						round_no += 1      # a drawn round is replayed under the same number
					_start_round()


## The health mode: no clock, no break. A bar emptied this tick ends the fight (both: nobody wins).
func _step_health(dt: float) -> void:
	if _fresh:
		_fresh = false
		var out0 := health[0] <= 0.0
		var out1 := health[1] <= 0.0
		if out0 or out1:
			phase = MATCH_END
			t = 0.0
			winner = -1 if (out0 and out1) else (1 if out0 else 0)
			last_round = winner
			events.append({"type": "match_end", "winner": winner})
			return
	t += dt
	match phase:
		INTRO:
			if t >= INTRO_TIME:
				phase = FIGHT
				t = 0.0
				events.append({"type": "begin"})
		FIGHT:
			fight_time += dt
			for k in 2:
				open_t[k] = maxf(0.0, open_t[k] - dt)
				mercy_t[k] = maxf(0.0, mercy_t[k] - dt)


## Health mode: a blow of this kind ("touch", "cut", "heavy", "thrust") landed on `victim`. Returns what it did:
## {damage, broken (it found a broken guard: BREAK_MULT), health, stagger}; empty if it did nothing (outside FIGHT, or
## the victim was hit a moment ago and cannot be hit again yet).
func hit(victim: int, kind: String) -> Dictionary:
	if mode != "health" or phase != FIGHT:
		ignored += 1
		return {}
	if mercy_t[victim] > 0.0:
		return {}
	var broken := open_t[victim] > 0.0
	var damage: float = float(DAMAGE[kind]) * (BREAK_MULT if broken else 1.0)
	open_t[victim] = 0.0           # the opening is used up by the first hit that finds it
	health[victim] = maxf(0.0, health[victim] - damage)
	hits[victim] += 1
	if kind != "touch":
		wounds[victim] += 1        # (uncapped here: only a count of the real cuts taken)
	mercy_t[victim] = float(STAGGER[kind]) + MERCY
	_fresh = true
	var out := {"type": "hit", "victim": victim, "kind": kind, "damage": damage, "broken": broken, "health": health[victim], "stagger": float(STAGGER[kind])}
	events.append(out)
	return out


## Health mode: `victim`'s posture ran out and the guard broke; it stands open for `seconds`.
func guard_broken(victim: int, seconds: float) -> void:
	if mode == "health" and phase == FIGHT:
		open_t[victim] = seconds


func can_be_hit(victim: int) -> bool:
	return mode != "health" or mercy_t[victim] <= 0.0


## The end screen may come up (the health mode holds it back for a moment after the last blow).
func end_shown() -> bool:
	return phase == MATCH_END and (mode != "health" or t >= END_BEAT)


## One line for the end screen and for Session.last_result["detail"].
func detail() -> String:
	if mode == "health":
		if winner < 0:
			return "both fell"
		return "%d health left" % int(ceil(health[winner]))
	return "%d - %d" % [rounds[0], rounds[1]]


func _end_round(who_won: int, why: String) -> void:
	phase = ROUND_END
	t = 0.0
	last_round = who_won
	if who_won >= 0:
		rounds[who_won] += 1
	events.append({"type": "round_end", "winner": who_won, "why": why})


## A cut of wounding power landed on `victim`. Ignored outside FIGHT, except for the other fighter's
## wound in the very same tick (both count).
func wound(victim: int, heavy: bool) -> void:
	if mode == "health":
		ignored += 1               # the health mode is fed through hit()
		return
	if phase == FIGHT:
		phase = BREAK
		t = 0.0
		_fresh = true
		_victims = []
	elif not _fresh:
		ignored += 1
		return
	wounds[victim] = mini(WOUNDS_TO_LOSE, wounds[victim] + (HEAVY_WOUNDS if heavy else 1))
	_hit[victim] = true
	_victims.append(victim)
	events.append({"type": "wound", "victim": victim, "heavy": heavy, "wounds": wounds[victim]})


func blades_live() -> bool:
	return phase == FIGHT


## "cursor", "ward", "move" (also dash and jump), "cut", "thrust".
func may(action: String) -> bool:
	if action == "cursor":
		return true
	if action == "ward":
		return phase == INTRO or phase == FIGHT
	return phase == FIGHT


## From MATCH_END: play again.
func confirm() -> void:
	if phase == MATCH_END:
		restart()


## Round 1, scores cleared (R, a change of opponent, confirm).
func restart() -> void:
	rounds = [0, 0]
	round_no = 1
	winner = -1
	last_round = -1
	_start_round()


func clock_text() -> String:
	var s := int(ceil(clock))
	return "%d:%02d" % [s / 60, s % 60]


## Where the two stand after a wound: START_GAP apart on the line they were on, about their midpoint,
## pulled in so that neither is nearer than EDGE_MARGIN to the arena limit.
static func restart_positions(p0: Vector3, p1: Vector3) -> Array[Vector3]:
	var mid := (p0 + p1) * 0.5
	mid.y = 0.0
	var axis := p1 - p0
	axis.y = 0.0
	axis = axis.normalized() if axis.length() >= 0.01 else Vector3(0, 0, -1)
	var limit := ARENA - EDGE_MARGIN - START_GAP * 0.5
	if mid.length() > limit:
		mid = mid.normalized() * limit
	return [mid - axis * START_GAP * 0.5, mid + axis * START_GAP * 0.5]
