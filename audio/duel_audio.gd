class_name DuelAudio
extends Node
## The duel's sound. One node, made by DuelFx (it is a child of it), fed by the effect calls that
## already exist: nothing in grid/ knows about it, and it changes nothing in the fight (own RNG, no
## fight state written). Every file is synthesised by tools/audio/synth.py (see docs/audio_plan.md).
##
##   steel      DuelFx.sparks()          clash / parry ring / ward break / scrape (by the spark count)
##   wounds     DuelFx.flare(kind 2), slash(), shatter()     touch / cut / heavy cut + the glass
##   swings     DuelFx._trail()          the point's speed crossing SWING_ON: one whoosh per swing
##   feet       DuelFx.dust() and DuelSkin.stepped           steps on the stone
##   fire       (unused since effects revision 2: the hems shed petals, nothing burns; `fire()` is kept for HemFire)
##   the bout   polled from the match node's `_bout` (phase, last_round, winner, clock): the call to
##              the round, the drum at "begin", round and match stingers, the last five seconds
##   screens    polled `_title`, `_paused`: UI ticks
##   always     ambience loop (wind, town, insects), the far bell and knocks on a timer, the music bed
##
## Flags: --mute   --volume=0..1 (master)   --music=0..1 (the bed; 0 = none)
## Keys:  M mute   - and = master volume down / up
## Env:   AUDIO_LOG=1 prints one line per sound played ("audio t=... name ..."), and a count per
##        sound at exit; AUDIO_LOG=2 also prints each swing's peak point speed. Headless without
##        AUDIO_LOG the node does nothing at all (tests run exactly as before); headless with it,
##        every decision is made and printed but nothing is started (a dry run).
## Buses (made here if missing): Master (hard limiter) <- Music, SFX, Ambience.

const DIR := "res://assets/audio/"
## name: [variants, volume dB, pitch jitter (+/-), least seconds between two of them]
const SOUNDS := {
	"whoosh_light": [5, -7.0, 0.07, 0.12],
	"whoosh_medium": [5, -5.0, 0.06, 0.12],
	"whoosh_heavy": [4, -3.0, 0.05, 0.12],
	"clash": [7, -2.0, 0.06, 0.05],
	"clash_parry": [4, -1.0, 0.04, 0.05],
	"clash_heavy": [3, 0.0, 0.04, 0.05],
	"scrape": [4, -4.0, 0.06, 0.08],
	"hit_touch": [4, -4.0, 0.06, 0.05],
	"hit_cut": [5, -1.0, 0.05, 0.05],
	"hit_heavy": [3, 0.0, 0.03, 0.10],
	"glass": [3, -3.0, 0.04, 0.10],
	"step": [7, -8.0, 0.08, 0.04],
	"cloth": [5, -10.0, 0.10, 0.25],
	"ui_tick": [1, -8.0, 0.0, 0.05],
	"ui_confirm": [1, -8.0, 0.0, 0.1],
	"ui_pause": [1, -8.0, 0.0, 0.1],
	"round_intro": [1, -5.0, 0.0, 0.5],
	"round_start": [1, -2.0, 0.0, 0.5],
	"round_resume": [1, -8.0, 0.0, 0.3],
	"sting_round_won": [1, -4.0, 0.0, 1.0],
	"sting_round_lost": [1, -4.0, 0.0, 1.0],
	"sting_victory": [1, -3.0, 0.0, 1.0],
	"sting_defeat": [1, -3.0, 0.0, 1.0],
	"far_bell": [2, -6.0, 0.0, 10.0],
	"far_knock": [3, -6.0, 0.05, 2.0],
}
const LOOPS := ["loop_ambience", "loop_music", "loop_fire"]
const MUSIC_DB := -12.0
const SFX_DB := -2.0
const AMBIENCE_DB := -8.0
const FIRE_DB := -13.0
const SWING_ON := 12.0         # m/s at the blade's point: above this it is a swing
const SWING_OFF := 5.0         # below this (for REARM seconds) the next swing may sound
const REARM := 0.08
const SWING_MEDIUM := 20.0     # peak point speed: light below, medium from here
const SWING_HEAVY := 30.0
const RUSTLE_ON := 4.5         # a slower move of the sword: cloth only
const POOL_3D := 16
const POOL_FLAT := 6
const STEP_GAP := 0.16         # one fighter's feet: no faster than this

