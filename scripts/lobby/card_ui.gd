@tool
class_name CardUI
extends RefCounted
## Builds the casino-style cards and tokens used everywhere in the lobby:
##   character_card  playing card with the character's art, deck suit and name
##   perk_card       a tonic: a bottle of drink branded with the perk's icon
##   item_token      round chip-style token for items
##   card_back       face-down card in the deck colour (empty slots)
## Every builder returns a Button so it can be clicked/hovered directly.

const FACE := Color(0.93, 0.9, 0.82)
const INK := Color(0.1, 0.07, 0.08)
const GOLD := Color(1.0, 0.8, 0.35)
const KILLER_RED := Color(0.72, 0.1, 0.12)
const SURV_BLUE := Color(0.2, 0.38, 0.7)


## The Catalog autoload, or null inside the editor (the Workshop previews cards there).
static func _catalog() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null("Catalog") if tree else null


static func _chapter_of(r: Resource) -> ChapterData:
	var c := _catalog()
	if c:
		return c.chapter_of(r)
	# in the editor (no Catalog): the chapter.tres in a folder above the card
	var dir := r.resource_path.get_base_dir()
	while dir.begins_with("res://chapters/"):
		var p := dir.path_join("chapter.tres")
		if ResourceLoader.exists(p):
			var ch = load(p)
			return ch if ch is ChapterData else null
		dir = dir.get_base_dir()
	return null


