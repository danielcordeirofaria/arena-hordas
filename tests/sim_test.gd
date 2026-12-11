extends SceneTree
## Testes da simulação sem gráficos:
##   godot --headless --script res://tests/sim_test.gd

var failures := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok  ", msg)
	else:
		failures += 1
		print("  FALHOU  ", msg)


func load_json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func load_arenas() -> Array:
	var rules := load_json("res://data/rules.json")
	var list := []
	for n in rules.arenas:
		list.append(load_json("res://data/arenas/%s.json" % n))
	return list


## Arena fixa só para os testes de mecânica, para não depender dos layouts do jogo.
func test_arena() -> Dictionary:
	return {
		"name": "Teste", "backdrop": "kitchen",
		"tiles": [
			"................",
			"................",
			"######....######",
			"................",
			"................",
			"....########....",
			"................",
			"................",
			"####...BB...####",
			"................",
			"................",
			"################",
		],
		"player_start": [7.6, 10.05], "respawn": [7.6, -1.0],
		"entries": [{"kind": "wall", "side": "left", "floor_y": 2.0}, {"kind": "ceiling", "x": 13.0, "dir": -1}],
		"drains": [[2, 11]],
	}


func new_sim(seed_value := 1) -> GameSim:
	return GameSim.new(load_json("res://data/rules.json"), load_json("res://data/hordes.json"),
		[test_arena(), test_arena(), test_arena()], seed_value)


func real_sim(seed_value := 1) -> GameSim:
	return GameSim.new(load_json("res://data/rules.json"), load_json("res://data/hordes.json"),
		load_arenas(), seed_value)


func idle(sim: GameSim, ticks: int, input := {}) -> void:
	for i in range(ticks):
		sim.step(input)


func place_pest(sim: GameSim, kind: String, x: float, floor_y: float, dir := 1) -> Dictionary:
	sim.horde_speed = 1.0
	sim._spawn_pest(kind)
	var p: Dictionary = sim.pests.back()
	p.x = x
	p.y = floor_y - p.h
	p.dir = dir
	p.on_ground = true
	return p


func jump(sim: GameSim, hold: int) -> void:
	sim.step({"jump": true, "jump_pressed": true})
	idle(sim, hold, {"jump": true})


