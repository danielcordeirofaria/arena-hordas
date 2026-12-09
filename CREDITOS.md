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

Todos os desenhos são vetoriais, feitos no código (`scripts/view/renderer.gd`), com as cores do tema.
Não há imagens de terceiros no projeto.

## Motor

[Godot Engine](https://godotengine.org) 4.5, licença MIT.
