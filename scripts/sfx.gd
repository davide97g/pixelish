extends Node
## Effetti sonori sintetizzati all'avvio (niente file): blip chiptune luminosi. Autoload "Sfx".

const RATE := 22050

var sounds := {}
var players: Array = []
var next := 0
var last_play := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	_make_sounds()
	apply_volume()


func apply_volume() -> void:
	AudioServer.set_bus_mute(0, G.muted)


func play(name: String, vol := 1.0, pitch := 1.0) -> void:
	if G.muted or not sounds.has(name) or G.fast:
		return
	var now := Time.get_ticks_msec()
	if now - int(last_play.get(name, 0)) < 40:
		return
	last_play[name] = now
	var p: AudioStreamPlayer = players[next]
	next = (next + 1) % players.size()
	p.stream = sounds[name]
	p.volume_db = linear_to_db(clampf(vol * G.sfx_vol, 0.001, 1.0)) - 3.0
	p.pitch_scale = pitch
	p.play()


func _wav(data: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(data.size() * 2)
	for i in data.size():
		bytes.encode_s16(i * 2, int(clampf(data[i], -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	return w


func _mix(a: PackedFloat32Array, b: PackedFloat32Array, at: float) -> PackedFloat32Array:
	var off := int(at * RATE)
	if a.size() < off + b.size():
		a.resize(off + b.size())
	for i in b.size():
		a[off + i] += b[i]
	return a


## Onda quadra con glissando (f0 -> f1), duty e decadimento.
func _sq(f0: float, f1: float, dur: float, vol: float, duty := 0.5, decay := 6.0) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := lerpf(f0, f1, pow(t / dur, 0.7))
		ph = fmod(ph + f / RATE, 1.0)
		var v := 1.0 if ph < duty else -1.0
		var e := exp(-t * decay) * minf(1.0, t * 600.0) * minf(1.0, (dur - t) * 80.0)
		out[i] = v * e * vol
	return out


func _noise(dur: float, vol: float, lp := 0.3, decay := 10.0) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var y := 0.0
	for i in n:
		var t := float(i) / RATE
		y += (randf_range(-1, 1) - y) * lp
		out[i] = y * exp(-t * decay) * minf(1.0, t * 400.0) * vol
	return out


func _arp(notes: Array, step: float, dur: float, vol: float, duty := 0.25) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	for i in notes.size():
		_mix(a, _sq(notes[i], notes[i], dur, vol, duty, 8.0), i * step)
	return a


func _make_sounds() -> void:
	sounds["jump"] = _wav(_sq(380, 760, 0.09, 0.10, 0.25, 18.0))
	sounds["orb"] = _wav(_mix(_sq(620, 1240, 0.12, 0.12, 0.125, 12.0), _sq(930, 1860, 0.1, 0.06, 0.5, 14.0), 0.03))
	sounds["pad"] = _wav(_mix(_sq(260, 1100, 0.22, 0.14, 0.5, 7.0), _noise(0.12, 0.08, 0.6, 20.0), 0.0))
	sounds["land"] = _wav(_noise(0.05, 0.12, 0.15, 60.0))
	sounds["coin"] = _wav(_arp([1318.5, 1760.0, 2637.0], 0.055, 0.18, 0.11, 0.5))
	sounds["portal"] = _wav(_mix(_sq(200, 900, 0.35, 0.1, 0.5, 4.0), _noise(0.35, 0.12, 0.08, 5.0), 0.0))
	sounds["gravity"] = _wav(_mix(_sq(900, 200, 0.3, 0.1, 0.5, 5.0), _noise(0.3, 0.1, 0.1, 6.0), 0.0))
	var die := _noise(0.5, 0.45, 0.35, 7.0)
	_mix(die, _sq(300, 60, 0.4, 0.16, 0.5, 5.0), 0.0)
	sounds["die"] = _wav(die)
	sounds["checkpoint"] = _wav(_arp([784.0, 1046.5], 0.06, 0.15, 0.1, 0.25))
	sounds["ui"] = _wav(_sq(880, 880, 0.06, 0.08, 0.25, 20.0))
	sounds["ui2"] = _wav(_arp([660.0, 990.0], 0.045, 0.1, 0.08, 0.25))
	var win := _arp([523.3, 659.3, 784.0, 1046.5, 1318.5, 1568.0], 0.075, 0.5, 0.1, 0.25)
	_mix(win, _arp([1046.5, 1318.5, 1568.0, 2093.0], 0.075, 0.6, 0.07, 0.5), 0.5)
	sounds["win"] = _wav(win)
	sounds["no"] = _wav(_sq(220, 160, 0.15, 0.1, 0.5, 8.0))
