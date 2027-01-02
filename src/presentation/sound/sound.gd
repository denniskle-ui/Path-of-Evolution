extends Node
## Autoload "Sound": music and background noise of a place, and short effects (data/sounds, made by
## tools/sounds.py from tools/sound_library.json). Everything without a file stays silent. Main says where
## the player is, GameState.heard and the battle say what happened, every button taps by itself.

const DIR := "res://assets/sounds/"
const MUSIC_DIR := "res://assets/music/"
const VOICES := 12
## The same effect does not start again sooner (seconds), fast replays would sum it up.
const GAP := 0.07

## 0 to 1, saved by GameState.
var music := 0.7:
	set(value):
		music = value
		_set_volumes()
var effects := 0.7:
	set(value):
		effects = value
		_set_volumes()

var _music := MusicDeck.new()
var _ambience := MusicDeck.new()
var _voices: Array[AudioStreamPlayer] = []
var _last := {}  # effect -> time of its last start


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for bus in ["Music", "Effects"]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
	_music.bus = "Music"
	_music.in_browser = OS.has_feature("web")
	_ambience.bus = "Effects"
	add_child(_music)
	add_child(_ambience)
	for i in VOICES:
		var v := AudioStreamPlayer.new()
		v.bus = "Effects"
		add_child(v)
		_voices.append(v)
	GameState.heard.connect(play)
	get_tree().node_added.connect(func(n: Node):
		if n is BaseButton:
			n.pressed.connect(play.bind("ui_tap")))
	var saved := GameState.volumes
	music = saved.get("music", music)
	effects = saved.get("effects", effects)
	GameState.volumes_changed.connect(func():
		music = GameState.volumes.get("music", music)
		effects = GameState.volumes.get("effects", effects))


func _set_volumes() -> void:
	_music.level = music
	var wanted := {"Music": music, "Effects": effects}
	for bus: String in wanted:
		var i := AudioServer.get_bus_index(bus)
		var value: float = wanted[bus]
		if i >= 0:
			AudioServer.set_bus_volume_linear(i, value)
			AudioServer.set_bus_mute(i, value <= 0.0)


## Nothing plays on while the app is in the background.
func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			AudioServer.set_bus_mute(0, true)
		NOTIFICATION_APPLICATION_RESUMED:
			AudioServer.set_bus_mute(0, false)
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_IN:
			if OS.has_feature("web"):
				AudioServer.set_bus_mute(0, what == NOTIFICATION_APPLICATION_FOCUS_OUT)


## The place whose music and background noise play ("" = go on with the old one).
func place(id: String) -> void:
	var here := DataRegistry.get_entry("sounds", id)
	if here.is_empty():
		return
	var piece := DataRegistry.get_entry("sounds", piece_of(id))
	_music.play(MUSIC_DIR + piece.file if not piece.is_empty() else "", float(piece.get("volume", 1.0)))
	var noise := DataRegistry.get_entry("sounds", here.ambience)
	var files: Array = noise.get("files", [])
	_ambience.play(DIR + files[0] if not files.is_empty() else "", float(noise.get("volume", 1.0)))


## The own piece of a place or the one of the place it follows, "" = none yet.
static func piece_of(id: String) -> String:
	var seen := {}
	while id != "" and not seen.has(id):
		seen[id] = true
		var here: Dictionary = DataRegistry.get_entry("sounds", id)
		if here.get("piece", "") != "":
			return here.piece
		id = here.get("like", "")
	return ""


func play(id: String) -> void:
	var e := DataRegistry.get_entry("sounds", id)
	var now := Time.get_ticks_msec() / 1000.0
	if effects <= 0.0 or e.get("files", []).is_empty() or now - float(_last.get(id, -1.0)) < GAP:
		return
	_last[id] = now
	for v in _voices:
		if not v.playing:
			v.stream = load(DIR + e.files.pick_random())
			v.volume_linear = e.volume
			v.pitch_scale = randf_range(0.95, 1.05)
			v.play()
			return


## What an action sounds like: [when it starts, when it arrives], "" = nothing.
static func of_action(anim: String, element: String) -> Array:
	var spell := "cast_" + element
	if not DataRegistry.has_entry("sounds", spell):
		spell = ""
	match anim:
		"slash":
			return ["swing", spell]
		"thrust":
			return ["thrust", spell]
		"shoot":
			return ["shoot", spell]
		"spellcast":
			return [spell if spell != "" else "cast", ""]
	return [spell if spell != "" else "beast", ""]
