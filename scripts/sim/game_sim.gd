class_name GameSim
extends RefCounted
## Toda a regra do jogo, sem desenho, som ou nós da cena.
## Avança em passo fixo de 1/60 s e só usa o RNG com a seed da partida,
## então a mesma seed com os mesmos toques gera sempre a mesma partida
## (base para replay, antitrapaça e online no futuro).

const DT := 1.0 / 60.0

var rules: Dictionary
var hordes_data: Dictionary
var arenas: Array = []
var arena_index := 0
var arena: Dictionary
var grid: Array = []
var width := 16
var height := 12
var rng := RandomNumberGenerator.new()

var tick := 0
var horde := 0
var lives := 3
var coins := 0
var combo := 0
var combo_timer := 0.0
var bumbo_uses := 3
## Tempo acumulado para o Bumbo ganhar o próximo uso.
var bumbo_timer := 0.0
var shake := 0.0
var game_over := false
var intermission := 0.0
## Barra da horda: pontos feitos e quantos a horda pede para encher.
var progress := 0
var goal := 5
## Quantas pragas a horda mantém na arena ao mesmo tempo e o peso de cada tipo no sorteio.
var on_screen := 4
var mix: Dictionary = {}
## A barra encheu: as pragas que sobraram fugiram e a horda acaba quando os chutes saírem da tela.
var cleared := false
var spawn_timer := 0.0
var spawn_interval := 4.0
var horde_speed := 1.0
var pests: Array = []
var bumps: Array = []
var events: Array = []
var player: Dictionary = {}
var next_id := 1
## Bônus de veneno andando pela arena.
var poisons: Array = []
var poison_timer := 0.0
var poison_count := 0
## Efeitos visuais curtos (estrela do chute, texto de moedas). Só enfeite, não muda regra.
var fx: Array = []
## Já usou o anúncio que dá uma vida nesta partida.
var continued := false
## Cortina de troca de arena: conta para baixo; no meio dela a arena muda.
var transition := 0.0
var transition_total := 1.0
var pending_arena := -1


## p_arenas: lista de arenas na ordem em que se alternam durante a partida.
func _init(p_rules: Dictionary, p_hordes: Dictionary, p_arenas: Array, seed_value: int) -> void:
	rules = p_rules
	hordes_data = p_hordes
	arenas = p_arenas
	rng.seed = seed_value
	lives = int(rules.start_lives)
	bumbo_uses = int(rules.bumbo_uses)
	intermission = float(rules.first_horde_delay)
	poison_timer = float(rules.poison.first_delay)
	_set_arena(0)


func _set_arena(i: int) -> void:
	arena_index = posmod(i, arenas.size())
	arena = arenas[arena_index]
	grid = arena.tiles
	height = grid.size()
	width = String(grid[0]).length()
	bumps.clear()
	poisons.clear()
	fx.clear()
	_reset_player(arena.player_start)


## Índice da arena usada numa horda: troca a cada "arena_every_hordes".
func arena_for_horde(n: int) -> int:
	var every := maxi(1, int(rules.get("arena_every_hordes", 5)))
	return posmod((maxi(n, 1) - 1) / every, arenas.size())


# ---------------------------------------------------------------- passo

## input: {"left": bool, "right": bool, "jump": bool (segurado), "jump_pressed": bool}
func step(input: Dictionary) -> void:
	events.clear()
	if game_over:
		return
	tick += 1
	shake = maxf(0.0, shake - DT)
	combo_timer -= DT
	if combo_timer <= 0.0:
		combo = 0
	for b in bumps:
		b.t -= DT
	bumps = bumps.filter(func(b): return b.t > 0.0)
	for f in fx:
		f.t += DT
	fx = fx.filter(func(f): return f.t < f.life)

	_update_bumbo()
	if transition > 0.0:
		_update_transition()
		_update_horde()
		return
	_update_player(input)
	_update_pests()
	_update_poisons()
	_check_contacts()
	_update_horde()


func elapsed_seconds() -> float:
	return tick * DT


func time_text() -> String:
	return format_time(elapsed_seconds())


static func format_time(t: float) -> String:
	var total := int(t)
	return "%02d:%02d.%d" % [total / 60, total % 60, int(t * 10.0) % 10]


# ---------------------------------------------------------------- grade

func cell(c: int, r: int) -> String:
	if r < 0 or r >= height:
		return "."
	return String(grid[r])[posmod(c, width)]


