class_name GridSwordsman
extends RefCounted
## One fighter of the nine-grid prototype (5). The mouse moves a cursor over a 3 x 3 grid; each cell
## is a real stance (kamae), and the sword point `p` travels over the same grid toward the cursor.
##
##        left shoulder    HIGH (jodan)     SHOULDER (hasso)
##        left side        MIDDLE (chudan)  SIDE
##        left hidden      LOW (gedan)      HIDDEN (waki)
##
##   READY   moving the cursor into another cell changes stance; the sword takes time to get there.
##           Settled in a cell = a firm grip (structure). One deliberate step to a neighbouring cell keeps
##           the grip (SHIFT_GRIP); flailing loses it at once: two cells or more in one movement, turning
##           back mid-way, or going back where it came from within REVERSE seconds. A loose sword can be
##           beaten aside. Inside a cell the mouse is free and leans the sword toward the neighbouring stance.
##   CUT     cut button held while the cursor crosses into another cell: one committed stroke along
##           that line. The grid is also the plane in front of the fighter, so the line you drag is
##           the line the blade travels. A longer line is a harder, slower cut. Reaching a further
##           cell early in the stroke lengthens it; where the cursor sits in the last cell bends the
##           end. Letting go early is a feint. A cut from a loose sword is only a touch.
##           Two cuts flow: one follow-up from where the last cut ended, on another line, within FLOW
##           seconds, is made with the first cut's grip. A third cut of the run, or the same line again
##           (or straight back along it), is only a touch. CHAIN_RESET seconds without cutting, a block
##           made or a blow taken, and the next cut is a first cut again.
##   WARD    the blade lies across the cell the cursor is in. Arriving just before a cut does = parry.
##           A cut or thrust out of the ward starts WARD_LOWER later (the guard comes down first), at full
##           strength; not so for EARNED seconds after this ward blocked or parried something.
##   THRUST  from MIDDLE or LOW, straight down the line.
##   REST    following through; OPEN: the sword has been knocked away.
## grid_duel.gd decides what the blades meet. (Combat feel revision of 2026-12-04: README.)

enum { READY, CUT, WARD, THRUST, REST, OPEN, PARRY }
const MODE_NAMES := ["READY", "CUT", "WARD", "THRUST", "RECOVERING", "OPEN", "PARRY"]
const CELL_NAMES := [["L. HIDDEN", "LOW", "HIDDEN"], ["L. SIDE", "MIDDLE", "SIDE"], ["L. SHOULDER", "HIGH", "SHOULDER"]]   # [y + 1][x + 1]
const BLADE := 0.80
const RUN := 3.0               # a guarded advance, not a sprint
const DASH_SPEED := 9.5
const DASH_TIME := 0.18
const DASH_COOL := 0.9
const JUMP := 5.6
const GRAVITY := 19.0
const ARENA := 6.8             # radial limit of the fight: inside the dusk terrace (15 x 15 m, parapet at 7.55)
const LUNGE := 3.2             # m/s added toward the opponent as a cut or thrust starts
const SHIFT_ACC := 30.0        # ... and the sword has to be got moving and stopped (cells / s^2)
const SHIFT := 4.2             # stance changes travel this many cells a second
const WARD_SHIFT := 7.5
const LEAN := 0.3              # how far the free mouse inside a cell pulls the sword toward its neighbour
const PARRY_WINDOW := 0.30     # the parry (a key, out of the ward): it catches a blow that reaches the warded cell within this of the press
const PARRY_BEAT := 0.30       # ... and one that caught nothing holds the block LOCKED in its cell until this long after the press: it still
                               # blocks there, but it cannot be moved, lowered or cut out of (the price of a parry that was drawn)
const PARRY_LOCK := 0.75       # from the press, no second parry for this long (the key cannot be mashed)
const PARRY_SPENT := 2.0       # ... and after a parry that caught nothing, for this long from the end of its lock (the other side can see it is spent)
const PARRY_COOL := 0.6        # (the old arrival parry's; kept for the tests that reset it)
const AIM_NAMES := ["FREEZE", "FLICK", "LEAN"]
const AIM_HELP := ["after a parry time stops a moment: move the mouse to push their sword that way.",
	"the mouse as you press F is the push, not a move of the block. No movement, no choice (it goes straight back).",
	"where your cursor leans inside the cell as you press F is the push (they can see the lean)."]
const AIM_FULL := 0.5            # cells of mouse travel at which the direction is fully given (more does not add: it can still be turned)
const AIM_MIN := [0.06, 0.06, 0.15]     # cells of mouse travel (FREEZE, FLICK) or of lean (LEAN) under which no direction was given
const PUSH := 1.15             # cells a parried cut is pushed ...
const PUSH_THRUST := 1.6       # ... and a parried thrust (the arm is out: it goes further)
const PUSH_STUN := 0.12        # the pushed sword answers nothing for this long (a thrust: PUSH_STUN_THRUST) ...
const PUSH_STUN_THRUST := 0.24
const MOMENTUM := 0.42         # ... and carries the push for this long after: with it the sword is quick and firm, against it slow and loose
const MOM_FADE := 0.16         # the momentum dies away over the last of that
const WITH := 1.5              # sword speed with the momentum (x the usual) ...
const AGAINST := 0.34          # ... and straight against it; in between by the cosine: (1 + cos) / 2
const AGAINST_GRIP := 0.22     # the grip cannot rise above this moving straight against it (a ward under 0.35 is beaten aside); with it: firm
const QUICK := 0.55            # after its own parry the parrier's sword is quick for this long ...
const QUICK_SHIFT := 1.7       # ... a stance change goes this much faster (the step to the open side must beat a ward forced back against the push)
const DASH_OUT := 0.25         # posture a dash costs while the sword still carries a push (the escape is paid for with guard)
const THRUST_REST := 0.50      # the arm is out after a thrust, hit or miss, for this long (it was 0.36)
const SETTLED := 0.6           # grip below this when a cut is launched: the cut is loose ...
const LOOSE_CAP := 0.58        # ... and can never be more than a touch (a wound needs 0.60), however fast the bodies close
const WARD_LOWER := 0.20       # the guard takes this long to come down: no cut or thrust starts sooner after the ward ...
const EARNED := 0.45           # ... except for this long after the ward stopped something (the earned counter)
const SHIFT_GRIP := 0.7        # grip during one deliberate step to a neighbouring cell (above SETTLED: it can cut for real)
const REVERSE := 0.35          # back toward the cell it came from sooner than this after arriving: a waggle, loose
const ARRIVED := 0.25          # the sword is "there" this near to where it is going (cells): a cut may go, a new step may begin
const FLAILED := 0.3           # what is left of the grip the moment a movement turns out to be a flail
const FLOW := 0.7              # the follow-up cut must start within this of the last cut ending (0.26 to 0.38 s of it are recovery) ...
const FLOW_REACH := 0.8        # ... with the sword no further than this (cells) from where that cut ended, or in the cell it was going to
const FLOW_BUFFER := 0.15      # a follow-up drawn this long before the sword answers again is kept, and goes when it does
const CHAIN_RESET := 1.0       # this long without cutting and the next cut is a first cut again
const SAME_LINE := 0.92        # two cut lines are "the same" (or one the reverse of the other) from this |cosine| up
const POSTURE_REST := 2.5      # health mode (`tiring`): posture starts to recover this long after the guard last stopped a blow
const SHAKEN := 0.5            # the grip of a fighter who stumbles (health mode: touched) cannot rise above this: below SETTLED,
                               # so a cut launched then only touches; above the 0.35 under which a ward is beaten aside, so it can still guard

