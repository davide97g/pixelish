class_name Game
extends Node2D
## Una corsa: fisica a passo fisso (Sim), camera morbida, mondo e sfondo disegnati in pixel, effetti,
## musica dinamica, modalità pratica con i checkpoint. Gioca anche da sola (bot dal vivo o replay registrato).

signal died(pct: int, new_best: bool)
signal completed()

const TS := 32.0           # una casella = 32 px
const HERO_X := 300.0      # dove sta il pixel sullo schermo

var lv: Levels.Level
var sim: Sim
var def: Dictionary
var level_idx := 0
var bpm := 128.0
var state := "idle"        # idle, play, dead, done
var paused := false
var practice := false
var demo := false          # titolo: gioca da solo
var use_bot := false
var bot: Bot
var replay := PackedInt32Array()
var _rp := 0
var _tick := 0
var attempts := 0
var hold := false          # input del giocatore (main.gd)
var checkpoints: Array = []
var _acc := 0.0
var _prev := Vector3.ZERO  # x, y, rot del passo prima (interpolazione)
var rot := 0.0
var _rot_prev := 0.0
var squash := Vector2.ONE
var cam := Vector2(0.0, 4.0)
var shake := 0.0
var flash := 0.0
var flash_col := Color.WHITE
var _timer := 0.0
var _section := -1
var _mus := 0
var _bar := -1
var _particles: Array = []  # [pos(world), vel, life, max, color, size]
var _trail: Array = []
var _pops: Array = []       # testi che salgono: [pos, text, life, color]
var tex := {}
var font: Font
var _sky := [Color.WHITE, Color.WHITE]
var _beat_t := 0.0
var best_seen := 0
var new_best := false
var jumps := 0
var zoom := 0.0            # pugno di zoom sul drop
var drop_amt := 0.0        # 0..1: quanto la sezione è un drop (lo sfondo pompa di più)
var on_beat := 0           # atterraggi a tempo di fila
var _waves: Array = []     # onde a terra degli atterraggi a tempo: [x, y, life]

var bg: Node2D
var fx: Node2D


func _ready() -> void:
	font = load("res://assets/fonts/LilitaOne-Regular.ttf")
	var bgl := CanvasLayer.new()
	bgl.layer = -5
	add_child(bgl)
	bg = Node2D.new()
	bgl.add_child(bg)
	bg.draw.connect(_draw_bg)
	var fxl := CanvasLayer.new()
	fxl.layer = 2
	add_child(fxl)
	fx = Node2D.new()
	fxl.add_child(fx)
	fx.draw.connect(_draw_fx)


func start(idx: int, as_demo := false, as_practice := false) -> void:
	level_idx = idx
	def = G.LEVELS[idx]
	bpm = def["bpm"]
	lv = Levels.build(def["id"])
	demo = as_demo
	practice = as_practice
	use_bot = G.bot and not demo
	bot = Bot.new() if (use_bot or demo) else null
	replay = PackedInt32Array()
	if demo or G.args.has("replay"):
		var path := "res://assets/demo/%s.txt" % def["id"]
		if FileAccess.file_exists(path):
			for s in FileAccess.get_file_as_string(path).strip_edges().split(","):
				if s != "":
					replay.append(int(s))
	_make_textures()
	_sky = [def["sky"][0], def["sky"][1]]
	checkpoints.clear()
	attempts = 0
	if not demo:
		Music.load_level(def["id"], bpm)
	best_seen = int(G.lp(def["id"])["best"])
	_restart()
	if G.args.has("skip") and not demo:
		_skip_to(float(G.args["skip"]) * Levels.BAR)


## Avanza subito fino alla colonna x (per le catture di un punto preciso del livello).
func _skip_to(x: float) -> void:
	while sim.x < x and not sim.dead and not sim.done:
		_prev = Vector3(sim.x, sim.y, 0.0)
		sim.step(_read_input())
		_tick += 1
		_spin()
		sim.events.clear()
	cam.x = sim.x - HERO_X / TS
	cam.y = _cam_target_y()
	_section = -1
	_update_section(true)
	Music.play_from(sim.t)


func _make_textures() -> void:
	var s := G.skin_def()
	tex["block"] = Art.block(def["block"])
	tex["spike"] = Art.spike(def["spike"])
	tex["orb"] = Art.orb(def["accent"])
	tex["pad"] = Art.pad(def["accent"])
	tex["coin"] = Art.coin(Color("ffc83d"))
	tex["coin_old"] = Art.coin(Color("9aa8ff"))
	tex["ground"] = Art.ground(def["ground"], def["neon"])
	tex["ceil"] = Art.block(def["block"])
	tex["hero"] = Art.hero(s["id"])
	tex["rocket"] = Art.rocket(s["a"], s["b"])