func is_solid(c: int, r: int) -> bool:
	var ch := cell(c, r)
	if ch == "#":
		return true
	if ch == "B":
		return bumbo_uses > 0
	return false


func bump_offset(c: int, r: int) -> float:
	for b in bumps:
		if b.r == r and b.c == posmod(c, width):
			return sin(PI * (1.0 - b.t / 0.2)) * 0.3
	return 0.0


func wrap_dx(a: float, b: float) -> float:
	return fposmod(a - b + width * 0.5, width) - width * 0.5


# ---------------------------------------------------------------- corpos

## Move um corpo (dicionário com x, y, w, h, vx, vy, on_ground).
## As plataformas só colidem por cima (pés) e por baixo (cabeça).
## Devolve a célula batida com a cabeça, ou (-1, -1).
func _move_body(b: Dictionary, solid_sides: bool) -> Vector2i:
	var hit := Vector2i(-1, -1)
	b.on_ground = false

	var old_cx := fposmod(float(b.x) + float(b.w) * 0.5, width)
	b.x += b.vx * DT
	if solid_sides:
		var r0 := int(floor(b.y + 0.05))
		var r1 := int(floor(b.y + b.h - 0.05))
		if b.vx > 0.0:
			var c := int(floor(b.x + b.w))
			for r in range(r0, r1 + 1):
				if is_solid(c, r):
					b.x = c - b.w
					b.vx = 0.0
					break
		elif b.vx < 0.0:
			var c := int(floor(b.x))
			for r in range(r0, r1 + 1):
				if is_solid(c, r):
					b.x = c + 1.0
					b.vx = 0.0
					break
	if absf(fposmod(float(b.x) + float(b.w) * 0.5, width) - old_cx) > width * 0.5:
		# Atravessou a borda: some numa toca de um lado e sai na do outro.
		var cy: float = b.y + b.h * 0.5
		_add_fx("warp", 0.0, cy, "", 0.45)
		_add_fx("warp", float(width), cy, "", 0.45)
	b.x = fposmod(b.x, width)

	var prev_top: float = b.y
	var prev_bottom: float = b.y + b.h
	b.y += b.vy * DT
	var c0 := int(floor(b.x + 0.05))
	var c1 := int(floor(b.x + b.w - 0.05))
	if b.vy >= 0.0:
		var r := int(floor(b.y + b.h))
		if prev_bottom <= r + 0.01:
			for c in range(c0, c1 + 1):
				if is_solid(c, r):
					b.y = r - b.h
					b.vy = 0.0
					b.on_ground = true
					break
	else:
		var r := int(floor(b.y))
		if prev_top >= r + 1 - 0.01:
			var cx: float = b.x + b.w * 0.5
			var best := -999
			for c in range(c0, c1 + 1):
				if is_solid(c, r):
					if best == -999 or absf(c + 0.5 - cx) < absf(best + 0.5 - cx):
						best = c
			if best != -999:
				b.y = r + 1.0
				b.vy = 0.0
				hit = Vector2i(posmod(best, width), r)
	return hit


# ---------------------------------------------------------------- jogador

func _reset_player(pos: Array) -> void:
	var p: Dictionary = rules.player
	player = {
		"x": float(pos[0]), "y": float(pos[1]),
		"w": float(p.width), "h": float(p.height),
		"vx": 0.0, "vy": 0.0, "on_ground": false,
		"facing": 1, "alive": true, "respawn": 0.0,
		"invulnerable": 0.0, "coyote": 0.0, "buffer": 0.0,
		"moving": false, "running": false, "dying": false, "sliding": false,
	}


## A arena atual tem chão ensaboado (o personagem escorrega).
func is_slippery() -> bool:
	return bool(arena.get("slippery", false))


