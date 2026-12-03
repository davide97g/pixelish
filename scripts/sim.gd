class_name Sim
extends RefCounted
## Fisica deterministica del pixel, a 240 passi al secondo. La usano il gioco e il bot (che la clona per
## provare le mosse in anticipo). Unità: una casella = 1, y verso l'alto, il pavimento è y = 0.

const DT := 1.0 / 240.0
const W := 0.84          # lato del pixel (scatola delle collisioni con i blocchi)
const HW := W * 0.5
const SNAP := 0.32       # quanto si può "affondare" in un blocco e salirci comunque sopra
const JUMP_H := 2.15     # altezza del salto in caselle

var lv: Levels.Level
# costanti dal bpm
var vx := 10.0
var g := 80.0
var v0 := 18.0
var pad_v := 26.0
var r_acc := 40.0
var r_vmax := 10.0
var fall_max := 30.0

# stato
var x := 0.0
var y := 0.0
var vy := 0.0
var t := 0.0
var grav := 1
var mode := "cube"
var grounded := true
var held := false
var air_jump := true     # doppio salto: uno per volo, si ricarica a terra
var double_jump := true  # spento per bot e replay (registrati senza)
var buf := 0.0           # pressione appena fatta: le bolle la accettano per poco
var dead := false
var done := false
var pi := 0              # prossimo portale
var used := {}           # bolle e molle già usate (Vector2i -> true)
var got := [false, false, false]
var events: Array = []   # per effetti e suoni: [nome, posizione]
var record := true       # il bot spegne gli eventi nelle prove


func setup(level: Levels.Level, bpm: float) -> void:
	lv = level
	var beat := 60.0 / bpm
	vx = 4.0 / beat                      # 4 colonne per movimento
	g = 8.0 * JUMP_H / (beat * beat)     # un salto dura esattamente un movimento
	v0 = 4.0 * JUMP_H / beat
	pad_v = v0 * 1.45
	r_vmax = v0 * 0.52
	r_acc = g * 0.62
	fall_max = v0 * 1.7


func clone() -> Sim:
	var s := Sim.new()
	s.lv = lv
	s.vx = vx; s.g = g; s.v0 = v0; s.pad_v = pad_v; s.r_acc = r_acc; s.r_vmax = r_vmax; s.fall_max = fall_max
	s.x = x; s.y = y; s.vy = vy; s.t = t; s.grav = grav; s.mode = mode; s.grounded = grounded
	s.held = held; s.buf = buf; s.air_jump = air_jump; s.double_jump = double_jump; s.dead = dead; s.done = done; s.pi = pi
	s.used = used.duplicate()
	s.got = got.duplicate()
	return s


func _ev(name: String, at := Vector2.INF) -> void:
	if record:
		events.append([name, Vector2(x, y + HW) if at == Vector2.INF else at])


func step(hold: bool) -> void:
	if dead or done:
		return
	var pressed := hold and not held
	held = hold
	buf = 0.12 if pressed else maxf(0.0, buf - DT)
	t += DT
	x += vx * DT

	while pi < lv.portals.size() and x >= float(lv.portals[pi]["x"]):
		var p: Dictionary = lv.portals[pi]
		if p["mode"] != mode:
			mode = p["mode"]
			_ev("portal_" + mode)
			if mode == "razzo":
				vy *= 0.4
		if int(p["grav"]) != grav:
			grav = int(p["grav"])
			grounded = false
			vy *= 0.5
			_ev("gravity")
		pi += 1

	if mode == "cube":
		if grounded and (hold or buf > 0.0):  # premuto poco prima di atterrare: salta appena tocca
			vy = v0 * grav
			grounded = false
			buf = 0.0
			_ev("jump")
		vy -= g * grav * DT
		vy = clampf(vy, -fall_max, fall_max)
	else:
		vy += r_acc * grav * (1.0 if hold else -1.0) * DT
		vy = clampf(vy, -r_vmax, r_vmax)
	y += vy * DT

	var was_grounded := grounded
	grounded = false
	var ceil := lv.ceil_at(x)
	if y < 0.0:
		y = 0.0
		if vy < 0.0:
			vy = 0.0
		if grav > 0:
			grounded = true
	if y + W > ceil:
		y = ceil - W
		if vy > 0.0:
			vy = 0.0
		if grav < 0:
			grounded = true

	_blocks()
	if dead:
		return
	if mode == "razzo":
		grounded = false
	elif grounded and not was_grounded:
		_ev("land")
	if grounded:
		air_jump = true
	_triggers()
	# doppio salto: premuto in aria (se una bolla non l'ha già preso)
	if mode == "cube" and pressed and buf > 0.0 and double_jump and not grounded and air_jump and not dead and not _orb_near():
		air_jump = false
		vy = v0 * grav
		buf = 0.0
		_ev("jump2")
	if y > 40.0 or y < -4.0:
		_die()
	if x >= lv.end_x and not dead:
		done = true
		_ev("done")