# Stances, right-handed, model space (x = my LEFT, y up, z forward): [guard position, blade, edge].
# Index 0 low, 1 middle, 2 high. SIDE is the right-hand column; the left column is its mirror.
const MID := [
	[Vector3(-0.02, 0.98, 0.34), Vector3(0.0, -0.45, 0.89), Vector3(0, -1, 0)],
	[Vector3(-0.02, 1.06, 0.36), Vector3(0.0, 0.36, 0.93), Vector3(0, -1, 0)],
	[Vector3(0.0, 1.74, 0.10), Vector3(0.0, 0.72, -0.69), Vector3(0, 0.69, 0.72)],
]
const SIDE := [
	[Vector3(-0.22, 0.96, 0.08), Vector3(-0.22, -0.42, -0.88), Vector3(0, -1, 0.3)],
	[Vector3(-0.24, 1.16, 0.14), Vector3(-0.72, 0.12, -0.68), Vector3(-0.68, 0, 0.72)],
	[Vector3(-0.19, 1.40, 0.16), Vector3(-0.06, 0.96, -0.27), Vector3(0, 0.27, 0.96)],
]

# Wards, same layout. Each is a bar across the line a cut from that direction comes down.
const WARD_MID := [
	[Vector3(0.12, 0.95, 0.36), Vector3(-0.85, -0.45, 0.25), Vector3(0, -0.2, 1)],
	[Vector3(-0.02, 1.16, 0.36), Vector3(-0.30, 0.90, 0.30), Vector3(0, -0.2, 1)],
	[Vector3(0.05, 1.66, 0.26), Vector3(-0.97, 0.20, 0.10), Vector3(0, 0.6, 1)],
]
const WARD_SIDE := [
	[Vector3(0.0, 1.05, 0.36), Vector3(-0.60, -0.78, 0.15), Vector3(-0.6, 0, 1)],
	[Vector3(-0.22, 1.32, 0.34), Vector3(-0.08, -0.99, 0.05), Vector3(-1, 0, 0.4)],
	[Vector3(-0.10, 1.48, 0.30), Vector3(-0.70, -0.70, 0.05), Vector3(-0.5, 0.5, 1)],
]

class Inp:
	var move := Vector2.ZERO    # x = to my right, y = toward the opponent
	var stroke := Vector2.ZERO  # cursor movement this tick, in cells
	var cut := false            # held
	var ward := false           # held
	var thrust := false         # press
	var parry := false          # press (out of the ward)
	var jump := false           # press
	var dash := false           # press

var pos := Vector3.ZERO
var vel := Vector3.ZERO
var grounded := true
var arena := ARENA             # radial limit of where this fighter may stand (the yard is wider than the terrace)
var run_mul := 1.0             # the yard: a fighter that is not locked onto anybody runs, this much faster
var jumps := 0
var dash_t := 0.0
var dash_cool := 0.0
var air_dash := false
var dash_dir := Vector3.ZERO
var basis := Basis.IDENTITY    # x = my left, z = toward the opponent

var mode := READY
var mode_t := 0.0              # time left in REST / OPEN, time spent in THRUST
var cur := Vector2.ZERO        # the cursor, in cells (x right, y up), -1.5 .. 1.5
var cell := Vector2i.ZERO      # the cell the cursor is in
var p := Vector2.ZERO          # where the sword is on the grid
var structure := 1.0           # 0..1: how firmly the sword is held right now
var posture := 1.0             # 0..1: what is left before a ward gives way
var tiring := false            # the health mode's posture pressure (set by GridDuel._start): posture recovers only with the
                               # ward down, and not for POSTURE_REST seconds after the guard stopped a blow or a touch rattled it
var rested := 9.0              # seconds since then
var keeps_run := false         # the health mode (set by GridDuel._start): a run of cuts that is used up (two made) stays used up
                               # when its owner is knocked open, and its second of rest is counted from when the sword answers
                               # again. In the rounds mode a knock ends the run, and the break follows; in a fight that goes on,
                               # somebody who cuts without pause got two real cuts back for every hit taken (measured: the
                               # scripted spammer won 9 fights in 10 that way)
