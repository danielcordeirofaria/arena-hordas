class_name ArenaRenderer
extends RefCounted
## Desenha o estado da simulação usando um tema.
## Só lê o GameSim; nunca muda regra. Trocar o tema troca só cores e imagens.
## Os desenhos são provisórios, feitos com formas simples. Se o tema trouxer
## imagens em "sprites" (por papel: player, walker, hopper, armored, platform,
## floor, bumbo), elas são usadas no lugar.

var theme: Dictionary
var textures := {}
var font: Font


func _init(p_theme: Dictionary) -> void:
	theme = p_theme
	font = ThemeDB.fallback_font
	var sprites: Dictionary = theme.get("sprites", {})
	for role in sprites:
		var tex = load(String(sprites[role]))
		if tex is Texture2D:
			textures[role] = tex


func col(key: String) -> Color:
	return Color.html(String(theme[key]))


func sub_col(group: String, role: String, key: String) -> Color:
	return Color.html(String(theme[group][role][key]))


# ---------------------------------------------------------------- tela

func draw(ci: CanvasItem, sim: GameSim, view: Dictionary) -> void:
	var vp: Vector2 = view.size
	var ts: float = view.tile
	var origin: Vector2 = view.origin
	if sim.shake > 0.0:
		origin += Vector2(sin(sim.tick * 1.7), cos(sim.tick * 2.3)) * 6.0 * (sim.shake / 0.4)
	var aw := sim.width * ts
	var ah := sim.height * ts

	ci.draw_rect(Rect2(Vector2.ZERO, vp), col("panel"))
	_draw_background(ci, origin, ts, sim)
	_draw_tiles(ci, sim, origin, ts)
	for p in sim.pests:
		_draw_wrapped(ci, sim, origin, ts, p.x, p.w, func(o): _draw_pest(ci, sim, p, o, ts))
	if sim.player.alive and not (sim.player.invulnerable > 0.0 and (sim.tick / 4) % 2 == 0):
		_draw_wrapped(ci, sim, origin, ts, sim.player.x, sim.player.w, func(o): _draw_player(ci, sim, o, ts))

	# Painéis laterais cobrem o que passa da borda (o lado de lá é desenhado também).
	var panel := col("panel")
	ci.draw_rect(Rect2(0, 0, origin.x, vp.y), panel)
	ci.draw_rect(Rect2(origin.x + aw, 0, vp.x - origin.x - aw, vp.y), panel)
	ci.draw_rect(Rect2(origin.x, origin.y + ah, aw, vp.y - origin.y - ah), panel)
	_draw_pipes(ci, sim, origin, ts)
	_draw_hud(ci, sim, view)


func _draw_wrapped(_ci: CanvasItem, sim: GameSim, origin: Vector2, ts: float, x: float, w: float, fn: Callable) -> void:
	fn.call(origin)
	if x + w > sim.width:
		fn.call(origin - Vector2(sim.width * ts, 0))
	if x < 1.0:
		fn.call(origin + Vector2(sim.width * ts, 0))


func _draw_background(ci: CanvasItem, origin: Vector2, ts: float, sim: GameSim) -> void:
	ci.draw_rect(Rect2(origin, Vector2(sim.width, sim.height) * ts), col("background"))
	var tile_col := col("background_tiles")
	for r in range(0, sim.height - 1):
		for c in range(sim.width):
			if (r + c) % 2 == 0:
				ci.draw_rect(Rect2(origin + Vector2(c, r) * ts, Vector2(ts, ts)), tile_col)


func _draw_tiles(ci: CanvasItem, sim: GameSim, origin: Vector2, ts: float) -> void:
	for r in range(sim.height):
		for c in range(sim.width):
			var ch := sim.cell(c, r)
			if ch == ".":
				continue
			var off := sim.bump_offset(c, r)
			var pos := origin + Vector2(c, r - off) * ts
			if ch == "B":
				if sim.bumbo_uses > 0 and (c == 0 or sim.cell(c - 1, r) != "B"):
					_draw_bumbo(ci, sim, pos, ts, off)
				continue
			var is_floor := r == sim.height - 1
			var role := "floor" if is_floor else "platform"
			if textures.has(role):
				ci.draw_texture_rect(textures[role], Rect2(pos, Vector2(ts, ts)), false)
				continue
			ci.draw_rect(Rect2(pos, Vector2(ts, ts)), col(role))
			ci.draw_rect(Rect2(pos, Vector2(ts, ts * 0.22)), col(role + "_top"))
			ci.draw_rect(Rect2(pos + Vector2(ts - 2, 0), Vector2(2, ts)), col(role).darkened(0.2))


