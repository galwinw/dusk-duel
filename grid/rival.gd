extends RefCounted
## The rival: an opponent that plays through the same input struct as the player
## (docs/design/spec_rival_ai.md). It only ever writes a GridSwordsman.Inp.
##
##   senses (the other fighter, seen late) -> read (where a cut would come from) -> plan (one intent) -> hand (Inp)
##
## What it may know: its own fighter in full; the other fighter only through a buffer of snapshots, read
## `lag` seconds late (redrawn per stimulus, never under 0.18 s); the fight's banner events (heard(), also late).
## Difficulty is reaction, hand speed, misreads, memory, and how long and from how far an attack is shown.
## Never damage or speed of the sword.
##
## Guarding: `cover` (ward the side the seen stance threatens, at its likely height), `yield` (low posture: stand
## further off). Attacking: a cut along a line, straight from the ward ("direct") or after moving the sword
## ("shift": in plain sight as a stance, or slid there under the ward), a `feint` and then the real cut, a
## `thrust`, the `answer` after its own clean block, the `punish` of an open opponent, the `beat` of a loose sword,
## and (adept, master) the `flow`: when its cut is blocked, one follow-up on another line from where that cut was going.
##
## The combat feel rules of 2026-12-04 apply to it as to anyone (it only writes an Inp): a cut out of its ward would start
## 0.20 s late, but every attack it shows stands with the ward down for at least that long, so only the unshown punish
## after its own parry leaves the ward at once, inside the earned-counter window. Seeing a cut come while its own attack
## is still on show, adept and master give the attack up and guard (the novice does not).
##
## Fair to a person (the tuning pass of 2026-12-02; every one of these is measured by --ai-test, from the fight
## itself and not from the numbers below):
##   the tell   every attack is shown first: the sword goes to the stance the cut starts from, the ward comes down, and
##              it stands there. From the sword's first move toward that stance to the cut landing at least `tell`
##              seconds pass, and from the ward coming down at least `settle`. The one exception is the punish of a
##              sword it knows to be knocked open (the opponent can do nothing anyway).
##   the grace  no attack begins for `grace` seconds after a round starts or the fight resumes after a wound.
##   the lull   after its own cut the ward stays down until `recover` seconds after the strike ended, and after a cut
##              that was blocked until `stopped` seconds after the block: the blocker's earned counter can be taken.
##   slips      now and then it does not follow a change of stance (`slip`): its ward is on the wrong side, in plain sight.
##
## The health mode (`health_mode`, set by the duel; Bout.mode "health"): one continuous fight, so there is no break to
## wait for and the grace is spent once, at the start. What changes here, and only there:
##   the respite  after a blow of its own lands (the other is knocked back and staggered, and the fight goes on) it begins
##                no new attack for `RESPITE` seconds, and every attack after that is shown as ever: the person hit has time
##                to get the guard back up. Measured by --ai-test --game=health (hit to the rival's next launch).
##   touches      count: one of its own is a small success, one taken a small failure (they do damage in this mode).
##   the guard    comes straight back after a blow of its own that landed (the lull stays after one that was blocked or missed).

const W := preload("res://grid/grid_swordsman.gd")
const LEVEL_NAMES := ["NOVICE", "ADEPT", "MASTER"]
const LEVELS := [
	# react: mean, sd (s).  hand / flick: cursor speed for stances and for the cut (cells/s).  misread: chance of
	# guarding the second most likely height.  learn: weight of one seen cut in the height habit (0 = no memory).
	# think: seconds of guarding between attacks.  slide: chance of moving the sword under the ward before a cut
	# (covered on the way; the ward then comes down for the tell) instead of taking the stance in plain sight.  ahead: answers on seeing the wind-up
	# rather than after the block (faster, and it buys feints).  feint: share of planned attacks that open with one.
	# tell: the least time from the sword first moving toward the attack stance (or, if it is there already, from the ward
	# coming down) to the cut landing.  settle: the least time from the ward down in that stance to the cut landing (the
	# novice gets no credit for the sword's travel: its whole tell is the settle).  grace: no attack for this
	# long after a restart.  recover: the ward stays down this long after its own strike ends.  slip: chance of not
	# following a change of stance (for `SLIP_TIME`).  relook: re-chooses the line against the ward at the last moment
	# (the novice commits to the line it first thought of).  heed: takes a stance shown to it for a coming cut and guards
	# (the novice does not: it starts its own attack into yours).  stand: how far off it stands while the stance is on show
	# (the novice nearer than the master, who shows it from outside the other's stepping reach), launch: from where the cut
	# then goes, stepping in.  flow: chance of a follow-up cut when its cut is blocked.  flow_tell: the least time from
	# that block to the follow-up landing.  stopped: after its own cut is blocked the ward stays down this long from
	# the block (the blocker's earned counter has to be there to be taken; tuned on the human proxy, 2026-12-04).
	{"react": 0.30, "react_sd": 0.05, "hand": 7.0, "flick": 10.0, "misread": 0.45, "learn": 0.0, "think": [2.0, 3.4],
		"slide": 0.2, "ahead": 0.0, "feint": 0.0, "wild": 0.30, "rate": 0.0, "flow": 0.0, "flow_tell": 9.0, "stopped": 0.60,
		"tell": 0.85, "grace": 2.5, "settle": 0.85, "recover": 0.60, "slip": 0.10, "relook": false, "stand": 2.3, "launch": 1.9, "heed": false},
	{"react": 0.24, "react_sd": 0.04, "hand": 8.0, "flick": 14.0, "misread": 0.15, "learn": 1.0, "think": [1.3, 2.3],
		"slide": 0.6, "ahead": 0.6, "feint": 0.14, "wild": 0.12, "rate": 0.25, "flow": 0.35, "flow_tell": 0.60, "stopped": 0.47,
		"tell": 0.60, "grace": 1.8, "settle": 0.48, "recover": 0.45, "slip": 0.04, "relook": true, "stand": 2.45, "launch": 2.1, "heed": true},
	{"react": 0.20, "react_sd": 0.03, "hand": 9.0, "flick": 18.0, "misread": 0.05, "learn": 2.0, "think": [0.8, 1.5],
		"slide": 0.9, "ahead": 0.9, "feint": 0.20, "wild": 0.12, "rate": 0.4, "flow": 0.6, "flow_tell": 0.45, "stopped": 0.53,
		"tell": 0.42, "grace": 1.2, "settle": 0.34, "recover": 0.35, "slip": 0.02, "relook": true, "stand": 2.5, "launch": 2.2, "heed": true},
]
const CUT_LEAD := 0.15         # a cut lands no sooner than this after it is launched (wind-up, then the strike reaching the guard) ...
const THRUST_LEAD := 0.04      # ... and a thrust this soon; the shown time makes up the rest of the tell
const AFTER_FEINT := 0.12      # the real cut after a feint comes from the stance already shown: this much longer, and the grip back
const SHOW_FROM := 0.4         # the ward comes down once it is this near to where it means to stand
const WALK := 2.6              # m/s, about: what closing the last of the distance is reckoned at
const SLIP_TIME := [0.7, 1.4]  # how long a missed change of stance goes unnoticed
const HEED := 1.3              # a stance shown with the ward down is taken for a coming cut for this long: guard, do not start one of its own
const THREAT := 2.7            # ... if it is shown from this near
const QUICK := 0.22            # a punish is only thrown unshown if it can land this long before the opening closes
const POINT_NEAR := 2.7        # a sword on the centre line this near can thrust before a shown stance has cut
const POINT_HEED := [0.5, 1.0, 1.0]   # by level: how often it thinks of that
const PARRY := [0.0, 0.45, 0.8]       # by level: how often a cut seen coming in time (a slow one: out of a ward) is met with the parry key
const PUSH := [0.0, 0.5, 0.85]        # ... and how often its push is given a direction (else it goes straight back)
const PUSH_LAG := [0.22, 0.10, 0.04]  # ... and how soon after its own push the counter starts
const OPEN_FOR := {"push": 0.5, "ward broken": 0.75, "beat a loose ward": 0.5, "beat a loose sword": 0.55,
	"turned a weak cut": 0.45}     # (the last one only happens in the health mode: GridDuel.WEAK_OPEN)
