extends Node2D
## Cena principal: lê os dados, junta toque/teclado, avança a simulação
## em passo fixo, guarda o recorde e manda desenhar.

const ARENA_DIR := "res://data/arenas/"
const THEME_PATH := "res://data/themes/dedetizacao.json"
const RECORD_PATH := "user://recorde.json"
const SETTINGS_PATH := "user://ajustes.json"
## Evento da simulação -> som do tema.
const EVENT_SOUNDS := {
	"jump": "jump", "bump": "bump", "flip": "flip", "angry": "angry", "kick": "kick",
	"hurt": "hurt", "poison": "poison", "poison_reward": "life", "bonus": "life",
	"bumbo": "bumbo", "bumbo_ready": "life", "horde_start": "horde", "game_over": "game_over", "continue": "continue",
}
## Vibração do celular ao acertar uma praga (milissegundos): curta ao virar, mais forte ao chutar.
const HIT_VIBRATE := {"flip": 25, "kick": 55}
## No combo, cada praga a mais deixa o som do chute este tanto mais agudo (até COMBO_PITCH_MAX).
const COMBO_PITCH_STEP := 0.12
const COMBO_PITCH_MAX := 1.8
## Tempo máximo entre soltar e tocar de novo a mesma seta para correr (quadros).
const DOUBLE_TAP_TICKS := 18

var rules: Dictionary
var hordes: Dictionary
var arenas: Array = []
var sim: GameSim
var renderer: ArenaRenderer
var record := {"horde": 0, "time": 0.0}
var new_record := false
var over_time := 0.0
## Fim de vidas: oferta de anúncio, anúncio passando, ou fim de jogo de verdade.
var offer := false
var ad_left := 0.0
var final_over := false
var touches := {}
## Cenário fixo desenhado numa textura só quando muda (arena, Bumbo, tela).
var static_vp: SubViewport
var static_node: Node2D
var static_key := ""
var sounds := {}
var sfx_players: Array = []
var music_player: AudioStreamPlayer
var muted := false
## Tela de escolher personagem (no começo e depois do fim de jogo).
var choosing := true
var hero_index := 0
var prev_jump := false
## Dicas da primeira vez que a pessoa joga (passo guardado nos ajustes).
var tutorial := Tutorial.new(0)
var input_tick := 0
## Ranking online (só na versão web): a tela e o login ficam em web/ranking.js.
var web_ranking := OS.has_feature("web")
var rank_status := ""
var rank_poll := 0
## Por direção: se está segurada, quando foi solta pela última vez e se está correndo.
var dirs := {
	"left": {"held": false, "released": -1000, "run": false},
	"right": {"held": false, "released": -1000, "run": false},
}


static func load_json(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	var data = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		push_error("Falha ao ler %s" % path)
		return {}
	return data


func _ready() -> void:
	rules = load_json("res://data/rules.json")
	hordes = load_json("res://data/hordes.json")
	for arena_name in rules.arenas:
		arenas.append(load_json(ARENA_DIR + String(arena_name) + ".json"))
	renderer = ArenaRenderer.new(load_json(THEME_PATH))
	static_vp = SubViewport.new()
	static_vp.disable_3d = true
	static_vp.transparent_bg = false
	static_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(static_vp)
	static_node = Node2D.new()
	static_vp.add_child(static_node)
	static_node.draw.connect(func(): renderer.draw_static(static_node, sim, _view()))
	_load_record()
	_setup_audio(load_json(THEME_PATH))
	start_game()
	choosing = true


# ---------------------------------------------------------------- som

func _setup_audio(theme: Dictionary) -> void:
	var map: Dictionary = theme.get("sounds", {})
	for key in map:
		var stream = load(String(map[key]))
		if stream is AudioStream:
			sounds[key] = stream
	for i in range(8):
		var pl := AudioStreamPlayer.new()
		add_child(pl)
		sfx_players.append(pl)
	music_player = AudioStreamPlayer.new()
	music_player.volume_db = -8.0
	add_child(music_player)
	if sounds.has("music"):
		music_player.stream = sounds["music"]
		music_player.finished.connect(music_player.play)
	if FileAccess.file_exists(SETTINGS_PATH):
		var data = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
		if typeof(data) == TYPE_DICTIONARY:
			muted = bool(data.get("muted", false))
			hero_index = clampi(int(data.get("hero", 0)), 0, renderer.theme.heroes.size() - 1)
			tutorial = Tutorial.new(int(data.get("tutorial", 0)))
	renderer.hero = String(renderer.theme.heroes[hero_index].id)
	_apply_mute()


func _apply_mute() -> void:
	AudioServer.set_bus_mute(0, muted)


func _toggle_mute() -> void:
	muted = not muted
	_apply_mute()
	_save_settings()


func _save_settings() -> void:
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"muted": muted, "hero": hero_index, "tutorial": tutorial.step}))


