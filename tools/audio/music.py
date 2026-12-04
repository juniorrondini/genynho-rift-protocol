#!/usr/bin/env python3
"""Música e ambiente sintetizados proceduralmente (Issue #42).

Saída em assets/audio/music/ (WAV mono 16 bits, 22,05 kHz, com bloco `smpl` marcando o laço: o
Godot detecta e repete sem emenda). Sem amostras de terceiros: osciladores aditivos, ruído
filtrado, envelopes e uma reverberação por convolução com ruído que decai. Determinístico (seed
fixa por faixa), então o pipeline gera bytes idênticos a cada execução.

Faixas (coerentes com a ART_DIRECTION: tecnologia Genesys limpa x corrupção orgânica):
  hub         Núcleo Genesys — 84 BPM, lá menor/fá lídio: pad quente, arpejo cristalino, baixo
              redondo. Calma, segura (menu e HUB).
  forest      Floresta Corrompida (bioma 1) — 96 BPM, ré menor: baixo pulsante em colcheias,
              percussão "de madeira", arpejo desafinado (a corrupção) e pad escuro.
  boss        Guardião do Núcleo — 136 BPM, mi frígio: ostinato de baixo em semicolcheias, bumbo
              e caixa, ataques de "metais" e corda aguda de tensão.
  forest_amb  ambiente do bioma 1 — vento filtrado, gotas, chilreios distantes e zumbido do Rift.
  ruins       Ruínas Digitais (bioma 2, #49) — 108 BPM, dó# menor dórico: arpejo quantizado,
              sub-baixo sincopado, percussão eletrônica seca.
  ruins_amb   ambiente do bioma 2 — vento entre monólitos, zumbido elétrico, faíscas e bipes.

Cada faixa é renderizada com uma cauda que é somada de volta ao começo: o fim do laço emenda no
início sem clique nem corte de reverberação.
"""
from __future__ import annotations

import struct
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "audio" / "music"
SR = 22050
SEED = 4242
TAIL = 3.0   # segundos de cauda (reverberação/notas soltas) dobrados para o início do laço


# ----------------------------------------------------------------- utilidades
def midi(n: float) -> float:
    return 440.0 * 2 ** ((n - 69) / 12)


def _t(dur: float) -> np.ndarray:
    return np.arange(int(SR * dur)) / SR


def lowpass(x: np.ndarray, cutoff: float, order: int = 2) -> np.ndarray:
    """Passa-baixa no domínio da frequência (resposta tipo Butterworth, sem laço por amostra)."""
    n = len(x)
    size = 1 << (n - 1).bit_length()
    f = np.fft.rfftfreq(size, 1 / SR)
    h = 1 / np.sqrt(1 + (f / max(cutoff, 1.0)) ** (2 * order))
    return np.fft.irfft(np.fft.rfft(x, size) * h, size)[:n]


def highpass(x: np.ndarray, cutoff: float, order: int = 2) -> np.ndarray:
    return x - lowpass(x, cutoff, order)


def env(dur: float, attack: float, release: float, sustain_to: float = 1.0) -> np.ndarray:
    """Ataque linear, sustentação que cai até `sustain_to` e soltura cossenoidal no fim."""
    t = _t(dur)
    a = np.clip(t / max(attack, 1e-4), 0, 1)
    s = 1 + (sustain_to - 1) * np.clip(t / dur, 0, 1)
    r = np.clip((dur - t) / max(release, 1e-4), 0, 1)
    return a * s * (0.5 - 0.5 * np.cos(np.pi * r))


def saw(f: float, dur: float, detune: float = 0.0, harmonics: int = 14) -> np.ndarray:
    """Serra limitada em banda (aditiva), com desafinação opcional (duas vozes)."""
    t = _t(dur)
    out = np.zeros(len(t))
    for d in ((-detune, detune) if detune else (0.0,)):
        ff = f * 2 ** (d / 1200)
        for k in range(1, harmonics + 1):
            if k * ff >= SR / 2:
                break
            out += np.sin(2 * np.pi * k * ff * t + k * 0.7) / k
    return out / (2 if detune else 1)


def sine(f: float, dur: float) -> np.ndarray:
    return np.sin(2 * np.pi * f * _t(dur))