func _draw_bumbo(ci: CanvasItem, sim: GameSim, pos: Vector2, ts: float, off: float) -> void:
	var rect := Rect2(pos + Vector2(ts * 0.1, ts * 0.05), Vector2(ts * 1.8, ts * 0.9))
	if textures.has("bumbo"):
		ci.draw_texture_rect(textures["bumbo"], rect, false)
		return
	var squash := 1.0 + off * 0.6
	ci.draw_rect(rect, col("bumbo_dark"))
	ci.draw_rect(rect.grow(-4), col("bumbo"))
	for i in range(2):
		var cpos := rect.position + Vector2(rect.size.x * (0.27 + 0.46 * i), rect.size.y * 0.5)
		ci.draw_circle(cpos, ts * 0.3 * squash, col("bumbo_dark"))
		ci.draw_circle(cpos, ts * 0.16 * squash, Color(1, 1, 1, 0.85))
	ci.draw_string(font, rect.position + Vector2(0, rect.size.y + ts * 0.32), "x%d" % sim.bumbo_uses,
		HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, int(ts * 0.3), col("bumbo_dark"))


func _draw_pipes(ci: CanvasItem, sim: GameSim, origin: Vector2, ts: float) -> void:
	var aw := sim.width * ts
	var pipe := col("pipe")
	var dark := col("pipe_dark")
	# Bueiros no chão (entrada) e ralos no alto (saída), nas duas laterais.
	var floor_y := float(sim.arena.pipe_floor_y)
	for ex in sim.arena.exits:
		var y := origin.y + float(ex.floor_y) * ts
		var left := int(ex.dir) > 0
		var x := origin.x - ts * 0.55 if left else origin.x + aw
		ci.draw_rect(Rect2(x, y - ts * 1.25, ts * 0.55, ts * 1.25), pipe)
		ci.draw_rect(Rect2(x + (ts * 0.3 if left else 0.0), y - ts * 1.05, ts * 0.25, ts * 0.9), dark)
	for left in [true, false]:
		var x := origin.x - ts * 0.55 if left else origin.x + aw
		var y := origin.y + floor_y * ts
		ci.draw_rect(Rect2(x, y - ts * 1.25, ts * 0.55, ts * 1.25), pipe)
		ci.draw_rect(Rect2(x + (ts * 0.3 if left else 0.0), y - ts * 1.05, ts * 0.25, ts * 1.05), dark)


# ---------------------------------------------------------------- personagens

