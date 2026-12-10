class_name DuelSim
extends RefCounted
## The duel's rules as a pure simulation at 60 ticks a second: no rendering, no engine physics.
## Two identical fighters on a flat plane, always facing each other. Everything a rule needs is a
## number in RULES, so a rule change is one edit and a re-run of the bot matrix.

const DT := 1.0 / 60.0
const THRUST := 0
const SLASH := 1
const CLEAVE := 2
enum { IDLE, WINDUP, RECOVER, PARRY, EVADE, STUN }
enum { EV_NONE, EV_LEFT, EV_RIGHT, EV_BACK }

static var RULES := {
	"wounds_to_lose": 3,
	"guard_max": 100.0,
	"windup": [0.33, 0.40, 0.65],        # seconds you can see each cut coming
	"reach": [2.6, 2.2, 2.3],
	"block_cost": [12.0, 8.0, 34.0],     # guard a blocked cut takes
	"parry_window": [0.10, 0.14, 0.20],  # how early a parry may be pressed
	"parry_total": 0.40,                 # a parry that catches nothing leaves you open this long
	"whiff_recover": [0.50, 0.55, 0.75],
	"chain_slow": 0.06,                  # each further link of a chain starts this much slower
	"chain_max": 3,
	"block_recover": 0.18,               # attacker after a blocked cut (may continue the chain)
	"block_lock": 0.20,                  # defender after blocking: may only defend
	"chain_end_recover": 0.45,
	"parried_recover": 0.32,
	"parried_guard": 30.0,
	"hit_recover": 0.30,
	"hit_stun": 0.60,
	"guard_break_stun": 0.90,
	"evade_time": 0.28,
	"evade_speed": 6.0,
	"evade_recover": 0.12,
	"move_speed": 4.5,
	"block_move": 0.45,                  # movement multiplier while blocking
	"delay_max": 0.25,
	"switch_remaining": 0.6,             # a switched cut shows this share of its wind-up again...
	"switch_min": 0.25,                  # ...and never less than this many seconds
	"bend_cutoff": 0.10,                 # no bends in the last moment before the cut lands
	"feint_recover": 0.12,
	"tempo_hit": 0.30, "tempo_parry": 0.35, "tempo_evade": 0.20, "tempo_block": 0.05,
	"tempo_feint": 0.15, "tempo_switch": 0.10, "tempo_delay": 0.05,
	"tempo_floor_for_bends": -0.7,
	"tempo_decay": 0.05,
	"guard_regen": 4.0, "guard_regen_tempo": 10.0, "guard_regen_wait": 1.0,
	"reset_distance": 3.6,
	"clash_recover": 0.30,
}


class Fighter:
	var pos := Vector2.ZERO
	var wounds := 0
	var guard := 100.0
	var st := IDLE
	var t := 0.0            # time in the current state
	var dur := 0.0          # length of the current state (RECOVER, STUN, EVADE)
	var cut := 0
	var total := 0.0        # wind-up length of the cut in progress
	var delayed := 0.0
	var switched := false
	var chain := 0
	var lock := 0.0         # after blocking: may only defend
	var blocking := false
	var since_block := 9.0
	var evade := EV_NONE
	var evade_dir := Vector2.ZERO
	var events: Array[String] = []   # what happened to this fighter this tick (for bots, stats, display)


class Inp:
	var move := Vector2.ZERO   # x = to my right, y = toward the opponent
	var cut := -1              # press: start a cut, or switch to it during a wind-up
	var hold := false          # hold the cut button: delay the cut
	var block := false
	var parry := false         # press
	var evade := EV_NONE       # press
	var feint := false         # press


var f: Array[Fighter] = [Fighter.new(), Fighter.new()]
var tempo := 0.0               # +1 = fighter 0 holds all of it, -1 = fighter 1
var time := 0.0
var stats := {}


func _init() -> void:
	reset_round()


