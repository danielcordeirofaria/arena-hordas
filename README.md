# Arena Hordas (nome provisório: Dedetiza!)

Protótipo jogável de um jogo de plataforma em arena de tela única, para celular na horizontal.
O jogador vira as pragas batendo no piso embaixo delas e depois as chuta para fora.
As pragas chegam em hordas, e cada horda é um pouco mais difícil. O recorde é a horda mais alta,
com o menor tempo como desempate.

Feito em **Godot 4.5** (renderizador Compatibility), exportável para web, Android e iOS.

## Como jogar

Antes de cada partida você escolhe o personagem: **Zeca** (boné azul), **Theo** (boné vermelho), **Luna** (boné roxo) ou **Nina** (boné amarelo). A escolha fica guardada. Os nomes funcionam em português e em inglês.

| Ação | Toque | Teclado |
|---|---|---|
| Andar | botões ◀ ▶ à esquerda | ← → ou A D |
| Correr | tocar duas vezes e segurar ◀ ou ▶ | apertar duas vezes e segurar ← ou → |
| Pular (segure para pular mais alto) | botão ▲ à direita | Espaço, ↑, W ou Z |

- **Tutorial:** na primeira vez que a pessoa joga, 4 dicas aparecem no momento certo, com o jogo parado até tocar na tela: controles (no começo), bater por baixo (quando surge a primeira praga), chutar (quando a primeira vira) e cuidado/Bumbo (depois do primeiro chute). Quem já fez a ação antes da dica pula a dica. O passo fica salvo em `user://ajustes.json` e, terminado, não aparece mais (`scripts/tutorial.gd`).
- **Impacto:** virar ou chutar uma praga faz o celular vibrar (curto ao virar, mais forte ao chutar; no iPhone pelo navegador não vibra, porque o Safari não deixa). O som do chute fica mais agudo a cada praga seguida do combo.
- Bata a cabeça embaixo de uma plataforma para virar a praga que está em cima.
- Encoste numa praga virada para chutá-la. Encostar numa praga de pé tira uma vida.
- O **Bumbo** (caixa de som azul) vira todas as pragas apoiadas. Tem até 3 usos e recarrega por tempo: ganha 1 uso a cada 20 segundos (`bumbo_recharge_time` em `rules.json`). Uma barrinha em cima dele mostra quanto falta, e sem usos ele fica transparente.
- A cada 5 hordas o jogador ganha 1 vida (até 5).
- Pragas: **Barata** (comprida, antenas longas; anda reto: vem em várias cores e estampas), **Pulga** (pequena, roxa, com pernão de mola; não anda, só pula: cada pulo avança 2 casas, 3 quando nervosa e 4 quando muito nervosa; depois disso volta ao normal) e **Besouro** (casco verde brilhante com chifre; o 1º golpe só o deixa bravo).
- **Hordas e barra:** cada horda tem uma barra, à esquerda da arena. Cada praga eliminada enche a barra (1 ponto; o Besouro vale 2) e, quando ela enche, as pragas que sobraram fogem e a horda acaba. A horda 1 pede 5 pontos e cada horda pede 1 a mais, sem limite. A arena fica sempre com o mesmo número de pragas: quando uma sai, outra entra. São 4 na horda 1, uma a mais a cada 5 hordas, até 7. Todos os tipos podem aparecer desde a horda 1, sorteados com a seed. A velocidade das pragas e o intervalo entre entradas só mudam em degraus, nas hordas 10, 20, 30... Tudo em `data/hordes.json` e os pontos em `data/rules.json`.
- **Tatuzinho-bola** (cinza, de gomos): bater por baixo ou pular em cima faz ele virar bola por alguns segundos. Encostar na bola faz ela rolar para a frente; pular nela de novo faz rolar para o lado em que o personagem está indo. Rolando, ela vira toda praga de pé que encontra e desvira as que já estavam viradas. Se cair no ralo, sai do jogo e enche a barra. De lado, andando, ele machuca, e a bola rolando também tira uma vida se bater no personagem. Pular bem em cima da bola rolando não machuca: ela para de rolar e fica bola de novo, pronta para ser rolada outra vez, ou o tatu volta a andar depois de alguns segundos.
- Bater por baixo de uma praga virada faz ela levantar, um nível mais nervosa. Praga que cai de uma plataforma segue na mesma direção; só vira se encostar em algo.
- **Praga nervosa:** quando levanta depois de virada (e o Besouro após o 1º golpe) ela anda mais rápido, fica avermelhada, treme e solta fumacinha.
- **Ralos:** cada arena tem dois, um em cada canto do chão. As pragas entram neles e voltam por uma entrada do alto.
- **Veneno:** de tempos em tempos um frasco sai por um ralo do alto, anda pela arena (se encontra uma praga, volta para o outro lado) e, se você bater por baixo do piso onde ela está, ela dá um pulo para a frente, no sentido em que andava e some no ralo. Juntar 5 dá 1 vida.
- **Arenas:** Cozinha, Despensa, Porão, Banheiro e Lavanderia, uma por horda, em ciclo. Entre uma e outra uma cortina fecha, mostra o nome da próxima e abre. Cada uma tem layout próprio, assimétrico, e toda plataforma dá para alcançar subindo pela esquerda e pela direita (um teste confere isso).
- **Lavanderia (chão ensaboado):** o personagem escorrega no chão e nas prateleiras: demora a ganhar velocidade, desliza umas 2 casas ao soltar o botão e demora para virar. No ar o controle é o normal e as pragas andam normal. A cortina avisa "Chão ensaboado: escorrega!". Valores em `slippery` no `rules.json`; a arena liga com `"slippery": true`.
- **Entradas:** toda fresta do teto e todo buraco na parede ficam em cima de uma plataforma, então a praga que entra pousa nela e não cai direto no chão (um teste confere isso em todas as arenas).
- **Bordas:** quem sai por um lado entra pelo outro. As bordas têm batente escuro e tocas em cada piso; quem passa escurece ao entrar na toca e solta poeira dos dois lados. Uma praga nervosa continua nervosa depois de passar pela borda ou pelo ralo.
- As pragas entram por **frestas no teto** e **buracos na parede** e saem por um **ralo no piso**; depois de um tempo voltam por uma das entradas. A tela dá a volta nas laterais.
- Pragas não se atravessam: ao encostar em outra (de pé ou virada), viram para o outro lado.
- O botão de alto-falante no canto de cima (ou a tecla M) liga e desliga o som.
- Ao perder a última vida, dá para assistir a um anúncio (simulado no protótipo) e voltar com 1 vida, uma vez por partida.
- **Ranking online** (versão web): a taça no canto de cima à direita, na escolha de personagem e no fim de jogo (ou a tecla R), abre o ranking de Hoje, Semana, Mês e Ano, com o nome de quem jogou. Para aparecer, a pessoa entra com e-mail e senha, Google ou Facebook. Toda partida terminada é enviada, e fica a melhor de cada período. Fica no Firebase; para ligar, siga [`firebase/COMO-CONFIGURAR.md`](firebase/COMO-CONFIGURAR.md).