func _blocks() -> void:
	var c0 := int(floor(x - HW))
	var c1 := int(floor(x + HW))
	var r0 := int(floor(y)) - 1
	var r1 := int(floor(y + W)) + 1
	for c in range(c0, c1 + 1):
		for r in range(r0, r1 + 1):
			if lv.cells.get(Vector2i(c, r), "") != "#":
				continue
			# sovrapposizione con la scatola
			if x + HW <= c or x - HW >= c + 1 or y + W <= r or y >= r + 1:
				continue
			var top := float(r + 1)
			var bot := float(r)
			if y >= top - SNAP and vy <= 0.5:
				y = top
				vy = maxf(vy, 0.0)
				if grav > 0:
					grounded = true
			elif y + W <= bot + SNAP and vy >= -0.5:
				y = bot - W
				vy = minf(vy, 0.0)
				if grav < 0:
					grounded = true
			else:
				_die()
				return


## Una bolla appena davanti: la pressione resta per lei (vince sul doppio salto).
func _orb_near() -> bool:
	for c in range(int(floor(x)) - 1, int(floor(x)) + 3):
		for r in range(int(floor(y)) - 2, int(floor(y + W)) + 2):
			var k := Vector2i(c, r)
			if lv.cells.get(k, "") == "o" and not used.has(k):
				return true
	return false


func _triggers() -> void:
	# scatola interna per le punte (più piccola: le punte perdonano)
	var ix0 := x - 0.3
	var ix1 := x + 0.3
	var iy0 := y + 0.12
	var iy1 := y + W - 0.12
	var c0 := int(floor(x - HW)) - 1
	var c1 := int(floor(x + HW)) + 1
	var r0 := int(floor(y)) - 1
	var r1 := int(floor(y + W)) + 1
	for c in range(c0, c1 + 1):
		for r in range(r0, r1 + 1):
			var k := Vector2i(c, r)
			var ch: String = lv.cells.get(k, "")
			if ch == "" or ch == "#":
				continue
			match ch:
				"^":
					if _hit(ix0, ix1, iy0, iy1, c + 0.32, c + 0.68, r + 0.0, r + 0.55):
						_die()
						return
				"v":
					if _hit(ix0, ix1, iy0, iy1, c + 0.32, c + 0.68, r + 0.45, r + 1.0):
						_die()
						return
				"o":
					if mode == "cube" and buf > 0.0 and not used.has(k) and _hit(x - HW, x + HW, y, y + W, c - 0.05, c + 1.05, r - 0.1, r + 1.1):
						used[k] = true
						vy = v0 * grav
						grounded = false
						buf = 0.0
						_ev("orb", Vector2(c + 0.5, r + 0.5))
				"_":
					if not used.has(k) and _hit(x - HW, x + HW, y, y + W, c + 0.1, c + 0.9, r + 0.0, r + 0.3):
						used[k] = true
						vy = pad_v
						grounded = false
						_ev("pad", Vector2(c + 0.5, r + 0.1))
				"=":
					if not used.has(k) and _hit(x - HW, x + HW, y, y + W, c + 0.1, c + 0.9, r + 0.7, r + 1.0):
						used[k] = true
						vy = -pad_v
						grounded = false
						_ev("pad", Vector2(c + 0.5, r + 0.9))
	for i in lv.coins.size():
		if got[i]:
			continue
		var cc: Vector2i = lv.coins[i]
		if _hit(x - HW, x + HW, y, y + W, cc.x + 0.1, cc.x + 0.9, cc.y + 0.1, cc.y + 0.9):
			got[i] = true
			_ev("coin", Vector2(cc.x + 0.5, cc.y + 0.5))


static func _hit(ax0: float, ax1: float, ay0: float, ay1: float, bx0: float, bx1: float, by0: float, by1: float) -> bool:
	return ax0 < bx1 and ax1 > bx0 and ay0 < by1 and ay1 > by0


func _die() -> void:
	if dead:
		return
	dead = true
	_ev("die")


func progress() -> float:
	return clampf(x / lv.end_x, 0.0, 1.0)
