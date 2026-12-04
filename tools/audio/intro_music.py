#!/usr/bin/env python3
"""Trilha da cinemática de abertura (26 s, sem laço), sincronizada com tools/art/intro_cinematic.py.

Mesma síntese de tools/audio/music.py (osciladores, ruído filtrado, convolução), seed fixa.
Saída: assets/audio/music/intro.wav (mono 16 bits, 22,05 kHz, sem bloco de laço).

  0,0–5,8   o Vazio: pad em lá menor (add9) que abre devagar, sinos cristalinos, sub-drone
  5,8       o Rift rasga: sopro reverso + estrondo grave; cluster dissonante com glitch
  10,5      close no Genynho: motivo dedilhado em fá maior, pad quente
  13,4      mergulho: subida (glissando + ruído) e caixa acelerando até 15,5
  15,5      impacto: estrondo + prato; Floresta Corrompida: baixo pulsante em ré menor, cordas tensas
  17,6      pouso: golpe seco
  20,5      título: acorde heroico de ré maior com sinos, cauda longa
"""
from __future__ import annotations

import struct
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
import music as m  # noqa: E402

SR = m.SR
LENGTH = 26.0
OUT = m.OUT / "intro.wav"


def place(buf: np.ndarray, seg: np.ndarray, at: float, gain: float = 1.0) -> None:
    i = int(at * SR)
    if i >= len(buf):
        return
    n = min(len(seg), len(buf) - i)
    buf[i:i + n] += gain * seg[:n]


def boom(dur: float = 3.0, f0: float = 70.0, f1: float = 32.0) -> np.ndarray:
    t = m._t(dur)
    f = f1 + (f0 - f1) * np.exp(-t * 6)
    ph = 2 * np.pi * np.cumsum(f) / SR
    return np.sin(ph) * np.exp(-t * 1.6)


def noise_swell(rng: np.random.Generator, dur: float, lo: float, hi: float) -> np.ndarray:
    """Ruído que cresce e abre o filtro (sopro reverso / subida)."""
    t = m._t(dur)
    x = rng.standard_normal(len(t))
    out = np.zeros_like(x)
    steps = 12
    for k in range(steps):     # filtro que abre por trechos (cross-fade)
        a, b = int(len(x) * k / steps), int(len(x) * (k + 1) / steps)
        cut = lo + (hi - lo) * (k + 0.5) / steps
        out[a:b] = m.lowpass(x, cut)[a:b]
    return out * (t / dur) ** 2.2


def glide(f0: float, f1: float, dur: float) -> np.ndarray:
    t = m._t(dur)
    f = f0 * (f1 / f0) ** (t / dur)
    ph = 2 * np.pi * np.cumsum(f) / SR
    x = sum(np.sin(ph * h) / h for h in range(1, 9))
    return x * (t / dur) ** 1.5


def chord(notes, dur: float, cutoff: float, attack: float, release: float, detune: float = 7.0) -> np.ndarray:
    x = sum(m.saw(m.midi(n), dur, detune=detune, harmonics=12) for n in notes)
    return m.lowpass(x, cutoff) * m.env(dur, attack, release)


