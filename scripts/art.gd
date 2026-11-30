class_name Art
extends RefCounted
## Pixel art fatta nel codice: sprite 8x8 scritti come stringhe, colorati con la tavolozza del livello o
## della skin, disegnati a 4x (un pixel dell'arte = 4 pixel dello schermo) con filtro nearest.

const BLOCK := [
	"oooooooo",
	"ohhhhhho",
	"ohffffdo",
	"ohfllfdo",
	"ohfllfdo",
	"ohffffdo",
	"odddddDo",
	"oooooooo",
]
const SPIKE := [
	"...oo...",
	"...hl...",
	"..ohfo..",
	"..hffd..",
	".ohffdo.",
	".hfffdd.",
	"ohffffdo",
	"oooooooo",
]
const ORB := [
	"..oooo..",
	".ohhhfo.",
	"ohl..fdo",
	"oh....do",
	"of....do",
	"of....do",
	".offddo.",
	"..oooo..",
]
const PAD := [
	"........",
	"........",
	"........",
	"........",
	"........",
	".lhhhhf.",
	"ohffffdo",
	"oooooooo",
]
const COIN := [
	"..oooo..",
	".ohhhfo.",
	"ohlffffo",
	"ohfoofdo",
	"ohfoffdo",
	"ohfoffdo",
	".offddo.",
	"..oooo..",
]
const HERO := [
	"oooooooo",
	"oaaaaaao",
	"oawkawko",
	"oawwawwo",
	"oaaaaaao",
	"oapaapao",
	"obbkkbbo",
	"oooooooo",
]
const ROCKET := [
	"............",
	"............",
	"oo..........",
	"oboooooooo..",
	"obbbbbbbbbo.",
	"oowwwwwwwwwo",
	"obbbbbbbbbo.",
	"oo.oooooo...",
]
const GROUND := [
	"llllllll",
	"hhhhhhhh",
	"ffffffff",
	"fffdffff",
	"ffdddfff",
	"fffdffff",
	"ffffffff",
	"ffffffdf",
]


static func tex(rows: Array, pal: Dictionary) -> ImageTexture:
	var w: int = (rows[0] as String).length()
	var h := rows.size()
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for yy in h:
		var row: String = rows[yy]
		for xx in w:
			var ch := row[xx]
			if ch == "." or not pal.has(ch):
				continue
			img.set_pixel(xx, yy, pal[ch])
	return ImageTexture.create_from_image(img)


## Tavolozza a toni da un colore base: o contorno, h luce, l lucido, f pieno, d ombra, D ombra forte.
static func tones(c: Color) -> Dictionary:
	return {
		"o": c.darkened(0.55),
		"h": c.lightened(0.45),
		"l": c.lightened(0.8),
		"f": c,
		"d": c.darkened(0.2),
		"D": c.darkened(0.32),
		"w": Color.WHITE,
		"k": Color("1d1530"),
	}


static func hero_pal(a: Color, b: Color) -> Dictionary:
	return {"o": b.darkened(0.45), "a": a, "b": b, "w": Color.WHITE, "k": Color("1d1530"), "p": a.lerp(Color("ff7fae"), 0.55)}


static func rocket_pal(a: Color, b: Color) -> Dictionary:
	return {"o": b.darkened(0.45), "b": b, "w": a.lightened(0.5)}
