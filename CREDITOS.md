# Créditos e licenças

## Sons e música

Todos os efeitos sonoros e a música de fundo (`audio/*.wav`) foram criados por síntese
pelo script [`tools/gen_audio.py`](tools/gen_audio.py), no estilo dos geradores sfxr.
Não vêm de nenhum pacote nem de jogos existentes.

- Licença: **CC0 1.0 (domínio público)**. Podem ser usados, alterados e vendidos sem crédito.
- Para refazer ou ajustar: `python3 tools/gen_audio.py` (precisa de Python 3 e NumPy).

Quais arquivos cada tema usa está em `data/themes/<tema>.json`, na chave `"sounds"`.
Um tema novo pode trocar os sons sem mexer no código.

## Arte

Pixel art original no estilo 16 bits. Personagens, pragas, itens e a fonte (`art/*.png`)
são gerados pelo script [`tools/gen_pixel_art.py`](tools/gen_pixel_art.py), a partir de grades
de letras com paleta própria. Cenário, efeitos e interface são desenhados no código
(`scripts/view/renderer.gd`) na mesma grade de pixels. Nada imita sprites de outros jogos e
não há imagens de terceiros no projeto.

- Licença: **CC0 1.0 (domínio público)**.
- Para refazer ou ajustar: `python3 tools/gen_pixel_art.py` (precisa de Python 3 e Pillow).
- A versão anterior, com desenhos vetoriais, está guardada no branch `arte-vetorial`.

## Motor

[Godot Engine](https://godotengine.org) 4.5, licença MIT.
