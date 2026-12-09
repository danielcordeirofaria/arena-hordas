extends Node2D
## Cena principal: lê os dados, junta toque/teclado, avança a simulação
## em passo fixo, guarda o recorde e manda desenhar.

const ARENA_PATH := "res://data/arenas/cozinha.json"
const THEME_PATH := "res://data/themes/dedetizacao.json"
const RECORD_PATH := "user://recorde.json"
const ARENA_WIDTH_PX := 960.0

var rules: Dictionary
var hordes: Dictionary
var arena: Dictionary
var sim: GameSim
var renderer: ArenaRenderer
var record := {"horde": 0, "time": 0.0}
var new_record := false
var over_time := 0.0
var touches := {}
var prev_jump := false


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
	arena = load_json(ARENA_PATH)
	renderer = ArenaRenderer.new(load_json(THEME_PATH))
	_load_record()
	start_game()


func start_game() -> void:
	# Seed do dia: todo mundo enfrenta as mesmas hordas no mesmo dia.
	var d := Time.get_date_dict_from_system()
	var seed_value: int = d.year * 10000 + d.month * 100 + d.day
	sim = GameSim.new(rules, hordes, arena, seed_value)
	new_record = false
	over_time = 0.0
	touches.clear()
	prev_jump = false


func _physics_process(delta: float) -> void:
	if sim.game_over:
		over_time += delta
	else:
		var input := _read_input()
		sim.step(input)
		if sim.game_over:
			_on_game_over()
	queue_redraw()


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
	return {"left": left, "right": right, "jump": jump, "jump_pressed": pressed}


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
	return {
		"size": vp, "tile": tile, "origin": origin, "buttons": buttons,
		"record": record, "new_record": new_record, "can_restart": over_time > 1.0,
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
			if sim.game_over and over_time > 1.0:
				start_game()
				return
			touches[event.index] = _zone(event.position)
		else:
			touches.erase(event.index)
	elif event is InputEventScreenDrag:
		if touches.has(event.index):
			touches[event.index] = _zone(event.position)
	elif event is InputEventKey and event.pressed and not event.echo:
		if sim.game_over and over_time > 1.0:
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


func _draw() -> void:
	renderer.draw(self, sim, _view())
