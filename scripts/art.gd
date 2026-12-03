class_name Art
extends RefCounted
## Grafica fatta nel codice, stile "adesivo al neon": ogni sprite è un SVG scritto qui (contorno scuro spesso,
## bordo al neon, pieni a gradiente, riflesso), trasformato in texture ad alta risoluzione con le mipmap, così
## resta nitido a ogni scala. I sette pixel sono personaggi originali, uno per skin.

const OUT := "#120826"   # contorno scuro di tutto
const RES := 3.0         # scala di rasterizzazione degli SVG (64 -> 192 px)


static func svg(body: String, w := 64, h := 64, scale := RES) -> ImageTexture:
	var src := "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"%d\" height=\"%d\" viewBox=\"0 0 %d %d\">%s</svg>" % [w, h, w, h, body]
	var img := Image.new()
	var err := img.load_svg_from_string(src, scale)
	if err != OK:
		push_error("svg non valido")
		img = Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func hx(c: Color) -> String:
	return "#" + c.to_html(false)


static func grad(id: String, top: Color, bottom: Color) -> String:
	return "<linearGradient id=\"%s\" x1=\"0\" y1=\"0\" x2=\"0\" y2=\"1\"><stop offset=\"0\" stop-color=\"%s\"/><stop offset=\"1\" stop-color=\"%s\"/></linearGradient>" % [id, hx(top), hx(bottom)]


# --- Mondo ----------------------------------------------------------------------------------------------------
## Blocco: pieno scuro, bordo al neon, riquadro interno, luce in alto a sinistra.
static func block(c: Color) -> ImageTexture:
	var dark := c.darkened(0.72)
	var b := "<defs>%s</defs>" % grad("g", dark.lightened(0.12), dark.darkened(0.25))
	b += "<rect x=\"2.5\" y=\"2.5\" width=\"59\" height=\"59\" rx=\"7\" fill=\"url(#g)\" stroke=\"%s\" stroke-width=\"5\"/>" % hx(c)
	b += "<rect x=\"14\" y=\"14\" width=\"36\" height=\"36\" rx=\"4\" fill=\"%s\" fill-opacity=\"0.18\" stroke=\"%s\" stroke-opacity=\"0.55\" stroke-width=\"3\"/>" % [hx(c), hx(c)]
	b += "<path d=\"M9 20 V12 Q9 9 12 9 H22\" fill=\"none\" stroke=\"#ffffff\" stroke-opacity=\"0.75\" stroke-width=\"3\" stroke-linecap=\"round\"/>"
	return svg(b)


## Punta: triangolo al neon a gradiente con il bordo scuro e il filo di luce.
static func spike(c: Color) -> ImageTexture:
	var b := "<defs>%s</defs>" % grad("g", c.lightened(0.12), c.darkened(0.3))
	b += "<path d=\"M5 61 L32 5 L59 61 Z\" fill=\"url(#g)\" stroke=\"%s\" stroke-width=\"5\" stroke-linejoin=\"round\"/>" % OUT
	b += "<path d=\"M32 14 L16 50\" stroke=\"#ffffff\" stroke-opacity=\"0.8\" stroke-width=\"4\" stroke-linecap=\"round\"/>"
	b += "<path d=\"M12 55 H52\" stroke=\"%s\" stroke-width=\"4\" stroke-linecap=\"round\"/>" % hx(c.darkened(0.45))
	return svg(b)


## Bolla: anello spesso con il cuore bianco.
static func orb(c: Color) -> ImageTexture:
	var b := "<circle cx=\"32\" cy=\"32\" r=\"26\" fill=\"%s\" stroke=\"%s\" stroke-width=\"10\"/>" % [hx(c.darkened(0.55)), OUT]
	b += "<circle cx=\"32\" cy=\"32\" r=\"26\" fill=\"none\" stroke=\"%s\" stroke-width=\"5\"/>" % hx(c)
	b += "<circle cx=\"32\" cy=\"32\" r=\"11\" fill=\"#ffffff\" stroke=\"%s\" stroke-width=\"3\"/>" % OUT
	b += "<path d=\"M17 22 Q22 14 31 13\" fill=\"none\" stroke=\"#ffffff\" stroke-width=\"3\" stroke-linecap=\"round\"/>"
	return svg(b)