var muted := false
var volume := 1.0
var music_level := 1.0

var _off := false
var _dry := false               # headless trace: decide and print, start nothing (see _ready)
var _log := 0
var _clock := 0.0
var _rng := RandomNumberGenerator.new()
var _streams := {}             # name -> Array[AudioStream]
var _last_pick := {}           # name -> index
var _last_time := {}           # name -> clock
var _counts := {}              # name -> times played
var _p3d: Array[AudioStreamPlayer3D] = []
var _p3d_base := PackedFloat32Array()      # the pitch each was started at (slow motion scales it)
var _p3d_at := PackedFloat32Array()
var _flat: Array[AudioStreamPlayer] = []
var _flat_at := PackedFloat32Array()
var _music: AudioStreamPlayer
var _ambience: AudioStreamPlayer
var _fires: Array = []         # [HemFire, AudioStreamPlayer3D]
var _skins: Array = []         # DuelSkin
var _step_at := {}             # skin id -> clock of its last footstep
var _blades := {}              # skin id -> {armed, rising, peak, wait, quiet, cloth}
var _host: Node                # the match (grid_duel.gd), read only
var _fade := 0.0               # loops fade in over the first seconds
var _music_in := 3.5
var _duck := 0.0               # dB the music is held down by, now
var _duck_goal := 0.0
var _duck_hold := 0.0
var _slow := 1.0               # the fight's time scale, smoothed: sounds pitch down with it
var _slow_grade := 0.0
var _bell_in := 0.0
var _knock_in := 0.0
# what the effect calls of this tick said; settled once, in update()
var _body_next := false        # a wound flare was just drawn: the next sparks belong to it
var _q_power := -1.0
var _q_hit_at := Vector3.ZERO
var _q_cut := false
var _q_heavy := false
var _q_glass := false
var _q_loud := -1.0
var _q_clash_at := Vector3.ZERO
var _q_parry := false
var _q_dust: Array[Vector3] = []
# the bout as last seen
var _bout_id := 0
var _phase := -1
var _sudden := false
var _clock_s := 99
var _title := false
var _paused := false