func reset_round() -> void:
	for i in 2:
		var x := f[i]
		x.pos = Vector2(0, -1.8 if i == 0 else 1.8)
		x.guard = RULES["guard_max"]
		x.wounds = 0
		x.st = IDLE
		x.t = 0.0
		x.chain = 0
		x.lock = 0.0
	tempo = 0.0
	time = 0.0


func tempo_of(i: int) -> float:
	return tempo if i == 0 else -tempo


func _give_tempo(i: int, amount: float) -> void:
	tempo = clampf(tempo + (amount if i == 0 else -amount), -1.0, 1.0)


func distance() -> float:
	return f[0].pos.distance_to(f[1].pos)


func winner() -> int:
	if f[0].wounds >= int(RULES["wounds_to_lose"]):
		return 1
	if f[1].wounds >= int(RULES["wounds_to_lose"]):
		return 0
	return -1


func _count(key: String) -> void:
	stats[key] = int(stats.get(key, 0)) + 1


func _go(x: Fighter, st: int, dur := 0.0) -> void:
	x.st = st
	x.t = 0.0
	x.dur = dur
	x.blocking = false


func windup_of(cut: int, chain: int) -> float:
	return float(RULES["windup"][cut]) + float(RULES["chain_slow"]) * chain


func step(inputs: Array) -> void:
	time += DT
	for i in 2:
		f[i].events.clear()
	var landing: Array[int] = []
	for i in 2:
		var x := f[i]
		var inp: Inp = inputs[i]
		var o := f[1 - i]
		var toward := (o.pos - x.pos).normalized() if o.pos.distance_to(x.pos) > 0.01 else Vector2(0, 1)
		var right := Vector2(toward.y, -toward.x)
		x.t += DT
		x.lock = maxf(0.0, x.lock - DT)
		x.since_block += DT
		var can_bend := tempo_of(i) > float(RULES["tempo_floor_for_bends"])
		match x.st:
			IDLE:
				x.blocking = inp.block
				if inp.evade != EV_NONE:
					_go(x, EVADE, RULES["evade_time"])
					x.evade = inp.evade
					x.evade_dir = -toward if inp.evade == EV_BACK else (right if inp.evade == EV_RIGHT else -right)
				elif inp.parry:
					_go(x, PARRY, RULES["parry_total"])
				elif inp.cut >= 0 and x.lock <= 0.0 and not inp.block:
					_go(x, WINDUP)
					x.cut = inp.cut
					x.total = windup_of(inp.cut, x.chain)
					x.delayed = 0.0
					x.switched = false
					x.events.append("start")
				else:
					var speed: float = float(RULES["move_speed"]) * (float(RULES["block_move"]) if x.blocking else 1.0)
					x.pos += (toward * inp.move.y + right * inp.move.x).limit_length(1.0) * speed * DT
				if x.blocking:
					x.since_block = 0.0
			WINDUP:
				var left := x.total - x.t
				if left > float(RULES["bend_cutoff"]) and can_bend:
					if inp.feint:
						_give_tempo(i, -float(RULES["tempo_feint"]))
						_go(x, RECOVER, RULES["feint_recover"])
						x.events.append("feint")
						_count("feint")
						continue
					if inp.cut >= 0 and inp.cut != x.cut and not x.switched:
						x.cut = inp.cut
						x.switched = true
						var full := windup_of(inp.cut, x.chain)
						var remain := maxf(full * float(RULES["switch_remaining"]), float(RULES["switch_min"]))
						x.total = x.t + remain
						_give_tempo(i, -float(RULES["tempo_switch"]))
						x.events.append("switch")
						_count("switch")
				if x.t >= x.total:
					if inp.hold and x.delayed < float(RULES["delay_max"]) and can_bend:
						if x.delayed == 0.0:
							_give_tempo(i, -float(RULES["tempo_delay"]))
						x.delayed += DT
						x.total += DT
					else:
						landing.append(i)
			RECOVER, STUN, PARRY:
				if x.t >= x.dur:
					_go(x, IDLE)
			EVADE:
				x.pos += x.evade_dir * float(RULES["evade_speed"]) * DT
				if x.t >= x.dur:
					_go(x, RECOVER, RULES["evade_recover"])
		# Guard comes back only when you are not turtling: after a moment without blocking, faster with tempo.
		if x.since_block > float(RULES["guard_regen_wait"]) and x.st != STUN:
			x.guard = minf(RULES["guard_max"], x.guard + (float(RULES["guard_regen"]) + float(RULES["guard_regen_tempo"]) * maxf(tempo_of(i), 0.0)) * DT)
	tempo = move_toward(tempo, 0.0, float(RULES["tempo_decay"]) * DT)
	if landing.size() == 2 and distance() <= maxf(float(RULES["reach"][f[0].cut]), float(RULES["reach"][f[1].cut])):
		# Both cuts arrive on the same instant: the blades meet. Nobody is wounded, both recoil.
		for i in 2:
			_go(f[i], RECOVER, RULES["clash_recover"])
			f[i].chain = 0
			f[i].events.append("clash")
		_count("clash")
	else:
		for i in landing:
			_land(i)
	# Keep them from walking through each other.
	if distance() < 1.5:
		var push := (f[1].pos - f[0].pos).normalized() * (1.5 - distance()) * 0.5
		f[0].pos -= push
		f[1].pos += push