var stumble := 0.0             # seconds left of a stumble (health mode: a touch landed): slowed, the grip shaken, the sword still in hand
var fresh := 9.0               # (the old arrival parry's clock: unused)
var parry_cool := 0.0
static var parry_aim := 1      # how the push of a parry is chosen: 0 FREEZE, 1 FLICK, 2 LEAN (AIM_NAMES)
static var parry_follow := true      # after a parry that caught: false = the parrier's blade stays in its cell; true = it ends one cell along the push
var spent := 0.0               # seconds left of PARRY_SPENT (shown; parry_lock is the rule)
var sure := 0.0                # seconds left after its own parry in which the grip is firm wherever the sword is taken
var guard_k := 0.0             # shown only: 0..1, the parry stance (in at once with the key, out as the lock ends)
var beat := 0.0                # shown only: 1 as the parry key takes, gone in a moment (the snap of the blade, its glint)
var parry_t := 9.0             # seconds since the parry key took
var parry_lock := 0.0          # no new parry for this long
var aim := Vector2.ZERO        # mouse travel since the press (FLICK), or the lean at the press (LEAN)
var mom := Vector2.ZERO        # the momentum the sword carries (unit, own grid): a push taken, or its own push after a parry (parry_follow) ...
var mom_t := 0.0               # ... and for how long still
var quick := 0.0               # seconds left of the parrier's quick sword
var pushed_t := 9.0            # seconds since this sword was parried and pushed
var cut_from := Vector2.ZERO
var cut_cell := Vector2i.ZERO
var cut_dir := Vector2.DOWN
var cut_dir0 := Vector2.DOWN
var cut_len := 1.0
var travel := 0.0
var cut_t := 0.0               # seconds since the cut was launched
var cut_s := 0.0               # 0..1 through the strike itself
var wind_w := 0.0              # 0..1 drawn back for the cut
var hold := 0.0                # the finish of a cut is held this long before the sword relaxes
var pv := Vector2.ZERO         # how fast the sword is moving over the grid
var grip0 := 1.0               # grip when the cut or thrust was launched
var landed := false            # this cut or thrust already met something
var feinted := false           # set for one tick when a cut is let go early
var e := 0.0                   # 0 = sword held in a stance, 1 = out in front, cutting
var th := 0.0                  # thrust
var ww := 0.0                  # ward
var fling := Vector2.ZERO      # the sword knocked off its place
var fling_v := Vector2.ZERO

var hilt := Vector3(-0.02, 1.06, 0.36)   # model space
var blade := Vector3(0, 0.36, 0.93).normalized()
var edge := Vector3.DOWN
var base_w := Vector3.ZERO
var tip_w := Vector3.ZERO
var prev_base := Vector3.ZERO
var prev_tip := Vector3.ZERO
var wounds := 0
var _tip_m := Vector3.ZERO
# --- out of the ward (A)
var ward_off := 9.0            # seconds since the ward was last up
var earned := 0.0              # seconds left in which a cut out of the ward starts at once (it just stopped something)
var lower := 0.0               # the delay this cut or thrust carries: the guard coming down
var _step_due := false         # the step of this cut or thrust is still to come (it goes with the blade, not with the guard)
# --- one step keeps the grip (B)
var home := Vector2i.ZERO      # the cell the sword last stood settled in
var came := Vector2i.ZERO      # ... and the one before that
var home_t := 9.0              # seconds since it settled there
var waggle := false            # the movement under way is not one deliberate step: loose
# --- two cuts flow (C)
var chain := 0                 # cuts and thrusts in the run so far (the one under way included)
var chain_t := 9.0             # seconds since the last one ended
var chain_grip := 1.0          # the grip the run's first cut was launched with: the follow-up has the same
var prev_dir := Vector2.ZERO   # the line of the last cut (zero: a thrust)
var prev_end := Vector2.ZERO   # where on the grid it ended (a blocked cut ends where it was stopped) ...
var prev_cell := Vector2.ZERO  # ... and the cell it was going to
var flowing := false           # the cut under way is the follow-up, made at the first cut's grip
var _queued := false           # a follow-up drawn just before the sword answered again
var _chain_was := 0


func live() -> bool:
	return (mode == CUT and cut_s > 0.12) or (mode == THRUST and mode_t > 0.05 and mode_t < 0.20)


func progress() -> float:
	return cut_s


func cell_name() -> String:
	return CELL_NAMES[cell.y + 1][cell.x + 1]


func step(inp: Inp, toward: Vector3, dt: float) -> void:
	toward.y = 0.0
	toward = toward.normalized() if toward.length() > 0.01 else basis.z
	var left := Vector3.UP.cross(toward).normalized()
	basis = Basis(left, Vector3.UP, toward)
	_body(inp, toward, left, dt)
	_sword(inp, dt)
	_pose(dt, false)
	prev_base = base_w
	prev_tip = tip_w
	base_w = pos + basis * hilt
	tip_w = pos + basis * (hilt + blade * BLADE)


func _body(inp: Inp, toward: Vector3, left: Vector3, dt: float) -> void:
	dash_cool = maxf(0.0, dash_cool - dt)
	var wish := (toward * inp.move.y - left * inp.move.x).limit_length(1.0)
	if inp.dash and dash_cool <= 0.0 and (grounded or not air_dash) and mode != OPEN:
		dash_t = DASH_TIME
		dash_cool = DASH_COOL
		if mom_t > 0.0 and pushed_t < 1.0:
			posture = maxf(0.05, posture - DASH_OUT)       # out from under a parry: it costs guard
			rested = 0.0
		dash_dir = wish.normalized() if wish.length() > 0.1 else toward
		if not grounded:
			air_dash = true
			vel.y = maxf(vel.y, 1.5)
	if dash_t > 0.0:
		dash_t -= dt
		vel.x = dash_dir.x * DASH_SPEED
		vel.z = dash_dir.z * DASH_SPEED
		if dash_t <= 0.0:
			vel.x *= 0.45
			vel.z *= 0.45
	else:
		var speed := RUN * run_mul * (0.6 if mode == WARD else 1.0) * (0.3 if (mode == OPEN or stumble > 0.0) else 1.0)
		speed *= 0.7 if inp.move.y < -0.1 else (0.85 if absf(inp.move.x) > 0.1 and inp.move.y < 0.1 else 1.0)   # backing off and circling are slower
		var grip := 10.0 if grounded else 3.0
		vel.x = lerpf(vel.x, wish.x * speed, clampf(grip * dt, 0.0, 1.0))
		vel.z = lerpf(vel.z, wish.z * speed, clampf(grip * dt, 0.0, 1.0))
	if inp.jump and mode != OPEN and (grounded or jumps < 2):
		vel.y = JUMP if grounded else JUMP * 0.92
		jumps = 1 if grounded else 2
		grounded = false
	if not grounded:
		vel.y -= GRAVITY * (0.55 if absf(vel.y) < 1.6 else 1.0) * dt
	pos += vel * dt
	if pos.y <= 0.0:
		pos.y = 0.0
		vel.y = 0.0
		grounded = true
		jumps = 0
		air_dash = false
	var flat := Vector2(pos.x, pos.z)
	if flat.length() > arena:
		flat = flat.normalized() * arena
		pos.x = flat.x
		pos.z = flat.y


