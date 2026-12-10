class_name BoutHud
extends Control
## The bout's HUD, drawn by hand in the same serif as the rest: a score strip at the top centre
## (wounds taken, rounds won, posture, the clock), announcements in the upper third, the end screen,
## and the title / pause overlay. Everything is pale on a dark outline: the sky behind is bright.
## grid_duel.gd sets the fields each frame and calls update().
##
## The health mode (Bout.mode "health") has its own top: two health bars (you left, the rival right, what is left
## standing against the centre), each draining smoothly with a pale trail of the damage just taken, the posture bar
## beneath, the rival's level name, and a hit's damage number for a moment under the bar where the health went.
## No round pips and no clock there. damage() and broke() are called by the duel as things happen.

const INK := Color(0.07, 0.05, 0.10)
const PAPER := Color(0.97, 0.93, 0.84)
const GOLD := Color(1.0, 0.80, 0.36)
const RED := Color(1.0, 0.30, 0.22)
const BLOOD := Color(0.84, 0.20, 0.15)      # health left
const GUARD := Color(0.62, 0.84, 1.0)       # posture left
const TRAIL_HOLD := 0.45       # the pale trail of a hit stands this long, then follows the bar down
const NUMBER_TIME := 1.1       # a damage number is on screen this long
const CONTROLS := [
	["MOUSE", "move over the nine cells: each cell is a stance"],
	["", "one step to the next cell keeps your grip; flailing loses it"],
	["LEFT hold + drag", "cut along the line you drag into another cell"],
	["", "two cuts flow: follow up on a new line.  A third is weak"],
	["", "let go in the wind-up: a feint.  Short cuts need a step"],
	["RIGHT hold", "ward the cell you are in; arriving just in time parries"],
	["", "a cut out of a ward is slower, unless you have just blocked"],
	["F", "parry: out of a ward, as the blow arrives in that cell. Their sword is pushed"],
	["E / MIDDLE", "thrust, from MIDDLE or LOW"],
	["W A S D", "move      SHIFT  dash      SPACE  jump"],
	["V", "how the push of a parry is aimed (freeze / flick / lean)"],
	["N", "after your parry the blade follows the push / stays in its cell"],
	["TAB / T", "in practice: the lessons / slow motion"],
	["B   H   R", "blocking rule      hide the HUD      restart"],
	["Esc / P", "pause and show this"],
]

var font: Font
var bout: Bout                 # null in practice: no score strip
var posture: Array[float] = [1.0, 1.0]
var names: Array[String] = ["YOU", "RIVAL"]
var overlay := ""              # "", "title", "pause"
var title := "DUSK DUEL"
var show_hud := true           # false: only the overlay is drawn (--nohud, H)
var level := -2                # the rival chosen (0 novice, 1 adept, 2 master; -1 the scripted drill; -2 not shown)
var game := "rounds"           # the game mode (for the overlay's one line of rules)
var from_hub := false          # the fight was started from the hub: the end and pause screens offer the way back

var _say := ""
var _say_sub := ""
var _say_color := PAPER
var _say_t := 0.0
var _clock := 0.0
var _hp: Array[float] = [1.0, 1.0]          # health as drawn (0..1), easing to the real value
var _trail: Array[float] = [1.0, 1.0]       # the pale "recent damage" behind it
var _trail_hold: Array[float] = [0.0, 0.0]
var _numbers: Array = []                    # [victim, amount, broken, seconds left, health fraction after the hit]
var _broke: Array[float] = [0.0, 0.0]       # guard broken: seconds of the opening left


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func announce(text: String, sub: String, color: Color, seconds: float) -> void:
	_say = text
	_say_sub = sub
	_say_color = color
	_say_t = seconds


func clear() -> void:
	_say_t = 0.0


## Health mode: `victim` has just lost `amount` (shown for a moment under its bar; `broken`: into a broken guard).
func damage(victim: int, amount: float, broken: bool) -> void:
	var left := 0.0 if bout == null else bout.health[victim] / Bout.HEALTH
	_numbers.append([victim, amount, broken, NUMBER_TIME, left])
	_trail_hold[victim] = TRAIL_HOLD
	if broken:
		_broke[victim] = 0.0       # the opening is used up
	if _numbers.size() > 6:
		_numbers.pop_front()