func _ready() -> void:
	var env := OS.get_environment("AUDIO_LOG")
	_log = int(env) if env.is_valid_int() else (1 if env != "" else 0)
	if DisplayServer.get_name() == "headless":
		if _log == 0:
			_off = true
			return
		# A headless scripted fight runs thousands of ticks inside one frame: started for real, every
		# sound would still be queued in the audio server at exit and be reported as leaked.
		_dry = true
	for arg in OS.get_cmdline_user_args():
		if arg == "--mute":
			muted = true
		if arg.begins_with("--volume="):
			volume = clampf(float(arg.trim_prefix("--volume=")), 0.0, 1.0)
		if arg.begins_with("--music="):
			music_level = clampf(float(arg.trim_prefix("--music=")), 0.0, 1.0)
	if _log > 0:
		_rng.seed = 5              # a traced run repeats
	else:
		_rng.randomize()
	_buses()
	_apply_master()
	for sound: String in SOUNDS:
		var count: int = SOUNDS[sound][0]
		var list: Array[AudioStream] = []
		for i in count:
			var path := DIR + (sound + ".wav" if count == 1 else "%s_%02d.wav" % [sound, i + 1])
			var s := load(path) as AudioStream
			if s == null:
				push_warning("DuelAudio: missing " + path + " (run tools/audio/synth.py, then --headless --import)")
			else:
				list.append(s)
		_streams[sound] = list
	for sound: String in LOOPS:
		var s := load(DIR + sound + ".wav") as AudioStreamWAV
		if s == null:
			push_warning("DuelAudio: missing loop " + sound)
			continue
		# the files carry loop points; set them here too, so a re-import with other settings cannot break the loop
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(round(s.get_length() * s.mix_rate))
		_streams[sound] = [s]
	for i in POOL_3D:
		var p := AudioStreamPlayer3D.new()
		p.bus = &"SFX"
		p.unit_size = 5.0                  # full level within about 5 m: the camera is 3 to 6 m from the blades
		p.max_db = 0.0
		p.max_distance = 60.0
		p.panning_strength = 0.6           # the fighters stand left and right of a close camera: no hard pans
		p.attenuation_filter_cutoff_hz = 20500.0
		add_child(p)
		_p3d.append(p)
	_p3d_base.resize(POOL_3D)
	_p3d_base.fill(1.0)
	_p3d_at.resize(POOL_3D)
	for i in POOL_FLAT:
		var p := AudioStreamPlayer.new()
		p.bus = &"SFX"
		add_child(p)
		_flat.append(p)
	_flat_at.resize(POOL_FLAT)
	_ambience = _loop_player("loop_ambience", &"Ambience")
	_music = _loop_player("loop_music", &"Music")
	_bell_in = _rng.randf_range(20.0, 45.0)
	_knock_in = _rng.randf_range(8.0, 20.0)
	_host = get_parent().get_parent() if get_parent() != null else null
	if _host != null:
		_title = _host.get("_title") == true      # no tick for a title that was already up
	if _log > 0:
		print("audio ready: %d sounds, buses %s, muted=%s volume=%.2f" % [_streams.size(), _bus_names(), muted, volume])


func _loop_player(sound: String, bus: StringName) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	p.volume_db = -60.0
	if _streams.has(sound):
		p.stream = _streams[sound][0]
	add_child(p)
	return p


## Master <- Music, SFX, Ambience, a limiter on the master. Does nothing if the layout already has them.
func _buses() -> void:
	for spec: Array in [["Music", MUSIC_DB], ["SFX", SFX_DB], ["Ambience", AMBIENCE_DB]]:
		if AudioServer.get_bus_index(spec[0]) >= 0:
			continue
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, spec[0])
		AudioServer.set_bus_send(i, &"Master")
		AudioServer.set_bus_volume_db(i, spec[1])
	var has_limiter := false
	for e in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, e) is AudioEffectHardLimiter:
			has_limiter = true
	if not has_limiter:
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -1.0
		lim.pre_gain_db = 0.0
		lim.release = 0.15
		AudioServer.add_bus_effect(0, lim)


func _bus_names() -> String:
	var names := PackedStringArray()
	for i in AudioServer.bus_count:
		names.append("%s(%.0f dB)" % [AudioServer.get_bus_name(i), AudioServer.get_bus_volume_db(i)])
	return ", ".join(names)


func _apply_master() -> void:
	AudioServer.set_bus_mute(0, muted or volume <= 0.0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))


func _input(event: InputEvent) -> void:
	if _off or not (event is InputEventKey) or not (event as InputEventKey).pressed or (event as InputEventKey).echo:
		return
	match (event as InputEventKey).keycode:
		KEY_M:
			muted = not muted
		KEY_MINUS:
			volume = clampf(volume - 0.1, 0.0, 1.0)
		KEY_EQUAL:
			volume = clampf(volume + 0.1, 0.0, 1.0)
		_:
			return
	_apply_master()
	print("audio: %s, volume %d %%" % ["muted" if muted else "on", int(round(volume * 100.0))])


# ---------------------------------------------------------------- playing

