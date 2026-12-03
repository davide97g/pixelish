extends SceneTree
## Il bot prova tutti i livelli senza grafica: dice se arriva in fondo, dove muore e quante monete prende.
## godot --headless --path . --script tools/validate.gd [-- level=pop]

func _init() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("level="):
			only = a.substr(6)
	var bpms := {"pop": 128.0, "gelato": 140.0, "turbo": 160.0}
	for id in ["pop", "gelato", "turbo"]:
		if only != "" and id != only:
			continue
		var lv := Levels.build(id)
		var sim := Sim.new()
		sim.setup(lv, bpms[id])
		sim.double_jump = false
		var bot := Bot.new()
		for a in OS.get_cmdline_user_args():
			if a.begins_with("horizon="):
				bot.HORIZON = float(a.substr(8))
		var steps := 0
		var holds := 0
		var t0 := Time.get_ticks_msec()
		var maxn := 0
		var hist: Array = []
		var toggles := PackedStringArray()
		var last_hold := false
		while not sim.dead and not sim.done and steps < 240 * 200:
			if steps % Bot.K == 0:
				bot.decide(sim)
				maxn = maxi(maxn, bot.nodes)
			if bot.hold != last_hold:
				toggles.append(str(steps))
				last_hold = bot.hold
			sim.step(bot.hold)
			if steps % 8 == 0:
				hist.append(Vector2(sim.x, sim.y))
			if bot.hold:
				holds += 1
			steps += 1
		var where := "x=%.1f (battuta %d col %d) y=%.2f" % [sim.x, int(sim.x) / 16, int(sim.x) % 16, sim.y]
		if sim.dead:
			_dump(lv, sim, hist)
		elif "record" in OS.get_cmdline_user_args():
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/demo"))
			var f := FileAccess.open("res://assets/demo/%s.txt" % id, FileAccess.WRITE)
			f.store_string(",".join(toggles))
			f.close()
		print("%s: %s  %s  monete %s  t=%.1fs  nodi max %d  (%d ms)" % [id, "FINITO" if sim.done else "MORTO", where, str(sim.got), sim.t, maxn, Time.get_ticks_msec() - t0])
	quit()


func _dump(lv, sim, hist: Array) -> void:
	var cx := int(sim.x)
	var lines := []
	for r in range(9, -1, -1):
		var line := ""
		for c in range(cx - 20, cx + 6):
			var ch: String = lv.cell(c, r)
			if ch == "":
				ch = "."
			for h in hist.slice(-90):
				if int(h.x) == c and int(h.y + 0.42) == r:
					ch = "*" if ch == "." else ch.to_upper()
			if c == cx and int(sim.y + 0.42) == r:
				ch = "X"
			line += ch
		lines.append("%2d %s" % [r, line])
	print("\n".join(lines))