const FLOOR := 0.18            # no reaction is faster than this
const SEEN := 0.45             # a sword on its way to another stance is taken to be going there once it is this near to it (cells)
const NEAR := 1.9              # guarding: outside the other's standing reach (1.6 m) ...
const FAR := 2.2               # ... and inside its own stepping reach (2.4 m)
const LAUNCH := 1.65           # a thrust goes from here; an answer, already close, is shown from no further off than it stands
const REACH := 2.3             # an opening further off than this is not worth a cut
const TOO_NEAR := 1.25
const OUT := 2.5               # out of their stepping reach
const FEINT_FROM := 2.3        # a feint is shown from further off: its step carries it in
const EDGE := 5.6              # this far from the centre it stops backing up and circles
const KINDS := ["direct", "shift", "feint", "thrust", "answer", "punish", "beat", "flow"]
const RESPITE := [1.2, 0.8, 0.5]      # health mode, by level: after its own blow lands, no new attack begins for this long
const RUN_SEEN := 1.2          # health mode: two of their strikes seen less than this apart belong to one run of cuts

var edge := EDGE                # (the yard is wider: set by it)
var idx := 1                   # which fighter it plays (only used to sort out heard events)
var level := 1
var cfg: Dictionary
var rng := RandomNumberGenerator.new()
var health_mode := false       # the duel is the continuous health fight (set by GridDuel._start)

# senses
var _now := 0.0
var _buf: Array = []           # snapshots of the other fighter, oldest first
var _stims: Array = []         # [time it happened, time it is noticed, lag]
var _lag := 0.24
var _view_t := -1.0
var _view: Dictionary = {}
var _raw_stance := Vector2i.ZERO
var _raw_mode := -1
var _seen_cut := false         # the cut now in view has been counted
var _seen_wind := false        # the wind-up now in view has been reacted to
var _foe_shown := Vector2i(9, 9)       # the stance now in view with the ward down ...
var _foe_shown_at := -9.0      # ... and since when
var _foe_struck_at := -9.0     # when their own strike was last in view
var _heard: Array = []         # [due, mine, what, when]
var _inbox: Array = []         # [mine, what] of the tick just played, not yet taken in

# read
var _habit := {}               # start cell -> [low, mid, high] weights of where its cuts arrived
var _h_cell := Vector2i(9, 9)
var _h_pick := 0
var _foe_feints: Array = []    # the other's last attacks: true = feint
var _follow := 0.5             # how often their ward was on my side by the time my cut left
var _parried := 0.0            # decaying count of my cuts they parried (feints answer that)

# plan
var intent := "guard"
var kind := ""
var _phase := 0
var _phase_t := 0.0
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _thrust := false
var _feint := false
var _slide := false
var _began := false
var _think := 1.0
var _hold_off := 0.0           # no attack for this long (knocked open)
var _grace := 0.0              # no attack for this long (the round has just started, or resumed after a wound)
var _stood := false            # it has stepped out to where the stance will be shown
var _showing := false          # the ward is down and the attack stance is on show
var _went_at := -1.0           # when the sword set off for the attack stance (-1: not yet)
var _near_at := -1.0           # ... when it got there ...
var _travel := 0.0             # ... and how long it was on its way, in plain sight
var _shown := 0.0              # for how long it has stood there, settled, in plain sight
var _after_feint := false      # the cut being prepared follows a feint from the same stance
var _quick := false            # a punish thrown without showing it: only at a sword known to be knocked open
var _open_until := -9.0        # ... which, by the rules, stays open until then
var _down_until := -9.0        # after its own strike the ward stays down until then
var _ahead_at := -9.0          # it saw a wind-up and means to answer the moment it blocks (or by then, block or not)
var _slip_until := -9.0        # a change of stance it has not noticed yet
var _slip_cell := Vector2.ZERO
var _last_st := Vector2i(9, 9)
var _was_fight := false
var _side := 1.0
var _cover := Vector2.ZERO
var _rule := 1
var _gap := 3.0
var _my_cell := Vector2i.ZERO
var _arrived := -9.0           # when my sword last changed cell
var _blocked_at := -9.0        # when my ward last took a cut cleanly
var _block_bad := -9.0         # ... or badly (off height, parried, wounded)
var _recent: Array = []        # start cells of my last three attacks
var _value := {}
var _last_kind := ""
var _last_at := -9.0
var _last_to := Vector2.ZERO   # where my last cut was going
var _flow_from := -9.0         # my cut was blocked then, and a follow-up is meant
var _stopped_at := -9.0        # when my own cut was last blocked
var _landed_at := -9.0         # health mode: when my own blow last landed
var _foe_run := 0              # health mode: their cuts seen in a row with no second of rest between (the third on can only touch)
var _foe_cut_at := -9.0        # ... and when the last of them was seen to strike
var _stay := Vector2.ZERO      # the ward is held in this cell (it already stops the cut that is coming) ...
var _stay_until := -9.0        # ... until then
var _closing := 0.0            # m/s the other fighter is coming at me (in plain sight, like the distance)
var _point_seen := false       # this attack has had its look at the point on the centre line ...
var _covered := false          # ... and is made from under the ward
var _parry_seen := false       # the blow now in view has had its parry decided

