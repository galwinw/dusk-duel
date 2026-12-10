class_name HubUi
extends Control
## Everything the hub writes on the screen, drawn by hand in the duel HUD's serif and colours (grid/bout_hud.gd):
## the title card, the plate that fades in beside a station, the compact menu (Tab / Esc), the settings plate,
## the controls hint, and the fade to a fight. hub.gd sets the fields each frame and calls `queue_redraw()`.
## The stations' names themselves are Label3D in the world, not drawn here.

const INK := Color(0.07, 0.05, 0.10)
const PAPER := Color(0.97, 0.93, 0.84)
const GOLD := Color(1.0, 0.80, 0.36)
const RED := Color(1.0, 0.30, 0.22)
const HINTS := [["W A S D", "move"], ["SHIFT", "sprint"], ["CTRL", "walk"], ["MOUSE", "look"], ["E", "use"], ["TAB", "menu"]]
const SETTING_ROWS: Array[String] = ["MASTER VOLUME", "MUSIC", "MOUSE SENSITIVITY", "FULLSCREEN", "BACK"]

var font: Font
var wide: FontVariation            # the same face, letters set apart: names and titles
var title := "DUSK DUEL"
var title_a := 0.0
var hint_a := 0.0
var fade := 0.0
var clock := 0.0
## the plate beside a station: {} or {at: Vector2, a: float, name, blurb, level: int (-1 none), prompt, result, won, detail}
var panel := {}
var menu_a := 0.0
var menu_rows: Array = []          # [[name, blurb], ...]
var menu_sel := 0
var settings_a := 0.0
var settings_sel := 0
var level := 0


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var serif := SystemFont.new()
	serif.font_names = PackedStringArray(["Yu Mincho", "Cambria", "Georgia", "Times New Roman"])
	font = serif
	wide = FontVariation.new()
	wide.base_font = serif
	wide.spacing_glyph = 5


func _draw() -> void:
	var s := size.y / 900.0
	if not panel.is_empty() and float(panel.get("a", 0.0)) > 0.01 and menu_a < 0.5 and settings_a < 0.5:
		_panel(s)
	if hint_a > 0.01:
		_hints(s)
	if menu_a > 0.01:
		_menu(s)
	if settings_a > 0.01:
		_settings(s)
	if title_a > 0.01:
		_title(s)
	if fade > 0.001:
		draw_rect(Rect2(Vector2.ZERO, size), Color(INK, clampf(fade, 0.0, 1.0)))


# ---------------------------------------------------------------- pieces

func _text(at: Vector2, text: String, px: float, color: Color, a := 1.0, f: Font = null, outline := true) -> float:
	var n := maxi(int(px), 8)
	var face := f if f != null else font
	if outline:
		draw_string_outline(face, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, n, maxi(3, n / 6), Color(INK, a * color.a * 0.9))
	draw_string(face, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, n, Color(color, a * color.a))
	return face.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, n).x


func _width(text: String, px: float, f: Font = null) -> float:
	return (f if f != null else font).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(int(px), 8)).x


func _centre(y: float, text: String, px: float, color: Color, a: float, f: Font = null) -> void:
	var w := _width(text, px, f)
	_text(Vector2((size.x - w) * 0.5, y), text, px, color, a, f)


## A dark plate with one gold rule down its left edge.
func _plate(r: Rect2, a: float, s: float) -> void:
	draw_rect(r, Color(INK, 0.80 * a))
	draw_rect(Rect2(r.position, Vector2(maxf(2.0, 2.5 * s), r.size.y)), Color(GOLD, 0.95 * a))
	draw_rect(Rect2(r.position + Vector2(0, r.size.y - 1.0), Vector2(r.size.x, 1.0)), Color(PAPER, 0.10 * a))


## A key, drawn as a small outlined cap. Returns its width.
func _key(at: Vector2, label: String, s: float, a: float) -> float:
	var px := 15.0 * s
	var w := maxf(26.0 * s, _width(label, px) + 16.0 * s)
	var r := Rect2(at + Vector2(0, -19.0 * s), Vector2(w, 26.0 * s))
	draw_rect(r, Color(PAPER, 0.10 * a))
	draw_rect(r, Color(PAPER, 0.75 * a), false, maxf(1.0, 1.2 * s))
	_text(at + Vector2((w - _width(label, px)) * 0.5, 0.0), label, px, PAPER, a, null, false)
	return w


