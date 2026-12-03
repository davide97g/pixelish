extends Node
## Musica. Ogni livello ha il suo brano (tools/music.py), lungo quanto il livello e scritto sulle sue sezioni
## (intro, strofa, salita, drop, finale): 6 strati sincronizzati (AudioStreamSynchronized) che suonano tutti,
## l'arrangiamento è già nel brano. Il gioco abbassa il volume in pausa e alla morte. Un filtro passa basso sul bus "Music" fa l'effetto
## "sott'acqua" in pausa e alla morte. Autoload "Music".

const STEMS := ["kick", "hats", "bass", "chords", "arp", "lead"]
# volume (0..1) di ogni strato per intensità 0..3
const MIX := [
	[0.0, 0.5, 0.0, 1.0, 0.6, 0.0],
	[1.0, 1.0, 1.0, 1.0, 1.0, 1.0],
	[1.0, 1.0, 1.0, 1.0, 1.0, 1.0],
	[1.0, 1.0, 1.0, 1.0, 1.0, 1.0],
]

var player: AudioStreamPlayer
var sync: AudioStreamSynchronized
var level_id := ""
var bpm := 128.0
var loop_len := 30.0
var cur := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var target := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var master := 1.0
var master_target := 1.0
var cutoff := 20000.0
var cutoff_target := 20000.0
var _bus := 0
var _lp: AudioEffectLowPassFilter
var _start_ms := 0
var _start_pos := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	AudioServer.add_bus()
	_bus = AudioServer.bus_count - 1
	AudioServer.set_bus_name(_bus, "Music")
	AudioServer.set_bus_send(_bus, "Master")
	_lp = AudioEffectLowPassFilter.new()
	_lp.cutoff_hz = 20000.0
	_lp.resonance = 0.6
	AudioServer.add_bus_effect(_bus, _lp)
	player = AudioStreamPlayer.new()
	player.bus = "Music"
	add_child(player)


func load_level(id: String, level_bpm: float) -> void:
	if id == level_id:
		return
	level_id = id
	bpm = level_bpm
	sync = AudioStreamSynchronized.new()
	sync.stream_count = STEMS.size()
	for i in STEMS.size():
		var path := "res://assets/audio/%s_%s.ogg" % [id, STEMS[i]]
		var st: AudioStream = load(path)
		if st is AudioStreamOggVorbis:
			(st as AudioStreamOggVorbis).loop = true
		sync.set_sync_stream(i, st)
		if i == 0 and st:
			loop_len = st.get_length()
		sync.set_sync_stream_volume(i, -80.0)
		cur[i] = 0.0
	player.stream = sync


## Parte dal secondo t del livello (il brano dura quanto il livello, poi ricomincia).
func play_from(t: float) -> void:
	if sync == null:
		return
	_start_pos = fposmod(t, loop_len)
	player.play(_start_pos)
	_start_ms = Time.get_ticks_msec()
	for i in STEMS.size():
		cur[i] = target[i]
	_apply()


func stop() -> void:
	player.stop()


## Intensità 0..3 (vedi MIX); extra: strati forzati (es. arp e melodia nel razzo).
func set_mix(level: int, extra := {}) -> void:
	var row: Array = MIX[clampi(level, 0, 3)]
	for i in STEMS.size():
		target[i] = row[i]
	for k in extra:
		var idx := STEMS.find(k)
		if idx >= 0:
			target[idx] = maxf(target[idx], float(extra[k]))


func set_muffled(on: bool, amount := 600.0) -> void:
	cutoff_target = amount if on else 20000.0


func set_master(v: float) -> void:
	master_target = v


## Posizione nel loop (secondi), per sincronizzare luci e pulsazioni.
func position() -> float:
	if not player.playing:
		return 0.0
	return player.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()


func beat_phase(t: float) -> float:
	var beat := 60.0 / bpm
	return fposmod(t, beat) / beat


func _process(delta: float) -> void:
	var k := 1.0 - exp(-delta * 5.0)
	for i in STEMS.size():
		cur[i] = lerpf(cur[i], target[i], k)
	master = lerpf(master, master_target, 1.0 - exp(-delta * 4.0))
	cutoff = exp(lerpf(log(cutoff), log(cutoff_target), 1.0 - exp(-delta * 7.0)))
	_lp.cutoff_hz = cutoff
	_apply()


func _apply() -> void:
	if sync == null:
		return
	var vol := G.music_vol * master
	for i in STEMS.size():
		sync.set_sync_stream_volume(i, linear_to_db(maxf(0.0001, cur[i] * vol)))