func _update_player(input: Dictionary) -> void:
	var pr: Dictionary = rules.player
	if not player.alive:
		# Animação de morte: pula, gira e cai para fora da tela.
		if player.dying:
			player.vy = minf(player.vy + float(rules.gravity) * 0.6 * DT, 30.0)
			player.y += player.vy * DT
		player.respawn -= DT
		if player.respawn <= 0.0:
			if lives <= 0:
				game_over = true
				events.append({"type": "game_over"})
			else:
				_reset_player(arena.respawn)
				player.invulnerable = float(rules.invulnerable_time)
				events.append({"type": "respawn"})
		return

	player.invulnerable = maxf(0.0, player.invulnerable - DT)
	var dir := int(input.get("right", false)) - int(input.get("left", false))
	if dir != 0:
		player.facing = dir
	player.moving = dir != 0
	player.running = dir != 0 and input.get("run", false)
	var target := dir * float(pr.run_speed if player.running else pr.speed)
	var accel := float(pr.accel)
	player.sliding = false
	if player.on_ground and is_slippery():
		# Chão ensaboado: ganha velocidade devagar, freia devagar e demora para virar.
		var sl: Dictionary = rules.get("slippery", {})
		var speeding_up: bool = dir != 0 and absf(target) > absf(player.vx) \
			and (player.vx == 0.0 or signf(player.vx) == dir)
		if speeding_up:
			accel = float(sl.get("accel", 12.0))
		elif dir != 0 and signf(player.vx) == -dir:
			accel = float(sl.get("turn", 9.0))
		else:
			accel = float(sl.get("friction", 3.5))
		player.sliding = not speeding_up and absf(player.vx) > 0.8
	player.vx = move_toward(player.vx, target, accel * DT)

	if player.on_ground:
		player.coyote = float(pr.coyote_time)
	else:
		player.coyote -= DT
	if input.get("jump_pressed", false):
		player.buffer = float(pr.jump_buffer)
	else:
		player.buffer -= DT

	var g := float(rules.gravity)
	if player.buffer > 0.0 and player.coyote > 0.0:
		player.vy = -sqrt(2.0 * g * float(pr.jump_height))
		player.buffer = 0.0
		player.coyote = 0.0
		events.append({"type": "jump"})

	if player.vy < 0.0 and not input.get("jump", false):
		g *= float(pr.short_jump_gravity_mult)
	player.vy = minf(player.vy + g * DT, float(rules.max_fall_speed))

	var hit := _move_body(player, true)
	if hit.x >= 0:
		_bump(hit.x, hit.y)


## O Bumbo recarrega por tempo: ganha um uso a cada bumbo_recharge_time segundos,
## até o máximo.
func _update_bumbo() -> void:
	var max_uses := int(rules.bumbo_uses)
	if bumbo_uses >= max_uses:
		bumbo_timer = 0.0
		return
	bumbo_timer += DT
	if bumbo_timer >= float(rules.bumbo_recharge_time):
		bumbo_timer = 0.0
		bumbo_uses += 1
		events.append({"type": "bumbo_ready"})


## Quanto falta para o próximo uso do Bumbo, de 0 a 1.
func bumbo_charge() -> float:
	return clampf(bumbo_timer / float(rules.bumbo_recharge_time), 0.0, 1.0)


func _bump(c: int, r: int) -> void:
	bumps.append({"c": c, "r": r, "t": 0.2})
	if cell(c, r) == "B":
		bumbo_uses -= 1
		shake = float(rules.bumbo_shake_time)
		events.append({"type": "bumbo"})
		for p in pests:
			if not p.on_ground:
				continue
			if p.state == "walk":
				_hit_pest(p, true)
			elif p.state == "flipped" or p.state == "ball":
				# O Bumbo também desvira quem estava virado (e desenrola o tatuzinho).
				_recover(p)
		return
	events.append({"type": "bump", "c": c, "r": r})
	# Garrafa de veneno em cima do piso golpeado: dá um pulo para a frente.
	for it in poisons:
		if not it.on_ground or absf(it.y + it.h - r) > 0.1:
			continue
		if absf(wrap_dx(it.x + it.w * 0.5, c + 0.5)) < 1.0:
			it.vy = -float(rules.poison.bump_jump)
			it.on_ground = false
			it.hopping = true
	for p in pests:
		if not (p.state in ["walk", "flipped", "ball"]) or not p.on_ground:
			continue
		if absf(p.y + p.h - r) > 0.1:
			continue
		if absf(wrap_dx(p.x + p.w * 0.5, c + 0.5)) < 1.0:
			if p.state == "flipped":
				# Bater de novo embaixo de uma praga virada faz ela levantar, mais nervosa.
				_recover(p)
			elif p.state == "ball":
				p.vy = -6.0
				p.timer = float(rules.pests[p.kind].ball_time)
			else:
				_hit_pest(p, false)


func _kill_player() -> void:
	player.alive = false
	player.dying = true
	player.vx = 0.0
	player.vy = -11.0
	player.respawn = float(rules.respawn_delay)
	lives = maxi(lives - 1, 0)
	_add_fx("star", player.x + player.w * 0.5, player.y + player.h * 0.5)
	events.append({"type": "hurt"})


func _add_fx(kind: String, x: float, y: float, text := "", life := 0.6) -> void:
	fx.append({"kind": kind, "x": x, "y": y, "t": 0.0, "life": life, "text": text})