func _restart() -> void:
	if practice and checkpoints.size() > 0:
		sim = (checkpoints[-1] as Sim).clone()
		sim.record = true
		sim.events.clear()
	else:
		sim = Sim.new()
		sim.setup(lv, bpm)
		sim.double_jump = not (demo or use_bot or replay.size() > 0)
		attempts += 1
		if not demo and not G.bot:
			G.lp(def["id"])["attempts"] = int(G.lp(def["id"])["attempts"]) + 1
	_rp = 0
	_tick = int(round(sim.t / Sim.DT))
	_acc = 0.0
	_prev = Vector3(sim.x, sim.y, 0.0)
	rot = 0.0
	_rot_prev = 0.0
	_trail.clear()
	_section = -1
	_bar = int(sim.x) / Levels.BAR
	state = "play"
	new_best = false
	cam.x = sim.x - HERO_X / TS
	cam.y = _cam_target_y()
	if bot:
		bot.hold = false
	_update_section(true)
	if not demo:
		Music.set_muffled(false)
		Music.set_master(1.0)
		Music.play_from(sim.t)


# --- Passo di gioco ------------------------------------------------------------------------------------------
func _process(delta: float) -> void:
	_beat_t += delta
	if state != "idle" and not paused:
		_run(delta)
	_fx_update(delta)
	_camera(delta)
	var base := Vector2(-cam.x * TS + randf_range(-shake, shake), 270.0 + cam.y * TS + randf_range(-shake, shake))
	var z := 1.0 + zoom
	var pivot := Vector2(HERO_X, 300.0)
	scale = Vector2(z, z)
	position = pivot + (base - pivot) * z
	queue_redraw()
	bg.queue_redraw()
	fx.queue_redraw()


func _run(delta: float) -> void:
	if state == "play":
		_acc += minf(delta, 0.1)
		while _acc >= Sim.DT and state == "play":
			_acc -= Sim.DT
			_prev = Vector3(sim.x, sim.y, 0.0)
			_rot_prev = rot
			sim.step(_read_input())
			_tick += 1
			_spin()
			_events()
			if sim.dead:
				_on_die()
			elif sim.done:
				_on_done()
			else:
				_checkpoint_auto()
		_update_section(false)
	elif state == "dead":
		_timer -= delta
		if _timer <= 0.0:
			_restart()
	elif state == "done":
		sim.x += sim.vx * delta
		_prev.x = sim.x
		sim.y = maxf(0.0, sim.y - 6.0 * delta) if sim.grav > 0 else sim.y
		_timer -= delta
		if demo and _timer < -2.5:
			_restart()


func _read_input() -> bool:
	if (demo or G.args.has("replay")) and replay.size() > 0:
		while _rp < replay.size() and replay[_rp] <= _tick:
			_rp += 1
		return _rp % 2 == 1
	if bot:
		if _tick % Bot.K == 0:
			bot.decide(sim)
		return bot.hold
	return hold


## Rotazione del pixel: mezzo giro per salto (un salto = un movimento), a terra si raddrizza al quarto.
func _spin() -> void:
	if sim.mode == "razzo":
		rot = lerp_angle(rot, -atan2(sim.vy, sim.vx) * 0.9 * float(sim.grav) * float(sim.grav), 0.08)
		return
	if sim.grounded:
		var tgt := roundf(rot / (PI * 0.5)) * PI * 0.5
		rot = lerpf(rot, tgt, 0.25)
	else:
		rot += PI * (bpm / 60.0) * Sim.DT * float(sim.grav)


