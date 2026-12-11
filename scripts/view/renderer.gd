class_name ArenaRenderer
extends RefCounted
## Desenha a simulação em pixel art, numa tela pequena (a arena tem 256x192
## pixels de jogo) que o Godot amplia sem suavizar. Personagens, itens e a
## fonte são imagens em art/ (geradas por tools/gen_pixel_art.py); cenário,
## efeitos e interface são retângulos e círculos na mesma grade de pixels.

const T := 16  # tamanho de um tile em pixels de jogo

var theme: Dictionary
var ci: CanvasItem
var tex := {}
var glyph_index := {}
var glyph_width: Array = []
## Personagem escolhido (nome do arquivo em art/).
var hero := "zeca"


func _init(p_theme: Dictionary) -> void:
	theme = p_theme
	for key in ["zeca", "theo", "luna", "nina", "barata", "pulga", "besouro", "tatu", "veneno", "bumbo", "coracao", "som", "fonte"]:
		tex[key] = load("res://art/%s.png" % key)
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/fonte.json"))
	var chars := String(meta.chars)
	for i in range(chars.length()):
		glyph_index[chars[i]] = i
		glyph_width.append(int(meta.widths[i]))


func c(key: String) -> Color:
	return Color.html(String(theme[key]))


# ---------------------------------------------------------------- básico

func rect(x: float, y: float, w: float, h: float, col: Color) -> void:
	ci.draw_rect(Rect2(roundf(x), roundf(y), roundf(w), roundf(h)), col)


## Caixa com contorno de 1 pixel e cantos cortados.
func frame(r: Rect2, fill: Color, border: Color) -> void:
	var x := roundf(r.position.x)
	var y := roundf(r.position.y)
	var w := roundf(r.size.x)
	var h := roundf(r.size.y)
	rect(x + 1, y, w - 2, h, border)
	rect(x, y + 1, w, h - 2, border)
	rect(x + 1, y + 1, w - 2, h - 2, fill)


## Desenha um quadro de uma folha de sprites com o pé (meio de baixo) em "foot".
func sprite(key: String, idx: int, fw: int, fh: int, foot: Vector2, flip_x := false, flip_y := false, mod := Color.WHITE) -> void:
	var src := Rect2(idx * fw, 0, fw, fh)
	var pos := Vector2(roundf(foot.x - fw * 0.5), roundf(foot.y - fh))
	if not flip_x and not flip_y:
		ci.draw_texture_rect_region(tex[key], Rect2(pos, Vector2(fw, fh)), src, mod)
		return
	var center := pos + Vector2(fw, fh) * 0.5
	ci.draw_set_transform(center, 0.0, Vector2(-1.0 if flip_x else 1.0, -1.0 if flip_y else 1.0))
	ci.draw_texture_rect_region(tex[key], Rect2(-Vector2(fw, fh) * 0.5, Vector2(fw, fh)), src, mod)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ---------------------------------------------------------------- fonte

func text_width(s: String, scale := 1) -> int:
	var w := 0
	for ch in s.to_upper():
		var i: int = glyph_index.get(ch, glyph_index["?"])
		w += (glyph_width[i] + 1) * scale
	return maxi(0, w - scale)