## Escolheu o personagem: guarda a escolha e começa a partida.
func _choose_hero(i: int) -> void:
	hero_index = i
	renderer.hero = String(renderer.theme.heroes[i].id)
	_save_settings()
	choosing = false
	start_game()
	tutorial.start()
	if tutorial.active():
		_save_settings()
	# Não pula sozinho se a tecla de pulo ainda estiver apertada.
	prev_jump = true


func play_sound(key: String, pitch := 1.0) -> void:
	if not sounds.has(key):
		return
	var player: AudioStreamPlayer = sfx_players[0]
	for pl in sfx_players:
		if not pl.playing:
			player = pl
			break
	player.stream = sounds[key]
	player.pitch_scale = pitch
	player.play()


## Tom do chute: sobe a cada praga seguida do combo.
static func combo_pitch(combo: int) -> float:
	return minf(COMBO_PITCH_MAX, 1.0 + COMBO_PITCH_STEP * maxi(0, combo - 1))


func _play_events() -> void:
	for e in sim.events:
		var key: String = EVENT_SOUNDS.get(e.type, "")
		if key != "":
			var pitch := combo_pitch(int(e.get("combo", 1))) if e.type == "kick" else 1.0
			play_sound(key, pitch)
		if HIT_VIBRATE.has(e.type):
			# Android e navegador do Android; o iPhone não deixa a página vibrar.
			Input.vibrate_handheld(int(HIT_VIBRATE[e.type]), 1.0 if e.type == "kick" else 0.5)


func start_game() -> void:
	# Seed do dia: todo mundo enfrenta as mesmas hordas no mesmo dia.
	var d := Time.get_date_dict_from_system()
	var seed_value: int = d.year * 10000 + d.month * 100 + d.day
	sim = GameSim.new(rules, hordes, arenas, seed_value)
	new_record = false
	over_time = 0.0
	offer = false
	ad_left = 0.0
	final_over = false
	touches.clear()
	prev_jump = false


func _physics_process(delta: float) -> void:
	if choosing:
		_refresh_static()
		queue_redraw()
		return
	if sim.game_over:
		if not offer and ad_left <= 0.0 and not final_over:
			if sim.can_continue():
				offer = true
			else:
				_finish()
		if ad_left > 0.0:
			ad_left -= delta
			if ad_left <= 0.0:
				# Anúncio simulado terminou: volta com 1 vida.
				sim.continue_run()
				_play_events()
				touches.clear()
		if final_over:
			over_time += delta
			_poll_rank_status()
	elif tutorial.active():
		# Dica do tutorial na tela: o jogo fica parado até a pessoa tocar.
		tutorial.tick(delta)
	else:
		var input := _read_input()
		sim.step(input)
		_play_events()
		if tutorial.update(sim):
			touches.clear()
			_save_settings()
	if not music_player.playing and music_player.stream and not sim.game_over:
		music_player.play()
	_refresh_static()
	queue_redraw()


func _finish() -> void:
	offer = false
	final_over = true
	over_time = 0.0
	_on_game_over()


func _watch_ad() -> void:
	offer = false
	ad_left = float(rules["continue"].ad_seconds)


func _phase() -> String:
	if choosing:
		return "select"
	if not sim.game_over:
		return "tutorial" if tutorial.active() else "play"
	if offer:
		return "offer"
	if ad_left > 0.0:
		return "ad"
	return "over" if final_over else "play"