func _events() -> void:
	for e in sim.events:
		var name: String = e[0]
		var p: Vector2 = e[1]
		var sk := G.skin_def()
		match name:
			"jump":
				jumps += 1
				Sfx.play("jump", 0.6)
				_burst(Vector2(sim.x, sim.y if sim.grav > 0 else sim.y + Sim.W), 6, Color(1, 1, 1, 0.8), 2.0, Vector2(-2.0, 1.5 * sim.grav))
				squash = Vector2(0.8, 1.25)
			"jump2":
				jumps += 1
				Sfx.play("jump", 0.7)
				var foot2 := Vector2(sim.x + Sim.HW, sim.y if sim.grav > 0 else sim.y + Sim.W)
				_ring(foot2, Color.WHITE)
				_burst(foot2, 10, def["accent"], 4.0, Vector2(-2.0, -1.5 * sim.grav))
				squash = Vector2(0.75, 1.3)
			"land":
				Sfx.play("land", 0.5)
				var foot := Vector2(sim.x + Sim.HW, sim.y if sim.grav > 0 else sim.y + Sim.W)
				_burst(foot, 5, Color(1, 1, 1, 0.7), 1.5, Vector2(-3.0, 0.5 * sim.grav))
				squash = Vector2(1.25, 0.8)
				_land_beat(foot)
			"orb":
				Sfx.play("orb")
				_ring(p, def["accent"])
				_burst(p, 10, def["accent"], 5.0, Vector2.ZERO)
				squash = Vector2(0.8, 1.25)
			"pad":
				Sfx.play("pad")
				_burst(p, 12, def["accent"], 6.0, Vector2(0, 4.0 * sign(p.y - sim.y + 0.5)))
				squash = Vector2(0.75, 1.3)
			"coin":
				Sfx.play("coin")
				_burst(p, 16, Color("ffd23f"), 6.0, Vector2.ZERO)
				_ring(p, Color("ffd23f"))
				_pops.append([p + Vector2(0, 0.8), "+1", 1.0, Color("ffd23f")])
			"portal_razzo", "portal_cube":
				Sfx.play("portal")
				flash = 0.35
				flash_col = Color("ffb04d") if name == "portal_razzo" else Color("3df0b8")
				_ring(p, flash_col)
			"gravity":
				Sfx.play("gravity")
				flash = 0.35
				flash_col = Color("fff14d")
				_ring(p, flash_col)
			"die":
				Sfx.play("die")
				_burst(p, 40, sk["a"], 12.0, Vector2(2.0, 0))
				_burst(p, 20, sk["b"], 9.0, Vector2(2.0, 0))
				_burst(p, 12, Color.WHITE, 7.0, Vector2.ZERO)
				shake = 9.0
				flash = 0.25
				flash_col = Color.WHITE
			"done":
				Sfx.play("win")
	sim.events.clear()


## Atterraggio sul battito (la cassa): onda a terra, anello, scintille; di fila contano.
func _land_beat(foot: Vector2) -> void:
	var beat := 60.0 / bpm
	var ph := fposmod(sim.t, beat) / beat
	if ph > 0.14 and ph < 0.86:
		on_beat = 0
		return
	on_beat += 1
	var c: Color = def["accent"]
	_waves.append([foot.x, foot.y, 0.5])
	_ring(foot, c)
	_burst(foot, 6 + mini(on_beat, 10), c, 3.5, Vector2(-1.0, 2.5 * sim.grav))
	if on_beat % 8 == 0:
		_pops.append([foot + Vector2(0, 1.4 * sim.grav), "A TEMPO x%d" % on_beat, 1.0, c])
		flash = maxf(flash, 0.12)
		flash_col = c


func _on_die() -> void:
	on_beat = 0
	state = "dead"
	if G.args.has("replay") or G.args.has("debug"):
		print("morto a x=%.2f y=%.2f t=%.3f tick=%d" % [sim.x, sim.y, sim.t, _tick])
	_timer = 1.0
	var pct := int(floor(sim.progress() * 100.0))
	if not demo:
		Music.set_muffled(true, 380.0)
		Music.set_master(0.5)
	if demo or G.bot:
		if G.bot and not demo:
			died.emit(pct, false)
		return
	var p := G.lp(def["id"])
	var key := "practice" if practice else "best"
	new_best = pct > int(p[key])
	if new_best:
		p[key] = pct
		if not practice:
			best_seen = pct
	G.save()
	died.emit(pct, new_best)


func _on_done() -> void:
	state = "done"
	_timer = 1.6
	if demo:
		return
	Music.set_mix(1)
	var p := G.lp(def["id"])
	if not practice:
		p["best"] = 100
		p["done"] = true
		for i in 3:
			if sim.got[i]:
				p["coins"][i] = true
	else:
		p["practice"] = 100
	G.save()
	for i in 60:
		var c := Color.from_hsv(randf(), 0.6, 1.0)
		_particles.append([Vector2(sim.x + randf_range(-2, 14), sim.y + 8.0), Vector2(randf_range(-3, 3), randf_range(-1, 4)), 2.5, 2.5, c, randf_range(3, 7)])
	completed.emit()


func _checkpoint_auto() -> void:
	var b := int(sim.x) / Levels.BAR
	if b == _bar:
		return
	_bar = b
	if not practice or demo:
		return
	if b % 2 == 0 and ((sim.mode == "cube" and sim.grounded) or sim.mode == "razzo"):
		add_checkpoint()


func add_checkpoint() -> void:
	if state != "play":
		return
	var c := sim.clone()
	c.events = []
	checkpoints.append(c)
	Sfx.play("checkpoint", 0.6)
	_burst(Vector2(sim.x, sim.y + 0.4), 8, Color("3df0b8"), 3.0, Vector2.ZERO)


func remove_checkpoint() -> void:
	if checkpoints.size() > 0:
		checkpoints.pop_back()
		Sfx.play("no", 0.6)