def pluck(f: float, dur: float, bright: float = 1.0) -> np.ndarray:
    """Corda dedilhada aditiva: harmônicos agudos morrem antes."""
    t = _t(dur)
    out = np.zeros(len(t))
    for k in range(1, 9):
        if k * f >= SR / 2:
            break
        out += np.sin(2 * np.pi * k * f * t) * np.exp(-t * (2.5 + k * 1.8 / bright)) / k ** 1.2
    return out * np.clip(t / 0.003, 0, 1)


def bell(f: float, dur: float) -> np.ndarray:
    t = _t(dur)
    return sum(a * np.sin(2 * np.pi * f * m * t) * np.exp(-t * d)
               for m, a, d in ((1.0, 1.0, 2.2), (2.76, 0.3, 4.0), (5.4, 0.1, 7.0)))


def kick(dur: float = 0.4) -> np.ndarray:
    t = _t(dur)
    ph = 2 * np.pi * np.cumsum(45 + 90 * np.exp(-t * 28)) / SR
    return np.sin(ph) * np.exp(-t * 9) + 0.2 * np.sin(ph * 2) * np.exp(-t * 30)


def snare(rng: np.random.Generator, dur: float = 0.25) -> np.ndarray:
    t = _t(dur)
    noise = highpass(rng.standard_normal(len(t)), 1200) * np.exp(-t * 18)
    body = np.sin(2 * np.pi * 190 * t) * np.exp(-t * 25)
    return 0.8 * noise + 0.5 * body


def hat(rng: np.random.Generator, dur: float = 0.06) -> np.ndarray:
    t = _t(dur)
    return highpass(rng.standard_normal(len(t)), 6000) * np.exp(-t * 70)


def wood(rng: np.random.Generator, f: float, dur: float = 0.12) -> np.ndarray:
    """Percussão "orgânica": toque oco de madeira (seno curto + ruído de banda)."""
    t = _t(dur)
    tone = np.sin(2 * np.pi * f * t) * np.exp(-t * 45)
    noise = lowpass(rng.standard_normal(len(t)), f * 3) * np.exp(-t * 80)
    return tone + 0.5 * noise


def reverb(x: np.ndarray, rng: np.random.Generator, seconds: float, mix: float, damp: float = 3500) -> np.ndarray:
    """Convolução com ruído que decai (sala/caverna sintética), via FFT."""
    ir_t = _t(seconds)
    ir = rng.standard_normal(len(ir_t)) * np.exp(-ir_t * 6.9 / seconds)
    ir = lowpass(ir, damp)
    ir[: int(0.012 * SR)] = 0.0          # pré-atraso
    ir /= np.sqrt(np.sum(ir ** 2)) + 1e-9
    n = len(x) + len(ir)
    size = 1 << (n - 1).bit_length()
    wet = np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(ir, size), size)[: len(x)]
    return x + mix * wet


class Track:
    """Buffer de laço: eventos colocados em segundos; `render` dobra a cauda para o início."""

    def __init__(self, bpm: float, bars: int, beats_per_bar: int = 4) -> None:
        self.beat = 60.0 / bpm
        self.length = bars * beats_per_bar * self.beat
        self.n = int(round(self.length * SR))
        self.buf = np.zeros(self.n + int(TAIL * SR))

    def add(self, seg: np.ndarray, beat: float, gain: float = 1.0) -> None:
        i = int(round(beat * self.beat * SR))
        if i >= len(self.buf):
            return
        m = min(len(seg), len(self.buf) - i)
        self.buf[i:i + m] += gain * seg[:m]

    def mixdown(self, layers: list[np.ndarray]) -> np.ndarray:
        x = sum(layers)
        loop = x[: self.n].copy()
        tail = x[self.n:]
        loop[: len(tail)] += tail        # emenda sem costura
        return loop


def layer(track: Track) -> Track:
    """Outra camada com o mesmo andamento (mixada depois com efeitos próprios)."""
    t = Track.__new__(Track)
    t.beat, t.length, t.n = track.beat, track.length, track.n
    t.buf = np.zeros_like(track.buf)
    return t


