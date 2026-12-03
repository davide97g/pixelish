extends Node
## Stato globale: parametri da riga di comando / URL, salvataggio (user://), livelli e skin. Autoload "G".

const SAVE_PATH := "user://pixelish.save"

# --- Livelli (geometria in scripts/levels.gd, musica in tools/music.py) --------------------------------------
const LEVELS := [
	{"id": "pop", "name": "Pixel Pop", "bpm": 128.0, "diff": "Facile", "stars": 1,
		"sky": [Color("22074f"), Color("7d1a9e")], "block": Color("33f0ff"), "spike": Color("ff3d8b"),
		"ground": Color("170630"), "accent": Color("fff35c"), "neon": Color("ff4fd8")},
	{"id": "gelato", "name": "Gelato al Neon", "bpm": 140.0, "diff": "Medio", "stars": 2,
		"sky": [Color("061238"), Color("1b5bb0")], "block": Color("b46bff"), "spike": Color("b6ff3d"),
		"ground": Color("08102e"), "accent": Color("ff5ce1"), "neon": Color("3dd8ff")},
	{"id": "turbo", "name": "Turbo Arcobaleno", "bpm": 160.0, "diff": "Difficile", "stars": 3,
		"sky": [Color("2a0533"), Color("b3174f")], "block": Color("ff8a1f"), "spike": Color("fff14d"),
		"ground": Color("1d0626"), "accent": Color("3dfff0"), "neon": Color("ff5ce1")},
]

# --- Skin del pixel: si sbloccano con le monete ------------------------------------------------------------
const SKINS := [
	{"id": "menta", "name": "Menta", "coins": 0, "a": Color("3df0b8"), "b": Color("1a8f7a")},
	{"id": "fragola", "name": "Fragola", "coins": 1, "a": Color("ff6f9f"), "b": Color("b8285c")},
	{"id": "limone", "name": "Limone", "coins": 2, "a": Color("ffe94d"), "b": Color("d18a12")},
	{"id": "mirtillo", "name": "Mirtillo", "coins": 3, "a": Color("7d8bff"), "b": Color("3a2fb5")},
	{"id": "arancia", "name": "Arancia", "coins": 5, "a": Color("ff9a3d"), "b": Color("c44a12")},
	{"id": "nuvola", "name": "Nuvola", "coins": 7, "a": Color("ffffff"), "b": Color("9aa8ff")},
	{"id": "arcobaleno", "name": "Arcobaleno", "coins": 9, "a": Color("ff5ce1"), "b": Color("5ad1ff")},
]

# --- Parametri ---------------------------------------------------------------------------------------------
var args := {}
var bot := false
var fast := false
var muted := false

# --- Salvataggio --------------------------------------------------------------------------------------------
var progress := {}       # id livello -> {best, practice, attempts, coins: [b,b,b], done, jumps}
var skin := "menta"
var music_vol := 0.8
var sfx_vol := 0.8
var nick := ""
var level_idx := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_parse_args()
	load_save()
	bot = args.has("bot")
	fast = args.has("fast")
	if args.has("mute"):
		muted = true
	if args.has("skin"):
		skin = str(args["skin"])
	if args.has("level"):
		level_idx = clampi(int(args["level"]), 0, LEVELS.size() - 1)


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		var s := str(a).trim_prefix("--")
		var kv := s.split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else true
	if OS.has_feature("web"):
		var q = JavaScriptBridge.eval("location.search", true)
		if q is String and q.length() > 1:
			for part in q.substr(1).split("&"):
				var kv: PackedStringArray = part.split("=", true, 1)
				if kv[0] != "":
					args[kv[0]] = kv[1].uri_decode() if kv.size() > 1 else true


func arg_f(key: String, def: float) -> float:
	return float(args[key]) if args.has(key) else def


func lp(id: String) -> Dictionary:
	if not progress.has(id):
		progress[id] = {"best": 0, "practice": 0, "attempts": 0, "coins": [false, false, false], "done": false}
	return progress[id]


func total_coins() -> int:
	var n := 0
	for l in LEVELS:
		for c in lp(l["id"])["coins"]:
			if c:
				n += 1
	return n


func skin_def(id: String = "") -> Dictionary:
	if id == "":
		id = skin
	for s in SKINS:
		if s["id"] == id:
			return s
	return SKINS[0]


func skin_unlocked(s: Dictionary) -> bool:
	return total_coins() >= int(s["coins"]) or args.has("allskins")


## Punteggio della classifica della serie: 10 per ogni punto percentuale migliore + 50 per moneta.
func total_score() -> int:
	var s := 0
	for l in LEVELS:
		s += int(lp(l["id"])["best"]) * 10
	return s + total_coins() * 50


func levels_done() -> int:
	var n := 0
	for l in LEVELS:
		if lp(l["id"])["done"]:
			n += 1
	return n


func load_save() -> void:
	if args.has("fresh"):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var d = JSON.parse_string(f.get_as_text())
	if not d is Dictionary:
		return
	progress = d.get("progress", {})
	for k in progress:
		var p: Dictionary = progress[k]
		p["best"] = int(p.get("best", 0))
		p["practice"] = int(p.get("practice", 0))
		p["attempts"] = int(p.get("attempts", 0))
		if not p.get("coins") is Array or (p["coins"] as Array).size() != 3:
			p["coins"] = [false, false, false]
	skin = str(d.get("skin", "menta"))
	music_vol = float(d.get("music", 0.8))
	sfx_vol = float(d.get("sfx", 0.8))
	muted = bool(d.get("muted", false))
	nick = str(d.get("nick", ""))
	level_idx = int(d.get("level", 0))


func save() -> void:
	if args.has("fresh") or bot:
		return
	var d := {"progress": progress, "skin": skin, "music": music_vol, "sfx": sfx_vol, "muted": muted,
		"nick": nick, "level": level_idx}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))
