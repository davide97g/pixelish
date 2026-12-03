extends SceneTree
## Foglio di controllo della grafica: build/art_sheet.png (gli sprite su fondo scuro). Senza finestre.
## godot --headless --path . --script tools/art_sheet.gd
func _init() -> void:
	var ids := ["menta", "fragola", "limone", "mirtillo", "arancia", "nuvola", "arcobaleno"]
	var sheet := Image.create(1400, 620, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("2a0b5c"))
	for i in ids.size():
		var im := Art.hero(ids[i]).get_image()
		im.clear_mipmaps()
		sheet.blend_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), Vector2i(i * 200, 0))
	var items := [Art.block(Color("33f0ff")), Art.spike(Color("ff3d8b")), Art.orb(Color("fff35c")), Art.pad(Color("fff35c")),
		Art.coin(Color("ffd23f")), Art.ground(Color("1a0838"), Color("ff4fd8")), Art.rocket(Color("3df0b8"), Color("1a8f7a"))]
	for i in items.size():
		var im: Image = (items[i] as ImageTexture).get_image()
		im.clear_mipmaps()
		sheet.blend_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), Vector2i(i * 200, 260))
	sheet.save_png("res://build/art_sheet.png")
	quit()