static func _style(bg: Color, border: Color, width: int, radius := 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(2, 4)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


static func _button(size: Vector2, face: Color, border: Color, selected := false) -> Button:
	var b := Button.new()
	b.custom_minimum_size = size
	b.focus_mode = Control.FOCUS_NONE
	var w := 4 if selected else 2
	var bc := GOLD if selected else border
	b.add_theme_stylebox_override("normal", _style(face, bc, w))
	b.add_theme_stylebox_override("hover", _style(face.lightened(0.06), GOLD, w))
	b.add_theme_stylebox_override("pressed", _style(face.darkened(0.06), GOLD, w))
	b.add_theme_stylebox_override("disabled", _style(face.darkened(0.3), border.darkened(0.4), w))
	return b


static func label(text: String, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.clip_text = true
	return l


static func _fill(parent: Control) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 7
	v.offset_right = -7
	v.offset_top = 6
	v.offset_bottom = -6
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(v)
	return v


## The back of every face-down card: drop your own PNG here (500x700) to use it.
const CARD_BACK_PNG := "res://art/card_back.png"


## A whole-picture PNG (tonic, chip) filling its slot; brighter when picked.
static func _png(tex: Texture2D, selected: bool) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if selected:
		tr.modulate = Color(1.25, 1.18, 0.9)
	return tr


## The suit on a character's card comes from the suite (skin) shown, else the
## character's default suite. "" = no suit.
static func _suit_of(d: CharacterData, skin: SkinData) -> String:
	if skin and skin.suit != "":
		return skin.suit
	var cat := _catalog()
	if cat and cat.has_method("default_skin"):
		var ds = cat.default_skin(d.id)
		if ds is SkinData:
			return (ds as SkinData).suit
	return ""


## A chapter's deck box: its PNG, or a drawn box in the deck colour with its first letter.
static func deck_icon(ch: ChapterData, size: Vector2) -> Control:
	var tex: Texture2D = ch.get("icon") if ch else null
	if tex:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.custom_minimum_size = size
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.tooltip_text = ch.display_name
		return tr
	var d := DeckBox.new()
	d.color = ch.deck_color if ch else Color(0.4, 0.1, 0.15)
	d.text = ch.display_name.left(1).to_upper() if ch else "?"
	d.custom_minimum_size = size
	d.tooltip_text = ch.display_name if ch else ""
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return d


static func _corner_icon(card: Control, ch: ChapterData, size: Vector2) -> void:
	var s := size.x * 0.13
	var ic := deck_icon(ch, Vector2(s, s))
	ic.position = Vector2(size.x - s - size.x * 0.07, size.y * 0.035)
	ic.size = Vector2(s, s)
	card.add_child(ic)


## A whole card that is just your PNG.
static func _face_card(face: Texture2D, size: Vector2, selected: bool) -> Button:
	var b := Button.new()
	b.custom_minimum_size = size
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	var img := _png(face, selected)
	img.set_anchors_preset(Control.PRESET_FULL_RECT)
	b.add_child(img)
	return b


## A card built from the chapter's frame PNG: the art fills the card, the frame
## goes on top, the name sits on the frame's bottom banner.
static func _framed_card(frame: Texture2D, art: Texture2D, col: Color, title: String, sub: String, corner: String, size: Vector2, selected: bool) -> Button:
	var b := Button.new()
	b.custom_minimum_size = size
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	var a := _art(art, col, "")
	a.set_anchors_preset(Control.PRESET_FULL_RECT)
	if a is TextureRect:
		(a as TextureRect).stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	b.add_child(a)
	var f := TextureRect.new()
	f.texture = frame
	f.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	f.stretch_mode = TextureRect.STRETCH_SCALE
	f.set_anchors_preset(Control.PRESET_FULL_RECT)
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(f)
	var c := label(corner, int(size.x * 0.085), INK, HORIZONTAL_ALIGNMENT_LEFT)
	c.position = Vector2(size.x * 0.07, size.y * 0.035)
	b.add_child(c)
	var n := label(title.to_upper(), int(size.x * 0.085), INK)
	n.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	n.offset_top = -size.y * 0.135
	n.offset_bottom = -size.y * 0.07
	b.add_child(n)
	if sub != "":
		var s2 := label(sub, int(size.x * 0.055), INK.lightened(0.3))
		s2.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		s2.offset_top = -size.y * 0.075
		s2.offset_bottom = -size.y * 0.03
		b.add_child(s2)
	if selected:
		b.modulate = Color(1.2, 1.15, 0.9)
	return b


static func _art(tex: Texture2D, fallback_color: Color, fallback_text: String) -> Control:
	if tex:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return tr
	# no art yet: a framed silhouette in the character colour
	var p := Panel.new()
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = fallback_color.darkened(0.35)
	sb.border_color = INK
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(4)
	p.add_theme_stylebox_override("panel", sb)
	var sil := Silhouette.new()
	sil.color = fallback_color.lightened(0.25)
	sil.set_anchors_preset(Control.PRESET_FULL_RECT)
	sil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(sil)
	var l := label(fallback_text, 13, Color(1, 1, 1, 0.75))
	l.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	l.offset_top = -22
	l.offset_left = -60
	l.offset_right = 60
	p.add_child(l)
	return p


## Playing card for a killer or survivor.
static func character_card(d: CharacterData, skin: SkinData = null, size := Vector2(170, 240), selected := false) -> Button:
	var ch: ChapterData = _chapter_of(d)
	var deck_col: Color = ch.deck_color if ch else Color(0.4, 0.1, 0.15)
	var suit := _suit_of(d, skin)
	var rank := "K" if d.is_killer() else "S"
	var art: Texture2D = skin.card_art if skin and skin.card_art else d.card_art
	var col: Color = skin.body_color if skin else d.body_color
	var sub := (skin.display_name + " · " if skin and not skin.is_default else "") + (ch.display_name if ch else "")
	var face = skin.get("card_face") if skin else null
	if not (face is Texture2D):
		face = d.get("card_face")
	if face is Texture2D:
		return _face_card(face, size, selected)       # your own whole card PNG
	var frame = ch.get("card_frame") if ch else null
	if frame is Texture2D:
		var fc := _framed_card(frame, art, col, d.display_name, sub, ("%s %s" % [rank, suit]).strip_edges(), size, selected)
		_corner_icon(fc, ch, size)
		return fc
	var b := _button(size, FACE, deck_col.darkened(0.2), selected)
	var v := _fill(b)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)
	var role_col := KILLER_RED if d.is_killer() else SURV_BLUE
	top.add_child(label("%s %s" % [rank, suit], 15, role_col, HORIZONTAL_ALIGNMENT_LEFT))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(spacer)
	top.add_child(label("KILLER" if d.is_killer() else "SURVIVOR", 10, role_col, HORIZONTAL_ALIGNMENT_RIGHT))
	top.add_child(deck_icon(ch, Vector2(18, 18)))
	v.add_child(_art(art, col, ""))
	var name_l := label(d.display_name.to_upper(), 16 if size.x >= 150 else 12, INK)
	v.add_child(name_l)
	v.add_child(label(sub, 10, INK.lightened(0.35)))
	b.tooltip_text = ""
	return b


## A tonic (perk) is a drink: a square bottle of drink in the chapter's colour
## (or the tonic's drink colour), branded with the perk's icon.
static func perk_card(p: PerkData, size := Vector2(110, 150), selected := false) -> Button:
	var ch: ChapterData = _chapter_of(p)
	var deck_col: Color = ch.deck_color if ch else Color(0.45, 0.2, 0.5)
	var b := Button.new()
	b.custom_minimum_size = size
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	var v := _fill(b)
	var own = p.get("art")
	if own is Texture2D:
		# your own tonic PNG
		v.add_child(_png(own, selected))
		var n0 := label(p.display_name, 12 if size.x >= 100 else 10, Color(0.95, 0.92, 0.85))
		n0.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(n0)
		return b
	var bottle := Bottle.new()
	var drink = p.get("drink_color")
	bottle.color = drink if drink is Color and (drink as Color).a > 0.01 else deck_col
	bottle.icon = p.icon
	bottle.letter = p.display_name.left(1).to_upper()
	bottle.title = p.display_name
	bottle.symbol = symbol_for("%s %s" % [p.id, p.display_name])
	if bottle.symbol == "":
		bottle.symbol = symbol_for(p.description)
	bottle.shape = "flask" if p.role == CharacterData.Role.KILLER else ("round" if p.role == CharacterData.Role.SURVIVOR else "tall")
	bottle.selected = selected
	bottle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bottle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(bottle)
	var n := label(p.display_name, 12 if size.x >= 100 else 10, Color(0.95, 0.92, 0.85))
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.clip_text = false
	v.add_child(n)
	b.mouse_entered.connect(bottle.set_hover.bind(true))
	b.mouse_exited.connect(bottle.set_hover.bind(false))
	return b


## Round chip token for an item.
static func item_token(it: ItemData, size := Vector2(110, 130), selected := false) -> Button:
	var b := Button.new()
	b.custom_minimum_size = size
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	var v := _fill(b)
	var own = it.get("art")
	if own is Texture2D:
		# your own chip PNG
		v.add_child(_png(own, selected))
		v.add_child(label(it.display_name, 12, Color(0.95, 0.92, 0.85)))
		return b
	var tok := Token.new()
	tok.color = it.token_color
	tok.icon = it.icon
	tok.text = it.display_name.left(2).to_upper()
	tok.selected = selected
	tok.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tok.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(tok)
	v.add_child(label(it.display_name, 12, Color(0.95, 0.92, 0.85)))
	b.mouse_entered.connect(func(): tok.hover = true; tok.queue_redraw())
	b.mouse_exited.connect(func(): tok.hover = false; tok.queue_redraw())
	return b


## Skin swatch card.
static func skin_card(s: SkinData, size := Vector2(110, 150), selected := false) -> Button:
	var ch: CharacterData = _catalog().character(s.character_id) if _catalog() else null
	var sface = s.get("card_face")
	if not (sface is Texture2D) and ch:
		sface = ch.get("card_face")
	if sface is Texture2D:
		return _face_card(sface, size, selected)
	var chap: ChapterData = _chapter_of(ch) if ch else _chapter_of(s)
	var frame = chap.get("card_frame") if chap else null
	if frame is Texture2D:
		return _framed_card(frame, s.card_art if s.card_art else (ch.card_art if ch else null), s.body_color, s.display_name,
				ch.display_name if ch else s.character_id, ("SUITE " + s.suit).strip_edges(), size, selected)
	var b := _button(size, FACE, s.body_color.darkened(0.3), selected)
	var v := _fill(b)
	v.add_child(label(("SUITE  " + s.suit).strip_edges(), 9, INK.lightened(0.3)))
	v.add_child(_art(s.card_art if s.card_art else (ch.card_art if ch else null), s.body_color, ""))
	v.add_child(label(s.display_name, 11, INK))
	v.add_child(label(ch.display_name if ch else s.character_id, 9, INK.lightened(0.35)))
	return b


## Face-down card (empty slot / locked).
static func card_back(size: Vector2, deck_col := Color(0.35, 0.08, 0.15), text := "") -> Button:
	if ResourceLoader.exists(CARD_BACK_PNG):
		# your own card back
		var bb := Button.new()
		bb.custom_minimum_size = size
		bb.flat = true
		bb.focus_mode = Control.FOCUS_NONE
		var img := _png(load(CARD_BACK_PNG), false)
		img.stretch_mode = TextureRect.STRETCH_SCALE
		img.set_anchors_preset(Control.PRESET_FULL_RECT)
		bb.add_child(img)
		if text != "":
			var l0 := label(text, 12, GOLD)
			l0.set_anchors_preset(Control.PRESET_FULL_RECT)
			l0.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			bb.add_child(l0)
		return bb
	var b := _button(size, deck_col.darkened(0.3), GOLD.darkened(0.45))
	var pat := CardBack.new()
	pat.color = deck_col
	pat.set_anchors_preset(Control.PRESET_FULL_RECT)
	pat.offset_left = 8
	pat.offset_top = 8
	pat.offset_right = -8
	pat.offset_bottom = -8
	pat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(pat)
	if text != "":
		var l := label(text, 12, GOLD)
		l.set_anchors_preset(Control.PRESET_CENTER)
		l.offset_left = -size.x * 0.5
		l.offset_right = size.x * 0.5
		l.offset_top = -10
		l.offset_bottom = 10
		b.add_child(l)
	return b


## Portrait used on the results screen (greyed when the survivor died).
static func mini_portrait(tex: Texture2D, col: Color, name: String, size: Vector2, grey := false) -> Control:
	var p := PanelContainer.new()
	p.custom_minimum_size = size
	p.add_theme_stylebox_override("panel", _style(FACE, INK, 2, 8))
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	var a := _art(tex, col, "")
	v.add_child(a)
	v.add_child(label(name, 12, INK))
	if grey:
		p.modulate = Color(0.55, 0.5, 0.55)
	return p


## Price tag: cash and gold. (The profile still stores them as bloodpoints /
## shards so old saves keep working; only the names on screen changed.)
static func price_label(bp: int, sh: int) -> Label:
	var parts := []
	if bp > 0:
		parts.append(money(bp))
	if sh > 0:
		parts.append(gold(sh))
	return label("ON THE HOUSE" if parts.is_empty() else "  ".join(parts), 13, GOLD)


## $12,500
static func money(n: int) -> String:
	return ("-$" if n < 0 else "$") + _thousands(n)


## +$1,200 / -$300
static func money_signed(n: int) -> String:
	return ("+" if n >= 0 else "") + money(n)


## ◆ 500 gold
static func gold(n: int) -> String:
	return "◆ %d gold" % n


static func _thousands(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return ("-" if n < 0 else "") + s + out


# ---------------------------------------------------------------- drawn pieces
class Diamond extends Control:
	var color := Color.WHITE
	var text := ""

	func _draw() -> void:
		if size.x < 8.0 or size.y < 8.0:
			return
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.45
		var pts := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)])
		draw_colored_polygon(pts, Color(0.22, 0.16, 0.12))
		pts.append(pts[0])
		draw_polyline(pts, color.lightened(0.3), 3.0)
		draw_string(ThemeDB.fallback_font, c + Vector2(-r, r * 0.3), text, HORIZONTAL_ALIGNMENT_CENTER, r * 2, int(r * 0.9), Color(0.95, 0.92, 0.85))