## Health mode: `victim`'s guard broke and stands open for `seconds`.
func broke(victim: int, seconds: float) -> void:
	_broke[victim] = seconds


func _track(delta: float) -> void:
	for k in 2:
		var real := clampf(bout.health[k] / Bout.HEALTH, 0.0, 1.0)
		if real > _hp[k] + 0.001:
			_hp[k] = real              # a new fight: full at once, nothing left over from the last
			_trail[k] = real
			_trail_hold[k] = 0.0
			_broke[k] = 0.0
			_numbers = _numbers.filter(func(n: Array) -> bool: return int(n[0]) != k)
		_hp[k] = maxf(real, _hp[k] - maxf(0.9, (_hp[k] - real) * 9.0) * delta)       # drains smoothly, in about a fifth of a second
		_trail_hold[k] = maxf(0.0, _trail_hold[k] - delta)
		if _trail_hold[k] <= 0.0:
			_trail[k] = maxf(_hp[k], _trail[k] - 0.45 * delta)
		_trail[k] = maxf(_trail[k], _hp[k])
		_broke[k] = maxf(0.0, _broke[k] - delta)
	for n: Array in _numbers:
		n[3] = float(n[3]) - delta
	_numbers = _numbers.filter(func(n: Array) -> bool: return float(n[3]) > 0.0)


func update(delta: float) -> void:
	_say_t = maxf(0.0, _say_t - delta)
	_clock += delta
	if bout != null and bout.is_health():
		_track(delta)
	queue_redraw()


func _draw() -> void:
	if font == null:
		return
	var s := size.y / 900.0
	if show_hud and bout != null and overlay != "title":
		if bout.is_health():
			_health(s)
		else:
			_score(s)
		if bout.end_shown():
			_end_screen(s)
		elif _say_t > 0.0 and bout.phase != Bout.MATCH_END:
			var a := clampf(_say_t / 0.25, 0.0, 1.0)
			_centre(size.y * 0.215, _say, 64.0 * s, _say_color, a)
			if _say_sub != "":
				_centre(size.y * 0.215 + 38.0 * s, _say_sub, 24.0 * s, PAPER, a)
	if overlay != "":
		_overlay(s)


# ---------------------------------------------------------------- pieces

func _score(s: float) -> void:
	var cx := size.x * 0.5
	var top := 14.0 * s
	draw_rect(Rect2(cx - 334.0 * s, top, 668.0 * s, 82.0 * s), Color(INK, 0.46))
	draw_rect(Rect2(cx - 334.0 * s, top, 668.0 * s, 82.0 * s), Color(PAPER, 0.22), false, 1.0)
	if bout.sudden:
		_centre(top + 42.0 * s, "LAST CUT", 26.0 * s, GOLD)
	else:
		var low := bout.clock <= 10.0 and bout.phase == Bout.FIGHT
		_centre(top + 46.0 * s, bout.clock_text(), 42.0 * s, RED if low else PAPER)
	_centre(top + 70.0 * s, "ROUND %d" % bout.round_no, 16.0 * s, Color(PAPER, 0.85))
	for k in 2:
		var dir := -1.0 if k == 0 else 1.0
		# rounds won: diamonds beside the clock
		for j in Bout.ROUNDS_TO_WIN:
			_pip(Vector2(cx + dir * (84.0 + 25.0 * j) * s, top + 31.0 * s), 9.0 * s, j < bout.rounds[k])
		# wounds taken this round: cut marks
		for j in Bout.WOUNDS_TO_LOSE:
			_mark(Vector2(cx + dir * (172.0 + 24.0 * j) * s, top + 27.0 * s), 10.0 * s, j < bout.wounds[k])
		var edge := cx + dir * 320.0 * s
		var label := names[k]
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(int(22.0 * s), 8)).x
		_text(Vector2(edge if k == 0 else edge - w, top + 35.0 * s), label, 22.0 * s, PAPER)
		# posture: what is left before a ward gives way
		var bar_w := 164.0 * s
		var x0 := edge if k == 0 else edge - bar_w
		var bar := Rect2(x0, top + 50.0 * s, bar_w, 7.0 * s)
		draw_rect(bar.grow(2.0), INK)
		draw_rect(bar, Color(PAPER, 0.18))
		var v := clampf(posture[k], 0.0, 1.0)
		var fill := Rect2(x0 if k == 0 else x0 + bar_w * (1.0 - v), bar.position.y, bar_w * v, bar.size.y)
		draw_rect(fill, RED if v < 0.3 else Color(0.62, 0.84, 1.0))
		var pw := font.get_string_size("posture", HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(int(13.0 * s), 8)).x
		_text(Vector2(x0 if k == 0 else x0 + bar_w - pw, top + 74.0 * s), "posture", 13.0 * s, Color(PAPER, 0.8))


