class_name ArenaRenderer
extends RefCounted
## Desenha o estado da simulação usando um tema.
## Só lê o GameSim; nunca muda regra. Trocar o tema troca só cores e imagens.
## Os desenhos são vetoriais, feitos com formas simples e contorno escuro.
## Se o tema trouxer imagens em "sprites" (player, walker, hopper, armored,
## bumbo), elas são usadas no lugar do desenho.

const OW := 0.055  # espessura do contorno, em tiles

var theme: Dictionary
var textures := {}
var font: Font
var boxes := {}
var outlines := {}
var unit_circle := PackedVector2Array()
var ci: CanvasItem


func _init(p_theme: Dictionary) -> void:
	theme = p_theme
	font = ThemeDB.fallback_font
	for i in range(28):
		var a := TAU * i / 28.0
		unit_circle.append(Vector2(cos(a), sin(a)))
	var sprites: Dictionary = theme.get("sprites", {})
	for role in sprites:
		var tex = load(String(sprites[role]))
		if tex is Texture2D:
			textures[role] = tex


func c(key: String) -> Color:
	return Color.html(String(theme[key]))


# ---------------------------------------------------------------- formas

func _oval_pts(center: Vector2, r: Vector2) -> PackedVector2Array:
	return Transform2D(0.0, r, 0.0, center) * unit_circle


## Elipse com contorno (coordenadas locais em tiles).
func oval(center: Vector2, r: Vector2, fill: Color, outline := true) -> void:
	if outline:
		ci.draw_colored_polygon(_oval_pts(center, r + Vector2(OW, OW)), c("outline"))
	ci.draw_colored_polygon(_oval_pts(center, r), fill)


func dot(center: Vector2, r: float, fill: Color, outline := true) -> void:
	if outline:
		ci.draw_circle(center, r + OW, c("outline"))
	ci.draw_circle(center, r, fill)


func poly(pts: PackedVector2Array, fill: Color, outline := true) -> void:
	if outline:
		if not outlines.has(pts):
			outlines[pts] = Geometry2D.offset_polygon(pts, OW, Geometry2D.JOIN_ROUND)
		for grown in outlines[pts]:
			ci.draw_colored_polygon(grown, c("outline"))
	ci.draw_colored_polygon(pts, fill)


func line(a: Vector2, b: Vector2, color: Color, w := 0.07) -> void:
	ci.draw_line(a, b, color, w, true)


func box(rect: Rect2, fill: Color, radius := 12, border := Color.TRANSPARENT, border_w := 0, shadow := 0) -> void:
	var key := "%s|%d|%s|%d|%d" % [fill.to_html(), radius, border.to_html(), border_w, shadow]
	if not boxes.has(key):
		var sb := StyleBoxFlat.new()
		sb.bg_color = fill
		sb.set_corner_radius_all(radius)
		sb.corner_detail = 6
		sb.anti_aliasing = true
		if border_w > 0:
			sb.border_color = border
			sb.set_border_width_all(border_w)
		if shadow > 0:
			sb.shadow_color = Color(0, 0, 0, 0.25)
			sb.shadow_size = shadow
			sb.shadow_offset = Vector2(0, shadow * 0.5)
		boxes[key] = sb
	boxes[key].draw(ci.get_canvas_item(), rect)


func box_local(r: Rect2, fill: Color) -> void:
	ci.draw_rect(r.grow(OW), c("outline"))
	ci.draw_rect(r, fill)


func eyes(center: Vector2, size: float, look: float, mood := "") -> void:
	for i in [-1, 1]:
		var e := center + Vector2(i * size * 1.05, 0)
		dot(e, size, Color.WHITE)
		if mood == "dizzy":
			line(e + Vector2(-0.6, -0.6) * size, e + Vector2(0.6, 0.6) * size, c("outline"), size * 0.45)
			line(e + Vector2(-0.6, 0.6) * size, e + Vector2(0.6, -0.6) * size, c("outline"), size * 0.45)
			continue
		var pupil := e + Vector2(look * size * 0.35, size * 0.1)
		ci.draw_circle(pupil, size * 0.55, c("outline"))
		ci.draw_circle(pupil + Vector2(-0.25, -0.3) * size, size * 0.2, Color.WHITE)
		if mood == "angry":
			line(e + Vector2(-1.1 * i, -1.3) * size, e + Vector2(0.9 * i, -0.75) * size, c("outline"), size * 0.5)


## Muda o sistema de coordenadas para um personagem: origem no centro, 1 = 1 tile.
func _local(center: Vector2, ts: float, flip_x := 1.0, rot := 0.0) -> void:
	ci.draw_set_transform(center, rot, Vector2(ts * flip_x, ts))


func _reset() -> void:
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ---------------------------------------------------------------- tela

## Células que estão pulando agora (desenhadas por cima, fora do cenário fixo).
static func bumped_cells(sim: GameSim) -> Dictionary:
	var cells := {}
	for b in sim.bumps:
		cells[Vector2i(b.c, b.r)] = true
		# O Bumbo ocupa duas células; pula inteiro.
		if sim.cell(b.c, b.r) == "B":
			for dc in [-1, 1]:
				if sim.cell(b.c + dc, b.r) == "B":
					cells[Vector2i(posmod(b.c + dc, sim.width), b.r)] = true
	return cells


## Cenário fixo: fundo e plataformas paradas. Desenhado só quando muda,
## numa textura, para o celular não redesenhar tudo a cada quadro.
func draw_static(canvas: CanvasItem, sim: GameSim, view: Dictionary) -> void:
	ci = canvas
	var vp: Vector2 = view.size
	var ts: float = view.tile
	var origin: Vector2 = view.origin
	ci.draw_rect(Rect2(Vector2.ZERO, vp), c("panel"))
	_draw_backdrop(sim, origin, ts)
	_draw_tiles(sim, origin, ts, bumped_cells(sim), false)
	_draw_openings(sim, origin, ts)


## Tudo o que se mexe, por cima da textura do cenário fixo.
func draw(canvas: CanvasItem, sim: GameSim, view: Dictionary, static_tex: Texture2D) -> void:
	ci = canvas
	var vp: Vector2 = view.size
	var ts: float = view.tile
	var origin: Vector2 = view.origin
	var shake := Vector2.ZERO
	if sim.shake > 0.0:
		shake = Vector2(sin(sim.tick * 1.7), cos(sim.tick * 2.3)) * 7.0 * (sim.shake / 0.4)
	origin += shake
	var aw := sim.width * ts
	var ah := sim.height * ts

	ci.draw_rect(Rect2(Vector2.ZERO, vp), c("panel"))
	if static_tex:
		ci.draw_texture_rect(static_tex, Rect2(shake, vp), false)
	_draw_tiles(sim, origin, ts, bumped_cells(sim), true)
	_draw_shadows(sim, origin, ts)
	for p in sim.pests:
		_wrapped(sim, origin, ts, p.x, p.w, func(o): _draw_pest(sim, p, o, ts))
	for it in sim.poisons:
		_wrapped(sim, origin, ts, it.x, it.w, func(o): _draw_poison(sim, it, o, ts))
	var pl: Dictionary = sim.player
	if pl.alive and not (pl.invulnerable > 0.0 and (sim.tick / 4) % 2 == 0):
		_wrapped(sim, origin, ts, pl.x, pl.w, func(o): _draw_player(sim, o, ts))
	elif not pl.alive and pl.dying:
		_draw_player(sim, origin, ts)
	_draw_fx(sim, origin, ts)
	_draw_edge_shade(sim, origin, ts)
	_draw_curtain(sim, origin, ts)

	# Painéis laterais cobrem o que passa da borda (o lado de lá é desenhado também).
	var panel := c("panel")
	ci.draw_rect(Rect2(0, 0, origin.x, vp.y), panel)
	ci.draw_rect(Rect2(origin.x + aw, 0, vp.x - origin.x - aw, vp.y), panel)
	ci.draw_rect(Rect2(0, origin.y + ah, vp.x, vp.y - origin.y - ah), panel)
	ci.draw_rect(Rect2(0, 0, vp.x, origin.y), panel)
	# Moldura: deixa claro onde a arena acaba dos dois lados.
	var frame := c("panel_light")
	ci.draw_rect(Rect2(origin.x - 8, origin.y, 8, ah), frame)
	ci.draw_rect(Rect2(origin.x + aw, origin.y, 8, ah), frame)
	_draw_hud(sim, view)