## Plays one variant of `sound`: at a place (Vector3) or flat (null). Returns false if it was held
## back (too soon after the last one of its kind) or the files are missing.
func play(sound: String, at: Variant = null, db := 0.0, pitch := 1.0, bus: StringName = &"SFX") -> bool:
	if _off or not _streams.has(sound):
		return false
	var list: Array = _streams[sound]
	if list.is_empty():
		return false
	var spec: Array = SOUNDS[sound]
	if _last_time.has(sound) and _clock - float(_last_time[sound]) < float(spec[3]):
		return false
	_last_time[sound] = _clock
	# never the same variant twice running
	var pick := _rng.randi() % list.size()
	if list.size() > 1 and pick == int(_last_pick.get(sound, -1)):
		pick = (pick + 1 + _rng.randi() % (list.size() - 1)) % list.size()
	_last_pick[sound] = pick
	var jitter: float = spec[2]
	var base := pitch * (1.0 + _rng.randf_range(-jitter, jitter))
	var level := float(spec[1]) + db
	if at is Vector3:
		var k := _free_3d()
		var p := _p3d[k]
		p.stream = list[pick]
		p.global_position = at
		p.volume_db = level
		p.pitch_scale = maxf(base * _slow, 0.05)
		p.bus = bus
		if not _dry:
			p.play()
		_p3d_base[k] = base
		_p3d_at[k] = _clock
	else:
		var k := _free_flat()
		var p := _flat[k]
		p.stream = list[pick]
		p.volume_db = level
		p.pitch_scale = maxf(base, 0.05)
		p.bus = bus
		if not _dry:
			p.play()
		_flat_at[k] = _clock
	_counts[sound] = int(_counts.get(sound, 0)) + 1
	if _log > 0:
		var where := ("(%.1f, %.1f, %.1f)" % [at.x, at.y, at.z]) if at is Vector3 else "flat"
		print("audio t=%.2f %s v=%d db=%.1f pitch=%.2f bus=%s at=%s" % [_clock, sound, pick + 1, level, base * (_slow if at is Vector3 else 1.0), bus, where])
	return true


func _free_3d() -> int:
	var oldest := 0
	for i in _p3d.size():
		if not _p3d[i].playing:
			return i
		if _p3d_at[i] < _p3d_at[oldest]:
			oldest = i
	return oldest


func _free_flat() -> int:
	var oldest := 0
	for i in _flat.size():
		if not _flat[i].playing:
			return i
		if _flat_at[i] < _flat_at[oldest]:
			oldest = i
	return oldest


## Holds the music (and, half as much, the ambience) down by `db` for `hold` seconds, then lets it back up.
func duck(db: float, hold: float) -> void:
	_duck_goal = minf(db, 0.0) if _duck_hold <= 0.0 else minf(db, _duck_goal)
	_duck_hold = maxf(_duck_hold, hold)


# ---------------------------------------------------------------- what DuelFx tells us

## A flare was drawn. Kind 1 is the parry ring, kind 2 the streak of a cut reaching a body; its size
## carries the cut's power (size = 0.7 + power * 0.7 in the match code).
func flare(at: Vector3, kind: int, size: float) -> void:
	if _off:
		return
	if kind == 1:
		_q_parry = true
	elif kind == 2:
		_q_power = maxf(_q_power, (size - 0.7) / 0.7)
		_q_hit_at = at
		_body_next = true


## Sparks: steel on steel, unless they are the ones thrown by the wound just drawn.
## `amount` is 10 + loud * 16 in the match code (loud 0.5 a soft block .. 1.3 a broken ward).
func sparks(at: Vector3, amount: int) -> void:
	if _off:
		return
	if _body_next:
		_body_next = false
		return
	_q_loud = maxf(_q_loud, (float(amount) - 10.0) / 16.0)
	_q_clash_at = at


## The brush slash: a wounding cut.
func slash(at: Vector3) -> void:
	if _off:
		return
	_q_cut = true
	if _q_power < 0.0:
		_q_hit_at = at


## The picture breaks: the heavy cut.
func shatter() -> void:
	if _off:
		return
	_q_heavy = true
	_q_glass = true


## Dust was kicked up: a hard footfall there.
func dust(at: Vector3) -> void:
	if _off:
		return
	_q_dust.append(at)


## Borrowed time (DuelFx.grade): 0 none .. 1 full slow motion.
func slow_motion(amount: float) -> void:
	_slow_grade = clampf(amount, 0.0, 1.0)


