extends RefCounted
## --yard-test: the yard's own rules, checked headless through the real tick. Must end "yard test: 0 failed".

const W := preload("res://grid/grid_swordsman.gd")
const Rival := preload("res://grid/rival.gd")
var bad := 0
var y: Node


func ok(cond: bool, what: String, detail := "") -> void:
	print("%s  %s%s" % ["PASS" if cond else "FAIL", what, ("   " + detail) if detail != "" else ""])
	if not cond:
		bad += 1


func ticks(n: int) -> void:
	for k in n:
		y._t += 1.0 / 120.0
		y.sim(1.0 / 120.0)


## Everybody stands still and does nothing (the enemies' pilots are taken away) so that one rule at a time is seen.
func still() -> void:
	y._n_enemies = 2
	y._build()
	for f in y.F:
		f.pilot = null


func run(yard: Node) -> int:
	y = yard
	# --- reading a stroke
	ok(y.read_form([Vector2i(-1, 0), Vector2i(0, 0), Vector2i(1, 0)]) == "wall", "a row writes WALL")
	ok(y.read_form([Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1)]) == "wall", "... the top row, right to left, too")
	ok(y.read_form([Vector2i(0, 1), Vector2i(0, 0), Vector2i(0, -1)]) == "root", "a column writes ROOT")
	ok(y.read_form([Vector2i(-1, -1), Vector2i(0, 0), Vector2i(1, 1)]) == "decoy", "a diagonal writes DECOY")
	ok(y.read_form([Vector2i(0, 0), Vector2i(1, 0)]) == "", "two cells write nothing")
	ok(y.read_form([Vector2i(-1, 0), Vector2i(0, 0), Vector2i(0, 1)]) == "", "a bent stroke writes nothing")
	# --- lock
	still()
	ok(y.F[0].target == 1, "the fight starts locked onto the first enemy")
	y.lock_next()
	ok(y.F[0].target == 2, "Q switches to the other", "target=%d" % y.F[0].target)
	y.lock_next()
	ok(y.F[0].target == 1, "... and back")
	y.unlock()
	ok(y.F[0].target == -1, "R lets go")
	y.lock_next()
	ok(y.F[0].target in [1, 2], "Q locks on again from free")
	# --- papers: an empty one cannot be written while locked, a full one is used up
	y.paper_key(0)
	ok(String(y.papers[0]) == "" and y.walls.size() == 1, "paper 1 (WALL) is used and is then empty")
	y.paper_key(0)
	ok(y._draw_slot == -1, "an empty paper cannot be written while locked on")
	y.unlock()
	y.paper_key(0)
	ok(y._draw_slot == 0, "... unlocked it can")
	y._ink.assign([Vector2i(0, 1), Vector2i(0, 0), Vector2i(0, -1)])
	y._written()
	ok(String(y.papers[0]) == "root" and y._draw_slot == -1, "a column drawn on it: the paper now holds ROOT")
	# --- a hit in a duel, from the side, in the back
	still()
	var me = y.F[0]
	me.target = 1
	y.body_hit(1, 0, me.w.pos, 0.8, Vector3(0, 0, 1), false, true)
	ok(is_equal_approx(me.hp, 75.0), "a cut from the one you fight: 25", "hp=%.1f" % me.hp)
	ok(me.w.mode == W.OPEN, "... and it knocks your sword away")
	ticks(80)
	me.w.mode = W.READY
	y.flank = 1
	y.body_hit(2, 0, me.w.pos, 0.8, Vector3(0, 0, 1), false, false)
	ok(is_equal_approx(me.hp, 62.5), "a cut from the side: half of it", "hp=%.1f" % me.hp)
	ok(me.w.mode != W.OPEN and me.w.stumble > 0.0, "... a stumble, the sword stays in hand", "mode=%d" % me.w.mode)
	ok(me.held <= 0.0, "... and never hobbles")
	ticks(80)
	me.target = -1
	y.body_hit(2, 0, me.w.pos, 0.8, Vector3(0, 0, 1), false, false)
	ok(is_equal_approx(me.hp, 37.5), "unlocked, a cut in the back does all of it", "hp=%.1f" % me.hp)
	y.body_hit(1, 0, me.w.pos, 0.8, Vector3(0, 0, 1), false, false)
	ok(is_equal_approx(me.hp, 37.5), "a second blow in the same moment finds nothing (two cannot hit at once)")
	# --- hobbled
	still()
	me = y.F[0]
	var e = y.F[1]
	e.target = 0
	y.body_hit(0, 1, e.w.pos, 1.3, Vector3(0, 0, -1), false, true)
	ok(is_equal_approx(e.hp, 60.0) and e.held > 2.9 and e.held_word == "HOBBLED", "a heavy cut: 40 and HOBBLED", "hp=%.1f held=%.2f" % [e.hp, e.held])
	var at: Vector3 = e.w.pos
	e.inp.move = Vector2(0, 1)
	ticks(240)
	e.inp.move = Vector2(0, 1)
	ok(e.w.pos.distance_to(at) < 0.7, "hobbled, it does not walk (only the blow's own knock moves it)", "moved %.2f" % e.w.pos.distance_to(at))
	ticks(150)
	at = e.w.pos
	for k in 120:
		e.inp.move = Vector2(0, 1)
		ticks(1)
	ok(e.held <= 0.0 and e.w.pos.distance_to(at) > 1.0, "after %.0f s it walks again" % y.HOBBLE, "moved %.2f" % e.w.pos.distance_to(at))
	# --- the wall
	still()
	me = y.F[0]
	me.target = 1
	ok(y.cast(0, "wall"), "WALL is cast")
	ok(y.wall_between(me.w.pos, y.F[2].w.pos), "it stands between you and the enemy you are NOT fighting")
	ok(not y.wall_between(me.w.pos, y.F[1].w.pos), "... and not between you and the one you are")
	var other = y.F[2]
	other.target = 0
	var side0: float = (other.w.pos - (y.walls[0]["c"] as Vector3)).dot(y.walls[0]["n"])
	for k in 360:
		other.inp.move = Vector2(0, 1)
		ticks(1)
	var side1: float = (other.w.pos - (y.walls[0]["c"] as Vector3)).dot(y.walls[0]["n"])
	ok(side0 * side1 > 0.0 and absf(side1) >= 0.4, "walking straight at you, it is stopped by the wall", "depth %.2f -> %.2f" % [side0, side1])
	ticks(int(y.WALL_LIFE * 120.0))
	ok(y.walls.is_empty(), "the wall is gone after %.0f s" % y.WALL_LIFE)
	# --- root
	still()
	me = y.F[0]
	me.target = 2
	ok(y.cast(0, "root") and y.F[2].held > 3.0 and y.F[2].held_word == "ROOTED" and y.F[1].held <= 0.0, "ROOT pins the one you are locked onto, not the other")
	me.target = -1
	y._yaw = 0.0
	ok(y.cast(0, "root") and (y.F[1].held > 3.0 or y.F[2].held > 3.4), "unlocked, ROOT takes the enemy you look at")
	# --- decoy
	still()
	me = y.F[0]
	for i in [1, 2]:
		y.F[i].pilot = Rival.new(1, 0, 3 + i)
		y.F[i].pilot.health_mode = true
	ok(y.cast(0, "decoy"), "DECOY is cast")
	ticks(2)
	var d: int = y._decoy
	ok(y.F[d].alive and y.F[1].target == d and y.F[2].target == d, "both enemies go for the decoy", "targets %d %d" % [y.F[1].target, y.F[2].target])
	var hp0: float = me.hp
	var popped := false
	for k in 120 * 5:
		ticks(1)
		if not y.F[d].alive:
			popped = true
			break
	ok(popped, "it is gone once touched, or after %.0f s" % y.DECOY_LIFE)
	ticks(2)
	ok(y.F[1].target == 0 and y.F[2].target == 0, "... and they are after you again")
	ok(is_equal_approx(me.hp, hp0), "nobody hit you meanwhile", "hp %.1f -> %.1f" % [hp0, me.hp])
	# --- unlocked, the sword does nothing
	still()
	me = y.F[0]
	y.unlock()
	me.inp.cut = true
	y._free_input(me, Vector2.ZERO)
	ok(not me.inp.cut and not me.inp.ward, "unlocked, no cut and no block")
	ok(is_equal_approx(me.w.run_mul, y.SPRINT), "... and you run", "x%.1f" % me.w.run_mul)
	# --- a whole fight plays through
	y._p0 = 2
	y._n_enemies = 2
	y._level = 0
	y._build()
	var n := 0
	while y.result == "" and n < 120 * 240:
		ticks(1)
		n += 1
	ok(y.result != "", "a whole fight (the computer as you, against two novices) comes to an end", "%s after %.1f s" % [y.result, n / 120.0])
	print("yard test: %d failed" % bad)
	return bad