def compose(rng: np.random.Generator) -> np.ndarray:
    n = int(LENGTH * SR)
    pad, sparkle, low, hits, perc, motif, strings = (np.zeros(n) for _ in range(7))
    # ---- o Vazio
    place(pad, chord([57, 64, 71, 72, 76], 6.6, 1100, 3.0, 1.4), 0.0, 0.11)
    place(low, m.sine(m.midi(33), 6.2) * m.env(6.2, 2.5, 1.0), 0.0, 0.5)
    for at, note in ((0.8, 88), (2.2, 93), (3.6, 95), (4.6, 100), (5.2, 93)):
        place(sparkle, m.bell(m.midi(note), 3.0), at, 0.09)
    # ---- o Rift rasga
    place(hits, noise_swell(rng, 1.4, 300, 6000), 4.4, 0.35)
    place(hits, boom(3.6), 5.8, 0.9)
    tension = chord([58, 64, 70, 71], 4.9, 1800, 0.4, 1.2, detune=22)
    trem = 0.75 + 0.25 * np.sin(2 * np.pi * 7.5 * m._t(4.9))
    place(strings, tension * trem, 5.8, 0.34)
    pulse = m.sine(m.midi(34), 4.9) * (0.6 + 0.4 * np.sin(2 * np.pi * 2.0 * m._t(4.9))) * m.env(4.9, 0.2, 1.0)
    place(low, pulse, 5.8, 0.6)                              # o Rift pulsa no grave
    for k in range(14):                                      # glitch: notas esmagadas e desafinadas
        note = [82, 83, 88, 77, 89][k % 5] + rng.uniform(-0.4, 0.4)
        place(sparkle, m.crush(m.pluck(m.midi(note), 0.5, 2.0), 16, 4), 6.4 + k * 0.29, 0.11)
    # ---- close no Genynho: motivo em fá maior
    place(pad, chord([53, 57, 60, 64, 69], 3.4, 1500, 0.8, 1.2), 10.5, 0.15)
    melody = [(69, 10.7), (72, 11.0), (76, 11.3), (79, 11.6), (77, 12.1), (76, 12.4), (72, 12.7), (74, 13.0)]
    for note, at in melody:
        place(motif, m.pluck(m.midi(note), 1.6, 1.3), at, 0.2)
        place(sparkle, m.bell(m.midi(note + 12), 1.6), at, 0.035)
    place(low, m.sine(m.midi(41), 3.0) * m.env(3.0, 0.3, 0.8), 10.5, 0.4)
    # ---- mergulho: subida e caixa acelerando
    place(hits, glide(110, 880, 2.1), 13.4, 0.26)
    place(hits, noise_swell(rng, 2.1, 400, 9000), 13.4, 0.55)
    at, gap = 14.0, 0.24
    while at < 15.45:
        place(perc, m.snare(rng, 0.18), at, 0.18 + 0.25 * (at - 14.0) / 1.45)
        at += gap
        gap = max(0.05, gap * 0.82)
    # ---- impacto e Floresta Corrompida
    place(hits, boom(3.0, 90, 30), 15.5, 1.0)
    crash = m.highpass(rng.standard_normal(int(2.2 * SR)), 3000) * np.exp(-m._t(2.2) * 2.3)
    place(hits, crash, 15.5, 0.22)
    beat = 60 / 120
    k = 0
    while 15.5 + k * beat / 2 < 20.45:                       # baixo pulsante em colcheias (ré menor)
        at = 15.5 + k * beat / 2
        root = [38, 38, 41, 36][(k // 8) % 4]
        place(low, m.saw(m.midi(root), 0.22, harmonics=6) * m.env(0.22, 0.005, 0.12), at, 0.22)
        if k % 2 == 0:
            place(perc, m.kick(0.35), at, 0.55 if k % 4 == 0 else 0.3)
        if k % 4 == 2:
            place(perc, m.wood(rng, 420, 0.1), at, 0.18)
        k += 1
    dark = chord([62, 65, 69, 74], 5.0, 2200, 1.2, 0.8, detune=12)
    place(strings, dark * (0.8 + 0.2 * np.sin(2 * np.pi * 6 * m._t(5.0))), 15.5, 0.13)
    place(hits, m.kick(0.5), 18.55, 0.8)                    # pouso do Genynho
    place(hits, m.snare(rng, 0.3), 18.55, 0.35)
    # ---- título: ré maior heroico
    place(hits, boom(4.0, 80, 28), 20.5, 0.9)
    place(pad, chord([50, 57, 62, 66, 69, 74, 76], 5.5, 2600, 0.05, 3.5, detune=9), 20.5, 0.2)
    place(low, m.sine(m.midi(38), 5.0) * m.env(5.0, 0.02, 3.0), 20.5, 0.55)
    for at, note in ((20.5, 86), (20.75, 90), (21.0, 93), (21.4, 98)):
        place(sparkle, m.bell(m.midi(note), 4.0), at, 0.08)
    wet = m.reverb(sparkle + motif, rng, 3.2, 0.6)
    x = m.reverb(pad + strings, rng, 3.5, 0.4) + wet + m.lowpass(low, 600) + hits + perc
    x = x * np.clip((LENGTH - m._t(LENGTH)) / 1.5, 0, 1)    # cauda termina em silêncio
    x -= np.mean(x)
    x = np.tanh(1.3 * x / (np.max(np.abs(x)) + 1e-9)) / np.tanh(1.3)
    return x / (np.max(np.abs(x)) + 1e-9) * 10 ** (-2.0 / 20)


def write_wav(path: Path, x: np.ndarray) -> None:
    pcm = np.clip(np.round(x * 32767), -32768, 32767).astype("<i2").tobytes()
    fmt = struct.pack("<HHIIHH", 1, 1, SR, SR * 2, 2, 16)
    chunks = b"fmt " + struct.pack("<I", len(fmt)) + fmt + b"data" + struct.pack("<I", len(pcm)) + pcm
    path.write_bytes(b"RIFF" + struct.pack("<I", 4 + len(chunks)) + b"WAVE" + chunks)


def main() -> None:
    x = compose(np.random.default_rng(m.SEED + 100))
    OUT.parent.mkdir(parents=True, exist_ok=True)
    write_wav(OUT, x)
    print(f"intro.wav  {len(x) / SR:.1f} s  {OUT.stat().st_size / 1e6:.2f} MB")


if __name__ == "__main__":
    main()
