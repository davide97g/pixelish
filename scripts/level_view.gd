class_name LevelView
extends Node2D
## La parte ferma del livello (blocchi, soffitti, punte, molle) costruita una volta sola come sprite di un
## atlante: niente cicli per fotogramma, Godot li raggruppa in pochi draw call e scarta quelli fuori schermo.
## I bagliori additivi stanno in un nodo a parte (glow), dietro. Il battito arriva dagli uniform globali.

const TS := 32.0

static var _cache := {}   # id livello -> atlante

var glow: Node2D
var _mat_world: ShaderMaterial
var _mat_glow: ShaderMaterial


func _init() -> void:
	_mat_world = ShaderMaterial.new()
	_mat_world.shader = load("res://shaders/world.gdshader")
	_mat_glow = ShaderMaterial.new()
	_mat_glow.shader = load("res://shaders/glow.gdshader")
	material = _mat_world
	glow = Node2D.new()
	glow.material = _mat_glow


static func atlas_for(def: Dictionary) -> Dictionary:
	var id: String = def["id"]
	if not _cache.has(id):
		_cache[id] = Art.level_atlas(def["block"], def["spike"], def["accent"])
	return _cache[id]


func build(lv: Levels.Level, def: Dictionary) -> void:
	for c in get_children():
		c.queue_free()
	for c in glow.get_children():
		c.queue_free()
	var at := atlas_for(def)
	var solid := {}   # celle piene (blocchi + riga del soffitto)
	for k in lv.cells:
		if lv.cells[k] == "#":
			solid[k] = true
	for c in lv.ceil_cols.size():
		var ce := lv.ceil_cols[c]
		if ce < 1e8:
			solid[Vector2i(c, int(ce))] = true
	var turbo: bool = def["id"] == "turbo"
	var sc := TS / float(Art.TILE)
	var gsc := TS * 2.0 / float(Art.GT)
	for k in solid:
		var cell: Vector2i = k
		var m := 0
		if solid.has(cell + Vector2i(0, 1)):
			m |= 1
		if solid.has(cell + Vector2i(1, 0)):
			m |= 2
		if solid.has(cell + Vector2i(0, -1)):
			m |= 4
		if solid.has(cell + Vector2i(-1, 0)):
			m |= 8
		var tint := Color.WHITE
		if turbo:
			tint = Color.from_hsv(fposmod(cell.x * 0.012 + cell.y * 0.03, 1.0), 0.35, 1.0)
		var pos := Vector2(cell.x * TS, -(cell.y + 1) * TS)
		_sprite(self, at["tex"], at["rect"]["b%d" % m], pos, sc, tint)
		if m != 15:
			_sprite(glow, at["glow"], at["grect"]["b%d" % m], pos - Vector2(TS, TS) * 0.5, gsc, tint)
	for k in lv.cells:
		var ch: String = lv.cells[k]
		var cell: Vector2i = k
		var pos := Vector2(cell.x * TS, -(cell.y + 1) * TS)
		match ch:
			"^", "v":
				var s := _sprite(self, at["tex"], at["rect"]["spike"], pos, sc, Color.WHITE)
				var g := _sprite(glow, at["glow"], at["grect"]["spike"], pos - Vector2(TS, TS) * 0.5, gsc, Color(1, 1, 1, 0.8))
				if ch == "v":
					s.flip_v = true
					g.flip_v = true
			"_", "=":
				var s := _sprite(self, at["tex"], at["rect"]["pad"], pos, sc, Color.WHITE)
				var g := _sprite(glow, at["glow"], at["grect"]["pad"], pos - Vector2(TS, TS) * 0.5, gsc, Color.WHITE)
				if ch == "=":
					s.flip_v = true
					g.flip_v = true


func _sprite(parent: Node2D, tex: Texture2D, region: Rect2, pos: Vector2, s: float, tint: Color) -> Sprite2D:
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.region_enabled = true
	sp.region_rect = region
	sp.centered = false
	sp.position = pos
	sp.scale = Vector2(s, s)
	sp.modulate = tint
	sp.use_parent_material = true
	parent.add_child(sp)
	return sp
