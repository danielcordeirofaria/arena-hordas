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


func new_sim(seed_value := 1) -> GameSim:
	return GameSim.new(load_json("res://data/rules.json"), load_json("res://data/hordes.json"),
		load_json("res://data/arenas/cozinha.json"), seed_value)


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

	print("Praga de pé tira uma vida")
	sim = new_sim()
	sim.intermission = 999.0
	idle(sim, 10)
	place_pest(sim, "walker", 6.0, 11.0, 1)
	idle(sim, 60)
	check(sim.lives == 2, "perdeu uma vida (%d)" % sim.lives)
	idle(sim, 90)
	check(sim.player.alive and sim.player.invulnerable > 0.0, "reapareceu piscando")

	print("Praga que entra no bueiro volta por cima")
	sim = new_sim()
	sim.intermission = 999.0
	sim.player.x = 8.0
	idle(sim, 10)
	p = place_pest(sim, "walker", 0.3, 11.0, -1)
	idle(sim, 30)
	check(p.state == "pipe", "entrou no bueiro")
	idle(sim, 100)
	check(p.state == "walk" and p.y < 2.0 and p.dir == 1, "saiu no alto à esquerda (y=%.1f)" % p.y)

	print("Dificuldade sobe com a horda")
	sim = new_sim()
	var h1 := sim.horde_plan(1)
	var h8 := sim.horde_plan(8)
	var h30 := sim.horde_plan(30)
	check(h1.count < h8.count and h1.speed < h8.speed, "horda 8 mais difícil que a 1")
	check(h30.speed > 3.3 and h30.count == 12, "horda 30 no teto (%.1f, %d)" % [h30.speed, h30.count])

	print("Mesma seed e mesmos toques = mesma partida")
	var s1 := run_bot(42)
	var s2 := run_bot(42)
	check(s1 == s2, "partidas idênticas (%s)" % s1)

	print("Partida longa com jogador automático, sem erros")
	print("  ", run_bot(7, 60 * 60 * 6))

	print("")
	print("FALHAS: %d" % failures)
	quit(1 if failures > 0 else 0)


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