def master(x: np.ndarray, peak_db: float = -3.0) -> np.ndarray:
    x = x - np.mean(x)
    x = np.tanh(1.2 * x / (np.max(np.abs(x)) + 1e-9)) / np.tanh(1.2)    # cola suave
    # remove qualquer degrau no ponto de laço (fim -> início)
    edge = int(0.004 * SR)
    jump = x[-1] - x[0]
    x[-edge:] -= jump * np.linspace(0, 1, edge) * 0.5
    x[:edge] += jump * np.linspace(1, 0, edge) * 0.5
    return x / (np.max(np.abs(x)) + 1e-9) * 10 ** (peak_db / 20)


# ----------------------------------------------------------------- faixas
def hub(rng: np.random.Generator) -> np.ndarray:
    tr = Track(84, 16)
    pad, arp, bass, bells = layer(tr), layer(tr), layer(tr), layer(tr)
    # Fmaj7 - Am7 - Cmaj7 - G6, dois compassos cada (duas voltas)
    chords = [(53, [53, 57, 60, 64]), (57, [57, 60, 64, 67]), (48, [55, 60, 64, 71]), (55, [55, 59, 62, 64])]
    bar = 4
    for rep in range(2):
        for c, (root, notes) in enumerate(chords):
            b0 = (rep * 4 + c) * 2 * bar
            d = 2 * bar * tr.beat
            chord = sum(saw(midi(n), d + 1.2, detune=7, harmonics=10) for n in notes)
            pad.add(lowpass(chord, 1400) * env(d + 1.2, 1.4, 1.6), b0, 0.16)
            bass.add((sine(midi(root - 12), d) + 0.25 * sine(midi(root), d)) * env(d, 0.08, 0.6, 0.7), b0, 0.5)
            pattern = notes + [notes[1] + 12, notes[2] + 12, notes[3] + 12, notes[2] + 12]
            for k in range(16):                                  # colcheias, 2 compassos
                n = pattern[k % len(pattern)]
                arp.add(pluck(midi(n + 12), 1.2, 1.4), b0 + k * 0.5, 0.11 if k % 2 == 0 else 0.07)
            if c in (1, 3):
                bells.add(bell(midi(notes[-1] + 24), 3.0), b0 + 3.5, 0.06)
    shaker = layer(tr)
    for k in range(64, 128):                                     # segunda metade: chocalho leve
        shaker.add(hat(rng, 0.05), k * 0.5 + 0.25, 0.05 if k % 2 else 0.03)
    wet = reverb(arp.buf + bells.buf, rng, 2.6, 0.55)
    x = tr.mixdown([reverb(pad.buf, rng, 3.0, 0.35), wet, lowpass(bass.buf, 500), shaker.buf])
    return master(x, -3.0)


def forest(rng: np.random.Generator) -> np.ndarray:
    tr = Track(96, 16)
    pad, bass, arp, perc, glitch = layer(tr), layer(tr), layer(tr), layer(tr), layer(tr)
    # Dm - Bb - Gm - A(sus4 -> A), dois compassos cada, duas voltas
    chords = [(50, [62, 65, 69, 72]), (46, [62, 65, 70, 74]), (43, [62, 67, 70, 74]), (45, [61, 64, 69, 73])]
    for rep in range(2):
        for c, (root, notes) in enumerate(chords):
            b0 = (rep * 4 + c) * 8
            d = 8 * tr.beat
            chord = sum(saw(midi(n - 12), d + 1.0, detune=12, harmonics=9) for n in notes)
            pad.add(lowpass(chord, 900) * env(d + 1.0, 1.0, 1.4), b0, 0.13)
            for k in range(16):                                   # baixo pulsante
                f = midi(root - 12 + (12 if k % 8 == 6 else 0))
                note = saw(f, 0.3, harmonics=8) * env(0.3, 0.005, 0.12, 0.4)
                bass.add(lowpass(note, 700 if k % 4 else 1100), b0 + k * 0.5, 0.32)
            seq = [notes[0], notes[2], notes[1] + 12, notes[2], notes[3], notes[2], notes[1], notes[2] + 12]
            for k in range(16):                                   # arpejo "corrompido": leve desafino
                if rep == 0 and c == 0 and k < 8:
                    continue                                       # entrada mais vazia
                n = seq[k % len(seq)]
                cents = (rng.random() - 0.5) * 30
                arp.add(pluck(midi(n) * 2 ** (cents / 1200), 0.9, 0.9), b0 + k * 0.5, 0.08)
    for b in range(64):                                            # percussão: bumbo, madeira, chocalho
        if b % 4 in (0, 2):
            perc.add(kick(), b, 0.55)
        if b % 4 == 3:
            perc.add(wood(rng, 420), b + 0.5, 0.25)
        perc.add(wood(rng, 760 if b % 2 else 640, 0.08), b + 0.25, 0.12)
        perc.add(hat(rng, 0.04), b + 0.5, 0.06)
        if b >= 32 and b % 8 == 6:
            perc.add(snare(rng), b, 0.22)
    for k in range(10):                                            # "falhas" do Rift
        at = 8 + rng.random() * 54
        g = sine(midi(84 + rng.integers(0, 12)), 0.08) * np.sign(sine(37, 0.08)) * np.exp(-_t(0.08) * 30)
        glitch.add(g, at, 0.05)
    x = tr.mixdown([reverb(pad.buf, rng, 3.4, 0.4, 2500), lowpass(bass.buf, 900),
                    reverb(arp.buf + glitch.buf, rng, 2.2, 0.5), reverb(perc.buf, rng, 1.0, 0.15)])
    return master(x, -3.0)