# ---------------------------------------------------------------- pragas

## Coloca um corpo numa entrada da arena: fresta no teto (cai de cima)
## ou buraco na parede (sai andando de uma plataforma da borda).
func _place_at_entry(b: Dictionary, entry: Dictionary) -> void:
	if String(entry.kind) == "wall":
		var left := String(entry.side) == "left"
		b.x = 0.0 if left else width - b.w
		b.y = float(entry.floor_y) - b.h
		b.dir = 1 if left else -1
	else:
		b.x = fposmod(float(entry.x) - b.w * 0.5, width)
		b.y = -b.h - 0.2
		b.dir = int(entry.dir)
	b.vx = 0.0
	b.vy = 0.0
	b.on_ground = false
	_add_fx("dust", float(entry.get("x", 0.5 if String(entry.get("side", "")) == "left" else width - 0.5)),
		0.1 if String(entry.kind) != "wall" else float(entry.floor_y) - 0.5)


func _random_entry() -> Dictionary:
	var entries: Array = arena.entries
	return entries[rng.randi_range(0, entries.size() - 1)]


## Se o corpo está andando sobre um ralo, devolve true.
func _over_drain(b: Dictionary) -> bool:
	if not b.on_ground:
		return false
	var feet := int(round(b.y + b.h))
	var cx: float = fposmod(b.x + b.w * 0.5, width)
	for d in arena.drains:
		if int(d[1]) == feet and cx >= float(d[0]) + 0.3 and cx <= float(d[0]) + 0.7:
			return true
	return false


## A pulga no ar com os pés a até hop_drain_height casas acima de um ralo,
## e o meio do corpo em cima da casa dele.
func _hops_over_drain(b: Dictionary) -> bool:
	if b.on_ground:
		return false
	var feet: float = b.y + b.h
	var cx: float = fposmod(b.x + b.w * 0.5, width)
	var reach := float(rules.pests[b.kind].get("hop_drain_height", 1.2))
	for d in arena.drains:
		var top := float(d[1])
		if feet <= top + 0.05 and feet >= top - reach and cx >= float(d[0]) and cx < float(d[0]) + 1.0:
			return true
	return false


func _spawn_pest(kind: String) -> void:
	var k: Dictionary = rules.pests[kind]
	var w := float(k.width)
	var h := float(k.height)
	var p := {
		"id": next_id, "kind": kind,
		"x": 0.0, "y": 0.0, "w": w, "h": h,
		"vx": 0.0, "vy": 0.0, "on_ground": false,
		"dir": 1,
		"speed": horde_speed * float(k.speed_mult),
		"hits": int(k.hits),
		"state": "walk", "timer": 0.0,
		"hop_timer": float(k.get("hop_interval", 0.0)),
		"angry": false, "last": false,
		"cooldown": 0.0, "rolled_over": [], "level": 0, "stagger": 0.0,
		"base_speed": horde_speed * float(k.speed_mult),
	}
	_place_at_entry(p, _random_entry())
	next_id += 1
	pests.append(p)
	events.append({"type": "spawn", "kind": kind})


func _hit_pest(p: Dictionary, from_bumbo: bool) -> void:
	if rules.pests[p.kind].has("roll_speed"):
		_curl(p)
		p.vy = -6.0
		events.append({"type": "flip"})
		return
	p.hits -= 1
	if p.hits > 0 and not from_bumbo:
		p.angry = true
		p.speed *= float(rules.pests[p.kind].get("angry_speed_mult", 1.0))
		p.vy = -5.0
		p.on_ground = false
		p.stagger = float(rules.pests[p.kind].get("stagger_time", 0.0))
		events.append({"type": "angry"})
		return
	p.state = "flipped"
	p.timer = float(rules.flip_time)
	p.vy = -7.0
	p.vx = 0.0
	events.append({"type": "flip"})


