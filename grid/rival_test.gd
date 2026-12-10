extends RefCounted
## --ai-test (headless): the rival (grid/rival.gd) played through the real fight loop of grid_duel.gd, in whole
## bouts, against each scripted dummy, against itself and level against level. Prints one table row per pairing
## and PASS / FAIL lines for the bounds below; run() returns the number of failures.
##
##   godot --headless --path . -- --ai-test [--fair] [--bouts=12] [--mirror-bouts=12] [--proxy-bouts=12] [--seed=7] [--rule=0|1|2] [--ai-only=<text>] [--ai-log]
##
## --fair is the long run behind the fairness table (about 10 min): 40 bouts per mirror, 30 per level for the simulated
## person and as many for the slow one, and the bands and the side balance are then held to their bounds.
##
## Combat feel (2026-12-04), on their own and quick:
##   --ai-test --feel          the timing and grip audit (a few seconds; part of tools/checks/run_checks.sh): out of a ward
##                             with and without the earned counter, grip through one step, two cuts flow, spam capped
##   --ai-test --strategies    the audit, then scripted ways of playing (Scripted below) against each level, 30 bouts each:
##                             [--strat-bouts=N] [--strat-only=<text>] [--ai-log: the first fight of each as a timeline]; about 12 min. --proxy-old: the human proxy as it
##                             was before these rules (for a "before" table on an old build; the test runs on one).
##
##   --ai-test --mirror-debug=<bout seed>   one adept mirror bout and its replay with the seeds changed over, compared tick
##                             by tick (fighters and rivals): prints the first field that differs. For a failed mirror check
##                             (the run prints the bout's seed).
##
## The health mode (LAST STAND): add --game=health to any of the above (--ai-test, --fair, --strategies). The same pairings
## are then whole health fights. What differs in what is held: there is no clock, so no round can run out of time, and a
## fight that is not over after CAP seconds fails; two hits on one fighter are never closer than a touch's stagger and
## the mercy after it; after a blow of its own lands the rival begins nothing for RESPITE seconds; the scripted spammer
## and the pure blocker must not win (--strategies). Mean and longest fight are printed for every pairing.
##
## A is the fighter named first (a rival), B the second. Bouts are seeded seed*1000 + pairing*100 + bout, so a run
## repeats exactly. Level-against-level pairings swap sides every other bout. --ai-log prints the first bout of
## each pairing as a timeline (what each rival planned, and what the blades met).
##
## Fairness to a person (the tuning pass of 2026-12-02), all of it measured here from the fighters' states and the
## fight's events, tick by tick, never from the rival's own numbers:
##   tell     for every rival attack that met something, two times to the contact: from the start of the last
##            unbroken stretch in which its ward was down and its sword stood in the stance the attack started from
##            (the settle), and from when the sword set off for that stance (every tick before the settle in which
##            it was moving and getting nearer, under the ward or not). Attacks launched at an opponent whose
##            sword was knocked open are listed apart: that is a punish, and needs no warning.
##   grace    the time from each start of fighting (round start, or after a wound) to the rival's first launch.
##   lull     after each rival strike that did not wound: the time from the strike's end until its ward is up again.
##   mirror   same level on both sides: bout wins by side, and the same bouts replayed with the two seeds swapped
##            (with no first mover in the rules, the replay is the exact mirror image: the other side wins).
##   proxy    a simulated person (HumanProxy below) on the player's side against each level: share of bouts won.

const W := preload("res://grid/grid_swordsman.gd")
const Rival := preload("res://grid/rival.gd")
const DT := 1.0 / 120.0
const CAP := 900.0              # seconds: a bout that is not over by then is a failure
const DUMMIES := ["holds wards", "reads and wards", "drill attacker", "punisher"]
const PROXY := -2               # "level" of the simulated person in a pairing
const SLOW_PROXY := -3          # ... and of the same person on a bad day
# what the levels are held to (kept here, apart from the rival's own table, so that the test is an outside check)
const TELL := [0.85, 0.60, 0.42]        # seconds, least, from the sword first moving toward the attack stance to the cut landing
const SETTLE := [0.85, 0.48, 0.34]      # seconds, least, from the ward down with the sword in that stance to the cut landing
const GRACE := [2.5, 1.8, 1.2]          # seconds, least, from a restart to the first launch
const LULL := [0.5, 0.0, 0.0]           # seconds, least, with the ward down after a strike that did not wound
const FLOW_TELL := [9.0, 0.60, 0.45]    # seconds, least, from a cut meeting something to its follow-up (the flow) landing; the novice makes none
const PROXY_BAND := [[0.55, 0.70], [0.35, 0.50], [0.15, 0.30]]     # the simulated person's share of bouts, the target
const PROXY_SLACK := 0.12               # ... and how far outside it a 30-bout sample may fall before the test fails
const RESPITE := [1.2, 0.8, 0.5]        # health mode: seconds, least, from a rival's blow landing to its next launch

var _fails := 0
var _rec: Variant = null
var _pil: Array = []
var _d: Node
var _fair := {}                 # level -> {tell, moved, punish, grace, lull, feint}: arrays of seconds
var _health := false            # the duel is in the health mode (--game=health)


## A simulated person on the player's side: a measuring stick for "can this be played", not a strong bot.
## It writes the same Inp as the mouse and keys. Fixed numbers, set once (the levels are tuned against it, not it
## against them):
##   it sees the rival REACT seconds late (drawn anew for each thing noticed), and its hand needs MOVE seconds
##   to bring the cursor to another cell (the sword then follows at the game's own speed) or to begin a cut
##   (the ward is let go when the hand sets off, so the guard is coming down meanwhile);
##   it holds a ward on the side the rival's sword is on (what the game teaches first), at a height of its own
##   choosing; when the rival's ward comes down and a stance is shown (the tell), at that stance's height.
##   It knows nothing about lines;
##   when its own ward stops a cut it cuts back (the earned counter of 2026-12-04): the block is felt, not seen, so
##   the hand sets off FELT seconds later, and the cut goes within the 0.45 s in which it needs no lowering of the guard;
##   otherwise it cuts only into an opening it has seen: the rival recovering from its own cut, or the rival's ward still on
##   the other side when it looks after its own sword has arrived in a new stance (every PATIENCE seconds it
##   takes a stance on another side and holds it for PROBE seconds to see whether the rival follows);
##   it errs: FREEZE of the rival's changes of side it does not follow, WRONG_HEIGHT of the tells it meets at a
##   wrong height, and RASH of the times its patience runs out it cuts with no opening at all.
## The "slow" proxy is the same person on a bad day (SLOW below): later, clumsier, more often wrong. It is printed
## beside the first as a second opinion, and nothing is held to it.
class HumanProxy extends RefCounted:
	const S := preload("res://grid/grid_swordsman.gd")
	const R := preload("res://grid/rival.gd")
	const REACT := [0.25, 0.32]
	const MOVE := [0.12, 0.20]
	const PATIENCE := [1.2, 2.4]
	const PROBE := 0.8
	const FREEZE := 0.12
	const WRONG_HEIGHT := 0.20
	const RASH := 0.20
	static var OLD_WAYS := false   # --proxy-old: the proxy as it was before 2026-12-04 (ward up until its cut begins, no counter): for the "before" tables
	const FELT := [0.15, 0.25]     # from its own block, felt in the hands, to the hand setting off for the cut back
	const SLOW := {"react": [0.33, 0.45], "move": [0.18, 0.30], "patience": [2.0, 4.0], "freeze": 0.25, "wrong_height": 0.30, "rash": 0.35}
	const FLICK := 14.0            # cells per second: the drag of a cut (9 or more makes a two-cell line)
	const REACH := 2.1             # it cuts from here or nearer (a cut is made with a step)
	const KEEP := [1.6, 2.05]      # where it stands
	const THREAT := 2.7            # a stance shown from further off than this is not a threat yet
	const STANCES := [Vector2(1, 1), Vector2(-1, 1), Vector2(1, 0), Vector2(-1, 0), Vector2(1, -1), Vector2(-1, -1), Vector2(0, 1)]

	var rng := RandomNumberGenerator.new()
	var react: Array = REACT
	var move: Array = MOVE
	var patience: Array = PATIENCE
	var freeze := FREEZE
	var wrong_height := WRONG_HEIGHT
	var rash := RASH
	var slow := false
	var _now := 0.0
	var _buf: Array = []
	var _stims: Array = []
	var _lag := 0.28
	var _view_t := -1.0
	var _view: Dictionary = {}
	var _raw_stance := Vector2i.ZERO
	var _raw_mode := -1
	var _pref := Vector2(1, 0)        # the stance it holds when nothing threatens
	var _goal := Vector2(1, 0)        # where the cursor is going
	var _rate := 8.0
	var _patience := 1.5
	var _tell_cell := Vector2i(9, 9)  # the shown stance it last made up its mind about
	var _tell_row := 0.0              # ... and the height it chose against it
	var _answering := false
	var _side_seen := 9               # the side their sword was last seen on
	var _side := 1.0                  # ... and the side it wards (the same, unless it froze)
	var _probe := 0.0                 # holding a stance of its own to see whether they follow
	var _wait := 0.0                  # the hand getting to the cut
	var _strike_seen := -9.0          # when it last saw the rival's own strike in progress
	var _cell := Vector2i.ZERO
	var _arrived := 0.0               # when its sword last settled in another cell
	var _striking := false
	var _strike_t := 0.0
	var _to := Vector2.ZERO
	var _began := false
	var _cool := 0.0
	var _was_fight := false
	var cuts := {"recovering": 0, "wrong side": 0, "rash": 0, "counter": 0}      # cuts thrown, by what it saw
	var hits := {"recovering": 0, "wrong side": 0, "rash": 0, "counter": 0}      # ... and those that wounded
	var _counter := -1.0              # its ward has just stopped a cut: the counter is earned, and it sets off in this long
	var caught := {}               # what the rival was doing each time it was wounded (the test fills this in)
	var hurt := {}                 # ... and which of the rival's attacks wounded it, and what it was doing then
	var last_why := ""

	func _init(seed_value: int, bad_day := false) -> void:
		rng.seed = seed_value
		slow = bad_day
		if slow:
			react = SLOW["react"]
			move = SLOW["move"]
			patience = SLOW["patience"]
			freeze = SLOW["freeze"]
			wrong_height = SLOW["wrong_height"]
			rash = SLOW["rash"]
		_pref = STANCES[rng.randi() % 6]
		_goal = _pref

	func level_name() -> String:
		return "PROXY"

	func heard(mine: bool, what: String) -> void:
		# It reads the fight with its eyes only, but for one thing it feels in its hands: its own ward stopping a cut.
		# Since 2026-12-04 that earns a cut straight out of the ward, and the game says so on screen, so a person
		# takes it (unless the moment is missed: the same share as the changes of side it does not follow).
		if (not mine and what.begins_with("blocked")) or (mine and what in ["parry", "turned a weak cut"]):
			_counter = rng.randf_range(FELT[0], FELT[1]) if (rng.randf() >= freeze and not OLD_WAYS) else -1.0

	func think(me: GridSwordsman, foe: GridSwordsman, x: S.Inp, dt: float, _rule: int, fight: bool) -> void:
		_now += dt
		x.move = Vector2.ZERO
		x.stroke = Vector2.ZERO
		x.cut = false
		x.ward = false
		x.thrust = false
		_sense(foe)
		var gap3 := foe.pos - me.pos
		gap3.y = 0.0
		var gap := gap3.length()
		var near_cell := Vector2i(clampi(roundi(me.p.x), -1, 1), clampi(roundi(me.p.y), -1, 1))
		if me.p.distance_to(Vector2(near_cell)) < 0.25 and near_cell != _cell:
			_cell = near_cell
			_arrived = _now
		_cool = maxf(0.0, _cool - dt)
		if not fight:
			if _was_fight:
				_was_fight = false
				_striking = false
				_counter = -1.0
				_answering = false
				_probe = 0.0
				_tell_cell = Vector2i(9, 9)
			x.ward = true
			_go(x, me, _pref, dt)
			return
		if not _was_fight:
			_was_fight = true
			_patience = rng.randf_range(patience[0], patience[1])
		if me.mode == S.OPEN:
			_striking = false
			x.ward = true
			return
		if _striking:
			_strike(me, x, dt, gap)
			return
		if _counter >= 0.0:
			_counter -= dt
			if _counter < 0.0 and gap <= REACH + 0.2 and me.mode == S.WARD and not R.lines_from(Vector2(me.cell)).is_empty():
				_begin(me, "counter")       # then the hand's own time (MOVE): 0.27 to 0.45 s after the block in all
				return
		# what it sees (late)
		var mode: int = _view["mode"]
		var st: Vector2i = _view["stance"]
		if mode in [S.CUT, S.THRUST, S.REST]:
			_strike_seen = _now
		var recovering := mode in [S.REST, S.OPEN] or (mode == S.READY and _now - _strike_seen < 1.0)
		var tell := mode == S.READY and not recovering and gap < THREAT
		# the ward: on the side their sword is on; a shown stance (the tell) also gives the height
		if st.x != _side_seen:
			_side_seen = st.x
			if rng.randf() >= freeze:
				_side = -float(st.x)           # (else: it does not follow this change)
		if tell:
			if st != _tell_cell or not _answering:
				_tell_cell = st
				_answering = true
				_tell_row = float(st.y)
				if rng.randf() < wrong_height:
					_tell_row = [-1.0, 0.0, 1.0][(st.y + 1 + 1 + rng.randi() % 2) % 3]
			_probe = 0.0
			_aim(Vector2(_side, _tell_row), me)
		else:
			_answering = false
			_probe = maxf(0.0, _probe - dt)
			_aim(_pref if _probe > 0.0 else Vector2(_side, _pref.y), me)
		x.ward = true
		_go(x, me, _goal, dt)
		if gap > KEEP[1]:
			x.move.y = 1.0
		elif gap < KEEP[0]:
			x.move.y = -1.0
		# an opening, seen: cut
		var ready := _cool <= 0.0 and gap <= REACH and me.mode in [S.WARD, S.READY] and me.structure > 0.8 			and me.p.distance_to(Vector2(me.cell)) < 0.2 and not R.lines_from(Vector2(me.cell)).is_empty()
		if ready and recovering:
			_begin(me, "recovering")
			return
		if ready and not tell and mode == S.WARD and st.x != -me.cell.x and float(_view["t"]) >= _arrived:
			_begin(me, "wrong side")          # looked after its own sword had arrived, and their ward had not followed
			return
		_patience -= dt
		if _patience <= 0.0 and not tell:
			_patience = rng.randf_range(patience[0], patience[1])
			if ready and rng.randf() < rash:
				_begin(me, "rash")
				return
			# try a stance on another side, and see whether they follow
			var options: Array = []
			for c: Vector2 in STANCES:
				if c.x != float(me.cell.x):
					options.append(c)
			_pref = options[rng.randi() % options.size()]
			_probe = PROBE

	func _aim(cell: Vector2, me: GridSwordsman) -> void:
		if cell == _goal:
			return
		_goal = cell
		_rate = maxf(me.cur.distance_to(cell), 0.5) / rng.randf_range(move[0], move[1])

	func _go(x: S.Inp, me: GridSwordsman, target: Vector2, dt: float) -> void:
		x.stroke = (target - me.cur).limit_length(_rate * dt)

	func _begin(me: GridSwordsman, why: String) -> void:
		var lines: Array = R.lines_from(Vector2(me.cell))
		_to = lines[rng.randi() % lines.size()]
		_striking = true
		_strike_t = 0.0
		_began = false
		_wait = rng.randf_range(move[0], move[1])
		cuts[why] = int(cuts[why]) + 1
		last_why = why

	func _strike(me: GridSwordsman, x: S.Inp, dt: float, gap: float) -> void:
		if _wait > 0.0:
			# the hand is on its way to the cut. The ward is let go at once (since 2026-12-04: a cut out of a ward has to
			# wait for the guard to come down, so a person lets go first; before, the proxy held it up until the cut began)
			_wait -= dt
			x.ward = OLD_WAYS
			return
		_strike_t += dt
		x.cut = true
		x.stroke = (_to - me.cur).limit_length(FLICK * dt)
		if gap > 1.4:
			x.move.y = 1.0
		if me.mode == S.CUT:
			_began = true
		elif _began or _strike_t > 0.4:
			_striking = false
			_cool = rng.randf_range(react[0], react[1])
			_patience = rng.randf_range(patience[0], patience[1])
			_goal = Vector2(9, 9)          # the hand starts again from wherever the cut left it
			_answering = false

	func _sense(foe: GridSwordsman) -> void:
		# as the rival sees: a stance is known once the sword is within 0.3 of a cell centre; each new thing is noticed late
		var near := Vector2i(clampi(roundi(foe.p.x), -1, 1), clampi(roundi(foe.p.y), -1, 1))
		if foe.p.distance_to(Vector2(near)) < 0.3 and foe.mode != S.CUT and near != _raw_stance:
			_raw_stance = near
			_stim()
		if foe.mode != _raw_mode:
			_raw_mode = foe.mode
			_stim()
		_buf.append({"t": _now, "mode": foe.mode, "stance": _raw_stance})
		if _buf.size() > 120:
			_buf.pop_front()
		while _stims.size() > 0 and float(_stims[0][1]) <= _now:
			_lag = _stims[0][2]
			_stims.pop_front()
		var v := _now - _lag
		if _stims.size() > 0:
			v = minf(v, float(_stims[0][0]) - 0.004)
		v = maxf(v, _view_t)
		_view_t = v
		var first: float = _buf[0]["t"]
		var n := clampi(int(round((v - first) * 120.0)), 0, _buf.size() - 1)
		while n > 0 and float(_buf[n]["t"]) > v + 0.0001:
			n -= 1
		_view = _buf[n]

	func _stim() -> void:
		var lag := rng.randf_range(react[0], react[1])
		var due := _now + lag
		if _stims.size() > 0:
			due = maxf(due, float(_stims[_stims.size() - 1][1]))
		_stims.append([_now, due, lag])