# for the tests
var audit_min := 9.0           # the youngest piece of news about the other fighter it ever acted on
var audit_n := 0
var used := {}                 # attacks begun, by kind
var trace: Array = []          # [time, text] when `tracing`
var tracing := false


func _init(fighter: int, lvl: int, seed_value: int) -> void:
	idx = fighter
	level = clampi(lvl, 0, LEVELS.size() - 1)
	cfg = LEVELS[level]
	rng.seed = seed_value
	_lag = cfg["react"]
	for k: String in KINDS:
		_value[k] = 0.3
		used[k] = 0
	_side = 1.0 if rng.randf() < 0.5 else -1.0


func level_name() -> String:
	return LEVEL_NAMES[level]


# ---------------------------------------------------------------- the one entry point

## Fill `x` for this tick. `fight` is false outside the bout's FIGHT phase (then only the cursor and the ward live).
func think(me: GridSwordsman, foe: GridSwordsman, x: W.Inp, dt: float, rule: int, fight: bool) -> void:
	_take_in()          # what the last tick's blades met (before the clock moves: as if heard then)
	_now += dt
	_rule = rule
	if me.cell != _my_cell:
		_my_cell = me.cell
		_arrived = _now
	x.move = Vector2.ZERO
	x.stroke = Vector2.ZERO
	x.cut = false
	x.ward = false
	x.thrust = false
	x.parry = false
	_sense(foe)
	_hold_off = maxf(0.0, _hold_off - dt)
	_grace = maxf(0.0, _grace - dt)
	_parried = maxf(0.0, _parried - 0.05 * dt)
	var gap3 := foe.pos - me.pos       # the distance between the two is in plain sight of both
	gap3.y = 0.0
	var gap := gap3.length()
	_gap = gap
	_closing = -Vector3(foe.vel.x, 0.0, foe.vel.z).dot(gap3.normalized()) if gap > 0.01 else 0.0
	if not fight:
		# between exchanges: stand guard against the stance in view (the ward itself is up only where the bout allows
		# it, but the sword is already where it will be needed: nobody is cut in the first second for standing wrong)
		if _was_fight:
			_was_fight = false
			_drop("guard")
			_heard.clear()
		_cover = _cover_cell(rule)
		x.ward = true
		_hand(x, me, _cover, cfg["hand"], dt)
		return
	if not _was_fight:
		_was_fight = true
		_drop("guard")
		_think = rng.randf_range(float(cfg["think"][0]) * 0.6, cfg["think"][1])
		_grace = float(cfg["grace"]) + rng.randf_range(0.0, 0.4)      # a restart: time to look before anything is thrown
		_down_until = -9.0
		_ahead_at = -9.0
	_cover = _cover_cell(rule)
	_hear(me, gap)
	if me.mode == W.OPEN:
		# knocked open mid-intent: drop it; no attack for a moment after
		if intent != "guard":
			_drop("guard")
		_hold_off = 0.4
		x.ward = true
		_hand(x, me, _cover, cfg["hand"], dt)
		_space(x, me, gap, true)
		return
	if intent != "attack" and _flow_from > 0.0:
		# my cut was blocked: one more, on another line, from where it was going (if the sword can still do it)
		if me.chain == 1 and me.mode in [W.REST, W.READY] and me.chain_t < W.FLOW - 0.15 and gap < REACH and _hold_off <= 0.0:
			_begin({"from": me.prev_cell, "to": me.prev_cell, "thrust": false}, "flow", false, false)
		_flow_from = -9.0
	if intent == "attack":
		_attack(me, x, dt, gap, rule)
	else:
		_guard(me, x, dt, gap, rule)


## Its parry caught a blow: which way to push their sword (own grid; zero = no direction: straight back along `back`).
## One cell that way must exist; never the straight-back line itself (that is what no choice gives).
func push_dir(me: GridSwordsman, _foe: GridSwordsman, _thrust: bool, back: Vector2) -> Vector2:
	if rng.randf() >= float(PUSH[level]):
		return Vector2.ZERO
	var options: Array = []
	for gy in [1, 0, -1]:
		for gx in [-1, 0, 1]:
			var d := Vector2(gx, gy)
			if d == Vector2.ZERO or absi(me.cell.x + gx) > 1 or absi(me.cell.y + gy) > 1:
				continue
			if back != Vector2.ZERO and d.normalized().dot(back.normalized()) > 0.8:
				continue
			options.append(d.normalized())
	return options[rng.randi() % options.size()] if not options.is_empty() else Vector2.ZERO


## A banner event of the fight (GridDuel._note): `mine` if this fighter is the one it is credited to.
## Kept until the next think and taken in there in a fixed order: two events of one tick used to be taken in the order
## the duel named them (fighter 0's first), so the two rivals drew their reaction times differently and a mirror bout
## was, once in eighty, not its mirror image (found by --ai-test --fair, 2026-12-04).
func heard(mine: bool, what: String) -> void:
	_inbox.append([mine, what])


func _take_in() -> void:
	if _inbox.is_empty():
		return
	if _inbox.size() > 1:
		_inbox.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] and not b[0]) or (a[0] == b[0] and String(a[1]) < String(b[1])))
	for ev: Array in _inbox:
		_heard_one(ev[0], ev[1])
	_inbox.clear()