func _update_section(force: bool) -> void:
	var s := lv.section_at(sim.x)
	var i := int(s["idx"])
	if i == _section and not force:
		return
	_section = i
	var lvl := int(s["mus"])
	var prev_mus := _mus
	_mus = lvl
	if not force and state == "play" and lvl >= 3 and (prev_mus < 3 or s["mode"] == "razzo"):
		flash = 0.6
		flash_col = Color.WHITE
		zoom = 0.09
		shake = maxf(shake, 6.0)
		_ring(Vector2(sim.x, sim.y + Sim.HW), def["accent"])
		_burst(Vector2(sim.x, sim.y + Sim.HW), 24, def["accent"], 9.0, Vector2.ZERO)
	elif not force and state == "play":
		flash = maxf(flash, 0.18)
		flash_col = def["accent"]
	if practice:
		lvl = mini(lvl, 2)
	var extra := {}
	if s["mode"] == "razzo":
		extra = {"arp": 1.0, "lead": 0.9}
	if state == "done":
		lvl = 1
	if demo and not G.args.has("demomusic"):
		return
	Music.set_mix(lvl, extra)


func set_paused(on: bool) -> void:
	paused = on
	Music.set_muffled(on, 700.0)
	Music.set_master(0.6 if on else 1.0)
	if on:
		Music.player.stream_paused = true
	else:
		Music.player.stream_paused = false


func progress_pct() -> int:
	if sim == null:
		return 0
	return int(floor(sim.progress() * 100.0))


# --- Camera ---------------------------------------------------------------------------------------------------
func _cam_target_y() -> float:
	# nel titolo il mondo sta più in basso, sotto il menu
	var lift := 2.25 if demo else 0.0
	return _cam_y_play() + lift


func _cam_y_play() -> float:
	var s := lv.section_at(sim.x)
	if int(s["ceil"]) > 0:
		return float(s["ceil"]) * 0.5
	# il pavimento sta in basso; si sale solo quando il pixel va in alto
	return maxf(4.0, sim.y - 1.5)


func _camera(delta: float) -> void:
	if sim == null:
		return
	var a := clampf(_acc / Sim.DT, 0.0, 1.0) if state == "play" and not paused else 1.0
	var rx := lerpf(_prev.x, sim.x, a)
	cam.x = rx - HERO_X / TS
	cam.y = lerpf(cam.y, _cam_target_y(), 1.0 - exp(-delta * 4.0))
	shake = maxf(0.0, shake - delta * 30.0)
	zoom = lerpf(zoom, 0.0, 1.0 - exp(-delta * 6.0))
	var dt_amt := 1.0 if (_mus >= 3 and state == "play") else 0.0
	drop_amt = lerpf(drop_amt, dt_amt, 1.0 - exp(-delta * 3.0))
	flash = maxf(0.0, flash - delta * 1.2)


func hero_pos() -> Vector2:
	var a := clampf(_acc / Sim.DT, 0.0, 1.0) if state == "play" and not paused else 1.0
	return Vector2(lerpf(_prev.x, sim.x, a), lerpf(_prev.y, sim.y, a))


func beat_pulse() -> float:
	var t := sim.t if sim != null else _beat_t
	if demo or state == "idle":
		t = Music.position() if Music.player.playing else _beat_t
	var ph := fposmod(t, 60.0 / bpm) / (60.0 / bpm)
	return exp(-ph * 5.0)


# --- Effetti --------------------------------------------------------------------------------------------------
func _burst(p: Vector2, n: int, c: Color, speed: float, bias: Vector2) -> void:
	for i in n:
		var a := randf() * TAU
		var v := Vector2(cos(a), sin(a)) * randf_range(0.3, 1.0) * speed + bias
		var life := randf_range(0.35, 0.8)
		_particles.append([p, v, life, life, c, float([4, 4, 8][randi() % 3])])


func _ring(p: Vector2, c: Color) -> void:
	_particles.append([p, Vector2.ZERO, 0.45, 0.45, c, -1.0])


func _fx_update(delta: float) -> void:
	squash = squash.lerp(Vector2.ONE, 1.0 - exp(-delta * 14.0))
	var i := 0
	while i < _particles.size():
		var q: Array = _particles[i]
		q[2] -= delta
		if q[2] <= 0.0:
			_particles.remove_at(i)
			continue
		if q[5] > 0.0:
			q[1].y -= 14.0 * delta * (1.0 if q[3] > 2.0 else 0.6)
			q[0] += q[1] * delta
		i += 1
	i = 0
	while i < _waves.size():
		_waves[i][2] -= delta
		if _waves[i][2] <= 0.0:
			_waves.remove_at(i)
			continue
		i += 1
	i = 0
	while i < _pops.size():
		_pops[i][2] -= delta
		_pops[i][0].y += delta * 1.5
		if _pops[i][2] <= 0.0:
			_pops.remove_at(i)
			continue
		i += 1
	if sim != null and state == "play" and not paused:
		var hp := hero_pos()
		_trail.push_front(Vector3(hp.x, hp.y + Sim.HW, 0.0))
		if _trail.size() > 14:
			_trail.pop_back()
	# il cielo sfuma verso la tinta della sezione
	if sim != null:
		var s := lv.section_at(sim.x)
		var shift := float(int(s["idx"])) * 0.07
		var t0: Color = def["sky"][0]
		var t1: Color = def["sky"][1]
		if def["id"] == "turbo":
			shift = sim.x * 0.0025
		var k := 1.0 - exp(-delta * 1.5)
		_sky[0] = (_sky[0] as Color).lerp(_hue(t0, shift), k)
		_sky[1] = (_sky[1] as Color).lerp(_hue(t1, shift), k)