func _make_proxy(seed_value: int) -> HumanProxy:
	return HumanProxy.new(seed_value)


func _make_slow_proxy(seed_value: int) -> HumanProxy:
	return HumanProxy.new(seed_value, true)


## Scripted players for the combat-feel checks (--ai-test --strategies). Each writes the same Inp as mouse and keys and
## sees the rival `react` seconds late. They are measuring sticks for one way of playing, not opponents:
##   waiter         the owner's "easy win" of 2026-12-04: hold the ward in the top-centre cell and cut straight down
##                  the instant the rival's sword is no longer in a ward that covers that line
##   waiter_mirror  the same, with the ward held at the top on the side the rival's sword is on
##   mover          guards; then lowers the ward, shifts the sword ONE cell and cuts along a line from there as the
##                  sword arrives (a hand's 0.05 to 0.15 s after it; "mover_exact": on the very tick, as no hand can;
##                  "mover_firm": only once the grip reads firm as well, which is what the rules before 2026-12-04 asked)
##   flow           the mover, plus one follow-up cut from where the first ended, along another line
##   spammer        never guards: one cut after another on changing lines, each as soon as the grip reads firm
##   blocker        only guards (the ward follows the rival's sword, side and height), never cuts: can a bout be stalled?
class Scripted extends RefCounted:
	const S := preload("res://grid/grid_swordsman.gd")
	const R := preload("res://grid/rival.gd")
	const FLICK := 18.0
	const HAND := 9.0

	var kind := "waiter"
	var react := 0.20
	var rng := RandomNumberGenerator.new()
	var cuts := 0
	var _buf: Array = []
	var _view: Dictionary = {}
	var _state := 0                 # 0 guarding, 1 shifting the sword, 2 cutting, 3 waiting to follow up, 4 the follow-up
	var _t := 0.0
	var _from := Vector2.ZERO
	var _to := Vector2.ZERO
	var _dir := Vector2.DOWN
	var _began := false
	var _wait := 1.0
	var _slop := 0.1                # the hand's delay between the sword arriving and the cut going

	func _init(k: String, seed_value: int, reaction: float) -> void:
		kind = k
		react = reaction
		rng.seed = seed_value
		_wait = rng.randf_range(0.6, 1.2)

	func level_name() -> String:
		return kind.to_upper()

	func heard(_mine: bool, _what: String) -> void:
		pass

	## Would a ward in cell `c` stop the cut from `from` to `to` under this blocking rule? (the rules of GridDuel._answer)
	static func covers(c: Vector2i, from: Vector2, to: Vector2, rule: int) -> bool:
		var t := S.threat(from, (to - from).normalized())
		var dx := absi(c.x - int(t.x))
		var dy := absf(c.y - t.y)
		if rule == 0:
			return dx == 0 and dy <= 0.6
		if rule == 3:
			return (dx == 0 and dy <= 1.6) or (dx == 1 and dy <= 0.6)
		return dx == 0

	## Their sword, as seen, is not in a ward that covers this line.
	func _open(from: Vector2, to: Vector2, rule: int) -> bool:
		return int(_view["mode"]) != S.WARD or not covers(_view["cell"], from, to, rule)

	func think(me: GridSwordsman, foe: GridSwordsman, x: S.Inp, dt: float, rule: int, fight: bool) -> void:
		x.move = Vector2.ZERO
		x.stroke = Vector2.ZERO
		x.cut = false
		x.ward = false
		x.thrust = false
		_buf.append({"mode": foe.mode, "cell": Vector2i(clampi(roundi(foe.p.x), -1, 1), clampi(roundi(foe.p.y), -1, 1))})
		if _buf.size() > 90:
			_buf.pop_front()
		_view = _buf[maxi(0, _buf.size() - 1 - int(round(react * 120.0)))]
		var gap3 := foe.pos - me.pos
		gap3.y = 0.0
		var gap := gap3.length()
		var st: Vector2i = _view["cell"]
		var home := Vector2(0, 1)
		if kind == "waiter_mirror":
			home = Vector2(-st.x, 1)
		elif kind in ["mover", "flow", "mover_firm", "mover_exact", "blocker"]:
			home = Vector2(-st.x, st.y)
		elif kind == "thruster":
			home = Vector2(0, 0)
		if not fight or me.mode == S.OPEN:
			_state = 0
			x.ward = true
			_hand(x, me, home, dt)
			return
		var their_cut: bool = int(_view["mode"]) in [S.CUT, S.THRUST]
		if _state == 2 or _state == 4:
			if _strike(me, x, dt, gap):
				if kind == "flow" and _state == 2 and _follow_up(me, rule):
					_state = 3
					_t = 0.0
				else:
					_state = 0
					_wait = rng.randf_range(0.6, 1.2)
			return
		if _state == 3:
			# the follow-up: from where the first cut ended, the moment the sword answers again
			_t += dt
			if me.mode == S.READY:
				_go(4)
			elif _t > 1.0:
				_state = 0
			return
		if _state == 1:
			# ward down, one cell over; the cut goes as the sword arrives
			_t += dt
			_hand(x, me, _from, dt)
			if me.mode == S.READY and me.p.distance_to(_from) < 0.12:
				_slop -= dt
				if (_slop <= 0.0 or kind == "mover_exact") and (kind != "mover_firm" or me.structure >= S.SETTLED):
					_go(2)
			elif _t > 1.0:
				_state = 0
			return
		if kind == "spammer":
			if gap > 1.7:
				x.move.y = 1.0
			if me.mode == S.READY and me.structure >= 0.6 and gap <= 2.3 and me.p.distance_to(Vector2(me.cell)) < 0.2:
				var lines: Array = R.lines_from(Vector2(me.cell))
				if lines.is_empty():
					_hand(x, me, Vector2(0, 1), dt)
				else:
					_from = Vector2(me.cell)
					_to = lines[rng.randi() % lines.size()]
					_go(2)
			return
		# guarding
		x.ward = true
		_hand(x, me, home, dt)
		if gap > 1.9:
			x.move.y = 1.0
		elif gap < 1.5:
			x.move.y = -1.0
		if kind == "thruster":
			# the owner's second "easy win" (2026-12-09): stand in MIDDLE, and the moment the rival takes a stance to swing
			# from (ward down, sword off the centre line), step in and thrust. Nothing else is ever thrown.
			if int(_view["mode"]) == S.READY and st.x != 0:
				x.ward = false
				x.move.y = 1.0 if gap > 1.6 else 0.0
				if me.mode == S.READY and gap <= 1.75 and me.p.distance_to(home) < 0.3:
					x.thrust = true
					cuts += 1
			return
		if their_cut or me.mode != S.WARD or me.p.distance_to(home) > 0.15 or gap > 2.2:
			return          # their cut is on its way (keep the block), or not set, or out of reach
		if kind in ["waiter", "waiter_mirror"]:
			var options: Array = [Vector2(0, -1)] if home.x == 0.0 else [Vector2(-home.x, -1), Vector2(0, -1)]
			for to: Vector2 in options:
				if _open(home, to, rule):
					_from = home
					_to = to
					_go(2)
					return
			return
		_wait -= dt
		if _wait > 0.0 or kind == "blocker":
			return
		# the mover: a neighbouring cell with a line from it that their ward, as seen, does not cover
		var picks: Array = []
		var any: Array = []
		for gy in [1, 0, -1]:
			for gx in [-1, 0, 1]:
				var b := Vector2(gx, gy)
				if maxf(absf(b.x - me.cell.x), absf(b.y - me.cell.y)) != 1.0:
					continue
				for to: Vector2 in R.lines_from(b):
					any.append([b, to])
					if _open(b, to, rule):
						picks.append([b, to])
		if picks.is_empty():
			picks = any
		if picks.is_empty():
			_wait = 0.3
			return
		var pick: Array = picks[rng.randi() % picks.size()]
		_from = pick[0]
		_to = pick[1]
		_state = 1
		_t = 0.0
		_slop = rng.randf_range(0.05, 0.15)

	func _go(state: int) -> void:
		_state = state
		_t = 0.0
		_began = false
		cuts += 1

	## The second cut of the flow: from the cell the first ended in, along another line (not the same one back).
	func _follow_up(me: GridSwordsman, rule: int) -> bool:
		if me.mode != S.REST:
			return false
		var first := (_to - _from).normalized()
		var end := _to
		var picks: Array = []
		var any: Array = []
		for to: Vector2 in R.lines_from(end):
			if absf((to - end).normalized().dot(first)) > 0.92:
				continue
			any.append(to)
			if _open(end, to, rule):
				picks.append(to)
		if picks.is_empty():
			picks = any
		if picks.is_empty():
			return false
		_from = end
		_to = picks[rng.randi() % picks.size()]
		return true

	func _strike(me: GridSwordsman, x: S.Inp, dt: float, gap: float) -> bool:
		_t += dt
		x.cut = true
		x.stroke = (_to - me.cur).limit_length(FLICK * dt)
		if gap > 1.4:
			x.move.y = 1.0
		if me.mode == S.CUT:
			_began = true
		elif _began or _t > 0.8:
			return true
		return false

	func _hand(x: S.Inp, me: GridSwordsman, target: Vector2, dt: float) -> void:
		x.stroke = (target - me.cur).limit_length(HAND * dt)