func _heard_one(mine: bool, what: String) -> void:
	# bookkeeping about my own attack is immediate; anything it reacts to waits out a reaction time
	if mine:
		var r := 0.0
		if what.begins_with("cut") or what.begins_with("heavy"):
			r = 1.0
		elif what == "ward broken":
			r = 0.8
		elif what == "blocked (off height)":
			r = 0.35
		elif what == "blocked":
			r = -0.3
		elif what == "thrust turned aside":
			r = -0.3
		if what.begins_with("blocked"):
			_stopped_at = _now      # felt in the hands, at once
			_foe_run = 0            # (their block ends their run of cuts)
		if r >= 1.0 and _foe_run < 2:
			_foe_run = 0            # (hit before their run was used up: they start afresh)
		if health_mode and (r >= 1.0 or what.begins_with("touch")):
			_hold_off = maxf(_hold_off, float(RESPITE[level]))      # my blow landed and the fight goes on: let them get up
			_landed_at = _now       # ... and the guard comes straight back (see _done): the lull is owed after a strike that met nothing
			if what.begins_with("touch"):
				r = 0.25
		if r != 0.0:
			_learn(r)
			if _last_kind in ["direct", "shift", "feint", "thrust"]:
				_follow = lerpf(_follow, 0.0 if r >= 0.8 else 1.0, 0.3)
	else:
		if what == "parry":
			_learn(-0.6)
			_follow = lerpf(_follow, 1.0, 0.3)
			_parried += 1.0
		elif what == "turned a weak cut":
			_learn(-0.6)
		elif what.begins_with("cut") or what.begins_with("heavy"):
			_learn(-1.0)
		elif health_mode and what.begins_with("touch"):
			_learn(-0.3)
	var lag := _draw_lag()
	if mine and what == "push":
		lag = float(PUSH_LAG[level])       # its own parry, felt in the hands: the counter was the plan
	if not mine and what == "blocked" and _ahead_at > _now:
		lag = 0.0           # it was waiting for exactly this: its own block, felt in the hands
	_heard.append([_now + lag, mine, what, _now])
	_heard.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


# ---------------------------------------------------------------- senses

func _draw_lag() -> float:
	return maxf(FLOOR, rng.randfn(cfg["react"], cfg["react_sd"]))


func _sense(foe: GridSwordsman) -> void:
	# a stance is known once the sword is within 0.3 of a cell centre; in transit, the cell it left
	var near := Vector2i(clampi(roundi(foe.p.x), -1, 1), clampi(roundi(foe.p.y), -1, 1))
	if foe.p.distance_to(Vector2(near)) < SEEN and foe.mode != W.CUT:
		if near != _raw_stance:
			_raw_stance = near
			_stim()
	if foe.mode != _raw_mode:
		_raw_mode = foe.mode
		_stim()
	_buf.append({"t": _now, "mode": foe.mode, "stance": _raw_stance, "structure": foe.structure, "posture": foe.posture,
		"cut_from": foe.cut_from, "cut_dir": foe.cut_dir, "cut_s": foe.cut_s, "pos": foe.pos, "vel": foe.vel})
	if _buf.size() > 120:
		_buf.pop_front()
	while _stims.size() > 0 and float(_stims[0][1]) <= _now:
		_lag = _stims[0][2]
		_stims.pop_front()
	var v := _now - _lag
	if _stims.size() > 0:
		v = minf(v, float(_stims[0][0]) - 0.004)      # what has not been noticed yet is not seen
	v = maxf(v, _view_t)
	_view_t = v
	var first: float = _buf[0]["t"]
	var n := clampi(int(round((v - first) * 120.0)), 0, _buf.size() - 1)
	while n > 0 and float(_buf[n]["t"]) > v + 0.0001:
		n -= 1
	_view = _buf[n]
	# their tell: a stance held with the ward down
	var vm: int = _view["mode"]
	if vm == W.READY:
		if _foe_shown != _view["stance"]:
			_foe_shown = _view["stance"]
			_foe_shown_at = _now
	else:
		_foe_shown = Vector2i(9, 9)
		if vm in [W.CUT, W.THRUST, W.REST]:
			_foe_struck_at = _now
	# memory: where this fighter's cuts arrive, from each stance
	if int(_view["mode"]) == W.CUT:
		if float(_view["cut_s"]) > 0.0 and not _seen_cut:
			_seen_cut = true
			_foe_attack(false)
			if health_mode:
				# the rules are no secret: a third cut in a row only touches (GridSwordsman, "two cuts flow")
				_foe_run = _foe_run + 1 if _now - _foe_cut_at < RUN_SEEN else 1
				_foe_cut_at = _now
			var learn: float = cfg["learn"]
			if learn > 0.0:
				var from: Vector2 = _view["cut_from"]
				var cell := Vector2i(clampi(roundi(from.x), -1, 1), clampi(roundi(from.y), -1, 1))
				var row: Array = _row(cell)
				row[clampi(roundi(W.threat(from, _view["cut_dir"]).y), -1, 1) + 1] += learn
				_h_cell = Vector2i(9, 9)
	else:
		_seen_cut = false
		_seen_wind = false


func _stim() -> void:
	var lag := _draw_lag()
	var due := _now + lag
	if _stims.size() > 0:
		due = maxf(due, float(_stims[_stims.size() - 1][1]))
	_stims.append([_now, due, lag])


func _foe_attack(feint: bool) -> void:
	_foe_feints.append(feint)
	if _foe_feints.size() > 8:
		_foe_feints.pop_front()


func _row(cell: Vector2i) -> Array:
	if not _habit.has(cell):
		var row := [0.0, 0.0, 0.0]
		row[cell.y + 1] = 2.0          # until it has seen otherwise: a cut arrives at the height it starts
		_habit[cell] = row
	return _habit[cell]


## The age of the news being acted on: kept for the reaction audit.
func _audit(age: float) -> void:
	audit_n += 1
	audit_min = minf(audit_min, age)


# ---------------------------------------------------------------- read

## The cell to ward, from what it sees: the side the seen stance threatens, at the height it expects.
func _cover_cell(_rule: int) -> Vector2:
	var mode: int = _view["mode"]
	var out: Vector2
	if mode == W.CUT:
		# the line itself, from the wind-up on (the sword is drawn back along the line it will travel). In time only
		# against a cut that has to bring its guard down first; an ordinary cut is over before this is seen.
		var t := W.threat(_view["cut_from"], _view["cut_dir"])
		out = Vector2(t.x, roundf(t.y))
	elif mode == W.THRUST:
		out = Vector2.ZERO
	else:
		var st: Vector2i = _view["stance"]
		if st != _last_st:
			# a change of stance: now and then it goes unnoticed for a while (the ward stays where it was)
			if _last_st.x != 9 and st.x != _last_st.x and rng.randf() < float(cfg["slip"]):
				_slip_until = _now + rng.randf_range(SLIP_TIME[0], SLIP_TIME[1])
				_slip_cell = _cover
			_last_st = st
		if _now < _slip_until:
			return _slip_cell
		if st != _h_cell:
			_h_cell = st
			var row: Array = _row(st)
			var order := [0, 1, 2]
			order.sort_custom(func(a: int, b: int) -> bool: return row[a] > row[b] or (row[a] == row[b] and absi(a - 1 - st.y) < absi(b - 1 - st.y)))
			_h_pick = int(order[0]) - 1
			if rng.randf() < float(cfg["misread"]):
				_h_pick = int(order[1]) - 1
			if st.x == 0 and st.y <= 0:
				_h_pick = st.y         # the centre line: a thrust is met level or low
		out = Vector2(-st.x, _h_pick)
	if out != _cover and _buf.size() > 60:
		_audit(_now - float(_view["t"]))
	return out