func _init() -> void:
	print("Primeira horda começa e solta pragas")
	var sim := new_sim()
	idle(sim, 60 * 3)
	check(sim.horde == 1, "horda 1 começou (horda=%d)" % sim.horde)
	check(sim.pests.size() >= 1, "pragas na arena (%d)" % sim.pests.size())
	check(sim.player.on_ground, "jogador no chão")

	print("Bater no piso embaixo vira a praga e encostar chuta")
	sim = new_sim()
	sim.intermission = 999.0
	idle(sim, 10)
	sim.player.x = 4.2
	var p := place_pest(sim, "walker", 4.4, 5.0, 1)
	p.speed = 0.0
	jump(sim, 30)
	check(p.state == "flipped", "praga virada (estado=%s)" % p.state)
	idle(sim, 40)
	sim.player.x = p.x
	sim.player.y = p.y
	idle(sim, 1)
	check(p.state == "kicked", "praga chutada (estado=%s)" % p.state)
	check(sim.coins == 1, "ganhou moeda (%d)" % sim.coins)

	print("Blindado precisa de dois golpes")
	sim = new_sim()
	sim.intermission = 999.0
	idle(sim, 10)
	sim.player.x = 4.2
	p = place_pest(sim, "armored", 4.4, 5.0, 1)
	p.speed = 0.0
	jump(sim, 30)
	check(p.state == "walk" and p.angry, "primeiro golpe só deixa bravo")
	idle(sim, 60)
	p.x = 4.4
	jump(sim, 30)
	check(p.state == "flipped", "segundo golpe vira (estado=%s)" % p.state)

	print("Blindado pula para trás na 1a batida e já segue em frente")
	sim = new_sim()
	sim.intermission = 999.0
	idle(sim, 10)
	sim.player.x = 4.2
	p = place_pest(sim, "armored", 4.4, 5.0, 1)
	p.speed = 0.0
	sim.step({"jump": true, "jump_pressed": true})
	for i in range(30):
		if p.angry:
			break
		sim.step({"jump": true})
	var sx0: float = p.x
	check(p.state == "walk" and p.stagger > 0.0, "levou a 1a batida e ficou atordoado")
	p.speed = 2.0
	var sx1: float = p.x
	for i in range(20):
		sim.step({})
		sx1 = minf(sx1, p.x)
	check(sx1 < sx0 - 0.3 and p.dir == 1, "pulou para trás sem virar (%.2f -> %.2f)" % [sx0, sx1])
	idle(sim, 10)
	check(p.stagger <= 0.0 and p.x > sx1 + 0.1 and p.dir == 1, "ao pousar já anda para a frente, sem ficar parado (%.2f)" % p.x)
	idle(sim, 30)
	check(p.x > sx1 + 0.5 and p.dir == 1, "volta a andar para a frente (%.2f)" % p.x)

	print("Bumbo vira todas as pragas apoiadas")
	sim = new_sim()
	sim.intermission = 999.0
	idle(sim, 10)
	var a := place_pest(sim, "walker", 1.0, 11.0, 1)
	var b := place_pest(sim, "walker", 13.0, 11.0, -1)
	var c := place_pest(sim, "walker", 4.4, 5.0, 1)
	jump(sim, 4)
	check(sim.bumbo_uses == 2, "Bumbo gastou um uso (%d)" % sim.bumbo_uses)
	check(a.state == "flipped" and b.state == "flipped", "pragas do chão viraram")
	check(c.state == "flipped", "praga apoiada numa plataforma também vira")

	print("Bumbo desvira quem estava virado")
	sim = new_sim()
	sim.intermission = 999.0
	idle(sim, 10)
	a = place_pest(sim, "walker", 1.0, 11.0, 1)
	b = place_pest(sim, "roller", 13.0, 11.0, -1)
	idle(sim, 2)
	a.state = "flipped"
	a.timer = 99.0
	b.state = "ball"
	b.timer = 99.0
	jump(sim, 4)
	check(a.state == "walk" and a.level == 1, "praga virada levantou, mais nervosa (%s)" % a.state)
	check(b.state == "walk", "tatuzinho bola desenrolou (%s)" % b.state)

	print("Praga de pé tira uma vida")
	sim = new_sim()
	sim.intermission = 999.0
	idle(sim, 10)
	place_pest(sim, "walker", 6.0, 11.0, 1)
	idle(sim, 60)
	check(sim.lives == 2, "perdeu uma vida (%d)" % sim.lives)
	check(not sim.player.alive and sim.player.dying, "animação de morte em andamento")
	idle(sim, 120)
	check(sim.player.alive and sim.player.invulnerable > 0.0, "reapareceu piscando")

	print("Pragas não se atravessam: ao se encontrar, viram")
	sim = new_sim()
	sim.intermission = 999.0
	sim.player.x = 1.0
	sim.player.y = 0.0
	idle(sim, 5)
	sim.player.alive = false
	sim.player.respawn = 999.0
	var pl := place_pest(sim, "walker", 6.0, 11.0, 1)
	var pr := place_pest(sim, "walker", 9.0, 11.0, -1)
	var min_gap := 99.0
	for i in range(120):
		sim.step({})
		min_gap = minf(min_gap, pr.x - (pl.x + pl.w))
	check(pl.dir == -1 and pr.dir == 1, "as duas viraram")
	check(min_gap > -0.2, "não passaram uma pela outra (folga mínima %.2f)" % min_gap)
	sim = new_sim()
	sim.intermission = 999.0
	idle(sim, 5)
	sim.player.alive = false
	sim.player.respawn = 999.0
	var fp := place_pest(sim, "walker", 5.0, 11.0, 1)
	fp.state = "flipped"
	fp.timer = 99.0
	var w := place_pest(sim, "walker", 2.5, 11.0, 1)
	idle(sim, 150)
	check(w.dir == -1 and w.x + w.w < fp.x + 0.3, "praga virada também é obstáculo")

	print("Praga que passa pelo ralo some e volta por uma entrada")
	sim = new_sim()
	sim.intermission = 999.0
	sim.player.x = 12.0
	idle(sim, 10)
	p = place_pest(sim, "walker", 0.6, 11.0, 1)
	idle(sim, 120)
	check(p.state == "pipe", "entrou no ralo (estado=%s)" % p.state)
	idle(sim, 100)
	check(p.state == "walk" and p.y < 7.5, "voltou por uma entrada (y=%.1f)" % p.y)

	print("Pragas nascem nas entradas da arena")
	sim = new_sim()
	sim.intermission = 999.0
	idle(sim, 5)
	for i in range(20):
		sim._spawn_pest("walker")
	var ok := true
	for q in sim.pests:
		var at_wall: bool = q.x == 0.0 or is_equal_approx(q.x + q.w, 16.0)
		if not (q.y < 0.0 or at_wall):
			ok = false
	check(ok, "todas no teto ou na parede")

	print("Correr: segurar com corrida anda mais rápido")
	sim = new_sim()
	sim.intermission = 999.0
	idle(sim, 30)
	var x0: float = sim.player.x
	idle(sim, 30, {"right": true})
	var walk := fposmod(sim.player.x - x0, 16.0)
	x0 = sim.player.x
	idle(sim, 30, {"right": true, "run": true})
	var run := fposmod(sim.player.x - x0, 16.0)
	check(run > walk * 1.25, "correndo %.2f > andando %.2f tiles em 0,5 s" % [run, walk])

	print("Bumbo recarrega por tempo, não por horda")
	sim = new_sim()
	idle(sim, 130)
	sim.bumbo_uses = 0
	sim.bumbo_timer = 0.0
	sim.progress = sim.goal
	sim.pests.clear()
	idle(sim, 1)
	check(sim.intermission > 0.0, "horda terminou")
	idle(sim, 60 * 4)
	check(sim.horde == 2 and sim.bumbo_uses == 0, "horda nova não enche o Bumbo (%d)" % sim.bumbo_uses)
	sim.intermission = 999.0
	# Sem jogador na arena: as pragas não acabam a partida enquanto o Bumbo recarrega.
	sim.player.alive = false
	sim.player.respawn = 1e9
	idle(sim, int(60 * float(sim.rules.bumbo_recharge_time)) - 60 * 4 - 10)
	check(sim.bumbo_uses == 0 and sim.bumbo_charge() > 0.9, "quase carregado (%.2f)" % sim.bumbo_charge())
	idle(sim, 20)
	check(sim.bumbo_uses == 1, "ganhou um uso depois de %d s" % int(sim.rules.bumbo_recharge_time))
	idle(sim, int(60 * float(sim.rules.bumbo_recharge_time)) * 5)
	check(sim.bumbo_uses == int(sim.rules.bumbo_uses), "para no máximo (%d)" % sim.bumbo_uses)

	print("Arena muda a cada horda, com cortina")
	sim = real_sim()
	var n_ar := sim.arenas.size()
	check(n_ar >= 4, "%d arenas no jogo" % n_ar)
	check(sim.arena_for_horde(1) == 0 and sim.arena_for_horde(2) == 1 and sim.arena_for_horde(n_ar + 1) == 0, "uma arena por horda, em ciclo")
	sim.horde = 1
	sim.intermission = 0.0
	sim.progress = sim.goal
	sim.pests.clear()
	idle(sim, 1)
	check(sim.transition > 0.0 and sim.arena_index == 0, "cortina começou a fechar na arena antiga")
	var switched_at := -1
	for t in range(120):
		sim.step({})
		if sim.arena_index == 1 and switched_at < 0:
			switched_at = t
			check(sim.curtain_amount() > 0.95, "trocou com a cortina fechada (%.2f)" % sim.curtain_amount())
	check(sim.arena.name == "Despensa" and sim.transition == 0.0, "abriu na %s" % sim.arena.name)
	idle(sim, 60 * 3)
	check(sim.horde == 2, "horda 2 começou depois da cortina")

	print("Atravessar a borda deixa poeira nas duas tocas")
	sim = new_sim()
	sim.intermission = 999.0
	sim.player.x = 15.4
	sim.fx.clear()
	idle(sim, 30, {"right": true})
	var warps := sim.fx.filter(func(f): return f.kind == "warp")
	check(sim.player.x < 2.0 and warps.size() == 2, "passou para a esquerda (x=%.2f, %d efeitos)" % [sim.player.x, warps.size()])

	print("Praga nervosa continua nervosa depois do ralo e da borda")
	sim = new_sim()
	sim.intermission = 999.0
	sim.player.alive = false
	sim.player.respawn = 1e9
	var nerv := place_pest(sim, "walker", 14.5, 11.0, 1)
	nerv.angry = true
	nerv.speed *= 1.4
	var nspeed: float = nerv.speed
	var went_pipe := false
	var crossed := false
	var last_x: float = nerv.x
	for t in range(60 * 12):
		sim.step({})
		if nerv.state == "pipe":
			went_pipe = true
		if nerv.state == "walk" and last_x > 14.0 and nerv.x < 2.0 and not went_pipe:
			crossed = nerv.angry
		last_x = nerv.x
	check(went_pipe and crossed, "passou por ralo e por borda (ralo=%s borda=%s)" % [went_pipe, crossed])
	check(nerv.angry and is_equal_approx(nerv.speed, nspeed), "voltou nervosa e rápida")

	print("Bater embaixo de uma praga virada faz ela levantar mais nervosa")
	sim = new_sim()
	sim.intermission = 999.0
	var fl := place_pest(sim, "walker", 5.5, 5.0, 1)
	sim._bump(6, 5)
	idle(sim, 40)
	check(fl.state == "flipped", "virou com a primeira batida")
	var sp0: float = fl.speed
	sim._bump(6, 5)
	check(fl.state == "walk" and fl.angry and fl.speed > sp0, "desvirou nervosa (%.2f -> %.2f)" % [sp0, fl.speed])

	print("Praga que cai da plataforma segue na mesma direção")
	sim = new_sim()
	sim.intermission = 999.0
	sim.player.alive = false
	sim.player.respawn = 1e9
	var faller := place_pest(sim, "walker", 10.5, 5.0, 1)
	var fell := false
	var same_dir := true
	for t in range(240):
		sim.step({})
		if not faller.on_ground and faller.y > 5.0:
			fell = true
		if fell and faller.dir != 1:
			same_dir = false
		if fell and faller.on_ground:
			break
	check(fell and same_dir and faller.y > 7.0, "caiu andando para a direita sem virar (y=%.1f)" % faller.y)

	print("Pulga não anda: fica parada e avança só pulando")
	sim = new_sim()
	sim.intermission = 999.0
	sim.player.alive = false
	sim.player.respawn = 1e9
	var flea := place_pest(sim, "hopper", 5.0, 11.0, 1)
	flea.hop_timer = 0.5
	var still_ticks := 0
	var x_start: float = flea.x
	var hops := 0
	var was_ground := true
	for t in range(150):
		var before: float = flea.x
		sim.step({})
		if flea.on_ground and absf(flea.x - before) < 0.0001:
			still_ticks += 1
		if was_ground and not flea.on_ground:
			hops += 1
		was_ground = flea.on_ground
	var moved := fposmod(flea.x - x_start, 16.0)
	check(still_ticks > 40 and hops >= 2, "parada %d quadros entre %d pulos" % [still_ticks, hops])
	for lvl in range(4):
		sim = new_sim()
		sim.intermission = 999.0
		sim.player.alive = false
		sim.player.respawn = 1e9
		var fz := place_pest(sim, "hopper", 4.0, 11.0, 1)
		for n in range(lvl):
			sim._recover(fz)
		fz.state = "walk"
		fz.vy = 0.0
		fz.on_ground = true
		fz.y = 11.0 - fz.h
		fz.hop_timer = 0.01
		var x0f: float = fz.x
		var left_ground := false
		for t2 in range(90):
			sim.step({})
			if not fz.on_ground:
				left_ground = true
			if left_ground and fz.on_ground:
				break
		var expect: float = [2.0, 3.0, 4.0, 2.0][lvl]
		var got := fposmod(fz.x - x0f, 16.0)
		check(absf(got - expect) < 0.25, "nível %d: pulo de %.2f casas (esperado %d)" % [lvl, got, int(expect)])
	check(not sim.pests.back().angry, "depois do nível mais nervoso volta ao normal")

	print("Pulga que pula por cima do ralo entra nele e volta nervosa")
	for lvl in range(3):
		sim = new_sim()
		sim.intermission = 999.0
		sim.player.alive = false
		sim.player.respawn = 1e9
		# Ralo do teste na coluna 2 do chão; a pulga vem da direita pulando para a esquerda.
		var fd := place_pest(sim, "hopper", 4.6, 11.0, -1)
		for n in range(lvl):
			sim._recover(fd)
		fd.state = "walk"
		fd.vy = 0.0
		fd.on_ground = true
		fd.y = 11.0 - fd.h
		fd.hop_timer = 0.01
		var was_angry: bool = fd.angry
		var went := false
		for t3 in range(60 * 3):
			sim.step({})
			if fd.state == "pipe":
				went = true
				break
		check(went, "nível %d: pulo de %d casas passando pelo ralo entra nele" % [lvl, lvl + 2])
		for t3 in range(60 * 3):
			sim.step({})
			if fd.state == "walk":
				break
		check(fd.state == "walk" and fd.angry == was_angry, "nível %d: voltou com o mesmo nervoso" % lvl)

	print("Tatuzinho-bola")
	sim = new_sim()
	sim.intermission = 999.0
	var tatu := place_pest(sim, "roller", 6.0, 5.0, 1)
	sim._bump(6, 5)
	check(tatu.state == "ball", "batida embaixo vira bola")
	idle(sim, 30)
	# Zeca encosta pela esquerda: a bola rola para a direita.
	sim.player.x = tatu.x - 0.3
	sim.player.y = tatu.y + tatu.h - sim.player.h
	sim.player.vy = 0.0
	sim.player.invulnerable = 0.0
	sim._check_contacts()
	check(tatu.state == "rolling" and tatu.dir == 1 and sim.player.alive, "encostar faz rolar para a frente")
	sim._check_contacts()
	check(sim.player.alive, "não se machuca logo depois de chutar a bola")
	tatu.cooldown = 0.0
	sim.player.x = tatu.x
	sim.player.y = tatu.y + tatu.h - sim.player.h
	sim._check_contacts()
	check(not sim.player.alive, "bola rolando que bate no personagem tira uma vida")
	sim = new_sim()
	sim.intermission = 999.0
	tatu = place_pest(sim, "roller", 6.0, 11.0, 1)
	sim._curl(tatu)
	sim._roll(tatu, 1)
	tatu.cooldown = 0.0
	sim.player.invulnerable = 0.0
	sim.player.x = tatu.x
	sim.player.y = tatu.y - sim.player.h + 0.2
	sim.player.vy = 4.0
	sim._check_contacts()
	check(sim.player.alive and tatu.state == "ball" and sim.player.vy < 0.0, "pular em cima da bola rolando para a bola sem se ferir (%s)" % tatu.state)
	var bx0: float = tatu.x
	sim.player.x = 1.0
	idle(sim, 20)
	check(absf(tatu.x - bx0) < 0.05, "a bola parou de rolar")
	idle(sim, int(60 * float(sim.rules.pests.roller.ball_time)))
	check(tatu.state == "walk", "depois de um tempo o tatu volta a andar (%s)" % tatu.state)
	sim = new_sim()
	sim.intermission = 999.0
	tatu = place_pest(sim, "roller", 6.0, 11.0, 1)
	sim.player.x = tatu.x
	sim.player.y = tatu.y - sim.player.h + 0.2
	sim.player.vy = 4.0
	sim.player.facing = -1
	sim._check_contacts()
	check(tatu.state == "ball" and sim.player.vy < 0.0, "pisar vira bola e o Zeca quica")
	tatu.cooldown = 0.0
	sim.player.y = tatu.y - sim.player.h + 0.2
	sim.player.vy = 4.0
	sim._check_contacts()
	check(tatu.state == "rolling" and tatu.dir == -1, "pisar de novo rola para o lado em que o Zeca vai")
	sim = new_sim()
	sim.intermission = 999.0
	sim.player.alive = false
	sim.player.respawn = 1e9
	tatu = place_pest(sim, "roller", 6.0, 11.0, 1)
	var standing := place_pest(sim, "armored", 9.0, 11.0, -1)
	var flipped_one := place_pest(sim, "walker", 12.0, 11.0, -1)
	flipped_one.state = "flipped"
	flipped_one.timer = 99.0
	sim._roll(tatu, 1)
	var flipped_seen := false
	for t in range(40):
		sim.step({})
		if standing.state == "flipped":
			flipped_seen = true
	check(flipped_seen, "rolando vira o besouro de uma vez")
	check(flipped_one.state == "walk" and flipped_one.angry, "rolando desvira a barata que estava virada")
	sim = new_sim()
	sim.intermission = 999.0
	sim.player.alive = false
	sim.player.respawn = 1e9
	tatu = place_pest(sim, "roller", 4.0, 11.0, -1)
	var coins0 := sim.coins
	sim._roll(tatu, -1)
	idle(sim, 60)
	check(not sim.pests.has(tatu) and sim.coins > coins0, "bola que cai no ralo sai do jogo e dá moeda")
	sim = new_sim()
	sim.intermission = 999.0
	tatu = place_pest(sim, "roller", 6.0, 11.0, 1)
	sim.player.x = tatu.x + 0.5
	sim.player.y = tatu.y + tatu.h - sim.player.h
	sim.player.vy = 0.0
	sim.player.invulnerable = 0.0
	sim._check_contacts()
	check(not sim.player.alive, "tatuzinho andando machuca de lado")
	sim = new_sim()
	sim.intermission = 999.0
	sim.player.alive = false
	sim.player.respawn = 1e9
	tatu = place_pest(sim, "roller", 6.0, 11.0, 1)
	sim._curl(tatu)
	var sp_t: float = tatu.speed
	idle(sim, 60 * 6)
	check(tatu.state == "walk" and tatu.angry and tatu.speed > sp_t, "bola desenrola sozinha, mais nervosa")

	print("Toda plataforma das arenas pode ser golpeada por baixo")
	for ar in load_arenas():
		var tiles: Array = ar.tiles
		var bad := []
		for r in range(tiles.size() - 1):
			for col in range(16):
				if String(tiles[r])[col] == ".":
					continue
				var below := -1
				for rr in range(r + 1, tiles.size()):
					if String(tiles[rr])[col] != ".":
						below = rr
						break
				if below - r < 2 or below - r > 6:
					bad.append(Vector2i(col, r))
		check(bad.is_empty(), "%s %s" % [ar.name, bad])

	print("Toda plataforma das arenas dá para alcançar subindo pelos dois lados")
	for ar in load_arenas():
		var missing := reach_problems(ar.tiles, float(load_json("res://data/rules.json").player.jump_height))
		check(missing.is_empty(), "%s %s" % [ar.name, missing])
	var old_kitchen := ["................", "................", "................", "..#####.........",
		"..........####..", "................", "................", "#####....#####..",
		"................", ".....BB.........", "................", "################"]
	check(not reach_problems(old_kitchen, 4.4).is_empty(), "o teste acusa a cozinha antiga, que só subia por um lado")

	print("Veneno: anda até o bueiro e some; 5 dão uma vida")
	sim = new_sim()
	idle(sim, 60 * 3)
	sim.poison_timer = 0.0
	sim.player.x = 8.0
	idle(sim, 1)
	check(sim.poisons.size() == 1, "veneno apareceu")
	var seen := false
	for i in range(60 * 25):
		sim.step({})
		if sim.poisons.is_empty():
			seen = true
			break
		sim.poison_timer = 99.0
	check(seen, "veneno sumiu sozinho no bueiro")
	sim = new_sim()
	sim.intermission = 999.0
	idle(sim, 10)
	sim.poison_count = 4
	var lives_before := sim.lives
	sim.poisons.append({"id": 99, "x": sim.player.x, "y": sim.player.y, "w": 0.6, "h": 0.8, "vx": 0.0, "vy": 0.0, "dir": 1, "on_ground": true, "gone": false})
	sim.horde = 1
	sim.intermission = 0.0
	sim.spawn_timer = 99.0
	idle(sim, 1)
	check(sim.lives == lives_before + 1 and sim.poison_count == 0, "5º veneno deu vida (%d -> %d)" % [lives_before, sim.lives])

	print("Garrafa que encontra uma praga volta para o outro lado")
	sim = new_sim()
	sim.intermission = 999.0
	sim.player.alive = false
	sim.player.respawn = 1e9
	var bug := place_pest(sim, "walker", 9.0, 11.0, -1)
	bug.state = "flipped"
	bug.timer = 99.0
	var bottle := {"id": 98, "x": 7.0, "y": 11.0 - 0.8, "w": 0.6, "h": 0.8, "vx": 0.0, "vy": 0.0, "dir": 1, "on_ground": true, "gone": false}
	sim.poisons.append(bottle)
	sim.poison_timer = 999.0
	idle(sim, 60)
	check(bottle.dir == -1 and bottle.x < 8.5, "garrafa bateu na barata e virou (x=%.1f)" % bottle.x)

	print("Bater embaixo da garrafa faz ela pular para a frente")
	sim = new_sim()
	sim.intermission = 999.0
	sim.poison_timer = 999.0
	idle(sim, 10)
	sim.player.x = 4.2
	var hop_bottle := {"id": 97, "x": 4.3, "y": 5.0 - 0.8, "w": 0.6, "h": 0.8, "vx": 0.0, "vy": 0.0, "dir": 1, "on_ground": true, "gone": false, "hopping": false}
	sim.poisons.append(hop_bottle)
	var hb0: float = hop_bottle.x
	var highest: float = hop_bottle.y
	sim.step({"jump": true, "jump_pressed": true})
	var was_up := false
	var hb1 := hb0
	for t in range(90):
		sim.step({"jump": true})
		highest = minf(highest, hop_bottle.y)
		if not hop_bottle.on_ground:
			was_up = true
		elif was_up:
			hb1 = hop_bottle.x
			break
	check(highest < 5.0 - 0.8 - 0.5, "garrafa subiu (%.2f casas)" % (5.0 - 0.8 - highest))
	check(hb1 - hb0 > 1.2 and hop_bottle.dir == 1, "pulou para a frente, no sentido em que andava (%.2f casas)" % (hb1 - hb0))
	check(hop_bottle.on_ground and not hop_bottle.hopping, "pousou e voltou a andar normal")

	print("Cada arena tem dois ralos, um em cada canto do chão")
	for ar in load_arenas():
		var dr: Array = ar.drains
		var cols := dr.map(func(d): return int(d[0]))
		check(dr.size() == 2 and cols.has(0) and cols.has(15) and dr.all(func(d): return int(d[1]) == 11), "%s %s" % [ar.name, dr])

	print("Pragas que entram pelos buracos pousam numa plataforma, não caem direto no chão")
	for i in range(load_arenas().size()):
		var ar: Dictionary = load_arenas()[i]
		var bad := []
		for e in ar.entries:
			for kind in ["walker", "hopper", "armored", "roller"]:
				sim = real_sim(3)
				sim._set_arena(i)
				sim.intermission = 999.0
				sim.player.alive = false
				sim.player.respawn = 1e9
				sim.horde_speed = 1.0
				sim._spawn_pest(kind)
				var ep: Dictionary = sim.pests.back()
				sim._place_at_entry(ep, e)
				var landed := -1.0
				for t in range(120):
					sim.step({})
					if ep.on_ground:
						landed = ep.y + ep.h
						break
				if landed < 0.0 or landed > float(sim.height - 1) - 0.5:
					bad.append("%s %s (pés em %.1f)" % [e.kind, kind, landed])
		check(bad.is_empty(), "%s %s" % [ar.name, bad])

	print("Lavanderia: chão ensaboado, só o personagem escorrega")
	var lav := -1
	var plain := -1
	for i in range(load_arenas().size()):
		if bool(load_arenas()[i].get("slippery", false)):
			lav = i
		elif plain < 0:
			plain = i
	check(lav >= 0, "tem uma arena escorregadia (%s)" % (load_arenas()[lav].name if lav >= 0 else "nenhuma"))
	var slide := {}
	var turn := {}
	for i in [plain, lav]:
		sim = real_sim()
		sim._set_arena(i)
		sim.intermission = 999.0
		sim.poison_timer = 999.0
		idle(sim, 30)
		sim.player.x = 1.0
		idle(sim, 60, {"right": true})
		var slide_x0: float = sim.player.x
		var full: float = sim.player.vx
		var slid_ok := false
		for t in range(120):
			sim.step({})
			if sim.player.get("sliding", false):
				slid_ok = true
		slide[i] = wrap_dist(slide_x0, sim.player.x, sim.width)
		check(is_equal_approx(full, 4.0), "%s: chega na velocidade normal (%.1f)" % [sim.arena.name, full])
		check(slid_ok == (i == lav), "%s: %s" % [sim.arena.name, "escorrega ao soltar" if i == lav else "não escorrega"])
		# Virar: correndo para a direita, aperta para a esquerda e conta os passos até ir para a esquerda.
		sim.player.x = 1.0
		idle(sim, 60, {"right": true})
		var n := 0
		while sim.player.vx >= 0.0 and n < 300:
			sim.step({"left": true})
			n += 1
		turn[i] = n
	check(slide[plain] < 0.3 and slide[lav] > 1.5, "solta o botão: para logo na %s (%.2f) e desliza na Lavanderia (%.2f casas)" % [load_arenas()[plain].name, slide[plain], slide[lav]])
	check(turn[lav] > turn[plain] * 3, "demora mais para virar na Lavanderia (%d x %d passos)" % [turn[lav], turn[plain]])
	sim = real_sim()
	sim._set_arena(lav)
	sim.intermission = 999.0
	sim.player.alive = false
	sim.player.respawn = 1e9
	var lb := place_pest(sim, "walker", 6.0, 11.0, 1)
	idle(sim, 2)
	check(is_equal_approx(lb.vx, lb.speed), "a barata anda normal no chão ensaboado")

	print("Anúncio dá uma vida, uma vez por partida")
	sim = new_sim()
	sim.intermission = 999.0
	sim.lives = 1
	idle(sim, 10)
	sim._kill_player()
	check(not sim.game_over, "espera a animação de morte antes de acabar")
	idle(sim, 120)
	check(sim.game_over and sim.can_continue(), "oferece o anúncio")
	sim.continue_run()
	check(not sim.game_over and sim.lives == 1, "voltou com 1 vida")
	idle(sim, 30)
	check(sim.player.alive, "reapareceu")
	sim.player.invulnerable = 0.0
	sim._kill_player()
	idle(sim, 120)
	check(sim.game_over and not sim.can_continue(), "segunda morte encerra a partida")

	print("Dificuldade sobe com a horda")
	sim = new_sim()
	var hp1 := sim.horde_plan(1)
	var all_kinds := true
	for kk in ["walker", "hopper", "armored", "roller"]:
		if int(hp1.kinds.get(kk, 0)) < 1:
			all_kinds = false
	check(all_kinds, "horda 1 já sorteia barata, pulga, besouro e tatuzinho")
	check(int(hp1.goal) == 5 and int(hp1.on_screen) == 4, "horda 1: barra de 5 pontos e 4 pragas na arena")
	var growing := true
	var never_less := true
	for hn in range(1, 60):
		if sim.horde_plan(hn + 1).goal <= sim.horde_plan(hn).goal:
			growing = false
		if sim.horde_plan(hn + 1).on_screen < sim.horde_plan(hn).on_screen:
			never_less = false
	check(growing, "a barra pede mais pontos a cada horda, sem parar")
	check(never_less and sim.horde_plan(6).on_screen == 5, "pragas na arena nunca diminuem e sobem a cada 5 hordas")
	check(sim.horde_plan(80).on_screen == 7, "no máximo 7 pragas na arena ao mesmo tempo")
	var same_block := true
	for hn in range(1, 10):
		if sim.horde_plan(hn).speed != sim.horde_plan(1).speed or sim.horde_plan(hn).interval != sim.horde_plan(1).interval:
			same_block = false
	for hn in range(10, 20):
		if sim.horde_plan(hn).speed != sim.horde_plan(10).speed:
			same_block = false
	check(same_block, "velocidade e intervalo iguais da horda 1 à 9 e da 10 à 19")
	check(sim.horde_plan(10).speed > sim.horde_plan(9).speed and sim.horde_plan(20).speed > sim.horde_plan(19).speed
		and sim.horde_plan(30).speed > sim.horde_plan(29).speed, "velocidade sobe nas hordas 10, 20 e 30")
	check(sim.horde_plan(10).interval < sim.horde_plan(9).interval, "entradas mais seguidas a partir da horda 10")
	check(is_equal_approx(sim.horde_plan(80).speed, 2.5) and is_equal_approx(sim.horde_plan(80).interval, 1.8), "teto de velocidade e intervalo")

	print("Barra da horda: pragas sempre na arena e horda acaba quando a barra enche")
	sim = new_sim()
	sim.player.alive = false
	sim.player.respawn = 1e9
	var most := 0
	for t in range(60 * 30):
		sim.step({})
		most = maxi(most, sim.pests_in_play())
	check(sim.horde == 1 and sim.pests_in_play() == 4 and most == 4, "horda 1 mantém 4 pragas na arena (máx. %d)" % most)
	var kick_me: Dictionary = sim.pests[0]
	kick_me.state = "flipped"
	kick_me.timer = 99.0
	sim._kick(kick_me, 1.0)
	check(sim.progress == int(sim.rules.pests[kick_me.kind].points), "praga chutada enche a barra (%d/%d)" % [sim.progress, sim.goal])
	check(sim.pests_in_play() == 3, "a chutada sai da conta")
	idle(sim, int(60 * sim.spawn_interval) + 10)
	check(sim.pests_in_play() == 4, "outra praga entra no lugar")
	sim = new_sim()
	sim.intermission = 999.0
	var beetle := place_pest(sim, "armored", 4.0, 11.0, 1)
	sim._reward(beetle)
	check(sim.progress == 2, "besouro vale 2 pontos")
	sim = new_sim()
	idle(sim, 60 * 8)
	sim.player.alive = false
	sim.player.respawn = 1e9
	check(sim.pests_in_play() > 0, "pragas na arena antes de encher")
	sim.progress = sim.goal - 1
	var last_one: Dictionary = sim.pests[0]
	last_one.state = "flipped"
	last_one.timer = 99.0
	sim._kick(last_one, 1.0)
	idle(sim, 1)
	check(sim.cleared and sim.pests.all(func(q): return q.state == "kicked"), "barra cheia: as pragas que sobraram fogem")
	idle(sim, 60 * 2)
	check(sim.intermission > 0.0 or sim.horde == 2, "horda acaba quando o chute sai da tela")
	idle(sim, 60 * 5)
	check(sim.horde == 2 and sim.progress == 0 and sim.goal == 6, "horda 2 começa com a barra vazia e pede 6 pontos")

	print("Mesma seed e mesmos toques = mesma partida")
	var s1 := run_bot(42)
	var s2 := run_bot(42)
	check(s1 == s2, "partidas idênticas (%s)" % s1)

	print("Cada arena do jogo roda com pragas entrando e saindo")
	for i in range(load_arenas().size()):
		sim = real_sim(5 + i)
		sim._set_arena(i)
		sim.intermission = 0.0
		sim.horde = 6
		sim.horde_speed = 1.8
		sim.mix = {"walker": 1, "hopper": 1, "armored": 1, "roller": 1}
		sim.on_screen = 6
		sim.goal = 9999
		sim.spawn_interval = 1.0
		sim.player.alive = false
		sim.player.respawn = 1e9
		var drained := 0
		for t in range(60 * 60):
			sim.step({})
			for e in sim.events:
				pass
			for q in sim.pests:
				if q.state == "pipe" and q.timer > float(sim.rules.pipe_time) - 0.02:
					drained += 1
		check(sim.pests.size() == 6 and drained > 0, "%s: 6 pragas na arena, %d passagens por ralos em 1 min" % [sim.arena.name, drained])

	print("Tutorial: dicas na ordem, só na primeira vez")
	var tut := Tutorial.new(0)
	tut.start()
	check(tut.active() and tut.showing == 0, "primeira partida abre a dica de controles")
	check(not tut.dismiss(), "a dica não fecha antes de dar tempo de ler")
	tut.tick(1.0)
	check(tut.dismiss() and not tut.active(), "a dica fecha com um toque")
	sim = new_sim()
	sim.intermission = 999.0
	idle(sim, 10)
	check(not tut.update(sim), "sem praga na arena, nenhuma dica nova")
	var tp := place_pest(sim, "walker", 6.0, 5.0, 1)
	check(tut.update(sim) and tut.showing == 1 and tut.target_pest == tp, "praga andando abre a dica de bater por baixo")
	tut.tick(1.0)
	tut.dismiss()
	tp.state = "flipped"
	check(tut.update(sim) and tut.showing == 2, "praga virada abre a dica de chutar")
	tut.tick(1.0)
	tut.dismiss()
	sim.events.append({"type": "kick", "combo": 1})
	check(tut.update(sim) and tut.showing == 3, "primeiro chute abre a dica de cuidado e Bumbo")
	tut.tick(1.0)
	tut.dismiss()
	check(tut.finished() and tut.step == Tutorial.DONE, "tutorial terminado")
	var again := Tutorial.new(tut.step)
	again.start()
	check(not again.active() and not again.update(sim), "na partida seguinte não aparece mais")
	var skip := Tutorial.new(1)
	sim.events.append({"type": "kick", "combo": 1})
	check(skip.update(sim) and skip.showing == 3 and skip.step == Tutorial.DONE,
		"quem chuta antes de ver as dicas pula direto para a última")
	var tb := Tutorial.bumbo_cell(sim)
	check(sim.cell(tb.x, tb.y) == "B", "a seta acha o Bumbo da arena")

	print("Som do chute sobe de tom no combo")
	var game_script := load("res://scripts/game.gd")
	check(is_equal_approx(game_script.combo_pitch(1), 1.0), "1ª praga com o tom normal")
	check(game_script.combo_pitch(3) > game_script.combo_pitch(2), "cada praga do combo mais aguda")
	check(game_script.combo_pitch(50) <= 1.8, "o tom tem limite")

	print("Partida longa com jogador automático, sem erros")
	print("  ", run_bot(7, 60 * 60 * 6))

	print("")
	print("FALHAS: %d" % failures)
	quit(1 if failures > 0 else 0)


