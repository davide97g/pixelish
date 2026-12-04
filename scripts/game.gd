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

var bg: ColorRect
var fx: Node2D
var view: LevelView
var floor_node: Node2D
var dyn: Node2D            # portali, bolle, monete, traguardo, scritte del mondo
var top: Node2D            # pixel, particelle, frammenti
var glow_front: Node2D     # luci additive davanti: aloni, scintille, scia
var trail_line: Line2D
var vignette: TextureRect
var _sky_mat: ShaderMaterial
var _floor_mat: ShaderMaterial
var _ceil_mat: ShaderMaterial
var _dot: Texture2D
var _shards: Array = []    # pezzi del pixel alla morte: [pos, vel, rot, rv, region, life]
var _dust_t := 0.0
var _lines: Array = []     # linee di velocità (schermo): [x, y, len, speed]
var _music_lock := false
var _spec := PackedFloat32Array()
var _orbs: Array = []      # celle delle bolle (Vector2i), ordinate per colonna
var _trail_grad := Gradient.new()
var _frame := 0
var prof := {}             # ?perf: microsecondi per funzione (somma)


func _pt(k: String, t0: int) -> void:
	prof[k] = int(prof.get(k, 0)) + Time.get_ticks_usec() - t0


## Debug delle prestazioni: ?off=sky,spec,glow,trail,floor,view spegne quei pezzi (per misurare).
func _off(k: String) -> bool:
	return G.args.has("off") and k in str(G.args["off"]).split(",")


func _ready() -> void:
	font = load("res://assets/fonts/LilitaOne-Regular.ttf")
	_dot = Art.soft_dot(64)
	# sfondo: un solo shader a tutto schermo
	var bgl := CanvasLayer.new()
	bgl.layer = -5
	add_child(bgl)
	# il cielo si disegna a 960x540 fissi (SubViewport) e si ingrandisce: su Retina 4 volte meno pixel
	var svp := SubViewport.new()
	svp.size = Vector2i(960, 540)
	svp.disable_3d = true
	svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(svp)
	bg = ColorRect.new()
	bg.size = Vector2(960, 540)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = load("res://shaders/sky.gdshader")
	bg.material = _sky_mat
	svp.add_child(bg)
	var sky_view := TextureRect.new()
	sky_view.texture = svp.get_texture()
	sky_view.size = Vector2(960, 540)
	sky_view.stretch_mode = TextureRect.STRETCH_SCALE
	sky_view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sky_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bgl.add_child(sky_view)
	# mondo (segue la camera: figli di questo nodo)
	floor_node = Node2D.new()
	add_child(floor_node)
	_floor_mat = ShaderMaterial.new()
	_floor_mat.shader = load("res://shaders/floor.gdshader")
	_ceil_mat = ShaderMaterial.new()
	_ceil_mat.shader = _floor_mat.shader
	_ceil_mat.set_shader_parameter("flip", 1.0)
	floor_node.material = _floor_mat
	floor_node.draw.connect(_draw_floor)
	var ceil_node := Node2D.new()
	ceil_node.material = _ceil_mat
	ceil_node.draw.connect(_draw_ceil.bind(ceil_node))
	floor_node.add_child(ceil_node)
	view = LevelView.new()
	add_child(view.glow)
	add_child(view)
	dyn = Node2D.new()
	dyn.draw.connect(_draw_dyn)
	add_child(dyn)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow_front = Node2D.new()
	glow_front.material = add
	glow_front.draw.connect(_draw_glow)
	add_child(glow_front)
	trail_line = Line2D.new()
	trail_line.use_parent_material = true
	trail_line.width = 22.0
	trail_line.joint_mode = Line2D.LINE_JOINT_ROUND
	trail_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	var wc := Curve.new()
	wc.add_point(Vector2(0, 1))
	wc.add_point(Vector2(1, 0))
	trail_line.width_curve = wc
	glow_front.add_child(trail_line)
	top = Node2D.new()
	top.draw.connect(_draw_top)
	add_child(top)
	# effetti a schermo: linee di velocità, lampo, vignetta
	var fxl := CanvasLayer.new()
	fxl.layer = 2
	add_child(fxl)
	fx = Node2D.new()
	fx.draw.connect(_draw_fx)
	fxl.add_child(fx)
	vignette = TextureRect.new()
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.05, 1.05)
	gt.width = 256
	gt.height = 256
	var gr := Gradient.new()
	gr.set_color(0, Color(0.03, 0.0, 0.08, 0.0))
	gr.set_color(1, Color(0.03, 0.0, 0.08, 0.6))
	gr.add_point(0.55, Color(0.03, 0.0, 0.08, 0.0))
	gt.gradient = gr
	vignette.texture = gt
	vignette.size = Vector2(960, 540)
	vignette.stretch_mode = TextureRect.STRETCH_SCALE
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fxl.add_child(vignette)
	for i in 22:
		_lines.append([randf() * 1000.0, randf() * 540.0, randf_range(60, 220), randf_range(1400, 2600)])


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
	view.build(lv, def)
	_orbs.clear()
	for k in lv.cells:
		if lv.cells[k] == "o":
			_orbs.append(k)
	_sky = [def["sky"][0], def["sky"][1]]
	_sky_mat.set_shader_parameter("neon", def["neon"])
	_sky_mat.set_shader_parameter("accent", def["accent"])
	for m in [_floor_mat, _ceil_mat]:
		m.set_shader_parameter("base", (def["ground"] as Color))
		m.set_shader_parameter("line", def["neon"])
	_shards.clear()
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
	tex["orb"] = Art.orb(def["accent"])
	tex["pad"] = Art.pad(def["accent"])
	tex["coin"] = Art.coin(Color("ffc83d"))
	tex["coin_old"] = Art.coin(Color("9aa8ff"))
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
	_music_lock = not demo and not G.fast and not G.args.has("mute") and not G.args.has("replay")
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
	_push_globals(delta)
	bg.get_parent().render_target_update_mode = SubViewport.UPDATE_DISABLED if _off("sky") else SubViewport.UPDATE_ALWAYS
	view.visible = not _off("view")
	view.glow.visible = not _off("view")
	glow_front.visible = not _off("glow")
	floor_node.visible = not _off("floor")
	floor_node.queue_redraw()
	(floor_node.get_child(0) as Node2D).queue_redraw()
	dyn.queue_redraw()
	top.queue_redraw()
	glow_front.queue_redraw()
	fx.queue_redraw()


