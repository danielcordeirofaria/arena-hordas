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
	"bumbo": "bumbo", "horde_start": "horde", "game_over": "game_over", "continue": "continue",
}
const ARENA_WIDTH_PX := 960.0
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
var prev_jump := false
var input_tick := 0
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
	_apply_mute()


func _apply_mute() -> void:
	AudioServer.set_bus_mute(0, muted)


func _toggle_mute() -> void:
	muted = not muted
	_apply_mute()
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"muted": muted}))


func play_sound(key: String) -> void:
	if not sounds.has(key):
		return
	for pl in sfx_players:
		if not pl.playing:
			pl.stream = sounds[key]
			pl.play()
			return
	sfx_players[0].stream = sounds[key]
	sfx_players[0].play()


func _play_events() -> void:
	for e in sim.events:
		var key: String = EVENT_SOUNDS.get(e.type, "")
		if key != "":
			play_sound(key)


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
	else:
		var input := _read_input()
		sim.step(input)
		_play_events()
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
	if not sim.game_over:
		return "play"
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

func _view() -> Dictionary:
	var vp := get_viewport_rect().size
	var tile := minf(vp.y / 12.0, ARENA_WIDTH_PX / 16.0)
	var origin := Vector2((vp.x - tile * 16.0) * 0.5, (vp.y - tile * 12.0) * 0.5)
	var active := touches.values()
	var buttons := [
		{"id": "left", "pos": Vector2(95, vp.y - 105), "radius": 78.0, "pressed": active.has("left")},
		{"id": "right", "pos": Vector2(265, vp.y - 105), "radius": 78.0, "pressed": active.has("right")},
		{"id": "jump", "pos": Vector2(vp.x - 150, vp.y - 120), "radius": 96.0, "pressed": active.has("jump")},
	]
	var mid := vp * 0.5
	return {
		"size": vp, "tile": tile, "origin": origin, "buttons": buttons,
		"record": record, "new_record": new_record, "can_restart": over_time > 1.0,
		"phase": _phase(), "ad_left": ad_left,
		"mute_rect": Rect2(10, 10, 52, 52), "muted": muted,
		"watch_rect": Rect2(mid + Vector2(-270, 50), Vector2(300, 80)),
		"skip_rect": Rect2(mid + Vector2(50, 50), Vector2(220, 80)),
	}


func _zone(pos: Vector2) -> String:
	var vp := get_viewport_rect().size
	if pos.x > vp.x - 360.0:
		return "jump"
	if pos.x < 180.0:
		return "left"
	if pos.x < 360.0:
		return "right"
	return ""


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			if Rect2(0, 0, 80, 80).has_point(event.position):
				_toggle_mute()
				return
			if offer:
				var v := _view()
				if v.watch_rect.grow(10).has_point(event.position):
					_watch_ad()
				elif v.skip_rect.grow(10).has_point(event.position):
					_finish()
				return
			if final_over and over_time > 1.0:
				start_game()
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
		elif offer:
			if event.physical_keycode == KEY_ENTER:
				_watch_ad()
			elif event.physical_keycode == KEY_ESCAPE:
				_finish()
		elif final_over and over_time > 1.0:
			start_game()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		touches.clear()


# ---------------------------------------------------------------- recorde

func _load_record() -> void:
	if FileAccess.file_exists(RECORD_PATH):
		var data = JSON.parse_string(FileAccess.get_file_as_string(RECORD_PATH))
		if typeof(data) == TYPE_DICTIONARY and data.has("horde"):
			record = {"horde": int(data.horde), "time": float(data.time)}


## Recorde: horda mais alta; no empate, o menor tempo.
func _on_game_over() -> void:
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
	var px := Vector2(get_window().size)
	var vp := get_viewport_rect().size
	var cells := ArenaRenderer.bumped_cells(sim).keys()
	var key := "%d|%d|%s|%s|%s" % [sim.arena_index, sim.bumbo_uses, cells, px, vp]
	if key == static_key:
		return
	static_key = key
	var s := px.y / vp.y
	static_vp.size = Vector2i(ceili(vp.x * s), ceili(px.y))
	static_node.scale = Vector2(s, s)
	static_node.queue_redraw()
	static_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _draw() -> void:
	renderer.draw(self, sim, _view(), static_vp.get_texture())
