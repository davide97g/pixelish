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


# --- Atlante del livello: blocchi uniti, punte, molle, e i loro bagliori ---------------------------------------
## Blocco con i vicini (mask: 1 su, 2 destra, 4 giù, 8 sinistra pieni): i blocchi attaccati diventano una forma
## sola, il bordo al neon corre solo sui lati scoperti e gli angoli si arrotondano solo dove servono.
static func _tile_path(mask: int, inset: float) -> String:
	var x0 := inset if not (mask & 8) else -12.0
	var x1 := 64.0 - inset if not (mask & 2) else 76.0
	var y0 := inset if not (mask & 1) else -12.0
	var y1 := 64.0 - inset if not (mask & 4) else 76.0
	var r := 9.0
	var tl := r if not (mask & 1) and not (mask & 8) else 0.0
	var tr := r if not (mask & 1) and not (mask & 2) else 0.0
	var br := r if not (mask & 4) and not (mask & 2) else 0.0
	var bl := r if not (mask & 4) and not (mask & 8) else 0.0
	var d := "M%s %s " % [x0 + tl, y0]
	d += "H%s Q%s %s %s %s " % [x1 - tr, x1, y0, x1, y0 + tr]
	d += "V%s Q%s %s %s %s " % [y1 - br, x1, y1, x1 - br, y1]
	d += "H%s Q%s %s %s %s " % [x0 + bl, x0, y1, x0, y1 - bl]
	d += "V%s Q%s %s %s %s Z" % [y0 + tl, x0, y0, x0 + tl, y0]
	return d


static func block_tile_svg(c: Color, mask: int) -> String:
	var dark := c.darkened(0.62)
	var b := "<defs>%s</defs>" % grad("g", dark.lightened(0.18), c.darkened(0.84))
	var path := _tile_path(mask, 3.0)
	b += "<path d=\"%s\" fill=\"url(#g)\" stroke=\"%s\" stroke-width=\"6\"/>" % [path, OUT]
	# trama interna: rombo al neon al centro di ogni casella (continua nei blocchi uniti)
	b += "<path d=\"M32 18 L46 32 L32 46 L18 32 Z\" fill=\"%s\" fill-opacity=\"0.22\" stroke=\"%s\" stroke-opacity=\"0.6\" stroke-width=\"3\" stroke-linejoin=\"round\"/>" % [hx(c), hx(c)]
	b += "<circle cx=\"32\" cy=\"32\" r=\"3.5\" fill=\"%s\"/>" % hx(c.lightened(0.45))
	# alone interno lungo i lati scoperti, poi il neon pieno
	b += "<path d=\"%s\" fill=\"none\" stroke=\"%s\" stroke-opacity=\"0.35\" stroke-width=\"14\"/>" % [_tile_path(mask, 6.0), hx(c)]
	b += "<path d=\"%s\" fill=\"none\" stroke=\"%s\" stroke-width=\"6\"/>" % [_tile_path(mask, 6.0), hx(c)]
	b += "<path d=\"%s\" fill=\"none\" stroke=\"#ffffff\" stroke-opacity=\"0.55\" stroke-width=\"1.5\"/>" % _tile_path(mask, 6.0)
	if not (mask & 1):
		b += "<path d=\"M%s 13 H%s\" stroke=\"#ffffff\" stroke-opacity=\"0.75\" stroke-width=\"3\" stroke-linecap=\"round\"/>" % [18.0 if not (mask & 8) else 0.0, 32.0 if not (mask & 2) else 64.0]
	return b


## Solo le linee al neon (per il bagliore), su una tela larga il doppio con la casella al centro.
static func _glow_svg(body: String) -> String:
	return "<g transform=\"translate(32 32)\">%s</g>" % body


static func spike_svg(c: Color) -> String:
	var b := "<defs>%s</defs>" % grad("g", c.lightened(0.2), c.darkened(0.35))
	b += "<path d=\"M5 61 L32 4 L59 61 Z\" fill=\"url(#g)\" stroke=\"%s\" stroke-width=\"5\" stroke-linejoin=\"round\"/>" % OUT
	b += "<path d=\"M32 15 L17 49\" stroke=\"#ffffff\" stroke-opacity=\"0.85\" stroke-width=\"4\" stroke-linecap=\"round\"/>"
	b += "<path d=\"M12 55 H52\" stroke=\"%s\" stroke-width=\"4\" stroke-linecap=\"round\"/>" % hx(c.darkened(0.45))
	return b