## Battito, drop e tempo agli shader (uniform globali), più i parametri dello sfondo.
func _push_globals(delta: float) -> void:
	var __t := Time.get_ticks_usec()
	_push_globals_body(delta)
	_pt("_push_globals", __t)


func _push_globals_body(delta: float) -> void:
	var pulse := beat_pulse()
	var t := sim.t if sim != null and not demo else (Music.position() if Music.player.playing else _beat_t)
	RenderingServer.global_shader_parameter_set("beat", pulse)
	RenderingServer.global_shader_parameter_set("drop", drop_amt)
	RenderingServer.global_shader_parameter_set("mtime", t)
	var top_c: Color = _sky[0]
	var bot_c: Color = _sky[1]
	_sky_mat.set_shader_parameter("top_col", top_c)
	_sky_mat.set_shader_parameter("bot_col", bot_c)
	_sky_mat.set_shader_parameter("cam", Vector2(cam.x * TS, cam.y * TS))
	var beats := t * bpm / 60.0
	_sky_mat.set_shader_parameter("rays_turn", (floorf(beats) + (1.0 - exp(-fposmod(beats, 1.0) * 8.0))) * PI / 20.0)
	_frame += 1
	var sp := Music.bands(delta * 2.0) if (_frame % 2 == 0 and not _off("spec")) else (Music._bands if not _off("spec") else PackedFloat32Array([0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0]))
	if sp.size() != 16:
		sp.resize(16)
	if _spec.size() != 16:
		_spec.resize(16)
	var real := 0.0
	for v in sp:
		real += v
	for i in 16:
		var fake := pulse * (0.9 - i * 0.04) * (0.5 + 0.5 * absf(sin(t * 3.0 + i * 1.3))) * (0.6 + 0.4 * drop_amt)
		_spec[i] = sp[i] if real > 0.5 else fake
	_sky_mat.set_shader_parameter("spec", _spec)
	_floor_mat.set_shader_parameter("cam_px", cam.x * TS)
	_ceil_mat.set_shader_parameter("cam_px", cam.x * TS)