func _sword(inp: Inp, dt: float) -> void:
	feinted = false
	rested += dt
	if not tiring or (mode != WARD and rested >= POSTURE_REST):
		posture = minf(1.0, posture + 0.04 * dt)      # (health mode: a guard held up, or still under blows, does not recover)
	parry_cool = maxf(0.0, parry_cool - dt)
	parry_lock = maxf(0.0, parry_lock - dt)
	spent = maxf(0.0, spent - dt)
	sure = maxf(0.0, sure - dt)
	mom_t = maxf(0.0, mom_t - dt)
	quick = maxf(0.0, quick - dt)
	pushed_t += dt
	earned = maxf(0.0, earned - dt)
	ward_off = 0.0 if mode == WARD else ward_off + dt
	home_t += dt
	if mode != CUT and mode != THRUST:
		chain_t += dt
	if mode == PARRY:
		if parry_aim != 2:
			aim = (aim + inp.stroke).limit_length(AIM_FULL)      # the hand is in the parry: the mouse gives the push its direction (it can be steered until the catch), the cursor stays
	else:
		cur = (cur + inp.stroke).clamp(Vector2(-1.5, -1.5), Vector2(1.5, 1.5))
	var now := Vector2i(clampi(roundi(cur.x), -1, 1), clampi(roundi(cur.y), -1, 1))
	var crossed := now != cell
	cell = now
	var centre := Vector2(cell)
	var target := centre + (cur - centre) * LEAN
	var firm := 0.0
	match mode:
		READY:
			if inp.ward:
				mode = WARD
				_arrive()
			elif inp.thrust and cell.x == 0 and cell.y <= 0 and p.distance_to(centre) < 0.5:
				mode = THRUST
				landed = false
				grip0 = structure
				_out_of_ward()
				mode_t = -lower             # the guard comes down first; the thrust itself is as before
				if lower > 0.0:
					cut_dir = Vector2.ZERO  # (drawn straight back for it, see _pose)
				_chain_begin()
				_step()
			elif (inp.cut and crossed) or (_queued and inp.cut and cell != Vector2i(p.round())):
				_flail(true)
				_start_cut()
			else:
				_follow(target, SHIFT * _mom_speed(target), SHIFT_ACC, dt)
				# Settled = firm. One step to a neighbouring cell holds what grip there is (up to SHIFT_GRIP); a flail drops it.
				var off := p.distance_to(target)
				if off < ARRIVED and cell != home:
					came = home          # the sword is there: the step is made, and the next is counted from here
					home = cell
					home_t = 0.0
				if off < 0.12 and pv.length() < 1.2:
					firm = 1.0
					waggle = false
				else:
					_flail(false)
					firm = 0.15 if waggle else clampf(structure, 0.15, SHIFT_GRIP)
			_queued = false
		WARD:
			fresh += dt
			if crossed:
				_arrive()
			_follow(target, WARD_SHIFT * _mom_speed(target), 90.0, dt)
			firm = 1.0 if p.distance_to(target) < 0.15 else 0.6
			if firm == 1.0:
				# a ward moves freely: wherever it stands is where a step is next counted from
				home = cell
				came = cell
				home_t = 9.0
				waggle = false
			if inp.parry and parry_lock <= 0.0 and p.distance_to(centre) < 0.6:
				_start_parry(centre)
			elif not inp.ward:
				mode = READY
		PARRY:
			parry_t += dt
			# The block stands where it stood, all the way through: grid_duel.gd judges what reaches it (a parry inside
			# PARRY_WINDOW, a plain block after). What it cannot do until PARRY_BEAT is move: the cursor is held.
			_follow(centre, WARD_SHIFT, 90.0, dt)
			firm = 1.0
			if parry_t >= PARRY_BEAT:
				cur = centre
				mode = WARD if inp.ward else READY
				parry_lock = PARRY_SPENT       # it caught nothing: the parry is spent, and it shows
				spent = PARRY_SPENT
		CUT:
			# Wind-up (can still be let go: a feint), then the strike itself, which cannot be stopped.
			var wind_len := lower + 0.07 + 0.02 * cut_len       # out of a ward the guard comes down first (lower)
			var strike_len := 0.10 + 0.012 * cut_len
			# Reaching a further cell before the blade is well under way carries the cut on to it.
			if crossed and cut_t < wind_len + strike_len * 0.3:
				var d := centre - cut_from
				if d.length() >= cut_len - 0.05 and d.normalized().dot(cut_dir0) > 0.5:
					cut_cell = cell
			var end := Vector2(cut_cell)
			if cell == cut_cell:
				end += (cur - centre) * 0.5
			cut_dir = (end - cut_from).normalized()
			cut_len = maxf((end - cut_from).length(), 0.4)
			cut_t += dt
			firm = 0.9
			if _step_due and cut_t >= lower:
				_step()
			if cut_t < wind_len:
				# (the first part of a lowered guard is the ward coming off; the sword is then drawn back as ever)
				wind_w = sin(clampf((cut_t - lower * 0.4) / (wind_len - lower * 0.4), 0.0, 1.0) * PI * 0.5)
				if not inp.cut:
					feinted = true
					chain = _chain_was      # a feint is not a cut of the run
					flowing = false
					_rest(0.12)
					hold = 0.0
					structure = minf(structure, 0.5)
			else:
				cut_s = minf(1.0, (cut_t - wind_len) / strike_len)
				wind_w = maxf(0.0, 1.0 - cut_s * 5.0)
				var x := clampf((cut_s - 0.10) / 0.90, 0.0, 1.0)
				travel = cut_len * (1.0 - pow(1.0 - x, 1.6))
				p = cut_from + cut_dir * travel
				e = smoothstep(0.0, 0.38, cut_s)
				if cut_s >= 1.0:
					_chain_end()
					_rest(0.26 + 0.06 * cut_len)
					hold = 0.08
		THRUST:
			mode_t += dt
			firm = 0.35
			if _step_due and mode_t >= 0.0:
				_step()
			if mode_t > 0.24:
				_chain_end()
				_rest(THRUST_REST)
		REST:
			mode_t -= dt
			# the follow-up, drawn a moment early: it is kept, and the sword waits for it where the cut ended
			if crossed and inp.cut and mode_t <= FLOW_BUFFER and chain == 1 and chain_t + mode_t <= FLOW:
				_queued = true
			if not inp.cut:
				_queued = false
			if hold > 0.0:
				hold -= dt
			elif not _queued:
				_follow(target, 2.5, 20.0, dt)
			firm = 0.25
			if mode_t <= 0.0:
				_regain()
		OPEN:
			mode_t -= dt
			firm = 0.6 if mom_t > 0.0 else 0.0       # pushed, not knocked away: the hand still has the sword
			if mode_t <= 0.0:
				_regain()
	if mode != REST and mode != CUT:
		hold = 0.0      # the held finish belongs to the follow-through only (knocked open inside it, the pose used to stick)
	# Grip firms up slowly and is lost at once.
	structure = move_toward(structure, firm, (4.0 if firm > structure else 12.0) * dt)
	if sure > 0.0 and mode in [READY, WARD]:
		structure = 1.0                                     # it has just parried: the grip is firm wherever the sword is taken
		waggle = false
	elif mom_t > 0.0 and mode in [READY, WARD]:
		structure = minf(structure, _mom_grip(target))      # forcing the sword back against a push: no grip in it
	if stumble > 0.0:
		stumble = maxf(0.0, stumble - dt)
		structure = minf(structure, SHAKEN)
	if mode != CUT:
		cut_s = 0.0
		wind_w = move_toward(wind_w, 0.0, 12.0 * dt)
		if hold <= 0.0:
			e = move_toward(e, 0.0, 4.0 * dt)
	if mode == THRUST and mode_t < 0.0:
		wind_w = sin(clampf((lower + mode_t - lower * 0.4) / (lower * 0.6), 0.0, 1.0) * PI * 0.5) * 0.7     # the guard down, the point drawn back
	th = move_toward(th, 1.0, 16.0 * dt) if (mode == THRUST and mode_t >= 0.0 and mode_t < 0.17) else move_toward(th, 0.0, 6.0 * dt)
	ww = move_toward(ww, 1.0 if warding() else 0.0, 14.0 * dt)
	beat = maxf(0.0, beat - dt / 0.16)
	guard_k = move_toward(guard_k, 1.0 if mode == PARRY else 0.0, (30.0 if mode == PARRY else 9.0) * dt)
	var k := 10.0 if mode == OPEN else 70.0
	fling_v += (-fling * k - fling_v * (5.0 if mode == OPEN else 14.0)) * dt
	fling = (fling + fling_v * dt).limit_length(1.2)