func _read_input() -> Dictionary:
	var left := Input.is_physical_key_pressed(KEY_LEFT) or Input.is_physical_key_pressed(KEY_A)
	var right := Input.is_physical_key_pressed(KEY_RIGHT) or Input.is_physical_key_pressed(KEY_D)
	var jump := Input.is_physical_key_pressed(KEY_SPACE) or Input.is_physical_key_pressed(KEY_UP) \
		or Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_Z)
	for zone in touches.values():
		match zone:
			"left": left = true
			"right": right = true
			"jump": jump = true
	var pressed := jump and not prev_jump
	prev_jump = jump
	# Tocar duas vezes e segurar a seta faz correr.
	input_tick += 1
	var held := {"left": left, "right": right}
	for d in dirs:
		var st: Dictionary = dirs[d]
		if held[d] and not st.held:
			st.run = input_tick - int(st.released) <= DOUBLE_TAP_TICKS
		elif not held[d] and st.held:
			st.released = input_tick
			st.run = false
		st.held = held[d]
	var run: bool = (left and dirs.left.run) or (right and dirs.right.run)
	return {"left": left, "right": right, "jump": jump, "jump_pressed": pressed, "run": run}


# ---------------------------------------------------------------- toque

## Tudo em pixels de jogo: a tela tem 192 de altura e a arena 256x192.
func _view() -> Dictionary:
	var vp := get_viewport_rect().size
	var tile := float(ArenaRenderer.T)
	var origin := Vector2(floorf((vp.x - tile * 16.0) * 0.5), floorf((vp.y - tile * 12.0) * 0.5))
	var active := touches.values()
	var buttons := [] if choosing else [
		{"id": "left", "pos": Vector2(22, vp.y - 26), "radius": 19.0, "pressed": active.has("left")},
		{"id": "right", "pos": Vector2(66, vp.y - 26), "radius": 19.0, "pressed": active.has("right")},
		{"id": "jump", "pos": Vector2(vp.x - 36, vp.y - 30), "radius": 24.0, "pressed": active.has("jump")},
	]
	var mid := (vp * 0.5).round()
	return {
		"size": vp, "tile": tile, "origin": origin, "buttons": buttons,
		"record": record, "new_record": new_record, "can_restart": over_time > 1.0,
		"phase": _phase(), "ad_left": ad_left,
		"mute_rect": Rect2(3, 3, 16, 14), "muted": muted,
		"watch_rect": Rect2(mid + Vector2(-96, 22), Vector2(100, 16)),
		"skip_rect": Rect2(mid + Vector2(14, 22), Vector2(82, 16)),
		"hero_rects": _hero_rects(), "hero_index": hero_index,
		"rank_rect": _rank_rect(), "rank_status": rank_status,
		"tutorial": tutorial,
	}


## Botão do ranking, no canto de cima à direita, na escolha de personagem e no fim de jogo.
func _rank_rect() -> Rect2:
	if not web_ranking or not (choosing or final_over):
		return Rect2()
	return Rect2(get_viewport_rect().size.x - 19, 3, 16, 14)


## Cartões da tela de escolha, lado a lado no meio da tela.
func _hero_rects() -> Array:
	var vp := get_viewport_rect().size
	var n: int = renderer.theme.heroes.size()
	var cw := 52.0
	var gap := 8.0
	var x0 := floorf((vp.x - (cw * n + gap * (n - 1))) * 0.5)
	var y0 := floorf(vp.y * 0.5 - 31.0)
	var out := []
	for i in range(n):
		out.append(Rect2(x0 + i * (cw + gap), y0, cw, 62))
	return out