## Visual

Pixel art original no estilo dos jogos de 16 bits. O jogo desenha numa tela pequena (a arena tem
256x192 pixels, 16 px por tile) e o Godot amplia para a tela do aparelho sem suavizar. A versão
anterior, com desenhos vetoriais, está no branch `arte-vetorial`.

## Organização

Regras, arte e dados ficam separados para que um tema novo seja só troca de arte.

```
data/rules.json             física e regras (tiles e segundos), ajustáveis sem mexer no código
data/hordes.json            quantidade, velocidade e tipos de praga por faixa de horda
data/arenas/*.json          layouts 16x12 ('#' plataforma, 'B' Bumbo), entradas e ralos; a ordem fica em rules.json
data/themes/dedetizacao.json cores do cenário e da interface, por arena
scripts/sim/game_sim.gd     toda a regra do jogo, em passo fixo de 60 Hz e com seed (determinística)
scripts/view/renderer.gd    desenho em pixel art numa tela de 192 px de altura, ampliada sem suavizar
scripts/game.gd             cena principal: toque/teclado, recorde, desenho
scripts/tutorial.gd         dicas da primeira partida (quando aparecem e o passo salvo)
tests/sim_test.gd           testes da simulação sem gráficos
web/                        ranking online e login (HTML por cima do jogo), copiado para o site no deploy
firebase/                   regras e índices do Firestore, testes das regras e guia de configuração
art/                        pixel art 16 bits (gerada por tools/gen_pixel_art.py, CC0)
audio/                      efeitos e música (gerados por tools/gen_audio.py, CC0; ver CREDITOS.md)
```

A simulação não depende de nós da cena nem de aleatoriedade fora da seed. Mesma seed e mesmos
toques geram a mesma partida, base para replay, antitrapaça e online no futuro. A seed é a do dia.

## Rodar

- **Editor:** abra a pasta no Godot 4.5 e aperte F5.
- **Testes:** `godot --headless --script res://tests/sim_test.gd`
- **Web:** `godot --headless --export-release "Web" build/web/index.html` e sirva `build/web` por HTTP.
  O workflow `.github/workflows/web.yml` faz isso e publica no GitHub Pages a cada push.

## Fora deste protótipo

Chefe (Rato-rei), Voador (Mosquito), Faísca, moedas para skins, multijogador
e anúncios de verdade.