## The health mode's top: a bar each side of the centre, what is left standing against the centre.
func _health(s: float) -> void:
	var cx := size.x * 0.5
	var top := 34.0 * s
	var inner := 150.0 * s
	var bar_w := minf(540.0 * s, cx - inner - 28.0 * s)
	var bar_h := 22.0 * s
	# the centre: the mode's name between two small diamonds, where the clock is in the other mode
	_centre(top + 17.0 * s, Session.MODE_NAMES["health"], 20.0 * s, Color(PAPER, 0.9))
	_pip(Vector2(cx - 92.0 * s, top + 10.0 * s), 5.0 * s, true)
	_pip(Vector2(cx + 92.0 * s, top + 10.0 * s), 5.0 * s, true)
	for k in 2:
		var dir := -1.0 if k == 0 else 1.0
		var x_in := cx + dir * inner            # the end at the centre: health stands against it
		var x_out := x_in + dir * bar_w         # the outer end: where it drains from
		var x0 := minf(x_in, x_out)
		var bar := Rect2(x0, top, bar_w, bar_h)
		draw_rect(bar.grow(3.0 * s), INK)
		draw_rect(bar, Color(PAPER, 0.16))
		var v := clampf(_hp[k], 0.0, 1.0)
		var tr := clampf(_trail[k], 0.0, 1.0)
		if tr > v:
			draw_rect(_span(x_in, dir, bar_w * v, bar_w * tr, top, bar_h), Color(PAPER, 0.92))      # the damage just taken
		var low := v <= 0.25 and bout.phase == Bout.FIGHT
		var tone := BLOOD.lerp(RED, 0.5 + 0.5 * sin(_clock * 9.0)) if low else BLOOD
		draw_rect(_span(x_in, dir, 0.0, bar_w * v, top, bar_h), tone)
		draw_rect(_span(x_in, dir, 0.0, bar_w * v, top, 4.0 * s), Color(1.0, 0.62, 0.50, 0.55))    # a lighter edge along the top
		for q: float in [0.25, 0.5, 0.75]:
			var qx := x_in + dir * bar_w * q
			draw_line(Vector2(qx, top + bar_h - 6.0 * s), Vector2(qx, top + bar_h), Color(INK, 0.55), 1.0)
		draw_rect(bar, Color(PAPER, 0.35), false, 1.0)
		# the name over the outer end, the number over the inner end
		var label := names[k]
		var n := maxi(int(22.0 * s), 8)
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, n).x
		_text(Vector2(x_out if k == 0 else x_out - w, top - 8.0 * s), label, 22.0 * s, PAPER)
		var left := str(int(ceil(bout.health[k])))
		var lw := font.get_string_size(left, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(int(20.0 * s), 8)).x
		_text(Vector2(x_in - lw - 6.0 * s if k == 0 else x_in + 6.0 * s, top - 8.0 * s), left, 20.0 * s, RED if low else Color(PAPER, 0.92))
		# posture beneath: what is left before the guard gives way
		var p_w := bar_w * 0.62
		var p_top := top + bar_h + 9.0 * s
		var p_h := 8.0 * s
		var p_bar := Rect2(minf(x_in, x_in + dir * p_w), p_top, p_w, p_h)
		draw_rect(p_bar.grow(2.0 * s), INK)
		draw_rect(p_bar, Color(PAPER, 0.16))
		var pv := clampf(posture[k], 0.0, 1.0)
		var open := _broke[k] > 0.0
		var p_tone := GUARD
		if open:
			p_tone = GOLD.lerp(RED, 0.5 + 0.5 * sin(_clock * 22.0))
		elif pv < 0.3:
			p_tone = RED
		draw_rect(_span(x_in, dir, 0.0, p_w * pv, p_top, p_h), p_tone)
		var word := "GUARD BROKEN" if open else "guard"
		var wn := maxi(int((16.0 if open else 13.0) * s), 8)
		var ww := font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, wn).x
		var wx := x_in + dir * (p_w + 10.0 * s)
		_text(Vector2(wx - ww if k == 0 else wx, p_top + p_h + 1.0 * s), word, float(wn), p_tone if open else Color(PAPER, 0.8))
	# damage numbers: under the bar, where the health went
	for num: Array in _numbers:
		var k: int = num[0]
		var dir := -1.0 if k == 0 else 1.0
		var age := NUMBER_TIME - float(num[3])
		var a := clampf(float(num[3]) / 0.3, 0.0, 1.0)
		var big := float(num[1]) >= 20.0
		var px := (40.0 if big else 28.0) * s * (1.0 + 0.35 * maxf(0.0, 1.0 - age / 0.12))
		var text := "-%d" % int(num[1]) if is_equal_approx(float(num[1]), roundf(float(num[1]))) else "-%.1f" % float(num[1])
		var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(int(px), 8)).x
		var x := cx + dir * (inner + bar_w * clampf(float(num[4]) + 0.06, 0.12, 0.92)) - tw * 0.5
		var y := top + bar_h + 62.0 * s + 14.0 * s * minf(age / NUMBER_TIME, 1.0)
		_text(Vector2(x, y), text, px, GOLD if k == 1 else RED, a)
		if num[2]:
			var more := "guard broken  x%.1f" % Bout.BREAK_MULT
			var mw := font.get_string_size(more, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(int(16.0 * s), 8)).x
			_text(Vector2(x + tw * 0.5 - mw * 0.5, y + 20.0 * s), more, 16.0 * s, PAPER, a)