class Token extends Control:
	var color := Color.RED
	var icon: Texture2D
	var text := ""
	var selected := false
	var hover := false

	func _draw() -> void:
		if size.x < 8.0 or size.y < 8.0:
			return
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.46
		draw_circle(c + Vector2(2, 4), r, Color(0, 0, 0, 0.4))
		draw_circle(c, r, color.darkened(0.15))
		for i in 8:   # edge inserts like a casino chip
			var a := i * TAU / 8.0
			draw_arc(c, r * 0.88, a - 0.14, a + 0.14, 6, Color(0.95, 0.93, 0.88), r * 0.2)
		draw_circle(c, r * 0.68, color.darkened(0.45))
		draw_arc(c, r * 0.68, 0, TAU, 48, Color(0.95, 0.93, 0.88, 0.8), 2.0)
		if icon:
			var s := r * 1.1
			draw_texture_rect(icon, Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), false)
		else:
			draw_string(ThemeDB.fallback_font, c + Vector2(-r, r * 0.22), text, HORIZONTAL_ALIGNMENT_CENTER, r * 2, int(r * 0.55), Color(0.97, 0.95, 0.9))
		if selected or hover:
			draw_arc(c, r + 3, 0, TAU, 64, Color(1.0, 0.8, 0.35), 3.0)


