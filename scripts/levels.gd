class_name Levels
extends RefCounted
## Geometria dei livelli. Ogni battuta della musica è un pezzo di 16 colonne (una colonna = un sedicesimo):
## si salta sul tempo e si atterra sul tempo dopo (un salto dura un movimento, 4 colonne, a ogni bpm).
## Righe scritte dall'alto in basso; l'ultima stringa è la riga 0, appoggiata al pavimento.
##   #  blocco          ^ v  punta in su / in giù     o  bolla (tocca in aria per risaltare)
##   _  molla a terra   =    molla sul soffitto
## Nelle sezioni a gravità rovesciata i pezzi del cubo si specchiano da soli sul soffitto.

const BAR := 16

const CUBE := {
	"E": ["................"],
	"s1": ["......^........."],
	"s2": ["..^.......^....."],
	"s3": ["..^.......^...^."],
	"s4": ["..^...^...^...^."],
	"d1": [".....^^........."],
	"d2": [".....^^......^^."],
	"t1": [".....^^^........"],
	"t2": ["..^^^.....^^^..."],
	"b1": ["......#........."],
	"b3": ["......###......."],
	"bs": ["....###^^^###..."],
	"bs2": ["..###^^^###^^^##"],
	"step": [
		"........########",
		"....############"],
	"stepd": [
		"####............",
		"########........"],
	"hop": [
		"..........##....",
		"......##..##....",
		"..##..##..##...."],
	"orb1": [
		"...o............",
		"................",
		"...^^^^^........"],
	"orb2": [
		"...o...o........",
		"................",
		"..^^^^^^^^^.....",],
	"pad1": [
		"........####....",
		"........####....",
		"...._...####...."],
	"padsp": ["...._^^^^......."],
	"padorb": [
		".......o........",
		"................",
		"................",
		"..._^^^^^^^^...."],
	"ups": [
		"..........##^^##",
		"......##########",
		"..##############"],
	"spb": [
		".......#........",
		"..^....#...^^..."],
}

const RAZZO := {
	"rE": ["................", "................", "................", "................",
		"................", "................", "................", "................"],
	"rlow": ["................", "................", "................", "................",
		"....#.......#...", "....#.......#...", "....#.......#...", "....#.......#..."],
	"rhigh": ["....#.......#...", "....#.......#...", "....#.......#...", "....#.......#...",
		"................", "................", "................", "................"],
	"ralt": ["...........#....", "...........#....", "...........#....", "...........#....",
		"...#............", "...#............", "...#............", "...#............"],
	"rgate": ["........#.......", "........#.......", "........#.......", "................",
		"................", "........#.......", "........#.......", "........#......."],
	"rspk": ["vvvvvvvvvvvvvvvv", "................", "................", "................",
		"................", "................", "................", "^^^^^^^^^^^^^^^^"],
	"rzig": ["................", "..#.............", "..#.....#.......", "..#.....#.....#.",
		"........#.....#.", "..............#.", "................", "................"],
	"rtun": ["vvvv####vvvv####", "........##......", "................", "................",
		"................", "................", "..##............", "^^^^####^^^^####"],
}