## A piece of a bar that grows from the centre end outward: from `a` to `b` pixels along it.
func _span(x_in: float, dir: float, a: float, b: float, top: float, h: float) -> Rect2:
	var x0 := x_in + dir * a
	var x1 := x_in + dir * b
	return Rect2(minf(x0, x1), top, absf(x1 - x0), h)


func _pip(at: Vector2, r: float, won: bool) -> void:
	var outer := PackedVector2Array([at + Vector2(0, -r - 3), at + Vector2(r + 3, 0), at + Vector2(0, r + 3), at + Vector2(-r - 3, 0)])
	var inner := PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0)])
	draw_colored_polygon(outer, INK)
	if won:
		draw_colored_polygon(inner, GOLD)
	else:
		inner.append(inner[0])
		draw_polyline(inner, Color(PAPER, 0.55), 1.5, true)


func _mark(at: Vector2, r: float, taken: bool) -> void:
	var a := at + Vector2(r * 0.55, -r)
	var b := at + Vector2(-r * 0.55, r)
	draw_line(a, b, INK, 9.0, true)
	draw_line(a, b, RED if taken else Color(PAPER, 0.30), 4.5 if taken else 2.0, true)


func _end_screen(s: float) -> void:
	var won := bout.winner == 0
	var a := 1.0 if not bout.is_health() else clampf((bout.t - Bout.END_BEAT) / 0.35, 0.0, 1.0)      # (the health mode's comes up after the last blow)
	draw_rect(Rect2(0.0, size.y * 0.125, size.x, size.y * 0.30), Color(INK, 0.62 * a))
	if bout.winner < 0:
		_centre(size.y * 0.265, "DRAWN", 88.0 * s, PAPER, a)
		_centre(size.y * 0.325, "Both fall", 30.0 * s, PAPER, a)
	else:
		_centre(size.y * 0.265, "VICTORY" if won else "DEFEAT", 88.0 * s, GOLD if won else RED, a)
		_centre(size.y * 0.325, "%s    %s" % ["You win" if won else "You lose", bout.detail()], 30.0 * s, PAPER, a)
	if from_hub:
		_centre(size.y * 0.39, "ENTER  fight again        ESC  return", 22.0 * s, Color(PAPER, 0.9), a)
	else:
		_centre(size.y * 0.39, "ENTER or SPACE  play again        G  change opponent        Esc  controls", 22.0 * s, Color(PAPER, 0.9), a)