## Events it heard, once their reaction time is up.
func _hear(me: GridSwordsman, gap: float) -> void:
	while _heard.size() > 0 and float(_heard[0][0]) <= _now:
		var ev: Array = _heard.pop_front()
		var mine: bool = ev[1]
		var what: String = ev[2]
		var when: float = ev[3]
		if mine:
			if OPEN_FOR.has(what):
				# they are open, and for how long is in the rules: take it, if it is still there to take
				_audit(_now - when)
				_open_until = when + float(OPEN_FOR[what])
				_opening(me, gap, "punish")
			elif what.begins_with("blocked") and _last_kind != "flow" and me.chain == 1:
				# blocked: now and then, the second cut of the flow
				var want := float(cfg["flow"]) + (float(_value["flow"]) - 0.3) * 0.5
				if float(cfg["flow"]) > 0.0 and rng.randf() < want:
					_audit(_now - when)
					_flow_from = when
		else:
			if what == "blocked":
				_blocked_at = when
				if _ahead_at > when:
					_ahead_at = -9.0       # the block it was waiting for
				else:
					_audit(_now - when)
				_opening(me, gap, "answer")
			elif what == "feint":
				_foe_attack(true)
			elif what in ["blocked (off height)", "parry", "ward broken"] or what.begins_with("cut") or what.begins_with("heavy") 						or (health_mode and what.begins_with("touch")):
				_block_bad = when


## Health mode: the cut of theirs now in view (or winding up) is known to be one that can only touch: a third or later
## in a row. A touch costs 5 health and a stumble; it is not worth giving up an attack of one's own for.
func _their_cut_is_weak() -> bool:
	if not health_mode or int(_view["mode"]) != W.CUT:
		return false
	if _seen_cut:
		return _foe_run >= 3
	return _foe_run >= 2 and _now - _foe_cut_at < RUN_SEEN - 0.25


## They are showing a stance, ward down, near enough to cut from, and have not just struck: a cut is coming.
## (Only for HEED seconds: someone who simply stands there unguarded is no threat, and is attacked.)
func _heed(gap: float) -> bool:
	return cfg["heed"] and int(_view["mode"]) == W.READY and gap < THREAT and _now - _foe_shown_at < HEED and _now - _foe_struck_at > 0.8


func _feint_rate() -> float:
	if _foe_feints.is_empty():
		return 0.0
	return float(_foe_feints.count(true)) / _foe_feints.size()


# ---------------------------------------------------------------- plan: guarding

func _guard(me: GridSwordsman, x: W.Inp, dt: float, gap: float, rule: int) -> void:
	x.ward = _now >= _down_until        # after its own cut the ward is slow to come back: the lull a cut can be answered in
	_hand(x, me, _stay if _now < _stay_until else _cover, cfg["hand"], dt)
	# the parry: a blow seen coming (what it sees is a reaction time old, so only a slow one is seen in time), the ward
	# already in the cell it will arrive in, and nothing just stopped. A feint draws it; those who feint are trusted less.
	if int(_view["mode"]) in [W.CUT, W.THRUST]:
		if not _parry_seen:
			_parry_seen = true
			var will := float(PARRY[level])
			if level == 1 and _foe_feints.slice(-3).has(true):
				will = 0.0
			elif level == 2:
				will *= 1.0 - minf(1.0, _feint_rate() * 2.5)
			if me.mode == W.WARD and me.parry_lock <= 0.0 and me.earned <= 0.0 and Vector2(me.cell) == _cover and me.p.distance_to(_cover) < 0.3 and rng.randf() < will:
				_audit(_now - float(_view["t"]))
				x.parry = true
	else:
		_parry_seen = false
	var low := me.posture < 0.3
	_space(x, me, gap, low)
	var mode: int = _view["mode"]
	if health_mode and low and gap > OUT and mode not in [W.CUT, W.THRUST]:
		x.ward = false      # health mode: posture only comes back with the guard down. Out of reach, and nothing coming: breathe
	var age := _now - float(_view["t"])
	var can := _hold_off <= 0.0 and _grace <= 0.0 and me.mode in [W.WARD, W.READY]
	# the wind-up, seen: a fighter who trusts its ward makes up its mind to answer now. The answer starts the moment
	# the block is felt, not a reaction later; and if no cut comes (a feint), it starts anyway, into whatever does.
	if mode == W.CUT and not _seen_wind:
		_seen_wind = true
		var trust := 0.0
		if level == 1:
			trust = float(cfg["ahead"]) if not _foe_feints.slice(-3).has(true) else 0.0
		elif level == 2:
			trust = float(cfg["ahead"]) * (1.0 - minf(1.0, _feint_rate() * 2.5))
		if can and rng.randf() < trust and _now - _block_bad > 0.5 and absf(me.p.x - _cover.x) < 0.3:
			_audit(age)
			_ahead_at = _now + 0.15
	if _ahead_at > 0.0 and _now >= _ahead_at:
		_ahead_at = -9.0
		if can and _now - _block_bad > 0.5 and _opening(me, gap, "answer"):
			return
	if can and gap < REACH:
		if mode == W.OPEN:
			_audit(age)
			if _opening(me, gap, "punish"):
				return
		elif mode in [W.READY, W.REST] and float(_view["structure"]) < 0.3 and level > 0:
			_audit(age)
			if _opening(me, gap, "beat"):
				return
	# tempo: think, then attack. An unguarded opponent in reach shortens the wait.
	var hurry := 1.0
	if mode != W.WARD and gap < REACH + 0.2:
		hurry = 1.4
	_think -= dt * hurry
	if _think <= 0.0 and can and not low and not _heed(gap):
		_plan(me, rule)
	elif _think <= -1.5 and can:
		_plan(me, rule)             # low on posture, but standing still for ever is no answer either


## Keep the distance: outside their standing reach, inside my stepping reach; never pinned on the edge.
func _space(x: W.Inp, me: GridSwordsman, gap: float, wide: bool) -> void:
	var near := NEAR + (0.6 if wide else 0.0)
	var far := FAR + (0.7 if wide else 0.0)
	if gap > far:
		x.move.y = 1.0
		if gap > 3.2:
			x.ward = false         # walking in from far off: no need to creep
	elif gap < near:
		x.move.y = -1.0
		if Vector2(me.pos.x, me.pos.z).length() > edge:
			x.move = Vector2(_side, 0.0)       # the edge is behind: circle, do not back up