# Livelli: sezioni con modo (cubo/razzo), gravità, soffitto e intensità della musica (0..3).
# Le monete: [battuta, colonna, riga] dall'inizio del livello.
const DEFS := {
	"pop": {
		"sections": [
			{"mode": "cube", "mus": 1, "bars": ["E", "E", "s1", "s2", "b1", "s1", "d1", "b3"]},
			{"mode": "cube", "mus": 2, "bars": ["s4", "t1", "bs", "orb1", "s2", "pad1", "step", "d2"]},
			{"mode": "razzo", "mus": 3, "ceil": 8, "bars": ["rE", "rlow", "rhigh", "ralt", "rgate", "rE"]},
			{"mode": "cube", "mus": 3, "bars": ["E", "s2", "padsp", "bs", "orb1", "t1", "s4", "d2"]},
			{"mode": "cube", "mus": 1, "bars": ["s1", "E", "E", "E"]},
		],
		"coins": [[11, 5, 4], [20, 11, 6], [26, 4, 3]],
		"end_bar": 29,
	},
	"gelato": {
		"sections": [
			{"mode": "cube", "mus": 1, "bars": ["E", "E", "s2", "d2", "b3", "t1", "bs", "s4"]},
			{"mode": "cube", "mus": 2, "bars": ["orb1", "hop", "pad1", "stepd", "padsp", "t2"]},
			{"mode": "cube", "grav": -1, "ceil": 8, "mus": 2, "bars": ["E", "s1", "d2", "s2", "t1", "E"]},
			{"mode": "cube", "mus": 3, "bars": ["E", "orb2", "step", "t2", "bs2", "s4"]},
			{"mode": "razzo", "mus": 3, "ceil": 8, "bars": ["rE", "ralt", "rgate", "rspk", "rzig", "ralt", "rgate", "rE"]},
			{"mode": "cube", "mus": 3, "bars": ["E", "padorb", "spb", "ups", "d2", "s4"]},
			{"mode": "cube", "mus": 1, "bars": ["s1", "E", "E", "E"]},
		],
		"coins": [[9, 11, 3], [27, 6, 6], [35, 9, 5]],
		"end_bar": 41,
	},
	"turbo": {
		"sections": [
			{"mode": "cube", "mus": 2, "bars": ["E", "E", "s4", "d2", "t2", "bs", "orb2", "spb"]},
			{"mode": "cube", "mus": 3, "bars": ["hop", "ups", "padorb", "bs2", "stepd", "t2"]},
			{"mode": "razzo", "mus": 3, "ceil": 8, "bars": ["rE", "rzig", "rtun", "ralt", "rgate", "rE"]},
			{"mode": "cube", "grav": -1, "ceil": 8, "mus": 2, "bars": ["E", "d2", "t1", "bs", "s4", "E"]},
			{"mode": "razzo", "grav": -1, "ceil": 8, "mus": 3, "bars": ["rE", "rlow", "rgate", "rspk", "rzig", "rE"]},
			{"mode": "cube", "mus": 3, "bars": ["E", "orb2", "spb", "pad1", "t2", "bs2", "padorb", "s4"]},
			{"mode": "cube", "mus": 3, "bars": ["s2", "hop", "d2", "ups", "t1", "orb1"]},
			{"mode": "cube", "mus": 1, "bars": ["s1", "E", "E", "E"]},
		],
		"coins": [[14, 11, 7], [24, 2, 5], [41, 9, 4]],
		"end_bar": 47,
	},
}


class Level:
	extends RefCounted
	var id := ""
	var cells := {}          # Vector2i -> carattere
	var sections: Array = [] # {c0, c1, mode, grav, ceil, mus, idx}
	var portals: Array = []  # {x, mode, grav} ordinati
	var coins: Array = []    # Vector2i
	var cols := 0
	var end_x := 0.0
	var ceil_cols := PackedFloat32Array()  # soffitto per colonna (1e9 = nessuno)

	func cell(c: int, r: int) -> String:
		return cells.get(Vector2i(c, r), "")

	func ceil_at(x: float) -> float:
		var c := int(floor(x))
		if c < 0 or c >= ceil_cols.size():
			return 1e9
		return ceil_cols[c]

	func section_at(x: float) -> Dictionary:
		for s in sections:
			if x < s["c1"]:
				return s
		return sections[-1]


static func build(id: String) -> Level:
	var d: Dictionary = DEFS[id]
	var lv := Level.new()
	lv.id = id
	var col := 0
	var prev_mode := "cube"
	var prev_grav := 1
	var si := 0
	for s in d["sections"]:
		var mode: String = s.get("mode", "cube")
		var grav: int = int(s.get("grav", 1))
		var ceil_row: int = int(s.get("ceil", 0))
		var c0 := col
		if mode != prev_mode or grav != prev_grav:
			lv.portals.append({"x": float(c0) + 0.5, "mode": mode, "grav": grav, "col": c0})
		for name in s["bars"]:
			var rows: Array = (RAZZO[name] if mode == "razzo" else CUBE[name])
			var h := rows.size()
			for ri in h:
				var row: String = rows[ri]
				var r := h - 1 - ri
				for ci in row.length():
					var ch := row[ci]
					if ch == ".":
						continue
					var rr := r
					if grav < 0 and mode == "cube" and ceil_row > 0:
						rr = ceil_row - 1 - r
						ch = {"^": "v", "v": "^", "_": "=", "=": "_"}.get(ch, ch)
					lv.cells[Vector2i(col + ci, rr)] = ch
			col += BAR
		lv.sections.append({"c0": c0, "c1": col, "mode": mode, "grav": grav, "ceil": ceil_row, "mus": int(s.get("mus", 1)), "idx": si})
		prev_mode = mode
		prev_grav = grav
		si += 1
	lv.cols = col
	lv.end_x = float(int(d["end_bar"]) * BAR) + 0.5
	lv.ceil_cols.resize(col + 64)
	for i in lv.ceil_cols.size():
		lv.ceil_cols[i] = 1e9
	for s in lv.sections:
		if int(s["ceil"]) > 0:
			for c in range(int(s["c0"]), int(s["c1"])):
				lv.ceil_cols[c] = float(s["ceil"])
	for cdef in d["coins"]:
		lv.coins.append(Vector2i(int(cdef[0]) * BAR + int(cdef[1]), int(cdef[2])))
	return lv