def boss(rng: np.random.Generator) -> np.ndarray:
    tr = Track(136, 16)
    bass, drums, stabs, high = layer(tr), layer(tr), layer(tr), layer(tr)
    # mi frígio: Em - F - Em - D, 2 compassos cada, depois Em - F - G - F#dim
    roots = [40, 41, 40, 38, 40, 41, 43, 42]
    stab_chords = [[64, 67, 71], [65, 69, 72], [64, 67, 71], [62, 66, 69], [64, 67, 71], [65, 69, 72], [67, 71, 74], [66, 69, 72]]
    for c, root in enumerate(roots):
        b0 = c * 8
        for k in range(32):                                        # ostinato em semicolcheias
            n = root + (12 if k % 4 == 2 else 0) + (7 if k % 8 == 7 else 0)
            note = saw(midi(n), 0.16, harmonics=10) * env(0.16, 0.003, 0.06, 0.5)
            bass.add(lowpass(note, 1300 if k % 4 == 0 else 800), b0 + k * 0.25, 0.3)
        d = 0.9
        st = sum(saw(midi(n), d, detune=9, harmonics=12) for n in stab_chords[c])
        st = lowpass(st, 2600) * env(d, 0.01, 0.4, 0.3)
        for at in (0.0, 1.5, 3.0, 6.0):
            stabs.add(st, b0 + at, 0.16)
    for b in range(64):
        drums.add(kick(0.35), b, 0.6)
        if b % 2 == 1:
            drums.add(snare(rng), b, 0.38)
        for h in (0.25, 0.5, 0.75):
            drums.add(hat(rng), b + h, 0.07 if h == 0.5 else 0.04)
        if b % 16 == 15:
            for k, f in enumerate((180, 150, 120, 95)):            # virada de tons
                drums.add(wood(rng, f, 0.2), b + k * 0.25, 0.35)
    line = [76, 77, 79, 77, 76, 74, 76, 71]                         # corda aguda: tensão
    for c, n in enumerate(line):
        d = 8 * tr.beat
        s = saw(midi(n), d, detune=10, harmonics=6) * env(d, 0.6, 0.8)
        high.add(lowpass(s, 3000) * (1 + 0.15 * sine(5.5, d)), c * 8, 0.05 if c < 4 else 0.08)
    x = tr.mixdown([lowpass(bass.buf, 1400), reverb(drums.buf, rng, 0.9, 0.12),
                    reverb(stabs.buf, rng, 1.6, 0.3), reverb(high.buf, rng, 2.5, 0.5)])
    return master(x, -2.5)