func _ok(cond: bool, what: String, detail := "") -> void:
	print("%s  ai: %s%s" % ["PASS" if cond else "FAIL", what, ("  [" + detail + "]") if detail != "" else ""])
	if not cond:
		_fails += 1


func run(d: Node) -> int:
	_d = d
	_health = d.get("_game") == "health"
	var bouts := 12
	var mirror_bouts := 12
	var proxy_bouts := 12
	var only := ""
	var show_log := false
	var fair := OS.get_cmdline_user_args().has("--fair")
	HumanProxy.OLD_WAYS = OS.get_cmdline_user_args().has("--proxy-old")
	if fair:
		mirror_bouts = 40
		proxy_bouts = 30
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--bouts="):
			bouts = maxi(1, int(arg.trim_prefix("--bouts=")))
		if arg.begins_with("--mirror-bouts="):
			mirror_bouts = maxi(1, int(arg.trim_prefix("--mirror-bouts=")))
		if arg.begins_with("--proxy-bouts="):
			proxy_bouts = maxi(1, int(arg.trim_prefix("--proxy-bouts=")))
		if arg.begins_with("--ai-only="):
			only = arg.trim_prefix("--ai-only=").to_lower()
		if arg == "--ai-log":
			show_log = true
	var seed0: int = d.get("_seed")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mirror-debug="):
			# one mirror bout and its replay with the seeds changed over, compared tick by tick: where do they part?
			var lvl := 1
			var bs := int(arg.trim_prefix("--mirror-debug="))
			_fair_reset()
			var mp := {"name": "mirror", "a": lvl, "b": lvl, "mode": 2}
			_rec = []
			_bout(mp, bs, false, false)
			var one: Array = _rec
			var pil_one: Array = _pil
			_rec = []
			_bout(mp, bs, false, false, true)
			var two: Array = _rec
			var pil_two: Array = _pil
			_rec = null
			for k in mini(one.size(), two.size()):
				var x: Array = one[k]
				var y: Array = two[k]
				var same := true
				for f in 2:
					for n in 9:
						if str(x[1 + f * 9 + n]) != str(y[1 + (1 - f) * 9 + n]):
							same = false
				if not same:
					print("mirror debug: first difference at tick %d (t=%.3f)" % [k, x[0]])
					for f in 2:
						var ma: Dictionary = x[1 + f * 9 + 7]
						var mb: Dictionary = y[1 + (1 - f) * 9 + 7]
						for key: String in ma:
							if str(ma[key]) != str(mb[key]):
								print("    fighter %d of A / %d of B: %s = %s against %s" % [f, 1 - f, key, ma[key], mb[key]])
						for n in 9:
							if n != 7 and str(x[1 + f * 9 + n]) != str(y[1 + (1 - f) * 9 + n]):
								print("    fighter %d of A / %d of B: field %d = %s against %s" % [f, 1 - f, n, x[1 + f * 9 + n], y[1 + (1 - f) * 9 + n]])
					for pp: Array in [pil_one, pil_two]:
						for q in 2:
							var rv: Rival = pp[q]
							print("  pilot %d of run %s:" % [q, "A" if pp == pil_one else "B"])
							for line: Array in rv.trace:
								if float(line[0]) > rv.get("_now") - 9999.0 and absf(float(line[0]) - float(x[0])) < 2.5:
									print("      %.3f %s" % [line[0], line[1]])
					break
			return 0
	if OS.get_cmdline_user_args().has("--feel") or OS.get_cmdline_user_args().has("--strategies"):
		# the combat-feel checks (2026-12-04) on their own: the timing and grip audit, then (--strategies) the bout table
		var strat_bouts := 30
		var strat_only := ""
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--strat-bouts="):
				strat_bouts = maxi(1, int(arg.trim_prefix("--strat-bouts=")))
			if arg.begins_with("--strat-only="):
				strat_only = arg.trim_prefix("--strat-only=").to_lower()
		var began := Time.get_ticks_msec()
		_fair_reset()
		_feel()
		if OS.get_cmdline_user_args().has("--strategies"):
			_strategies(strat_bouts, strat_only)
		print("feel test: %d failed  (%.0f s)" % [_fails, (Time.get_ticks_msec() - began) / 1000.0])
		return _fails
	var pairs: Array = []
	for lv in Rival.LEVEL_NAMES.size():
		var who: String = Rival.LEVEL_NAMES[lv].to_lower()
		for m in DUMMIES.size():
			pairs.append({"name": "%s v %s" % [who, DUMMIES[m]], "a": lv, "b": -1, "mode": m})
			if m == 1:
				pairs[pairs.size() - 1]["n"] = mini(bouts, 4)      # (these go the full time, every round: a few are enough)
		pairs.append({"name": "%s v %s" % [who, who], "a": lv, "b": lv, "mode": 2, "n": mirror_bouts})
	for ab: Array in [[1, 0], [2, 1], [2, 0]]:
		pairs.append({"name": "%s v %s" % [Rival.LEVEL_NAMES[ab[0]].to_lower(), Rival.LEVEL_NAMES[ab[1]].to_lower()], "a": ab[0], "b": ab[1], "mode": 2, "swap": true})
	for lv in Rival.LEVEL_NAMES.size():
		pairs.append({"name": "human proxy v %s" % Rival.LEVEL_NAMES[lv].to_lower(), "a": PROXY, "b": lv, "mode": 2, "n": proxy_bouts})
	if fair or only.contains("slow"):
		for lv in Rival.LEVEL_NAMES.size():
			pairs.append({"name": "slow proxy v %s" % Rival.LEVEL_NAMES[lv].to_lower(), "a": SLOW_PROXY, "b": lv, "mode": 2, "n": proxy_bouts})
	_fair_reset()
	print("ai test: %d bouts per pairing (mirrors %d, human proxy %d), seed %d, blocking rule %s, game mode %s" % [bouts, mirror_bouts, proxy_bouts, seed0, d.RULES[d.get("_rule")],
		"HEALTH (each bout is one continuous fight; w/min counts real cuts, t.out is always 0)" if _health else "rounds"])
	print("  A wins / B wins: bouts.  len: mean bout, seconds of fight time.  w/min: wounds per minute of fight.  A cuts: blocked / landed / touch / missed (missed includes clashes and cuts cancelled by being hit first), % of A's attacks")
	print("%-26s %7s %6s %6s %7s %-22s %-22s %6s %6s %5s %5s" % ["pairing", "A-B", "len s", "w/min", "A at/m", "A cuts b/l/t/m %", "B cuts b/l/t/m %", "t.out%", "idle s", "react", "edge"])
	var started := Time.get_ticks_msec()
	var index := 0
	var proxy_share: Array = [-1.0, -1.0, -1.0]
	var slow_share: Array = [-1.0, -1.0, -1.0]
	for pair: Dictionary in pairs:
		index += 1
		if only != "" and not String(pair["name"]).contains(only):
			continue
		var n: int = pair.get("n", bouts)
		var tot := _totals()
		var mirror: bool = pair["a"] == pair["b"]
		var replays := 0
		var mirrored := 0
		for b in n:
			var swap: bool = pair.get("swap", false) and b % 2 == 1
			var r := _bout(pair, seed0 * 1000 + index * 100 + b, swap, show_log and b == 0)
			_add(tot, r, swap)
			if mirror:
				# the same bout with the two rivals' seeds changed over: with no first mover it is the mirror image
				var back := _bout(pair, seed0 * 1000 + index * 100 + b, false, false, true)
				replays += 1
				if back["winner"] == 1 - int(r["winner"]) and is_equal_approx(back["time"], r["time"]) and back["wounds"] == r["wounds"]:
					mirrored += 1
				else:
					print("    not a mirror image: bout %d (seed %d): winner %d then %d, %.3f s then %.3f s, wounds %d then %d" % [b, seed0 * 1000 + index * 100 + b,
						r["winner"], back["winner"], r["time"], back["time"], r["wounds"], back["wounds"]])
		_row(pair, tot, n)
		_bounds(pair, tot, n)
		if mirror:
			_ok(mirrored == replays, "%s: seeds changed over, the bout is its own mirror image (the other side wins, to the tick)" % pair["name"], "%d of %d" % [mirrored, replays])
		if pair["a"] == PROXY:
			proxy_share[pair["b"]] = float(tot["a"]) / n
		if pair["a"] == SLOW_PROXY:
			slow_share[pair["b"]] = float(tot["a"]) / n
	_fairness(only == "", proxy_share, slow_share, proxy_bouts)
	# the same seed gives the same bout
	var first: Dictionary = pairs[9] if only == "" else pairs[0]
	for pair: Dictionary in pairs:
		if only != "" and String(pair["name"]).contains(only) and pair["a"] >= 0:
			first = pair
			break
	var one := _bout(first, seed0 * 1000 + 5, false, false)
	var two := _bout(first, seed0 * 1000 + 5, false, false)
	var other := _bout(first, seed0 * 1000 + 6, false, false)
	_ok(str(one) == str(two), "the same seed gives the same bout (%s)" % first["name"], "t=%.2f" % one["time"])
	_ok(str(one) != str(other), "another seed gives another bout", "t=%.2f against %.2f" % [one["time"], other["time"]])
	# the keys: 1 2 3 on the title and on the pause screen choose the rival and start the duel over
	d.set("_p0_level", -1)
	d.set("_title", true)
	_key(KEY_3)
	var p1: Variant = (d.get("_pilot") as Array)[1]
	_ok(d.get("_level") == 2 and d.get("_title") and p1 != null and (p1 as Rival).level == 2 and (d.get("_bout") as Bout).phase == Bout.INTRO,
		"key 3 on the title: the master, a new bout, the title stays up")
	d.set("_title", false)
	d.set("_paused", true)
	_key(KEY_1)
	p1 = (d.get("_pilot") as Array)[1]
	_ok(d.get("_level") == 0 and d.get("_paused") and (p1 as Rival).level_name() == "NOVICE", "key 1 on the pause screen: the novice, still paused")
	d.set("_paused", false)
	print("ai test: %d failed  (%.0f s)" % [_fails, (Time.get_ticks_msec() - started) / 1000.0])
	return _fails