## A cut reaches the end of its wind-up: what does it meet?
func _land(i: int) -> void:
	var a := f[i]
	var d := f[1 - i]
	var cut := a.cut
	var name: String = ["thrust", "slash", "cleave"][cut]
	if a.st != WINDUP:
		return  # already interrupted this tick
	var in_reach := distance() <= float(RULES["reach"][cut])
	var sidestepping := d.st == EVADE and d.evade != EV_BACK
	if not in_reach or (sidestepping and cut != SLASH):
		# Out of reach, or a narrow cut against a sidestep: it cuts air.
		_go(a, RECOVER, RULES["whiff_recover"][cut])
		a.chain = 0
		a.events.append("whiff")
		if d.st == EVADE:
			_give_tempo(1 - i, RULES["tempo_evade"])
			d.events.append("evaded")
			_count("evaded_" + name)
		else:
			_count("spaced_" + name)
		return
	if d.st == PARRY and d.t <= float(RULES["parry_window"][cut]) + DT:
		_go(a, RECOVER, RULES["parried_recover"])
		a.chain = 0
		a.guard = maxf(0.0, a.guard - float(RULES["parried_guard"]))
		a.events.append("parried")
		d.events.append("parry")
		_go(d, IDLE)
		_give_tempo(1 - i, RULES["tempo_parry"])
		_count("parried_" + name)
		return
	if d.st == IDLE and d.blocking:
		d.guard -= float(RULES["block_cost"][cut])
		d.lock = RULES["block_lock"]
		d.since_block = 0.0
		d.events.append("block")
		_give_tempo(1 - i, RULES["tempo_block"])
		_count("blocked_" + name)
		if d.guard <= 0.0:
			d.guard = float(RULES["guard_max"]) * 0.5
			_go(d, STUN, RULES["guard_break_stun"])
			d.events.append("guard_break")
			_count("guard_break")
		a.chain += 1
		if a.chain >= int(RULES["chain_max"]):
			a.chain = 0
			_go(a, RECOVER, RULES["chain_end_recover"])
		else:
			_go(a, RECOVER, RULES["block_recover"])
		a.events.append("blocked")
		return
	# Nothing in the way: a wound.
	d.wounds += 1
	d.events.append("wounded")
	a.events.append("hit")
	_count("wound_" + name)
	_count("wound_on_" + ["idle", "windup", "recover", "parry", "evade", "stun"][d.st])
	_give_tempo(i, RULES["tempo_hit"])
	_go(a, RECOVER, RULES["hit_recover"])
	a.chain = 0
	_go(d, STUN, RULES["hit_stun"])
	d.chain = 0
	var away := (d.pos - a.pos).normalized()
	var mid := (a.pos + d.pos) * 0.5
	a.pos = mid - away * float(RULES["reset_distance"]) * 0.5
	d.pos = mid + away * float(RULES["reset_distance"]) * 0.5