class CardBack extends Control:
	var color := Color(0.35, 0.08, 0.15)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), color.darkened(0.2))
		var step := 14.0
		var line_col := Color(1.0, 0.8, 0.35, 0.18)
		var n := int((size.x + size.y) / step)
		for i in n:
			var o := i * step
			draw_line(Vector2(o, 0), Vector2(o - size.y, size.y), line_col, 1.0)
			draw_line(Vector2(o - size.y, 0), Vector2(o, size.y), line_col, 1.0)
		draw_rect(Rect2(Vector2(4, 4), size - Vector2(8, 8)), Color(1.0, 0.8, 0.35, 0.5), false, 1.5)


class Silhouette extends Control:
	var color := Color.WHITE

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var c := Vector2(w * 0.5, h * 0.36)
		draw_circle(c, minf(w, h) * 0.14, color)
		var body := PackedVector2Array([
			Vector2(w * 0.24, h), Vector2(w * 0.3, h * 0.6), Vector2(w * 0.5, h * 0.52),
			Vector2(w * 0.7, h * 0.6), Vector2(w * 0.76, h)])
		draw_colored_polygon(body, color)


## A tonic's bottle: a square glass body full of the drink, a cap on top, and
## the perk's icon (the whole badge) stuck on the front, tilted, as its branding.
class Bottle extends Control:
	var color := Color(0.45, 0.2, 0.5)
	var icon: Texture2D
	var letter := ""
	var title := ""
	var symbol := ""             # temp label picture (see CardUI.symbol_for)
	var shape := "tall"          # kept for callers; every tonic uses the same bottle
	var selected := false
	var hover := false

	func set_hover(on: bool) -> void:
		hover = on
		queue_redraw()

	## Turn the label (degrees). 0 = straight, like a neatly applied label.
	const LABEL_TILT := 0.0

	func _draw() -> void:
		if size.x < 12.0 or size.y < 12.0:
			return
		var h := minf(size.y, size.x * 1.25)
		var w := h / 1.25
		var x0 := (size.x - w) * 0.5
		var y0 := (size.y - h) * 0.5
		var cap := Rect2(x0 + w * 0.3, y0 + h * 0.02, w * 0.4, h * 0.19)
		var body := Rect2(x0 + w * 0.02, y0 + h * 0.2, w * 0.96, h * 0.78)
		var rr := w * 0.06
		var pts := PackedVector2Array()
		var corners := [[body.end.x - rr, body.position.y + rr, -PI * 0.5], [body.end.x - rr, body.end.y - rr, 0.0],
				[body.position.x + rr, body.end.y - rr, PI * 0.5], [body.position.x + rr, body.position.y + rr, PI]]
		for c in corners:
			for i in 5:
				var a := float(c[2]) + PI * 0.5 * i / 4.0
				pts.append(Vector2(float(c[0]) + rr * cos(a), float(c[1]) + rr * sin(a)))
		# glass and the drink
		draw_colored_polygon(pts, Color(0.75, 0.85, 0.9, 0.16))
		var level := body.position.y + body.size.y * 0.07
		var below := PackedVector2Array([Vector2(-10, level), Vector2(size.x + 10, level), Vector2(size.x + 10, size.y + 10), Vector2(-10, size.y + 10)])
		for poly in Geometry2D.intersect_polygons(pts, below):
			draw_colored_polygon(poly, color.darkened(0.1))
		draw_line(Vector2(body.position.x + rr * 0.5, level), Vector2(body.end.x - rr * 0.5, level), color.lightened(0.45), 1.5, true)
		# the label: the perk's icon, stuck flat on the front of the bottle
		var sz := minf(body.size.x, body.size.y - (level - body.position.y)) * 0.98
		var mid := Vector2(body.get_center().x, (level + body.end.y) * 0.5)
		draw_set_transform(mid, deg_to_rad(LABEL_TILT), Vector2.ONE)
		if icon:
			var ts := icon.get_size()
			var k := sz / maxf(1.0, maxf(ts.x, ts.y))
			var ds := ts * k
			draw_texture_rect(icon, Rect2(-ds * 0.5, ds), false)     # the perk's own image, untouched
		else:
			# temp label until the tonic gets its own art: an old apothecary label
			var lw := sz * 0.86
			var lh := sz * 0.9
			var lab := Rect2(-lw * 0.5, -lh * 0.5, lw, lh)
			var ink := color.darkened(0.55)
			draw_rect(lab, Color(0.92, 0.87, 0.74))
			draw_rect(lab.grow(-lw * 0.05), ink, false, maxf(1.0, lw * 0.018))
			draw_rect(lab.grow(-lw * 0.09), ink, false, maxf(1.0, lw * 0.008))
			var f := ThemeDB.fallback_font
			var small := maxi(6, int(lh * 0.11))
			draw_string(f, Vector2(lab.position.x, lab.position.y + lh * 0.26), "TONIC", HORIZONTAL_ALIGNMENT_CENTER, lw, small, ink)
			draw_line(Vector2(-lw * 0.3, lab.position.y + lh * 0.31), Vector2(lw * 0.3, lab.position.y + lh * 0.31), ink, 1.0)
			# the picture says what the tonic does
			var pic := Rect2(-lw * 0.28, lab.position.y + lh * 0.33, lw * 0.56, lh * 0.42)
			if not CardUI.draw_symbol(self, symbol, pic, ink):
				var big := maxi(8, int(lh * 0.42))
				draw_string(f, Vector2(lab.position.x, lab.position.y + lh * 0.72), letter, HORIZONTAL_ALIGNMENT_CENTER, lw, big, ink)
			draw_line(Vector2(-lw * 0.3, lab.position.y + lh * 0.79), Vector2(lw * 0.3, lab.position.y + lh * 0.79), ink, 1.0)
			# its name, shrunk to fit
			var nfs := maxi(5, int(lh * 0.1))
			while nfs > 5 and f.get_string_size(title.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, nfs).x > lw * 0.82:
				nfs -= 1
			draw_string(f, Vector2(lab.position.x, lab.position.y + lh * 0.905), title.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, lw, nfs, ink)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# the glass in front of everything: a soft shine across the bottle (and label)
		var shine := PackedVector2Array([
				Vector2(body.position.x + w * 0.07, body.position.y + h * 0.04), Vector2(body.position.x + w * 0.16, body.position.y + h * 0.04),
				Vector2(body.position.x + w * 0.16, body.end.y - h * 0.04), Vector2(body.position.x + w * 0.07, body.end.y - h * 0.04)])
		draw_colored_polygon(shine, Color(1, 1, 1, 0.13))
		draw_line(Vector2(body.end.x - w * 0.06, body.position.y + h * 0.06), Vector2(body.end.x - w * 0.06, body.position.y + h * 0.3), Color(1, 1, 1, 0.2), maxf(1.5, w * 0.015), true)
		# cap
		draw_rect(cap, Color(0.16, 0.15, 0.17))
		draw_rect(Rect2(cap.position, Vector2(cap.size.x, cap.size.y * 0.2)), Color(0.28, 0.27, 0.3))
		var edge := Color(1.0, 0.8, 0.35) if (selected or hover) else Color(0.9, 0.95, 1.0, 0.6)
		var lw := 3.0 if (selected or hover) else 1.6
		draw_rect(cap, edge, false, lw * 0.75)
		var closed := pts.duplicate()
		closed.append(pts[0])
		draw_polyline(closed, edge, lw, true)


