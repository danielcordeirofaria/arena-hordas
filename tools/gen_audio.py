"""Gera todos os sons e a música do jogo por síntese (estilo sfxr).

Os sons são originais, criados por este script, e ficam em domínio público
(CC0), como o resto dos sons do jogo. Para refazer: python3 tools/gen_audio.py
"""
import math
import os
import wave

import numpy as np

SR = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "audio")
rng = np.random.default_rng(7)


def t_axis(dur):
    return np.arange(int(SR * dur)) / SR


def osc(kind, freq, dur):
    """freq pode ser número ou vetor (varredura)."""
    t = t_axis(dur)
    f = np.broadcast_to(np.asarray(freq, dtype=float), t.shape)
    phase = np.cumsum(f) / SR
    if kind == "square":
        return np.where((phase % 1.0) < 0.5, 1.0, -1.0)
    if kind == "pulse":
        return np.where((phase % 1.0) < 0.25, 1.0, -1.0)
    if kind == "tri":
        return 4.0 * np.abs((phase % 1.0) - 0.5) - 1.0
    if kind == "saw":
        return 2.0 * (phase % 1.0) - 1.0
    if kind == "sine":
        return np.sin(2 * np.pi * phase)
    if kind == "noise":
        # Ruído "amostrado e segurado" na frequência dada, como no sfxr.
        steps = np.floor(phase * 2).astype(int)
        vals = rng.uniform(-1, 1, steps.max() + 2)
        return vals[steps]
    raise ValueError(kind)


def env(n, attack=0.005, decay=None, sustain=1.0):
    t = np.arange(n) / SR
    dur = n / SR
    a = np.clip(t / max(attack, 1e-4), 0, 1)
    if decay is None:
        d = np.clip(1 - t / dur, 0, 1) ** 1.5
    else:
        d = np.exp(-t / decay)
    return a * d * sustain


def sweep(f0, f1, dur, curve=1.0):
    k = np.linspace(0, 1, int(SR * dur)) ** curve
    return f0 + (f1 - f0) * k


def save(name, x, gain=0.6):
    x = np.asarray(x, dtype=float)
    peak = np.max(np.abs(x)) or 1.0
    x = np.clip(x / peak * gain, -1, 1)
    data = (x * 32767).astype("<i2").tobytes()
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data)


def seq(parts):
    return np.concatenate(parts)


def note(n):
    """Número MIDI para Hz."""
    return 440.0 * 2 ** ((n - 69) / 12)


def blip(kind, midi, dur, decay=None, vol=1.0):
    x = osc(kind, note(midi), dur)
    return x * env(len(x), decay=decay) * vol


# ------------------------------------------------------------------ efeitos