## Molla: cupola bassa al neon.
static func pad(c: Color) -> ImageTexture:
	var b := "<defs>%s</defs>" % grad("g", c.lightened(0.1), c.darkened(0.3))
	b += "<path d=\"M6 60 Q6 40 32 40 Q58 40 58 60 Z\" fill=\"url(#g)\" stroke=\"%s\" stroke-width=\"5\" stroke-linejoin=\"round\"/>" % OUT
	b += "<path d=\"M17 50 Q22 45 30 45\" fill=\"none\" stroke=\"#ffffff\" stroke-width=\"3\" stroke-linecap=\"round\"/>"
	return svg(b)


## Moneta: oro (o spenta), stella in rilievo.
static func coin(c: Color) -> ImageTexture:
	var b := "<defs>%s</defs>" % grad("g", c.lightened(0.25), c.darkened(0.12))
	b += "<circle cx=\"32\" cy=\"32\" r=\"27\" fill=\"url(#g)\" stroke=\"%s\" stroke-width=\"5\"/>" % OUT
	b += "<circle cx=\"32\" cy=\"32\" r=\"19\" fill=\"none\" stroke=\"%s\" stroke-width=\"3\"/>" % hx(c.darkened(0.3))
	b += "<path d=\"M32 18 L36 28 L47 28 L38 35 L41 46 L32 39 L23 46 L26 35 L17 28 L28 28 Z\" fill=\"%s\" stroke=\"%s\" stroke-width=\"2.5\" stroke-linejoin=\"round\"/>" % [hx(c.lightened(0.6)), hx(c.darkened(0.35))]
	b += "<path d=\"M14 24 Q18 13 29 10\" fill=\"none\" stroke=\"#ffffff\" stroke-opacity=\"0.85\" stroke-width=\"3.5\" stroke-linecap=\"round\"/>"
	return svg(b)


## Pavimento: scuro, con il bordo al neon in alto e i riquadri appena accennati.
static func ground(c: Color, neon: Color) -> ImageTexture:
	var b := "<rect width=\"64\" height=\"64\" fill=\"%s\"/>" % hx(c)
	b += "<rect x=\"6\" y=\"16\" width=\"52\" height=\"42\" rx=\"5\" fill=\"none\" stroke=\"%s\" stroke-opacity=\"0.35\" stroke-width=\"3\"/>" % hx(neon)
	b += "<rect y=\"0\" width=\"64\" height=\"7\" fill=\"%s\"/>" % hx(neon)
	b += "<rect y=\"7\" width=\"64\" height=\"3\" fill=\"%s\"/>" % OUT
	return svg(b)


# --- Il pixel (sette personaggi) -------------------------------------------------------------------------------
static func _eye(cx: float, cy: float, r: float, look := Vector2(2.5, 0.0)) -> String:
	var s := "<circle cx=\"%s\" cy=\"%s\" r=\"%s\" fill=\"#ffffff\" stroke=\"%s\" stroke-width=\"4\"/>" % [cx, cy, r, OUT]
	s += "<circle cx=\"%s\" cy=\"%s\" r=\"%s\" fill=\"%s\"/>" % [cx + look.x, cy + look.y, r * 0.52, OUT]
	s += "<circle cx=\"%s\" cy=\"%s\" r=\"%s\" fill=\"#ffffff\"/>" % [cx + look.x + r * 0.2, cy + look.y - r * 0.22, r * 0.18]
	return s