## A fighter whose feet (`stepped`) we listen to.
func watch(skin: Node) -> void:
	if _off or skin == null:
		return
	_skins.append(skin)


## A burning hem: one crackle loop that follows it.
func fire(hem: Node) -> void:
	if _off or hem == null or not _streams.has("loop_fire"):
		return
	for f: Array in _fires:
		if f[0] == hem:
			return
	var p := AudioStreamPlayer3D.new()
	p.stream = _streams["loop_fire"][0]
	p.bus = &"SFX"
	p.unit_size = 2.5
	p.max_db = 0.0
	p.max_distance = 30.0
	p.panning_strength = 0.6
	p.volume_db = FIRE_DB
	add_child(p)
	if not _dry:
		p.play(_rng.randf() * 5.0)      # two hems must not crackle in step
	_fires.append([hem, p])
	if _log > 0:
		print("audio t=%.2f loop_fire start (hem %d)" % [_clock, _fires.size()])


## The point of a blade, each fight tick: one whoosh when its speed crosses SWING_ON, sized by the
## fastest it gets in the next few hundredths; no other until it has come to rest again.
func blade(skin: Node, tip: Vector3, speed: float, dt: float) -> void:
	if _off:
		return
	var key := skin.get_instance_id()
	if not _blades.has(key):
		_blades[key] = {"armed": true, "rising": false, "peak": 0.0, "wait": 0.0, "quiet": 0.0, "cloth": 0.0}
	var st: Dictionary = _blades[key]
	st["cloth"] = maxf(float(st["cloth"]) - dt, 0.0)
	if bool(st["rising"]):
		st["peak"] = maxf(float(st["peak"]), speed)
		st["wait"] = float(st["wait"]) - dt
		if float(st["wait"]) <= 0.0 or speed < float(st["peak"]) * 0.85:
			st["rising"] = false
			var peak: float = st["peak"]
			var sound := "whoosh_light" if peak < SWING_MEDIUM else ("whoosh_medium" if peak < SWING_HEAVY else "whoosh_heavy")
			if _log > 1:
				print("audio t=%.2f swing peak=%.1f m/s" % [_clock, peak])
			play(sound, tip, clampf((peak - SWING_ON) * 0.25, 0.0, 3.0) - 1.5, clampf(0.92 + peak * 0.006, 0.9, 1.12))
	elif bool(st["armed"]) and speed > SWING_ON:
		st["armed"] = false
		st["rising"] = true
		st["peak"] = speed
		st["wait"] = 0.035
		st["quiet"] = 0.0
	elif not bool(st["armed"]):
		if speed < SWING_OFF:
			st["quiet"] = float(st["quiet"]) + dt
			if float(st["quiet"]) > REARM:
				st["armed"] = true
		else:
			st["quiet"] = 0.0
	elif speed > RUSTLE_ON and float(st["cloth"]) <= 0.0:
		# the sword carried to another stance: sleeves, no whoosh
		st["cloth"] = 0.6
		play("cloth", tip + Vector3(0, -0.3, 0), clampf((speed - RUSTLE_ON) * 0.8, 0.0, 3.0))


# ---------------------------------------------------------------- each frame

## `dt` is real time, `fight_dt` the fight's own (zero in hit-stop). Called by DuelFx.update().
func update(dt: float, fight_dt: float) -> void:
	if _off:
		return
	_clock += dt
	_settle_hits()
	if fight_dt > 0.0:
		_steps()
	_q_dust.clear()
	_bout()
	_loops(dt)
	# slow motion: when the fight's clock runs slower than the real one, everything in the fight sounds lower
	var target := 1.0
	if fight_dt > 0.0 and dt > 0.0:
		target = clampf(fight_dt / dt, 0.3, 1.0)
	elif fight_dt <= 0.0:
		target = _slow                   # hit-stop: hold, a freeze of a tenth of a second is not slow motion
	target = minf(target, lerpf(1.0, 0.6, _slow_grade))
	var slow := move_toward(_slow, target, dt * 4.0)
	if not is_equal_approx(slow, _slow):
		_slow = slow
		for i in _p3d.size():
			if _p3d[i].playing:
				_p3d[i].pitch_scale = maxf(_p3d_base[i] * _slow, 0.05)
		_music.pitch_scale = lerpf(1.0, _slow, 0.5)
		for f: Array in _fires:
			(f[1] as AudioStreamPlayer3D).pitch_scale = _slow


