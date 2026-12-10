"""Gera a pixel art do jogo (personagens, pragas, itens e a fonte).

Tudo aqui é original, feito por este script, em domínio público (CC0).
Cada desenho é uma grade de letras; cada letra é uma cor da paleta abaixo.
Para refazer: python3 tools/gen_pixel_art.py
"""
import json
import os

from PIL import Image

OUT = os.path.join(os.path.dirname(__file__), "..", "art")

PAL = {
    ".": None,
    "K": "#2b1d3a",  # contorno
    "B": "#2f74e0", "b": "#1f4fa8", "L": "#8fc0ff",  # azul do boné
    "S": "#ffd2a6", "s": "#e8a878", "p": "#ff8fa3",  # pele e bochecha
    "N": "#6b3b22",  # cabelo
    "W": "#ffffff", "w": "#d8dcef",
    "O": "#ff8a2a", "o": "#c95f1a",  # macacão
    "E": "#a6b2c0", "e": "#6c7888",  # tanque
    "G": "#45c46b", "g": "#2a8a4a",  # bico / verde
    "P": "#ff5fa2",
    "Y": "#ffd84a", "y": "#d9a22a",
    "R": "#ff4a3d", "r": "#a8283a",
    "C": "#a8f3ff",
}


def grid(rows, pal=None):
    pal = dict(PAL, **(pal or {}))
    h = len(rows)
    w = len(rows[0])
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    for y, row in enumerate(rows):
        assert len(row) == w, (row, len(row), w)
        for x, ch in enumerate(row):
            col = pal[ch]
            if col:
                img.putpixel((x, y), hex_rgba(col))
    return img


def hex_rgba(h):
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), 255)


def sheet(frames):
    w, h = frames[0].size
    out = Image.new("RGBA", (w * len(frames), h), (0, 0, 0, 0))
    for i, f in enumerate(frames):
        out.paste(f, (i * w, 0))
    return out


def swap(rows, idx, new):
    rows = list(rows)
    rows[idx] = new
    return rows


# ---------------------------------------------------------------- Zeca (16x16)

ZECA_TOP = [
    "................",
    ".....KKKKKK.....",
    "....KBBBBBBK....",
    "...KBLLBBBBBK...",
    "...KBBBBBBBBKKK.",
    "...KbbbbbbbbbbbK",
    "..KNNSSSSSSKKKK.",
    "..KNSSSSSWKSK...",
    "..KNSSSSSWKSK...",
    "...KSSSSSSSpK...",
    "....KKSSSKSK....",
    "..KKEKKOOOKKK...",
    ".KEEEKWOOOKSKGGK",
    ".KEeEKOOYOKKKKK.",
    ".KeeeKOOOOOK....",
]
ZECA_IDLE = ZECA_TOP + [
    "..KKKKoKKKoK....",
] + []
# Pernas e pés em cada pose (2 linhas finais, mais a linha de cima do pé).
LEGS = {
    "idle": ["..KKKKoKKoK.....", "....KbbKKbbK...."],
    "walk1": ["..KKKoKKKKoK....", "...KbbK..KbbK..."],
    "walk2": ["..KKKKKoKoK.....", ".....KbbbbK....."],
    "jump": ["..KKKoooooK.....", "...KbbK.KbbK...."],
}


# Personagens jogáveis: mesmo corpo, cores e cabelo diferentes.
# "hair" troca o começo (colunas 0-3) de algumas linhas: cabelo comprido
# ou rabo de cavalo saindo do boné, nas costas (o desenho olha para a direita).
HEROES = {
    "zeca": {"pal": {}, "hair": {}},
    "theo": {
        "pal": {"B": "#e8443a", "b": "#a82a24", "L": "#ff9a90", "O": "#2ec4b6", "o": "#1a8a80",
                "N": "#2a2230", "S": "#c98a5a", "s": "#a0663c", "p": "#e0705a"},
        "hair": {},
    },
    "luna": {
        "pal": {"B": "#9b5cf0", "b": "#6a3cc0", "L": "#c8a8ff", "O": "#ff6fae", "o": "#c94a85",
                "N": "#f2c94c"},
        "hair": {5: "..KN", 6: ".KNN", 7: ".KNN", 8: ".KNN", 9: ".KNN", 10: "..KN"},
    },
    "nina": {
        "pal": {"B": "#ffd23a", "b": "#c99a1a", "L": "#fff0a0", "O": "#5cc94a", "o": "#3a8a2e",
                "N": "#d8662a", "S": "#e8b084", "s": "#c48a5e", "Y": "#ff5fa2"},
        "hair": {5: ".KNK", 6: "KNNN", 7: ".KKN"},
    },
}