## Distância andada para a direita de a até b, contando a volta pela borda.
func wrap_dist(a: float, b: float, w: int) -> float:
	return fposmod(b - a, w)


## Jogador automático bobo: anda para a praga mais próxima e pula muito.
func run_bot(seed_value: int, ticks := 60 * 60 * 2) -> String:
	var sim := new_sim(seed_value)
	var bot := RandomNumberGenerator.new()
	bot.seed = seed_value
	var dir := 1
	var held := 0
	for i in range(ticks):
		if sim.game_over:
			break
		if i % 45 == 0:
			dir = [-1, 0, 1][bot.randi_range(0, 2)]
		var press := bot.randf() < 0.04
		if press:
			held = bot.randi_range(2, 25)
		held -= 1
		sim.step({"left": dir < 0, "right": dir > 0, "jump": held > 0, "jump_pressed": press})
	return "horda=%d tempo=%s moedas=%d vidas=%d fim=%s" % [sim.horde, sim.time_text(), sim.coins, sim.lives, sim.game_over]


## Trechos de plataforma ('#') por linha, como listas de colunas; quem encosta na
## borda continua do outro lado (a arena dá a volta). O chão é a última linha inteira.
func platform_segments(tiles: Array) -> Array:
	var out := []
	var w := String(tiles[0]).length()
	for r in range(tiles.size() - 1):
		var row := String(tiles[r])
		var start := -1
		for c in range(w):
			if row[c] != "#":
				start = c
				break
		if start < 0:
			continue
		var cur := []
		for k in range(1, w + 1):
			var c := (start + k) % w
			if row[c] == "#":
				cur.append(c)
			elif not cur.is_empty():
				out.append({"r": r, "cols": cur})
				cur = []
		if not cur.is_empty():
			out.append({"r": r, "cols": cur})
	return out