## Corpo comune: bordo al neon (l'adesivo), contorno scuro, gradiente, riflesso in alto.
static func _body(rim: Color, top: Color, bot: Color, rx := 14.0) -> String:
	var s := "<defs>%s</defs>" % grad("body", top, bot)
	s += "<rect x=\"3\" y=\"3\" width=\"94\" height=\"94\" rx=\"%s\" fill=\"%s\" stroke=\"%s\" stroke-width=\"3\"/>" % [rx + 5, hx(rim), OUT]
	s += "<rect x=\"11\" y=\"11\" width=\"78\" height=\"78\" rx=\"%s\" fill=\"url(#body)\" stroke=\"%s\" stroke-width=\"5\"/>" % [rx, OUT]
	return s


static func _shine() -> String:
	return "<path d=\"M19 34 V24 Q19 19 24 19 H40\" fill=\"none\" stroke=\"#ffffff\" stroke-opacity=\"0.7\" stroke-width=\"5\" stroke-linecap=\"round\"/>"


static func _cheeks(y := 66.0) -> String:
	return "<ellipse cx=\"24\" cy=\"%s\" rx=\"6\" ry=\"4\" fill=\"#ff5c9a\" fill-opacity=\"0.55\"/><ellipse cx=\"76\" cy=\"%s\" rx=\"6\" ry=\"4\" fill=\"#ff5c9a\" fill-opacity=\"0.55\"/>" % [y, y]