def zeca(pose, dead=False, hero="zeca"):
    rows = ZECA_TOP[:14] + LEGS[pose]
    if pose == "jump":
        # Braço para cima segurando o bico.
        rows = swap(rows, 11, "..KKEKKOOOKKKGGK")
        rows = swap(rows, 12, ".KEEEKWOOOKSK.K.")
    if dead:
        rows = swap(rows, 7, "..KNSSSSKSKSK...")
        rows = swap(rows, 8, "..KNSSSSSKSSK...")
        rows = swap(rows, 10, "....KKSSKKKK....")
    h = HEROES[hero]
    for i, prefix in h["hair"].items():
        rows = swap(rows, i, prefix + rows[i][4:])
    return grid(rows, h["pal"])


# ---------------------------------------------------------------- barata (16x12)

ROACH = [
    "..........K.....",
    "...........K..K.",
    "....KKKKKK..K.K.",
    "..KKHHHAAAKK.KK.",
    ".KAHHAAAAAAKAAK.",
    "KAAAAAAAAAKAAWWK",
    "KAAAAAAAAAKAAWKK",
    "KAAAAAAAAAKAAAAK",
    ".KaaaaaaaaaKAAK.",
    "..KKKKKKKKKKKK..",
]
ROACH_LEGS = [
    ["...K..K...K.....", "..K..K...K......"],
    ["....K..K...K....", "....K..K...K...."],
]


def roach(v, frame):
    rows = list(ROACH) + ROACH_LEGS[frame]
    pal = {"A": v["body"], "a": v["belly"], "H": v["shine"], "M": v["mark"]}
    rows = [list(r) for r in rows]
    if v["kind"] == "stripes":
        for y in (4, 5, 6, 7):
            for x in (4, 7):
                if rows[y][x] == "A":
                    rows[y][x] = "M"
    elif v["kind"] == "spots":
        for x, y in ((3, 6), (6, 5), (8, 7), (5, 7)):
            rows[y][x] = "M"
    elif v["kind"] == "mustache":
        rows[7][14] = "K"
        rows[8][13] = "K"
        rows[8][14] = "K"
    return grid(["".join(r) for r in rows], pal)


ROACH_VARIANTS = [
    {"body": "#9a5631", "belly": "#e0a274", "shine": "#d48a5c", "mark": "#6e3a1e", "kind": "stripes"},
    {"body": "#4a3328", "belly": "#a07a5c", "shine": "#8a6a55", "mark": "#4a3328", "kind": "none"},
    {"body": "#c9843a", "belly": "#f2c98a", "shine": "#f0b066", "mark": "#8f5420", "kind": "stripes"},
    {"body": "#7a4a6b", "belly": "#d59ac0", "shine": "#c07aa8", "mark": "#f2c4e0", "kind": "spots"},
    {"body": "#86502e", "belly": "#d9a074", "shine": "#c98a5c", "mark": "#86502e", "kind": "mustache"},
]

# ---------------------------------------------------------------- pulga (12x12)

FLEA = [
    "............",
    "....KKKK....",
    "..KKVVLVKK..",
    ".KVVVVVLVVK.",
    ".KVVVVVVKWWK",
    "KVVVVVVVKWKK",
    "KVVVVVVVVVVK",
    "KKvvvvvvvvK.",
    "KvKKKKKKKK..",
]
FLEA_LEGS = [
    ["KvvK..K.K...", ".KvvK.K..K..", "..KK.K...K.."],
    [".KvK.K..K...", "KvvK..K..K..", "KK....K..K.."],
]


def flea(frame):
    return grid(FLEA + FLEA_LEGS[frame], {"V": "#8466e8", "v": "#5a3fc0", "L": "#c9b8ff"})


# ---------------------------------------------------------------- besouro (16x14)

BEETLE = [
    "................",
    ".....KKKKKK.....",
    "...KKGGHHGGKK...",
    "..KGGGGGHHGGGK..",
    ".KGGGGGGGGHGGGK.",
    ".KGGGGGGGGGGGGKY",
    "KGGGGGGGGGGGKKYK",
    "KGGGGGGGGGGKDDYK",
    "KKKKKKKKKKKKDWWK",
    "KddddddddddKDWKK",
    ".KddddddddKDDDK.",
    "..KKKKKKKKKKKK..",
]
BEETLE_LEGS = [
    ["...K...K...K....", "..K...K...K....."],
    ["....K...K...K...", "....K...K...K..."],
]