## NOVICE  ADEPT  MASTER, the chosen one in gold with a mark under it. Returns the row's width.
func _levels(at: Vector2, s: float, a: float, px := 17.0) -> float:
	var x := at.x
	for i in HubSettings.LEVELS.size():
		var on := i == level
		var name: String = HubSettings.LEVELS[i]
		var w := _text(Vector2(x, at.y), name, px * s, GOLD if on else PAPER, a * (1.0 if on else 0.45), wide, false)
		if on:
			draw_rect(Rect2(Vector2(x, at.y + 6.0 * s), Vector2(w - 5.0 * s, maxf(1.5, 2.0 * s))), Color(GOLD, a))
		x += w + 20.0 * s
	return x - at.x


func _panel(s: float) -> void:
	var a: float = panel["a"]
	var has_level: bool = int(panel.get("level", -1)) >= 0
	var result: String = panel.get("result", "")
	var w := 384.0 * s
	var pad := 24.0 * s
	var blurb: String = panel.get("blurb", "")
	var blurb_px := maxi(int(17.0 * s), 8)
	var lines := font.get_multiline_string_size(blurb, HORIZONTAL_ALIGNMENT_LEFT, w - pad * 2.0, blurb_px).y
	var h := pad + 34.0 * s + lines + 18.0 * s + (58.0 * s if has_level else 0.0) + 40.0 * s + (44.0 * s if result != "" else 0.0)
	var anchor: Vector2 = panel["at"]
	var at := anchor + Vector2(0.0, -h * 0.5)
	at.x = clampf(at.x, 24.0 * s, size.x - w - 24.0 * s)
	at.y = clampf(at.y, 24.0 * s, size.y - h - 24.0 * s)
	at += Vector2((1.0 - a) * 14.0 * s, 0.0)
	_plate(Rect2(at, Vector2(w, h)), a, s)
	var x := at.x + pad
	var y := at.y + pad + 20.0 * s
	if result != "":
		_text(Vector2(x, y - 4.0 * s), result, 15.0 * s, GOLD if panel.get("won", false) else PAPER, a, wide, false)
		var detail: String = panel.get("detail", "")
		if detail != "":
			_text(Vector2(x, y + 15.0 * s), detail, 13.0 * s, PAPER, a * 0.6, null, false)
		y += 44.0 * s
	_text(Vector2(x, y), panel.get("name", ""), 27.0 * s, PAPER, a, wide, false)
	y += 14.0 * s
	draw_rect(Rect2(Vector2(x, y), Vector2(w - pad * 2.0, 1.0)), Color(PAPER, 0.22 * a))
	y += 26.0 * s
	draw_multiline_string(font, Vector2(x, y), blurb, HORIZONTAL_ALIGNMENT_LEFT, w - pad * 2.0, blurb_px, -1, Color(PAPER, 0.86 * a))
	y += lines + 18.0 * s
	if has_level:
		_text(Vector2(x, y), "RIVAL", 12.0 * s, GOLD, a * 0.85, wide, false)
		var kx := x + w - pad * 2.0
		for label: String in ["3", "2", "1"]:
			kx -= 26.0 * s
			_text(Vector2(kx + 8.0 * s, y), label, 12.0 * s, PAPER, a * 0.5, null, false)
		y += 26.0 * s
		_levels(Vector2(x, y), s, a)
		y += 32.0 * s
	y += 8.0 * s
	var kw := _key(Vector2(x, y), "E", s, a)
	_text(Vector2(x + kw + 10.0 * s, y), panel.get("prompt", "enter"), 17.0 * s, PAPER, a, null, false)


func _hints(s: float) -> void:
	var x := 36.0 * s
	var y := size.y - 34.0 * s
	for h: Array in HINTS:
		x += _text(Vector2(x, y), h[0], 14.0 * s, GOLD, hint_a * 0.95, wide) + 8.0 * s
		x += _text(Vector2(x, y), h[1], 15.0 * s, PAPER, hint_a * 0.9) + 26.0 * s