def sfx():
    # Pulo: varredura para cima.
    d = 0.18
    save("pulo", osc("square", sweep(260, 620, d, 0.6), d) * env(int(SR * d)), 0.45)

    # Batida no piso: tum seco.
    d = 0.14
    x = osc("sine", sweep(180, 60, d), d) + 0.4 * osc("noise", 900, d)
    save("batida", x * env(int(SR * d), decay=0.04), 0.7)

    # Praga virando: boing.
    d = 0.3
    f = 320 + 120 * np.sin(np.linspace(0, 10, int(SR * d))) * np.linspace(1, 0, int(SR * d))
    save("vira", osc("tri", f, d) * env(int(SR * d)), 0.6)

    # Praga ficando brava: grunhido.
    d = 0.22
    save("bravo", osc("saw", sweep(140, 90, d), d) * env(int(SR * d)), 0.45)

    # Chute: estalo + ruído + nota.
    d = 0.25
    x = 0.8 * osc("noise", 3000, d) * env(int(SR * d), decay=0.03)
    x += osc("square", sweep(700, 1200, d, 0.3), d) * env(int(SR * d), decay=0.08)
    save("chute", x, 0.55)

    # Zeca levando dano: descida triste.
    d = 0.6
    save("dano", osc("square", sweep(500, 90, d, 0.7), d) * env(int(SR * d)), 0.45)

    # Veneno coletado: arpejo brilhante.
    save("veneno", seq([blip("pulse", m, 0.06, 0.05) for m in (76, 79, 84, 88)]), 0.4)

    # Vida extra: fanfarrinha.
    save("vida", seq([blip("square", m, d, 0.12) for m, d in ((72, 0.09), (76, 0.09), (79, 0.09), (84, 0.3))]), 0.4)

    # Bumbo: boom grave com ruído.
    d = 0.7
    x = osc("sine", sweep(110, 35, d, 0.5), d) * env(int(SR * d), decay=0.25)
    x += 0.5 * osc("noise", 400, d) * env(int(SR * d), decay=0.1)
    save("bumbo", x, 0.85)

    # Início de horda: toque de festa.
    save("horda", seq([blip("square", m, d, 0.1) for m, d in ((67, 0.08), (72, 0.08), (76, 0.08), (79, 0.08), (84, 0.08), (79, 0.06), (84, 0.3))]), 0.4)

    # Fim de jogo: jingle descendo.
    save("fim", seq([blip("tri", m, d, 0.25) for m, d in ((72, 0.18), (67, 0.18), (64, 0.18), (60, 0.5))]), 0.5)

    # Voltar com o anúncio: subida.
    save("continua", seq([blip("square", m, 0.07, 0.06) for m in (60, 64, 67, 72, 76)]), 0.4)


# ------------------------------------------------------------------ música

def music():
    """Loop de 8 compassos, 124 bpm, Dó maior: C Am F G."""
    bpm = 124
    beat = 60 / bpm
    eighth = beat / 2
    bars = 8
    total = int(SR * beat * 4 * bars)
    mix = np.zeros(total)

    def put(x, start):
        i = int(start * SR)
        j = min(total, i + len(x))
        mix[i:j] += x[: j - i]

    chords = [(48, [60, 64, 67]), (45, [57, 60, 64]), (41, [57, 60, 65]), (43, [55, 59, 62])] * 2
    # Melodia (números MIDI; None = pausa), 8 colcheias por compasso.
    melody = [
        [72, None, 76, 79, 76, None, 72, 74],
        [76, None, 72, None, 69, 72, None, None],
        [77, None, 76, 74, 72, None, 69, 72],
        [74, None, 71, None, 67, 71, 74, None],
        [72, 72, 76, 79, 84, None, 79, 76],
        [76, None, 72, 76, 81, None, 76, None],
        [77, 76, 74, 72, 74, None, 72, 69],
        [71, None, 74, None, 79, None, None, None],
    ]
    for bar in range(bars):
        root, triad = chords[bar]
        t0 = bar * beat * 4
        # Baixo saltitante (oitavas).
        for k in range(8):
            m = root if k % 2 == 0 else root + 12
            put(blip("tri", m, eighth * 0.9, 0.12, 0.55), t0 + k * eighth)
        # Acorde "chic" nos contratempos.
        for k in (1, 3, 5, 7):
            x = sum(blip("pulse", m, eighth * 0.5, 0.04, 0.07) for m in triad)
            put(x, t0 + k * eighth)
        # Melodia.
        for k, m in enumerate(melody[bar]):
            if m is not None:
                put(blip("square", m, eighth * 0.95, 0.15, 0.16), t0 + k * eighth)
        # Bateria: bumbo nos tempos, chimbal nas colcheias.
        for k in range(4):
            d = 0.12
            kick = osc("sine", sweep(120, 45, d), d) * env(int(SR * d), decay=0.05) * 0.5
            put(kick, t0 + k * beat)
        for k in range(8):
            d = 0.04
            put(osc("noise", 8000, d) * env(int(SR * d), decay=0.01) * (0.12 if k % 2 else 0.06), t0 + k * eighth)
    save("musica", mix, 0.5)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    sfx()
    music()
    print("ok:", sorted(os.listdir(OUT)))