func _update_pests() -> void:
	var g := float(rules.gravity)
	for p in pests:
		var k: Dictionary = rules.pests[p.kind]
		p.cooldown = maxf(0.0, float(p.get("cooldown", 0.0)) - DT)
		match p.state:
			"walk":
				if k.has("hop_speed"):
					# Pulga: não anda. Fica parada, pula para a frente e para de novo.
					if p.on_ground:
						p.vx = 0.0
						p.hop_timer -= DT
						if p.hop_timer <= 0.0:
							p.vy = -float(k.hop_speed)
							p.on_ground = false
							p.hop_timer = maxf(float(k.hop_min_interval), float(k.hop_interval) / sqrt(p.speed))
					if not p.on_ground:
						# Cada pulo avança um número fixo de casas: 2 calma, 3 nervosa, 4 muito nervosa.
						var dist: float = float(k.hop_tiles[mini(int(p.level), k.hop_tiles.size() - 1)])
						var air := 2.0 * float(k.hop_speed) / g - DT
						p.vx = p.dir * dist / air
				elif float(p.get("stagger", 0.0)) > 0.0:
					# Besouro levou a 1a batida: pula para trás e, assim que pousa,
					# já volta a andar para a frente.
					p.stagger -= DT
					if p.on_ground:
						p.stagger = 0.0
						p.vx = p.dir * p.speed
					else:
						p.vx = -p.dir * float(k.get("stagger_back_speed", 5.0))
				else:
					p.vx = p.dir * p.speed
				# Passou por cima de um ralo: entra nele. A pulga também entra se
				# o pulo passar baixinho por cima dele, sem precisar pousar ali.
				if _over_drain(p) or (k.has("hop_speed") and _hops_over_drain(p)):
					p.state = "pipe"
					p.timer = float(rules.pipe_time)
					_add_fx("dust", p.x + p.w * 0.5, p.y + p.h - 0.1)
				else:
					p.vy = minf(p.vy + g * DT, float(rules.max_fall_speed))
					var wanted: float = p.vx
					_move_body(p, true)
					# Bateu de lado num obstáculo: vira para o outro lado.
					# No ar ela segue na mesma direção; só vira se encostar em algo.
					if wanted != 0.0 and p.vx == 0.0 and float(p.get("stagger", 0.0)) <= 0.0:
						p.dir = -p.dir
			"flipped", "ball":
				p.vx = 0.0
				p.vy = minf(p.vy + g * DT, float(rules.max_fall_speed))
				_move_body(p, false)
				p.timer -= DT
				if p.timer <= 0.0:
					_recover(p)
			"rolling":
				p.vx = p.dir * float(k.roll_speed)
				p.vy = minf(p.vy + g * DT, float(rules.max_fall_speed))
				if _over_drain(p):
					# Bola que cai no ralo sai do jogo e conta como praga eliminada.
					_reward(p)
					_add_fx("dust", p.x + p.w * 0.5, p.y + p.h - 0.1)
					p.state = "gone"
					continue
				_move_body(p, true)
				if p.vx == 0.0:
					p.dir = -p.dir
					events.append({"type": "bump"})
				p.timer -= DT
				if p.timer <= 0.0:
					_curl(p)
				_roll_into_pests(p)
			"pipe":
				p.timer -= DT
				if p.timer <= 0.0:
					# Volta por uma das entradas da arena.
					_place_at_entry(p, _random_entry())
					p.state = "walk"
			"kicked":
				p.vy = minf(p.vy + g * DT, 30.0)
				p.x = fposmod(p.x + p.vx * DT, width)
				p.y += p.vy * DT

	# Uma praga de pé não atravessa outra (de pé ou virada): ao encostar
	# na que está à sua frente, vira para o outro lado.
	for a in pests:
		if a.state != "walk":
			continue
		for b in pests:
			if b == a or not (b.state in ["walk", "flipped", "ball"]):
				continue
			var dy: float = (a.y + a.h * 0.5) - (b.y + b.h * 0.5)
			if absf(dy) >= (a.h + b.h) * 0.4:
				continue
			var dx := wrap_dx(b.x + b.w * 0.5, a.x + a.w * 0.5)
			if absf(dx) < (a.w + b.w) * 0.5 and signf(dx) == a.dir:
				a.dir = -a.dir
				events.append({"type": "turn"})

	pests = pests.filter(func(p): return p.state != "gone" and not (p.state == "kicked" and p.y > height + 1.0))


## Levanta (praga virada ou tatuzinho que era bola): volta andando,
## um nível mais nervosa e mais rápida.
func _recover(p: Dictionary) -> void:
	var k: Dictionary = rules.pests[p.kind]
	p.state = "walk"
	p.hits = int(k.hits)
	p.level = int(p.level) + 1
	if k.has("hop_tiles") and int(p.level) >= k.hop_tiles.size():
		# A pulga passou do nível mais nervoso: volta ao normal.
		p.level = 0
		p.speed = p.base_speed
		p.angry = false
		p.vy = -5.0
		p.cooldown = 0.3
		events.append({"type": "recover"})
		return
	p.speed *= float(rules.recover_speed_mult)
	p.angry = true
	p.vy = -5.0
	p.cooldown = 0.3
	events.append({"type": "recover"})
	events.append({"type": "angry"})