## Where a cut arrives, in the DEFENDER's grid: x = the column it comes in from (-1, 0, 1), y = the
## height at which it reaches the body. `from` and `dir` are in the attacker's grid.
static func threat(from: Vector2, dir: Vector2) -> Vector2:
	var a := Vector2(-from.x, from.y)
	var d := Vector2(-dir.x, dir.y)
	if absf(a.x) <= 0.5:
		return Vector2(0.0, clampf(a.y, -1.0, 1.0))
	if d.x * a.x >= -0.001:
		return Vector2(signf(a.x), clampf(a.y, -1.0, 1.0))      # never crosses the body: guard where it starts
	var t := (absf(a.x) - 0.5) / absf(d.x)
	return Vector2(signf(a.x), clampf(a.y + d.y * t, -1.0, 1.0))


func _follow(target: Vector2, speed: float, acc: float, dt: float) -> void:
	var want := ((target - p) * 12.0).limit_length(speed)
	pv = pv.move_toward(want, acc * dt)
	p += pv * dt


func _start_cut() -> void:
	mode = CUT
	travel = 0.0
	cut_t = 0.0
	cut_s = 0.0
	wind_w = 0.0
	pv = Vector2.ZERO
	landed = false
	grip0 = structure
	cut_from = p
	cut_cell = cell
	cut_dir0 = (Vector2(cell) - p).normalized() if Vector2(cell).distance_to(p) > 0.05 else Vector2.DOWN
	cut_dir = cut_dir0
	cut_len = maxf(Vector2(cell).distance_to(p), 0.4)
	_queued = false
	_out_of_ward()
	_chain_begin()
	_step()                             # every cut is made with a step


## How long the guard still needs to come down before this cut or thrust can start (zero: the ward was down
## long enough, or it has just stopped something and the counter is earned).
func _out_of_ward() -> void:
	lower = 0.0 if earned > 0.0 else clampf(WARD_LOWER - ward_off, 0.0, WARD_LOWER)
	_step_due = true


## The step in: with the blade, so after a guard that has to come down first.
func _step() -> void:
	if mode == CUT and cut_t < lower:
		return
	if mode == THRUST and mode_t < 0.0:
		return
	_step_due = false
	if grounded and (dash_t <= 0.0 or mode == THRUST):
		vel += basis.z * LUNGE


## The movement under way, judged: is it still one deliberate step from where the sword last stood? `launching`: the
## cursor has just crossed with the cut button down. A cut back along the way the sword came is no waggle (step up,
## cut down), so only the distance is judged then.
func _flail(launching: bool) -> void:
	if waggle or sure > 0.0:
		return
	var step := maxi(absi(cell.x - home.x), absi(cell.y - home.y))
	var back := Vector2(cell - home).normalized().dot(Vector2(came - home).normalized()) > 0.5 if (cell != home and came != home) else false
	if step >= 2 or (step == 0 and p.distance_to(Vector2(home)) > 0.3) or (back and home_t < REVERSE and not launching):
		waggle = true
		structure = minf(structure, FLAILED)      # grip is lost at once