## Something to hit, now, with the sword where it is. True if an attack began.
func _opening(me: GridSwordsman, gap: float, why: String) -> bool:
	if intent == "attack" or _hold_off > 0.0 or _grace > 0.0 or gap > REACH or me.mode not in [W.WARD, W.READY]:
		return false
	var cell := Vector2(me.cell)
	if me.p.distance_to(cell) > 0.25 or me.structure < 0.55:
		return false
	var best := _best_from(cell, cell, _rule, why)
	if best.is_empty():
		return false
	_begin(best, why, me.mode == W.WARD, false)
	return true


# ---------------------------------------------------------------- plan: attacking

## The lines worth cutting from a cell: two cells or more, and across the body.
static func lines_from(from: Vector2) -> Array:
	var out: Array = []
	for gy in [1, 0, -1]:
		for gx in [-1, 0, 1]:
			var to := Vector2(gx, gy)
			if to.distance_to(from) < 1.9:
				continue
			if from.x != 0.0 and to.x == from.x:
				continue        # straight down the side column: it never crosses the body
			out.append(to)
	return out


## What a cut from `from` to `to` (or a thrust from `from`) is worth against what is in view.
func _score(from: Vector2, to: Vector2, thrust: bool, cur: Vector2, rule: int, why: String) -> float:
	var steps := from.distance_to(cur)
	var st: Vector2i = _view["stance"]
	var mode: int = _view["mode"]
	var warding := mode == W.WARD or (rule == 2 and mode == W.READY and float(_view["structure"]) > 0.6)
	var busy := mode in [W.OPEN, W.REST, W.CUT, W.THRUST]
	var col := 0
	var height := 0.0
	var worth := 1.0
	if thrust:
		worth = 0.9
		if mode == W.READY and st == Vector2i.ZERO:
			worth = -0.4           # a firm middle stance turns a thrust aside
	else:
		var t := W.threat(from, (to - from).normalized())
		col = int(t.x)
		height = t.y
		if to.distance_to(from) > 2.7:
			worth = 1.35           # corner to corner: a heavy cut
	# will their ward be on that side, and at what height?
	var p_cover := 0.0
	var h := float(st.y)
	if busy:
		p_cover = 0.0 if why != "tempo" else 0.3
	elif not warding:
		p_cover = 0.2
	elif steps < 0.5 and _now - _arrived > 0.8:
		p_cover = 1.0 if st.x == col else 0.05
	else:
		# my sword has just moved, or will: they may follow it (what I see of them is a quarter of a second old).
		# Then their ward is on the right side, at my stance's height.
		var stay := 1.0 if st.x == col else 0.0
		p_cover = lerpf(stay, 1.0, _follow)
		h = lerpf(float(st.y), from.y, _follow)
	var off := (h > 0.5) if thrust else absf(height - h) > 0.6
	var covered := -0.45           # a clean block, and their answer
	if off:
		covered = 0.45 + (0.5 if float(_view["posture"]) < 0.45 else 0.0)
		if rule == 0:
			covered = worth        # EXACT: the wrong height is no block at all
	var score := p_cover * covered + (1.0 - p_cover) * worth
	if rule == 3:
		# NEAR: what counts is how far their ward is from the cell the blow arrives in. Where will the ward be: where it
		# is now, or (if they follow my sword) on the cell my stance threatens.
		var here := _near_worth(Vector2(st), col, height, thrust, worth)
		var followed := _near_worth(Vector2(-signf(from.x), from.y), col, height, thrust, worth)
		if busy:
			score = worth if why != "tempo" else lerpf(worth, here, 0.3)
		elif not warding:
			score = lerpf(worth, here, 0.2)
		elif steps < 0.5 and _now - _arrived > 0.8:
			score = here
		else:
			score = lerpf(here, followed, _follow)
	score -= 0.25 * steps
	score -= 0.3 * _recent.count(from)
	return score


## NEAR: what a blow arriving at (col, height) is worth against a ward in cell `ward`: a clean block (and their answer),
## a costly one, or nothing in the way.
func _near_worth(ward: Vector2, col: int, height: float, thrust: bool, worth: float) -> float:
	var dx := absi(int(ward.x) - col)
	var dy := absf(ward.y - height)
	if thrust:
		dx = absi(int(ward.x))
		dy = 0.0 if ward.y <= 0.0 else 1.0
	if dx == 0 and dy <= 0.6:
		return -0.45
	if (dx == 0 and dy <= 1.6) or (dx == 1 and dy <= 0.6):
		return 0.45 + (0.5 if float(_view["posture"]) < 0.45 else 0.0)
	return worth


## The best target from one start cell: {from, to, thrust, score}. `not_along`: a line not to be cut again (the flow).
func _best_from(from: Vector2, cur: Vector2, rule: int, why: String, not_along := Vector2.ZERO) -> Dictionary:
	var best := {}
	var top := -99.0
	for to: Vector2 in lines_from(from):
		if not_along != Vector2.ZERO and absf((to - from).normalized().dot(not_along)) > W.SAME_LINE:
			continue
		var s := _score(from, to, false, cur, rule, why) + rng.randf_range(0.0, 0.2)
		if s > top:
			top = s
			best = {"from": from, "to": to, "thrust": false, "score": s}
	if from.x == 0.0 and from.y <= 0.0 and not_along == Vector2.ZERO:
		var s := _score(from, from, true, cur, rule, why) + rng.randf_range(0.0, 0.2)
		if s > top:
			top = s
			best = {"from": from, "to": from, "thrust": true, "score": s}
	return best


## The think time is up: choose an attack.
func _plan(me: GridSwordsman, rule: int) -> void:
	var cur := Vector2(me.cell)
	var options: Array = []
	for gy in [1, 0, -1]:
		for gx in [-1, 0, 1]:
			var from := Vector2(gx, gy)
			var o := _best_from(from, cur, rule, "tempo")
			if o.is_empty():
				continue
			var k := "thrust" if o["thrust"] else ("direct" if from == cur else "shift")
			o["kind"] = k
			o["score"] = float(o["score"]) + (float(_value[k]) - 0.3) * 0.6
			options.append(o)
	if options.is_empty():
		_think = 0.5
		return
	options.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["score"] > b["score"])
	var pick: Dictionary = options[0]
	if rng.randf() < float(cfg["wild"]):
		pick = options[rng.randi() % mini(options.size(), 5)]        # now and then, not the best idea
	var feint := false
	var warded := int(_view["mode"]) == W.WARD
	if not pick["thrust"] and warded:       # a feint is shown to a ward; an unguarded opponent is simply cut
		var want := float(cfg["feint"]) + 0.25 * minf(_parried, 2.0) + (float(_value["feint"]) - 0.3) * 0.3
		feint = rng.randf() < want and float(cfg["feint"]) > 0.0       # (the novice never feints: one line per attack)
	var slide := rng.randf() < float(cfg["slide"])
	if not warded and _gap < OUT - 0.1:
		slide = true            # they are not behind a ward and I am in their reach: no sword in transit
	_begin(pick, "feint" if feint else pick["kind"], slide or pick["from"] == cur, feint)