def forest_amb(rng: np.random.Generator) -> np.ndarray:
    tr = Track(60, 20, 1)                                           # 20 s (1 batida = 1 s)
    n = tr.n + int(TAIL * SR)
    t = np.arange(n) / SR
    gust = 0.55 + 0.45 * np.sin(2 * np.pi * t / tr.length * 3 + 1.0) * np.sin(2 * np.pi * t / tr.length * 2)
    wind = lowpass(rng.standard_normal(n), 700) * gust
    wind = highpass(wind, 90)
    hum = (np.sin(2 * np.pi * 55 * t) + 0.4 * np.sin(2 * np.pi * 82.4 * t)) * (0.5 + 0.5 * np.sin(2 * np.pi * t / tr.length * 4))
    life = layer(tr)
    for k in range(26):                                             # chilreios e gotas
        at = rng.random() * (tr.length - 1.0)
        if k % 3 == 0:
            d = 0.12
            ch = np.sin(2 * np.pi * np.cumsum(2600 + 1400 * np.sin(np.pi * _t(d) / d)) / SR) * env(d, 0.01, 0.05)
            life.add(ch, at, 0.10)
            life.add(ch, at + 0.16, 0.07)
        else:
            d = 0.25
            drop = np.sin(2 * np.pi * np.cumsum(900 + 1500 * np.exp(-_t(d) * 30)) / SR) * np.exp(-_t(d) * 22)
            life.add(drop, at, 0.12)
    x = tr.mixdown([wind / (np.max(np.abs(wind)) + 1e-9) * 0.6, 0.06 * hum, reverb(life.buf, rng, 2.4, 0.6, 3000)])
    return master(x, -9.0)


def crush(x: np.ndarray, levels: int = 24, hold: int = 3) -> np.ndarray:
    """Redução de bits e de taxa (sample-and-hold): o timbre "digital quebrado" das ruínas."""
    y = np.round(x * levels) / levels
    return np.repeat(y[::hold], hold)[: len(x)]


def ruins(rng: np.random.Generator) -> np.ndarray:
    """Ruínas Digitais (bioma 2, #49) — 108 BPM, dó# menor dórico: arpejo em semicolcheias
    quantizado (bits reduzidos), sub-baixo sincopado, percussão eletrônica seca e acordes de
    "memória" que somem e voltam (dados se perdendo)."""
    tr = Track(108, 16)
    pad, bass, arp, perc, glitch = layer(tr), layer(tr), layer(tr), layer(tr), layer(tr)
    # C#m9 - A(add9) - E - B(sus2), dois compassos cada, duas voltas
    chords = [(49, [61, 64, 68, 75]), (45, [61, 64, 69, 71]), (52, [63, 64, 68, 71]), (47, [61, 66, 71, 73])]
    for rep in range(2):
        for c, (root, notes) in enumerate(chords):
            b0 = (rep * 4 + c) * 8
            d = 8 * tr.beat
            chord = sum(saw(midi(n - 12), d + 1.0, detune=7, harmonics=7) for n in notes)
            gate = 0.65 + 0.35 * np.sign(np.sin(2 * np.pi * _t(d + 1.0) * (1.0 / tr.beat)))   # pulsar em semínimas
            pad.add(lowpass(chord, 1200) * env(d + 1.0, 0.6, 1.2) * gate, b0, 0.1)
            for k in (0, 1.5, 3, 4, 5.5, 7):                       # sub-baixo sincopado
                note = sine(midi(root - 12), 0.42) * env(0.42, 0.004, 0.2, 0.6)
                bass.add(note + 0.25 * crush(saw(midi(root), 0.42, harmonics=5), 12, 2) * env(0.42, 0.004, 0.1, 0.2),
                         b0 + k, 0.36)
            seq = [notes[0], notes[1], notes[2], notes[3], notes[2] + 12, notes[3], notes[1] + 12, notes[2]]
            for k in range(32):                                   # arpejo em semicolcheias, bits reduzidos
                if rep == 0 and c < 2 and k % 2:
                    continue                                       # entrada em colcheias
                n = seq[k % len(seq)] + (12 if k % 16 == 14 else 0)
                arp.add(crush(pluck(midi(n), 0.35, 1.2), 20, 2), b0 + k * 0.25, 0.06)
    for b in range(64):                                            # bumbo, caixa eletrônica, chimbal
        if b % 4 == 0 or (b % 8 == 6):
            perc.add(kick(0.3), b, 0.55)
        if b % 4 == 2 and b >= 8:
            perc.add(highpass(snare(rng, 0.18), 900), b, 0.2)
        for h in (0.0, 0.5):
            perc.add(hat(rng, 0.03), b + h + 0.25, 0.07 if h else 0.05)
    for k in range(16):                                            # dados se perdendo: blips quantizados
        at = 4 + rng.random() * 58
        f = midi(84 + 2 * int(rng.integers(0, 8)))
        g = crush(np.sign(sine(f, 0.12)) * np.exp(-_t(0.12) * 25), 6, 4)
        glitch.add(g, at, 0.035)
    x = tr.mixdown([reverb(pad.buf, rng, 3.0, 0.45, 2800), lowpass(bass.buf, 800),
                    reverb(arp.buf, rng, 1.6, 0.35), reverb(perc.buf, rng, 0.8, 0.12),
                    reverb(glitch.buf, rng, 2.0, 0.6)])
    return master(x, -3.0)