## Texto com sombra dura de pixel. pos = canto de cima à esquerda da linha (a letra começa 2 px abaixo).
## width > 0 centraliza dentro dessa largura.
func text(pos: Vector2, s: String, col: Color, scale := 1, width := 0.0, outline := true) -> void:
	var up := s.to_upper()
	var x := roundf(pos.x)
	if width > 0.0:
		x = roundf(pos.x + (width - text_width(up, scale)) * 0.5)
	var y := roundf(pos.y)
	var oc := Color(c("outline"), col.a)
	if outline:
		for d in [Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
			_text_pass(x + d.x * scale, y + d.y * scale, up, oc, scale)
	_text_pass(x, y, up, col, scale)


func _text_pass(x: float, y: float, s: String, col: Color, scale: int) -> void:
	for ch in s:
		var i: int = glyph_index.get(ch, glyph_index["?"])
		var w: int = glyph_width[i]
		if ch != " ":
			ci.draw_texture_rect_region(tex.fonte, Rect2(x, y, w * scale, 10 * scale), Rect2(i * 6, 0, w, 10), col)
		x += (w + 1) * scale


# ---------------------------------------------------------------- tela

## Células que estão pulando agora (desenhadas por cima, fora do cenário fixo).
static func bumped_cells(sim: GameSim) -> Dictionary:
	var cells := {}
	for b in sim.bumps:
		cells[Vector2i(b.c, b.r)] = true
		if sim.cell(b.c, b.r) == "B":
			cells[Vector2i(b.c - 1 if sim.cell(b.c - 1, b.r) == "B" else b.c, b.r)] = true
			cells[Vector2i(b.c + 1 if sim.cell(b.c + 1, b.r) == "B" else b.c, b.r)] = true
	return cells


## Cenário fixo: fundo, prateleiras, chão, entradas, ralos e bordas.
func draw_static(canvas: CanvasItem, sim: GameSim, view: Dictionary) -> void:
	ci = canvas
	var vp: Vector2 = view.size
	var origin: Vector2 = view.origin
	ci.draw_rect(Rect2(Vector2.ZERO, vp), c("panel"))
	_draw_backdrop(sim, origin)
	_draw_tiles(sim, origin, bumped_cells(sim), false)
	_draw_openings(sim, origin)
	_draw_edge_passages(sim, origin)


## Tudo o que se mexe, por cima da textura do cenário fixo.
func draw(canvas: CanvasItem, sim: GameSim, view: Dictionary, static_tex: Texture2D) -> void:
	ci = canvas
	var vp: Vector2 = view.size
	var origin: Vector2 = view.origin
	var shake := Vector2.ZERO
	if sim.shake > 0.0:
		shake = Vector2(roundf(sin(sim.tick * 1.7) * 2.0), roundf(cos(sim.tick * 2.3) * 2.0))
	origin += shake
	var aw := sim.width * T
	var ah := sim.height * T

	ci.draw_rect(Rect2(Vector2.ZERO, vp), c("panel"))
	if static_tex:
		ci.draw_texture_rect(static_tex, Rect2(shake, vp), false)
	_draw_tiles(sim, origin, bumped_cells(sim), true)
	_draw_bubbles(sim, origin)
	_draw_bumbo_charge(sim, origin)
	_draw_shadows(sim, origin)
	for p in sim.pests:
		_wrapped(sim, origin, p.x, p.w, func(o): _draw_pest(sim, p, o))
	for it in sim.poisons:
		_wrapped(sim, origin, it.x, it.w, func(o): _draw_poison(sim, it, o))
	var pl: Dictionary = sim.player
	if pl.alive and not (pl.invulnerable > 0.0 and (sim.tick / 4) % 2 == 0):
		_wrapped(sim, origin, pl.x, pl.w, func(o): _draw_player(sim, o))
	elif not pl.alive and pl.dying:
		_draw_player(sim, origin)
	_draw_fx(sim, origin)
	_draw_edge_shade(sim, origin)
	_draw_curtain(sim, origin)

	# Painéis laterais cobrem o que passa da borda (o lado de lá é desenhado também).
	var panel := c("panel")
	ci.draw_rect(Rect2(0, 0, origin.x, vp.y), panel)
	ci.draw_rect(Rect2(origin.x + aw, 0, vp.x - origin.x - aw, vp.y), panel)
	ci.draw_rect(Rect2(0, origin.y + ah, vp.x, vp.y - origin.y - ah), panel)
	ci.draw_rect(Rect2(0, 0, vp.x, origin.y), panel)
	# Moldura: deixa claro onde a arena acaba dos dois lados.
	var fr := c("panel_light")
	ci.draw_rect(Rect2(origin.x - 2, origin.y, 2, ah), fr)
	ci.draw_rect(Rect2(origin.x + aw, origin.y, 2, ah), fr)
	_draw_hud(sim, view)


func _wrapped(sim: GameSim, origin: Vector2, x: float, w: float, fn: Callable) -> void:
	fn.call(origin)
	if x + w > sim.width:
		fn.call(origin - Vector2(sim.width * T, 0))
	if x < 1.0:
		fn.call(origin + Vector2(sim.width * T, 0))


# ---------------------------------------------------------------- cenário

func _backdrop(sim: GameSim) -> Dictionary:
	var backdrops: Dictionary = theme.backdrops
	return backdrops.get(String(sim.arena.get("backdrop", "kitchen")), backdrops.values()[0])


func _draw_backdrop(sim: GameSim, origin: Vector2) -> void:
	var bd := _backdrop(sim)
	var aw := sim.width * T
	var ah := sim.height * T
	var wall := Color.html(bd.wall)
	var stripe := Color.html(bd.stripe)
	var decor := String(bd.decor)
	var ox := origin.x
	var oy := origin.y
	rect(ox, oy, aw, ah, wall)
	match decor:
		"bricks":
			for r in range(0, 24):
				var off := 8 if r % 2 == 1 else 0
				for i in range(-1, 17):
					rect(ox + i * T + off + 1, oy + r * 8 + 1, T - 2, 6, stripe)
		"laundry":
			# Azulejo grande, em losango claro.
			for r in range(0, 12):
				for i in range(0, 16):
					if (r + i) % 2 == 0:
						rect(ox + i * T + 1, oy + r * T + 1, T - 2, T - 2, stripe)
		"tiles":
			for r in range(0, 24):
				for i in range(0, 32):
					rect(ox + i * 8 + 1, oy + r * 8 + 1, 6, 6, stripe if (r + i) % 7 != 0 else stripe.darkened(0.06))
		_:
			# Papel de parede listrado com florzinhas.
			for i in range(0, 32, 2):
				rect(ox + i * 8, oy, 3, ah, stripe)
				for r in range(0, 12):
					if (r + i / 2) % 2 == 0:
						var fx0 := ox + i * 8 + 9
						var fy0 := oy + r * T + 7
						rect(fx0, fy0 - 1, 1, 3, stripe.darkened(0.06))
						rect(fx0 - 1, fy0, 3, 1, stripe.darkened(0.06))
	# Rodapé.
	var wy := oy + 138
	var wline := Color.html(bd.wainscot_line)
	rect(ox, wy, aw, oy + ah - wy, Color.html(bd.wainscot))
	rect(ox, wy, aw, 2, wline)
	for i in range(16):
		rect(ox + i * T, wy, 1, oy + ah - wy, wline)

	var soft := stripe.darkened(0.12)
	var ol := c("outline")
	match decor:
		"window":
			var wx := ox + 100
			var wy0 := oy + 6
			frame(Rect2(wx - 2, wy0 - 2, 62, 27), soft, soft.darkened(0.15))
			rect(wx, wy0, 58, 23, Color.html("#bfe9ff"))
			rect(wx + 28, wy0, 2, 23, soft)
			ci.draw_circle(Vector2(wx + 46, wy0 + 8), 4, Color.html("#fff3a6"))
			# Cortininhas.
			for side in [0, 1]:
				var cx: float = wx - 4 if side == 0 else wx + 50
				for k in range(5):
					rect(cx + (k if side == 0 else 4 - k), wy0 - 3 + k * 5, 12 - k * 2, 5, Color.html("#ffc2cd"))
			var clock := Vector2(ox + 180, oy + 58)
			ci.draw_circle(clock, 7, ol)
			ci.draw_circle(clock, 6, Color.WHITE)
			var ang := sim.tick * 0.01
			ci.draw_line(clock, clock + Vector2(roundf(sin(ang) * 4), roundf(-cos(ang) * 4)), ol, 1)
			rect(clock.x, clock.y - 3, 1, 3, ol)
		"jars":
			for i in range(5):
				var x := ox + 19 + i * 51
				var y := oy + 68
				var hgt := 9 + 2 * (i % 3)
				frame(Rect2(x, y - hgt, 10, hgt), soft, soft.darkened(0.2))
				rect(x - 1, y - hgt - 2, 12, 3, soft.darkened(0.25))
				rect(x + 2, y - hgt + 2, 1, hgt - 4, Color(1, 1, 1, 0.45))
		"bricks":
			for i in range(2):
				var win := Rect2(ox + 56 + i * 112, oy + 8, 32, 14)
				frame(win.grow(2), soft, soft.darkened(0.2))
				rect(win.position.x, win.position.y, win.size.x, win.size.y, Color.html("#7f8fb3"))
				rect(win.position.x + 15, win.position.y, 2, win.size.y, soft)
			rect(ox, oy + 122, aw, 3, soft)
		"laundry":
			# Máquina de lavar com a janela redonda cheia de espuma.
			var mx := ox + 147
			var my := oy + 108
			frame(Rect2(mx, my, 26, 30), Color.WHITE, ol)
			rect(mx + 1, my + 1, 24, 6, Color.html("#dfe7f2"))
			rect(mx + 3, my + 3, 6, 2, Color.html("#6f7f96"))
			ci.draw_circle(Vector2(mx + 20, my + 4), 1.5, Color.html("#ff6b8a"))
			var door := Vector2(mx + 13, my + 19)
			ci.draw_circle(door, 8, Color.html("#8fa2bb"))
			ci.draw_circle(door, 6, Color.html("#7cc4ff"))
			ci.draw_circle(door + Vector2(-2, 2), 2, Color.WHITE)
			ci.draw_circle(door + Vector2(2, 3), 1.5, Color.WHITE)
			rect(door.x - 3, door.y - 4, 2, 1, Color(1, 1, 1, 0.8))
			# Varal com meia, camiseta e toalhinha.
			var ly := oy + 52
			rect(ox + 6, ly, 98, 1, soft.darkened(0.25))
			rect(ox + 5, ly - 2, 2, 6, soft.darkened(0.35))
			rect(ox + 103, ly - 2, 2, 6, soft.darkened(0.35))
			var clothes := [[16, 7, 11, "#ff8fa3"], [38, 14, 12, "#ffd84a"], [66, 8, 13, "#8fd0ff"], [86, 10, 9, "#b48cff"]]
			for cl in clothes:
				var cx0: float = ox + float(cl[0])
				var col := Color.html(String(cl[3]))
				frame(Rect2(cx0, ly + 1, float(cl[1]), float(cl[2])), col, col.darkened(0.3))
				rect(cx0 + 1, ly, 1, 3, ol)
				rect(cx0 + float(cl[1]) - 2, ly, 1, 3, ol)
			# Bolhas de sabão paradas na parede.
			for b in [[60, 22, 3], [196, 70, 4], [228, 30, 2], [120, 64, 2]]:
				var bp := Vector2(ox + float(b[0]), oy + float(b[1]))
				ci.draw_arc(bp, float(b[2]), 0, TAU, 12, Color(1, 1, 1, 0.9), 1)
				rect(bp.x - 1, bp.y - 1, 1, 1, Color.WHITE)
		"tiles":
			# Espelho, toalha pendurada e um patinho.
			var mir := Rect2(ox + 132, oy + 100, 26, 19)
			frame(mir.grow(2), soft, soft.darkened(0.2))
			rect(mir.position.x, mir.position.y, mir.size.x, mir.size.y, Color.html("#c8eefc"))
			for k in range(6):
				rect(mir.position.x + 6 + k, mir.position.y + 12 - k * 2, 1, 2, Color.WHITE)
			var bar := Vector2(ox + 182, oy + 102)
			rect(bar.x - 2, bar.y - 1, 22, 2, soft.darkened(0.15))
			frame(Rect2(bar.x + 1, bar.y, 16, 21), Color.html("#ffb3c4"), Color.html("#e07890"))
			for k in range(3):
				rect(bar.x + 2, bar.y + 14 + k * 2, 14, 1, Color.html("#ff8fa8"))
			var duck := Vector2(ox + 24, oy + 80)
			rect(duck.x - 5, duck.y - 4, 10, 4, ol)
			rect(duck.x - 4, duck.y - 4, 8, 3, Color.html("#ffd84a"))
			rect(duck.x + 1, duck.y - 8, 5, 5, ol)
			rect(duck.x + 2, duck.y - 7, 3, 3, Color.html("#ffd84a"))
			rect(duck.x + 6, duck.y - 6, 2, 1, Color.html("#ff9a3c"))
			rect(duck.x + 4, duck.y - 6, 1, 1, ol)


func _draw_shadows(sim: GameSim, origin: Vector2) -> void:
	var shade := Color(0.17, 0.11, 0.23, 0.22)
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
				var w := roundf(b.w * T * s)
				var cx: float = origin.x + (b.x + b.w * 0.5) * T
				rect(cx - w * 0.5, origin.y + r * T, w, 2, shade)
				break


## only_listed = false: desenha tudo menos as células listadas; true: só elas.
func _draw_tiles(sim: GameSim, origin: Vector2, cells: Dictionary, only_listed: bool) -> void:
	if only_listed and cells.is_empty():
		return
	var bd := _backdrop(sim)
	var sh: Dictionary = bd.get("shelf", theme.shelf)
	var fl: Dictionary = bd.get("floor", theme.floor)
	var ol := c("outline")
	for r in range(sim.height):
		for col in range(sim.width):
			var ch := sim.cell(col, r)
			if ch == ".":
				continue
			if cells.has(Vector2i(col, r)) != only_listed:
				continue
			var off := roundf(sim.bump_offset(col, r) * T)
			var x := origin.x + col * T
			var y := origin.y + r * T - off
			if ch == "B":
				if sim.bumbo_uses > 0 and (col == 0 or sim.cell(col - 1, r) != "B"):
					_draw_bumbo(sim, Vector2(x, y))
				continue
			if r == sim.height - 1:
				# Chão de ladrilhos.
				for i in range(2):
					for j in range(2):
						rect(x + i * 8, y + j * 8, 8, 8, Color.html(fl.a) if (col * 2 + i + j) % 2 == 0 else Color.html(fl.b))
				rect(x, y, T, 3, Color.html(fl.edge))
				rect(x, y, T, 1, ol)
				if bd.has("foam"):
					# Chão molhado: brilho de poça e espuma.
					rect(x + 2 + (col * 5) % 7, y + 6 + (col % 3) * 2, 5, 1, Color(1, 1, 1, 0.75))
					_draw_foam(bd, x, y, col, r)
				continue
			# Prateleira: tábua com contorno, topo claro, veio e sombra.
			var left_end := col == 0 or sim.cell(col - 1, r) == "."
			var right_end := col == sim.width - 1 or sim.cell(col + 1, r) == "."
			var x0 := x + (1 if left_end else 0)
			var x1 := x + T - (1 if right_end else 0)
			rect(x0, y + 1, x1 - x0, 13, ol)
			var ix0 := x0 + (1 if left_end else 0)
			var ix1 := x1 - (1 if right_end else 0)
			rect(ix0, y + 2, ix1 - ix0, 11, Color.html(sh.body))
			rect(ix0, y + 2, ix1 - ix0, 3, Color.html(sh.top))
			rect(ix0, y + 10, ix1 - ix0, 3, Color.html(sh.shade))
			var gy := y + 6 + (col * 7 + r) % 3
			rect(x + 3 + (col * 5) % 4, gy, 6, 1, Color.html(sh.grain))
			if bd.has("foam"):
				_draw_foam(bd, x, y, col, r)
			# Mão-francesa embaixo das pontas.
			if left_end or right_end:
				var bc := Color.html(sh.bracket)
				var bx: float = x + (4 if left_end else 10)
				rect(bx, y + 14, 2, 5, bc)
				var dir := 1 if left_end else -1
				for k in range(4):
					rect(bx + dir * (k + 1) + (1 if dir > 0 else 0), y + 18 - k, 1, 1, bc)


## Espuma de sabão em cima do piso (arena escorregadia). Só em algumas casas, sem sorteio.
func _draw_foam(bd: Dictionary, x: float, y: float, col: int, r: int) -> void:
	if (col * 3 + r) % 3 == 1:
		return
	var foam := Color.html(String(bd.foam))
	var shade := Color.html(String(bd.get("foam_shade", bd.foam)))
	var fx0 := x + (col * 7 + r * 3) % 8
	rect(fx0, y - 1, 7, 2, foam)
	rect(fx0 + 1, y - 2, 4, 1, foam)
	rect(fx0 + 1, y + 1, 5, 1, shade)
	if (col + r) % 2 == 0:
		ci.draw_circle(Vector2(fx0 + 8, y - 3), 1.5, foam)


## Bolhas de sabão subindo devagar na arena escorregadia.
func _draw_bubbles(sim: GameSim, origin: Vector2) -> void:
	if not sim.is_slippery():
		return
	var aw := sim.width * T
	var ah := sim.height * T
	for i in range(6):
		var period := 420 + i * 70
		var k := float((sim.tick + i * 137) % period) / period
		var bx := origin.x + fposmod(i * 47.0 + sin(k * TAU * 2.0 + i) * 6.0, aw)
		var by := origin.y + ah - 20 - k * (ah - 30)
		var rad := 1.5 + (i % 3)
		ci.draw_arc(Vector2(roundf(bx), roundf(by)), rad, 0, TAU, 10, Color(1, 1, 1, 0.8 * (1.0 - k)), 1)


func _draw_bumbo(sim: GameSim, pos: Vector2) -> void:
	sprite("bumbo", 0, 32, 16, pos + Vector2(16, 16))
	# Usos que sobram: luzinhas em cima.
	for i in range(sim.bumbo_uses):
		rect(pos.x + 12 + i * 3, pos.y + 4, 2, 2, Color.html("#ffd84a"))


## Bumbo recarregando: fantasma quando está sem usos e barrinha do próximo uso.
func _draw_bumbo_charge(sim: GameSim, origin: Vector2) -> void:
	if sim.bumbo_uses >= int(sim.rules.bumbo_uses):
		return
	for r in range(sim.height):
		for col in range(sim.width):
			if sim.cell(col, r) != "B" or (col > 0 and sim.cell(col - 1, r) == "B"):
				continue
			var pos := origin + Vector2(col * T, r * T)
			if sim.bumbo_uses <= 0:
				sprite("bumbo", 0, 32, 16, pos + Vector2(16, 16), false, false, Color(1, 1, 1, 0.3))
			var bx := pos.x + 6
			var by := pos.y - 5
			rect(bx - 1, by - 1, 22, 4, c("outline"))
			rect(bx, by, 20, 2, Color(0.3, 0.3, 0.4))
			rect(bx, by, roundf(20 * sim.bumbo_charge()), 2, Color.html("#ffd84a"))


func _draw_openings(sim: GameSim, origin: Vector2) -> void:
	var ol := c("outline")
	var dark := Color.html(theme.pipe.dark)
	var metal := Color.html(theme.pipe.body)
	for e in sim.arena.entries:
		if String(e.kind) == "wall":
			var left := String(e.side) == "left"
			var bx: float = origin.x + (0.0 if left else sim.width * T)
			var by := origin.y + float(e.floor_y) * T
			var dir := 1.0 if left else -1.0
			# Buraco na parede: meio arco escuro com tijolinhos soltos.
			for k in range(16):
				var hw := roundf(11.0 * sqrt(1.0 - pow((k - 0.0) / 16.0, 2)))
				rect(bx if left else bx - hw, by - 1 - k, hw, 1, ol)
			for k in range(3):
				rect(bx + dir * (12 + k * 2) - (0 if left else 4), by - 5 - k * 5, 4, 2, metal.darkened(0.1))
		else:
			var cx := origin.x + float(e.x) * T
			var y := origin.y
			# Fresta no teto.
			for k in range(6):
				var hw := 10 - k * 2 + (k % 2)
				rect(cx - hw, y + k, hw * 2, 1, ol)
			rect(cx + 8, y + 3, 3, 1, ol)
			rect(cx + 10, y + 4, 2, 1, ol)
			rect(cx - 11, y + 3, 3, 1, ol)
			rect(cx - 13, y + 5, 2, 1, ol)
	for d in sim.arena.drains:
		var x := origin.x + float(d[0]) * T
		var y := origin.y + float(d[1]) * T
		rect(x + 1, y - 1, 14, 5, ol)
		rect(x + 2, y, 12, 3, dark)
		for k in range(4):
			rect(x + 4 + k * 3, y, 1, 3, metal)


## Bordas da arena: batente escuro de cima a baixo e uma toca em cada piso que
## encosta na borda, para ficar claro que quem passa ali entra num buraco e sai do outro lado.
func _draw_edge_passages(sim: GameSim, origin: Vector2) -> void:
	var ol := c("outline")
	var ah := sim.height * T
	for side in [0, 1]:
		var left: bool = side == 0
		var ex: float = origin.x + (0.0 if left else sim.width * T)
		rect(ex if left else ex - 3, origin.y, 3, ah, Color(ol, 0.5))
		rect(ex + (3 if left else -4), origin.y, 1, ah, Color(1, 1, 1, 0.35))
		var col := 0 if left else sim.width - 1
		for r in range(1, sim.height):
			if not sim.is_solid(col, r) or sim.is_solid(col, r - 1):
				continue
			# Toca em arco, meio dentro da parede.
			var by := origin.y + r * T
			for k in range(18):
				var hw := roundf(10.0 * sqrt(maxf(0.0, 1.0 - pow(k / 18.0, 2))))
				rect(ex if left else ex - hw, by - 1 - k, hw, 1, ol)
				var rim := hw + 1
				rect(ex + rim - 1 if left else ex - rim, by - 1 - k, 1, 1, Color(ol, 0.4))


## Sombra em degraus por cima de quem está entrando na toca da borda.
func _draw_edge_shade(sim: GameSim, origin: Vector2) -> void:
	var ah := sim.height * T
	var ol := c("outline")
	for side in [0, 1]:
		for k in range(4):
			var a := 0.6 - k * 0.15
			var x: float = origin.x + (k * 3 if side == 0 else sim.width * T - (k + 1) * 3)
			rect(x, origin.y, 3, ah, Color(ol, a))


## Cortina que fecha e abre na troca de arena, com o nome da próxima.
func _draw_curtain(sim: GameSim, origin: Vector2) -> void:
	var a := sim.curtain_amount()
	if a <= 0.0:
		return
	var aw := sim.width * T
	var ah := sim.height * T
	var half := roundf(aw * 0.5 * a)
	var cloth := Color.html("#c8324a")
	var fold := cloth.darkened(0.25)
	var light := cloth.lightened(0.15)
	var ol := c("outline")
	for side in [0, 1]:
		var x0: float = origin.x if side == 0 else origin.x + aw - half
		rect(x0, origin.y, half, ah, cloth)
		var i := 0
		while i * 10 < half:
			var fx0 := x0 + i * 10
			rect(fx0, origin.y, minf(3, x0 + half - fx0), ah, fold)
			if fx0 + 5 < x0 + half:
				rect(fx0 + 5, origin.y, minf(1, x0 + half - fx0 - 5), ah, light)
			i += 1
		var edge: float = x0 + half - 1 if side == 0 else x0
		rect(edge, origin.y, 1, ah, ol)
	# Bandô no alto.
	rect(origin.x, origin.y, aw, 9, ol)
	rect(origin.x, origin.y, aw, 8, c("panel_accent"))
	for k in range(16):
		rect(origin.x + k * T + 7, origin.y + 8, 3, 2, c("panel_accent").darkened(0.2))
	if a > 0.8:
		var al := (a - 0.8) / 0.2
		var mid_y := origin.y + ah * 0.5
		text(Vector2(origin.x, mid_y - 22), "Próxima arena", Color(1, 1, 1, al), 1, aw)
		text(Vector2(origin.x, mid_y - 8), sim.curtain_name(), Color(c("panel_accent"), al), 2, aw)
		var tip := sim.curtain_tip()
		if tip != "":
			text(Vector2(origin.x, mid_y + 16), tip, Color(1, 1, 1, al), 1, aw)


# ---------------------------------------------------------------- personagens

const PEST_SHEETS := {
	"walker": {"key": "barata", "w": 16, "h": 12},
	"hopper": {"key": "pulga", "w": 12, "h": 12},
	"armored": {"key": "besouro", "w": 16, "h": 14},
	"roller": {"key": "tatu", "w": 16, "h": 12},
}


func _draw_pest(sim: GameSim, p: Dictionary, origin: Vector2) -> void:
	if p.state == "pipe":
		return
	var sh: Dictionary = PEST_SHEETS[p.kind]
	var flipped: bool = p.state == "flipped" or p.state == "kicked"
	var nervous: bool = p.angry and p.state == "walk"
	var foot: Vector2 = origin + Vector2(p.x + p.w * 0.5, p.y + p.h) * T
	var upside := false
	if p.state == "flipped":
		upside = true
		if p.timer < float(sim.rules.flip_warning_time):
			foot.x += 1 if (sim.tick / 3) % 2 == 0 else -1
	elif p.state == "kicked":
		upside = (sim.tick / 5) % 2 == 0
	elif p.state == "ball" and p.timer < float(sim.rules.flip_warning_time):
		foot.x += 1 if (sim.tick / 3) % 2 == 0 else -1
	elif nervous:
		# Tremidinha de nervoso.
		foot.x += [0, 1, 0, -1][(sim.tick / 2 + int(p.id)) % 4]
	var step_ticks := 4 if nervous else 8
	var frame_i: int = 0 if flipped or float(p.get("stagger", 0.0)) > 0.0 else (sim.tick / step_ticks + int(p.id)) % 2
	if p.kind == "hopper" and not p.on_ground and not flipped:
		frame_i = 1
	var idx := frame_i
	var mod := Color.WHITE
	match p.kind:
		"walker":
			idx = (int(p.id) % 5) * 2 + frame_i
		"armored":
			if p.angry:
				idx = 2 + frame_i
		"roller":
			if p.state == "ball":
				idx = 2
			elif p.state == "rolling":
				var turn := (sim.tick / 3) % 3
				idx = 2 + (turn if p.dir > 0 else 2 - turn)
	if nervous and p.kind != "armored":
		var pulse := 0.5 + 0.5 * sin(sim.tick * 0.5)
		var k := 0.75 if p.last else 0.35 + 0.3 * pulse
		mod = Color(1.0, 1.0 - k * 0.6, 1.0 - k * 0.65)
	elif nervous and p.last:
		mod = Color(1.0, 0.7, 0.7)
	var curled: bool = p.state == "ball" or p.state == "rolling"
	sprite(sh.key, idx, sh.w, sh.h, foot, p.dir < 0 and not curled, upside, mod)
	if flipped and p.state == "flipped":
		# Estrelinhas de tonto.
		var t := sim.tick * 0.15
		for k in range(2):
			var sp := foot + Vector2(roundf(cos(t + k * PI) * 6), -sh.h - 2 + roundf(sin(t + k * PI) * 2))
			rect(sp.x, sp.y, 2, 2, Color.html("#ffd84a"))
	if nervous:
		# Fumacinha de raiva saindo da cabeça.
		for k in range(2):
			var ph := fmod(float(sim.tick) * 0.03 + k * 0.5 + p.id * 0.13, 1.0)
			var hx: float = foot.x + p.dir * 3 - p.dir * ph * 6
			var hy: float = foot.y - sh.h - ph * 8
			var s := 3 - int(ph * 2.0)
			rect(hx, hy, s, s, Color(0.75, 0.72, 0.8, 1.0 - ph))


func _draw_poison(sim: GameSim, it: Dictionary, origin: Vector2) -> void:
	var foot: Vector2 = origin + Vector2(it.x + it.w * 0.5, it.y + it.h) * T
	if it.on_ground:
		foot.y -= 1 if (sim.tick / 8) % 2 == 0 else 0
	sprite("veneno", 0, 10, 14, foot, it.dir < 0)
	# Brilhinho para chamar atenção.
	if (sim.tick / 10) % 3 != 0:
		var sp := foot + Vector2(5, -14)
		rect(sp.x, sp.y - 1, 1, 3, Color(1, 1, 0.7))
		rect(sp.x - 1, sp.y, 3, 1, Color(1, 1, 0.7))


func _draw_player(sim: GameSim, origin: Vector2) -> void:
	var pl: Dictionary = sim.player
	var foot: Vector2 = origin + Vector2(pl.x + pl.w * 0.5, pl.y + pl.h) * T
	var f := int(pl.facing)
	var idx := 0
	var flip_y := false
	if pl.dying:
		idx = 4
		flip_y = (sim.tick / 8) % 2 == 1
	elif not pl.on_ground:
		idx = 3
	elif pl.moving:
		var step := 4 if pl.running else 7
		idx = 1 + (sim.tick / step) % 2
	sprite(hero, idx, 16, 16, foot + Vector2(0, 1), f < 0, flip_y)
	if pl.get("sliding", false) and pl.on_ground and not pl.dying:
		# Escorregando: espirra espuma dos pés, para o lado em que desliza.
		var sd := signf(pl.vx)
		for i in range(3):
			var ph := (sim.tick / 3 + i * 2) % 6
			var px := foot.x + sd * (5 + ph)
			var py := foot.y - 1 - (ph % 3) - i
			rect(px, py, 2, 2, Color(1, 1, 1, 0.9 - ph * 0.12))
	if pl.running and pl.moving and pl.on_ground and not pl.dying:
		# Risquinhos de velocidade atrás.
		for i in range(3):
			var ln := 3 + (sim.tick / 3 + i) % 3
			var y := foot.y - 12 + i * 4
			var x := foot.x - f * 10
			rect(x - (ln if f > 0 else 0), y, ln, 1, Color(1, 1, 1, 0.85))


func _draw_fx(sim: GameSim, origin: Vector2) -> void:
	for f in sim.fx:
		var k: float = f.t / f.life
		var pos: Vector2 = origin + Vector2(f.x, f.y) * T
		var alpha := 1.0 - k
		match String(f.kind):
			"star":
				var r := 3.0 + 12.0 * k
				var col := Color(1, 0.85, 0.3, alpha)
				for i in range(8):
					var a := TAU * i / 8.0
					rect(pos.x + cos(a) * r - 1, pos.y + sin(a) * r - 1, 2, 2, col)
				var s := 4 - int(k * 3.0)
				rect(pos.x - s, pos.y, s * 2 + 1, 1, Color(1, 1, 1, alpha))
				rect(pos.x, pos.y - s, 1, s * 2 + 1, Color(1, 1, 1, alpha))
			"warp":
				var dir := 1.0 if f.x < 1.0 else -1.0
				for i in range(4):
					var a := (i - 1.5) * 0.45
					var d := 2.0 + 11.0 * k
					var s := 3 - int(k * 2.0)
					rect(pos.x + dir * cos(a) * d, pos.y + sin(a) * d, s, s, Color(0.9, 0.85, 0.8, alpha))
			"dust":
				for i in range(5):
					var a := TAU * i / 5.0
					var d := 2.0 + 8.0 * k
					var s := 3 - int(k * 2.0)
					rect(pos.x + cos(a) * d, pos.y + sin(a) * d * 0.5, s, s, Color(0.85, 0.8, 0.75, alpha))
			_:
				var tw := text_width(String(f.text))
				text(Vector2(pos.x - tw * 0.5, pos.y - 12 - 14 * k), String(f.text), Color(1, 0.85, 0.3, alpha))


# ---------------------------------------------------------------- HUD

static func short_time(t: float) -> String:
	var s := int(t)
	return "%d:%02d" % [s / 60, s % 60]


func _draw_hud(sim: GameSim, view: Dictionary) -> void:
	var vp: Vector2 = view.size
	var origin: Vector2 = view.origin
	var aw := sim.width * T
	var text_col := c("panel_text")
	var accent := c("panel_accent")
	var light := c("panel_light")
	var ol := c("outline")
	var pw := origin.x - 4.0
	var rx := origin.x + aw + 3.0
	var rw := vp.x - rx - 1.0

	# Esquerda: horda e vidas. Direita: tempo, moedas e recorde.
	var top := 40.0
	if pw > 30:
		frame(Rect2(1, top, pw, 52), light, ol)
		text(Vector2(1, top + 2), "HORDA", text_col, 1, pw)
		text(Vector2(1, top + 12), str(maxi(sim.horde, 1)), accent, 2, pw)
		var lives := maxi(sim.lives, 0)
		for i in range(lives):
			var row := i / 3
			var in_row := mini(3, lives - row * 3)
			var hx := 1 + pw * 0.5 - in_row * 4.5 + (i % 3) * 9
			sprite("coracao", 0, 7, 7, Vector2(hx + 4, top + 41 + row * 8))
		# Venenos juntados para a próxima vida.
		frame(Rect2(1, top + 56, pw, 18), light, ol)
		var ptxt := "%d/%d" % [sim.poison_count, int(sim.rules.poison.collect)]
		var tw := 10 + 2 + text_width(ptxt)
		var px := 1 + roundf((pw - tw) * 0.5)
		sprite("veneno", 0, 10, 14, Vector2(px + 5, top + 72))
		text(Vector2(px + 12, top + 59), ptxt, text_col)
		_draw_progress(sim, Rect2(1, top + 78, pw, 26))
	if rw > 30:
		# Moedas ficam guardadas na simulação, mas fora da tela por enquanto.
		frame(Rect2(rx, top, rw, 26), light, ol)
		text(Vector2(rx, top + 2), "TEMPO", text_col, 1, rw)
		text(Vector2(rx, top + 13), short_time(sim.elapsed_seconds()), accent, 1, rw)
		var rec: Dictionary = view.record
		if int(rec.horde) > 0:
			frame(Rect2(rx, top + 30, rw, 30), light, ol)
			text(Vector2(rx, top + 32), "RECORDE" if rw >= 44 else "REC.", text_col, 1, rw)
			text(Vector2(rx, top + 44), "H%d %s" % [rec.horde, short_time(float(rec.time))], accent, 1, rw)

	var mid := origin + Vector2(aw * 0.5, sim.height * T * 0.4)
	if sim.combo >= 2 and sim.combo_timer > 0.0:
		text(Vector2(origin.x, origin.y + 14), "COMBO x%d!" % sim.combo, accent, 1, aw)
	if sim.intermission > 0.0 and sim.transition <= 0.0 and not sim.game_over and not (view.get("phase", "play") in ["select", "tutorial"]):
		var n := sim.upcoming_horde()
		var bonus := n > 1 and (n - 1) % int(sim.rules.bonus_every_hordes) == 0
		var bx := Rect2(mid.x - 60, mid.y - 22, 120, 52 if bonus else 42)
		frame(bx, c("panel"), accent)
		text(Vector2(bx.position.x, bx.position.y + 3), "Horda %d!" % n, accent, 2, bx.size.x)
		text(Vector2(bx.position.x, bx.position.y + 28), String(sim.arena.name), text_col, 1, bx.size.x)
		if bonus:
			text(Vector2(bx.position.x, bx.position.y + 39), "+1 vida!", Color(1, 0.55, 0.62), 1, bx.size.x)

	var phase: String = view.get("phase", "play")
	var center := vp * 0.5
	if phase == "offer" or phase == "ad":
		ci.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.1, 0.05, 0.15, 0.6))
		var bx := Rect2(center - Vector2(110, 50), Vector2(220, 100))
		frame(bx, c("panel"), accent)
		if phase == "offer":
			text(Vector2(bx.position.x, bx.position.y + 4), "Acabaram as vidas!", accent, 1, bx.size.x)
			text(Vector2(bx.position.x, bx.position.y + 20), "Ver um anúncio por 1 vida?", text_col, 1, bx.size.x)
			text(Vector2(bx.position.x, bx.position.y + 32), "Só uma vez por partida.", text_col.darkened(0.25), 1, bx.size.x)
			var wr: Rect2 = view.watch_rect
			var sr: Rect2 = view.skip_rect
			frame(wr, Color.html("#3fbf6e"), ol)
			text(Vector2(wr.position.x, wr.position.y + 4), "Assistir", Color.WHITE, 1, wr.size.x)
			frame(sr, light, ol)
			text(Vector2(sr.position.x, sr.position.y + 4), "Não", text_col, 1, sr.size.x)
		else:
			text(Vector2(bx.position.x, bx.position.y + 8), "Anúncio", accent, 2, bx.size.x)
			text(Vector2(bx.position.x, bx.position.y + 34), "(simulado no protótipo)", text_col, 1, bx.size.x)
			text(Vector2(bx.position.x, bx.position.y + 70), "Volta em %d s" % int(ceil(float(view.ad_left))), text_col, 1, bx.size.x)
	elif phase == "select":
		_draw_select(view)
	elif phase == "over":
		ci.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.1, 0.05, 0.15, 0.55))
		var bx := Rect2(center - Vector2(100, 46), Vector2(200, 92))
		frame(bx, c("panel"), accent)
		text(Vector2(bx.position.x, bx.position.y + 6), "Fim de jogo", accent, 2, bx.size.x)
		text(Vector2(bx.position.x, bx.position.y + 32), "Horda %d em %s" % [sim.horde, short_time(sim.elapsed_seconds())], text_col, 1, bx.size.x)
		if view.new_record:
			text(Vector2(bx.position.x, bx.position.y + 46), "Novo recorde!", Color(1, 0.85, 0.3), 1, bx.size.x)
		var rs: String = view.get("rank_status", "")
		if rs != "":
			text(Vector2(bx.position.x, bx.position.y + 58), rs, text_col.darkened(0.2), 1, bx.size.x)
		if view.can_restart:
			text(Vector2(bx.position.x, bx.position.y + 72), "Toque para jogar de novo", text_col, 1, bx.size.x)

	# Botão de som.
	var mr: Rect2 = view.mute_rect
	frame(mr, light, ol)
	sprite("som", 1 if view.muted else 0, 10, 8, mr.get_center() + Vector2(0, 4))
	var rr: Rect2 = view.get("rank_rect", Rect2())
	if rr.has_area():
		frame(rr, light, ol)
		_draw_trophy(rr.get_center().floor())

	# Botões de toque.
	for b in view.buttons:
		var pressed: bool = b.pressed
		var pos: Vector2 = b.pos.round()
		var radius: float = b.radius
		ci.draw_circle(pos, radius + 1, Color(1, 1, 1, 0.5))
		ci.draw_circle(pos, radius, Color(0.12, 0.08, 0.18, 0.45 if pressed else 0.3))
		var s := roundf(radius * 0.4)
		var pts: PackedVector2Array
		match b.id:
			"left":
				pts = PackedVector2Array([pos + Vector2(-s, 0), pos + Vector2(s * 0.7, -s), pos + Vector2(s * 0.7, s)])
			"right":
				pts = PackedVector2Array([pos + Vector2(s, 0), pos + Vector2(-s * 0.7, -s), pos + Vector2(-s * 0.7, s)])
			_:
				pts = PackedVector2Array([pos + Vector2(0, -s), pos + Vector2(s, s * 0.7), pos + Vector2(-s, s * 0.7)])
		ci.draw_colored_polygon(pts, Color(1, 1, 1, 0.95 if pressed else 0.8))

	if phase == "tutorial":
		_draw_tutorial(sim, view)