func _overlay(s: float) -> void:
	var cx := size.x * 0.5
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.03, 0.07, 0.68))
	if overlay == "title":
		_centre(size.y * 0.215, title, 104.0 * s, Color(1.0, 0.86, 0.62))
		_centre(size.y * 0.275, "a duel of nine stances", 24.0 * s, Color(PAPER, 0.85))
	else:
		_centre(size.y * 0.215, "PAUSED", 80.0 * s, PAPER)
		_centre(size.y * 0.275, title, 24.0 * s, Color(1.0, 0.86, 0.62))
	draw_line(Vector2(cx - 430.0 * s, size.y * 0.31), Vector2(cx + 430.0 * s, size.y * 0.31), Color(PAPER, 0.35), 1.0)
	var y := size.y * 0.365
	for row: Array in CONTROLS:
		if row[0] != "":
			_text(Vector2(cx - 430.0 * s, y), row[0], 22.0 * s, GOLD)
		_text(Vector2(cx - 200.0 * s, y), row[1], 22.0 * s, PAPER)
		y += 31.0 * s       # twelve rows since the combat feel revision: they must end above the line at 0.80
	if game == "health":
		_centre(size.y * 0.80, "One unbroken fight. A cut takes 25 health, a heavy cut 40, a thrust 12, a touch 5. Into a broken guard: half as much again.", 22.0 * s, Color(PAPER, 0.9))
	else:
		_centre(size.y * 0.80, "Three wounds lose a round; a heavy cut counts as two. Three rounds win the duel.", 22.0 * s, Color(PAPER, 0.9))
	if level >= -1:
		_levels(size.y * 0.85, 24.0 * s)
	if overlay == "title":
		_centre(size.y * 0.90, "press any key", 32.0 * s, PAPER, 0.65 + 0.35 * sin(_clock * 3.0))
	else:
		if from_hub:
			_centre(size.y * 0.90, "ESC  return to the grounds        P or a click  back to the duel", 26.0 * s, PAPER)
		else:
			_centre(size.y * 0.90, "Esc, P or a click: back to the duel", 26.0 * s, PAPER)


## "1 2 3  your rival:  NOVICE  ADEPT  MASTER", the chosen one in gold.
func _levels(y: float, px: float) -> void:
	var parts: Array = [["1  2  3", GOLD], ["   your rival:   ", Color(PAPER, 0.9)]]
	var names := ["NOVICE", "ADEPT", "MASTER"]
	for k in names.size():
		parts.append([names[k], GOLD if k == level else Color(PAPER, 0.45)])
		if k < names.size() - 1:
			parts.append(["     ", PAPER])
	if level == -1:
		parts.append(["     (now: the scripted drill partner)", Color(PAPER, 0.7)])
	var n := maxi(int(px), 8)
	var total := 0.0
	for part: Array in parts:
		total += font.get_string_size(part[0], HORIZONTAL_ALIGNMENT_LEFT, -1, n).x
	var x := size.x * 0.5 - total * 0.5
	for part: Array in parts:
		_text(Vector2(x, y), part[0], px, part[1])
		x += font.get_string_size(part[0], HORIZONTAL_ALIGNMENT_LEFT, -1, n).x


# ---------------------------------------------------------------- text with a dark outline

func _text(at: Vector2, text: String, px: float, color: Color, alpha := 1.0) -> void:
	var n := maxi(int(px), 8)
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, n, maxi(4, n / 5), Color(INK, alpha * color.a))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, n, Color(color, alpha * color.a))


func _centre(y: float, text: String, px: float, color: Color, alpha := 1.0) -> void:
	var n := maxi(int(px), 8)
	draw_string_outline(font, Vector2(0.0, y), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, n, maxi(4, n / 5), Color(INK, alpha * color.a))
	draw_string(font, Vector2(0.0, y), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, n, Color(color, alpha * color.a))
