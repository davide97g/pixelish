class_name UI
extends CanvasLayer
## Interfaccia fatta nel codice: titolo con scelta del livello e della skin, HUD, pausa, fine livello, opzioni.
## Stile a pixel: angoli vivi, bordi spessi scuri, ombra piena spostata.

signal play_pressed(practice: bool)
signal level_changed(idx: int)
signal resume_pressed()
signal restart_pressed()
signal practice_toggled()
signal menu_pressed()
signal next_pressed()
signal checkpoint(add: bool)
signal pause_pressed()

const INK := Color("120826")     # contorni e ombre
const PAPER := Color("24104d")   # pannelli
const TEXT := Color("fff8ee")
const PINK := Color("ff4fd8")
const VIOLET := Color("7b5cff")

var font: Font
var root: Control
var title: Control
var hud: Control
var pause_panel: Control
var done_panel: Control
var options_panel: Control
var logo_letters: Array = []
var card_name: Label
var card_diff: Label
var card_stats: Label
var card_coins: Array = []
var skin_label: Label
var skin_prev: TextureRect
var total_label: Label
var play_btn: Button
var bar_fill: ColorRect
var bar_back: ColorRect
var pct_label: Label
var practice_tag: Label
var cp_box: Control
var popup: Label
var popup_t := 0.0
var done_stats: Label
var done_coins: Array = []
var next_btn: Button
var rank_label: Label
var board_label: Label
var nick_edit: LineEdit
var _rank_text := ""
var pause_practice_btn: Button
var hint: Label
var game: Game
var _t := 0.0
var coin_tex: Texture2D
var coin_off: Texture2D


func _ready() -> void:
	layer = 10
	font = load("res://assets/fonts/LilitaOne-Regular.ttf")
	coin_tex = Art.coin(Color("ffc83d"))
	coin_off = Art.coin(Color("6a5f9a"))
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _theme()
	add_child(root)
	_build_title()
	_build_hud()
	_build_pause()
	_build_done()
	_build_options()
	show_screen("title")


# --- Tema -------------------------------------------------------------------------------------------------
## Stile adesivo al neon: pannelli scuri col bordo al neon, bottoni arrotondati con l'ombra piena, Lilita One.
func _box(bg: Color, border := INK, bw := 4, shadow := 6, radius := 12) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.shadow_color = Color(INK, 0.9)
	s.shadow_size = 1
	s.shadow_offset = Vector2(0, shadow)
	s.content_margin_left = 16
	s.content_margin_right = 16
	s.content_margin_top = 8
	s.content_margin_bottom = 10
	s.anti_aliasing = true
	return s


func _theme() -> Theme:
	var t := Theme.new()
	t.default_font = font
	t.default_font_size = 18
	t.set_stylebox("normal", "Button", _box(PAPER.lightened(0.08), VIOLET, 4))
	t.set_stylebox("hover", "Button", _box(PAPER.lightened(0.2), PINK, 4))
	t.set_stylebox("pressed", "Button", _box(PAPER.lightened(0.2), PINK, 4, 2))
	t.set_stylebox("hover_pressed", "Button", _box(PAPER.lightened(0.2), PINK, 4, 2))
	# solo il bordo: con l'ombra il riquadro trasparente riempiva di scuro il bottone selezionato
	var focus := _box(Color(0, 0, 0, 0), Color("fff35c"), 4, 0, 14)
	focus.shadow_size = 0
	focus.draw_center = false
	focus.expand_margin_left = 3
	focus.expand_margin_right = 3
	focus.expand_margin_top = 3
	focus.expand_margin_bottom = 3
	t.set_stylebox("focus", "Button", focus)
	t.set_stylebox("disabled", "Button", _box(PAPER, Color("4a3a7a")))
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(k, "Button", TEXT)
	t.set_color("font_disabled_color", "Button", Color("8a83a8"))
	t.set_color("font_outline_color", "Button", INK)
	t.set_constant("outline_size", "Button", 6)
	t.set_stylebox("panel", "PanelContainer", _box(PAPER, PINK, 5, 8, 18))
	t.set_color("font_color", "Label", TEXT)
	t.set_stylebox("slider", "HSlider", _box(Color("3a2470"), VIOLET, 2, 0, 6))
	t.set_stylebox("normal", "LineEdit", _box(Color("140a30"), VIOLET, 3, 0, 8))
	t.set_stylebox("focus", "LineEdit", _box(Color(0, 0, 0, 0), Color("fff35c"), 3, 0, 8))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", Color("8a7fb8"))
	return t