func _run(delta: float) -> void:
	var __t := Time.get_ticks_usec()
	_run_body(delta)
	_pt("_run", __t)


func _run_body(delta: float) -> void:
	if state == "play":
		var d := minf(delta, 0.1)
		# il tempo del gioco segue la musica: piccole correzioni, mai salti (il pixel resta sulla cassa)
		if _music_lock and Music.player.playing and not Music.player.stream_paused:
			var err := Music.position() - sim.t
			if absf(err) < 0.25:
				d += clampf(err * 0.06, -0.0015, 0.0015)
		_acc += maxf(0.0, d)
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
	var __t := Time.get_ticks_usec()
	_fx_update_body(delta)
	_pt("_fx_update", __t)


func _fx_update_body(delta: float) -> void:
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
		if _trail.size() > 18:
			_trail.pop_back()
		_life(delta, hp)
	elif state == "dead":
		_trail.clear()
	if not _off("trail"):
		_update_trail()
	# pezzi del pixel
	i = 0
	while i < _shards.size():
		var sh: Array = _shards[i]
		sh[5] -= delta
		if sh[5] <= 0.0:
			_shards.remove_at(i)
			continue
		sh[1].y -= 22.0 * delta
		sh[0] += sh[1] * delta
		sh[2] += sh[3] * delta
		i += 1
	for l in _lines:
		l[0] -= l[3] * delta
		if l[0] < -l[2]:
			l[0] = 960.0 + randf() * 200.0
			l[1] = randf() * 540.0
	while _particles.size() > 500:
		_particles.pop_front()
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


## Vita continua: polvere sotto i piedi quando corre, fiamme del razzo.
func _life(delta: float, hp: Vector2) -> void:
	_dust_t -= delta
	var sk := G.skin_def()
	if sim.mode == "cube" and sim.grounded and _dust_t <= 0.0:
		_dust_t = 0.045
		var fy := hp.y if sim.grav > 0 else hp.y + Sim.W
		_particles.append([Vector2(hp.x + randf_range(0.0, 0.3), fy + 0.05 * sim.grav), Vector2(randf_range(-4.0, -2.0), randf_range(0.5, 1.6) * sim.grav), 0.35, 0.35, Color(def["neon"]).lerp(Color.WHITE, 0.4), randf_range(2.0, 4.0)])
	elif sim.mode == "razzo":
		var a := clampf(_acc / Sim.DT, 0.0, 1.0)
		var r := lerp_angle(_rot_prev, rot, a)
		var tail := Vector2(-28.0, 8.0 * float(sim.grav)).rotated(r)
		var base := Vector2(hp.x + Sim.HW + tail.x / TS, hp.y + Sim.HW - tail.y / TS)
		for k in (3 if _input_now() else 1):
			var c := Color("ffd23f").lerp(Color("ff5a1f"), randf())
			_particles.append([base, Vector2(randf_range(-9.0, -5.0), randf_range(-1.5, 1.5)), 0.28, 0.28, c, randf_range(3.0, 6.0)])


func _update_trail() -> void:
	var sk := G.skin_def()
	var pts := PackedVector2Array()
	for t in _trail:
		pts.append(_w(t.x, t.y))
	trail_line.points = pts
	var g := _trail_grad
	var c: Color = sk["a"]
	if G.skin == "arcobaleno":
		c = Color.from_hsv(fposmod(_beat_t * 0.8, 1.0), 0.6, 1.0)
	g.set_color(0, Color(c, 0.55 + 0.25 * beat_pulse()))
	g.set_color(1, Color(sk["b"], 0.0))
	if trail_line.gradient != g:
		trail_line.gradient = g
	trail_line.width = 26.0 if sim != null and sim.mode == "razzo" else 30.0