## Tatuzinho vira bola e fica parado um tempo.
func _curl(p: Dictionary) -> void:
	p.state = "ball"
	p.timer = float(rules.pests[p.kind].ball_time)
	p.vx = 0.0
	p.cooldown = 0.3
	p.rolled_over = []


func _roll(p: Dictionary, dir: int) -> void:
	p.state = "rolling"
	p.dir = dir
	p.timer = float(rules.pests[p.kind].roll_time)
	p.cooldown = 0.3
	p.rolled_over = []
	events.append({"type": "kick", "combo": 0})


## A bola rolando vira quem estiver de pé e desvira quem já estava virado.
func _roll_into_pests(p: Dictionary) -> void:
	var touching := []
	for q in pests:
		if q == p or q.state == "pipe" or q.state == "kicked" or q.state == "gone":
			continue
		var dx := wrap_dx(q.x + q.w * 0.5, p.x + p.w * 0.5)
		var dy: float = (q.y + q.h * 0.5) - (p.y + p.h * 0.5)
		if absf(dx) >= (p.w + q.w) * 0.5 or absf(dy) >= (p.h + q.h) * 0.5:
			continue
		touching.append(q.id)
		if p.rolled_over.has(q.id):
			continue
		match q.state:
			"walk":
				if rules.pests[q.kind].has("roll_speed"):
					_curl(q)
				else:
					q.state = "flipped"
					q.timer = float(rules.flip_time)
					q.vy = -7.0
					q.vx = 0.0
				events.append({"type": "flip"})
				_add_fx("star", q.x + q.w * 0.5, q.y + q.h * 0.5)
			"flipped":
				_recover(q)
	p.rolled_over = touching


func _check_contacts() -> void:
	if not player.alive:
		return
	var s := float(rules.hitbox_scale)
	var pcx: float = player.x + player.w * 0.5
	var pcy: float = player.y + player.h * 0.5
	for p in pests:
		if not (p.state in ["walk", "flipped", "ball", "rolling"]):
			continue
		var dx := wrap_dx(p.x + p.w * 0.5, pcx)
		var dy: float = (p.y + p.h * 0.5) - pcy
		if absf(dx) >= (p.w + player.w) * 0.5 * s or absf(dy) >= (p.h + player.h) * 0.5 * s:
			continue
		var roller: bool = rules.pests[p.kind].has("roll_speed")
		# Pisão: caindo e com os pés na parte de cima do tatuzinho.
		var stomp: bool = roller and player.vy > 0.0 and (player.y + player.h) - p.y < 0.5
		if stomp:
			if p.cooldown > 0.0:
				continue
			match p.state:
				"walk", "rolling":
					_curl(p)
				"ball":
					# Pular de novo na bola: rola para o lado em que o Zeca está indo.
					_roll(p, int(player.facing))
			player.vy = -float(rules.stomp_bounce)
			events.append({"type": "jump"})
			_add_fx("star", p.x + p.w * 0.5, p.y)
			continue
		match p.state:
			"flipped":
				_kick(p, dx)
			"ball":
				# Encostar na bola faz ela rolar para a frente, para longe do Zeca.
				if p.cooldown <= 0.0:
					_roll(p, 1 if dx >= 0.0 else -1)
			"rolling":
				# A bola rolando machuca o personagem (menos logo depois de ele
				# mesmo ter chutado, para não se machucar no próprio chute).
				if p.cooldown <= 0.0 and player.invulnerable <= 0.0:
					_kill_player()
					return
			_:
				if player.invulnerable <= 0.0:
					_kill_player()
					return


func _kick(p: Dictionary, dx: float) -> void:
	p.state = "kicked"
	p.vx = (1.0 if dx >= 0.0 else -1.0) * float(rules.kick_speed)
	p.vy = -10.0
	_reward(p)


## Praga eliminada: enche a barra da horda (os pontos de cada tipo ficam em
## rules.json) e conta o combo.
func _reward(p: Dictionary) -> void:
	if combo_timer > 0.0:
		combo += 1
	else:
		combo = 1
	combo_timer = float(rules.combo_window)
	coins += combo
	var pts := int(rules.pests[p.kind].get("points", 1))
	if not cleared:
		progress = mini(goal, progress + pts)
	_add_fx("star", p.x + p.w * 0.5, p.y + p.h * 0.5)
	_add_fx("text", p.x + p.w * 0.5, p.y - 0.2, "+%d" % pts, 0.9)
	events.append({"type": "kick", "combo": combo, "points": pts})