func _title(s: float) -> void:
	var a := title_a
	# a soft dark band so the letters hold against the sky
	var top := size.y * 0.10
	var mid := size.y * 0.28
	var bottom := size.y * 0.46
	var clear := Color(INK, 0.0)
	var dark := Color(INK, 0.36 * a)
	draw_polygon(PackedVector2Array([Vector2(0, top), Vector2(size.x, top), Vector2(size.x, mid), Vector2(0, mid)]), PackedColorArray([clear, clear, dark, dark]))
	draw_polygon(PackedVector2Array([Vector2(0, mid), Vector2(size.x, mid), Vector2(size.x, bottom), Vector2(0, bottom)]), PackedColorArray([dark, dark, clear, clear]))
	var big := FontVariation.new()
	big.base_font = font
	big.spacing_glyph = int(20.0 * s)
	var px := 92.0 * s
	var w := _width(title, px, big) - 20.0 * s
	var y := size.y * 0.30
	_text(Vector2((size.x - w) * 0.5, y), title, px, PAPER, a, big)
	var rule := 150.0 * s
	draw_rect(Rect2((size.x - rule) * 0.5, y + 30.0 * s, rule, maxf(1.5, 2.0 * s)), Color(GOLD, a))
	_centre(y + 66.0 * s, "a duel at sundown", 19.0 * s, PAPER, a * 0.85, wide)
	var pulse := 0.72 + 0.28 * sin(clock * 2.4)
	_centre(size.y * 0.915, "press any key", 21.0 * s, PAPER, a * pulse, wide)


func _menu(s: float) -> void:
	var a := menu_a
	draw_rect(Rect2(Vector2.ZERO, size), Color(INK, 0.38 * a))
	var w := 430.0 * s
	var row := 50.0 * s
	var h := 96.0 * s + row * menu_rows.size() + 150.0 * s
	var at := Vector2(110.0 * s - (1.0 - a) * 18.0 * s, (size.y - h) * 0.5)
	_plate(Rect2(at, Vector2(w, h)), a, s)
	var x := at.x + 38.0 * s
	var y := at.y + 56.0 * s
	_text(Vector2(x, y), title, 22.0 * s, GOLD, a, wide, false)
	y += 18.0 * s
	draw_rect(Rect2(Vector2(x, y), Vector2(w - 76.0 * s, 1.0)), Color(PAPER, 0.22 * a))
	y += 44.0 * s
	for i in menu_rows.size():
		var on := i == menu_sel
		if on:
			draw_rect(Rect2(Vector2(at.x + 2.5 * s, y - 31.0 * s), Vector2(w - 2.5 * s, row - 6.0 * s)), Color(PAPER, 0.07 * a))
			var c := Vector2(x - 16.0 * s, y - 9.0 * s)
			var d := 5.0 * s
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -d), c + Vector2(d, 0), c + Vector2(0, d), c + Vector2(-d, 0)]), Color(GOLD, a))
		_text(Vector2(x, y), menu_rows[i][0], 25.0 * s, GOLD if on else PAPER, a * (1.0 if on else 0.72), wide, false)
		y += row
	y += 4.0 * s
	draw_rect(Rect2(Vector2(x, y - 26.0 * s), Vector2(w - 76.0 * s, 1.0)), Color(PAPER, 0.22 * a))
	_text(Vector2(x, y), "RIVAL", 12.0 * s, GOLD, a * 0.85, wide, false)
	y += 28.0 * s
	_levels(Vector2(x, y), s, a)
	y += 46.0 * s
	var kx := x
	for hint: Array in [["W S", "choose"], ["A D", "rival"], ["E", "go"], ["ESC", "back"]]:
		kx += _key(Vector2(kx, y), hint[0], s, a * 0.8) + 7.0 * s
		kx += _text(Vector2(kx, y), hint[1], 14.0 * s, PAPER, a * 0.7, null, false) + 16.0 * s
	# what the chosen entry is, beside the list
	if menu_sel < menu_rows.size() and String(menu_rows[menu_sel][1]) != "":
		var bx := at.x + w + 34.0 * s
		var by := at.y + 118.0 * s + row * menu_sel
		draw_multiline_string_outline(font, Vector2(bx, by), menu_rows[menu_sel][1], HORIZONTAL_ALIGNMENT_LEFT, 380.0 * s, maxi(int(19.0 * s), 8), -1, maxi(3, int(4.0 * s)), Color(INK, a * 0.9))
		draw_multiline_string(font, Vector2(bx, by), menu_rows[menu_sel][1], HORIZONTAL_ALIGNMENT_LEFT, 380.0 * s, maxi(int(19.0 * s), 8), -1, Color(PAPER, a))