static func _hue(c: Color, shift: float) -> Color:
	return Color.from_hsv(fposmod(c.h + shift, 1.0), c.s, c.v)


func _w(x: float, y: float) -> Vector2:
	return Vector2(x * TS, -y * TS)


# --- Mondo -------------------------------------------------------------------------------------------------
func _draw() -> void:
	if sim == null:
		return
	var pulse := beat_pulse()
	var c0 := int(floor(cam.x)) - 2
	var c1 := c0 + 34
	var ground: Color = def["ground"]
	# pavimento
	draw_rect(Rect2(c0 * TS, 0, (c1 - c0) * TS, 600), ground.darkened(0.3))
	for c in range(c0, c1):
		draw_texture_rect(tex["ground"], Rect2(c * TS, 0, TS, TS), false)
	draw_rect(Rect2(c0 * TS, -2, (c1 - c0) * TS, 2 + 2 * pulse), Color(def["neon"]).lightened(0.3 * pulse))
	# onde degli atterraggi a tempo: due lame di luce che corrono via dai piedi
	for wv in _waves:
		var k: float = 1.0 - float(wv[2]) / 0.5
		var spread := (0.4 + k * 5.0) * TS
		var wy := -float(wv[1]) * TS
		var wc := Color(def["accent"], 0.9 * (1.0 - k))
		var wl := 3.0 * TS * (1.0 - k) + 8.0
		var wx := float(wv[0]) * TS
		var hh := floorf(6.0 * (1.0 - k)) + 2.0
		draw_rect(Rect2(wx - spread - wl, wy - hh * 0.5, wl, hh), wc)
		draw_rect(Rect2(wx + spread, wy - hh * 0.5, wl, hh), wc)
	# soffitti delle sezioni
	for c in range(c0, c1):
		var ce := lv.ceil_at(float(c) + 0.5)
		if ce < 1e8:
			draw_rect(Rect2(c * TS, -ce * TS - 600, TS, 600 - TS), Color(def["ground"]))
			draw_texture_rect(tex["ceil"], Rect2(c * TS, -(ce + 1) * TS, TS, TS), false)
			draw_rect(Rect2(c * TS, -ce * TS, TS, 2), Color(1, 1, 1, 0.4 + 0.4 * pulse))
	# portali
	for p in lv.portals:
		var px: float = p["x"]
		if px < c0 or px > c1:
			continue
		_draw_portal(p)
	# celle
	var glow := Color(1, 1, 1, 0.12 + 0.22 * pulse)
	for c in range(c0, c1):
		for r in range(-1, 12):
			var ch: String = lv.cells.get(Vector2i(c, r), "")
			if ch == "":
				continue
			var pos := _w(c, r + 1)
			match ch:
				"#":
					var tint := Color.WHITE
					if def["id"] == "turbo":
						tint = Color.from_hsv(fposmod(c * 0.012 + r * 0.03, 1.0), 0.35, 1.0)
					draw_texture_rect(tex["block"], Rect2(pos, Vector2(TS, TS)), false, tint)
					draw_rect(Rect2(pos + Vector2(7, 7), Vector2(TS - 14, TS - 14)), glow, false, 1.5)
				"^":
					draw_texture_rect(tex["spike"], Rect2(pos, Vector2(TS, TS)), false)
				"v":
					draw_texture_rect(tex["spike"], Rect2(pos + Vector2(0, TS), Vector2(TS, -TS)), false)
				"o":
					var used := sim.used.has(Vector2i(c, r))
					var sz := TS * (1.0 + 0.12 * pulse)
					var ctr := pos + Vector2(TS, TS) * 0.5
					draw_circle(ctr, sz * 0.55, Color(def["accent"], 0.25 + 0.2 * pulse))
					draw_texture_rect(tex["orb"], Rect2(ctr - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), false, Color(1, 1, 1, 0.35 if used else 1.0))
				"_":
					draw_texture_rect(tex["pad"], Rect2(pos, Vector2(TS, TS)), false)
					draw_rect(Rect2(pos + Vector2(6, TS - 14 - 6 * pulse), Vector2(TS - 12, 2)), Color(def["accent"], 0.7))
				"=":
					draw_texture_rect(tex["pad"], Rect2(pos + Vector2(0, TS), Vector2(TS, -TS)), false)
	# monete
	var got: Array = G.lp(def["id"])["coins"]
	for i in lv.coins.size():
		if sim.got[i]:
			continue
		var cc: Vector2i = lv.coins[i]
		if cc.x < c0 or cc.x > c1:
			continue
		var bob := sin(_beat_t * 3.0 + i) * 0.12
		var spin := absf(cos(_beat_t * 2.5 + i))
		var ctr := _w(cc.x + 0.5, cc.y + 0.5 + bob)
		var sz := TS * 1.1
		draw_circle(ctr, sz * 0.6, Color(1, 0.9, 0.4, 0.25 + 0.2 * pulse))
		draw_texture_rect(tex["coin_old" if got[i] and not demo else "coin"], Rect2(ctr - Vector2(sz * spin, sz) * 0.5, Vector2(sz * maxf(spin, 0.15), sz)), false)
	# traguardo
	var ex := lv.end_x - 0.5
	if ex > c0 - 4 and ex < c1:
		for r in 10:
			for k in 2:
				var col := Color.WHITE if (r + k) % 2 == 0 else Color("1d1530")
				draw_rect(Rect2(_w(ex + k * 0.5, r + 1), Vector2(TS * 0.5, TS)), col)
		draw_string_outline(font, _w(ex - 2.5, 10.6), "TRAGUARDO", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 8, Color("1d1530"))
		draw_string(font, _w(ex - 2.5, 10.6), "TRAGUARDO", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color.WHITE)
	# checkpoint della pratica
	for cp in checkpoints:
		var cpos := _w(cp.x, cp.y + 0.42)
		draw_colored_polygon(PackedVector2Array([cpos + Vector2(0, -12), cpos + Vector2(10, 0), cpos + Vector2(0, 12), cpos + Vector2(-10, 0)]), Color("3df0b8", 0.85))
	# tentativo
	if not demo and attempts > 0:
		var txt := "Tentativo %d" % attempts
		if practice:
			txt = "Pratica"
		var tp := _w(4.0, 6.5)
		draw_string_outline(font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, 10, Color("1d1530"))
		draw_string(font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color.WHITE)
	_draw_hero()
	# particelle
	for q in _particles:
		var k: float = q[2] / q[3]
		var col: Color = q[4]
		if q[5] < 0.0:
			var rr := (1.0 - k) * 2.2 * TS
			draw_arc(_w(q[0].x, q[0].y), rr, 0, TAU, 24, Color(col, k), 4.0)
		else:
			var s: float = q[5] * (0.5 + 0.5 * k)
			draw_rect(Rect2(_w(q[0].x, q[0].y) - Vector2(s, s) * 0.5, Vector2(s, s)), Color(col, minf(1.0, k * 1.5)))
	for p in _pops:
		var pp := _w(p[0].x, p[0].y)
		draw_string_outline(font, pp, p[1], HORIZONTAL_ALIGNMENT_CENTER, -1, 24, 6, Color("1d1530", p[2]))
		draw_string(font, pp, p[1], HORIZONTAL_ALIGNMENT_CENTER, -1, 24, Color(p[3], p[2]))


