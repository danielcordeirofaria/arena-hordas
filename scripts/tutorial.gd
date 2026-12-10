class_name Tutorial
extends RefCounted
## Tutorial da primeira vez que a pessoa joga. Mostra 4 dicas, cada uma no
## momento em que ela faz sentido, com o jogo parado até a pessoa tocar:
##   0. controles (logo no começo da partida)
##   1. bater por baixo (quando a primeira praga aparece andando)
##   2. chutar (quando a primeira praga vira)
##   3. cuidado e Bumbo (depois do primeiro chute)
## O passo fica guardado nos ajustes; quando chega ao fim, não aparece mais.
## Não muda nenhuma regra da simulação: só decide quando o jogo fica parado.

const DONE := 4
## Tempo mínimo com a dica na tela antes de aceitar o toque, para um dedo
## que já estava no botão não fechar a dica sem ler.
const MIN_SHOW := 0.6

const CARDS := [
	{
		"title": "Como jogar",
		"lines": ["Ande com os botões da esquerda.", "Pule com o botão da direita.",
			"Segure o pulo para ir mais alto."],
		"target": "buttons",
	},
	{
		"title": "Uma praga!",
		"lines": ["Pule embaixo do piso onde ela", "está e bata a cabeça nele.",
			"Assim ela vira de barriga para cima."],
		"target": "walker",
	},
	{
		"title": "Ela virou!",
		"lines": ["Encoste nela para chutar,", "antes que ela levante",
			"e volte mais nervosa."],
		"target": "flipped",
	},
	{
		"title": "Muito bem!",
		"lines": ["Encostar numa praga de pé tira vida.", "No aperto, bata embaixo da caixa",
			"de som: ela vira todas de uma vez."],
		"target": "bumbo",
	},
]

## Próximo passo a mostrar (DONE = tutorial já visto).
var step := DONE
## Dica na tela agora (-1 = nenhuma).
var showing := -1
var shown_time := 0.0
## Praga para onde a seta aponta.
var target_pest = null


func _init(saved_step := 0) -> void:
	step = clampi(saved_step, 0, DONE)


func active() -> bool:
	return showing >= 0


func finished() -> bool:
	return step >= DONE and showing < 0


## Começo da partida: a dica de controles só aparece se ainda não foi vista.
func start() -> void:
	showing = -1
	target_pest = null
	if step == 0:
		_show(0)


## Chamado a cada quadro, depois de avançar a simulação. Abre a dica que
## combina com o que aconteceu. Devolve true se uma dica abriu agora.
func update(sim: GameSim) -> bool:
	if showing >= 0 or step >= DONE or sim.game_over:
		return false
	# Durante a troca de arena e o aviso de horda o jogador não está em risco: espera.
	if sim.transition > 0.0:
		return false
	var kicked := false
	for e in sim.events:
		if String(e.type) == "kick":
			kicked = true
	if kicked and step <= 3:
		_show(3)
		return true
	if step <= 2:
		var p = _find_pest(sim, "flipped")
		if p != null:
			_show(2, p)
			return true
	if step == 1:
		var p = _find_pest(sim, "walk")
		if p != null:
			_show(1, p)
			return true
	return false


## Tempo passando com a dica na tela.
func tick(delta: float) -> void:
	if showing >= 0:
		shown_time += delta


func can_dismiss() -> bool:
	return showing >= 0 and shown_time >= MIN_SHOW


## Fecha a dica. Devolve true se fechou.
func dismiss() -> bool:
	if not can_dismiss():
		return false
	showing = -1
	target_pest = null
	return true


func _show(i: int, pest = null) -> void:
	showing = i
	shown_time = 0.0
	target_pest = pest
	# Passos pulados (ex.: virou uma praga antes da dica de bater) contam como vistos.
	step = maxi(step, i + 1)


## Praga apoiada no estado pedido, dentro da arena (não passando pela borda).
## Prefere a Barata, que é a mais simples de entender.
func _find_pest(sim: GameSim, state: String):
	var found = null
	for p in sim.pests:
		if String(p.state) == state and p.on_ground and p.x >= 0.0 and p.x + p.w <= sim.width:
			if String(p.kind) == "walker":
				return p
			if found == null:
				found = p
	return found


## Célula do Bumbo (a da esquerda), ou (-1, -1) se a arena não tem.
static func bumbo_cell(sim: GameSim) -> Vector2i:
	for r in range(sim.height):
		for c in range(sim.width):
			if sim.cell(c, r) == "B":
				return Vector2i(c, r)
	return Vector2i(-1, -1)