func _totals() -> Dictionary:
	return {"a": 0, "b": 0, "unfinished": 0, "time": 0.0, "fight": 0.0, "wounds": 0, "rounds": 0, "timeouts": 0, "idle": 0.0,
		"react": 9.0, "edge": 0.0, "ignored": 0, "chain": 9.0, "att": [0, 0], "blk": [0, 0], "land": [0, 0], "touch": [0, 0], "feint": [0, 0],
		"parry": [0, 0], "clash": 0, "used": {}, "heavy": [0, 0], "broke": [0, 0], "won_rounds": [0, 0], "proxy_cuts": {}, "caught": {},
		"draws": 0, "longest": 0.0, "hits": 0, "rehit": 9.0, "left": [0.0, 0.0], "fights": []}


func _num(o: Object, field: String) -> float:
	var v: Variant = o.get(field)
	return float(v) if v != null else 0.0


func _fair_reset() -> void:
	for lv in Rival.LEVEL_NAMES.size():
		_fair[lv] = {"tell": [], "moved": [], "punish": [], "grace": [], "lull": [], "feint": [], "flow": [], "launches": 0, "slowed": 0, "slowest": 0.0, "earned": 0, "respite": []}


## One whole bout. Returns its numbers, sides as played (0 = the fighter on the player's side).
func _bout(pair: Dictionary, seed_value: int, swap: bool, show_log: bool, seeds_over := false) -> Dictionary:
	var d := _d
	var a: int = pair["a"]
	var b: int = pair["b"]
	d.set("_seed", seed_value)
	d.set("_starts", 0)
	(d.get("_rng") as RandomNumberGenerator).seed = seed_value
	d.set("_mode", pair["mode"])
	d.set("_force_bout", true)
	d.set("_practice", false)
	var factory: Callable = Callable(self, "_make_proxy") if a == PROXY else (Callable(self, "_make_slow_proxy") if a == SLOW_PROXY else Callable())
	d.set("_p0_factory", pair.get("factory", factory))      # (a scripted player of the combat-feel checks brings its own)
	d.set("_p0_level", -1 if a < 0 else (b if swap else a))
	d.set("_level", a if swap else b)
	d.set("_log", {})
	d.set("_t", 0.0)
	d.set("_p_log", [])
	var events: Array = d.get("_events")
	events.clear()
	for key: String in ["_ai_t", "_touch_cool"]:
		d.set(key, 0.0)
	for key: String in ["_ai_want", "_ai_from", "_ai_to"]:
		d.set(key, Vector2.ZERO)
	d.set("_ai_phase", 0)
	d.set("_ai_feint", false)
	for w: GridSwordsman in d.get("who"):
		w.fresh = 9.0           # place() leaves these two as they were
		w.parry_cool = 0.0
	d.call("_start")
	var bout: Bout = d.get("_bout")
	var who: Array = d.get("who")
	var pilots: Array = d.get("_pilot")
	if seeds_over:
		# as _start() made them, but each with the other's seed
		var s0: int = seed_value * 7919 + 2
		pilots[0] = Rival.new(0, a, s0 + 1)
		pilots[1] = Rival.new(1, b, s0)
		for p: Rival in pilots:
			p.health_mode = bout.is_health()
	_pil = pilots.duplicate()
	for p: Variant in pilots:
		if p is Rival:
			(p as Rival).tracing = show_log or _rec != null
	var r := {"winner": -1, "time": 0.0, "fight": 0.0, "wounds": 0, "rounds": 0, "timeouts": 0, "idle": 0.0, "edge": 0.0, "chain": 9.0,
		"att": [0, 0], "react": 9.0, "draw": false, "hits": 0, "rehit": 9.0, "left": [0.0, 0.0]}
	var health := bout.is_health()
	var hits_before := [0, 0]
	var hit_at := [-9.0, -9.0]          # health mode: when each fighter was last hit ...
	var landed_at := [-9.0, -9.0]       # ... and when each fighter's own blow last landed
	var striking := [false, false]
	# the fairness audit: each fighter's last few seconds, tick by tick, as an onlooker would have them
	var hist: Array = [[], []]          # [t, what the sword is doing (see _code), where it is, how fast it moves]
	var prev_p: Array = [who[0].p, who[1].p]
	var in_attack := [false, false]
	var feint_rest := [false, false]
	var launch: Array = [{}, {}]        # the attack under way: when the stance was shown, when the sword first moved, ...
	var strike_end := [-1.0, -1.0]      # a strike ended then, and the ward has not been seen since
	var fight_from := -1.0
	var first_launch := [true, true]
	var last_feint := [-9.0, -9.0]
	var last_contact := [-9.0, -9.0]    # when each fighter's last attack met something
	var idle := 0.0
	var last_wound := -9.0
	var wounds_before := 0
	var phase_before := bout.phase
	var seen_events := 0
	var seen_contacts := 0
	var lines: Array = []
	var t := 0.0
	while bout.phase != Bout.MATCH_END and t < CAP:
		d.call("_sim", DT)
		d.set("_stop", 0.0)          # hit-stop is for the eye only
		t += DT
		d.set("_t", t)
		if bout.phase == Bout.FIGHT:
			r["fight"] += DT
			idle += DT
			if fight_from < 0.0:
				fight_from = t
				first_launch = [true, true]
		else:
			fight_from = -1.0
			strike_end = [-1.0, -1.0]
			launch = [{}, {}]
		for i in 2:
			var w: GridSwordsman = who[i]
			var now := (w.mode == W.CUT and w.cut_s > 0.0) or w.mode == W.THRUST
			if now and not striking[i]:
				r["att"][i] += 1
				idle = 0.0
			r["edge"] = maxf(r["edge"], Vector2(w.pos.x, w.pos.z).length())
			# --- the audit
			var lv := (pilots[i] as Rival).level if pilots[i] is Rival else -1
			var attacking := w.mode == W.CUT or w.mode == W.THRUST
			if w.feinted:
				feint_rest[i] = true
				last_feint[i] = t
				launch[i] = {}
			elif w.mode != W.REST:
				feint_rest[i] = false
			if attacking and not in_attack[i] and bout.phase == Bout.FIGHT:
				# a launch: look back over what led to it
				var from: Vector2 = w.cut_from if w.mode == W.CUT else w.p
				var h: Array = hist[i]
				var k := h.size() - 1
				while k >= 0 and int(h[k][1]) in [1, 2, 3] and (h[k][2] as Vector2).distance_to(from) < 0.35:
					k -= 1
				var shown: float = h[k + 1][0] if k + 1 < h.size() else t
				# ... and before that, the sword's own journey there: every tick it was moving and getting nearer
				var first: Vector2 = h[k + 1][2] if k + 1 < h.size() else from
				var left := first.distance_to(from)
				while k >= 0 and int(h[k][1]) in [1, 4] and float(h[k][3]) > 0.3 and (h[k][2] as Vector2).distance_to(from) > left:
					left = (h[k][2] as Vector2).distance_to(from)
					k -= 1
				var moved: float = h[k + 1][0] if k + 1 < h.size() else t
				launch[i] = {"t": t, "shown": shown, "moved": moved, "open": who[1 - i].mode == W.OPEN, "feint": last_feint[i],
					"flow": w.get("flowing") == true, "after": last_contact[i]}
				if lv >= 0:
					# the combat feel rules, as they fell on the rival: was this launch slowed by a ward just lowered, or let off (earned)?
					_fair[lv]["launches"] += 1
					# (read by name, so that this test also runs on a build from before these rules, for the before / after tables)
					var lowered: float = _num(w, "lower")
					if lowered > 0.0:
						_fair[lv]["slowed"] += 1
						_fair[lv]["slowest"] = maxf(_fair[lv]["slowest"], lowered)
					elif _num(w, "earned") > 0.0 and _num(w, "ward_off") < 0.20:
						_fair[lv]["earned"] += 1
				if lv >= 0 and health and landed_at[i] > 0.0:
					_fair[lv]["respite"].append(t - float(landed_at[i]))      # its own blow landed, the fight went on: how soon the next?
					landed_at[i] = -9.0
				if lv >= 0 and first_launch[i] and fight_from >= 0.0:
					_fair[lv]["grace"].append(t - fight_from)
				first_launch[i] = false
				strike_end[i] = -1.0
			if striking[i] and not now and not w.feinted and bout.phase == Bout.FIGHT:
				strike_end[i] = t
			if strike_end[i] >= 0.0 and w.mode == W.WARD:
				if lv >= 0:
					_fair[lv]["lull"].append(t - strike_end[i])
				strike_end[i] = -1.0
			in_attack[i] = attacking
			striking[i] = now
			var speed: float = (w.p - (prev_p[i] as Vector2)).length() / DT
			prev_p[i] = w.p
			hist[i].append([t, _code(w, feint_rest[i]), w.p, speed])
			if hist[i].size() > 1200:
				hist[i] = hist[i].slice(600)
		# a rival's attack met something this tick: how long had it been on show?
		while seen_contacts < events.size():
			var ev: Array = events[seen_contacts]
			seen_contacts += 1
			var what: String = ev[1]
			var att := -1
			if int(ev[0]) == 0 and pilots[0] is HumanProxy and (what.begins_with("cut") or what.begins_with("heavy")):
				var hp: HumanProxy = pilots[0]
				hp.hits[hp.last_why] = int(hp.hits[hp.last_why]) + 1
				# ... and what the rival was doing when it was cut
				var rv: Rival = pilots[1]
				var doing: String = "%s: %s" % [hp.last_why, (d.get("_why") as Array)[1]]
				doing += ", " + ("showing a stance" if rv.get("_showing") else ("preparing" if rv.intent == "attack" else ("in its lull" if rv.get("_now") < rv.get("_down_until") else ("slipped" if rv.get("_now") < rv.get("_slip_until") else "guarding"))))
				hp.caught[doing] = int(hp.caught.get(doing, 0)) + 1
			if int(ev[0]) == 1 and pilots[0] is HumanProxy and pilots[1] is Rival and (what.begins_with("cut") or what.begins_with("heavy")):
				# the other way round: which of the rival's attacks wounded the proxy, and what the proxy was doing
				var hp2: HumanProxy = pilots[0]
				var w0: GridSwordsman = who[0]
				var doing2: String = "cutting" if hp2.get("_striking") else ("knocked open" if w0.mode == W.OPEN else ("recovering" if w0.mode == W.REST else "guarding"))
				var key2 := "%s: %s, %s" % [(pilots[1] as Rival).get("_last_kind"), (d.get("_why") as Array)[0], doing2]
				hp2.hurt[key2] = int(hp2.hurt.get(key2, 0)) + 1
			if what == "parry" or what == "turned a weak cut":
				att = 1 - int(ev[0])
			elif what.begins_with("blocked") or what.begins_with("cut") or what.begins_with("heavy") or what.begins_with("touch") \
					or what.begins_with("thrust turned") or what == "clash":
				att = int(ev[0])
			if att < 0:
				continue
			var met_before: float = last_contact[att]
			last_contact[att] = t
			if (launch[att] as Dictionary).is_empty() or not (pilots[att] is Rival):
				continue
			var l: Dictionary = launch[att]
			launch[att] = {}
			var fair: Dictionary = _fair[(pilots[att] as Rival).level]
			if l["open"]:
				fair["punish"].append(t - float(l["shown"]))
			elif l["flow"]:
				fair["flow"].append(t - met_before)      # the follow-up of the flow: announced by the cut before it
			else:
				fair["tell"].append(t - float(l["shown"]))
				fair["moved"].append(t - float(l["moved"]))
				if float(l["feint"]) > float(l["shown"]):
					fair["feint"].append(t - float(l["feint"]))
		r["idle"] = maxf(r["idle"], idle)
		if _rec != null:
			var row: Array = [t]
			for i in 2:
				var w: GridSwordsman = who[i]
				var rv: Rival = pilots[i]
				var more := {}
				for f: String in ["cur", "pv", "cut_from", "cut_dir", "cut_len", "cut_t", "cut_s", "fresh", "parry_cool", "wind_w", "e", "grip0", "chain_t", "ward_off", "home", "came", "home_t", "waggle", "prev_dir", "prev_end", "mode_t", "hold", "landed", "fling", "th", "ww", "dash_t", "grounded"]:
					var v: Variant = w.get(f)
					more[f] = snappedf(v, 0.0001) if v is float else (v.snapped(Vector2(0.0001, 0.0001)) if v is Vector2 else v)
				more["speed"] = snappedf(w.vel.length(), 0.0001)
				more["hilt"] = snappedf(w.hilt.length(), 0.0001)
				for f: String in ["intent", "kind", "_phase", "_ahead_at", "_think", "_cover", "_lag", "_hold_off", "_down_until", "_stay_until", "_flow_from", "_stopped_at", "_seen_wind", "_follow", "_parried", "_blocked_at", "_block_bad", "_slip_until", "_shown", "_arrived", "_h_pick", "_foe_shown_at", "_foe_struck_at"]:
					var v: Variant = rv.get(f)
					more["R" + f] = snappedf(v, 0.0001) if v is float else v
				more["Rheard"] = (rv.get("_heard") as Array).size()
				more["Rstims"] = (rv.get("_stims") as Array).size()
				more["Rrng"] = rv.rng.state
				row.append_array([w.mode, w.p.snapped(Vector2(0.0001, 0.0001)), snappedf(w.structure, 0.0001), w.cell, snappedf(w.posture, 0.0001), w.chain, snappedf(w.earned, 0.001), more, snappedf(w.pos.length(), 0.0001)])
			(_rec as Array).append(row)
		var wounds_now := bout.wounds[0] + bout.wounds[1]
		if wounds_now > wounds_before:
			r["wounds"] += wounds_now - wounds_before
			if t - last_wound > DT * 1.5 and not health:
				r["chain"] = minf(r["chain"], t - last_wound)
			last_wound = t
		wounds_before = wounds_now
		if health:
			for i in 2:
				if bout.hits[i] > int(hits_before[i]):
					r["hits"] += bout.hits[i] - int(hits_before[i])
					r["rehit"] = minf(r["rehit"], t - float(hit_at[i]))      # two hits on the same fighter: how close?
					hit_at[i] = t
					landed_at[1 - i] = t
					strike_end[i] = -1.0       # (hit in its own lull: the lull was used, and it guards as soon as it can)
					strike_end[1 - i] = -1.0   # (the lull is owed after a strike that did not land; the rounds mode's break did this)
					idle = 0.0
				hits_before[i] = bout.hits[i]
		if bout.phase != phase_before:
			if bout.phase == Bout.ROUND_END:
				r["rounds"] += 1
				if bout.wounds[0] < Bout.WOUNDS_TO_LOSE and bout.wounds[1] < Bout.WOUNDS_TO_LOSE and not bout.sudden:
					r["timeouts"] += 1
			if show_log:
				lines.append([t, "-- %s  round %d  wounds %s  rounds %s" % [Bout.PHASE_NAMES[bout.phase], bout.round_no, bout.wounds, bout.rounds]])
			phase_before = bout.phase
			if bout.phase == Bout.INTRO or bout.phase == Bout.FIGHT:
				wounds_before = bout.wounds[0] + bout.wounds[1]
		if show_log:
			while seen_events < events.size():
				var ev: Array = events[seen_events]
				seen_events += 1
				lines.append([t, "      %s: %s   (gap %.2f)" % ["P0" if ev[0] == 0 else "P1", ev[1], (who[0].pos - who[1].pos).length()]])
	r["winner"] = bout.winner
	r["draw"] = bout.phase == Bout.MATCH_END and bout.winner < 0
	r["left"] = [bout.health[0], bout.health[1]]
	r["time"] = t
	r["ignored"] = bout.ignored
	r["log"] = (d.get("_log") as Dictionary).duplicate()
	r["used"] = [{}, {}]
	r["won_rounds"] = [bout.rounds[0], bout.rounds[1]]
	r["proxy_cuts"] = {}
	if pilots[0] is HumanProxy:
		var hp: HumanProxy = pilots[0]
		for key: String in hp.cuts:
			r["proxy_cuts"][key] = hp.cuts[key]
			r["proxy_cuts"][key + ", wounding"] = hp.hits[key]
		r["caught"] = hp.caught.duplicate()
		r["hurt"] = hp.hurt.duplicate()
	for i in 2:
		if pilots[i] is Rival:
			var p: Rival = pilots[i]
			r["react"] = minf(r["react"], p.audit_min)
			r["used"][i] = p.used.duplicate()
			if show_log:
				for line: Array in p.trace:
					lines.append([line[0], "P%d %s plans: %s" % [i, p.level_name().to_lower(), line[1]]])
	if show_log:
		lines.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
		print("---- %s, seed %d: P0 is %s, P1 is %s" % [pair["name"], seed_value, _who(pilots[0], pair), _who(pilots[1], pair)])
		for line: Array in lines.slice(0, 140):
			print("  %6.2f  %s" % [line[0], line[1]])
		print("---- (%d lines in all) winner P%d after %.1f s" % [lines.size(), bout.winner, t])
	return r