func _settle_hits() -> void:
	if _q_loud >= 0.0:
		var loud := _q_loud
		if _q_parry:
			play("clash_parry", _q_clash_at)
			duck(-5.0, 0.35)
		elif loud >= 1.25:
			play("clash_heavy", _q_clash_at)          # the ward breaks
			duck(-7.0, 0.5)
		elif loud < 0.61:
			play("scrape", _q_clash_at, 0.0, 1.0)      # turned or beaten aside: steel slides on steel
		else:
			play("clash", _q_clash_at, lerpf(-5.0, 0.0, clampf((loud - 0.6) / 0.6, 0.0, 1.0)), lerpf(1.06, 0.97, clampf((loud - 0.6) / 0.6, 0.0, 1.0)))
			duck(-4.0, 0.25)
	if _q_heavy or _q_power >= 1.15:
		play("hit_heavy", _q_hit_at)
		if _q_glass:
			play("glass", null)
		duck(-14.0, 0.9)
	elif _q_cut or _q_power >= 0.6:
		play("hit_cut", _q_hit_at)
		duck(-8.0, 0.5)
	elif _q_power >= 0.0:
		play("hit_touch", _q_hit_at, clampf(_q_power * 6.0 - 2.0, -3.0, 2.0))
	_q_loud = -1.0
	_q_parry = false
	_q_power = -1.0
	_q_cut = false
	_q_heavy = false
	_q_glass = false
	_body_next = false


## Every foot that came down this tick; the ones that raised dust (a fast step, a landing) are louder and lower.
func _steps() -> void:
	var used := 0
	for skin: Node in _skins:
		if not is_instance_valid(skin):
			continue
		for at: Vector3 in skin.get("stepped"):
			var hard := false
			for d in _q_dust:
				if d.distance_to(at) < 0.15:
					hard = true
			if hard:
				used += 1
			var id := skin.get_instance_id()
			if _clock - float(_step_at.get(id, -1.0)) < STEP_GAP:
				continue
			_step_at[id] = _clock
			play("step", at, 4.0 if hard else -3.0, 0.92 if hard else 1.0)
	if used == 0 and not _q_dust.is_empty():
		play("step", _q_dust[0], 4.0, 0.9)        # dust with no foot under it (an effect demo)


## The bout, read from the match node: nothing is written, and a practice fight has none.
func _bout() -> void:
	if _host == null:
		return
	var title: bool = _host.get("_title") == true
	var paused: bool = _host.get("_paused") == true
	if title != _title:
		_title = title
		if not title:
			play("ui_confirm")
	if paused != _paused:
		_paused = paused
		play("ui_pause", null, 0.0, 1.0 if paused else 1.12)
	var b: Variant = _host.get("_bout")
	if b == null or not (b is Object):
		_phase = -1
		_bout_id = 0
		return
	var phase: int = b.phase
	var id: int = (b as Object).get_instance_id()
	if id != _bout_id:
		_bout_id = id
		_phase = -1
		_sudden = false
	if phase != _phase:
		var was := _phase
		_phase = phase
		match phase:
			Bout.INTRO:
				play("round_intro")
				_sudden = false
			Bout.FIGHT:
				if was == Bout.BREAK:
					play("round_resume")
				else:
					play("round_start")
					duck(-6.0, 0.8)
			Bout.ROUND_END:
				var w: int = b.last_round
				if _decided(b):
					pass        # the round that decides the match is left to the match stinger
				elif w == 0:
					play("sting_round_won")
					duck(-10.0, 2.0)
				elif w == 1:
					play("sting_round_lost")
					duck(-10.0, 2.2)
				else:
					play("round_resume", null, 2.0, 0.8)
			Bout.MATCH_END:
				play("sting_victory" if int(b.winner) == 0 else "sting_defeat")
				duck(-18.0, 5.5)
	var sudden: bool = b.sudden
	if sudden and not _sudden:
		play("round_start", null, -4.0, 1.15)       # last cut: the drum again, tighter
	_sudden = sudden
	# the last five seconds of the round
	var s := int(ceil(float(b.clock)))
	if phase == Bout.FIGHT and not sudden and s != _clock_s and s <= 5 and s >= 1:
		play("ui_tick", null, 2.0, 1.0)
	_clock_s = s