func _draw_portal(p: Dictionary) -> void:
	var px: float = p["x"] - 0.5
	var top := 8.0 if lv.ceil_at(px + 1.0) < 1e8 or lv.ceil_at(px - 1.0) < 1e8 else 6.0
	var col := Color("ffb04d") if p["mode"] == "razzo" else Color("3df0b8")
	if int(p["grav"]) < 0:
		col = Color("fff14d")
	elif p["mode"] == "cube" and int(p["grav"]) > 0 and lv.section_at(px - 1.0)["grav"] < 0:
		col = Color("5ad1ff")
	var pulse := beat_pulse()
	var r := Rect2(_w(px + 0.1, top), Vector2(TS * 0.8, top * TS))
	draw_rect(r.grow(6.0 + 6.0 * pulse), Color(col, 0.18))
	draw_rect(r, Color(col, 0.55))
	var stripe := fposmod(_beat_t * 3.0, 1.0)
	for i in int(top * 2):
		var yy := (float(i) + stripe) * TS * 0.5
		if yy < top * TS:
			draw_rect(Rect2(r.position + Vector2(0, yy), Vector2(r.size.x, 4)), Color(1, 1, 1, 0.55))
	draw_rect(r, col.darkened(0.4), false, 4.0)
	# icona: freccia per la gravità, razzo o cubo
	var ic := _w(px + 0.5, top + 0.9)
	var label := "RAZZO" if p["mode"] == "razzo" else ("GIU'" if int(p["grav"]) > 0 and col == Color("5ad1ff") else "CUBO")
	if int(p["grav"]) < 0:
		label = "SU!"
	draw_string_outline(font, ic + Vector2(-60, 0), label, HORIZONTAL_ALIGNMENT_CENTER, 120, 16, 6, col.darkened(0.6))
	draw_string(font, ic + Vector2(-60, 0), label, HORIZONTAL_ALIGNMENT_CENTER, 120, 16, Color.WHITE)