func _who(p: Variant, pair: Dictionary) -> String:
	return String(p.level_name()).to_lower() if p != null else DUMMIES[pair["mode"]]


## What a fighter's sword is doing, for the audit: 1 held in a stance with the ward down, 2 drawn back for a cut,
## 3 let go again (a feint's short recovery), 4 warding, 0 anything else (striking, recovering, knocked open).
func _code(w: GridSwordsman, feint_rest: bool) -> int:
	match w.mode:
		W.READY: return 1
		W.CUT: return 2 if w.cut_s <= 0.0 else 0
		W.REST: return 3 if feint_rest else 0
		W.WARD: return 4
	return 0


func _stat(values: Array) -> String:
	if values.is_empty():
		return "none"
	var v := values.duplicate()
	v.sort()
	return "min %.2f  median %.2f  (n=%d)" % [v[0], v[v.size() / 2], v.size()]


## The fairness numbers of the whole run, by level, and what they are held to.
func _fairness(whole_run: bool, proxy_share: Array, slow_share: Array, proxy_bouts: int) -> void:
	print("fairness, by level (seconds; measured from the fight, every pairing of this run):")
	for lv: int in _fair:
		var f: Dictionary = _fair[lv]
		var who: String = Rival.LEVEL_NAMES[lv].to_lower()
		print("  %-7s tell, first movement to contact: %s" % [who, _stat(f["moved"])])
		print("          settle, stance shown to contact: %s" % _stat(f["tell"]))
		print("          feint to the real cut landing:   %s" % _stat(f["feint"]))
		print("          punishes of an open sword:       %s" % _stat(f["punish"]))
		print("          restart to first launch:         %s" % _stat(f["grace"]))
		print("          ward down after a strike:        %s" % _stat(f["lull"]))
		print("          flow: a cut meeting something, to its follow-up landing: %s" % _stat(f["flow"]))
		print("          launches slowed by a ward just lowered: %d of %d (by %.2f s at most);  out of the ward at once, the counter earned: %d" % [
			f["slowed"], f["launches"], f["slowest"], f["earned"]])
		if not (f["flow"] as Array).is_empty():
			_ok((f["flow"] as Array).min() >= FLOW_TELL[lv] - 0.001, "%s: no follow-up lands sooner than %.2f s after the cut before it met something" % [who, FLOW_TELL[lv]], "least %.3f" % (f["flow"] as Array).min())
		if (f["tell"] as Array).is_empty():
			continue
		_ok((f["moved"] as Array).min() >= TELL[lv] - 0.001, "%s: no attack lands sooner than %.2f s after the sword first moves toward its stance" % [who, TELL[lv]], "least %.3f" % (f["moved"] as Array).min())
		_ok((f["tell"] as Array).min() >= SETTLE[lv] - 0.001, "%s: no attack lands sooner than %.2f s after the ward comes down in that stance" % [who, SETTLE[lv]], "least %.3f" % (f["tell"] as Array).min())
		if not (f["grace"] as Array).is_empty():
			_ok((f["grace"] as Array).min() >= GRACE[lv] - 0.001, "%s: nothing is launched in the first %.1f s after a restart" % [who, GRACE[lv]], "least %.2f" % (f["grace"] as Array).min())
		if _health:
			print("          health: its blow landing to its next launch: %s" % _stat(f["respite"]))
			if not (f["respite"] as Array).is_empty():
				_ok((f["respite"] as Array).min() >= RESPITE[lv] - 0.001, "%s: after its own blow lands, nothing is launched for %.1f s" % [who, RESPITE[lv]], "least %.2f" % (f["respite"] as Array).min())
		if LULL[lv] > 0.0 and not (f["lull"] as Array).is_empty():
			_ok((f["lull"] as Array).min() >= LULL[lv] - 0.001, "%s: after a strike that did not wound, the ward stays down %.1f s or more" % [who, LULL[lv]], "least %.2f" % (f["lull"] as Array).min())
	if slow_share.min() >= 0.0:
		print("slow proxy,  share of bouts won (no target): novice %.0f %%   adept %.0f %%   master %.0f %%   [%d bouts each]" % [
			slow_share[0] * 100.0, slow_share[1] * 100.0, slow_share[2] * 100.0, proxy_bouts])
	if proxy_share.min() < 0.0:
		return
	print((("health mode, human proxy, share of FIGHTS won (the bands in brackets are the rounds mode's, shown for comparison): novice" if _health else "human proxy, share of bouts won (target): novice") + " %.0f %% (55-70)   adept %.0f %% (35-50)   master %.0f %% (15-30)   [%d bouts each]") % [
		proxy_share[0] * 100.0, proxy_share[1] * 100.0, proxy_share[2] * 100.0, proxy_bouts])
	if _health:
		# The bands were set for the rounds mode. In the health mode the shares are reported, and only this is held: the
		# novice is the easiest of the three (adept and master are within sampling of each other for this proxy, which
		# holds its ward up all the time and so wears its own guard down: see README "Game modes")
		if proxy_bouts >= 30 and whole_run:
			_ok(proxy_share[0] > proxy_share[1] and proxy_share[0] > proxy_share[2] and proxy_share[0] >= 0.5, "health: human proxy: the novice is the easiest level, and beatable more often than not",
				"%.0f / %.0f / %.0f %%" % [proxy_share[0] * 100.0, proxy_share[1] * 100.0, proxy_share[2] * 100.0])
		return
	if proxy_bouts >= 30 and whole_run:
		# The novice is held only to the lower end: it cannot be brought into its band while it must also show every
		# attack for 0.85 s, attack seldom and stand open after its own cut (the proxy blocks what it is shown and
		# cuts into every lull). It is above the band, and the run says so.
		if proxy_share[0] > PROXY_BAND[0][1]:
			print("NOTE  ai: human proxy v novice: %.0f %% of bouts, above the 55-70 %% band (see the comment in rival_test.gd)" % (proxy_share[0] * 100.0))
		_ok(proxy_share[0] >= PROXY_BAND[0][0] - PROXY_SLACK, "human proxy v novice: wins more often than not (55 % or more, less 12 points of sampling)", "%.0f %%" % (proxy_share[0] * 100.0))
		for lv in [1, 2]:
			var band: Array = PROXY_BAND[lv]
			_ok(proxy_share[lv] >= band[0] - PROXY_SLACK and proxy_share[lv] <= band[1] + PROXY_SLACK,
				"human proxy v %s: bouts won within %d points of the %.0f-%.0f %% band" % [Rival.LEVEL_NAMES[lv].to_lower(), int(PROXY_SLACK * 100.0), band[0] * 100.0, band[1] * 100.0],
				"%.0f %%" % (proxy_share[lv] * 100.0))
		_ok(proxy_share[0] > proxy_share[1] and proxy_share[1] > proxy_share[2], "human proxy: each level is harder than the one below")


