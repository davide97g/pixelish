extends Node
## Collega gioco, interfaccia, input, classifica e prove automatiche (bot, catture).

var game: Game
var ui: UI
var _mouse := false
var _touches := {}
var quit_after := -1.0
var _clock := 0.0
var _shot_done := false
var _last_score := 0


func _ready() -> void:
	_setup_input()
	game = Game.new()
	add_child(game)
	if G.nick == "":
		G.nick = Scores.stored_nick()  # scelto in un altro gioco della serie
	ui = UI.new()
	ui.game = game
	add_child(ui)
	ui.play_pressed.connect(_play)
	ui.level_changed.connect(func(_i): _title())
	ui.resume_pressed.connect(func(): _pause(false))
	ui.pause_pressed.connect(func(): _pause(not game.paused))
	ui.restart_pressed.connect(_restart)
	ui.practice_toggled.connect(_toggle_practice)
	ui.menu_pressed.connect(_title)
	ui.next_pressed.connect(func():
		G.level_idx = mini(G.level_idx + 1, G.LEVELS.size() - 1)
		G.save()
		_play(false))
	ui.checkpoint.connect(func(add): game.add_checkpoint() if add else game.remove_checkpoint())
	game.died.connect(_on_died)
	game.completed.connect(_on_completed)
	_last_score = G.total_score()

	quit_after = G.arg_f("quit-after", -1.0)
	if G.fast:
		Engine.time_scale = G.arg_f("speed", 4.0)
	if G.args.has("bot") or G.args.has("start"):
		_play(G.args.has("practice"))
	elif G.args.has("ui"):
		_title()
		ui.show_screen(str(G.args["ui"]))
	else:
		_title()


func _setup_input() -> void:
	var map := {
		"jump": [KEY_SPACE, KEY_UP, KEY_W, JOY_BUTTON_A],
		"pause": [KEY_ESCAPE, KEY_P, JOY_BUTTON_START],
		"restart": [KEY_R],
		"cp_add": [KEY_Z],
		"cp_del": [KEY_X],
		"mute": [KEY_M],
		"left": [KEY_LEFT, KEY_A],
		"right": [KEY_RIGHT, KEY_D],
	}
	for a in map:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
		for k in map[a]:
			if a == "jump" and k == JOY_BUTTON_A or a == "pause" and k == JOY_BUTTON_START:
				var j := InputEventJoypadButton.new()
				j.button_index = k
				InputMap.action_add_event(a, j)
			else:
				var e := InputEventKey.new()
				e.physical_keycode = k
				InputMap.action_add_event(a, e)


func _title() -> void:
	game.set_paused(false)
	game.start(G.level_idx, true)
	var l: Dictionary = G.LEVELS[G.level_idx]
	Music.load_level(l["id"], l["bpm"])
	Music.set_muffled(false)
	Music.set_master(1.0)
	Music.set_mix(2)
	Music.play_from(0.0)
	ui.show_screen("title")


func _play(practice: bool) -> void:
	game.set_paused(false)
	_mouse = false
	_touches.clear()
	game.start(G.level_idx, false, practice)
	ui.show_screen("hud")


func _restart() -> void:
	game.set_paused(false)
	game.checkpoints.clear()
	game.start(G.level_idx, false, game.practice)
	ui.show_screen("hud")


func _toggle_practice() -> void:
	game.set_paused(false)
	game.start(G.level_idx, false, not game.practice)
	ui.show_screen("hud")


func _pause(on: bool) -> void:
	if game.demo or game.state == "done":
		return
	game.set_paused(on)
	ui.show_screen("pause" if on else "hud")


func _on_died(pct: int, new_best: bool) -> void:
	if G.bot:
		print("bot: morto al %d%% (x=%.1f, battuta %d)" % [pct, game.sim.x, int(game.sim.x) / 16])
		return
	if new_best and pct > 0:
		ui.show_popup("Nuovo record! %d%%" % pct, Color("fff36b"))
	else:
		ui.show_popup("%d%%" % pct)
	_submit()