func _ellipse(ci: CanvasItem, center: Vector2, radius: Vector2, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(20):
		var a := TAU * i / 20.0
		pts.append(center + Vector2(cos(a) * radius.x, sin(a) * radius.y))
	ci.draw_colored_polygon(pts, color)


func _eyes(ci: CanvasItem, center: Vector2, ts: float, look: float, dizzy: bool) -> void:
	for i in [-1, 1]:
		var e := center + Vector2(i * ts * 0.13, 0)
		ci.draw_circle(e, ts * 0.11, Color.WHITE)
		if dizzy:
			ci.draw_line(e - Vector2(5, 5), e + Vector2(5, 5), Color.BLACK, 2.5)
			ci.draw_line(e - Vector2(5, -5), e + Vector2(5, -5), Color.BLACK, 2.5)
		else:
			ci.draw_circle(e + Vector2(look * ts * 0.04, ts * 0.01), ts * 0.055, Color.BLACK)


func _draw_pest(ci: CanvasItem, sim: GameSim, p: Dictionary, origin: Vector2, ts: float) -> void:
	if p.state == "pipe":
		return
	var rect := Rect2(origin + Vector2(p.x, p.y) * ts, Vector2(p.w, p.h) * ts)
	var flipped: bool = p.state != "walk"
	if p.state == "flipped" and p.timer < float(sim.rules.flip_warning_time):
		rect.position.x += sin(sim.tick * 1.9) * ts * 0.05
	if textures.has(p.kind):
		var r2 := rect
		if flipped:
			r2 = Rect2(rect.position + Vector2(0, rect.size.y), Vector2(rect.size.x, -rect.size.y))
		ci.draw_texture_rect(textures[p.kind], r2, false, Color(1, 0.6, 0.6) if p.last else Color.WHITE)
		return

	var body := sub_col("pests", p.kind, "body")
	var belly := sub_col("pests", p.kind, "belly")
	if p.angry and theme.pests[p.kind].has("angry"):
		body = sub_col("pests", p.kind, "angry")
	if p.last:
		body = col("last_pest")
	var c := rect.get_center()
	var rx := rect.size.x * 0.5
	var ry := rect.size.y * 0.5
	var look := float(p.dir)
	var step := sin(sim.tick * 0.5 + p.id) * ts * 0.06

	if flipped:
		# De barriga para cima, perninhas balançando.
		_ellipse(ci, c + Vector2(0, ry * 0.15), Vector2(rx, ry * 0.8), body)
		_ellipse(ci, c + Vector2(0, -ry * 0.05), Vector2(rx * 0.75, ry * 0.5), belly)
		for i in range(3):
			var lx := c.x + (i - 1) * rx * 0.5
			ci.draw_line(Vector2(lx, c.y - ry * 0.4), Vector2(lx + step, c.y - ry * 1.1), body.darkened(0.4), 3.0)
		_eyes(ci, c + Vector2(look * rx * 0.55, ry * 0.25), ts * 0.8, 0.0, true)
		return

	match p.kind:
		"walker":
			for i in range(3):
				var lx := c.x + (i - 1) * rx * 0.55
				ci.draw_line(Vector2(lx, c.y + ry * 0.4), Vector2(lx + step * (1 if i % 2 == 0 else -1), c.y + ry * 1.0), body.darkened(0.4), 3.0)
			_ellipse(ci, c, Vector2(rx, ry * 0.8), body)
			_ellipse(ci, c + Vector2(-look * rx * 0.15, ry * 0.2), Vector2(rx * 0.55, ry * 0.4), belly)
			var head := c + Vector2(look * rx * 0.6, -ry * 0.15)
			ci.draw_line(head, head + Vector2(look * ts * 0.35, -ts * 0.45), body.darkened(0.3), 2.5)
			ci.draw_line(head, head + Vector2(look * ts * 0.15, -ts * 0.5), body.darkened(0.3), 2.5)
			_eyes(ci, head, ts * 0.85, look, false)
		"hopper":
			var leg := c + Vector2(-look * rx * 0.6, ry * 0.5)
			ci.draw_line(leg, leg + Vector2(-look * ts * 0.25, ts * (0.05 if p.on_ground else 0.3)), body.darkened(0.4), 4.0)
			_ellipse(ci, c, Vector2(rx * 0.95, ry), body)
			_ellipse(ci, c + Vector2(0, ry * 0.3), Vector2(rx * 0.6, ry * 0.45), belly)
			_eyes(ci, c + Vector2(look * rx * 0.3, -ry * 0.2), ts, look, false)
		"armored":
			for i in range(3):
				var lx := c.x + (i - 1) * rx * 0.55
				ci.draw_line(Vector2(lx, c.y + ry * 0.4), Vector2(lx + step, c.y + ry * 1.0), Color(0.15, 0.15, 0.15), 3.0)
			_ellipse(ci, c + Vector2(0, -ry * 0.05), Vector2(rx, ry * 0.9), body)
			ci.draw_line(c + Vector2(0, -ry * 0.9), c + Vector2(0, ry * 0.5), body.darkened(0.35), 3.0)
			_ellipse(ci, c + Vector2(-rx * 0.35, -ry * 0.4), Vector2(rx * 0.18, ry * 0.15), Color(1, 1, 1, 0.5))
			var head := c + Vector2(look * rx * 0.75, ry * 0.15)
			ci.draw_circle(head, ts * 0.2, belly.darkened(0.5))
			_eyes(ci, head, ts * 0.75, look, false)
			if p.angry:
				ci.draw_line(head + Vector2(-ts * 0.18, -ts * 0.16), head + Vector2(-ts * 0.02, -ts * 0.1), Color.BLACK, 3.0)
				ci.draw_line(head + Vector2(ts * 0.18, -ts * 0.16), head + Vector2(ts * 0.02, -ts * 0.1), Color.BLACK, 3.0)


func _draw_player(ci: CanvasItem, sim: GameSim, origin: Vector2, ts: float) -> void:
	var pl: Dictionary = sim.player
	var rect := Rect2(origin + Vector2(pl.x, pl.y) * ts, Vector2(pl.w, pl.h) * ts)
	var f := float(pl.facing)
	if textures.has("player"):
		var r2 := rect
		if f < 0:
			r2 = Rect2(rect.position + Vector2(rect.size.x, 0), Vector2(-rect.size.x, rect.size.y))
		ci.draw_texture_rect(textures["player"], r2, false)
		return
	var t: Dictionary = theme.player
	var overall := Color.html(String(t.overall))
	var cap := Color.html(String(t.cap))
	var skin := Color.html(String(t.skin))
	var tank := Color.html(String(t.tank))
	var c := rect.get_center()
	var w := rect.size.x
	var h := rect.size.y
	var walk: float = sin(sim.tick * 0.45) * ts * 0.08 if pl.moving and pl.on_ground else 0.0

	# Borrifador nas costas.
	ci.draw_rect(Rect2(c.x - f * w * 0.55 - w * 0.12, c.y - h * 0.05, w * 0.24, h * 0.4), tank)
	# Pernas e corpo.
	ci.draw_rect(Rect2(c.x - w * 0.3 + walk, rect.end.y - h * 0.22, w * 0.22, h * 0.22), overall.darkened(0.35))
	ci.draw_rect(Rect2(c.x + w * 0.08 - walk, rect.end.y - h * 0.22, w * 0.22, h * 0.22), overall.darkened(0.35))
	_ellipse(ci, c + Vector2(0, h * 0.12), Vector2(w * 0.45, h * 0.32), overall)
	# Cabeça e boné virado.
	var head := c + Vector2(f * w * 0.05, -h * 0.22)
	ci.draw_circle(head, w * 0.4, skin)
	_ellipse(ci, head + Vector2(0, -w * 0.22), Vector2(w * 0.4, w * 0.2), cap)
	ci.draw_rect(Rect2(head.x - f * w * 0.55 - (w * 0.3 if f < 0 else 0.0), head.y - w * 0.28, w * 0.3, w * 0.1), cap.darkened(0.2))
	_eyes(ci, head + Vector2(f * w * 0.1, w * 0.02), ts * 0.7, f, false)
	ci.draw_arc(head + Vector2(f * w * 0.12, w * 0.16), w * 0.1, 0.2, PI - 0.2, 8, Color(0.4, 0.15, 0.1), 2.0)


# ---------------------------------------------------------------- HUD

func _heart(ci: CanvasItem, pos: Vector2, s: float, color: Color) -> void:
	ci.draw_circle(pos + Vector2(-s * 0.25, 0), s * 0.28, color)
	ci.draw_circle(pos + Vector2(s * 0.25, 0), s * 0.28, color)
	ci.draw_colored_polygon(PackedVector2Array([
		pos + Vector2(-s * 0.52, s * 0.08), pos + Vector2(s * 0.52, s * 0.08), pos + Vector2(0, s * 0.6)]), color)


func _text(ci: CanvasItem, pos: Vector2, text: String, size: int, color: Color, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	ci.draw_string_outline(font, pos, text, align, width, size, 6, Color(0, 0, 0, 0.55))
	ci.draw_string(font, pos, text, align, width, size, color)


func _draw_hud(ci: CanvasItem, sim: GameSim, view: Dictionary) -> void:
	var vp: Vector2 = view.size
	var origin: Vector2 = view.origin
	var ts: float = view.tile
	var aw := sim.width * ts
	var text_col := col("panel_text")
	var accent := col("panel_accent")
	var lw := origin.x - 16.0
	var rx := origin.x + aw + 8.0
	var rw := vp.x - rx - 8.0

	# Esquerda: horda e vidas. Direita: tempo, moedas e recorde.
	# Ficam no meio da altura para não bater nos ralos e nos botões.
	var top := maxf(origin.y + ts * 2.4, vp.y * 0.5 - 120.0)
	_text(ci, Vector2(8, top), "HORDA", 22, text_col, lw, HORIZONTAL_ALIGNMENT_CENTER)
	_text(ci, Vector2(8, top + 50), str(maxi(sim.horde, 1)), 48, accent, lw, HORIZONTAL_ALIGNMENT_CENTER)
	var hearts := maxi(sim.lives, 0)
	for i in range(hearts):
		var row := i / 3
		var colm := i % 3
		_heart(ci, Vector2(8 + lw * 0.5 + (colm - 1) * 36, top + 84 + row * 34), 30, Color(1, 0.33, 0.4))
	_text(ci, Vector2(rx, top), "TEMPO", 22, text_col, rw, HORIZONTAL_ALIGNMENT_CENTER)
	_text(ci, Vector2(rx, top + 38), sim.time_text(), 30, accent, rw, HORIZONTAL_ALIGNMENT_CENTER)
	var coin_text := str(sim.coins)
	var coin_w := font.get_string_size(coin_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	var coin_x := rx + rw * 0.5 - (coin_w + 26) * 0.5
	ci.draw_circle(Vector2(coin_x + 9, top + 70), 10, Color(1, 0.8, 0.2))
	ci.draw_circle(Vector2(coin_x + 9, top + 70), 5, Color(0.85, 0.6, 0.1))
	_text(ci, Vector2(coin_x + 26, top + 79), coin_text, 24, Color(1, 0.85, 0.3))
	var rec: Dictionary = view.record
	if int(rec.horde) > 0:
		_text(ci, Vector2(rx, top + 116), "RECORDE", 18, text_col, rw, HORIZONTAL_ALIGNMENT_CENTER)
		_text(ci, Vector2(rx, top + 142), "H%d · %s" % [rec.horde, GameSim.format_time(float(rec.time))], 18, accent, rw, HORIZONTAL_ALIGNMENT_CENTER)

	var center := origin + Vector2(aw * 0.5, sim.height * ts * 0.38)
	if sim.combo >= 2 and sim.combo_timer > 0.0:
		_text(ci, origin + Vector2(0, 50), "COMBO x%d!" % sim.combo, 30, accent, aw, HORIZONTAL_ALIGNMENT_CENTER)
	if sim.intermission > 0.0 and not sim.game_over:
		var n := sim.upcoming_horde()
		var box := Rect2(center - Vector2(220, 70), Vector2(440, 120))
		ci.draw_rect(box, Color(0.24, 0.17, 0.32, 0.85))
		_text(ci, box.position + Vector2(0, 72), "Horda %d!" % n, 56, accent, box.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		if n > 1 and (n - 1) % int(sim.rules.bonus_every_hordes) == 0:
			_text(ci, box.position + Vector2(0, 108), "+1 vida e Bumbo recarregado", 20, text_col, box.size.x, HORIZONTAL_ALIGNMENT_CENTER)

	if sim.game_over:
		ci.draw_rect(Rect2(Vector2.ZERO, vp), Color(0, 0, 0, 0.55))
		var box := Rect2(vp * 0.5 - Vector2(300, 150), Vector2(600, 300))
		ci.draw_rect(box, col("panel"))
		_text(ci, box.position + Vector2(0, 70), "Fim de jogo", 52, accent, box.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		_text(ci, box.position + Vector2(0, 130), "Horda %d em %s" % [sim.horde, sim.time_text()], 32, text_col, box.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		if view.new_record:
			_text(ci, box.position + Vector2(0, 182), "Novo recorde!", 30, Color(1, 0.85, 0.3), box.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		if view.can_restart:
			_text(ci, box.position + Vector2(0, 260), "Toque para jogar de novo", 24, text_col, box.size.x, HORIZONTAL_ALIGNMENT_CENTER)

	# Botões de toque.
	for b in view.buttons:
		var pressed: bool = b.pressed
		ci.draw_circle(b.pos, b.radius, Color(1, 1, 1, 0.32 if pressed else 0.16))
		ci.draw_arc(b.pos, b.radius, 0, TAU, 40, Color(1, 1, 1, 0.5), 3.0)
		var s: float = b.radius * 0.4
		var pts: PackedVector2Array
		match b.id:
			"left":
				pts = PackedVector2Array([b.pos + Vector2(-s, 0), b.pos + Vector2(s * 0.7, -s), b.pos + Vector2(s * 0.7, s)])
			"right":
				pts = PackedVector2Array([b.pos + Vector2(s, 0), b.pos + Vector2(-s * 0.7, -s), b.pos + Vector2(-s * 0.7, s)])
			_:
				pts = PackedVector2Array([b.pos + Vector2(0, -s), b.pos + Vector2(s, s * 0.7), b.pos + Vector2(-s, s * 0.7)])
		ci.draw_colored_polygon(pts, Color(1, 1, 1, 0.85))
