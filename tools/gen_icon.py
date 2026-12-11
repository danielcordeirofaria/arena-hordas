"""Gera o ícone do app (Android/iOS) a partir do Zeca parado em art/zeca.png.

Uso: python3 tools/gen_icon.py   (precisa do Pillow)
Saída em art/icone/: icone.png (192x192, ícone normal) e as duas camadas do
ícone adaptativo do Android (432x432): frente (o Zeca) e fundo (a cor da arena).
"""
import os
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "art", "icone")
FUNDO = (61, 43, 82, 255)  # mesma cor de fundo do jogo (0.24, 0.17, 0.32)


def zeca_parado():
    sheet = Image.open(os.path.join(ROOT, "art", "zeca.png")).convert("RGBA")
    return sheet.crop((0, 0, 16, 16))


def colado(tamanho, escala, fundo):
    img = Image.new("RGBA", (tamanho, tamanho), fundo)
    z = zeca_parado().resize((16 * escala, 16 * escala), Image.NEAREST)
    pos = ((tamanho - z.width) // 2, (tamanho - z.height) // 2)
    img.alpha_composite(z, pos)
    return img


def main():
    os.makedirs(OUT, exist_ok=True)
    colado(192, 10, FUNDO).save(os.path.join(OUT, "icone.png"))
    # No ícone adaptativo o Android corta as bordas: o desenho fica no miolo (~66%).
    colado(432, 15, (0, 0, 0, 0)).save(os.path.join(OUT, "icone_frente.png"))
    Image.new("RGBA", (432, 432), FUNDO).save(os.path.join(OUT, "icone_fundo.png"))


if __name__ == "__main__":
    main()