func _begin(o: Dictionary, k: String, slide: bool, feint: bool) -> void:
	intent = "attack"
	kind = k
	_from = o["from"]
	_to = o["to"]
	_thrust = o["thrust"]
	_feint = feint
	_slide = slide
	_phase = 0
	_phase_t = 0.0
	_began = false
	_stood = false
	_showing = false
	_went_at = -1.0
	_near_at = -1.0
	_travel = 0.0
	_shown = 0.0
	_after_feint = false
	_quick = k == "punish" and _now + QUICK < _open_until     # nothing else is ever thrown without being shown
	_point_seen = false
	_covered = false
	used[k] = int(used[k]) + 1
	_last_kind = k
	_say("%s %s%s%s" % [k, _cell_name(_from), "" if _thrust else " > " + _cell_name(_to), " (thrust)" if _thrust else ""])


## How long the attack stance stands in plain sight, ward down, before the cut may go: the level's tell, less the
## time the blow itself takes to arrive.
func _show_time() -> float:
	if _quick:
		return 0.0
	if _after_feint:
		return AFTER_FEINT
	var lead := THRUST_LEAD if (_thrust or (_from.x == 0.0 and _from.y <= 0.0)) else CUT_LEAD      # the centre line may yet thrust
	# the sword's own journey to the stance was in plain sight too, and counts toward the tell; the settle is owed regardless
	if _travel <= 0.0:
		return float(cfg["tell"]) - lead
	return maxf(float(cfg["settle"]) - lead, float(cfg["tell"]) - lead - _travel + 0.04)


