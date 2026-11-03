class_name CardUI
extends RefCounted
## Builds the casino-style cards and tokens used everywhere in the lobby:
##   character_card  playing card with the character's art, deck suit and name
##   perk_card       smaller dark card with the perk's diamond icon
##   item_token      round chip-style token for items
##   card_back       face-down card in the deck colour (empty slots)
## Every builder returns a Button so it can be clicked/hovered directly.

const FACE := Color(0.93, 0.9, 0.82)
const INK := Color(0.1, 0.07, 0.08)
const GOLD := Color(1.0, 0.8, 0.35)
const KILLER_RED := Color(0.72, 0.1, 0.12)
const SURV_BLUE := Color(0.2, 0.38, 0.7)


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
	var ch: ChapterData = Catalog.chapter_of(d)
	var deck_col: Color = ch.deck_color if ch else Color(0.4, 0.1, 0.15)
	var suit: String = ch.suit if ch else "★"
	var b := _button(size, FACE, deck_col.darkened(0.2), selected)
	var v := _fill(b)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)
	var rank := "K" if d.is_killer() else "S"
	var role_col := KILLER_RED if d.is_killer() else SURV_BLUE
	top.add_child(label("%s %s" % [rank, suit], 15, role_col, HORIZONTAL_ALIGNMENT_LEFT))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(spacer)
	top.add_child(label("KILLER" if d.is_killer() else "SURVIVOR", 10, role_col, HORIZONTAL_ALIGNMENT_RIGHT))
	var art: Texture2D = skin.card_art if skin and skin.card_art else d.card_art
	var col: Color = skin.body_color if skin else d.body_color
	v.add_child(_art(art, col, ""))
	var name_l := label(d.display_name.to_upper(), 16 if size.x >= 150 else 12, INK)
	v.add_child(name_l)
	var sub := (skin.display_name + " · " if skin and not skin.is_default else "") + (ch.display_name if ch else "")
	v.add_child(label(sub, 10, INK.lightened(0.35)))
	b.tooltip_text = ""
	return b


## Small dark card for a perk, with the diamond icon.
static func perk_card(p: PerkData, size := Vector2(110, 150), selected := false) -> Button:
	var ch: ChapterData = Catalog.chapter_of(p)
	var deck_col: Color = ch.deck_color if ch else Color(0.3, 0.3, 0.3)
	var b := _button(size, Color(0.09, 0.07, 0.1), deck_col.lightened(0.15), selected)
	var v := _fill(b)
	var role_text := "KILLER" if p.role == CharacterData.Role.KILLER else ("SURVIVOR" if p.role == CharacterData.Role.SURVIVOR else "ANY")
	v.add_child(label(role_text, 9, GOLD.darkened(0.2)))
	if p.icon:
		var tr := TextureRect.new()
		tr.texture = p.icon
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(tr)
	else:
		var dmd := Diamond.new()
		dmd.color = deck_col
		dmd.text = p.display_name.left(1)
		dmd.size_flags_vertical = Control.SIZE_EXPAND_FILL
		dmd.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(dmd)
	var n := label(p.display_name, 12 if size.x >= 100 else 10, Color(0.95, 0.92, 0.85))
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.clip_text = false
	v.add_child(n)
	return b


## Round chip token for an item.
static func item_token(it: ItemData, size := Vector2(110, 130), selected := false) -> Button:
	var b := Button.new()
	b.custom_minimum_size = size
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	var v := _fill(b)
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
	var ch := Catalog.character(s.character_id)
	var b := _button(size, FACE, s.body_color.darkened(0.3), selected)
	var v := _fill(b)
	v.add_child(label("SKIN", 9, INK.lightened(0.3)))
	v.add_child(_art(s.card_art if s.card_art else (ch.card_art if ch else null), s.body_color, ""))
	v.add_child(label(s.display_name, 11, INK))
	v.add_child(label(ch.display_name if ch else s.character_id, 9, INK.lightened(0.35)))
	return b


## Face-down card (empty slot / locked).
static func card_back(size: Vector2, deck_col := Color(0.35, 0.08, 0.15), text := "") -> Button:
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


## Price tag in bloodpoint / shard tokens.
static func price_label(bp: int, sh: int) -> Label:
	var parts := []
	if bp > 0:
		parts.append("%s BP" % _thousands(bp))
	if sh > 0:
		parts.append("%d ◆" % sh)
	return label("FREE" if parts.is_empty() else "  ".join(parts), 13, GOLD)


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