## Le dimensioni pensate per il font a pixel, tradotte per Lilita One.
static func _fs(size: int) -> int:
	return {8: 14, 16: 19, 32: 36, 40: 44, 72: 80}.get(size, size)


func _label(text: String, size := 16, col := TEXT, outline := 0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", _fs(size))
	l.add_theme_color_override("font_color", col)
	if outline > 0:
		l.add_theme_constant_override("outline_size", outline)
		l.add_theme_color_override("font_outline_color", INK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _button(text: String, size := 16, cb: Callable = Callable(), bg := PAPER) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", _fs(size))
	if bg != PAPER:
		# bottone colorato: pieno al neon, contorno scuro, testo scuro (leggibile anche selezionato)
		b.add_theme_stylebox_override("normal", _box(bg, INK, 4))
		b.add_theme_stylebox_override("hover", _box(bg.lightened(0.25), INK, 4))
		b.add_theme_stylebox_override("hover_pressed", _box(bg.darkened(0.1), INK, 4, 2))
		b.add_theme_stylebox_override("pressed", _box(bg.darkened(0.1), INK, 4, 2))
		for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(k, INK)
		b.add_theme_constant_override("outline_size", 0)
	if cb.is_valid():
		b.pressed.connect(func():
			Sfx.play("ui2")
			cb.call())
	b.focus_entered.connect(func(): Sfx.play("ui", 0.5))
	return b


func _center(c: Control, pos: Vector2, size: Vector2) -> void:
	c.position = pos - size * 0.5
	c.size = size


# --- Titolo -----------------------------------------------------------------------------------------------
func _build_title() -> void:
	title = Control.new()
	title.set_anchors_preset(Control.PRESET_FULL_RECT)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(title)
	var word := "PIXELISH"
	for i in word.length():
		var l := _label(word[i], 72, Color.from_hsv(fposmod(0.9 + i * 0.1, 1.0), 0.55, 1.0), 14)
		l.size = Vector2(70, 90)
		l.position = Vector2(480 - word.length() * 35 + i * 70, 22)
		title.add_child(l)
		logo_letters.append(l)
	var sub := _label("corri a ritmo, salta sul tempo", 16, Color.WHITE, 8)
	_center(sub, Vector2(480, 118), Vector2(600, 24))
	title.add_child(sub)

	var card := PanelContainer.new()
	_center(card, Vector2(480, 214), Vector2(440, 124))
	title.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	card.add_child(v)
	card_name = _label("", 32)
	v.add_child(card_name)
	card_diff = _label("", 16, Color("ff4f8b"))
	v.add_child(card_diff)
	card_stats = _label("", 16)
	v.add_child(card_stats)
	var ch := HBoxContainer.new()
	ch.alignment = BoxContainer.ALIGNMENT_CENTER
	ch.add_theme_constant_override("separation", 10)
	v.add_child(ch)
	for i in 3:
		var tr := TextureRect.new()
		tr.texture = coin_off
		tr.custom_minimum_size = Vector2(24, 24)
		tr.stretch_mode = TextureRect.STRETCH_SCALE
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ch.add_child(tr)
		card_coins.append(tr)

	var left := _button("<", 32, func(): _shift_level(-1))
	_center(left, Vector2(212, 214), Vector2(56, 64))
	title.add_child(left)
	var right := _button(">", 32, func(): _shift_level(1))
	_center(right, Vector2(748, 214), Vector2(56, 64))
	title.add_child(right)

	play_btn = _button("GIOCA", 32, func(): play_pressed.emit(false), Color("3df0b8"))
	_center(play_btn, Vector2(400, 348), Vector2(220, 64))
	title.add_child(play_btn)
	var pr := _button("PRATICA", 16, func(): play_pressed.emit(true))
	_center(pr, Vector2(600, 348), Vector2(150, 64))
	title.add_child(pr)

	var sk := HBoxContainer.new()
	sk.alignment = BoxContainer.ALIGNMENT_CENTER
	sk.add_theme_constant_override("separation", 10)
	_center(sk, Vector2(480, 508), Vector2(440, 48))
	title.add_child(sk)
	sk.add_child(_button("<", 16, func(): _shift_skin(-1)))
	skin_prev = TextureRect.new()
	skin_prev.custom_minimum_size = Vector2(40, 40)
	skin_prev.stretch_mode = TextureRect.STRETCH_SCALE
	skin_prev.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	skin_prev.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sk.add_child(skin_prev)
	skin_label = _label("", 16, Color.WHITE, 8)
	skin_label.custom_minimum_size = Vector2(220, 40)
	skin_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sk.add_child(skin_label)
	sk.add_child(_button(">", 16, func(): _shift_skin(1)))

	var opt := _button("Opzioni", 16, func(): show_screen("options"))
	opt.position = Vector2(12, 490)
	opt.size = Vector2(120, 38)
	title.add_child(opt)
	total_label = _label("", 16, Color.WHITE, 8)
	total_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	total_label.position = Vector2(700, 488)
	total_label.size = Vector2(248, 40)
	title.add_child(total_label)
	var hint_text := "Tocca lo schermo per saltare, tieni premuto per saltare di fila." if DisplayServer.is_touchscreen_available() else "Spazio, freccia su, clic o tocco: salta. Tieni premuto per saltare di fila."
	hint = _label(hint_text, 8, Color.WHITE, 6)
	_center(hint, Vector2(480, 140), Vector2(900, 16))
	title.add_child(hint)


func _shift_level(d: int) -> void:
	G.level_idx = posmod(G.level_idx + d, G.LEVELS.size())
	G.save()
	refresh_title()
	level_changed.emit(G.level_idx)


func _shift_skin(d: int) -> void:
	var idx := 0
	for i in G.SKINS.size():
		if G.SKINS[i]["id"] == G.skin:
			idx = i
	for k in G.SKINS.size():
		idx = posmod(idx + d, G.SKINS.size())
		if G.skin_unlocked(G.SKINS[idx]):
			break
	G.skin = G.SKINS[idx]["id"]
	G.save()
	refresh_title()
	if game and game.lv:
		game._make_textures()


func refresh_title() -> void:
	var l: Dictionary = G.LEVELS[G.level_idx]
	var p := G.lp(l["id"])
	card_name.text = l["name"]
	card_diff.text = "%s  %s" % [l["diff"], "*".repeat(int(l["stars"]))]
	card_stats.text = "Record %d%%   Pratica %d%%   Tentativi %d" % [int(p["best"]), int(p["practice"]), int(p["attempts"])]
	for i in 3:
		(card_coins[i] as TextureRect).texture = coin_tex if p["coins"][i] else coin_off
	var s := G.skin_def()
	skin_prev.texture = Art.hero(s["id"])
	var locked := 0
	for k in G.SKINS:
		if not G.skin_unlocked(k):
			locked += 1
	skin_label.text = "Pixel: %s" % s["name"]
	if locked > 0:
		var nxt := 99
		for k in G.SKINS:
			if not G.skin_unlocked(k):
				nxt = mini(nxt, int(k["coins"]))
		skin_label.text += "\nla prossima a %d %s" % [nxt, "moneta" if nxt == 1 else "monete"]
	total_label.text = "Monete %d/9\nPunti %s" % [G.total_coins(), str(G.total_score())]


# --- HUD --------------------------------------------------------------------------------------------------
func _build_hud() -> void:
	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hud)
	bar_back = ColorRect.new()
	bar_back.color = Color(INK, 0.55)
	_center(bar_back, Vector2(480, 22), Vector2(408, 16))
	bar_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(bar_back)
	bar_fill = ColorRect.new()
	bar_fill.color = Color("3df0b8")
	bar_fill.position = bar_back.position + Vector2(4, 4)
	bar_fill.size = Vector2(0, 8)
	bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(bar_fill)
	pct_label = _label("0%", 16, Color.WHITE, 8)
	pct_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	pct_label.position = Vector2(694, 12)
	pct_label.size = Vector2(80, 20)
	hud.add_child(pct_label)
	var pb := _button("II", 16, func(): pause_pressed.emit())
	pb.focus_mode = Control.FOCUS_NONE
	pb.position = Vector2(900, 8)
	pb.size = Vector2(48, 40)
	hud.add_child(pb)
	practice_tag = _label("PRATICA", 16, Color("3df0b8"), 8)
	practice_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	practice_tag.position = Vector2(16, 12)
	practice_tag.size = Vector2(200, 20)
	hud.add_child(practice_tag)
	cp_box = HBoxContainer.new()
	cp_box.position = Vector2(16, 480)
	cp_box.add_theme_constant_override("separation", 8)
	hud.add_child(cp_box)
	var add := _button("+ checkpoint (Z)", 8, func(): checkpoint.emit(true), Color("3df0b8"))
	add.focus_mode = Control.FOCUS_NONE
	cp_box.add_child(add)
	var rem := _button("- togli (X)", 8, func(): checkpoint.emit(false))
	rem.focus_mode = Control.FOCUS_NONE
	cp_box.add_child(rem)
	popup = _label("", 40, Color.WHITE, 12)
	_center(popup, Vector2(480, 200), Vector2(800, 60))
	hud.add_child(popup)


func show_popup(text: String, col := Color.WHITE) -> void:
	popup.text = text
	popup.add_theme_color_override("font_color", col)
	popup_t = 1.1


# --- Pausa --------------------------------------------------------------------------------------------------
func _panel(title_text: String, size: Vector2) -> Array:
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(holder)
	var dim := ColorRect.new()
	dim.color = Color(INK, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_child(dim)
	var p := PanelContainer.new()
	_center(p, Vector2(480, 270), size)
	holder.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	p.add_child(v)
	v.add_child(_label(title_text, 32))
	return [holder, v]


func _build_pause() -> void:
	var r := _panel("PAUSA", Vector2(360, 330))
	pause_panel = r[0]
	var v: VBoxContainer = r[1]
	var cont := _button("Continua", 16, func(): resume_pressed.emit(), Color("3df0b8"))
	v.add_child(cont)
	v.add_child(_button("Ricomincia (R)", 16, func(): restart_pressed.emit()))
	pause_practice_btn = _button("Pratica: no", 16, func(): practice_toggled.emit())
	v.add_child(pause_practice_btn)
	v.add_child(_button("Livelli", 16, func(): menu_pressed.emit()))


func _build_done() -> void:
	var r := _panel("LIVELLO COMPLETATO!", Vector2(520, 430))
	done_panel = r[0]
	var v: VBoxContainer = r[1]
	done_stats = _label("", 16)
	v.add_child(done_stats)
	var ch := HBoxContainer.new()
	ch.alignment = BoxContainer.ALIGNMENT_CENTER
	ch.add_theme_constant_override("separation", 14)
	v.add_child(ch)
	for i in 3:
		var tr := TextureRect.new()
		tr.texture = coin_off
		tr.custom_minimum_size = Vector2(40, 40)
		tr.stretch_mode = TextureRect.STRETCH_SCALE
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ch.add_child(tr)
		done_coins.append(tr)
	rank_label = _label("", 8, Color("b9a8ff"))
	v.add_child(rank_label)
	board_label = _label("", 16, TEXT)
	v.add_child(board_label)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 12)
	v.add_child(h)
	next_btn = _button("Avanti", 16, func(): next_pressed.emit(), Color("3df0b8"))
	h.add_child(next_btn)
	h.add_child(_button("Rigioca", 16, func(): restart_pressed.emit()))
	h.add_child(_button("Livelli", 16, func(): menu_pressed.emit()))


func show_done(attempts: int, jumps: int, got: Array, practice: bool) -> void:
	done_stats.text = ("Pratica finita!\n" if practice else "") + "Tentativi %d    Salti %d" % [attempts, jumps]
	for i in 3:
		(done_coins[i] as TextureRect).texture = coin_tex if got[i] else coin_off
	rank_label.text = _rank_text
	board_label.text = ""
	Scores.board(self)
	next_btn.visible = G.level_idx < G.LEVELS.size() - 1
	show_screen("done")


func on_rank(rank: int) -> void:
	if rank > 0:
		_rank_text = "Classifica della serie: %d° posto" % rank
		rank_label.text = _rank_text
		Scores.board(self)


## Le prime 5 della classifica con i nick (la tua riga dice TU).
func on_board(rows: Array) -> void:
	var lines := PackedStringArray()
	for r in rows:
		var nm := str(r.get("name", "")).left(14)
		if bool(r.get("me", false)):
			nm = "TU (%s)" % nm.left(9)
		lines.append("%d. %s  %d" % [int(r.get("rank", 0)), nm, int(r.get("score", 0))])
	board_label.text = "\n".join(lines)


func _build_options() -> void:
	var r := _panel("OPZIONI", Vector2(460, 380))
	options_panel = r[0]
	var v: VBoxContainer = r[1]
	for k in [["Musica", "music_vol"], ["Effetti", "sfx_vol"]]:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		v.add_child(h)
		var l := _label(k[0], 16)
		l.custom_minimum_size = Vector2(120, 24)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		h.add_child(l)
		var s := HSlider.new()
		s.min_value = 0.0
		s.max_value = 1.0
		s.step = 0.05
		s.value = G.get(k[1])
		s.custom_minimum_size = Vector2(240, 24)
		var key: String = k[1]
		s.value_changed.connect(func(val):
			G.set(key, val)
			G.save()
			if key == "sfx_vol":
				Sfx.play("jump"))
		h.add_child(s)
	var nh := HBoxContainer.new()
	nh.add_theme_constant_override("separation", 12)
	v.add_child(nh)
	var nl := _label("Nick", 16)
	nl.custom_minimum_size = Vector2(120, 24)
	nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	nh.add_child(nl)
	nick_edit = LineEdit.new()
	nick_edit.max_length = 16
	nick_edit.placeholder_text = "in classifica"
	nick_edit.custom_minimum_size = Vector2(240, 30)
	nick_edit.add_theme_font_override("font", font)
	nick_edit.add_theme_font_size_override("font_size", 16)
	nick_edit.text = G.nick
	nick_edit.text_submitted.connect(func(_t): _save_nick(); nick_edit.release_focus())
	nick_edit.focus_exited.connect(_save_nick)
	nh.add_child(nick_edit)
	var mute := _button("Audio: " + ("spento" if G.muted else "acceso") + " (M)", 16)
	mute.pressed.connect(func():
		toggle_mute()
		mute.text = "Audio: " + ("spento" if G.muted else "acceso") + " (M)")
	v.add_child(mute)
	v.add_child(_button("Chiudi", 16, func(): show_screen("title"), Color("3df0b8")))


func _save_nick() -> void:
	var n := nick_edit.text.strip_edges().left(16)
	if n == G.nick:
		return
	G.nick = n
	G.save()
	Scores.set_nick(n)


func toggle_mute() -> void:
	G.muted = not G.muted
	Sfx.apply_volume()
	G.save()


# --- Schermate ------------------------------------------------------------------------------------------
var screen := ""


func show_screen(name: String) -> void:
	screen = name
	title.visible = name == "title"
	hud.visible = name in ["hud", "pause", "done"]
	pause_panel.visible = name == "pause"
	done_panel.visible = name == "done"
	options_panel.visible = name == "options"
	if name == "title":
		refresh_title()
		play_btn.grab_focus.call_deferred()
	elif name == "pause":
		var b: Button = pause_panel.get_child(1).get_child(0).get_child(1)
		b.grab_focus.call_deferred()
	elif name == "done":
		(next_btn if next_btn.visible else done_panel.get_child(1).get_child(0).get_child(3).get_child(1)).grab_focus.call_deferred()


func _process(delta: float) -> void:
	_t += delta
	var pulse := game.beat_pulse() if game else 0.0
	if title.visible:
		for i in logo_letters.size():
			var l: Label = logo_letters[i]
			var ph := fposmod(_t * (game.bpm / 60.0 if game else 2.0) - i * 0.125, 1.0)
			l.position.y = 22.0 - 10.0 * exp(-ph * 6.0)
			l.add_theme_color_override("font_color", Color.from_hsv(fposmod(_t * 0.15 + i * 0.1, 1.0), 0.5, 1.0))
	if hud.visible and game and game.sim:
		var p := game.sim.progress()
		bar_fill.size.x = 400.0 * p
		bar_fill.color = Color("3df0b8").lerp(Color("fff36b"), pulse * 0.5)
		pct_label.text = "%d%%" % game.progress_pct()
		practice_tag.visible = game.practice
		cp_box.visible = game.practice and screen == "hud"
		pause_practice_btn.text = "Pratica: " + ("sì" if game.practice else "no")
	if popup_t > 0.0:
		popup_t -= delta
		popup.modulate.a = clampf(popup_t * 3.0, 0.0, 1.0)
		popup.scale = Vector2.ONE * (1.0 + 0.1 * clampf((popup_t - 0.9) * 5.0, 0.0, 1.0))
	else:
		popup.modulate.a = 0.0