# ---------------------------------------------------------------- temp tonic pictures
## Which picture a tonic's temp label gets, from words in its id, name and text.
const SYMBOL_WORDS := [
	["bolt", ["sprint", "burst", "speed", "haste", "fast", "dash", "rush", "adrenaline"]],
	["heart", ["heal", "medic", "mend", "aid", "resilien", "recover", "life", "self-care"]],
	["shield", ["iron", "endur", "protect", "tough", "armor", "armour", "resist", "will", "guard"]],
	["eye", ["aura", "see", "sight", "reveal", "track", "spot", "watch", "swarm", "notice"]],
	["skull", ["kill", "death", "reaper", "grim", "mori", "execut", "lethal", "hex"]],
	["fist", ["strength", "brutal", "break", "smash", "power", "force"]],
	["star", ["leader", "alpha", "team", "together", "bond", "style", "rank"]],
	["target", ["weapon", "aim", "shot", "hunt", "chase", "pursu"]],
	["ear", ["quiet", "silent", "stealth", "sound", "noise", "grunt", "listen", "hear"]],
	["hook", ["hook", "carry", "sacrifice", "wiggle"]],
	["cog", ["generator", "gen", "repair", "tool", "fix", "engine"]],
]


static func symbol_for(text: String) -> String:
	var t := text.to_lower()
	for row in SYMBOL_WORDS:
		for w: String in row[1]:
			if t.contains(w):
				return str(row[0])
	return ""