## Dica do tutorial: cartão com o texto e uma seta piscando no que importa
## (os botões, a praga ou o Bumbo). O cartão fica longe do alvo.
func _draw_tutorial(sim: GameSim, view: Dictionary) -> void:
	var tut: Tutorial = view.tutorial
	var card: Dictionary = Tutorial.CARDS[tut.showing]
	var vp: Vector2 = view.size
	var origin: Vector2 = view.origin
	var aw := sim.width * T
	var ah := sim.height * T
	var accent := c("panel_accent")
	var ol := c("outline")
	var bob := roundf(sin(Time.get_ticks_msec() / 130.0) * 2.0)
	ci.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.1, 0.05, 0.15, 0.35))

	# Alvo da seta, em pixels de tela; "up" = seta embaixo apontando para cima.
	var target := Vector2(-1, -1)
	var up := false
	match String(card.target):
		"walker", "flipped":
			var p = tut.target_pest
			if p != null:
				target = origin + Vector2((p.x + p.w * 0.5) * T, p.y * T - 2)
		"bumbo":
			var bc := Tutorial.bumbo_cell(sim)
			if bc.x >= 0:
				target = origin + Vector2((bc.x + 1) * T, (bc.y + 1) * T + 2)
				up = true
		"buttons":
			for b in view.buttons:
				var r: float = b.radius + 3.0 + absf(bob)
				ci.draw_arc(b.pos.round(), r, 0.0, TAU, 32, Color(1, 0.85, 0.3), 2.0)

	var lines: Array = card.lines
	var bw := 0.0
	for l in lines:
		bw = maxf(bw, text_width(String(l)))
	bw = minf(aw - 8.0, bw + 16.0)
	var bh := 18.0 + lines.size() * 11.0 + 16.0
	var bx := origin.x + roundf((aw - bw) * 0.5)
	# Fica na metade da arena oposta ao alvo; sem alvo na arena, no alto.
	var by := origin.y + 10.0
	if target.y >= 0.0 and target.y < origin.y + ah * 0.5:
		by = origin.y + ah - bh - 10.0
	var box := Rect2(bx, by, bw, bh)
	frame(box, c("panel"), accent)
	text(Vector2(bx, by + 4), String(card.title), accent, 1, bw)
	for i in range(lines.size()):
		text(Vector2(bx, by + 18 + i * 11), String(lines[i]), c("panel_text"), 1, bw)
	if tut.can_dismiss() and (Time.get_ticks_msec() / 400) % 3 != 0:
		text(Vector2(bx, by + bh - 13), "Toque para continuar", Color(1, 0.85, 0.3), 1, bw)

	if target.x >= 0.0:
		var tip := target + Vector2(0, bob if not up else -bob)
		# s: para onde fica a base da seta em relação à ponta.
		var sd := 1.0 if up else -1.0
		var stem := Rect2(tip.x - 2, tip.y + sd * 7 - (0.0 if up else 6.0), 4, 6)
		ci.draw_rect(stem.grow(1), ol)
		ci.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-6, 8 * sd), tip + Vector2(6, 8 * sd)]), ol)
		ci.draw_rect(stem, Color(1, 0.85, 0.3))
		ci.draw_colored_polygon(PackedVector2Array([tip + Vector2(0, 2 * sd), tip + Vector2(-4, 7 * sd), tip + Vector2(4, 7 * sd)]), Color(1, 0.85, 0.3))


