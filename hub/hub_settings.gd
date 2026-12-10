class_name HubSettings
extends RefCounted
## What the player set at the lantern, kept in user://hub_settings.cfg and applied on launch. Static: it also
## remembers, for as long as the game runs, that the title card was shown and which station was last used.
##
## Sound goes through AudioServer only (audio/duel_audio.gd is not touched and keeps its own --volume / M key):
##   master volume   an AudioEffectAmplify on the Master bus, ahead of the limiter. DuelAudio resets the bus's own
##                   volume when a fight starts, so the saved level lives in the effect and carries into the fight.
##   music on / off  the Music bus's mute (DuelAudio only ever sets that bus's volume)
## The buses (Music, SFX, Ambience) are made here the way DuelAudio makes them if the hub runs first.

const BUSES := [["Music", -12.0], ["SFX", -2.0], ["Ambience", -8.0]]
const LEVELS: Array[String] = ["NOVICE", "ADEPT", "MASTER"]

static var path := "user://hub_settings.cfg"
static var volume := 1.0            # 0..1
static var music := true
static var sensitivity := 1.0       # 0.2..2.5, scales the hub camera's mouse look
static var fullscreen := false
static var level := 0               # the rival last chosen

static var title_seen := false      # not saved: once per launch
static var last_station := ""       # not saved
static var visits := 0              # how many times the hub has been entered in this run
static var window_changes := true   # tests turn this off: never resize the window from a test


static func defaults() -> void:
	volume = 1.0
	music = true
	sensitivity = 1.0
	fullscreen = false
	level = 0


static func load_file() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	volume = clampf(float(cfg.get_value("audio", "volume", volume)), 0.0, 1.0)
	music = bool(cfg.get_value("audio", "music", music))
	sensitivity = clampf(float(cfg.get_value("camera", "sensitivity", sensitivity)), 0.2, 2.5)
	fullscreen = bool(cfg.get_value("display", "fullscreen", fullscreen))
	level = clampi(int(cfg.get_value("game", "level", level)), 0, 2)


static func save() -> bool:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "volume", volume)
	cfg.set_value("audio", "music", music)
	cfg.set_value("camera", "sensitivity", sensitivity)
	cfg.set_value("display", "fullscreen", fullscreen)
	cfg.set_value("game", "level", level)
	return cfg.save(path) == OK


static func ensure_buses() -> void:
	for spec: Array in BUSES:
		if AudioServer.get_bus_index(spec[0]) >= 0:
			continue
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, spec[0])
		AudioServer.set_bus_send(i, &"Master")
		AudioServer.set_bus_volume_db(i, spec[1])


static func master_gain() -> AudioEffectAmplify:
	for e in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, e) is AudioEffectAmplify:
			return AudioServer.get_bus_effect(0, e)
	var amp := AudioEffectAmplify.new()
	AudioServer.add_bus_effect(0, amp, 0)
	return amp


static func apply() -> void:
	ensure_buses()
	master_gain().volume_db = linear_to_db(maxf(volume, 0.001))
	var mi := AudioServer.get_bus_index(&"Music")
	if mi >= 0:
		AudioServer.set_bus_mute(mi, not music)
	if window_changes and DisplayServer.get_name() != "headless":
		var want := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		var now := DisplayServer.window_get_mode()
		var is_full := now == DisplayServer.WINDOW_MODE_FULLSCREEN or now == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
		if is_full != fullscreen:
			DisplayServer.window_set_mode(want)