func _wrapped(sim: GameSim, origin: Vector2, ts: float, x: float, w: float, fn: Callable) -> void:
	fn.call(origin)
	if x + w > sim.width:
		fn.call(origin - Vector2(sim.width * ts, 0))
	if x < 1.0:
		fn.call(origin + Vector2(sim.width * ts, 0))


# ---------------------------------------------------------------- cenário

func _draw_backdrop(sim: GameSim, origin: Vector2, ts: float) -> void:
	var backdrops: Dictionary = theme.backdrops
	var bd: Dictionary = backdrops.get(String(sim.arena.get("backdrop", "kitchen")), backdrops.values()[0])
	var aw := sim.width * ts
	var ah := sim.height * ts
	var wall := Color.html(bd.wall)
	var stripe := Color.html(bd.stripe)
	var decor := String(bd.decor)
	ci.draw_rect(Rect2(origin, Vector2(aw, ah)), wall)
	if decor == "tiles":
		# Azulejos quadrados com rejunte.
		for r in range(0, 24):
			for i in range(0, 32):
				ci.draw_rect(Rect2(origin.x + i * ts * 0.5 + 2, origin.y + r * ts * 0.5 + 2, ts * 0.5 - 4, ts * 0.5 - 4),
					stripe if (r + i) % 7 != 0 else stripe.darkened(0.06))
	elif decor == "bricks":
		for r in range(0, 18):
			var y := origin.y + r * ts * 0.5
			var off := (ts * 0.5) if r % 2 == 1 else 0.0
			for i in range(-1, 17):
				box(Rect2(origin.x + i * ts + off + 3, y + 3, ts - 6, ts * 0.5 - 6), stripe, 4)
	else:
		for i in range(0, 32, 2):
			ci.draw_rect(Rect2(origin.x + i * ts * 0.5, origin.y, ts * 0.22, ah), stripe)
			# Florzinhas do papel de parede.
			for r in range(0, 9):
				if (r + i / 2) % 2 == 0:
					var p := origin + Vector2((i + 1.05) * ts * 0.5, (r + 0.5) * ts)
					ci.draw_circle(p, ts * 0.06, stripe.darkened(0.05))
	# Rodapé.
	var wy := origin.y + 8.6 * ts
	var wline := Color.html(bd.wainscot_line)
	ci.draw_rect(Rect2(origin.x, wy, aw, origin.y + ah - wy), Color.html(bd.wainscot))
	ci.draw_rect(Rect2(origin.x, wy, aw, ts * 0.12), wline)
	for i in range(16):
		ci.draw_rect(Rect2(origin.x + i * ts, wy, 2, origin.y + ah - wy), wline)

	var soft := stripe.darkened(0.12)
	match decor:
		"window":
			var win := Rect2(origin + Vector2(6.2, 0.4) * ts, Vector2(3.6, 1.4) * ts)
			box(win.grow(8), soft, 14)
			box(win, Color.html("#bfe9ff"), 10)
			ci.draw_rect(Rect2(win.position + Vector2(win.size.x * 0.5 - 3, 0), Vector2(6, win.size.y)), soft)
			ci.draw_circle(win.position + Vector2(win.size.x * 0.78, win.size.y * 0.35), ts * 0.22, Color.html("#fff3a6"))
			for side in [0.0, 1.0]:
				var x: float = win.position.x - 12 + side * (win.size.x + 24)
				ci.draw_colored_polygon(PackedVector2Array([
					Vector2(x - 26, win.position.y - 12), Vector2(x + 26, win.position.y - 12),
					Vector2(x + (6 if side == 0.0 else -6), win.end.y + 14)]), Color.html("#ffc2cd"))
			var clock := origin + Vector2(13.0, 4.0) * ts
			ci.draw_circle(clock, ts * 0.42, soft)
			ci.draw_circle(clock, ts * 0.34, Color.WHITE)
			var ang := sim.tick * 0.01
			ci.draw_line(clock, clock + Vector2(sin(ang), -cos(ang)) * ts * 0.26, soft, 3)
			ci.draw_line(clock, clock + Vector2(0, -ts * 0.18), soft, 4)
		"jars":
			for i in range(5):
				var x := origin.x + (1.2 + i * 3.2) * ts
				var y := origin.y + 4.25 * ts
				var hgt := ts * (0.55 + 0.15 * (i % 3))
				box(Rect2(x, y - hgt, ts * 0.6, hgt), soft, 8)
				box(Rect2(x - 3, y - hgt - 8, ts * 0.6 + 6, 10), soft.darkened(0.1), 4)
		"bricks":
			for i in range(2):
				var win := Rect2(origin + Vector2(3.5 + i * 7.0, 0.5) * ts, Vector2(2.0, 0.9) * ts)
				box(win.grow(6), soft, 6)
				box(win, Color.html("#7f8fb3"), 4)
				ci.draw_rect(Rect2(win.position + Vector2(win.size.x * 0.5 - 2, 0), Vector2(4, win.size.y)), soft)
			ci.draw_rect(Rect2(origin.x, origin.y + 7.6 * ts, aw, ts * 0.18), soft)
		"tiles":
			# Espelho, toalha pendurada e um patinho.
			var mir := Rect2(origin + Vector2(2.6, 5.6) * ts, Vector2(1.6, 1.2) * ts)
			box(mir.grow(7), soft, 18)
			box(mir, Color.html("#c8eefc"), 14)
			ci.draw_line(mir.position + Vector2(ts * 0.3, ts * 0.85), mir.position + Vector2(ts * 0.75, ts * 0.25), Color(1, 1, 1, 0.8), 5)
			var bar := origin + Vector2(11.4, 6.4) * ts
			ci.draw_rect(Rect2(bar - Vector2(ts * 0.1, 3), Vector2(ts * 1.4, 6)), soft.darkened(0.15))
			box(Rect2(bar + Vector2(ts * 0.05, 0), Vector2(ts * 1.0, ts * 1.3)), Color.html("#ffb3c4"), 8)
			for k in range(3):
				ci.draw_rect(Rect2(bar + Vector2(ts * 0.05, ts * (0.85 + 0.12 * k)), Vector2(ts * 1.0, 3)), Color.html("#ff8fa8"))
			_local(origin + Vector2(1.0, 3.62) * ts, ts)
			oval(Vector2.ZERO, Vector2(0.3, 0.2), Color.html("#ffd84a"))
			dot(Vector2(0.2, -0.22), 0.15, Color.html("#ffd84a"))
			poly(PackedVector2Array([Vector2(0.32, -0.25), Vector2(0.5, -0.2), Vector2(0.32, -0.13)]), Color.html("#ff9a3c"))
			ci.draw_circle(Vector2(0.24, -0.26), 0.035, c("outline"))
			_reset()


