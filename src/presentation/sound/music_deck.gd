class_name MusicDeck
extends Node
## Plays one long piece after the other and fades softly between them, also from the end of a piece into its
## beginning. In the browser the music is not part of the game's download: the page plays the files of its
## folder "music" itself, which starts at once and needs little memory.

const FADE := 1.5

var bus := "Master"
var in_browser := false
## Volume in the browser, where the bus does not reach.
var level := 1.0

var _file := ""
var _volume := 1.0
var _slots: Array = []  # of {id, player, t, length, share}; the last one is the current
var _next_id := 0


func play(file: String, volume := 1.0) -> void:
	if file == _file:
		return
	_file = file
	_volume = volume
	if file != "":
		_start()


func playing() -> String:
	return _file


func _start() -> void:
	var s := {"id": _next_id, "file": _file, "volume": _volume, "t": 0.0, "length": 0.0, "share": 0.0, "player": null}
	_next_id += 1
	if in_browser:
		_js("start(%d, %s)" % [s.id, JSON.stringify("music/" + _file.get_file())])
	else:
		var player := AudioStreamPlayer.new()
		player.stream = load(_file)
		player.bus = bus
		player.volume_linear = 0.0
		add_child(player)
		player.play()
		s.player = player
		s.length = player.stream.get_length()
	_slots.append(s)


func _process(delta: float) -> void:
	if _slots.is_empty():
		return
	var last: Dictionary = _slots[-1]
	if in_browser:
		var at: Variant = _js("at(%d)" % last.id)  # "seconds played/length"
		var parts := String(at if at != null else "").split("/")
		last.t = float(parts[0])
		last.length = float(parts[1]) if parts.size() > 1 else 0.0
	else:
		last.t += delta
	if last.file == _file and last.length > FADE * 2.0 and last.t > last.length - FADE:
		_start()
	for s in _slots.duplicate():
		var wanted := 1.0 if s == _slots[-1] and s.file == _file else 0.0
		s.share = move_toward(s.share, wanted, delta / FADE)
		var loud: float = sin(s.share * PI / 2.0) * s.volume
		if s.share == 0.0 and wanted == 0.0:
			_slots.erase(s)
			if in_browser:
				_js("stop(%d)" % s.id)
			else:
				s.player.queue_free()
		elif in_browser:
			_js("loud(%d, %f)" % [s.id, loud * level])
		else:
			s.player.volume_linear = loud


## Browsers allow sound only after a touch, so a piece that was refused starts with the next one.
func _js(call: String) -> Variant:
	return JavaScriptBridge.eval("""(window.poeMusic ||= (() => {
		const on = {}, go = a => a.play().catch(() => {});
		const all = f => Object.values(on).forEach(f);
		for (const e of ["pointerup", "keydown"]) addEventListener(e, () => all(a => a.paused && go(a)), true);
		document.addEventListener("visibilitychange", () => all(a => document.hidden ? a.pause() : go(a)));
		return {
			start(id, url) { const a = on[id] = new Audio(url); a.volume = 0; go(a); },
			stop(id) { const a = on[id]; if (a) { a.pause(); a.removeAttribute("src"); a.load(); delete on[id]; } },
			loud(id, v) { if (on[id]) on[id].volume = Math.min(1, Math.max(0, v)); },
			at(id) { const a = on[id]; return a ? a.currentTime + "/" + (a.duration || 0) : ""; }
		};
	})()).%s""" % call, true)