def beetle(frame, angry=False):
    body = "#e0573a" if angry else "#2fa06e"
    shine = "#ffc2b0" if angry else "#b8ffe0"
    return grid(BEETLE + BEETLE_LEGS[frame],
                {"G": body, "H": shine, "D": "#1d5a42", "d": "#24704f", "Y": "#f2d36b"})


# ---------------------------------------------------------------- tatuzinho-bola (16x12)

PILLBUG = [
    "................",
    "................",
    "....KKKKKKKK....",
    "..KKHHaHHaHHKK.K",
    ".KHHaHHaHHaHHAKK",
    ".KAAaAAaAAaAAKKK",
    "KAAAaAAaAAaAKDWK",
    "KAAAaAAaAAaAKDDK",
    "KddddddddddddKK.",
    ".KKKKKKKKKKKKK..",
]
PILLBUG_LEGS = [
    [".K.K.K.K.K.K....", "................"],
    ["..K.K.K.K.K.K...", "................"],
]
PILLBUG_PAL = {"A": "#8c93a8", "a": "#5f667c", "H": "#c3c9da", "d": "#6b7186", "D": "#4a4f60"}

BALL_MASK = [
    "....KKKK....",
    "..KKxxxxKK..",
    ".KxxxxxxxxK.",
    ".KxxxxxxxxK.",
    "KxxxxxxxxxxK",
    "KxxxxxxxxxxK",
    "KxxxxxxxxxxK",
    "KxxxxxxxxxxK",
    ".KxxxxxxxxK.",
    ".KxxxxxxxxK.",
    "..KKxxxxKK..",
    "....KKKK....",
]


def pillbug(frame):
    return grid(PILLBUG + PILLBUG_LEGS[frame], PILLBUG_PAL)


def pillball(shift):
    rows = []
    for y, row in enumerate(BALL_MASK):
        out = ""
        for x, ch in enumerate(row):
            if ch != "x":
                out += ch
            elif (x + shift) % 3 == 0:
                out += "a"
            elif y <= 3 or (y == 4 and x < 5):
                out += "H"
            else:
                out += "A"
        rows.append("...." [:2] + out + "..")
    return grid(rows, PILLBUG_PAL)


# ---------------------------------------------------------------- veneno (10x14)

POISON = [
    "...KKKK...",
    "...KPPK...",
    "..KKPPKK..",
    "...KwwK...",
    "...KwwKK..",
    "..KGGGGK..",
    ".KGGLGGGK.",
    ".KGLGGGGK.",
    ".KWWWWWWK.",
    ".KWKWWKWK.",
    ".KWWKKWWK.",
    ".KgGGGGgK.",
    "..KgggGK..",
    "...KKKK...",
]


def poison():
    return grid(POISON, {"G": "#7ee04a", "g": "#4fae2a", "L": "#d8ffb8"})


# ---------------------------------------------------------------- Bumbo (32x16)

BUMBO = [
    "...........KKKKKKKKKK...........",
    "..........KbbbbbbbbbbK..........",
    "..........Kb........bK..........",
    ".KKKKKKKKKKKKKKKKKKKKKKKKKKKKKK.",
    "KBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBK",
    "KBLLLLLBBBBBBBBBBBBBBBBBBBBBBBBK",
    "KBBKKKKKBBBBBKCKBBBBBBBKKKKKBBBK",
    "KBKYYYYYKBBBBBBBBBBBBBKYYYYYKBBK",
    "KBKYyKyYKBBBBKCKBBBBBBKYyKyYKBBK",
    "KBKYKKKYKBBBBBBBBBBBBBKYKKKYKBBK",
    "KBKYyKyYKBBBBKCKBBBBBBKYyKyYKBBK",
    "KBKYYYYYKBBBBBBBBBBBBBKYYYYYKBBK",
    "KBBKKKKKBBBBBBBBBBBBBBBKKKKKBBBK",
    "KbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbK",
    ".KKKKKKKKKKKKKKKKKKKKKKKKKKKKKK.",
    "................................",
]


def bumbo():
    return grid(BUMBO, {"B": "#6272ff", "b": "#3340b8", "L": "#a8b4ff"})