static func hero_svg(id: String) -> String:
	match id:
		"fragola":
			# fragola arrabbiata: semi, ciuffo di foglie, sopracciglia giù e due canini
			var s := _body(Color("ff9ec4"), Color("ff6f9f"), Color("c81e55"))
			for p in [[26, 70], [40, 80], [62, 80], [76, 70], [50, 72], [30, 84], [70, 86]]:
				s += "<ellipse cx=\"%d\" cy=\"%d\" rx=\"2.6\" ry=\"3.6\" fill=\"#ffe066\" stroke=\"%s\" stroke-width=\"1.5\"/>" % [p[0], p[1], OUT]
			s += "<path d=\"M14 22 L22 8 L32 20 L42 4 L50 18 L58 4 L68 20 L78 8 L86 22 L86 28 Q50 36 14 28 Z\" fill=\"#4ee07e\" stroke=\"%s\" stroke-width=\"4\" stroke-linejoin=\"round\"/>" % OUT
			s += _eye(35, 48, 10, Vector2(2.5, 1.5)) + _eye(65, 48, 10, Vector2(2.5, 1.5))
			s += "<path d=\"M22 34 L44 41 M78 34 L56 41\" stroke=\"%s\" stroke-width=\"6\" stroke-linecap=\"round\"/>" % OUT
			s += "<path d=\"M34 64 Q50 58 66 64 Q62 76 50 76 Q38 76 34 64 Z\" fill=\"%s\"/>" % OUT
			s += "<path d=\"M38 64 L42 72 L45 63 Z M62 64 L58 72 L55 63 Z\" fill=\"#ffffff\"/>"
			return s
		"limone":
			# limone fico: visiera scura con i riflessi, sorrisetto storto, foglia
			var s := _body(Color("fff7a8"), Color("fff27a"), Color("ffb81a"))
			s += "<path d=\"M70 12 Q86 2 94 10 Q84 22 70 12 Z\" fill=\"#4ee07e\" stroke=\"%s\" stroke-width=\"3.5\" stroke-linejoin=\"round\"/>" % OUT
			s += "<rect x=\"15\" y=\"36\" width=\"70\" height=\"20\" rx=\"9\" fill=\"#1d1238\" stroke=\"%s\" stroke-width=\"4\"/>" % OUT
			s += "<path d=\"M26 52 L34 40 M38 52 L46 40 M62 52 L70 40\" stroke=\"#7ff6ff\" stroke-width=\"4\" stroke-linecap=\"round\"/>"
			s += "<path d=\"M40 70 Q54 78 66 66\" fill=\"none\" stroke=\"%s\" stroke-width=\"5\" stroke-linecap=\"round\"/>" % OUT
			s += _shine()
			return s
		"mirtillo":
			# mirtillo assonnato: corona a stella, occhi a mezz'asta, guance rosa, scintille
			var s := _body(Color("b8bfff"), Color("8f9bff"), Color("3d2bc9"))
			s += "<path d=\"M50 4 L56 16 L70 14 L62 24 L68 34 L50 28 L32 34 L38 24 L30 14 L44 16 Z\" fill=\"#2a1a8f\" stroke=\"%s\" stroke-width=\"3.5\" stroke-linejoin=\"round\"/>" % OUT
			for e in [34, 66]:
				s += "<path d=\"M%d 52 Q%d 44 %d 52 Z\" fill=\"#ffffff\" stroke=\"%s\" stroke-width=\"4\" stroke-linejoin=\"round\"/>" % [e - 11, e, e + 11, OUT]
				s += "<path d=\"M%d 50 H%d\" stroke=\"%s\" stroke-width=\"5\" stroke-linecap=\"round\"/>" % [e - 12, e + 12, OUT]
			s += _cheeks(64)
			s += "<ellipse cx=\"50\" cy=\"72\" rx=\"5\" ry=\"6\" fill=\"%s\"/>" % OUT
			s += "<path d=\"M80 62 L82 67 L87 69 L82 71 L80 76 L78 71 L73 69 L78 67 Z\" fill=\"#ffffff\"/>"
			s += _shine()
			return s
		"arancia":
			# arancia mostro: un occhio solo grande, bocca a zig zag, buccia a puntini
			var s := _body(Color("ffc78a"), Color("ffad52"), Color("e2500d"))
			for p in [[22, 30], [80, 28], [20, 84], [82, 84], [70, 20]]:
				s += "<circle cx=\"%d\" cy=\"%d\" r=\"2.4\" fill=\"%s\" fill-opacity=\"0.6\"/>" % [p[0], p[1], hx(Color("b8380a"))]
			s += "<circle cx=\"50\" cy=\"40\" r=\"17\" fill=\"#ffffff\" stroke=\"%s\" stroke-width=\"4.5\"/>" % OUT
			s += "<circle cx=\"54\" cy=\"41\" r=\"10\" fill=\"#ffd23f\" stroke=\"%s\" stroke-width=\"3\"/>" % OUT
			s += "<circle cx=\"55\" cy=\"41\" r=\"5\" fill=\"%s\"/><circle cx=\"58\" cy=\"37\" r=\"2.4\" fill=\"#ffffff\"/>" % OUT
			s += "<rect x=\"20\" y=\"62\" width=\"60\" height=\"20\" rx=\"7\" fill=\"%s\"/>" % OUT
			s += "<path d=\"M24 63 L30 71 L36 63 L42 71 L48 63 L54 71 L60 63 L66 71 L72 63 L76 63 Z M24 81 L30 74 L36 81 L42 74 L48 81 L54 74 L60 81 L66 74 L72 81 L76 81 Z\" fill=\"#ffffff\"/>"
			return s
		"nuvola":
			# nuvola: corpo con i bozzi in alto, occhietti, bocca a :3, guance
			var s := "<defs>%s</defs>" % grad("body", Color("ffffff"), Color("c3cbff"))
			var cloud := "M14 88 Q11 88 11 84 V40 Q11 28 22 28 Q24 12 40 14 Q48 4 60 12 Q74 8 78 24 Q89 26 89 40 V84 Q89 88 85 88 Z"
			s += "<path d=\"%s\" fill=\"#9aa8ff\" stroke=\"%s\" stroke-width=\"11\" stroke-linejoin=\"round\"/>" % [cloud, OUT]
			s += "<path d=\"%s\" fill=\"url(#body)\" stroke=\"%s\" stroke-width=\"5\" stroke-linejoin=\"round\"/>" % [cloud, "#9aa8ff"]
			s += "<path d=\"%s\" fill=\"none\" stroke=\"%s\" stroke-width=\"2\" stroke-linejoin=\"round\" transform=\"translate(0,0)\"/>" % [cloud, OUT]
			s += "<ellipse cx=\"36\" cy=\"52\" rx=\"5\" ry=\"7\" fill=\"%s\"/><ellipse cx=\"64\" cy=\"52\" rx=\"5\" ry=\"7\" fill=\"%s\"/>" % [OUT, OUT]
			s += "<circle cx=\"38\" cy=\"49\" r=\"2\" fill=\"#ffffff\"/><circle cx=\"66\" cy=\"49\" r=\"2\" fill=\"#ffffff\"/>"
			s += "<path d=\"M40 66 Q45 72 50 66 Q55 72 60 66\" fill=\"none\" stroke=\"%s\" stroke-width=\"4.5\" stroke-linecap=\"round\" stroke-linejoin=\"round\"/>" % OUT
			s += _cheeks(64)
			s += "<path d=\"M26 36 Q28 26 38 24\" fill=\"none\" stroke=\"#ffffff\" stroke-width=\"5\" stroke-linecap=\"round\"/>"
			return s
		"arcobaleno":
			# arcobaleno: strisce in diagonale, occhi a stella, bocca aperta felice
			var s := "<defs><clipPath id=\"c\"><rect x=\"11\" y=\"11\" width=\"78\" height=\"78\" rx=\"14\"/></clipPath></defs>"
			s += "<rect x=\"3\" y=\"3\" width=\"94\" height=\"94\" rx=\"19\" fill=\"#ffffff\" stroke=\"%s\" stroke-width=\"3\"/>" % OUT
			var cols := ["ff4f8b", "ff9a3d", "ffe94d", "4ee07e", "3dd8ff", "8f6bff", "ff5ce1"]
			s += "<g clip-path=\"url(#c)\">"
			for i in 9:
				var x0 := -40 + i * 20
				s += "<path d=\"M%d 100 L%d 0 L%d 0 L%d 100 Z\" fill=\"#%s\"/>" % [x0, x0 + 40, x0 + 60, x0 + 20, cols[i % cols.size()]]
			s += "</g>"
			s += "<rect x=\"11\" y=\"11\" width=\"78\" height=\"78\" rx=\"14\" fill=\"none\" stroke=\"%s\" stroke-width=\"5\"/>" % OUT
			for e in [34, 66]:
				s += "<path d=\"M%d 33 L%d 42 L%d 43 L%d 49 L%d 58 L%d 53 L%d 58 L%d 49 L%d 43 L%d 42 Z\" fill=\"#ffffff\" stroke=\"%s\" stroke-width=\"3.5\" stroke-linejoin=\"round\"/>" % [e, e + 4, e + 12, e + 6, e + 8, e, e - 8, e - 6, e - 12, e - 4, OUT]
			s += "<path d=\"M32 64 H68 Q66 82 50 82 Q34 82 32 64 Z\" fill=\"%s\" stroke=\"%s\" stroke-width=\"3\" stroke-linejoin=\"round\"/>" % [OUT, OUT]
			s += "<path d=\"M40 76 Q50 70 60 76 Q56 81 50 81 Q44 81 40 76 Z\" fill=\"#ff5c9a\"/>"
			s += _shine()
			return s
		_:
			# menta: occhioni, sorriso largo con un dente, guance
			var s := _body(Color("b8fff0"), Color("6dffd2"), Color("14b088"))
			s += _eye(34, 44, 12) + _eye(66, 44, 12)
			s += "<path d=\"M28 62 H72 Q70 82 50 82 Q30 82 28 62 Z\" fill=\"%s\" stroke=\"%s\" stroke-width=\"3\" stroke-linejoin=\"round\"/>" % [OUT, OUT]
			s += "<rect x=\"54\" y=\"62\" width=\"9\" height=\"8\" rx=\"1.5\" fill=\"#ffffff\"/>"
			s += "<path d=\"M38 76 Q50 70 62 76 Q58 81 50 81 Q42 81 38 76 Z\" fill=\"#ff5c9a\"/>"
			s += _cheeks(62)
			s += _shine()
			return s