## Il pixel va in pezzi: 4x4 frammenti della sua texture che volano via girando.
func _shatter(p: Vector2) -> void:
	var ht: Texture2D = tex["hero"]
	var cs := ht.get_width() / 4.0
	for y in 4:
		for x in 4:
			var off := Vector2((x - 1.5) * 0.31, (1.5 - y) * 0.31)
			var vel := off.normalized() * randf_range(5.0, 11.0) + Vector2(randf_range(-2.0, 3.0), randf_range(3.0, 8.0))
			_shards.append([p + off, vel, rot, randf_range(-12.0, 12.0), Rect2(x * cs, y * cs, cs, cs), randf_range(0.8, 1.1)])


static func _hue(c: Color, shift: float) -> Color:
	return Color.from_hsv(fposmod(c.h + shift, 1.0), c.s, c.v)


func _w(x: float, y: float) -> Vector2:
	return Vector2(x * TS, -y * TS)


# --- Mondo -------------------------------------------------------------------------------------------------
func _view_cols() -> Vector2i:
	var c0 := int(floor(cam.x)) - 3
	return Vector2i(c0, c0 + 38)


func _draw_floor() -> void:
	if sim == null:
		return
	var v := _view_cols()
	floor_node.draw_rect(Rect2(v.x * TS, 0, (v.y - v.x) * TS, 800), Color.WHITE)


func _draw_ceil(node: Node2D) -> void:
	if sim == null:
		return
	var v := _view_cols()
	var c := v.x
	while c < v.y:
		var ce := lv.ceil_at(float(c) + 0.5)
		if ce > 1e8:
			c += 1
			continue
		var c1 := c
		while c1 < v.y and lv.ceil_at(float(c1) + 0.5) == ce:
			c1 += 1
		node.draw_rect(Rect2(c * TS, -(ce + 1) * TS - 800, (c1 - c) * TS, 800), Color.WHITE)
		c = c1


## Bolle, monete, portali, traguardo, onde a terra e scritte: le cose che cambiano.
func _draw_dyn() -> void:
	var __t := Time.get_ticks_usec()
	_draw_dyn_body()
	_pt("_draw_dyn", __t)


func _draw_dyn_body() -> void:
	if sim == null:
		return
	var pulse := beat_pulse()
	var v := _view_cols()
	# onde degli atterraggi a tempo: due lame di luce che corrono via dai piedi
	for wv in _waves:
		var k: float = 1.0 - float(wv[2]) / 0.5
		var spread := (0.4 + k * 5.0) * TS
		var wy := -float(wv[1]) * TS
		var wc := Color(def["accent"], 0.9 * (1.0 - k))
		var wl := 3.0 * TS * (1.0 - k) + 8.0
		var wx := float(wv[0]) * TS
		var hh := floorf(6.0 * (1.0 - k)) + 2.0
		dyn.draw_rect(Rect2(wx - spread - wl, wy - hh * 0.5, wl, hh), wc)
		dyn.draw_rect(Rect2(wx + spread, wy - hh * 0.5, wl, hh), wc)
	for p in lv.portals:
		var px: float = p["x"]
		if px >= v.x and px <= v.y:
			_draw_portal(p, pulse)
	# bolle: anello tratteggiato che gira a tempo + cuore
	var acc: Color = def["accent"]
	for ob in _orbs:
		var c: int = ob.x
		var r: int = ob.y
		if c < v.x or c >= v.y:
			continue
		if true:
			var used := sim.used.has(ob)
			var ctr := _w(c + 0.5, r + 0.5)
			var a := 0.35 if used else 1.0
			var rr := TS * (0.72 + 0.1 * pulse)
			var turn := _beat_t * 2.5
			for k in 8:
				var a0 := turn + k * TAU / 8.0
				dyn.draw_arc(ctr, rr, a0, a0 + TAU / 16.0, 6, Color(acc, a), 3.0)
			var sz := TS * (1.0 + 0.14 * pulse)
			dyn.draw_texture_rect(tex["orb"], Rect2(ctr - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), false, Color(1, 1, 1, a))
	# monete
	var got: Array = G.lp(def["id"])["coins"]
	for i in lv.coins.size():
		if sim.got[i]:
			continue
		var cc: Vector2i = lv.coins[i]
		if cc.x < v.x or cc.x > v.y:
			continue
		var bob := sin(_beat_t * 3.0 + i) * 0.12
		var spin := absf(cos(_beat_t * 2.5 + i))
		var ctr := _w(cc.x + 0.5, cc.y + 0.5 + bob)
		var sz := TS * 1.15
		dyn.draw_texture_rect(tex["coin_old" if got[i] and not demo else "coin"], Rect2(ctr - Vector2(sz * maxf(spin, 0.15), sz) * 0.5, Vector2(sz * maxf(spin, 0.15), sz)), false)
	# traguardo: porta a scacchi al neon
	var ex := lv.end_x - 0.5
	if ex > v.x - 4 and ex < v.y:
		for r in 10:
			for k in 2:
				var col := Color.WHITE if (r + k) % 2 == 0 else Color("1d1530")
				dyn.draw_rect(Rect2(_w(ex + k * 0.5, r + 1), Vector2(TS * 0.5, TS)), col)
		dyn.draw_rect(Rect2(_w(ex - 0.1, 10), Vector2(TS * 1.2, TS * 10)), Color(def["neon"]), false, 3.0)
		dyn.draw_string_outline(font, _w(ex - 2.5, 10.6), "TRAGUARDO", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 8, Color("1d1530"))
		dyn.draw_string(font, _w(ex - 2.5, 10.6), "TRAGUARDO", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color.WHITE)
	for cp in checkpoints:
		var cpos := _w(cp.x, cp.y + 0.42)
		dyn.draw_colored_polygon(PackedVector2Array([cpos + Vector2(0, -12), cpos + Vector2(10, 0), cpos + Vector2(0, 12), cpos + Vector2(-10, 0)]), Color("3df0b8", 0.85))
	if not demo and attempts > 0:
		var txt := "Pratica" if practice else "Tentativo %d" % attempts
		var tp := _w(4.0, 6.5)
		dyn.draw_string_outline(font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, 10, Color("1d1530"))
		dyn.draw_string(font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color.WHITE)