func _draw_hero() -> void:
	if state == "dead":
		return
	var hp := hero_pos()
	var sk := G.skin_def()
	var center := _w(hp.x, hp.y + Sim.HW)
	# scia
	for i in _trail.size():
		var tp: Vector3 = _trail[i]
		var k := 1.0 - float(i) / _trail.size()
		var s := TS * 0.55 * k
		var col: Color = sk["a"] if i % 2 == 0 else sk["b"]
		if G.skin == "arcobaleno":
			col = Color.from_hsv(fposmod(_beat_t * 0.8 + i * 0.07, 1.0), 0.6, 1.0)
		draw_rect(Rect2(_w(tp.x, tp.y) - Vector2(s, s) * 0.5, Vector2(s, s)), Color(col, 0.5 * k))
	var a := clampf(_acc / Sim.DT, 0.0, 1.0)
	var r := lerp_angle(_rot_prev, rot, a)
	if sim.mode == "razzo":
		draw_set_transform(center, r, Vector2(1, float(sim.grav) * -1.0 * -1.0))
		var flip := 1.0 if sim.grav > 0 else -1.0
		draw_set_transform(center, r, Vector2(1, flip))
		draw_texture_rect(tex["hero"], Rect2(Vector2(-12, -26), Vector2(22, 22)), false)
		draw_texture_rect(tex["rocket"], Rect2(Vector2(-28, -16), Vector2(56, 35)), false)
		# fiamma
		var fl := 8.0 + 8.0 * (1.0 if _input_now() else 0.3) + randf() * 6.0
		draw_rect(Rect2(Vector2(-26 - fl, 4), Vector2(fl, 8)), Color("ffd23f"))
		draw_rect(Rect2(Vector2(-26 - fl * 0.5, 6), Vector2(fl * 0.5, 4)), Color.WHITE)
		draw_set_transform(Vector2.ZERO)
		return
	var sq := squash
	draw_set_transform(center, r, sq)
	draw_circle(Vector2.ZERO, 26.0 + 4.0 * beat_pulse(), Color(sk["a"], 0.14 + 0.14 * beat_pulse()))
	draw_texture_rect(tex["hero"], Rect2(Vector2(-20, -20), Vector2(40, 40)), false)
	draw_set_transform(Vector2.ZERO)


func _input_now() -> bool:
	return sim != null and sim.held