static func hero(id: String) -> ImageTexture:
	return svg(hero_svg(id), 100, 100, 2.0)


## Razzo: navicella a cuneo con i colori della skin; il pixel ci sta seduto sopra.
static func rocket(a: Color, b: Color) -> ImageTexture:
	var s := "<defs>%s</defs>" % grad("r", a.lightened(0.3), b)
	s += "<path d=\"M10 18 L30 30 L30 62 L8 70 Z\" fill=\"%s\" stroke=\"%s\" stroke-width=\"5\" stroke-linejoin=\"round\"/>" % [hx(b.darkened(0.2)), OUT]
	s += "<path d=\"M14 34 Q58 22 104 40 Q118 46 104 54 Q58 70 14 60 Z\" fill=\"url(#r)\" stroke=\"%s\" stroke-width=\"5\" stroke-linejoin=\"round\"/>" % OUT
	s += "<path d=\"M30 34 Q48 30 66 32\" fill=\"none\" stroke=\"#ffffff\" stroke-opacity=\"0.75\" stroke-width=\"4\" stroke-linecap=\"round\"/>"
	s += "<circle cx=\"86\" cy=\"46\" r=\"8\" fill=\"#7ff6ff\" stroke=\"%s\" stroke-width=\"4\"/>" % OUT
	s += "<path d=\"M40 60 L52 76 L72 58\" fill=\"%s\" stroke=\"%s\" stroke-width=\"4\" stroke-linejoin=\"round\"/>" % [hx(a.darkened(0.15)), OUT]
	return svg(s, 128, 80, 2.0)