## Para cada plataforma, procura uma subida pela esquerda e outra pela direita a partir
## do chão: de um piso alcançável até 4 linhas abaixo (o pulo sobe jump_height), o Zeca
## pula numa coluna livre ao lado da ponta (ou até 2 colunas mais longe, com o caminho
## livre) e entra por cima. O Bumbo não serve de apoio (some quando acaba) mas bloqueia.
## Devolve as pontas sem subida.
func reach_problems(tiles: Array, jump_height: float) -> Array:
	var w := String(tiles[0]).length()
	var h := tiles.size()
	var all := [{"r": h - 1, "cols": range(w)}] + platform_segments(tiles)
	var max_dy := int(floor(jump_height - 0.4))
	var reached := {0: true}
	var approach := {}
	var changed := true
	while changed:
		changed = false
		for i in range(all.size()):
			if not reached.has(i):
				continue
			var low: Dictionary = all[i]
			for j in range(1, all.size()):
				var high: Dictionary = all[j]
				var dy: int = int(low.r) - int(high.r)
				if dy < 1 or dy > max_dy:
					continue
				for side in [-1, 1]:
					var end: int = high.cols[0] if side < 0 else high.cols[high.cols.size() - 1]
					var path := []
					for k in range(1, 4):
						var c := posmod(end + side * k, w)
						path.append(c)
						if not low.cols.has(c):
							continue
						var clear := true
						for pc in path:
							for rr in range(int(high.r) - 1, int(low.r)):
								if rr >= 0 and String(tiles[rr])[pc] != ".":
									clear = false
						if clear:
							approach["%d|%d" % [j, side]] = true
							if not reached.has(j):
								reached[j] = true
								changed = true
							break
	var missing := []
	for j in range(1, all.size()):
		for side in [-1, 1]:
			if not approach.has("%d|%d" % [j, side]):
				missing.append("linha %d col %d %s" % [all[j].r, all[j].cols[0], "esq" if side < 0 else "dir"])
	return missing