func _draw_shadows(sim: GameSim, origin: Vector2, ts: float) -> void:
	var shade := Color(0.17, 0.11, 0.23, 0.16)
	var bodies: Array = []
	if sim.player.alive:
		bodies.append(sim.player)
	for p in sim.pests:
		if p.state == "walk" or p.state == "flipped":
			bodies.append(p)
	for b in bodies:
		var c0 := int(floor(b.x + b.w * 0.5))
		for r in range(int(ceil(b.y + b.h - 0.01)), sim.height):
			if sim.is_solid(c0, r):
				var dist: float = r - (b.y + b.h)
				var s := clampf(1.0 - dist / 5.0, 0.3, 1.0)
				var center: Vector2 = origin + Vector2(b.x + b.w * 0.5, r) * ts
				ci.draw_colored_polygon(_oval_pts(center, Vector2(b.w * 0.5 * s, 0.09) * ts), shade)
				break


## only_listed = false: desenha tudo menos as células listadas; true: só elas.
func _draw_tiles(sim: GameSim, origin: Vector2, ts: float, cells: Dictionary, only_listed: bool) -> void:
	if only_listed and cells.is_empty():
		return
	var bd: Dictionary = theme.backdrops.get(String(sim.arena.get("backdrop", "")), {})
	var sh: Dictionary = bd.get("shelf", theme.shelf)
	var fl: Dictionary = bd.get("floor", theme.floor)
	var shelf_key := String(sim.arena.get("backdrop", ""))
	var outline := c("outline")
	for r in range(sim.height):
		for col in range(sim.width):
			var ch := sim.cell(col, r)
			if ch == ".":
				continue
			if cells.has(Vector2i(col, r)) != only_listed:
				continue
			var off := sim.bump_offset(col, r)
			var pos := origin + Vector2(col, r - off) * ts
			if ch == "B":
				if sim.bumbo_uses > 0 and (col == 0 or sim.cell(col - 1, r) != "B"):
					_draw_bumbo(sim, pos, ts, off)
				continue
			if r == sim.height - 1:
				# Chão de ladrilhos.
				var half := ts * 0.5
				for i in range(2):
					for j in range(2):
						var tile_col := Color.html(fl.a) if (col * 2 + i + j) % 2 == 0 else Color.html(fl.b)
						ci.draw_rect(Rect2(pos + Vector2(i, j) * half, Vector2(half, half)), tile_col)
				ci.draw_rect(Rect2(pos, Vector2(ts, ts * 0.1)), Color.html(fl.edge))
				ci.draw_rect(Rect2(pos, Vector2(ts, 3)), outline)
				continue
			# Prateleira de madeira.
			var left_end := col == 0 or sim.cell(col - 1, r) == "."
			var right_end := col == sim.width - 1 or sim.cell(col + 1, r) == "."
			var top := pos.y + ts * 0.05
			var body := Rect2(pos.x, top, ts, ts * 0.9)
			var sb_key := "shelf%s%d%d" % [shelf_key, int(left_end), int(right_end)]
			if not boxes.has(sb_key):
				boxes[sb_key] = _shelf_box(left_end, right_end, Color.html(sh.body), outline)
			boxes[sb_key].draw(ci.get_canvas_item(), body)
			var il := 9.0 if left_end else 0.0
			var ir := 9.0 if right_end else 0.0
			ci.draw_rect(Rect2(body.position.x + il, top + 3, ts - il - ir, ts * 0.14), Color.html(sh.top))
			ci.draw_rect(Rect2(body.position.x + il * 0.4, body.end.y - 3 - ts * 0.12, ts - (il + ir) * 0.4, ts * 0.12), Color.html(sh.shade))
			var gy := top + ts * (0.3 + 0.08 * ((col * 7 + r) % 3))
			ci.draw_line(Vector2(pos.x + ts * 0.15, gy), Vector2(pos.x + ts * 0.6, gy), Color.html(sh.grain), 2)
			# Mão-francesa embaixo das pontas.
			if left_end or right_end:
				var bx := pos.x + (ts * 0.3 if left_end else ts * 0.7)
				var by := body.end.y
				var dir := 1.0 if left_end else -1.0
				var bc := Color.html(sh.bracket)
				ci.draw_rect(Rect2(bx - 4, by, 8, ts * 0.3), bc)
				ci.draw_line(Vector2(bx, by + ts * 0.28), Vector2(bx + dir * ts * 0.22, by + 2), bc, 5)