## The sword answers again (after a follow-through, or after being knocked away): steps are counted from where it is.
func _regain() -> void:
	mode = READY
	home = Vector2i(clampi(roundi(p.x), -1, 1), clampi(roundi(p.y), -1, 1))
	came = home
	home_t = 9.0
	waggle = false


## A cut or thrust is launched: where it stands in the run of cuts.
func _chain_begin() -> void:
	_chain_was = chain if chain_t < CHAIN_RESET else 0
	chain = _chain_was + 1
	flowing = chain == 2 and _can_flow()
	if flowing:
		grip0 = maxf(grip0, chain_grip)      # the follow-up is made with the first cut's grip, not with what recovery left
	elif chain == 1:
		chain_grip = grip0


## The strike is over (it ran out, was blocked, or landed).
func _chain_end() -> void:
	chain_t = 0.0
	prev_dir = cut_dir if mode == CUT else Vector2.ZERO
	prev_end = p
	prev_cell = Vector2(cut_cell) if mode == CUT else Vector2(cell)


## The follow-up is still there to be made: soon enough after the last cut, and the sword has not gone elsewhere.
func _can_flow() -> bool:
	return chain_t <= FLOW and (p.distance_to(prev_end) <= FLOW_REACH or p.distance_to(prev_cell) <= 0.35)


## This fighter's ward stopped an attack (a block or a parry): the counter out of the ward is earned, and its own
## run of cuts is over.
func guarded() -> void:
	earned = EARNED
	rested = 0.0
	chain = 0
	chain_t = 9.0


## Why the cut or thrust under way can only touch ("" = it is a real one).
func weak() -> String:
	if chain >= 3:
		return "third cut in a row"
	if mode == CUT and chain == 2 and prev_dir != Vector2.ZERO and absf(cut_dir.dot(prev_dir)) > SAME_LINE:
		return "the same line twice"
	if grip0 < SETTLED:
		return "loose grip"
	return ""


## What a cut launched now would be: "firm", "flow" (the follow-up is there to be made), "spent" (the run is used up:
## a touch until CHAIN_RESET has passed) or "loose". For the HUD.
func next_cut() -> String:
	if mode in [READY, REST] and chain_t < CHAIN_RESET:
		if chain >= 2:
			return "spent"
		if chain == 1 and _can_flow():
			return "flow"
	return "firm" if structure >= SETTLED else "loose"


func _arrive() -> void:
	fresh = 0.0 if parry_cool <= 0.0 else 9.0
	parry_cool = PARRY_COOL


# ---------------------------------------------------------------- the parry (a key), the push, the momentum

## The ward is up and stops things: held, or inside a parry's catching time.
func warding() -> bool:
	return mode == WARD or mode == PARRY


## The parry caught nothing and the block is held in its cell.
func locked() -> bool:
	return mode == PARRY and parry_t >= PARRY_WINDOW


## The parry is live: a blow reaching the warded cell now is caught.
func parrying() -> bool:
	return mode == PARRY and parry_t < PARRY_WINDOW


func _start_parry(centre: Vector2) -> void:
	mode = PARRY
	parry_t = 0.0
	parry_lock = PARRY_LOCK
	aim = (cur - centre) if parry_aim == 2 else Vector2.ZERO
	mom_t = 0.0
	beat = 1.0


## The direction given for the push, in this fighter's own grid (zero: none given). FREEZE: grid_duel.gd adds the mouse
## travel of the frozen moment to `aim` before it asks.
func aim_dir() -> Vector2:
	return aim.normalized() if aim.length() >= float(AIM_MIN[parry_aim]) else Vector2.ZERO


## 0 (straight against the momentum) .. 1 (with it) for a sword that wants to go to `target`. Standing where it is: 1.
func ride(target: Vector2) -> float:
	var d := target - p
	if mom_t <= 0.0 or d.length() < 0.35:
		return 1.0      # (settling inside the cell it was carried to, edge of the grid included, is not going against it)
	return (1.0 + d.normalized().dot(mom)) * 0.5


func _mom_speed(target: Vector2) -> float:
	if quick > 0.0:
		return QUICK_SHIFT
	if mom_t <= 0.0:
		return 1.0
	return lerpf(1.0, lerpf(AGAINST, WITH, ride(target)), clampf(mom_t / MOM_FADE, 0.0, 1.0))


func _mom_grip(target: Vector2) -> float:
	return lerpf(1.0, lerpf(AGAINST_GRIP, 1.0, ride(target)), clampf(mom_t / MOM_FADE, 0.0, 1.0))


## The sword has been carried along `dir` and the hand with it: the cursor is where the sword is, steps are counted
## from there, and the sword keeps that momentum for `seconds`.
func _carried(dir: Vector2, seconds: float) -> void:
	p = p.clamp(Vector2(-1.25, -1.25), Vector2(1.25, 1.25))
	cur = p
	cell = Vector2i(clampi(roundi(p.x), -1, 1), clampi(roundi(p.y), -1, 1))
	pv = Vector2.ZERO
	mom = dir.normalized()
	mom_t = seconds
	home = cell
	came = cell
	home_t = 9.0
	waggle = false


## Parried: this sword is pushed `dist` cells along `dir` (own grid). It answers nothing for `stun`, then carries the
## push as momentum. Its run of cuts is over.
func pushed(dir: Vector2, dist: float, stun: float) -> void:
	if mode == CUT or mode == THRUST:
		_chain_end()
	mode = OPEN
	mode_t = stun
	hold = 0.0
	landed = true
	chain = 0
	chain_t = 9.0
	flowing = false
	_queued = false
	earned = 0.0
	structure = 0.6
	p += dir.normalized() * dist
	_carried(dir, stun + MOMENTUM)
	pushed_t = 0.0
	fling_v += dir.normalized() * 3.0