# ---------------------------------------------------------------- hordas

## Plano da horda n: pontos para encher a barra (sobem a cada horda), quantas
## pragas ficam na arena ao mesmo tempo, peso de cada tipo no sorteio,
## velocidade e intervalo entre entradas (estes dois só mudam em degraus).
func horde_plan(n: int) -> Dictionary:
	var list: Array = hordes_data.hordes
	var kinds: Dictionary = (list[clampi(n, 1, list.size()) - 1] as Dictionary).duplicate()
	var gl: Dictionary = hordes_data.goal
	var os: Dictionary = hordes_data.on_screen
	var sp: Dictionary = hordes_data.speed
	var iv: Dictionary = hordes_data.interval
	var sl := n / maxi(1, int(sp.every))
	var il := n / maxi(1, int(iv.every))
	return {
		"goal": int(gl.start) + int(gl.step) * (maxi(n, 1) - 1),
		"on_screen": mini(int(os.max), int(os.start) + int(os.step) * ((maxi(n, 1) - 1) / maxi(1, int(os.every)))),
		"kinds": kinds,
		"speed": minf(float(sp.max), float(sp.start) + float(sp.step) * sl),
		"interval": maxf(float(iv.min), float(iv.start) - float(iv.step) * il),
	}


func _start_horde(n: int) -> void:
	horde = n
	var plan := horde_plan(n)
	horde_speed = plan.speed
	spawn_interval = plan.interval
	goal = plan.goal
	on_screen = plan.on_screen
	mix = plan.kinds
	progress = 0
	cleared = false
	spawn_timer = 0.3
	var every := int(rules.bonus_every_hordes)
	if n > 1 and (n - 1) % every == 0:
		lives = mini(lives + 1, int(rules.max_lives))
		events.append({"type": "bonus"})
	events.append({"type": "horde_start", "horde": n})


## Sorteia o tipo da próxima praga com os pesos da horda (sempre com a seed).
func _pick_kind() -> String:
	var total := 0
	for k in mix:
		total += int(mix[k])
	var roll := rng.randi_range(1, maxi(1, total))
	for k in mix:
		roll -= int(mix[k])
		if roll <= 0:
			return String(k)
	return "walker"


## Pragas que ainda contam na arena (as chutadas já saíram do jogo).
func pests_in_play() -> int:
	return pests.filter(func(p): return p.state != "kicked" and p.state != "gone").size()


## 0 a 1: quanto da barra da horda já encheu.
func progress_ratio() -> float:
	return clampf(float(progress) / float(maxi(1, goal)), 0.0, 1.0)


func _update_horde() -> void:
	if intermission > 0.0:
		intermission -= DT
		if intermission <= 0.0:
			_start_horde(horde + 1)
		return
	if horde == 0:
		return
	if not cleared:
		if progress >= goal:
			# Barra cheia: as pragas que sobraram fogem e a horda termina.
			cleared = true
			for p in pests:
				if p.state != "kicked":
					_add_fx("dust", p.x + p.w * 0.5, p.y + p.h - 0.1)
					p.state = "gone"
			pests = pests.filter(func(p): return p.state != "gone")
			events.append({"type": "horde_full", "horde": horde})
		else:
			# Sempre o mesmo número de pragas: quando uma sai, outra entra.
			if pests_in_play() < on_screen:
				spawn_timer -= DT
				if spawn_timer <= 0.0:
					_spawn_pest(_pick_kind())
					spawn_timer = spawn_interval
			return
	if pests.is_empty():
		intermission = float(rules.intermission_time)
		events.append({"type": "horde_clear", "horde": horde})
		var next_arena := arena_for_horde(horde + 1)
		if next_arena != arena_index:
			# Fecha a cortina, troca a arena no escuro e abre de novo.
			pending_arena = next_arena
			transition_total = float(rules.get("arena_transition_time", 1.4))
			transition = transition_total
			events.append({"type": "curtain"})


func _update_transition() -> void:
	var half := transition_total * 0.5
	var before := transition
	transition = maxf(0.0, transition - DT)
	if before > half and transition <= half and pending_arena >= 0:
		_set_arena(pending_arena)
		pending_arena = -1
		player.invulnerable = float(rules.invulnerable_time)
		events.append({"type": "arena", "name": arena.name})