func _bar(at: Vector2, value: float, s: float, a: float) -> void:
	var n := 10
	var on := roundi(value * n)
	for i in n:
		var r := Rect2(at + Vector2(i * 15.0 * s, -13.0 * s), Vector2(10.0 * s, 14.0 * s))
		if i < on:
			draw_rect(r, Color(GOLD, a))
		else:
			draw_rect(r, Color(PAPER, 0.28 * a), false, 1.0)


func _settings(s: float) -> void:
	var a := settings_a
	draw_rect(Rect2(Vector2.ZERO, size), Color(INK, 0.38 * a))
	var w := 620.0 * s
	var row := 54.0 * s
	var h := 104.0 * s + row * SETTING_ROWS.size() + 70.0 * s
	var at := Vector2((size.x - w) * 0.5, (size.y - h) * 0.5 + (1.0 - a) * 14.0 * s)
	_plate(Rect2(at, Vector2(w, h)), a, s)
	var x := at.x + 44.0 * s
	var y := at.y + 58.0 * s
	_text(Vector2(x, y), "SETTINGS", 24.0 * s, GOLD, a, wide, false)
	y += 18.0 * s
	draw_rect(Rect2(Vector2(x, y), Vector2(w - 88.0 * s, 1.0)), Color(PAPER, 0.22 * a))
	y += 48.0 * s
	var vx := at.x + w * 0.56
	for i in SETTING_ROWS.size():
		var on := i == settings_sel
		if on:
			draw_rect(Rect2(Vector2(at.x + 2.5 * s, y - 33.0 * s), Vector2(w - 2.5 * s, row - 6.0 * s)), Color(PAPER, 0.07 * a))
		var tone := GOLD if on else PAPER
		var ta := a * (1.0 if on else 0.72)
		_text(Vector2(x, y), SETTING_ROWS[i], 19.0 * s, tone, ta, wide, false)
		match i:
			0:
				_bar(Vector2(vx, y), HubSettings.volume, s, ta)
				_text(Vector2(vx + 164.0 * s, y), "%d %%" % roundi(HubSettings.volume * 100.0), 17.0 * s, PAPER, ta, null, false)
			1:
				_switch(Vector2(vx, y), HubSettings.music, s, ta)
			2:
				_bar(Vector2(vx, y), (HubSettings.sensitivity - 0.2) / 2.3, s, ta)
				_text(Vector2(vx + 164.0 * s, y), "%.1f" % HubSettings.sensitivity, 17.0 * s, PAPER, ta, null, false)
			3:
				_switch(Vector2(vx, y), HubSettings.fullscreen, s, ta)
		y += row
	y += 6.0 * s
	var kx := x
	for hint: Array in [["W S", "choose"], ["A D", "change"], ["ESC", "back"]]:
		kx += _key(Vector2(kx, y), hint[0], s, a * 0.8) + 7.0 * s
		kx += _text(Vector2(kx, y), hint[1], 14.0 * s, PAPER, a * 0.7, null, false) + 16.0 * s


func _switch(at: Vector2, on: bool, s: float, a: float) -> void:
	var w := _text(at, "ON", 17.0 * s, GOLD if on else PAPER, a * (1.0 if on else 0.4), wide, false)
	_text(at + Vector2(w + 18.0 * s, 0), "OFF", 17.0 * s, PAPER if on else GOLD, a * (0.4 if on else 1.0), wide, false)