## This fighter parried and pushed along `dir` (own grid): its blade ends where it pushed, one cell that way, firm, the
## counter earned.
func pushing(dir: Vector2) -> void:
	mode = READY
	if parry_follow:
		p = (Vector2(cell) + dir.normalized()).clamp(Vector2(-1, -1), Vector2(1, 1))     # (a push into the edge of the grid: the blade stays in its cell)
		_carried(dir, MOMENTUM)      # the same rule for both: its own blade carries the push too (back the way it came is slow)
	else:
		p = Vector2(cell)            # the blade stays in the cell it parried in
		cur = p
		pv = Vector2.ZERO
		fling_v += dir.normalized() * 2.5      # (shown only: the blade kicks the way it pushed and springs back)
	structure = 1.0
	guarded()
	earned = QUICK
	sure = QUICK


func _rest(seconds: float) -> void:
	mode = REST
	pv = Vector2.ZERO
	mode_t = seconds


## The sword stops here (blocked, bounced, or it landed).
func stop(seconds: float) -> void:
	if mode == CUT or mode == THRUST:
		_chain_end()
	_rest(seconds)


## A stumble (the health mode's touch): the fighter is slowed and the grip shaken for `seconds`. Unlike knocked(), the
## sword stays in hand: a ward still holds, a cut already under way goes on, but nothing launched meanwhile cuts for real.
func stumbled(seconds: float) -> void:
	stumble = seconds
	structure = minf(structure, SHAKEN)


## The sword is knocked out of line: nothing can be done for `seconds`.
func knocked(world_dir: Vector3, strength: float, seconds: float) -> void:
	mode = OPEN
	mode_t = seconds
	hold = 0.0
	structure = 0.0
	var run := chain
	chain = 0                   # parried, beaten aside or cut: the run of cuts is over
	chain_t = 9.0
	if keeps_run and run >= 2:
		chain = run             # (health mode: not if it was used up. After a single cut the knock still gives a fresh start)
		chain_t = -seconds
	flowing = false
	_queued = false
	mom_t = 0.0
	shove(world_dir, strength)


func shove(world_dir: Vector3, strength: float) -> void:
	var local := basis.inverse() * world_dir
	var flat := Vector2(-local.x, local.y)
	if flat.length() > 0.01:
		fling_v += flat.normalized() * strength * 0.4


## How hard this cut or thrust is, given where on the blade it lands (u: 0 guard .. 1 tip) and how
## fast the two bodies are closing. Around 0.3 a touch, 0.6 a cut, 1.15 a heavy cut.
func power(u: float, closing: float) -> float:
	var momentum := 1.0 + clampf(closing / 10.0, -0.2, 0.4)
	var grip := lerpf(0.45, 1.0, grip0)
	if mode == THRUST:
		return minf(0.72 * grip * momentum, LOOSE_CAP) if chain >= 3 else 0.72 * grip * momentum
	var value := (0.30 + 0.25 * cut_len) * grip * momentum
	if weak() != "":
		value = minf(value, LOOSE_CAP)      # a cut launched loose, a third cut in a row, the same line again: only a touch
	return value * (0.55 if u < 0.38 else 1.0)       # too close: the strong of the blade does not cut


func place(at: Vector3, toward: Vector3) -> void:
	pos = at
	vel = Vector3.ZERO
	cur = Vector2.ZERO
	cell = Vector2i.ZERO
	p = Vector2.ZERO
	fling = Vector2.ZERO
	fling_v = Vector2.ZERO
	e = 0.0
	th = 0.0
	ww = 0.0
	mode = READY
	mode_t = 0.0
	hold = 0.0
	wind_w = 0.0
	cut_s = 0.0
	pv = Vector2.ZERO
	landed = true
	grounded = true
	jumps = 0
	air_dash = false
	dash_t = 0.0
	dash_cool = 0.0
	structure = 1.0
	posture = 1.0
	_fresh_hands()
	toward.y = 0.0
	basis = Basis(Vector3.UP.cross(toward.normalized()).normalized(), Vector3.UP, toward.normalized())
	_pose(0.0, true)
	base_w = pos + basis * hilt
	tip_w = pos + basis * (hilt + blade * BLADE)
	prev_base = base_w
	prev_tip = tip_w


## Stood back up after a wound (the bout's break): as place(), but the cursor, its cell, posture and
## wounds are kept, so the stance chosen during the break is the stance the fight resumes in.
func recover(at: Vector3, toward: Vector3) -> void:
	pos = Vector3(at.x, 0.0, at.z)
	vel = Vector3.ZERO
	grounded = true
	jumps = 0
	air_dash = false
	dash_t = 0.0
	dash_cool = 0.0
	p = Vector2(cell)
	pv = Vector2.ZERO
	fling = Vector2.ZERO
	fling_v = Vector2.ZERO
	e = 0.0
	th = 0.0
	ww = 0.0
	wind_w = 0.0
	cut_s = 0.0
	hold = 0.0
	mode = READY
	mode_t = 0.0
	structure = 1.0
	landed = true
	_fresh_hands()
	toward.y = 0.0
	toward = toward.normalized() if toward.length() > 0.01 else Vector3(0, 0, -1)
	basis = Basis(Vector3.UP.cross(toward).normalized(), Vector3.UP, toward)
	_pose(0.0, true)
	base_w = pos + basis * hilt
	tip_w = pos + basis * (hilt + blade * BLADE)
	prev_base = base_w
	prev_tip = tip_w


## Pose checking: put the sword at grid point q with the given weights, at once.
func show(q: Vector2, cut_w: float, thrust_w: float, ward_w: float) -> void:
	p = q
	cur = q
	cell = Vector2i(clampi(roundi(q.x), -1, 1), clampi(roundi(q.y), -1, 1))
	mode = READY
	structure = 1.0
	_fresh_hands()
	e = cut_w
	pv = Vector2.ZERO
	cut_s = 0.0
	wind_w = 0.0
	hold = 0.0
	th = thrust_w
	ww = ward_w
	_pose(0.0, true)