func _decided(b: Variant) -> bool:
	var w: int = b.last_round
	return w >= 0 and int(b.rounds[w]) >= Bout.ROUNDS_TO_WIN


func _loops(dt: float) -> void:
	# the place fades in; the music waits a few seconds, then comes in under it
	if _fade < 1.0:
		_fade = minf(1.0, _fade + dt / 2.5)
	if _dry:
		pass
	elif _ambience.stream != null and not _ambience.playing:
		_ambience.play(_rng.randf() * 40.0)
		if _log > 0:
			print("audio t=%.2f loop_ambience start" % _clock)
	_ambience.volume_db = linear_to_db(maxf(_fade * _fade, 0.001))
	if _music_in > 0.0:
		_music_in -= dt
	elif _music.stream != null and not _music.playing and music_level > 0.0 and not _dry:
		_music.play()
		_music.volume_db = -40.0
		if _log > 0:
			print("audio t=%.2f loop_music start" % _clock)
	if _music.playing:
		_music.volume_db = move_toward(_music.volume_db, linear_to_db(maxf(music_level, 0.001)), dt * 12.0)
	# ducking: down fast, held, back up slowly
	if _duck_hold > 0.0:
		_duck_hold -= dt
		_duck = move_toward(_duck, _duck_goal, dt * 150.0)
	else:
		_duck_goal = 0.0
		_duck = move_toward(_duck, 0.0, dt * 9.0)
	var mi := AudioServer.get_bus_index(&"Music")
	var ai := AudioServer.get_bus_index(&"Ambience")
	if mi >= 0:
		AudioServer.set_bus_volume_db(mi, MUSIC_DB + _duck)
	if ai >= 0:
		AudioServer.set_bus_volume_db(ai, AMBIENCE_DB + _duck * 0.4)
	# far singles: the temple bell now and then, something wooden knocked down in the town
	_bell_in -= dt
	if _bell_in <= 0.0:
		_bell_in = _rng.randf_range(45.0, 90.0)
		play("far_bell", null, _rng.randf_range(-3.0, 0.0), 1.0, &"Ambience")
	_knock_in -= dt
	if _knock_in <= 0.0:
		_knock_in = _rng.randf_range(14.0, 40.0)
		play("far_knock", null, _rng.randf_range(-4.0, 0.0), 1.0, &"Ambience")
	for f: Array in _fires:
		var hem: Node = f[0]
		if not is_instance_valid(hem):
			continue
		var p: AudioStreamPlayer3D = f[1]
		p.global_position = hem.get("sound_at")
		p.volume_db = FIRE_DB + linear_to_db(clampf(float(hem.get("intensity")), 0.001, 1.5))


func _exit_tree() -> void:
	if _off:
		return
	# let go of every playback before the engine shuts down, or it reports them as leaked
	for node in get_children():
		if node is AudioStreamPlayer or node is AudioStreamPlayer3D:
			node.call("stop")
			node.set("stream", null)
	if _log == 0:
		return
	var names := _counts.keys()
	names.sort()
	var parts := PackedStringArray()
	for sound: String in names:
		parts.append("%s=%d" % [sound, _counts[sound]])
	print("audio summary t=%.1f: %s" % [_clock, " ".join(parts)])