func _count(log: Dictionary, prefix: String) -> int:
	var n := 0
	for key: String in log:
		if key.begins_with(prefix):
			n += int(log[key])
	return n


## Add one bout to the pairing's totals, as A and B (not as sides).
func _add(tot: Dictionary, r: Dictionary, swap: bool) -> void:
	var side_a := 1 if swap else 0
	tot["longest"] = maxf(tot["longest"], r["fight"])
	tot["fights"].append(r["fight"])
	tot["hits"] += r["hits"]
	tot["rehit"] = minf(tot["rehit"], r["rehit"])
	tot["left"][0] += r["left"][side_a]
	tot["left"][1] += r["left"][1 - side_a]
	if r["draw"]:
		tot["draws"] += 1
	elif r["winner"] < 0:
		tot["unfinished"] += 1
	elif r["winner"] == side_a:
		tot["a"] += 1
	else:
		tot["b"] += 1
	for key: String in ["time", "fight", "wounds", "rounds", "timeouts", "ignored"]:
		tot[key] += r[key]
	tot["won_rounds"][0] += r["won_rounds"][side_a]
	tot["won_rounds"][1] += r["won_rounds"][1 - side_a]
	for key: String in r["proxy_cuts"]:
		tot["proxy_cuts"][key] = int(tot["proxy_cuts"].get(key, 0)) + int(r["proxy_cuts"][key])
	for key: String in r.get("caught", {}):
		tot["caught"][key] = int(tot["caught"].get(key, 0)) + int(r["caught"][key])
	if not tot.has("hurt"):
		tot["hurt"] = {}
	for key: String in r.get("hurt", {}):
		tot["hurt"][key] = int(tot["hurt"].get(key, 0)) + int(r["hurt"][key])
	tot["idle"] = maxf(tot["idle"], r["idle"])
	tot["react"] = minf(tot["react"], r["react"])
	tot["edge"] = maxf(tot["edge"], r["edge"])
	tot["chain"] = minf(tot["chain"], r["chain"])
	var log: Dictionary = r["log"]
	for k in 2:
		var side := side_a if k == 0 else 1 - side_a
		var me := "you " if side == 0 else "dummy "
		var them := "dummy " if side == 0 else "you "
		tot["att"][k] += r["att"][side]
		tot["blk"][k] += _count(log, me + "blocked") + int(log.get(them + "parry", 0)) + int(log.get(me + "thrust turned aside", 0)) + int(log.get(them + "turned a weak cut", 0))
		tot["land"][k] += _count(log, me + "cut") + _count(log, me + "heavy cut")
		tot["heavy"][k] += _count(log, me + "heavy cut")
		tot["touch"][k] += _count(log, me + "touch")
		tot["feint"][k] += int(log.get(me + "feint", 0))
		tot["parry"][k] += int(log.get(me + "parry", 0))
		tot["broke"][k] += int(log.get(me + "ward broken", 0))
	tot["clash"] += _count(log, "you clash") + _count(log, "dummy clash")
	var used: Dictionary = r["used"][side_a]
	for key: String in used:
		tot["used"][key] = int(tot["used"].get(key, 0)) + int(used[key])


func _shares(tot: Dictionary, k: int) -> String:
	var n: int = tot["att"][k]
	if n == 0:
		return "none"
	var blk: float = 100.0 * tot["blk"][k] / n
	var land: float = 100.0 * tot["land"][k] / n
	var touch: float = 100.0 * tot["touch"][k] / n
	return "%d: %.0f/%.0f/%.0f/%.0f" % [n, blk, land, touch, maxf(0.0, 100.0 - blk - land - touch)]


func _row(pair: Dictionary, tot: Dictionary, bouts: int) -> void:
	var minutes: float = maxf(tot["fight"], 1.0) / 60.0
	print("%-26s %7s %6.1f %6.1f %7.1f %-22s %-22s %6.0f %6.1f %5.2f %5.2f" % [pair["name"], "%d-%d" % [tot["a"], tot["b"]], tot["fight"] / bouts,
		tot["wounds"] / minutes, tot["att"][0] / minutes, _shares(tot, 0), _shares(tot, 1), 100.0 * tot["timeouts"] / maxi(1, tot["rounds"]),
		tot["idle"], tot["react"], tot["edge"]])
	print("    A: %s  feints %d  parries %d  heavy cuts %d  wards broken %d   |   B: feints %d  parries %d  heavy cuts %d  wards broken %d   |   clashes %d" % [
		str(tot["used"]).replace("\"", ""), tot["feint"][0], tot["parry"][0], tot["heavy"][0], tot["broke"][0],
		tot["feint"][1], tot["parry"][1], tot["heavy"][1], tot["broke"][1], tot["clash"]])
	if _health:
		var fights: Array = (tot["fights"] as Array).duplicate()
		fights.sort()
		print("    health: fight mean %.1f s, median %.1f s, longest %.1f s;  hits %.1f a minute (touches %d of %d);  least time between two hits on one fighter %s;  health left, mean: A %.0f  B %.0f;  both fell %d" % [
			tot["fight"] / bouts, fights[fights.size() / 2], tot["longest"], tot["hits"] / minutes, tot["touch"][0] + tot["touch"][1], tot["hits"],
			"%.2f s" % tot["rehit"] if tot["rehit"] < 9.0 else "none", tot["left"][0] / bouts, tot["left"][1] / bouts, tot["draws"]])
	if pair["a"] < 0:
		print("    the proxy won %.0f %% of bouts, %d of %d rounds; its cuts, by what it saw: %s" % [100.0 * tot["a"] / bouts, tot["won_rounds"][0],
			tot["won_rounds"][0] + tot["won_rounds"][1], str(tot["proxy_cuts"]).replace("\"", "")])
		var keys: Array = tot["caught"].keys()
		keys.sort_custom(func(x: String, y: String) -> bool: return int(tot["caught"][x]) > int(tot["caught"][y]))
		var parts: Array = []
		for key: String in keys.slice(0, 9):
			parts.append("%d %s" % [tot["caught"][key], key])
		print("    how the rival was wounded (the proxy's reason: the rival's guard, what it was doing): %s" % ", ".join(parts))
		var hurt: Dictionary = tot.get("hurt", {})
		keys = hurt.keys()
		keys.sort_custom(func(x: String, y: String) -> bool: return int(hurt[x]) > int(hurt[y]))
		parts = []
		for key: String in keys.slice(0, 9):
			parts.append("%d %s" % [hurt[key], key])
		print("    how the proxy was wounded (the rival's attack: the proxy's guard, what it was doing): %s" % ", ".join(parts))


func _bounds(pair: Dictionary, tot: Dictionary, bouts: int) -> void:
	var name: String = pair["name"]
	var minutes: float = maxf(tot["fight"], 1.0) / 60.0
	var mirror: bool = pair["a"] == pair["b"]
	var proxy: bool = pair["a"] < 0
	var bad: Array = []
	if tot["unfinished"] > 0:
		bad.append("%d bout(s) not over after %d s" % [tot["unfinished"], int(CAP)])
	if tot["ignored"] > 0:
		bad.append("%d wound(s) outside FIGHT" % tot["ignored"])
	if tot["chain"] < Bout.BREAK_TIME - 0.05:
		bad.append("two wounds %.2f s apart: a chain" % tot["chain"])
	if _health and tot["rehit"] < float(Bout.STAGGER["touch"]) + Bout.MERCY - 0.01:
		bad.append("two hits on one fighter %.2f s apart" % tot["rehit"])
	var rate: float = tot["att"][1 if proxy else 0] / minutes       # the rival's attacks (against the proxy it is B)
	var least := 3.0 if (pair["b"] if proxy else pair["a"]) == 0 else 6.0     # the novice attacks seldom, on purpose (2026-12-02)
	if rate < least:
		bad.append("the rival attacks only %.1f times a minute" % rate)
	if tot["idle"] > 12.0:
		bad.append("nobody attacked for %.1f s" % tot["idle"])
	if tot["react"] < Rival.FLOOR - 0.002:
		bad.append("reacted in %.3f s" % tot["react"])
	if tot["edge"] > W.ARENA + 0.01:
		bad.append("left the arena: %.2f m" % tot["edge"])
	# (not held against the dummy that wards whatever stance it is shown, 0.2 s later: since every attack is shown
	# first, it blocks them all, and the rival takes those rounds on the clock, by the posture its cuts cost)
	var turtle: bool = pair["b"] == -1 and pair["mode"] == 1
	# Two rivals of whom one is the novice: both show their attacks and the novice attacks seldom, so more of their
	# rounds go the full minute (36 to 39 % measured, 2026-12-02): held to 50 % there, 34 % elsewhere as before.
	var slow_pair: bool = pair["a"] >= 0 and pair["b"] >= 0 and (pair["a"] == 0 or pair["b"] == 0)
	if not turtle and 100.0 * tot["timeouts"] / maxi(1, tot["rounds"]) > (50.0 if slow_pair else 34.0):
		bad.append("%d of %d rounds ran out of time" % [tot["timeouts"], tot["rounds"]])
	var share := float(tot["a"]) / bouts
	if pair["b"] < 0 and pair["mode"] != 2 and share < 0.9:
		bad.append("A must beat a dummy that does not attack first: %.0f %%" % (share * 100.0))
	if pair["b"] < 0 and pair["mode"] == 2 and pair["a"] > 0 and share < 0.6:
		bad.append("A should beat the drill attacker more often than not: %.0f %%" % (share * 100.0))
	if mirror and bouts >= 40 and (share < 0.25 or share > 0.75):
		bad.append("a mirror match is lopsided by side: %.0f %%" % (share * 100.0))
	elif mirror and bouts >= 8 and (share < 0.1 or share > 0.9):
		bad.append("a mirror match is lopsided by side: %.0f %%" % (share * 100.0))
	if pair.get("swap", false) and bouts >= 8 and share < 0.5:
		bad.append("the higher level loses more than it wins: %.0f %%" % (share * 100.0))
	_ok(bad.is_empty(), name, ", ".join(bad))


func _key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	_d.call("_unhandled_input", ev)


# ---------------------------------------------------------------- combat feel (--ai-test --feel | --strategies)

const STRATEGIES := [["human proxy", "", 0.0], ["waiter (top)", "waiter", 0.20], ["waiter (mirror)", "waiter_mirror", 0.20],
	["waiter (top), instant", "waiter", 0.0], ["mover", "mover", 0.22], ["flow", "flow", 0.22], ["spammer", "spammer", 0.22],
	["mover, waits for a firm grip", "mover_firm", 0.22], ["mover, cuts on the tick of arrival", "mover_exact", 0.22],
	["blocker (never cuts)", "blocker", 0.22], ["thruster (MIDDLE, thrusts at a shown stance)", "thruster", 0.22], ["waiter (top), 0.12 s", "waiter", 0.12],
	["waiter (top), 0.16 s", "waiter", 0.16]]