## Barra da horda: enche a cada praga eliminada; cheia, a horda acaba.
func _draw_progress(sim: GameSim, r: Rect2) -> void:
	var ol := c("outline")
	var accent := c("panel_accent")
	frame(r, c("panel_light"), ol)
	var full := sim.cleared or (sim.intermission > 0.0 and sim.horde > 0)
	var label := "%d/%d" % [sim.progress if not full else sim.goal, sim.goal]
	text(Vector2(r.position.x, r.position.y + 2), label, c("panel_text"), 1, r.size.x)
	var bar := Rect2(r.position.x + 4, r.position.y + 15, r.size.x - 8, 7)
	rect(bar.position.x - 1, bar.position.y - 1, bar.size.x + 2, bar.size.y + 2, ol)
	rect(bar.position.x, bar.position.y, bar.size.x, bar.size.y, Color(0.12, 0.08, 0.18))
	var k := 1.0 if full else sim.progress_ratio()
	var fill := roundf(bar.size.x * k)
	if fill > 0.0:
		# Cheia, a barra pisca enquanto a horda acaba.
		var col := accent
		if full and (sim.tick / 6) % 2 == 0:
			col = Color(1, 0.95, 0.6)
		rect(bar.position.x, bar.position.y, fill, bar.size.y, col)
		rect(bar.position.x, bar.position.y, fill, 2, col.lightened(0.35))