# --- Sfondo (coordinate dello schermo) -----------------------------------------------------------------------
func _draw_bg() -> void:
	var top: Color = _sky[0]
	var bot: Color = _sky[1]
	var pulse := beat_pulse()
	if drop_amt > 0.01:
		top = top.lightened(0.18 * pulse * drop_amt)
		bot = bot.lightened(0.12 * pulse * drop_amt)
	bg.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(960, 0), Vector2(960, 540), Vector2(0, 540)]),
		PackedColorArray([top, top, bot, bot]))
	if drop_amt > 0.01:
		# raggi che girano dal sole, a scatti sul tempo
		var sc := Vector2(700, 170 + cam.y * TS * 0.05)
		var beats := (sim.t if sim != null else _beat_t) * bpm / 60.0
		var turn := (floorf(beats) + (1.0 - exp(-fposmod(beats, 1.0) * 8.0))) * PI / 16.0
		var rc := Color(1, 1, 1, (0.07 + 0.07 * pulse) * drop_amt)
		for k in 8:
			var a0 := turn + k * TAU / 8.0
			bg.draw_colored_polygon(PackedVector2Array([sc, sc + Vector2(cos(a0), sin(a0)) * 1200.0,
				sc + Vector2(cos(a0 + 0.2), sin(a0 + 0.2)) * 1200.0]), rc)
	var cx := cam.x * TS
	var cy := cam.y * TS
	var neon: Color = def["neon"]
	var acc: Color = def["accent"]
	# stelle che brillano a tempo
	for i in 60:
		var sx := fposmod(i * 157.3 - cx * 0.02, 980.0) - 10.0
		var sy := fposmod(i * 61.7, 300.0)
		var tw := 0.35 + 0.65 * absf(sin(_beat_t * 0.7 + i * 1.7))
		var ss := 2.0 if i % 5 else 3.0 + 2.0 * pulse
		bg.draw_rect(Rect2(sx, sy, ss, ss), Color(1, 1, 1, 0.55 * tw))
	# sole synthwave: righe dal giallo al rosa, tagli sempre più larghi verso il basso
	var sun_c := Vector2(700, 200 + cy * 0.05)
	var rad := 110.0 + 6.0 * pulse
	bg.draw_circle(sun_c, rad * 1.45, Color(neon, 0.10 + 0.06 * pulse))
	bg.draw_circle(sun_c, rad * 1.2, Color(neon, 0.12))
	var yy := -rad
	var q := 4.0
	while yy < rad:
		var k := (yy + rad) / (2.0 * rad)
		var cut := k > 0.5 and fposmod(yy - _beat_t * 12.0, 22.0) < (k - 0.5) * 22.0
		if not cut:
			var hw := sqrt(maxf(0.0, rad * rad - (yy + q * 0.5) * (yy + q * 0.5)))
			bg.draw_rect(Rect2(sun_c + Vector2(-hw, yy), Vector2(hw * 2.0, q)), Color("ffe45c").lerp(Color("ff3d8b"), k))
		yy += q
	# montagne lontane, dietro la città con il filo al neon
	var near: Color = top.lerp(bot, 0.6).darkened(0.35)
	var w2 := 200.0
	var off2 := fposmod(cx * 0.08, w2)
	var b2 := int(floor(cx * 0.08 / w2))
	var gy2 := 400.0 + cy * 0.08
	for i in 7:
		var idx := b2 + i
		var hh := 110.0 + float(absi((idx * 4271) % 97))
		var x0 := i * w2 - off2 - 60.0
		var tri := PackedVector2Array([Vector2(x0, gy2 + 200), Vector2(x0, gy2), Vector2(x0 + w2 * 0.5, gy2 - hh), Vector2(x0 + w2, gy2), Vector2(x0 + w2, gy2 + 200)])
		bg.draw_colored_polygon(tri, near)
		bg.draw_polyline(PackedVector2Array([Vector2(x0, gy2), Vector2(x0 + w2 * 0.5, gy2 - hh), Vector2(x0 + w2, gy2)]), Color(neon, 0.5), 3.0)
	# città lontana: sagome scure, finestre al neon, filo luminoso sul tetto
	var far: Color = top.lerp(bot, 0.45).darkened(0.45)
	var w := 52.0
	var off := fposmod(cx * 0.15, w)
	var base_i := int(floor(cx * 0.15 / w))
	for i in 21:
		var idx := base_i + i
		var h := 70.0 + float(absi((idx * 7919) % 97)) * 1.7
		var x := i * w - off
		var gy := 410.0 + cy * 0.12
		bg.draw_rect(Rect2(x, gy - h, w - 6, h + 200), far)
		bg.draw_rect(Rect2(x, gy - h, w - 6, 3), Color(neon, 0.55))
		for wy in range(int(h / 18.0) - 1):
			for wx in 2:
				if (idx * 3 + wy * 5 + wx) % 4 == 0:
					bg.draw_rect(Rect2(x + 9 + wx * 18, gy - h + 12 + wy * 18, 9, 7), Color(acc if (idx + wy) % 3 else neon, 0.35 + 0.4 * pulse))
	# quadrati al neon che girano e pulsano a tempo
	for i in 16:
		var sx := fposmod(i * 211.0 - cx * (0.22 + 0.04 * (i % 4)), 1100.0) - 70.0
		var sy := fposmod(i * 97.0 + sin(_beat_t + i) * 10.0, 330.0) + 30.0
		var sz := (10.0 + float(i % 3) * 7.0) * (1.0 + 0.3 * pulse)
		var ang := _beat_t * (0.6 + 0.2 * (i % 3)) + i
		var pts := PackedVector2Array()
		for k in 5:
			var a := ang + k * TAU / 4.0
			pts.append(Vector2(sx, sy) + Vector2(cos(a), sin(a)) * sz)
		bg.draw_polyline(pts, Color(acc if i % 2 else neon, 0.35 + 0.3 * pulse), 3.0)


func _cloud(p: Vector2, s: float, c: Color) -> void:
	var u := 8.0 * s
	bg.draw_rect(Rect2(p + Vector2(u, 0), Vector2(u * 4, u)), c)
	bg.draw_rect(Rect2(p + Vector2(0, u), Vector2(u * 7, u)), c)
	bg.draw_rect(Rect2(p + Vector2(u * 2, -u), Vector2(u * 2, u)), c)


func _draw_fx() -> void:
	if flash > 0.0:
		fx.draw_rect(Rect2(0, 0, 960, 540), Color(flash_col, flash * 0.6))