func _portal_col(p: Dictionary) -> Color:
	var px: float = p["x"] - 0.5
	var col := Color("ffb04d") if p["mode"] == "razzo" else Color("3df0b8")
	if int(p["grav"]) < 0:
		col = Color("fff14d")
	elif p["mode"] == "cube" and int(p["grav"]) > 0 and lv.section_at(px - 1.0)["grav"] < 0:
		col = Color("5ad1ff")
	return col


func _portal_top(p: Dictionary) -> float:
	var px: float = p["x"] - 0.5
	return 8.0 if lv.ceil_at(px + 1.0) < 1e8 or lv.ceil_at(px - 1.0) < 1e8 else 6.0


## Portale: ellisse al neon con gli anelli tratteggiati che girano e il nome sopra.
func _draw_portal(p: Dictionary, pulse: float) -> void:
	var px: float = p["x"] - 0.5
	var top_r := _portal_top(p)
	var col := _portal_col(p)
	var ctr := _w(px + 0.5, top_r * 0.5)
	var ry := top_r * TS * 0.5
	var rx := TS * 0.55
	dyn.draw_colored_polygon(_ellipse(ctr, rx, ry, 0.0, 40), Color(col, 0.22 + 0.1 * pulse))
	for k in 3:
		var f := 1.0 - k * 0.22
		var turn := _beat_t * (2.0 + k) * (1.0 if k % 2 == 0 else -1.0)
		var pts := _ellipse(ctr, rx * f, ry * f, turn, 48)
		for j in 48:
			if sin(j * TAU / 48.0 * 4.0 + turn * 3.0) > 0.0:
				dyn.draw_line(pts[j], pts[j + 1], Color(col.lightened(0.3 * k), 0.9 - k * 0.2), 4.0 - k)
	dyn.draw_polyline(_ellipse(ctr, rx + 3.0, ry + 3.0, 0.0, 48), col.darkened(0.45), 5.0)
	var label := "RAZZO" if p["mode"] == "razzo" else ("GIU'" if col == Color("5ad1ff") else "CUBO")
	if int(p["grav"]) < 0:
		label = "SU!"
	var ic := _w(px + 0.5, top_r + 0.9)
	dyn.draw_string_outline(font, ic + Vector2(-60, 0), label, HORIZONTAL_ALIGNMENT_CENTER, 120, 16, 6, col.darkened(0.6))
	dyn.draw_string(font, ic + Vector2(-60, 0), label, HORIZONTAL_ALIGNMENT_CENTER, 120, 16, Color.WHITE)