## 0 = aberta, 1 = fechada.
func curtain_amount() -> float:
	if transition <= 0.0:
		return 0.0
	var k := 1.0 - transition / transition_total
	var a := k * 2.0 if k < 0.5 else (1.0 - k) * 2.0
	return clampf(a * 1.35, 0.0, 1.0)


## Nome da arena que a cortina anuncia.
func curtain_name() -> String:
	if pending_arena >= 0:
		return String(arenas[pending_arena].name)
	return String(arena.name)


## Aviso curto da arena que a cortina anuncia (ex.: chão ensaboado), ou "".
func curtain_tip() -> String:
	var a: Dictionary = arenas[pending_arena] if pending_arena >= 0 else arena
	return String(a.get("tip", ""))


# ---------------------------------------------------------------- veneno

func _update_poisons() -> void:
	var pr: Dictionary = rules.poison
	if horde > 0 and intermission <= 0.0:
		poison_timer -= DT
		if poison_timer <= 0.0:
			poison_timer = rng.randf_range(float(pr.interval[0]), float(pr.interval[1]))
			var it := {
				"id": next_id, "x": 0.0, "y": 0.0, "w": float(pr.width), "h": float(pr.height),
				"vx": 0.0, "vy": 0.0, "dir": 1, "on_ground": false, "gone": false,
				"hopping": false,
			}
			_place_at_entry(it, _random_entry())
			poisons.append(it)
			next_id += 1
			events.append({"type": "poison_spawn"})
	var g := float(rules.gravity)
	for it in poisons:
		# Encostou numa praga à sua frente: volta para o outro lado.
		for p in pests:
			if not (p.state in ["walk", "flipped", "ball"]):
				continue
			if absf((it.y + it.h * 0.5) - (p.y + p.h * 0.5)) >= (it.h + p.h) * 0.4:
				continue
			var dx := wrap_dx(p.x + p.w * 0.5, it.x + it.w * 0.5)
			if absf(dx) < (it.w + p.w) * 0.5 and signf(dx) == it.dir:
				it.dir = -it.dir
				break
		# No pulo depois de uma batida por baixo, vai mais rápido para a frente.
		var hop: bool = it.get("hopping", false)
		it.vx = it.dir * float(pr.bump_hop_speed if hop else pr.speed)
		# Some ao passar por um ralo.
		if _over_drain(it):
			it.gone = true
			continue
		it.vy = minf(it.vy + g * DT, float(rules.max_fall_speed))
		_move_body(it, false)
		if hop and it.on_ground and it.vy >= 0.0:
			it.hopping = false
	if player.alive:
		var pcx: float = player.x + player.w * 0.5
		var pcy: float = player.y + player.h * 0.5
		for it in poisons:
			if it.gone:
				continue
			if absf(wrap_dx(it.x + it.w * 0.5, pcx)) < (it.w + player.w) * 0.5 \
					and absf(it.y + it.h * 0.5 - pcy) < (it.h + player.h) * 0.5:
				it.gone = true
				_collect_poison()
	poisons = poisons.filter(func(it): return not it.gone)


func _collect_poison() -> void:
	var pr: Dictionary = rules.poison
	poison_count += 1
	_add_fx("text", player.x + player.w * 0.5, player.y - 0.2, "%d/%d" % [poison_count, int(pr.collect)], 0.9)
	events.append({"type": "poison", "count": poison_count})
	if poison_count < int(pr.collect):
		return
	poison_count = 0
	if String(pr.reward) == "skip_horde" and horde > 0 and intermission <= 0.0:
		progress = goal
		events.append({"type": "poison_reward", "reward": "skip_horde"})
	else:
		lives = mini(lives + 1, int(rules.max_lives))
		_add_fx("text", player.x + player.w * 0.5, player.y - 0.6, "+1 vida!", 1.2)
		events.append({"type": "poison_reward", "reward": "life"})


# ---------------------------------------------------------------- continuar

## Pode assistir ao anúncio para ganhar uma vida (uma vez por partida).
func can_continue() -> bool:
	return game_over and not continued and bool(rules["continue"].enabled)


func continue_run() -> void:
	if not can_continue():
		return
	continued = true
	game_over = false
	lives = int(rules["continue"].lives)
	player.alive = false
	player.dying = false
	player.respawn = 0.3
	events.append({"type": "continue"})


## Número que aparece no aviso "Horda N!" entre hordas.
func upcoming_horde() -> int:
	return horde + 1 if intermission > 0.0 else horde