## Draw a simple picture (filled, one colour) into r. False if the name is unknown.
static func draw_symbol(ci: CanvasItem, sym: String, r: Rect2, ink: Color) -> bool:
	var c := r.get_center()
	var u := minf(r.size.x, r.size.y) * 0.5          # half size
	var lw := maxf(1.5, u * 0.16)
	match sym:
		"bolt":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0.15, -1) * u, c + Vector2(-0.55, 0.1) * u, c + Vector2(-0.05, 0.1) * u,
					c + Vector2(-0.2, 1) * u, c + Vector2(0.55, -0.15) * u, c + Vector2(0.05, -0.15) * u]), ink)
		"heart":
			ci.draw_circle(c + Vector2(-0.4, -0.3) * u, u * 0.42, ink)
			ci.draw_circle(c + Vector2(0.4, -0.3) * u, u * 0.42, ink)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-0.8, -0.15) * u, c + Vector2(0.8, -0.15) * u, c + Vector2(0, 0.9) * u]), ink)
		"shield":
			var pts := PackedVector2Array([c + Vector2(-0.75, -0.9) * u, c + Vector2(0.75, -0.9) * u, c + Vector2(0.75, 0.0) * u])
			for i in 9:
				var a := float(i) / 8.0 * PI
				pts.append(c + Vector2(0.75 * cos(a), 0.0 + 0.95 * sin(a)) * u)
			pts.append(c + Vector2(-0.75, 0.0) * u)
			ci.draw_colored_polygon(pts, ink)
		"eye":
			var top := PackedVector2Array()
			for i in 17:
				var a := PI + PI * i / 16.0
				top.append(c + Vector2(cos(a), sin(a) * 0.55) * u)
			for i in range(1, 16):
				var a2 := PI * i / 16.0
				top.append(c + Vector2(cos(a2), sin(a2) * 0.55) * u)
			ci.draw_colored_polygon(top, ink)
			ci.draw_circle(c, u * 0.33, Color(0.92, 0.87, 0.74))
			ci.draw_circle(c, u * 0.18, ink)
		"skull":
			ci.draw_circle(c + Vector2(0, -0.2) * u, u * 0.72, ink)
			ci.draw_rect(Rect2(c + Vector2(-0.42, 0.25) * u, Vector2(0.84, 0.6) * u), ink)
			var paper := Color(0.92, 0.87, 0.74)
			ci.draw_circle(c + Vector2(-0.3, -0.15) * u, u * 0.2, paper)
			ci.draw_circle(c + Vector2(0.3, -0.15) * u, u * 0.2, paper)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, 0.12) * u, c + Vector2(-0.1, 0.32) * u, c + Vector2(0.1, 0.32) * u]), paper)
			for x in [-0.22, 0.0, 0.22]:
				ci.draw_line(c + Vector2(x, 0.55) * u, c + Vector2(x, 0.85) * u, paper, maxf(1.0, u * 0.07))
		"fist":
			for i in 4:
				ci.draw_rect(Rect2(c + Vector2(-0.7 + i * 0.36, -0.75) * u, Vector2(0.32, 0.55) * u), ink)
			ci.draw_rect(Rect2(c + Vector2(-0.7, -0.25) * u, Vector2(1.4, 0.75) * u), ink)
			ci.draw_rect(Rect2(c + Vector2(-0.45, 0.45) * u, Vector2(0.9, 0.5) * u), ink)
		"star":
			var sp := PackedVector2Array()
			for i in 10:
				var a := -PI * 0.5 + PI * i / 5.0
				var rad := 1.0 if i % 2 == 0 else 0.42
				sp.append(c + Vector2(cos(a), sin(a)) * u * rad)
			ci.draw_colored_polygon(sp, ink)
		"target":
			ci.draw_arc(c, u * 0.8, 0, TAU, 32, ink, lw, true)
			ci.draw_arc(c, u * 0.42, 0, TAU, 24, ink, lw, true)
			ci.draw_circle(c, u * 0.13, ink)
			for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				ci.draw_line(c + d * u * 0.55, c + d * u * 1.0, ink, lw)
		"ear":
			ci.draw_arc(c + Vector2(0.05, -0.15) * u, u * 0.6, PI, TAU + PI * 0.45, 24, ink, lw * 1.3, true)
			ci.draw_line(c + Vector2(0.4, 0.35) * u, c + Vector2(0.0, 0.9) * u, ink, lw * 1.3)
			ci.draw_arc(c + Vector2(0.05, -0.15) * u, u * 0.25, PI, TAU, 12, ink, lw, true)
			ci.draw_line(c + Vector2(-0.95, -0.95) * u, c + Vector2(0.95, 0.95) * u, ink, lw)   # crossed out: quiet
		"hook":
			ci.draw_line(c + Vector2(0.1, -1) * u, c + Vector2(0.1, 0.25) * u, ink, lw * 1.4)
			ci.draw_arc(c + Vector2(-0.25, 0.25) * u, u * 0.35, 0, PI, 16, ink, lw * 1.4, true)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-0.6, 0.25) * u, c + Vector2(-0.75, -0.1) * u, c + Vector2(-0.45, 0.0) * u]), ink)
		"cog":
			for i in 8:
				var a := TAU * i / 8.0
				ci.draw_line(c + Vector2(cos(a), sin(a)) * u * 0.5, c + Vector2(cos(a), sin(a)) * u * 0.95, ink, u * 0.28)
			ci.draw_circle(c, u * 0.62, ink)
			ci.draw_circle(c, u * 0.25, Color(0.92, 0.87, 0.74))
		_:
			return false
	return true


