# Arena Hordas (nome provisório: Dedetiza!)

Protótipo jogável de um jogo de plataforma em arena de tela única, para celular na horizontal.
O jogador vira as pragas batendo no piso embaixo delas e depois as chuta para fora.
As pragas chegam em hordas, e cada horda é um pouco mais difícil. O recorde é a horda mais alta,
com o menor tempo como desempate.

Feito em **Godot 4.5** (renderizador Compatibility), exportável para web, Android e iOS.

## Como jogar

| Ação | Toque | Teclado |
|---|---|---|
| Andar | botões ◀ ▶ à esquerda | ← → ou A D |
| Pular (segure para pular mais alto) | botão ▲ à direita | Espaço, ↑, W ou Z |

- Bata a cabeça embaixo de uma plataforma para virar a praga que está em cima.
- Encoste numa praga virada para chutá-la. Encostar numa praga de pé tira uma vida.
- O **Bumbo** (caixa de som azul) vira todas as pragas apoiadas. São 3 usos, recarregados a cada 5 hordas, junto com 1 vida extra.
- Pragas: **Barata** (anda reto), **Pulga** (pula em arcos curtos) e **Besouro** (o 1º golpe só o deixa bravo e mais rápido).
- A última praga da horda fica vermelha e acelera.

## Organização

Regras, arte e dados ficam separados para que um tema novo seja só troca de arte.

```
data/rules.json             física e regras (tiles e segundos), ajustáveis sem mexer no código
data/hordes.json            quantidade, velocidade e tipos de praga por faixa de horda
data/arenas/cozinha.json    layout da arena 16x12 ('#' plataforma, 'B' Bumbo)
data/themes/dedetizacao.json cores e nomes do tema; "sprites" aceita imagens por papel
scripts/sim/game_sim.gd     toda a regra do jogo, em passo fixo de 60 Hz e com seed (determinística)
scripts/view/renderer.gd    desenho provisório a partir do tema
scripts/game.gd             cena principal: toque/teclado, recorde, desenho
tests/sim_test.gd           testes da simulação sem gráficos
```

A simulação não depende de nós da cena nem de aleatoriedade fora da seed. Mesma seed e mesmos
toques geram a mesma partida, base para replay, antitrapaça e online no futuro. A seed é a do dia.

## Rodar

- **Editor:** abra a pasta no Godot 4.5 e aperte F5.
- **Testes:** `godot --headless --script res://tests/sim_test.gd`
- **Web:** `godot --headless --export-release "Web" build/web/index.html` e sirva `build/web` por HTTP.
  O workflow `.github/workflows/web.yml` faz isso e publica no GitHub Pages a cada push.

## Fora deste protótipo

Chefe (Rato-rei), Voador (Mosquito), Faísca, sons e música, troca de arena a cada 5 hordas,
moedas para skins, online, rankings e anúncios.