func _shelf_box(left_end: bool, right_end: bool, fill: Color, outline: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = outline
	sb.border_width_top = 3
	sb.border_width_bottom = 3
	sb.border_width_left = 3 if left_end else 0
	sb.border_width_right = 3 if right_end else 0
	var rl := 10 if left_end else 0
	var rr := 10 if right_end else 0
	sb.corner_radius_top_left = rl
	sb.corner_radius_bottom_left = rl
	sb.corner_radius_top_right = rr
	sb.corner_radius_bottom_right = rr
	sb.anti_aliasing = true
	return sb


func _draw_bumbo(sim: GameSim, pos: Vector2, ts: float, off: float) -> void:
	var rect := Rect2(pos + Vector2(ts * 0.08, ts * 0.1), Vector2(ts * 1.84, ts * 0.84))
	if textures.has("bumbo"):
		ci.draw_texture_rect(textures["bumbo"], rect, false)
		return
	var bm: Dictionary = theme.bumbo
	var outline := c("outline")
	var handle := rect.position + Vector2(rect.size.x * 0.5, 4)
	ci.draw_arc(handle, ts * 0.3, PI, TAU, 16, outline, 9, true)
	ci.draw_arc(handle, ts * 0.3, PI, TAU, 16, Color.html(bm.dark), 4, true)
	box(rect, Color.html(bm.body), 14, outline, 3)
	box(Rect2(rect.position + Vector2(8, 6), Vector2(rect.size.x - 16, 7)), Color(1, 1, 1, 0.3), 4)
	var pulse := 1.0 + off * 0.8
	for i in range(2):
		var cpos := rect.position + Vector2(rect.size.x * (0.25 + 0.5 * i), rect.size.y * 0.56)
		ci.draw_circle(cpos, ts * 0.27 * pulse, outline)
		ci.draw_circle(cpos, ts * 0.23 * pulse, Color.html(bm.dark))
		ci.draw_circle(cpos, ts * 0.14 * pulse, Color.html(bm.cone))
		ci.draw_circle(cpos, ts * 0.05 * pulse, outline)
	# Luzinhas = usos que sobram nesta horda.
	for i in range(int(sim.rules.bumbo_uses)):
		var lit := i < sim.bumbo_uses
		var lp := rect.position + Vector2(rect.size.x * 0.5, rect.size.y * (0.3 + 0.2 * i))
		ci.draw_circle(lp, ts * 0.065, outline)
		ci.draw_circle(lp, ts * 0.045, Color.html(bm.light) if lit else Color.html(bm.dark).darkened(0.3))


## Frestas no teto e buracos na parede (entradas) e ralos (saídas).
func _draw_openings(sim: GameSim, origin: Vector2, ts: float) -> void:
	var outline := c("outline")
	var dark := Color.html(theme.pipe.dark)
	var metal := Color.html(theme.pipe.body)
	_draw_edge_passages(sim, origin, ts)
	for e in sim.arena.entries:
		if String(e.kind) == "wall":
			var left := String(e.side) == "left"
			var base := origin + Vector2(0.0 if left else sim.width, float(e.floor_y)) * ts
			var dir := 1.0 if left else -1.0
			var pts := PackedVector2Array()
			for i in range(13):
				var a := PI * i / 12.0
				pts.append(base + Vector2(dir * sin(a) * ts * 0.7, -ts * 0.55 + cos(a) * ts * 0.5 - ts * 0.45))
			pts.append(base)
			ci.draw_colored_polygon(pts, outline)
			# Tijolinhos soltos em volta.
			for k in range(3):
				var bp := base + Vector2(dir * ts * (0.75 + 0.1 * k), -ts * (0.3 + 0.35 * k))
				ci.draw_rect(Rect2(bp - Vector2(ts * 0.12, ts * 0.07), Vector2(ts * 0.24, ts * 0.14)), metal.darkened(0.1))
		else:
			var cx: float = origin.x + float(e.x) * ts
			var y := origin.y
			var crack := PackedVector2Array([
				Vector2(cx - ts * 0.6, y), Vector2(cx + ts * 0.6, y), Vector2(cx + ts * 0.42, y + ts * 0.22),
				Vector2(cx + ts * 0.15, y + ts * 0.3), Vector2(cx - ts * 0.05, y + ts * 0.42),
				Vector2(cx - ts * 0.25, y + ts * 0.28), Vector2(cx - ts * 0.5, y + ts * 0.2)])
			ci.draw_colored_polygon(crack, outline)
			ci.draw_line(Vector2(cx + ts * 0.42, y + ts * 0.22), Vector2(cx + ts * 0.7, y + ts * 0.5), outline, 2)
			ci.draw_line(Vector2(cx - ts * 0.5, y + ts * 0.2), Vector2(cx - ts * 0.8, y + ts * 0.35), outline, 2)
	for d in sim.arena.drains:
		var pos := origin + Vector2(float(d[0]), float(d[1])) * ts
		var r := Rect2(pos + Vector2(ts * 0.12, -ts * 0.05), Vector2(ts * 0.76, ts * 0.22))
		box(r.grow(3), outline, 6)
		box(r, dark, 5)
		for k in range(4):
			var x := r.position.x + r.size.x * (0.2 + 0.2 * k)
			ci.draw_line(Vector2(x, r.position.y + 2), Vector2(x, r.end.y - 2), metal, 3)


## Bordas da arena: batente escuro de cima a baixo e uma toca em cada piso que
## encosta na borda, para ficar claro que quem passa ali entra num buraco e sai do outro lado.
func _draw_edge_passages(sim: GameSim, origin: Vector2, ts: float) -> void:
	var outline := c("outline")
	var ah := sim.height * ts
	for side in [0, 1]:
		var left: bool = side == 0
		var ex: float = origin.x + (0.0 if left else sim.width * ts)
		var dir := 1.0 if left else -1.0
		# Batente: faixa escura e uma linha clara de madeira.
		var jamb := Rect2(ex if left else ex - ts * 0.16, origin.y, ts * 0.16, ah)
		ci.draw_rect(jamb, Color(outline, 0.55))
		ci.draw_rect(Rect2(ex + dir * ts * 0.16 - (0.0 if left else 3.0), origin.y, 3, ah), Color(1, 1, 1, 0.35))
		var col := 0 if left else sim.width - 1
		for r in range(1, sim.height):
			if not sim.is_solid(col, r) or sim.is_solid(col, r - 1):
				continue
			# Toca em arco, meio dentro da parede.
			var base := Vector2(ex, origin.y + r * ts)
			var pts := PackedVector2Array()
			var rim := PackedVector2Array()
			for i in range(13):
				var a := PI * 0.5 * i / 12.0
				pts.append(base + Vector2(dir * sin(a) * ts * 0.62, -cos(a) * ts * 1.15) + Vector2(0, 0))
				rim.append(base + Vector2(dir * sin(a) * ts * 0.74, -cos(a) * ts * 1.27))
			var inner := pts.duplicate()
			inner.reverse()
			var ring := rim + inner
			ci.draw_colored_polygon(ring, Color(outline, 0.35))
			pts.append(base)
			ci.draw_colored_polygon(pts, outline)
			# Fundo da toca um pouco mais claro perto da boca.
			var glow := PackedVector2Array()
			for i in range(13):
				var a := PI * 0.5 * i / 12.0
				glow.append(base + Vector2(dir * sin(a) * ts * 0.62, -cos(a) * ts * 1.15) * 0.55)
			glow.append(base)
			ci.draw_colored_polygon(glow, Color(0, 0, 0, 0.45))


## Sombra suave por cima de quem está entrando na toca da borda.
func _draw_edge_shade(sim: GameSim, origin: Vector2, ts: float) -> void:
	var ah := sim.height * ts
	var w := ts * 0.7
	var dark := Color(c("outline"), 0.75)
	var clear := Color(c("outline"), 0.0)
	for side in [0, 1]:
		var ex: float = origin.x + (0.0 if side == 0 else sim.width * ts)
		var ix: float = ex + (w if side == 0 else -w)
		ci.draw_polygon(PackedVector2Array([Vector2(ex, origin.y), Vector2(ix, origin.y), Vector2(ix, origin.y + ah), Vector2(ex, origin.y + ah)]),
			PackedColorArray([dark, clear, clear, dark]))


## Cortina que fecha e abre na troca de arena, com o nome da próxima.
func _draw_curtain(sim: GameSim, origin: Vector2, ts: float) -> void:
	var a := sim.curtain_amount()
	if a <= 0.0:
		return
	var aw := sim.width * ts
	var ah := sim.height * ts
	var half := aw * 0.5 * a
	var cloth := Color.html("#c8324a")
	var fold := cloth.darkened(0.25)
	var light := cloth.lightened(0.15)
	for side in [0, 1]:
		var x0: float = origin.x if side == 0 else origin.x + aw - half
		ci.draw_rect(Rect2(x0, origin.y, half, ah), cloth)
		var n := int(half / (ts * 0.6)) + 1
		for i in range(n):
			var fx0 := x0 + i * ts * 0.6
			if fx0 > x0 + half:
				break
			ci.draw_rect(Rect2(fx0, origin.y, minf(ts * 0.14, x0 + half - fx0), ah), fold)
			if fx0 + ts * 0.3 < x0 + half:
				ci.draw_rect(Rect2(fx0 + ts * 0.3, origin.y, minf(ts * 0.08, x0 + half - fx0 - ts * 0.3), ah), light)
		var edge: float = x0 + half if side == 0 else x0
		ci.draw_rect(Rect2(edge - 4, origin.y, 8, ah), c("outline"))
	# Bandô no alto.
	box(Rect2(origin.x - 6, origin.y - 4, aw + 12, ts * 0.55), Color.html("#ffcf4a"), 10, c("outline"), 4)
	if a > 0.8:
		var al := (a - 0.8) / 0.2
		var mid := origin + Vector2(aw, ah) * 0.5
		ci.draw_string_outline(font, mid + Vector2(-aw * 0.5, -10), "Próxima arena", HORIZONTAL_ALIGNMENT_CENTER, aw, 34, 10, Color(c("outline"), al))
		ci.draw_string(font, mid + Vector2(-aw * 0.5, -10), "Próxima arena", HORIZONTAL_ALIGNMENT_CENTER, aw, 34, Color(1, 1, 1, al))
		ci.draw_string_outline(font, mid + Vector2(-aw * 0.5, 60), sim.curtain_name(), HORIZONTAL_ALIGNMENT_CENTER, aw, 64, 12, Color(c("outline"), al))
		ci.draw_string(font, mid + Vector2(-aw * 0.5, 60), sim.curtain_name(), HORIZONTAL_ALIGNMENT_CENTER, aw, 64, Color(c("panel_accent"), al))


# ---------------------------------------------------------------- personagens

func _draw_pest(sim: GameSim, p: Dictionary, origin: Vector2, ts: float) -> void:
	if p.state == "pipe":
		return
	var center: Vector2 = origin + Vector2(p.x + p.w * 0.5, p.y + p.h * 0.5) * ts
	var flipped: bool = p.state != "walk"
	var nervous: bool = p.angry and not flipped
	var rot := 0.0
	if p.state == "flipped":
		rot = PI
		if p.timer < float(sim.rules.flip_warning_time):
			center.x += sin(sim.tick * 1.9) * ts * 0.06
	elif p.state == "kicked":
		rot = PI + sim.tick * 0.35 * signf(p.vx)
	elif nervous:
		# Tremidinha de nervoso.
		center += Vector2(sin(sim.tick * 2.3 + p.id), cos(sim.tick * 1.7)) * ts * 0.02
	var face := float(p.dir)
	if textures.has(p.kind):
		_local(center, ts, face, rot)
		ci.draw_texture_rect(textures[p.kind], Rect2(-p.w * 0.5, -p.h * 0.5, p.w, p.h), false, Color(1, 0.6, 0.6) if nervous else Color.WHITE)
		_reset()
		return

	var pc: Dictionary = theme.pests[p.kind]
	var look: Dictionary = pc
	var variants: Array = pc.get("variants", [])
	if not variants.is_empty():
		look = variants[int(p.id) % variants.size()]
	var body := Color.html(look.body)
	var belly := Color.html(look.belly)
	var shine := Color.html(look.shine)
	if nervous:
		var pulse := 0.55 + 0.2 * sin(sim.tick * 0.5)
		body = body.lerp(c("nervous"), 0.75 if p.last else pulse)
	var hw: float = p.w * 0.5
	var hh: float = p.h * 0.5
	var speed_anim := 0.55 * (1.8 if nervous else 1.0)
	var t: float = float(sim.tick) * (speed_anim if p.state == "walk" else 0.9) + p.id
	var mood := "dizzy" if flipped else ("angry" if nervous else "")
	var leg_col := c("outline")
	_local(center, ts, face, rot)

	match p.kind:
		"walker":
			# Barata: corpo comprido e baixo, antenas longas com cachinho.
			for i in range(3):
				var lx := -hw * 0.55 + i * hw * 0.55
				var sw := sin(t + i * 2.0) * 0.08
				line(Vector2(lx, hh * 0.3), Vector2(lx + sw - 0.06, hh + 0.02), leg_col, 0.07)
			oval(Vector2(-hw * 0.1, 0.05), Vector2(hw * 1.0, hh * 0.8), body)
			oval(Vector2(-hw * 0.25, hh * 0.28), Vector2(hw * 0.55, hh * 0.34), belly, false)
			match String(look.get("mark", "none")):
				"stripes":
					for k in range(2):
						var sx := -hw * (0.15 + 0.35 * k)
						line(Vector2(sx, -hh * 0.65), Vector2(sx - 0.03, hh * 0.15), body.darkened(0.3), 0.05)
				"spots":
					ci.draw_circle(Vector2(-hw * 0.2, -hh * 0.3), 0.07, belly)
					ci.draw_circle(Vector2(-hw * 0.6, -hh * 0.05), 0.06, belly)
					ci.draw_circle(Vector2(0.0, 0.0), 0.05, belly)
			oval(Vector2(-hw * 0.45, -hh * 0.45), Vector2(hw * 0.22, hh * 0.14), shine, false)
			var head := Vector2(hw * 0.62, -hh * 0.1)
			oval(head, Vector2(0.27, 0.25), body)
			var wig := sin(t * 0.7) * 0.05
			ci.draw_polyline(PackedVector2Array([head + Vector2(0.05, -0.2), head + Vector2(0.25, -0.55 + wig), head + Vector2(0.42, -0.6 + wig), head + Vector2(0.45, -0.48 + wig)]), leg_col, 0.035, true)
			ci.draw_polyline(PackedVector2Array([head + Vector2(-0.05, -0.22), head + Vector2(0.0, -0.6 - wig), head + Vector2(0.14, -0.7 - wig), head + Vector2(0.2, -0.6 - wig)]), leg_col, 0.035, true)
			eyes(head + Vector2(0.06, -0.03), 0.09, 1.0, mood)
			if String(look.get("mark", "")) == "mustache":
				ci.draw_arc(head + Vector2(0.12, 0.14), 0.08, PI * 1.1, PI * 1.9, 6, leg_col, 0.04, true)
				ci.draw_arc(head + Vector2(0.28, 0.14), 0.08, PI * 1.1, PI * 1.9, 6, leg_col, 0.04, true)
			else:
				ci.draw_circle(head + Vector2(0.2, 0.13), 0.05, c("cheeks"))
		"hopper":
			# Pulga: pequena e redonda, com um pernão de mola atrás.
			var crouch := 0.0 if p.on_ground else 0.18
			poly(PackedVector2Array([Vector2(-hw * 0.4, hh * 0.1), Vector2(-hw * 1.25, hh * 0.45 - crouch), Vector2(-hw * 0.85, hh + 0.04), Vector2(-hw * 0.2, hh * 0.55)]), body.darkened(0.2))
			line(Vector2(hw * 0.25, hh * 0.6), Vector2(hw * 0.35, hh + 0.03), leg_col, 0.07)
			oval(Vector2.ZERO, Vector2(hw * 0.95, hh * 0.98), body)
			oval(Vector2(hw * 0.05, hh * 0.38), Vector2(hw * 0.55, hh * 0.38), belly, false)
			oval(Vector2(-hw * 0.35, -hh * 0.5), Vector2(hw * 0.25, hh * 0.15), shine, false)
			line(Vector2(hw * 0.35, -hh * 0.8), Vector2(hw * 0.65, -hh * 1.45), leg_col, 0.045)
			ci.draw_circle(Vector2(hw * 0.65, -hh * 1.45), 0.045, leg_col)
			eyes(Vector2(hw * 0.3, -hh * 0.1), 0.1, 1.0, mood)
			ci.draw_circle(Vector2(hw * 0.72, hh * 0.3), 0.05, c("cheeks"))
		"armored":
			# Besouro: casco alto e brilhante com chifre, cara de durão.
			for i in range(3):
				var lx := -hw * 0.5 + i * hw * 0.5
				line(Vector2(lx, hh * 0.45), Vector2(lx + sin(t + i * 2.0) * 0.07, hh + 0.02), leg_col, 0.09)
			var head := Vector2(hw * 0.7, hh * 0.18)
			oval(head, Vector2(0.24, 0.22), belly)
			poly(PackedVector2Array([head + Vector2(0.12, -0.12), head + Vector2(0.42, -0.5), head + Vector2(0.24, -0.06)]), Color.html(pc.get("horn", "#f2d36b")))
			oval(Vector2(-hw * 0.12, -hh * 0.12), Vector2(hw * 0.88, hh * 0.95), body)
			line(Vector2(-hw * 0.12, -hh * 1.0), Vector2(-hw * 0.12, hh * 0.75), body.darkened(0.35), 0.07)
			oval(Vector2(-hw * 0.5, -hh * 0.55), Vector2(hw * 0.24, hh * 0.18), shine, false)
			oval(Vector2(hw * 0.25, -hh * 0.5), Vector2(hw * 0.1, hh * 0.08), shine, false)
			eyes(head + Vector2(0.04, 0.0), 0.075, 1.0, "angry" if not flipped else "dizzy")
	if nervous:
		# Fumacinha de raiva saindo da cabeça.
		for k in range(2):
			var ph := fmod(float(sim.tick) * 0.03 + k * 0.5 + p.id * 0.13, 1.0)
			var sp := Vector2(hw * (0.3 + 0.4 * k), -hh - 0.15 - ph * 0.45)
			ci.draw_circle(sp, 0.09 * (1.0 - ph * 0.5), Color(1, 1, 1, 0.75 * (1.0 - ph)))
	_reset()


## Estrela de impacto e textos que sobem (+moedas, venenos, vida).
func _draw_fx(sim: GameSim, origin: Vector2, ts: float) -> void:
	for f in sim.fx:
		var k: float = f.t / f.life
		var pos: Vector2 = origin + Vector2(f.x, f.y) * ts
		var alpha := 1.0 - k
		if f.kind == "star":
			var r0 := ts * (0.2 + 0.9 * k)
			var r1 := ts * (0.45 + 1.1 * k)
			for i in range(8):
				var a := TAU * i / 8.0 + 0.2
				var d := Vector2(cos(a), sin(a))
				ci.draw_line(pos + d * r0, pos + d * r1, Color(1, 0.85, 0.3, alpha), 6.0 * (1.0 - k) + 1.0, true)
			var star := PackedVector2Array()
			for i in range(10):
				var a := TAU * i / 10.0 - PI / 2.0
				var rad := ts * (0.4 if i % 2 == 0 else 0.18) * (1.0 - k * 0.6)
				star.append(pos + Vector2(cos(a), sin(a)) * rad)
			ci.draw_colored_polygon(star, Color(1, 1, 1, alpha))
		elif f.kind == "warp":
			# Poeirinha saindo da toca da borda, para dentro da arena.
			var dir := 1.0 if f.x < 1.0 else -1.0
			for i in range(4):
				var a := (i - 1.5) * 0.45
				var dp := pos + Vector2(dir * cos(a), sin(a)) * ts * (0.1 + 0.7 * k)
				ci.draw_circle(dp, ts * 0.13 * (1.0 - k * 0.6), Color(0.9, 0.85, 0.8, alpha * 0.85))
		elif f.kind == "dust":
			for i in range(5):
				var a := TAU * i / 5.0
				var dp := pos + Vector2(cos(a), sin(a) * 0.5) * ts * (0.15 + 0.5 * k)
				ci.draw_circle(dp, ts * 0.16 * (1.0 - k * 0.5), Color(0.85, 0.8, 0.75, alpha * 0.8))
		else:
			var p := pos - Vector2(100, ts * 1.1 * k)
			var col := Color(1, 0.85, 0.3, alpha)
			ci.draw_string_outline(font, p, String(f.text), HORIZONTAL_ALIGNMENT_CENTER, 200, 30, 8, Color(c("outline"), alpha))
			ci.draw_string(font, p, String(f.text), HORIZONTAL_ALIGNMENT_CENTER, 200, 30, col)


## Bônus: frasco de veneno com gatilho, andando e pulando de leve.
func _draw_poison(sim: GameSim, it: Dictionary, origin: Vector2, ts: float) -> void:
	var bob := absf(sin(sim.tick * 0.25 + it.id)) * 0.08
	var center: Vector2 = origin + Vector2(it.x + it.w * 0.5, it.y + it.h * 0.5 - bob) * ts
	_local(center, ts, float(it.dir))
	_poison_icon()
	# Brilhinho para chamar atenção.
	var sp := 0.5 + 0.5 * sin(sim.tick * 0.3)
	ci.draw_circle(Vector2(0.32, -0.42), 0.05 + 0.04 * sp, Color(1, 1, 0.7, 0.9))
	_reset()


func _poison_icon() -> void:
	var pc: Dictionary = theme.poison
	var bottle := Color.html(pc.bottle)
	poly(PackedVector2Array([Vector2(-0.08, -0.38), Vector2(0.12, -0.38), Vector2(0.12, -0.26), Vector2(-0.08, -0.26)]), Color.html(pc.cap))
	poly(PackedVector2Array([Vector2(0.12, -0.36), Vector2(0.3, -0.34), Vector2(0.3, -0.28), Vector2(0.12, -0.28)]), Color.html(pc.cap))
	line(Vector2(0.0, -0.26), Vector2(-0.1, -0.12), c("outline"), 0.07)
	oval(Vector2(0, 0.12), Vector2(0.24, 0.27), bottle)
	poly(PackedVector2Array([Vector2(-0.09, -0.22), Vector2(0.09, -0.22), Vector2(0.12, -0.08), Vector2(-0.12, -0.08)]), bottle)
	oval(Vector2(0, 0.14), Vector2(0.14, 0.12), Color.html(pc.label), false)
	ci.draw_circle(Vector2(0, 0.14), 0.05, bottle.darkened(0.3))
	oval(Vector2(-0.12, 0.0), Vector2(0.04, 0.09), Color(1, 1, 1, 0.55), false)


func _draw_player(sim: GameSim, origin: Vector2, ts: float) -> void:
	var pl: Dictionary = sim.player
	var center: Vector2 = origin + Vector2(pl.x + pl.w * 0.5, pl.y + pl.h * 0.5) * ts
	var f := float(pl.facing)
	if textures.has("player"):
		_local(center, ts, f)
		ci.draw_texture_rect(textures["player"], Rect2(-pl.w * 0.5, -pl.h * 0.5, pl.w, pl.h), false)
		_reset()
		return
	var t: Dictionary = theme.player
	var overall := Color.html(t.overall)
	var shirt := Color.html(t.shirt)
	var cap := Color.html(t.cap)
	var skin := Color.html(t.skin)
	var hh: float = pl.h * 0.5
	var moving: bool = pl.moving and pl.on_ground
	var running: bool = pl.running and moving
	var swing := sin(sim.tick * (0.9 if running else 0.55)) * 0.13 if moving else 0.0
	var air: bool = not pl.on_ground or pl.dying
	var outline := c("outline")
	var rot := 0.12 if running else 0.0
	if pl.dying:
		rot = sim.tick * 0.25
		running = false
	_local(center, ts, f, rot)

	if running:
		for i in range(3):
			var y := -0.15 + i * 0.18
			var ln := 0.25 + 0.1 * sin(sim.tick * 0.8 + i)
			line(Vector2(-0.6, y), Vector2(-0.6 - ln, y), Color(1, 1, 1, 0.8), 0.05)
	# Proporções de mascote: cabeça e boné grandes, corpo pequeno e um
	# borrifador grande nas mãos, para ler bem em tela pequena.
	var tank := Color.html(t.tank)
	var nozzle := Color.html(t.nozzle)
	# Tanque nas costas.
	box_local(Rect2(-0.6, -0.12, 0.26, 0.48), tank)
	ci.draw_rect(Rect2(-0.6, 0.02, 0.26, 0.08), tank.darkened(0.25))
	# Pernas curtinhas.
	var ly := hh - 0.17
	var legs := overall.darkened(0.3)
	if air:
		box_local(Rect2(-0.22, ly - 0.06, 0.17, 0.17), legs)
		box_local(Rect2(0.05, ly - 0.02, 0.17, 0.17), legs)
	else:
		box_local(Rect2(-0.22 + swing, ly, 0.17, 0.17), legs)
		box_local(Rect2(0.05 - swing, ly, 0.17, 0.17), legs)
	# Corpo pequeno: camiseta + macacão.
	oval(Vector2(0, 0.2), Vector2(0.28, 0.19), shirt)
	poly(PackedVector2Array([Vector2(-0.26, 0.14), Vector2(0.26, 0.14), Vector2(0.28, 0.27), Vector2(0.19, 0.36), Vector2(-0.19, 0.36), Vector2(-0.28, 0.27)]), overall)
	line(Vector2(-0.15, 0.15), Vector2(-0.12, 0.04), overall, 0.07)
	line(Vector2(0.15, 0.15), Vector2(0.12, 0.04), overall, 0.07)
	ci.draw_circle(Vector2(0.0, 0.25), 0.035, Color.html("#ffd84a"))
	# Borrifador grande nas mãos, apontado para a frente.
	var gun := Vector2(0.4, 0.16 + (-0.1 if air else 0.0))
	line(Vector2(0.1, 0.16), gun + Vector2(-0.08, 0.06), outline, 0.13)
	line(Vector2(0.1, 0.16), gun + Vector2(-0.08, 0.06), skin, 0.08)
	oval(gun + Vector2(0.0, 0.08), Vector2(0.12, 0.14), nozzle)
	poly(PackedVector2Array([gun + Vector2(-0.08, -0.08), gun + Vector2(0.14, -0.1), gun + Vector2(0.32, -0.06), gun + Vector2(0.32, 0.0), gun + Vector2(0.08, 0.0), gun + Vector2(-0.08, -0.02)]), Color.html("#ff5fa2"))
	oval(gun + Vector2(-0.04, 0.04), Vector2(0.03, 0.06), Color(1, 1, 1, 0.6), false)
	# Cabeça grande.
	var head := Vector2(0.02, -0.3)
	dot(head, 0.36, skin)
	# Cabelo saindo do boné.
	ci.draw_circle(head + Vector2(-0.3, -0.02), 0.08, Color.html(t.hair))
	# Boné virado (aba para trás), bem grande.
	poly(PackedVector2Array([head + Vector2(-0.38, -0.04), head + Vector2(-0.35, -0.24), head + Vector2(-0.14, -0.39), head + Vector2(0.16, -0.39), head + Vector2(0.36, -0.22), head + Vector2(0.38, -0.04)]), cap)
	poly(PackedVector2Array([head + Vector2(-0.34, -0.12), head + Vector2(-0.68, -0.05), head + Vector2(-0.66, 0.03), head + Vector2(-0.32, -0.02)]), cap.darkened(0.2))
	ci.draw_circle(head + Vector2(0.02, -0.39), 0.05, Color.WHITE)
	ci.draw_rect(Rect2(head + Vector2(-0.38, -0.08), Vector2(0.76, 0.05)), cap.darkened(0.15))
	eyes(head + Vector2(0.12, 0.04), 0.095, 1.0, "dizzy" if pl.dying else "")
	ci.draw_circle(head + Vector2(0.3, 0.17), 0.06, c("cheeks"))
	ci.draw_arc(head + Vector2(0.14, 0.17), 0.09, 0.3, PI - 0.3, 10, outline, 0.04, true)
	_reset()


# ---------------------------------------------------------------- HUD

func _heart(pos: Vector2, s: float, color: Color) -> void:
	var outline := c("outline")
	for pass_i in range(2):
		var g := 3.0 if pass_i == 0 else 0.0
		var hc := outline if pass_i == 0 else color
		ci.draw_circle(pos + Vector2(-s * 0.25, 0), s * 0.28 + g, hc)
		ci.draw_circle(pos + Vector2(s * 0.25, 0), s * 0.28 + g, hc)
		ci.draw_colored_polygon(PackedVector2Array([
			pos + Vector2(-s * 0.52 - g, s * 0.08), pos + Vector2(s * 0.52 + g, s * 0.08), pos + Vector2(0, s * 0.62 + g)]), hc)
	ci.draw_circle(pos + Vector2(-s * 0.3, -s * 0.08), s * 0.08, Color(1, 1, 1, 0.7))


func _text(pos: Vector2, text: String, size: int, color: Color, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	ci.draw_string_outline(font, pos, text, align, width, size, 8, c("outline"))
	ci.draw_string(font, pos, text, align, width, size, color)


func _draw_hud(sim: GameSim, view: Dictionary) -> void:
	var vp: Vector2 = view.size
	var origin: Vector2 = view.origin
	var ts: float = view.tile
	var aw := sim.width * ts
	var text_col := c("panel_text")
	var accent := c("panel_accent")
	var light := c("panel_light")
	var lw := origin.x - ts * 0.75 - 10.0
	var rx := origin.x + aw + ts * 0.7
	var rw := vp.x - rx - 10.0

	# Esquerda: horda e vidas. Direita: tempo, moedas e recorde.
	# Ficam no meio da altura para não bater nos ralos e nos botões.
	var top := maxf(origin.y + ts * 2.4, vp.y * 0.5 - 150.0)
	if lw > 60:
		box(Rect2(8, top - 32, lw, 152), light, 16)
		_text(Vector2(8, top), "HORDA", 22, text_col, lw, HORIZONTAL_ALIGNMENT_CENTER)
		_text(Vector2(8, top + 52), str(maxi(sim.horde, 1)), 50, accent, lw, HORIZONTAL_ALIGNMENT_CENTER)
		for i in range(maxi(sim.lives, 0)):
			var row := i / 3
			var colm := i % 3
			_heart(Vector2(8 + lw * 0.5 + (colm - 1) * 34, top + 86 + row * 30), 26, Color(1, 0.36, 0.45))
		# Venenos juntados para a próxima vida.
		var py := top + 160.0
		box(Rect2(8, py - 26, lw, 52), light, 16)
		_local(Vector2(8 + lw * 0.5 - 30, py), 40.0)
		_poison_icon()
		_reset()
		_text(Vector2(8 + lw * 0.5 - 6, py + 10), "%d/%d" % [sim.poison_count, int(sim.rules.poison.collect)], 24, text_col)
	if rw > 60:
		box(Rect2(rx, top - 32, rw, 152), light, 16)
		_text(Vector2(rx, top), "TEMPO", 22, text_col, rw, HORIZONTAL_ALIGNMENT_CENTER)
		_text(Vector2(rx, top + 40), sim.time_text(), 28, accent, rw, HORIZONTAL_ALIGNMENT_CENTER)
		var coin_text := str(sim.coins)
		var coin_w := font.get_string_size(coin_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
		var coin_x := rx + rw * 0.5 - (coin_w + 28) * 0.5
		ci.draw_circle(Vector2(coin_x + 10, top + 74), 13, c("outline"))
		ci.draw_circle(Vector2(coin_x + 10, top + 74), 10, Color(1, 0.8, 0.2))
		ci.draw_circle(Vector2(coin_x + 10, top + 74), 5, Color(1, 0.92, 0.55))
		_text(Vector2(coin_x + 28, top + 83), coin_text, 24, Color(1, 0.85, 0.3))
		var rec: Dictionary = view.record
		if int(rec.horde) > 0:
			_text(Vector2(rx, top + 146), "RECORDE", 16, text_col, rw, HORIZONTAL_ALIGNMENT_CENTER)
			_text(Vector2(rx, top + 168), "H%d · %s" % [rec.horde, GameSim.format_time(float(rec.time))], 16, accent, rw, HORIZONTAL_ALIGNMENT_CENTER)

	var center := origin + Vector2(aw * 0.5, sim.height * ts * 0.4)
	if sim.combo >= 2 and sim.combo_timer > 0.0:
		_text(origin + Vector2(0, 56), "COMBO x%d!" % sim.combo, 32, accent, aw, HORIZONTAL_ALIGNMENT_CENTER)
	if sim.intermission > 0.0 and sim.transition <= 0.0 and not sim.game_over:
		var n := sim.upcoming_horde()
		var bonus := n > 1 and (n - 1) % int(sim.rules.bonus_every_hordes) == 0
		var bx := Rect2(center - Vector2(230, 80), Vector2(460, 156 if bonus else 128))
		box(bx, c("panel"), 22, accent, 4, 10)
		_text(bx.position + Vector2(0, 66), "Horda %d!" % n, 54, accent, bx.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		_text(bx.position + Vector2(0, 104), String(sim.arena.name), 24, text_col, bx.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		if bonus:
			_text(bx.position + Vector2(0, 138), "+1 vida!", 22, Color(1, 0.55, 0.62), bx.size.x, HORIZONTAL_ALIGNMENT_CENTER)

	var phase: String = view.get("phase", "play")
	if phase == "offer" or phase == "ad":
		ci.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.1, 0.05, 0.15, 0.6))
		var bx := Rect2(vp * 0.5 - Vector2(300, 155), Vector2(600, 310))
		box(bx, c("panel"), 26, accent, 5, 14)
		if phase == "offer":
			_text(bx.position + Vector2(0, 70), "Acabaram as vidas!", 44, accent, bx.size.x, HORIZONTAL_ALIGNMENT_CENTER)
			_text(bx.position + Vector2(0, 122), "Assistir a um anúncio para ganhar 1 vida?", 22, text_col, bx.size.x, HORIZONTAL_ALIGNMENT_CENTER)
			_text(bx.position + Vector2(0, 152), "Só vale uma vez por partida.", 18, text_col.darkened(0.2), bx.size.x, HORIZONTAL_ALIGNMENT_CENTER)
			var wr: Rect2 = view.watch_rect
			var sr: Rect2 = view.skip_rect
			box(wr, Color.html("#3fbf6e"), 18, c("outline"), 4, 6)
			_text(wr.position + Vector2(0, 52), "Assistir", 28, Color.WHITE, wr.size.x, HORIZONTAL_ALIGNMENT_CENTER)
			box(sr, light, 18, c("outline"), 4, 6)
			_text(sr.position + Vector2(0, 52), "Não, valeu", 26, text_col, sr.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		else:
			_text(bx.position + Vector2(0, 90), "Anúncio", 50, accent, bx.size.x, HORIZONTAL_ALIGNMENT_CENTER)
			_text(bx.position + Vector2(0, 140), "(simulado no protótipo)", 22, text_col, bx.size.x, HORIZONTAL_ALIGNMENT_CENTER)
			_text(bx.position + Vector2(0, 230), "Volta ao jogo em %d s" % int(ceil(float(view.ad_left))), 30, text_col, bx.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	elif phase == "over":
		ci.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.1, 0.05, 0.15, 0.55))
		var bx := Rect2(vp * 0.5 - Vector2(300, 155), Vector2(600, 310))
		box(bx, c("panel"), 26, accent, 5, 14)
		_text(bx.position + Vector2(0, 74), "Fim de jogo", 54, accent, bx.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		_text(bx.position + Vector2(0, 134), "Horda %d em %s" % [sim.horde, sim.time_text()], 32, text_col, bx.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		if view.new_record:
			_text(bx.position + Vector2(0, 186), "Novo recorde!", 32, Color(1, 0.85, 0.3), bx.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		if view.can_restart:
			_text(bx.position + Vector2(0, 266), "Toque para jogar de novo", 24, text_col, bx.size.x, HORIZONTAL_ALIGNMENT_CENTER)

	# Botão de som.
	var mr: Rect2 = view.mute_rect
	box(mr, light, 14)
	var mc := mr.get_center()
	var spk := PackedVector2Array([mc + Vector2(-14, -6), mc + Vector2(-6, -6), mc + Vector2(4, -15), mc + Vector2(4, 15), mc + Vector2(-6, 6), mc + Vector2(-14, 6)])
	ci.draw_colored_polygon(spk, text_col)
	if view.muted:
		ci.draw_line(mc + Vector2(9, -7), mc + Vector2(21, 7), Color(1, 0.4, 0.45), 4)
		ci.draw_line(mc + Vector2(9, 7), mc + Vector2(21, -7), Color(1, 0.4, 0.45), 4)
	else:
		ci.draw_arc(mc + Vector2(4, 0), 9, -0.9, 0.9, 8, text_col, 3)
		ci.draw_arc(mc + Vector2(4, 0), 16, -0.9, 0.9, 10, text_col, 3)

	# Botões de toque.
	for b in view.buttons:
		var pressed: bool = b.pressed
		var pos: Vector2 = b.pos
		var radius: float = b.radius
		ci.draw_circle(pos + Vector2(0, 5), radius, Color(0, 0, 0, 0.18))
		ci.draw_circle(pos, radius, Color(1, 1, 1, 0.38 if pressed else 0.2))
		ci.draw_arc(pos, radius, 0, TAU, 48, Color(1, 1, 1, 0.6), 4.0, true)
		var s := radius * 0.4
		var pts: PackedVector2Array
		match b.id:
			"left":
				pts = PackedVector2Array([pos + Vector2(-s, 0), pos + Vector2(s * 0.7, -s), pos + Vector2(s * 0.7, s)])
			"right":
				pts = PackedVector2Array([pos + Vector2(s, 0), pos + Vector2(-s * 0.7, -s), pos + Vector2(-s * 0.7, s)])
			_:
				pts = PackedVector2Array([pos + Vector2(0, -s), pos + Vector2(s, s * 0.7), pos + Vector2(-s, s * 0.7)])
		ci.draw_colored_polygon(pts, Color(1, 1, 1, 0.9))