const WAITER_CAP := [1.0, 0.40, 0.25]       # the waiter's share of bouts, at most, by level (the novice is not held)

var _fw: Array = []
var _inp: Array = []
var _ev: Array = []
var _pin := 0.0                 # > 0: both fighters are put back this far apart after every tick (cuts are judged standing)
var _ft := 0.0


## Bout win rates of each scripted way of playing against each level, with fixed seeds.
func _strategies(bouts: int, only: String) -> void:
	var seed0: int = _d.get("_seed")
	print("strategies: %d bouts each, seed %d, blocking rule %s. Share of bouts won by the scripted player (A), rounds won, and its cuts: blocked / landed / touch / missed %%" % [
		bouts, seed0, _d.RULES[_d.get("_rule")]])
	var share := {}
	for k in STRATEGIES.size():
		var s: Array = STRATEGIES[k]
		if only != "" and not String(s[0]).contains(only):
			continue
		share[s[0]] = [0.0, 0.0, 0.0]
		for lv in Rival.LEVEL_NAMES.size():
			var pair := {"name": "%s v %s" % [s[0], Rival.LEVEL_NAMES[lv].to_lower()], "a": PROXY, "b": lv, "mode": 2}
			if s[1] != "":
				pair["factory"] = func(seed_value: int) -> Scripted: return Scripted.new(s[1], seed_value, s[2])
			var tot := _totals()
			for b in bouts:
				_add(tot, _bout(pair, seed0 * 1000 + 5000 + k * 300 + lv * 100 + b, false, b == 0 and OS.get_cmdline_user_args().has("--ai-log")), false)
			share[s[0]][lv] = float(tot["a"]) / bouts
			print("  %-34s %3d-%-3d %4.0f %%   rounds %3d-%-3d  len %5.1f s  t.out %3.0f %%  A cuts %-22s  rival cuts %-22s parried by rival %d" % [pair["name"], tot["a"], tot["b"],
				100.0 * tot["a"] / bouts, tot["won_rounds"][0], tot["won_rounds"][1], tot["fight"] / bouts, 100.0 * tot["timeouts"] / maxi(1, tot["rounds"]),
				_shares(tot, 0), _shares(tot, 1), tot["parry"][1]])
			if _health:
				print("      health: fight mean %.1f s, longest %.1f s;  health left, mean: scripted %.0f  rival %.0f;  wards broken: the scripted player's %d, the rival's %d;  not over after %d s: %d;  both fell %d" % [
					tot["fight"] / bouts, tot["longest"], tot["left"][0] / bouts, tot["left"][1] / bouts, tot["broke"][1], tot["broke"][0], int(CAP), tot["unfinished"], tot["draws"]])
				_ok(tot["unfinished"] == 0, "health: %s: every fight ends" % pair["name"], "longest %.1f s" % tot["longest"])
				if s[1] in ["spammer", "blocker"]:
					_ok(tot["a"] * 10 <= bouts, "health: the %s does not win against the %s (one fight in ten at most)" % [s[1], Rival.LEVEL_NAMES[lv].to_lower()], "%d of %d" % [tot["a"], bouts])
	print("strategies, share of bouts won (novice / adept / master):")
	var best_other := -1.0
	var best_name := ""
	var best_waiter := -1.0
	for key: String in share:
		var v: Array = share[key]
		var mean: float = (v[0] + v[1] + v[2]) / 3.0
		print("  %-26s %4.0f %%  %4.0f %%  %4.0f %%    mean %4.0f %%" % [key, v[0] * 100.0, v[1] * 100.0, v[2] * 100.0, mean * 100.0])
		if key.begins_with("waiter"):
			if not key.contains("instant") and not key.contains(" s"):      # (those two are faster than a person reacts: shown, not held)
				best_waiter = maxf(best_waiter, mean)
				for lv in [1, 2]:
					_ok(v[lv] <= WAITER_CAP[lv] + 0.001, "%s wins no more than %.0f %% of bouts against the %s" % [key, WAITER_CAP[lv] * 100.0, Rival.LEVEL_NAMES[lv].to_lower()], "%.0f %%" % (v[lv] * 100.0))
		elif mean > best_other and not key.begins_with("blocker"):
			best_other = mean
			best_name = key
	if best_waiter >= 0.0 and best_other >= 0.0:
		_ok(best_waiter < best_other, "waiting behind the ward is not the best scripted way to play", "waiter %.0f %%, best other (%s) %.0f %%" % [best_waiter * 100.0, best_name, best_other * 100.0])


## Two fighters alone, both inputs written here, no bout: `bare` = nobody's guard stops anything.
func _arena(gap: float, bare: bool, pin := false) -> void:
	var d := _d
	d.set("_scripted", true)
	d.set("_practice", true)
	d.set("_force_bout", false)
	d.set("_p0_factory", Callable())
	d.set("_p0_level", -1)
	d.set("_mode", 0)
	d.call("_start")
	_fw = d.get("who")
	_inp = d.get("inp")
	_ev = d.get("_events")
	_pin = gap if pin else 0.0
	_fw[0].place(Vector3(0, 0, gap * 0.5), Vector3(0, 0, -1))
	_fw[1].place(Vector3(0, 0, -gap * 0.5), Vector3(0, 0, 1))
	for i in 2:
		_fw[i].fresh = 9.0
		_fw[i].parry_cool = 0.0
		var x: W.Inp = _inp[i]
		x.move = Vector2.ZERO
		x.stroke = Vector2.ZERO
		x.cut = false
		x.ward = false
		x.thrust = false
	d.set("_bare", bare)
	d.set("_last", "")
	_ev.clear()
	_ft = 0.0


func _tick(n := 1) -> void:
	for k in n:
		_d.call("_sim", DT)
		_d.set("_stop", 0.0)
		_ft += DT
		if _pin > 0.0:
			for i in 2:
				_fw[i].pos = Vector3(0, 0, _pin * (0.5 if i == 0 else -0.5))
				_fw[i].vel = Vector3.ZERO


## Fighter i's cursor toward a point of the grid for n ticks at a hand's pace; with `stop_near`, until the sword is there.
func _move(i: int, target: Vector2, n: int, rate := 8.0, stop_near := false) -> Dictionary:
	var w: GridSwordsman = _fw[i]
	var x: W.Inp = _inp[i]
	var low := w.structure
	var took := 0
	for k in n:
		x.stroke = (target - w.cur).limit_length(rate * DT)
		_tick()
		took += 1
		low = minf(low, w.structure)
		if stop_near and w.p.distance_to(target) < 0.12:
			break
	x.stroke = Vector2.ZERO
	return {"low": low, "ticks": took, "grip": w.structure}


## One cut by fighter i from where its sword is to `to`, cut button down now. What came of it, read from the fight.
func _cut(i: int, to: Vector2, feint := false) -> Dictionary:
	var w: GridSwordsman = _fw[i]
	var x: W.Inp = _inp[i]
	var out := {"pressed": _ft, "launched": -1.0, "struck": -1.0, "contact": -1.0, "grip0": -1.0, "power": 0.0, "event": "nothing", "said": "", "from": w.p}
	var seen := _ev.size()
	var began := false
	for k in 150:
		x.cut = not (feint and w.mode == W.CUT)
		x.stroke = (to - w.cur).limit_length(18.0 * DT)
		_tick()
		if w.mode == W.CUT:
			if not began:
				began = true
				out["launched"] = _ft
				out["grip0"] = w.grip0
			if w.cut_s > 0.0:
				if out["struck"] < 0.0:
					out["struck"] = _ft
				out["power"] = maxf(out["power"], w.power(0.7, 0.0))      # the outer blade, standing
		while seen < _ev.size():
			var ev: Array = _ev[seen]
			seen += 1
			var what: String = ev[1]
			if out["contact"] < 0.0 and ((int(ev[0]) == i and what != "feint" and not what.begins_with("beat")) or (int(ev[0]) != i and what == "parry")):
				out["contact"] = _ft
				out["event"] = what
				out["said"] = _d.get("_last")
		if began and w.mode != W.CUT:
			break
	x.cut = false
	x.stroke = Vector2.ZERO
	return out


func _until_ready(i: int, limit := 240) -> float:
	var t0 := _ft
	var w: GridSwordsman = _fw[i]
	var n := 0
	while w.mode != W.READY and n < limit:
		_tick()
		n += 1
	return _ft - t0


func _line(what: String, c: Dictionary) -> String:
	return "%-46s grip at launch %.2f  power standing %.2f  -> %s" % [what, c["grip0"], c["power"], c["event"]]