## A card deck box (3/4 view) in the deck's colour, for decks without their own PNG.
class DeckBox extends Control:
	var color := Color(0.4, 0.1, 0.15)
	var text := ""

	func _draw() -> void:
		var h := minf(size.y, size.x * 1.25)
		var w := h / 1.25
		if w < 6.0:
			return
		var o := Vector2((size.x - w) * 0.5, (size.y - h) * 0.5)
		var k := w / 512.0
		var p := func(x: float, y: float) -> Vector2: return o + Vector2(x, y) * k
		var ink := Color(0.12, 0.09, 0.1)
		var lw := maxf(1.0, 4.0 * k)
		var side := PackedVector2Array([p.call(400, 110), p.call(470, 60), p.call(470, 560), p.call(400, 620)])
		var top := PackedVector2Array([p.call(40, 110), p.call(110, 60), p.call(470, 60), p.call(400, 110)])
		var front := PackedVector2Array([p.call(40, 110), p.call(400, 110), p.call(400, 620), p.call(40, 620)])
		var flap := PackedVector2Array([p.call(40, 110), p.call(400, 110), p.call(386, 190), p.call(54, 190)])
		draw_colored_polygon(side, color.darkened(0.45))
		draw_colored_polygon(top, color.lightened(0.25))
		draw_colored_polygon(front, color)
		draw_colored_polygon(flap, color.lightened(0.1))
		for poly in [side, top, front, flap]:
			var c: PackedVector2Array = (poly as PackedVector2Array).duplicate()
			c.append(c[0])
			draw_polyline(c, ink, lw, true)
		var r := Rect2(p.call(62, 230), p.call(378, 598) - p.call(62, 230))
		draw_rect(r, Color(1.0, 0.85, 0.5, 0.6), false, maxf(1.0, 2.0 * k))
		var fs := int(r.size.y * 0.5)
		if fs >= 6:
			draw_string(ThemeDB.fallback_font, Vector2(r.position.x, r.get_center().y + fs * 0.35), text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, Color(1.0, 0.9, 0.7))