## Taça do botão de ranking (10x9 px), centrada em `p`.
func _draw_trophy(p: Vector2) -> void:
	var gold := Color.html("#e8b923")
	var shine := Color.html("#fff1a8")
	var dark := Color.html("#a8740f")
	rect(p.x - 4, p.y - 4, 8, 1, dark)
	rect(p.x - 4, p.y - 3, 8, 3, gold)
	rect(p.x - 3, p.y, 6, 1, gold)
	rect(p.x - 2, p.y + 1, 4, 1, dark)
	rect(p.x - 1, p.y + 2, 2, 1, gold)
	rect(p.x - 3, p.y + 3, 6, 1, dark)
	rect(p.x - 3, p.y - 3, 1, 2, shine)
	# Alças.
	rect(p.x - 6, p.y - 3, 2, 1, gold)
	rect(p.x - 6, p.y - 2, 1, 1, gold)
	rect(p.x + 4, p.y - 3, 2, 1, gold)
	rect(p.x + 5, p.y - 2, 1, 1, gold)


## Tela de escolher o personagem: um cartão por personagem, com nome.
func _draw_select(view: Dictionary) -> void:
	var vp: Vector2 = view.size
	var ol := c("outline")
	ci.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.1, 0.05, 0.15, 0.7))
	var first: Rect2 = view.hero_rects[0]
	text(Vector2(0, first.position.y - 26), "Escolha quem vai dedetizar", Color(1, 0.85, 0.3), 1, vp.x)
	var heroes: Array = theme.heroes
	for i in range(heroes.size()):
		var h: Dictionary = heroes[i]
		var r: Rect2 = view.hero_rects[i]
		var sel: bool = i == int(view.hero_index)
		var col := Color.html(String(h.color))
		frame(r.grow(2) if sel else r, col.lightened(0.55) if sel else Color(0.93, 0.95, 0.98), col if sel else ol)
		# Personagem em tamanho dobrado, andando quando está selecionado.
		var t := Time.get_ticks_msec() / 160
		var idx := 1 + t % 2 if sel else 0
		var foot := Vector2(r.get_center().x, r.position.y + 42)
		var tx: Texture2D = tex[String(h.id)]
		ci.draw_texture_rect_region(tx, Rect2(foot - Vector2(16, 32), Vector2(32, 32)),
			Rect2(idx * 16, 0, 16, 16))
		text(Vector2(r.position.x, r.position.y + r.size.y - 13), String(h.name), Color.html("#2b1d3a"), 1, r.size.x, false)
	text(Vector2(0, first.end.y + 12), "Toque no personagem para começar", Color.WHITE, 1, vp.x)