## Nothing carried over from before: no ward just lowered, no counter earned, no run of cuts, the sword at home where it is.
func _fresh_hands() -> void:
	ward_off = 9.0
	earned = 0.0
	parry_t = 9.0
	parry_lock = 0.0
	spent = 0.0
	sure = 0.0
	mom_t = 0.0
	quick = 0.0
	pushed_t = 9.0
	aim = Vector2.ZERO
	rested = 9.0
	stumble = 0.0
	lower = 0.0
	_step_due = false
	home = Vector2i(clampi(roundi(p.x), -1, 1), clampi(roundi(p.y), -1, 1))
	came = home
	home_t = 9.0
	waggle = false
	chain = 0
	chain_t = 9.0
	chain_grip = 1.0
	prev_dir = Vector2.ZERO
	prev_end = Vector2.ZERO
	prev_cell = Vector2.ZERO
	flowing = false
	_queued = false
	_chain_was = 0
	# (what is left of the last cut must not reach into the next exchange: a mirror bout replays as its mirror image)
	cut_from = p
	cut_cell = cell
	cut_dir = Vector2.DOWN
	cut_dir0 = Vector2.DOWN
	cut_len = 1.0
	cut_t = 0.0
	travel = 0.0
	grip0 = 1.0


static func _key(gx: int, gy: int, mid: Array, side: Array) -> Array:
	var k: Array = (side if gx != 0 else mid)[gy + 1]
	if gx < 0:
		var m := Vector3(-1, 1, 1)
		return [(k[0] as Vector3) * m, (k[1] as Vector3) * m, (k[2] as Vector3) * m]
	return k


## The stance at any point of the grid: the four nearest stances, blended.
static func stance(q: Vector2) -> Array:
	return blend(q, MID, SIDE)


static func blend(q: Vector2, mid: Array, side: Array) -> Array:
	var x0 := clampi(int(floor(q.x)), -1, 0)
	var y0 := clampi(int(floor(q.y)), -1, 0)
	var fx := clampf(q.x - x0, 0.0, 1.0)
	var fy := clampf(q.y - y0, 0.0, 1.0)
	var out: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	for ix in 2:
		for iy in 2:
			var w := (fx if ix == 1 else 1.0 - fx) * (fy if iy == 1 else 1.0 - fy)
			var k := _key(x0 + ix, y0 + iy, mid, side)
			for n in 3:
				out[n] += (k[n] as Vector3) * w
	return out


static func _dir(a: Vector3, b: Vector3, w: float) -> Vector3:
	var v := a.lerp(b, w)
	if v.length() < 0.15:
		return _turn(a, b, w) if a.dot(b) > -0.98 else (a if w < 0.5 else b)
	return v.normalized()


## Turn unit vector a toward b. Nearly equal or nearly opposite vectors have no usable axis: jump.
static func _turn(a: Vector3, b: Vector3, w: float) -> Vector3:
	a = a.normalized()
	b = b.normalized()
	var along := a.dot(b)
	if along > 0.9999 or along < -0.95:
		return b
	return a.slerp(b, w).normalized()


func _pose(dt: float, at_once: bool) -> void:
	var q := (p + fling * 0.6).clamp(Vector2(-1, -1), Vector2(1, 1))
	var s := stance(q)
	var want_hilt: Vector3 = s[0]
	var want_blade: Vector3 = (s[1] as Vector3).normalized() if (s[1] as Vector3).length() > 0.05 else blade
	var want_edge: Vector3 = s[2]
	if wind_w > 0.001:
		# drawn back along the line it is about to travel, and in toward the body
		var back := Vector3(cut_dir.x, -cut_dir.y, -0.5)
		want_hilt += back * 0.16 * wind_w
		want_blade = (want_blade + back * 0.9 * wind_w).normalized()
	if e > 0.001:
		# The grid is the plane in front of me: the point is out there, at the same place on it.
		var tip := Vector3(-q.x * 0.46, 1.22 + q.y * 0.60, 1.32 - 0.05 * q.length_squared())
		var h := Vector3(-q.x * 0.16, 1.18 + q.y * 0.22, 0.56 - 0.04 * q.length_squared())
		want_hilt = want_hilt.lerp(h, e)
		want_blade = _dir(want_blade, (tip - h).normalized(), e)
	if th > 0.001:
		want_hilt = want_hilt.lerp(Vector3(-0.02, 1.20 + q.y * 0.18, 0.66), th)
		want_blade = _dir(want_blade, Vector3(0.0, 0.06 - q.y * 0.22, 1.0).normalized(), th)
	if ww > 0.001:
		# The blade is a bar across the line the cut comes down: nine key wards, blended like the stances.
		var w := blend(q, WARD_MID, WARD_SIDE)
		var wh: Vector3 = w[0]
		var wb: Vector3 = (w[1] as Vector3).normalized()
		want_hilt = want_hilt.lerp(wh, ww)
		want_blade = _dir(want_blade, wb, ww)
		want_edge = want_edge.lerp(w[2], ww)
	if mode == OPEN:
		want_blade = (want_blade + Vector3(-fling.x, fling.y, 0.0) * 0.9).normalized()
	if at_once:
		hilt = want_hilt
		blade = want_blade.normalized()
	else:
		# the strike is drawn exactly as computed; everything else settles in over a few frames
		var k := 1.0 if (mode == CUT and cut_s > 0.0) else 1.0 - exp(-dt * 60.0)
		hilt = hilt.lerp(want_hilt, k)
		blade = _turn(blade, want_blade, k)
	# Hasuji: in a cut the edge leads along the line the blade is travelling.
	var tip_now := hilt + blade * BLADE
	var moved := (tip_now - _tip_m) / maxf(dt, 0.0001)
	_tip_m = tip_now
	moved -= blade * moved.dot(blade)
	var e_want := want_edge - blade * want_edge.dot(blade)
	if mode == CUT and not at_once and moved.length() > 1.5:
		e_want = moved
	if e_want.length() > 0.05:
		e_want = e_want.normalized()
		edge = e_want if at_once else _turn(edge, e_want, 0.35)


## The blade as a segment part-way between the last tick and this one: [base, tip].
func blade_at(k: float) -> Array:
	return [prev_base.lerp(base_w, k), prev_tip.lerp(tip_w, k)]


## How fast the point `u` (0 guard .. 1 tip) of the blade moved this tick, in world space.
func speed_at(u: float, dt: float) -> Vector3:
	return (base_w.lerp(tip_w, u) - prev_base.lerp(prev_tip, u)) / maxf(dt, 0.0001)