## The measurements behind the combat feel revision of 2026-12-04, all from per-tick state through the real fight loop.
func _feel() -> void:
	var cut_power: float = _d.CUT
	print("feel: timing out of a ward, and grip (blocking rule %s; fighters 1.45 m apart)" % _d.RULES[_d.get("_rule")])
	# --- A: ward released and cut at once, nobody having attacked
	_arena(1.45, true)
	(_inp[0] as W.Inp).ward = true
	_move(0, Vector2(0, 1), 90)
	(_inp[0] as W.Inp).ward = false
	var t0 := _ft
	var plain := _cut(0, Vector2(0, -1))
	print("  ward released, cut HIGH > LOW at once:        release to launch %.3f s, to the strike %.3f s, to contact %.3f s   %s" % [
		plain["launched"] - t0, plain["struck"] - t0, plain["contact"] - t0, _line("", plain).strip_edges()])
	# ... and after waiting a quarter of a second with the ward down
	_arena(1.45, true)
	(_inp[0] as W.Inp).ward = true
	_move(0, Vector2(0, 1), 90)
	(_inp[0] as W.Inp).ward = false
	t0 = _ft
	_tick(30)
	var t1 := _ft
	var waited := _cut(0, Vector2(0, -1))
	print("  ward down for 0.25 s first, then the cut:      release to contact %.3f s, cut button to contact %.3f s" % [waited["contact"] - t0, waited["contact"] - t1])
	# --- A, the earned counter: fighter 1 cuts into fighter 0's ward, and 0 cuts back the tick after the block
	_arena(1.45, false)
	(_inp[0] as W.Inp).ward = true
	_move(1, Vector2(0, 1), 60)
	_move(0, Vector2(0, 1), 60)
	var n0 := _ev.size()
	var x1: W.Inp = _inp[1]
	var blocked := false
	for k in 120:
		x1.cut = true
		x1.stroke = (Vector2(0, -1) - _fw[1].cur).limit_length(18.0 * DT)
		_tick()
		for ev: Array in _ev.slice(n0):
			if int(ev[0]) == 1 and String(ev[1]).begins_with("blocked"):
				blocked = true
		if blocked:
			break
	x1.cut = false
	x1.stroke = Vector2.ZERO
	(_inp[0] as W.Inp).ward = false
	t0 = _ft
	var counter := _cut(0, Vector2(0, -1))
	print("  the same cut the tick after blocking a cut:    release to launch %.3f s, to the strike %.3f s, to contact %.3f s   %s  (their sword: %s)" % [
		counter["launched"] - t0, counter["struck"] - t0, counter["contact"] - t0, _line("", counter).strip_edges(), "blocked first" if blocked else "NO BLOCK HAPPENED"])
	# ... and the same counter half a second after the block: the moment has passed
	_arena(1.45, false)
	(_inp[0] as W.Inp).ward = true
	_move(1, Vector2(0, 1), 60)
	_move(0, Vector2(0, 1), 60)
	n0 = _ev.size()
	blocked = false
	for k in 120:
		x1.cut = true
		x1.stroke = (Vector2(0, -1) - _fw[1].cur).limit_length(18.0 * DT)
		_tick()
		for ev: Array in _ev.slice(n0):
			if int(ev[0]) == 1 and String(ev[1]).begins_with("blocked"):
				blocked = true
		if blocked:
			break
	x1.cut = false
	x1.stroke = Vector2.ZERO
	_tick(66)
	(_inp[0] as W.Inp).ward = false
	t0 = _ft
	var late := _cut(0, Vector2(0, -1))
	print("  the same cut 0.55 s after the block:           release to contact %.3f s" % [late["contact"] - t0])
	var thrust_t := [0.0, 0.0]
	for n in 2:
		# a thrust out of the ward: plain, then earned
		_arena(1.45, n == 0)
		(_inp[0] as W.Inp).ward = true
		_move(0, Vector2.ZERO, 60)
		if n == 1:
			_move(1, Vector2(0, 1), 60)
			n0 = _ev.size()
			blocked = false
			for k in 120:
				x1.cut = true
				x1.stroke = (Vector2(0, -1) - _fw[1].cur).limit_length(18.0 * DT)
				_tick()
				for ev: Array in _ev.slice(n0):
					if int(ev[0]) == 1 and String(ev[1]).begins_with("blocked"):
						blocked = true
				if blocked:
					break
			x1.cut = false
			x1.stroke = Vector2.ZERO
		(_inp[0] as W.Inp).ward = false
		t0 = _ft
		n0 = _ev.size()
		_tick()
		(_inp[0] as W.Inp).thrust = true
		for k in 120:
			_tick()
			if _ev.size() > n0 and thrust_t[n] == 0.0:
				for ev: Array in _ev.slice(n0):
					if int(ev[0]) == 0:
						thrust_t[n] = _ft - t0
			if thrust_t[n] > 0.0:
				break
	print("  a thrust out of the ward:                      release to contact %.3f s; after blocking a cut %.3f s" % [thrust_t[0], thrust_t[1]])
	_ok(plain["contact"] - t0 > -99.0 and plain["contact"] - plain["pressed"] >= 0.30, "a cut straight out of a held ward needs 0.30 s or more to arrive", "%.3f s" % (plain["contact"] - plain["pressed"]))
	_ok(plain["power"] >= cut_power and String(plain["event"]).begins_with("cut"), "... and is not weakened: it wounds", "%.2f, %s" % [plain["power"], plain["event"]])
	_ok(counter["contact"] > 0.0 and counter["contact"] - counter["pressed"] <= 0.22 and blocked, "the earned counter: the same cut right after a block arrives within 0.22 s", "%.3f s" % (counter["contact"] - counter["pressed"]))
	_ok(late["contact"] - late["pressed"] >= 0.30, "... but not half a second later: the delay is back", "%.3f s" % (late["contact"] - late["pressed"]))
	_ok(thrust_t[0] >= thrust_t[1] + 0.15, "a thrust out of the ward is slower too, unless earned", "%.3f against %.3f s" % [thrust_t[0], thrust_t[1]])

	# --- B: one step keeps the grip
	print("feel: grip while the sword changes stance (the cut is launched the tick the sword arrives; fighters pinned 1.45 m apart, nobody guards)")
	var cases := [
		["one cell up: MIDDLE > HIGH, cut to LOW", [Vector2(0, 0)], Vector2(0, 1), Vector2(0, -1), true],
		["one cell diagonally: MIDDLE > SHOULDER", [Vector2(0, 0)], Vector2(1, 1), Vector2(-1, -1), true],
		["one cell sideways: HIGH > SHOULDER", [Vector2(0, 1)], Vector2(1, 1), Vector2(-1, -1), true],
		["two cells in one movement: L.SHOULDER > SHOULDER", [Vector2(-1, 1)], Vector2(1, 1), Vector2(-1, -1), false],
		["two cells, corner to corner: L.HIDDEN > SHOULDER", [Vector2(-1, -1)], Vector2(1, 1), Vector2(-1, -1), false],
	]
	for c: Array in cases:
		_arena(1.45, true, true)
		_move(0, c[1][0], 90)
		var m := _move(0, c[2], 120, 8.0, true)
		var r := _cut(0, c[3])
		print("  %s   [lowest grip on the way %.2f, %.2f s]" % [_line(c[0], r), m["low"], m["ticks"] * DT])
		if c[4]:
			_ok(m["low"] >= W.SETTLED and r["grip0"] >= W.SETTLED and r["power"] >= cut_power and String(r["event"]).begins_with("cut"), "%s: the grip stays firm and the cut wounds" % c[0],
				"lowest %.2f, at launch %.2f, power %.2f, %s" % [m["low"], r["grip0"], r["power"], r["event"]])
		else:
			_ok(r["grip0"] < W.SETTLED and r["power"] < cut_power and not String(r["event"]).begins_with("cut"), "%s: loose, the cut only touches" % c[0],
				"at launch %.2f, power %.2f, %s" % [r["grip0"], r["power"], r["event"]])
	# back and forth
	_arena(1.45, true, true)
	_move(0, Vector2(0, 1), 90)
	_move(0, Vector2(1, 1), 120, 8.0, true)
	_tick(6)
	_move(0, Vector2(0, 1), 120, 8.0, true)
	var back := _cut(0, Vector2(0, -1))
	print("  " + _line("there and straight back: HIGH > SHOULDER > HIGH", back))
	_ok(back["grip0"] < W.SETTLED and back["power"] < cut_power, "a quick reversal is loose", "at launch %.2f, power %.2f" % [back["grip0"], back["power"]])
	_arena(1.45, true, true)
	_move(0, Vector2(0, 1), 90)
	_move(0, Vector2(1, 1), 120, 8.0, true)
	_tick(60)
	_move(0, Vector2(0, 1), 120, 8.0, true)
	var slow_back := _cut(0, Vector2(0, -1))
	print("  " + _line("there, half a second, and back", slow_back))
	_ok(slow_back["grip0"] >= W.SETTLED and slow_back["power"] >= cut_power, "going back after half a second is a new, deliberate step: firm", "at launch %.2f, power %.2f" % [slow_back["grip0"], slow_back["power"]])
	_arena(1.45, true, true)
	_move(0, Vector2(0, 0), 60)
	for k in 6:
		_move(0, Vector2(1 if k % 2 == 0 else -1, 0), 14, 18.0)
	_move(0, Vector2(0, 1), 120, 12.0, true)
	var wag := _cut(0, Vector2(0, -1))
	print("  " + _line("waggled side to side, then HIGH > LOW", wag))
	_ok(wag["grip0"] < W.SETTLED and wag["power"] < cut_power, "a waggled sword is loose", "at launch %.2f, power %.2f" % [wag["grip0"], wag["power"]])
	# the cut button held while the cursor wanders over the grid (the --auto player's flail)
	_arena(1.45, true, true)
	var worst := 0.0            # the hardest cut from the third on (the first is a cut from a settled stance, the second may flow)
	var thrown := 0
	var real_cuts := 0
	var best := 0.0
	var was_cut := false
	var w0: GridSwordsman = _fw[0]
	for k in 720:
		var x0: W.Inp = _inp[0]
		x0.cut = true
		x0.stroke = (Vector2(sin(_ft * 23.0), cos(_ft * 17.0)) * 1.3 - w0.cur).limit_length(18.0 * DT)
		_tick()
		var striking := w0.mode == W.CUT and w0.cut_s > 0.0
		if striking:
			if not was_cut:
				thrown += 1
				best = 0.0
			best = maxf(best, w0.power(0.7, 0.0))
			if thrown >= 3:
				worst = maxf(worst, best)
		elif was_cut and best >= cut_power:
			real_cuts += 1
		was_cut = striking
	(_inp[0] as W.Inp).cut = false
	print("  cut button held, cursor flailing for 6 s:     %d cuts, %d of wounding power, the hardest from the third on %.2f standing" % [thrown, real_cuts, worst])
	_ok(thrown >= 6 and real_cuts <= 2 and worst < cut_power, "flailing with the cut button held: nothing after the second cut wounds", "%d cuts, %d real, hardest later %.2f" % [thrown, real_cuts, worst])

	# --- C: two cuts flow, the third is weak
	print("feel: cuts in a row (out of reach, 3 m apart, so every cut runs its whole line; power as it would land standing; each cut launched the tick the sword answers again unless a wait is named)")
	var seqs := [
		["flow", [Vector2(0, 1), Vector2(0, -1), Vector2(1, 1), Vector2(-1, -1)], [0.0, 0.0, 0.0], [true, true, false]],
		["flow, other lines", [Vector2(1, 1), Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1)], [0.0, 0.0, 0.0], [true, true, false]],
		["same line back", [Vector2(0, 1), Vector2(0, -1), Vector2(0, 1)], [0.0, 0.0], [true, false]],
		["same line back, corners", [Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1)], [0.0, 0.0], [true, false]],
		["second cut 0.3 s late (0.7 s after the first ended)", [Vector2(0, 1), Vector2(0, -1), Vector2(1, 1), Vector2(-1, -1)], [0.0, 0.3, 0.0], [true, true, false]],
		["a pause of 1.1 s before the third", [Vector2(0, 1), Vector2(0, -1), Vector2(1, 1), Vector2(-1, -1)], [0.0, 0.0, 1.1], [true, true, true]],
	]
	for s: Array in seqs:
		_arena(3.0, true, true)
		var cells: Array = s[1]
		_move(0, cells[0], 90)
		var parts: Array = []
		var good := true
		var ended := 0.0
		for k in cells.size() - 1:
			if k > 0:
				_until_ready(0)
				_tick(int(round(float(s[2][k]) * 120.0)))
			var r := _cut(0, cells[k + 1])
			var wounds: bool = r["power"] >= cut_power
			parts.append("%s > %s: grip %.2f power %.2f %s%s" % [_cell(cells[k]), _cell(cells[k + 1]), r["grip0"], r["power"], "a cut" if wounds else "a touch",
				"" if k == 0 else " (launched %.2f s after the last ended)" % (r["launched"] - ended)])
			ended = _ft
			if wounds != bool(s[3][k]):
				good = false
		print("  %s:\n      %s" % [s[0], "\n      ".join(parts)])
		_ok(good, "%s: %s" % [s[0], ", ".join((s[3] as Array).map(func(v: bool) -> String: return "wounds" if v else "capped"))])
	# a feint is not a cut of the chain: feint, then the real cut on the same line
	_arena(1.45, true, true)
	_move(0, Vector2(0, 1), 90)
	_cut(0, Vector2(0, -1), true)
	_until_ready(0)
	_move(0, Vector2(0, 1), 60)
	var real := _cut(0, Vector2(0, -1))
	print("  " + _line("a feint, then the real cut on the same line", real))
	_ok(real["power"] >= cut_power and String(real["event"]).begins_with("cut"), "a feint does not use up the flow: the real cut wounds", "grip %.2f power %.2f" % [real["grip0"], real["power"]])
	# through a real block: the first cut is blocked, the second goes round the ward
	_arena(1.45, false, true)
	(_inp[1] as W.Inp).ward = true
	_move(1, Vector2(0, 1), 60)
	_move(0, Vector2(0, 1), 60)
	var first := _cut(0, Vector2(0, -1))
	_until_ready(0)
	_move(0, Vector2(0, -1), 24, 8.0, true)      # (the blocked sword is brought on down to LOW first: a quarter second at most)
	var second := _cut(0, Vector2(1, 1))
	print("  into a ward held at HIGH: first %s; follow-up LOW > SHOULDER %.2f s after it ended: %s  [%s]" % [first["event"], second["launched"] - first["contact"], second["event"], second["said"]])
	_ok(String(first["event"]).begins_with("blocked") and String(second["event"]).begins_with("cut"), "blocked, then the follow-up on another line wounds past the same ward")
	# leave the duel as a bout test expects it
	_d.set("_scripted", false)
	_d.set("_bare", false)
	_d.set("_practice", false)
	_pin = 0.0


func _cell(c: Vector2) -> String:
	return W.CELL_NAMES[int(c.y) + 1][int(c.x) + 1]