# ---------------------------------------------------------------- coração e ícones

HEART = [
    ".KK.KK.",
    "KRRKRRK",
    "KRWRRRK",
    "KRRRRRK",
    ".KRRRK.",
    "..KRK..",
    "...K...",
]

SPEAKER = [
    "....K.....",
    "...KK...K.",
    "KKKWK.K..K",
    "KWWWK..K.K",
    "KWWWK..K.K",
    "KKKWK.K..K",
    "...KK...K.",
    "....K.....",
]
SPEAKER_OFF = [
    "....K.....",
    "...KK.....",
    "KKKWK.R..R",
    "KWWWK..RR.",
    "KWWWK..RR.",
    "KKKWK.R..R",
    "...KK.....",
    "....K.....",
]

# ---------------------------------------------------------------- fonte 5x7

FONT_CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 !?.,:-+/x()'ÁÃÂÉÊÍÓÔÕÚÇ·%"
GLYPHS = {
    "A": [".###.", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
    "B": ["####.", "#...#", "#...#", "####.", "#...#", "#...#", "####."],
    "C": [".###.", "#...#", "#....", "#....", "#....", "#...#", ".###."],
    "D": ["####.", "#...#", "#...#", "#...#", "#...#", "#...#", "####."],
    "E": ["#####", "#....", "#....", "####.", "#....", "#....", "#####"],
    "F": ["#####", "#....", "#....", "####.", "#....", "#....", "#...."],
    "G": [".###.", "#...#", "#....", "#.###", "#...#", "#...#", ".####"],
    "H": ["#...#", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
    "I": ["###", ".#.", ".#.", ".#.", ".#.", ".#.", "###"],
    "J": ["..###", "...#.", "...#.", "...#.", "#..#.", "#..#.", ".##.."],
    "K": ["#...#", "#..#.", "#.#..", "##...", "#.#..", "#..#.", "#...#"],
    "L": ["#....", "#....", "#....", "#....", "#....", "#....", "#####"],
    "M": ["#...#", "##.##", "#.#.#", "#.#.#", "#...#", "#...#", "#...#"],
    "N": ["#...#", "##..#", "#.#.#", "#..##", "#...#", "#...#", "#...#"],
    "O": [".###.", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
    "P": ["####.", "#...#", "#...#", "####.", "#....", "#....", "#...."],
    "Q": [".###.", "#...#", "#...#", "#...#", "#.#.#", "#..#.", ".##.#"],
    "R": ["####.", "#...#", "#...#", "####.", "#.#..", "#..#.", "#...#"],
    "S": [".####", "#....", "#....", ".###.", "....#", "....#", "####."],
    "T": ["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "..#.."],
    "U": ["#...#", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
    "V": ["#...#", "#...#", "#...#", "#...#", "#...#", ".#.#.", "..#.."],
    "W": ["#...#", "#...#", "#...#", "#.#.#", "#.#.#", "##.##", "#...#"],
    "X": ["#...#", "#...#", ".#.#.", "..#..", ".#.#.", "#...#", "#...#"],
    "Y": ["#...#", "#...#", ".#.#.", "..#..", "..#..", "..#..", "..#.."],
    "Z": ["#####", "....#", "...#.", "..#..", ".#...", "#....", "#####"],
    "0": [".###.", "#...#", "#..##", "#.#.#", "##..#", "#...#", ".###."],
    "1": ["..#..", ".##..", "..#..", "..#..", "..#..", "..#..", ".###."],
    "2": [".###.", "#...#", "....#", "...#.", "..#..", ".#...", "#####"],
    "3": ["####.", "....#", "....#", ".###.", "....#", "....#", "####."],
    "4": ["...#.", "..##.", ".#.#.", "#..#.", "#####", "...#.", "...#."],
    "5": ["#####", "#....", "####.", "....#", "....#", "#...#", ".###."],
    "6": [".###.", "#....", "#....", "####.", "#...#", "#...#", ".###."],
    "7": ["#####", "....#", "...#.", "..#..", ".#...", ".#...", ".#..."],
    "8": [".###.", "#...#", "#...#", ".###.", "#...#", "#...#", ".###."],
    "9": [".###.", "#...#", "#...#", ".####", "....#", "....#", ".###."],
    " ": ["...", "...", "...", "...", "...", "...", "..."],
    "!": ["#", "#", "#", "#", "#", ".", "#"],
    "?": [".###.", "#...#", "....#", "...#.", "..#..", ".....", "..#.."],
    ".": [".", ".", ".", ".", ".", ".", "#"],
    ",": ["..", "..", "..", "..", "..", ".#", "#."],
    ":": [".", ".", "#", ".", ".", "#", "."],
    "-": ["....", "....", "....", "####", "....", "....", "...."],
    "+": [".....", "..#..", "..#..", "#####", "..#..", "..#..", "....."],
    "/": ["....#", "...#.", "...#.", "..#..", ".#...", ".#...", "#...."],
    "x": [".....", ".....", "#...#", ".#.#.", "..#..", ".#.#.", "#...#"],
    "(": [".#", "#.", "#.", "#.", "#.", "#.", ".#"],
    ")": ["#.", ".#", ".#", ".#", ".#", ".#", "#."],
    "'": ["#", "#", ".", ".", ".", ".", "."],
    "·": [".", ".", ".", "#", ".", ".", "."],
    "%": ["##..#", "##..#", "...#.", "..#..", ".#...", "#..##", "#..##"],
}
ACCENTS = {"Á": ("A", "acute"), "Ã": ("A", "tilde"), "Â": ("A", "circ"), "É": ("E", "acute"),
           "Ê": ("E", "circ"), "Í": ("I", "acute"), "Ó": ("O", "acute"), "Ô": ("O", "circ"),
           "Õ": ("O", "tilde"), "Ú": ("U", "acute"), "Ç": ("C", "cedilla")}
MARKS = {"acute": ["...#.", "..#.."], "tilde": [".#.#.", "#.#.."], "circ": ["..#..", ".#.#."]}
CELL_W, CELL_H = 6, 10  # 2 linhas para acento em cima, 7 da letra, 1 embaixo


def font():
    img = Image.new("RGBA", (CELL_W * len(FONT_CHARS), CELL_H), (0, 0, 0, 0))
    widths = []
    for i, ch in enumerate(FONT_CHARS):
        mark = None
        base = ch
        if ch in ACCENTS:
            base, mark = ACCENTS[ch]
        g = GLYPHS[base]
        w = len(g[0])
        widths.append(w)
        ox = i * CELL_W
        for y, row in enumerate(g):
            for x, c in enumerate(row):
                if c == "#":
                    img.putpixel((ox + x, 2 + y), (255, 255, 255, 255))
        if mark == "cedilla":
            img.putpixel((ox + 2, 9), (255, 255, 255, 255))
        elif mark:
            m = MARKS[mark]
            dx = (w - 5) // 2
            for y, row in enumerate(m):
                for x, c in enumerate(row):
                    if c == "#" and 0 <= x + dx < w:
                        img.putpixel((ox + x + dx, y), (255, 255, 255, 255))
    return img, widths


def main():
    os.makedirs(OUT, exist_ok=True)
    for hero in HEROES:
        frames = [zeca(p, hero=hero) for p in ("idle", "walk1", "walk2", "jump")] + [zeca("idle", True, hero)]
        sheet(frames).save(os.path.join(OUT, "%s.png" % hero))
    roaches = []
    for v in ROACH_VARIANTS:
        roaches += [roach(v, 0), roach(v, 1)]
    sheet(roaches).save(os.path.join(OUT, "barata.png"))
    sheet([flea(0), flea(1)]).save(os.path.join(OUT, "pulga.png"))
    sheet([beetle(0), beetle(1), beetle(0, True), beetle(1, True)]).save(os.path.join(OUT, "besouro.png"))
    sheet([pillbug(0), pillbug(1)] + [pillball(i) for i in range(3)]).save(os.path.join(OUT, "tatu.png"))
    poison().save(os.path.join(OUT, "veneno.png"))
    bumbo().save(os.path.join(OUT, "bumbo.png"))
    grid(HEART).save(os.path.join(OUT, "coracao.png"))
    sheet([grid(SPEAKER), grid(SPEAKER_OFF)]).save(os.path.join(OUT, "som.png"))
    img, widths = font()
    img.save(os.path.join(OUT, "fonte.png"))
    with open(os.path.join(OUT, "fonte.json"), "w", encoding="utf-8") as f:
        json.dump({"chars": FONT_CHARS, "widths": widths, "cell": [CELL_W, CELL_H]}, f, ensure_ascii=False)


if __name__ == "__main__":
    main()