func _ellipse(c: Vector2, rx: float, ry: float, ph: float, n: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for j in n + 1:
		var a := ph + j * TAU / n
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


## Luci additive: aloni del pixel, bolle, monete, portali, scintille delle particelle.
func _draw_glow() -> void:
	var __t := Time.get_ticks_usec()
	_draw_glow_body()
	_pt("_draw_glow", __t)


func _draw_glow_body() -> void:
	if sim == null:
		return
	var pulse := beat_pulse()
	var v := _view_cols()
	var sk := G.skin_def()
	if state != "dead":
		var hp := hero_pos()
		var hc := _w(hp.x, hp.y + Sim.HW)
		var hs := 120.0 + 30.0 * pulse
		glow_front.draw_texture_rect(_dot, Rect2(hc - Vector2(hs, hs) * 0.5, Vector2(hs, hs)), false, Color(sk["a"], 0.35 + 0.25 * pulse))
	var acc: Color = def["accent"]
	for ob in _orbs:
		if ob.x < v.x or ob.x >= v.y:
			continue
		var ctr := _w(ob.x + 0.5, ob.y + 0.5)
		var gs := TS * (2.6 + 0.6 * pulse)
		glow_front.draw_texture_rect(_dot, Rect2(ctr - Vector2(gs, gs) * 0.5, Vector2(gs, gs)), false, Color(acc, 0.45 if not sim.used.has(ob) else 0.12))
	for i in lv.coins.size():
		if sim.got[i]:
			continue
		var cc: Vector2i = lv.coins[i]
		if cc.x < v.x or cc.x > v.y:
			continue
		var ctr := _w(cc.x + 0.5, cc.y + 0.5 + sin(_beat_t * 3.0 + i) * 0.12)
		var gs := TS * (2.8 + 0.5 * pulse)
		glow_front.draw_texture_rect(_dot, Rect2(ctr - Vector2(gs, gs) * 0.5, Vector2(gs, gs)), false, Color(1, 0.8, 0.3, 0.5))
		var tw := maxf(0.0, sin(_beat_t * 4.0 + i * 2.0))
		glow_front.draw_line(ctr + Vector2(-16 * tw, -10), ctr + Vector2(16 * tw, -10), Color(1, 1, 0.8, tw), 2.0)
		glow_front.draw_line(ctr + Vector2(0, -10 - 16 * tw), ctr + Vector2(0, -10 + 16 * tw), Color(1, 1, 0.8, tw), 2.0)
	for p in lv.portals:
		var px: float = p["x"]
		if px < v.x or px > v.y:
			continue
		var top_r := _portal_top(p)
		var ctr := _w(px, top_r * 0.5)
		var size := Vector2(TS * 3.4, top_r * TS * 1.5)
		glow_front.draw_texture_rect(_dot, Rect2(ctr - size * 0.5, size), false, Color(_portal_col(p), 0.5 + 0.3 * pulse))
	var ex := lv.end_x - 0.5
	if ex > v.x - 4 and ex < v.y:
		var ctr := _w(ex + 0.5, 5.0)
		glow_front.draw_texture_rect(_dot, Rect2(ctr - Vector2(TS * 3, TS * 7), Vector2(TS * 6, TS * 14)), false, Color(def["neon"], 0.4 + 0.3 * pulse))
	for q in _particles:
		var k: float = q[2] / q[3]
		var col: Color = q[4]
		if q[5] < 0.0:
			var rr := (1.0 - k) * 2.2 * TS
			glow_front.draw_arc(_w(q[0].x, q[0].y), rr, 0, TAU, 32, Color(col, k * 0.6), 10.0)
		else:
			var gs: float = q[5] * 4.0 * (0.5 + 0.5 * k)
			glow_front.draw_texture_rect(_dot, Rect2(_w(q[0].x, q[0].y) - Vector2(gs, gs) * 0.5, Vector2(gs, gs)), false, Color(col, 0.55 * k))


## Il pixel, le particelle solide, i pezzi alla morte e le scritte che salgono.
func _draw_top() -> void:
	var __t := Time.get_ticks_usec()
	_draw_top_body()
	_pt("_draw_top", __t)


func _draw_top_body() -> void:
	if sim == null:
		return
	_draw_hero()
	for q in _particles:
		var k: float = q[2] / q[3]
		var col: Color = q[4]
		if q[5] < 0.0:
			var rr := (1.0 - k) * 2.2 * TS
			top.draw_arc(_w(q[0].x, q[0].y), rr, 0, TAU, 32, Color(col, k), 3.0)
		else:
			var s: float = q[5] * (0.5 + 0.5 * k)
			top.draw_rect(Rect2(_w(q[0].x, q[0].y) - Vector2(s, s) * 0.5, Vector2(s, s)), Color(col.lightened(0.2), minf(1.0, k * 1.5)))
	var ht: Texture2D = tex["hero"]
	for sh in _shards:
		var a := clampf(float(sh[5]) * 1.5, 0.0, 1.0)
		top.draw_set_transform(_w(sh[0].x, sh[0].y), sh[2], Vector2.ONE)
		top.draw_texture_rect_region(ht, Rect2(-5, -5, 10, 10), sh[4], Color(1, 1, 1, a))
	top.draw_set_transform(Vector2.ZERO)
	for p in _pops:
		var pp := _w(p[0].x, p[0].y)
		var sc := 1.0 + 0.4 * maxf(0.0, float(p[2]) - 0.8) * 5.0
		top.draw_set_transform(pp, 0.0, Vector2(sc, sc))
		top.draw_string_outline(font, Vector2.ZERO, p[1], HORIZONTAL_ALIGNMENT_CENTER, -1, 24, 6, Color("1d1530", p[2]))
		top.draw_string(font, Vector2.ZERO, p[1], HORIZONTAL_ALIGNMENT_CENTER, -1, 24, Color(p[3], p[2]))
	top.draw_set_transform(Vector2.ZERO)


func _draw_hero() -> void:
	if state == "dead":
		return
	var hp := hero_pos()
	var center := _w(hp.x, hp.y + Sim.HW)
	var a := clampf(_acc / Sim.DT, 0.0, 1.0)
	var r := lerp_angle(_rot_prev, rot, a)
	if sim.mode == "razzo":
		var flip := 1.0 if sim.grav > 0 else -1.0
		top.draw_set_transform(center, r, Vector2(1, flip))
		var fl := 10.0 + 10.0 * (1.0 if _input_now() else 0.3) + randf() * 6.0
		top.draw_colored_polygon(PackedVector2Array([Vector2(-24, 2), Vector2(-26 - fl * 1.6, 8), Vector2(-24, 14)]), Color("ff7a1f"))
		top.draw_colored_polygon(PackedVector2Array([Vector2(-24, 5), Vector2(-25 - fl, 8), Vector2(-24, 11)]), Color("fff2a8"))
		top.draw_texture_rect(tex["hero"], Rect2(Vector2(-12, -26), Vector2(22, 22)), false)
		top.draw_texture_rect(tex["rocket"], Rect2(Vector2(-28, -16), Vector2(56, 35)), false)
		top.draw_set_transform(Vector2.ZERO)
		return
	top.draw_set_transform(center, r, squash)
	top.draw_texture_rect(tex["hero"], Rect2(Vector2(-20, -20), Vector2(40, 40)), false)
	top.draw_set_transform(Vector2.ZERO)


func _input_now() -> bool:
	return sim != null and sim.held


# --- Effetti a schermo -----------------------------------------------------------------------------------------
func _draw_fx() -> void:
	var __t := Time.get_ticks_usec()
	_draw_fx_body()
	_pt("_draw_fx", __t)


func _draw_fx_body() -> void:
	var amt := 0.0
	if sim != null and state == "play":
		amt = maxf(drop_amt * 0.55, 1.0 if sim.mode == "razzo" else 0.0)
	if amt > 0.02:
		for l in _lines:
			fx.draw_rect(Rect2(l[0], l[1], l[2], 2.0), Color(1, 1, 1, 0.13 * amt))
	if flash > 0.0:
		fx.draw_rect(Rect2(0, 0, 960, 540), Color(flash_col, flash * 0.6))