# --- Icone dell'interfaccia -------------------------------------------------------------------------------------
static func star(c: Color) -> ImageTexture:
	var b := "<path d=\"M32 5 L40 23 L60 24 L45 37 L50 58 L32 47 L14 58 L19 37 L4 24 L24 23 Z\" fill=\"%s\" stroke=\"%s\" stroke-width=\"5\" stroke-linejoin=\"round\"/>" % [hx(c), OUT]
	b += "<path d=\"M27 21 L31 13\" stroke=\"#ffffff\" stroke-opacity=\"0.8\" stroke-width=\"4\" stroke-linecap=\"round\"/>"
	return svg(b)


static func play_icon() -> ImageTexture:
	return svg("<path d=\"M20 10 L54 32 L20 54 Z\" fill=\"%s\" stroke=\"%s\" stroke-width=\"3\" stroke-linejoin=\"round\"/>" % [OUT, OUT])


static func flag_icon() -> ImageTexture:
	var b := "<path d=\"M18 58 V8\" stroke=\"#fff8ee\" stroke-width=\"6\" stroke-linecap=\"round\"/>"
	b += "<path d=\"M20 10 H50 L42 21 L50 32 H20 Z\" fill=\"#3df0b8\" stroke=\"%s\" stroke-width=\"3.5\" stroke-linejoin=\"round\"/>" % OUT
	return svg(b)


static func gear_icon() -> ImageTexture:
	var b := ""
	for i in 8:
		b += "<rect x=\"27\" y=\"4\" width=\"10\" height=\"14\" rx=\"3\" fill=\"#fff8ee\" transform=\"rotate(%d 32 32)\"/>" % (i * 45)
	b += "<circle cx=\"32\" cy=\"32\" r=\"18\" fill=\"#fff8ee\"/><circle cx=\"32\" cy=\"32\" r=\"7\" fill=\"#24104d\"/>"
	return svg(b)