func _on_completed() -> void:
	if G.bot:
		print("bot: livello completato (monete %s, tentativi %d)" % [str(game.sim.got), game.attempts])
	_submit()
	await get_tree().create_timer(1.6 / Engine.time_scale).timeout
	if game.state == "done" and not game.demo:
		ui.show_done(game.attempts, game.jumps, game.sim.got, game.practice)


func _submit() -> void:
	var s := G.total_score()
	if s > _last_score:
		_last_score = s
		Scores.submit(s, G.levels_done(), G.total_coins(), ui)


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_mouse = e.pressed
	elif e is InputEventScreenTouch:
		if e.pressed:
			_touches[e.index] = true
		else:
			_touches.erase(e.index)
	if e.is_action_pressed("pause"):
		if ui.screen == "hud":
			_pause(true)
		elif ui.screen == "pause":
			_pause(false)
		elif ui.screen == "options":
			ui.show_screen("title")
	elif e.is_action_pressed("restart") and ui.screen in ["hud", "pause", "done"]:
		_restart()
	elif e.is_action_pressed("cp_add") and ui.screen == "hud" and game.practice:
		game.add_checkpoint()
	elif e.is_action_pressed("cp_del") and ui.screen == "hud" and game.practice:
		game.remove_checkpoint()
	elif e.is_action_pressed("mute"):
		ui.toggle_mute()
	elif ui.screen == "title" and e.is_action_pressed("left"):
		ui._shift_level(-1)
	elif ui.screen == "title" and e.is_action_pressed("right"):
		ui._shift_level(1)


var _perf := [0.0, 0.0, 0, 0.0]  # somma ms, max ms, fotogrammi, tempo


func _process(delta: float) -> void:
	if G.args.has("perf"):
		var ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		_perf[0] += ms
		_perf[1] = maxf(_perf[1], ms)
		_perf[2] += 1
		_perf[3] += delta
		if _perf[3] >= 3.0:
			var parts := []
			for k in game.prof:
				parts.append("%s %.2f" % [k, game.prof[k] / 1000.0 / _perf[2]])
			game.prof.clear()
			print("perf ms/frame: ", ", ".join(parts))
			print("perf: cpu media %.2f ms, max %.2f ms, %d fps, oggetti %d" % [_perf[0] / _perf[2], _perf[1], int(_perf[2] / _perf[3]), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)])
			_perf = [0.0, 0.0, 0, 0.0]
	var playing := ui.screen == "hud" and not game.paused
	game.hold = playing and (Input.is_action_pressed("jump") or _mouse or _touches.size() > 0)
	_clock += delta
	if G.args.has("shot") and not _shot_done and _clock >= G.arg_f("shot-at", 3.0):
		_shot_done = true
		_shot(str(G.args["shot"]))
	if quit_after > 0.0 and _clock >= quit_after:
		quit_after = -1.0
		if G.bot:
			print("bot: fine prova al %d%% (tentativi %d)" % [game.progress_pct(), game.attempts])
		done()


func _shot(rel: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	save_png(img, rel)
	await get_tree().create_timer(0.5).timeout
	done()


## Salva un'immagine. Sul web (Chrome senza finestra) la manda al server delle catture, che la scrive nel
## progetto: niente finestre sullo schermo di nessuno. Il percorso è relativo alla cartella del progetto.
func save_png(img: Image, rel: String) -> void:
	if OS.has_feature("web"):
		var b64 := Marshalls.raw_to_base64(img.save_png_to_buffer())
		JavaScriptBridge.eval("""fetch('/save?path=%s', {method: 'POST', body: Uint8Array.from(atob('%s'), c => c.charCodeAt(0))})""" % [rel.uri_encode(), b64], true)
		return
	var abs_path := rel if rel.is_absolute_path() else ProjectSettings.globalize_path("res://" + rel)
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	img.save_png(abs_path)


func done() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("fetch('/done', {method: 'POST'})", true)
	else:
		get_tree().quit(0)