static func pad_svg(c: Color) -> String:
	var b := "<defs>%s</defs>" % grad("g", c.lightened(0.15), c.darkened(0.3))
	b += "<path d=\"M6 60 Q6 38 32 38 Q58 38 58 60 Z\" fill=\"url(#g)\" stroke=\"%s\" stroke-width=\"5\" stroke-linejoin=\"round\"/>" % OUT
	b += "<path d=\"M17 50 Q22 44 30 44\" fill=\"none\" stroke=\"#ffffff\" stroke-width=\"3\" stroke-linecap=\"round\"/>"
	return b


static func _img(body: String, w: int, h: int, scale: float, margin := 0) -> Image:
	var src := "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"%d\" height=\"%d\" viewBox=\"%d %d %d %d\">%s</svg>" % [w + margin * 2, h + margin * 2, -margin, -margin, w + margin * 2, h + margin * 2, body]
	var img := Image.new()
	if img.load_svg_from_string(src, scale) != OK:
		img = Image.create(int((w + margin * 2) * scale), int((h + margin * 2) * scale), false, Image.FORMAT_RGBA8)
	img.convert(Image.FORMAT_RGBA8)
	return img


## Sfoca rimpicciolendo e riingrandendo (niente filtri: veloce anche sul web).
static func _blur(img: Image, k: int) -> Image:
	var w := img.get_width()
	var h := img.get_height()
	var b := img.duplicate() as Image
	b.resize(maxi(1, w / k), maxi(1, h / k), Image.INTERPOLATE_BILINEAR)
	b.resize(w, h, Image.INTERPOLATE_CUBIC)
	b.resize(maxi(1, w / 2), maxi(1, h / 2), Image.INTERPOLATE_BILINEAR)
	b.resize(w, h, Image.INTERPOLATE_BILINEAR)
	return b


const TILE := 192   # una casella nell'atlante (64 unità SVG x 3)
const PADT := 15   # margine (5 unità SVG): il disegno ci sborda, niente righe tra le caselle unite
const GT := 128     # bagliore: due caselle (128 unità SVG x 1)

## Atlante del livello: {tex, glow, rect: {chiave: Rect2}, grect: {chiave: Rect2}}. Chiavi: b0..b15, spike, pad.
static func level_atlas(block_c: Color, spike_c: Color, pad_c: Color) -> Dictionary:
	var keys: Array = []
	var bodies := {}
	var glows := {}
	for m in 16:
		keys.append("b%d" % m)
		bodies["b%d" % m] = block_tile_svg(block_c, m)
		glows["b%d" % m] = "<path d=\"%s\" fill=\"none\" stroke=\"%s\" stroke-width=\"9\"/>" % [_tile_path(m, 4.0), hx(block_c)]
	keys.append("spike")
	bodies["spike"] = spike_svg(spike_c)
	glows["spike"] = "<path d=\"M5 61 L32 4 L59 61 Z\" fill=\"%s\" stroke=\"%s\" stroke-width=\"8\" stroke-linejoin=\"round\"/>" % [hx(spike_c), hx(spike_c)]
	keys.append("pad")
	bodies["pad"] = pad_svg(pad_c)
	glows["pad"] = "<path d=\"M6 60 Q6 38 32 38 Q58 38 58 60 Z\" fill=\"%s\"/>" % hx(pad_c)
	var cols := 5
	var rows := int(ceil(keys.size() / float(cols)))
	var stride := TILE + PADT * 2
	var atlas := Image.create(cols * stride, rows * stride, false, Image.FORMAT_RGBA8)
	var gstride := GT + 8
	var gatlas := Image.create(cols * gstride, rows * gstride, false, Image.FORMAT_RGBA8)
	var rect := {}
	var grect := {}
	for i in keys.size():
		var k: String = keys[i]
		var cx := (i % cols)
		var cy := (i / cols)
		var img := _img(bodies[k], 64, 64, 3.0, 5)
		atlas.blit_rect(img, Rect2i(0, 0, TILE + PADT * 2, TILE + PADT * 2), Vector2i(cx * stride, cy * stride))
		rect[k] = Rect2(Vector2(cx * stride + PADT, cy * stride + PADT), Vector2(TILE, TILE))
		var g := _blur(_img(_glow_svg(glows[k]), 128, 128, 1.0), 8)
		var gat := Vector2i(cx * gstride + 4, cy * gstride + 4)
		gatlas.blit_rect(g, Rect2i(0, 0, GT, GT), gat)
		grect[k] = Rect2(gat, Vector2(GT, GT))
	atlas.generate_mipmaps()
	gatlas.generate_mipmaps()
	return {"tex": ImageTexture.create_from_image(atlas), "glow": ImageTexture.create_from_image(gatlas), "rect": rect, "grect": grect}


## Alone morbido rotondo (bianco, si colora con modulate): per eroe, bolle, monete, particelle additive.
static func soft_dot(size := 64) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := (size - 1) * 0.5
	for y in size:
		for x in size:
			var d := Vector2(x - c, y - c).length() / c
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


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