func _attack(me: GridSwordsman, x: W.Inp, dt: float, gap: float, rule: int) -> void:
	_phase_t += dt
	if _quick and _now + QUICK > _open_until:
		_quick = false          # too late to punish: by the time it landed they would be back. An ordinary attack, shown.
	var launch: float = REACH if _quick else float(cfg["launch"])
	if _phase == 0 and kind == "flow":
		# the follow-up: the ward stays down, the sword goes on to where the blocked cut was going, and from there, on
		# another line, the second cut; not sooner after the block than the level's flow_tell allows
		_hand(x, me, _from, cfg["hand"], dt)
		if gap > 1.75:
			x.move.y = 1.0
		# (the sword must be where the rules let a follow-up start: near where the cut was stopped, or in the cell it was going to)
		var placed := me.p.distance_to(me.prev_end) <= W.FLOW_REACH - 0.1 or me.p.distance_to(me.prev_cell) <= 0.3
		if me.chain != 1 or me.chain_t > W.FLOW - 0.1 or me.mode not in [W.REST, W.READY] or (me.mode == W.READY and me.p.distance_to(_from) < 0.3 and not placed):
			_say("  flow given up")
			_drop("guard")
		elif me.mode == W.READY and me.p.distance_to(_from) < 0.3 and me.chain_t >= float(cfg["flow_tell"]) - CUT_LEAD:
			var o := _best_from(_from, _from, rule, "flow", me.prev_dir)
			if o.is_empty():
				_drop("guard")
			else:
				_to = o["to"]
				_say("  flow > %s" % _cell_name(_to))
				_phase = 1
				_phase_t = 0.0
		return
	# Their sword is on the centre line, in MIDDLE or LOW, as a stance or as a ward, and near (a ward there is a thrust
	# a quarter of a second later, and a thrust arrives before it can be seen). Then the attack is not shown with the
	# ward down: the ward itself goes to the cell the cut will start from (anywhere but the top corners it still stops a
	# thrust, at a cost), stands there for the tell, and the cut comes out of it: slower (the guard comes down first),
	# so it can be seen and parried, but there is nothing to thrust into.
	var point := int(_view["mode"]) in [W.READY, W.WARD] and (_view["stance"] as Vector2i).x == 0 and (_view["stance"] as Vector2i).y <= 0
	if _phase == 0 and not _point_seen and point and gap < POINT_NEAR and not _quick and kind != "flow":
		_point_seen = true
		_covered = rng.randf() < float(POINT_HEED[level])
		if _covered and _from.y > 0.5 and _from.x != 0.0:
			# (a ward in a top corner stops no thrust: the cut is made from the cell below it instead)
			var o := _best_from(Vector2(_from.x, 0.0), Vector2(me.cell), rule, "tempo")
			if o.is_empty() or o["thrust"]:
				_covered = false
			else:
				_from = o["from"]
				_to = o["to"]
		if _covered:
			_say("  their point is on me: from under the ward")
	if _phase == 0 and cfg["heed"] and not _quick and int(_view["mode"]) in [W.CUT, W.THRUST] and not _their_cut_is_weak():
		# their cut is coming while mine is still only on show: give it up and guard (the novice cuts into it)
		_audit(_now - float(_view["t"]))
		_say("  given up: their cut is coming")
		_drop("guard")
		_think = rng.randf_range(0.3, 0.6)
		if rule == 3 and int(_view["mode"]) == W.CUT and absf(_cover.x - me.cell.x) + absf(_cover.y - me.cell.y) <= 1.0:
			# NEAR: the cell the sword stands in already stops that cut (it is the cell it arrives in, or the one beside it):
			# the ward goes up where it is. Carrying it across could come too late.
			_stay = Vector2(me.cell)
			_stay_until = _now + 0.4
		_guard(me, x, dt, gap, rule)
		return
	if _phase == 0:
		# take the place the cut starts from (under the ward, or as a stance in plain sight). Then the tell: the ward
		# comes down and the sword stands there, settled, for the level's time, at the level's distance. Only then
		# may the cut go, with a step in.
		var stand: float = maxf(launch, float(cfg["stand"]))
		if _feint:
			launch = maxf(launch, FEINT_FROM)
			stand = maxf(stand, launch)
		if kind in ["answer", "punish", "beat"]:
			stand = minf(stand, maxf(gap, LAUNCH))      # it is already close: no walking off to show it
		if _thrust and not _quick:
			launch = minf(launch, LAUNCH)               # a thrust has no long step in it
		var edge := Vector2(me.pos.x, me.pos.z).length() > edge
		if not _showing and not _quick and not _after_feint and kind in ["direct", "shift", "feint", "thrust"] and _heed(gap):
			# they show a stance of their own: their cut is coming. Not now: guard.
			_say("  held back: they show a stance")
			_drop("guard")
			_think = rng.randf_range(0.3, 0.6)
			return
		if _slide and not _stood and not _quick:
			# first step out to where the stance will be shown, still behind the ward that covers
			if gap >= stand - 0.2 or edge or _phase_t > 0.8 or kind in ["answer", "punish", "beat"]:
				_stood = true
			else:
				x.ward = true
				_hand(x, me, _cover, cfg["hand"], dt)
				x.move.y = -1.0
				return
		var near := me.p.distance_to(_from) < 0.1 and me.cur.distance_to(_from) < 0.1
		if _went_at < 0.0:
			_went_at = _now if me.p.distance_to(_from) > 0.3 else -2.0       # -2: it was there already, nothing travelled
		if near and _near_at < 0.0:
			_near_at = _now
		if near and not _showing and me.mode in [W.READY, W.WARD] and (not _slide or gap <= stand + SHOW_FROM):
			_showing = true
			# the journey counts only if the stance is shown the moment it ends (a sword that waited under the ward was not telling)
			_travel = maxf(0.0, _near_at - _went_at) if (_went_at >= 0.0 and _now - _near_at < 0.03) else 0.0
		x.ward = (_slide and not _showing and not _after_feint) or _covered
		_hand(x, me, _from, cfg["hand"], dt)
		_shown = _shown + dt if (near and (me.mode == W.READY or (_covered and me.mode == W.WARD))) else 0.0
		var need := _show_time()
		var firm := near and me.mode in [W.READY, W.WARD] and (me.structure > 0.9 or (_quick and me.structure > 0.6))
		var set := firm and (_quick or ((me.mode == W.READY or _covered) and _shown >= need))
		if not _slide and not firm and not _quick:
			# a stance taken in plain sight is taken out of their reach: a sword in transit is an invitation
			if gap < OUT - 0.1 and not edge:
				x.move.y = -1.0
		elif _quick or (_showing and _shown >= need - (stand - launch) / WALK):
			# the time is nearly up: close to where the cut goes from
			if gap > launch:
				x.move.y = 1.0
			elif gap < TOO_NEAR:
				x.move.y = -0.6
		elif gap > stand + 0.1:
			x.move.y = 1.0
		elif gap < stand - 0.15 and not edge:
			x.move.y = -1.0
		if set and gap <= launch:
			if not _quick and cfg["relook"]:
				# the last look before committing: the best line from here against the ward as it now stands
				var o := _best_from(_from, _from, rule, "tempo")
				if not o.is_empty() and (not o["thrust"] or (_shown >= float(cfg["tell"]) - THRUST_LEAD and gap <= LAUNCH)):
					if _to != o["to"]:
						_say("  last look: > %s" % ("thrust" if o["thrust"] else _cell_name(o["to"])))
					_to = o["to"]
					_thrust = o["thrust"]
				if float(o.get("score", 0.0)) < -0.2 and rng.randf() < 0.7 and kind != "feint":
					# they are set for everything from here: do not cut into it. Guard, and try elsewhere soon.
					_say("  called off: the ward is set")
					_recent.append(_from)
					_drop("guard")
					_think = rng.randf_range(0.2, 0.6)
					return
			_phase = 1
			_phase_t = 0.0
		elif _phase_t > (0.5 if _quick else 1.6 + need):
			_drop("guard")
			_think = rng.randf_range(0.2, 0.5)
		return
	# committed
	if gap > 1.75:
		x.move.y = 1.0
	if _thrust:
		x.thrust = me.mode == W.READY and not _began
	else:
		x.cut = not (_feint and me.mode == W.CUT)       # a feint lets go on the first tick of the wind-up
		_hand(x, me, _to, cfg["flick"], dt)
	if me.mode in [W.CUT, W.THRUST]:
		_began = true
	elif _began or _phase_t > 0.35:
		if _feint and _began:
			# the feint is out: now the real cut, from the stance already shown, as soon as the grip is back
			_feint = false
			_began = false
			_phase = 0
			_phase_t = 0.0
			_slide = false
			_after_feint = true
			_shown = 0.0
			return
		_done()


func _done() -> void:
	_last_to = _to
	_recent.append(_from)
	if _recent.size() > 3:
		_recent.pop_front()
	_last_at = _now
	if _began:
		_down_until = _now + float(cfg["recover"])       # the strike is over: the ward is slow to come back
		if health_mode and _now - _landed_at < 0.6:
			# health mode: the blow landed and nothing stops the fight. The one it hit is back on its feet in a third of a
			# second: standing there with the guard down would hand every hit straight back (the rounds mode has its break)
			_down_until = -9.0
		if _now - _stopped_at < 0.5:
			# blocked: the blocker has earned a cut straight out of the ward. It must be there to be taken at every level,
			# so the ward stays down at least `stopped` seconds from the block (a returning ward would parry it by accident)
			_down_until = maxf(_down_until, _stopped_at + float(cfg["stopped"]))
	_drop("guard")
	_think = rng.randf_range(cfg["think"][0], cfg["think"][1])


func _drop(to: String) -> void:
	intent = to
	kind = ""
	_phase = 0
	_phase_t = 0.0
	_began = false
	_feint = false
	_showing = false
	_shown = 0.0
	_after_feint = false
	_quick = false


## What the last attack came to (heard as it happens): nudges how much that kind is worth.
func _learn(reward: float) -> void:
	var rate: float = cfg["rate"]
	if _last_kind == "" or rate <= 0.0 or (_now - _last_at > 0.8 and intent != "attack"):
		return
	_value[_last_kind] = lerpf(_value[_last_kind], reward, rate)


# ---------------------------------------------------------------- hand

## The cursor moves toward a point of the grid at this fighter's hand speed (cells per second).
func _hand(x: W.Inp, me: GridSwordsman, target: Vector2, rate: float, dt: float) -> void:
	x.stroke = (target - me.cur).limit_length(rate * dt)


func _cell_name(c: Vector2) -> String:
	return W.CELL_NAMES[int(c.y) + 1][int(c.x) + 1]


func _say(text: String) -> void:
	if tracing:
		trace.append([_now, text])