func _zone(pos: Vector2) -> String:
	var vp := get_viewport_rect().size
	if pos.x > vp.x - 96.0:
		return "jump"
	if pos.x < 44.0:
		return "left"
	if pos.x < 96.0:
		return "right"
	return ""


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			if Rect2(0, 0, 24, 22).has_point(event.position):
				_toggle_mute()
				return
			var rr := _rank_rect()
			if rr.has_area() and rr.grow(5).has_point(event.position):
				_open_ranking()
				return
			if choosing:
				var rects := _hero_rects()
				for i in range(rects.size()):
					if rects[i].grow(3).has_point(event.position):
						_choose_hero(i)
				return
			if tutorial.active():
				_dismiss_tip()
				return
			if offer:
				var v := _view()
				if v.watch_rect.grow(4).has_point(event.position):
					_watch_ad()
				elif v.skip_rect.grow(4).has_point(event.position):
					_finish()
				return
			if final_over and over_time > 1.0:
				choosing = true
				return
			touches[event.index] = _zone(event.position)
		else:
			touches.erase(event.index)
	elif event is InputEventScreenDrag:
		if touches.has(event.index):
			touches[event.index] = _zone(event.position)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_M:
			_toggle_mute()
		elif event.physical_keycode == KEY_R and _rank_rect().has_area():
			_open_ranking()
		elif choosing:
			var n: int = renderer.theme.heroes.size()
			match event.physical_keycode:
				KEY_LEFT, KEY_A:
					hero_index = (hero_index + n - 1) % n
				KEY_RIGHT, KEY_D:
					hero_index = (hero_index + 1) % n
				KEY_ENTER, KEY_SPACE, KEY_Z, KEY_UP, KEY_W:
					_choose_hero(hero_index)
		elif tutorial.active():
			_dismiss_tip()
		elif offer:
			if event.physical_keycode == KEY_ENTER:
				_watch_ad()
			elif event.physical_keycode == KEY_ESCAPE:
				_finish()
		elif final_over and over_time > 1.0:
			choosing = true


## Fecha a dica do tutorial e volta a jogar sem herdar botões apertados.
func _dismiss_tip() -> void:
	if tutorial.dismiss():
		touches.clear()
		# Não pula sozinho se a tecla ou o dedo do pulo ainda estiver apertado.
		prev_jump = true


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		touches.clear()


# ---------------------------------------------------------------- ranking online

func _open_ranking() -> void:
	touches.clear()
	JavaScriptBridge.eval("window.arenaRanking && window.arenaRanking.open()", true)


## Manda toda partida terminada: o ranking guarda a melhor de cada dia, semana, mês e ano.
func _submit_ranking() -> void:
	if not web_ranking or sim.horde < 1:
		return
	rank_status = ""
	JavaScriptBridge.eval("window.arenaRanking && window.arenaRanking.submit(%d, %.2f, %s)" % [
		sim.horde, sim.elapsed_seconds(), JSON.stringify(renderer.hero)], true)
	_poll_rank_status()


## Frase do ranking para o fim de jogo ("Ranking atualizado!", "Entre no ranking...").
func _poll_rank_status() -> void:
	if not web_ranking:
		return
	rank_poll -= 1
	if rank_poll > 0:
		return
	rank_poll = 20
	var s = JavaScriptBridge.eval("window.arenaRanking ? window.arenaRanking.statusText : ''", true)
	rank_status = String(s) if s != null else ""


# ---------------------------------------------------------------- recorde

func _load_record() -> void:
	if FileAccess.file_exists(RECORD_PATH):
		var data = JSON.parse_string(FileAccess.get_file_as_string(RECORD_PATH))
		if typeof(data) == TYPE_DICTIONARY and data.has("horde"):
			record = {"horde": int(data.horde), "time": float(data.time)}


## Recorde: horda mais alta; no empate, o menor tempo.
func _on_game_over() -> void:
	_submit_ranking()
	var t := sim.elapsed_seconds()
	var better: bool = sim.horde > int(record.horde) \
		or (sim.horde == int(record.horde) and t < float(record.time))
	if better and sim.horde > 0:
		record = {"horde": sim.horde, "time": t}
		new_record = true
		var f := FileAccess.open(RECORD_PATH, FileAccess.WRITE)
		if f:
			f.store_string(JSON.stringify(record))


func _refresh_static() -> void:
	var vp := get_viewport_rect().size
	var cells := ArenaRenderer.bumped_cells(sim).keys()
	var key := "%d|%d|%s|%s" % [sim.arena_index, sim.bumbo_uses, cells, vp]
	if key == static_key:
		return
	static_key = key
	static_vp.size = Vector2i(vp)
	static_node.queue_redraw()
	static_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _draw() -> void:
	renderer.draw(self, sim, _view(), static_vp.get_texture())