def ruins_amb(rng: np.random.Generator) -> np.ndarray:
    """Ambiente das ruínas: vento entre monólitos, zumbido elétrico de 60 Hz com harmônicos,
    estalos de faísca e bipes de dados distantes."""
    tr = Track(60, 20, 1)
    n = tr.n + int(TAIL * SR)
    t = np.arange(n) / SR
    gust = 0.5 + 0.5 * np.sin(2 * np.pi * t / tr.length * 2 + 0.4) * np.sin(2 * np.pi * t / tr.length * 3)
    wind = highpass(lowpass(rng.standard_normal(n), 520) * gust, 70)
    swell = 0.5 + 0.5 * np.sin(2 * np.pi * t / tr.length * 5)
    hum = (np.sin(2 * np.pi * 60 * t) + 0.5 * np.sin(2 * np.pi * 120 * t) + 0.25 * np.sin(2 * np.pi * 180 * t)) * swell
    life = layer(tr)
    for k in range(30):
        at = rng.random() * (tr.length - 1.0)
        if k % 3 == 0:                                              # bipe de dados
            d = 0.09
            beep = crush(np.sign(np.sin(2 * np.pi * (1800 + 400 * int(rng.integers(0, 4))) * _t(d))) * env(d, 0.002, 0.03), 6, 3)
            life.add(beep, at, 0.05)
            life.add(beep, at + 0.13, 0.035)
        else:                                                       # faísca
            d = 0.06
            spark = highpass(rng.standard_normal(int(d * SR)), 2500) * np.exp(-_t(d) * 60)
            life.add(spark, at, 0.14)
    x = tr.mixdown([wind / (np.max(np.abs(wind)) + 1e-9) * 0.5, 0.05 * hum, reverb(life.buf, rng, 2.0, 0.55, 3500)])
    return master(x, -9.0)


# Ordem fixa: a seed de cada faixa é SEED + índice (acrescentar no fim não muda as anteriores).
TRACKS = {
    "hub": hub,
    "forest": forest,
    "boss": boss,
    "forest_amb": forest_amb,
    "ruins": ruins,
    "ruins_amb": ruins_amb,
}


def write_wav_loop(path: Path, x: np.ndarray) -> None:
    """WAV PCM 16 bits mono com bloco `smpl` (laço para frente do início ao fim)."""
    pcm = np.clip(np.round(x * 32767), -32768, 32767).astype("<i2").tobytes()
    frames = len(x)
    fmt = struct.pack("<HHIIHH", 1, 1, SR, SR * 2, 2, 16)
    smpl = struct.pack("<9I", 0, 0, int(1e9 / SR), 60, 0, 0, 0, 1, 0)
    smpl += struct.pack("<6I", 0, 0, 0, frames - 1, 0, 0)
    chunks = b"fmt " + struct.pack("<I", len(fmt)) + fmt
    chunks += b"smpl" + struct.pack("<I", len(smpl)) + smpl
    chunks += b"data" + struct.pack("<I", len(pcm)) + pcm
    path.write_bytes(b"RIFF" + struct.pack("<I", 4 + len(chunks)) + b"WAVE" + chunks)


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for i, (name, fn) in enumerate(TRACKS.items()):
        x = fn(np.random.default_rng(SEED + i))
        write_wav_loop(OUT / f"{name}.wav", x)
        print(f"{name}.wav  {len(x) / SR:.1f} s  {(OUT / f'{name}.wav').stat().st_size / 1e6:.2f} MB")


if __name__ == "__main__":
    main()
