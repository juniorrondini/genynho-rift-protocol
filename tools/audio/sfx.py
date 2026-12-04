#!/usr/bin/env python3
"""Efeitos sonoros de combate sintetizados proceduralmente (Issue #16).

Saída em assets/audio/sfx/ (WAV mono 16 bits, 44,1 kHz). Sem amostras de terceiros: cada som é
montado a partir de osciladores, ruído filtrado e envelopes. Determinístico (seed fixa), então o
pipeline gera bytes idênticos a cada execução.

Paleta sonora (coerente com a ART_DIRECTION: tecnologia Genesys limpa x corrupção orgânica):
  pulse_fire    disparo do Pulso: "pew" de energia, varredura descendente brilhante
  pulse_hit     impacto do Pulso: estalo de energia + baque grave
  enemy_death   slime estourando: borbulha líquida descendente
  player_hurt   Genynho atingido: zumbido metálico curto, levemente distorcido
  dash          deslocamento: sopro de jato com varredura
  xp_pickup     coleta de fragmento de XP: "tim" cristalino curto (o jogo sobe o pitch em sequência)
  level_up      subida de nível: arpejo ascendente brilhante com cauda cintilante
  chain_zap     raio encadeado: estalos elétricos com zumbido descendente
  overload      Sobrecarga (#25): baque grave + estalo elétrico que se abre

Issue #42 (novos sons entram SEMPRE no fim de SOUNDS: a seed de cada som é SEED + índice):
  unlock        desbloqueio (talento, bênção, evolução): sino cristalino com brilho que sobe
  player_death  Genynho derrubado: motor que desliga (varredura que cai) + estalo de curto
  victory       vitória: fanfarra curta em dó maior com acorde final cintilante
  portal        portal do Rift: redemoinho de ar que sobe + zumbido de energia
  chest_open    baú: trava metálica + brilho
  boss_roar     Guardião: rugido grave (ruído formântico + subgrave)
  boss_slam     golpe do Guardião: estrondo de chão com detritos
  boss_laser    laser do Guardião: carga ascendente e zumbido
  ui_move       foco da interface: tique curto
  ui_confirm    confirmar: dois tons ascendentes
  ui_back       voltar: dois tons descendentes
"""
from __future__ import annotations

import wave
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "audio" / "sfx"
SR = 44100
SEED = 2316


def _t(dur: float) -> np.ndarray:
    return np.arange(int(SR * dur)) / SR


def _sweep(f0: float, f1: float, dur: float, curve: float = 1.0) -> np.ndarray:
    """Fase de um oscilador cuja frequência vai de f0 a f1 (curve > 1 cai mais rápido no início)."""
    t = _t(dur)
    k = (t / dur) ** (1.0 / curve)
    freq = f0 + (f1 - f0) * k
    return 2 * np.pi * np.cumsum(freq) / SR


def _env(dur: float, attack: float, decay: float) -> np.ndarray:
    """Ataque linear curto e decaimento exponencial (tempo para cair ~60 dB = decay)."""
    t = _t(dur)
    a = np.clip(t / max(attack, 1e-4), 0.0, 1.0)
    d = np.exp(-6.9 * np.clip(t - attack, 0.0, None) / decay)
    return a * d


def _onepole(x: np.ndarray, cutoff: np.ndarray | float) -> np.ndarray:
    """Passa-baixa de um polo com corte variável no tempo."""
    c = np.broadcast_to(np.asarray(cutoff, dtype=np.float64), x.shape)
    a = 1.0 - np.exp(-2 * np.pi * c / SR)
    y = np.empty_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc += a[i] * (x[i] - acc)
        y[i] = acc
    return y


def _fade_out(x: np.ndarray, ms: float = 6.0) -> np.ndarray:
    n = min(len(x), int(SR * ms / 1000))
    x[-n:] *= np.linspace(1.0, 0.0, n)
    return x


def _normalize(x: np.ndarray, peak_db: float) -> np.ndarray:
    x = x - np.mean(x)
    return x / (np.max(np.abs(x)) + 1e-9) * 10 ** (peak_db / 20)


def pulse_fire(rng: np.random.Generator) -> np.ndarray:
    dur = 0.16
    body = np.sin(_sweep(1650, 420, dur, 2.2))
    body += 0.35 * np.sin(2 * _sweep(1650, 420, dur, 2.2))            # oitava: brilho
    shimmer = np.sin(_sweep(5200, 2400, dur)) * _env(dur, 0.001, 0.03)   # "clique" de energia
    noise = _onepole(rng.standard_normal(len(body)), 6000) * _env(dur, 0.0005, 0.02)
    x = body * _env(dur, 0.002, 0.13) + 0.25 * shimmer + 0.3 * noise
    return _fade_out(_normalize(np.tanh(1.6 * x), -6.0))


def pulse_hit(rng: np.random.Generator) -> np.ndarray:
    dur = 0.2
    n = len(_t(dur))
    crack = _onepole(rng.standard_normal(n), np.linspace(9000, 1500, n)) * _env(dur, 0.0005, 0.05)
    thump = np.sin(_sweep(190, 70, dur, 1.5)) * _env(dur, 0.002, 0.16)
    ring = np.sin(_sweep(980, 760, dur)) * _env(dur, 0.001, 0.08)
    x = 0.9 * crack + 0.8 * thump + 0.22 * ring
    return _fade_out(_normalize(np.tanh(1.3 * x), -5.0))


def enemy_death(rng: np.random.Generator) -> np.ndarray:
    dur = 0.42
    t = _t(dur)
    wobble = 1.0 + 0.18 * np.sin(2 * np.pi * 23 * t)                     # borbulha
    phase = 2 * np.pi * np.cumsum((340 * np.exp(-4.5 * t) + 70) * wobble) / SR
    bloop = np.sin(phase) * _env(dur, 0.004, 0.34)
    squelch = _onepole(rng.standard_normal(len(t)), 900 * np.exp(-6 * t) + 120) * _env(dur, 0.002, 0.2)
    pops = np.zeros(len(t))
    for start in (0.0, 0.05, 0.11):                                       # três "estalos" líquidos
        i = int(start * SR)
        seg = _t(0.05)
        pops[i:i + len(seg)] += np.sin(2 * np.pi * (520 - 2400 * seg) * seg) * np.exp(-60 * seg)
    x = 0.9 * bloop + 1.6 * squelch + 0.45 * pops
    return _fade_out(_normalize(np.tanh(1.4 * x), -5.0))


def player_hurt(rng: np.random.Generator) -> np.ndarray:
    dur = 0.3
    base = _sweep(260, 150, dur, 1.4)
    buzz = np.sign(np.sin(base)) * 0.5 + np.sin(base)                    # quadrada suave: zumbido
    metal = sum(a * np.sin(f * base / 260) for f, a in ((523, 0.5), (1347, 0.35), (2210, 0.2)))
    noise = _onepole(rng.standard_normal(len(buzz)), 3000) * _env(dur, 0.0005, 0.04)
    x = (0.7 * _onepole(buzz, 2600) + 0.5 * metal) * _env(dur, 0.002, 0.26) + 0.5 * noise
    return _fade_out(_normalize(np.tanh(2.2 * x), -5.0))


def dash(rng: np.random.Generator) -> np.ndarray:
    dur = 0.26
    t = _t(dur)
    n = len(t)
    shape = np.sin(np.pi * np.clip(t / dur, 0, 1)) ** 1.5                 # sobe e desce: sopro
    cutoff = 350 + 3800 * np.sin(np.pi * t / dur) ** 3                     # abre e fecha: "fuuu"
    air = _onepole(_onepole(rng.standard_normal(n), cutoff), cutoff)       # 12 dB/oit.: varredura audível
    air = air - _onepole(air, 250)                                         # tira o grave: só "ar"
    air /= np.max(np.abs(air)) + 1e-9
    tone = np.sin(_sweep(320, 880, dur)) * 0.18
    x = (1.8 * air + tone) * shape
    return _fade_out(_normalize(x, -8.0))


def xp_pickup(rng: np.random.Generator) -> np.ndarray:
    dur = 0.16
    t = _t(dur)
    f0 = 1568.0                                                            # sol6: agudo, leve
    bell = sum(a * np.sin(2 * np.pi * f0 * m * t + p) * np.exp(-t * d)
               for m, a, d, p in ((1.0, 1.0, 26, 0.0), (2.76, 0.35, 40, 0.3), (5.4, 0.12, 60, 1.1)))
    click = _onepole(rng.standard_normal(len(t)), 6000) * np.exp(-t * 400) * 0.25
    x = bell * _env(dur, 0.001, 0.15) + click
    return _fade_out(_normalize(x, -9.0))


def level_up(rng: np.random.Generator) -> np.ndarray:
    dur = 0.9
    t = _t(dur)
    x = np.zeros(len(t))
    notes = (523.25, 659.25, 783.99, 1046.5)                               # dó maior, arpejo
    for k, f in enumerate(notes):
        start = k * 0.07
        i = int(start * SR)
        seg = _t(dur - start)
        tone = (np.sin(2 * np.pi * f * seg) + 0.4 * np.sin(2 * np.pi * 2 * f * seg)
                + 0.15 * np.sin(2 * np.pi * 3.01 * f * seg)) * np.exp(-seg * (3.2 + k * 0.4))
        x[i:i + len(seg)] += tone * (0.8 + 0.1 * k)
    shimmer = _onepole(rng.standard_normal(len(t)), 9000) - _onepole(rng.standard_normal(len(t)), 3000)
    x += 0.15 * shimmer * np.clip(t / 0.25, 0, 1) * np.exp(-t * 4)
    return _fade_out(_normalize(np.tanh(0.9 * x), -6.0), 30.0)


def chain_zap(rng: np.random.Generator) -> np.ndarray:
    dur = 0.32
    t = _t(dur)
    crackle = rng.standard_normal(len(t)) * (rng.random(len(t)) < 0.35)      # estalos esparsos
    buzz = np.sign(np.sin(2 * np.pi * _sweep(180.0, 90.0, dur))) * 0.35       # zumbido elétrico
    hiss = _onepole(rng.standard_normal(len(t)), 7000) * 0.5
    x = (_onepole(crackle, 5000) + buzz + hiss) * _env(dur, 0.002, 0.28)
    return _fade_out(_normalize(np.tanh(1.4 * x), -8.0))


def overload(rng: np.random.Generator) -> np.ndarray:
    """Sobrecarga (#25): baque grave que cai + estalo elétrico que se abre."""
    dur = 0.62
    t = _t(dur)
    n = len(t)
    thump = np.sin(_sweep(150, 38, dur, 3.0)) * _env(dur, 0.004, 0.5)
    crack = _onepole(rng.standard_normal(n), 2400 + 5200 * np.exp(-t * 9))
    crack = (crack - _onepole(crack, 600)) * _env(dur, 0.002, 0.35)
    crack /= np.max(np.abs(crack)) + 1e-9
    zap = np.sign(np.sin(_sweep(220, 1400, dur))) * _env(dur, 0.001, 0.18) * 0.12
    x = 1.3 * thump + 0.7 * crack + zap
    return _fade_out(_normalize(x, -6.0))


def _bell(f0: float, dur: float, decay: float, partials=((1.0, 1.0), (2.76, 0.32), (5.4, 0.1))) -> np.ndarray:
    t = _t(dur)
    return sum(a * np.sin(2 * np.pi * f0 * m * t) * np.exp(-t * decay * (1 + 0.6 * k))
               for k, (m, a) in enumerate(partials))


def _place(x: np.ndarray, seg: np.ndarray, at: float) -> None:
    i = int(at * SR)
    n = min(len(seg), len(x) - i)
    if n > 0:
        x[i:i + n] += seg[:n]


def unlock(rng: np.random.Generator) -> np.ndarray:
    dur = 1.0
    t = _t(dur)
    x = np.zeros(len(t))
    for k, f in enumerate((1318.5, 1975.5, 2637.0)):                       # mi6, si6, mi7: quinta aberta
        _place(x, _bell(f, dur - k * 0.06, 4.5 + k), k * 0.06)
    glow = np.sin(_sweep(440, 880, dur, 0.6)) * np.clip(t / 0.15, 0, 1) * np.exp(-t * 3.5) * 0.35
    sparkle = _onepole(rng.standard_normal(len(t)), 10000) - _onepole(rng.standard_normal(len(t)), 4000)
    sparkle *= (rng.random(len(t)) < 0.02) * np.exp(-t * 3) * 3.0          # pontinhos de brilho
    x = x * 0.7 + glow + 0.25 * sparkle
    return _fade_out(_normalize(np.tanh(0.8 * x), -6.0), 40.0)


def player_death(rng: np.random.Generator) -> np.ndarray:
    dur = 1.3
    t = _t(dur)
    n = len(t)
    motor = _sweep(420, 38, dur, 0.55)                                    # desliga devagar no fim
    hum = (np.sin(motor) + 0.45 * np.sign(np.sin(motor)) + 0.2 * np.sin(3 * motor))
    hum = _onepole(hum, 2400 * np.exp(-t * 1.6) + 120) * _env(dur, 0.005, 1.25)
    spark = _onepole(rng.standard_normal(n), 6500) * (rng.random(n) < 0.08) * np.exp(-t * 7) * 2.5
    thud = np.sin(_sweep(120, 40, dur, 2.5)) * _env(dur, 0.002, 0.35)
    x = 0.9 * hum + 0.5 * spark + 0.8 * thud
    return _fade_out(_normalize(np.tanh(1.5 * x), -5.0), 60.0)


def victory(rng: np.random.Generator) -> np.ndarray:
    dur = 2.4
    t = _t(dur)
    x = np.zeros(len(t))

    def brass(f: float, d: float) -> np.ndarray:
        tt = _t(d)
        ph = 2 * np.pi * f * tt
        tone = sum(np.sin(k * ph) / k ** 1.1 for k in range(1, 9))        # serra suave
        cut = 900 + 3500 * np.exp(-tt * 6)                                 # "metal" que abre e fecha
        return _onepole(tone, cut) * _env(d, 0.012, d * 0.9)

    melody = ((523.25, 0.0, 0.16), (659.25, 0.16, 0.16), (783.99, 0.32, 0.16), (1046.5, 0.48, 0.6))
    for f, at, d in melody:
        _place(x, brass(f, d + 0.25), at)
    for f in (261.63, 329.63, 392.0, 523.25):                              # acorde final de dó maior
        _place(x, 0.45 * brass(f, 1.7), 0.7)
    for k, f in enumerate((2093.0, 2637.0, 3136.0, 4186.0)):              # cintilância
        _place(x, 0.25 * _bell(f, 1.2, 4.0), 0.72 + k * 0.08)
    noise = _onepole(rng.standard_normal(len(t)), 8000) * np.exp(-np.abs(t - 0.72) * 14) * 0.08
    return _fade_out(_normalize(np.tanh(0.9 * (x + noise)), -5.0), 80.0)


def portal(rng: np.random.Generator) -> np.ndarray:
    dur = 1.5
    t = _t(dur)
    n = len(t)
    cutoff = 300 + 4200 * (t / dur) ** 1.6
    swirl = _onepole(_onepole(rng.standard_normal(n), cutoff), cutoff)
    swirl = swirl - _onepole(swirl, 200)
    swirl *= (1 + 0.6 * np.sin(2 * np.pi * (3 + 9 * t / dur) * t))          # redemoinho que acelera
    swirl /= np.max(np.abs(swirl)) + 1e-9
    energy = np.sin(_sweep(110, 440, dur, 0.8)) + 0.5 * np.sin(_sweep(165, 660, dur, 0.8))
    shape = np.clip(t / 0.9, 0, 1) ** 1.5 * np.exp(-np.clip(t - 1.1, 0, None) * 9)
    x = (1.4 * swirl + 0.5 * energy) * shape
    _place(x, 0.6 * _bell(1760.0, 0.4, 6.0), 1.08)                         # "entrou"
    return _fade_out(_normalize(np.tanh(1.1 * x), -6.0), 40.0)


def chest_open(rng: np.random.Generator) -> np.ndarray:
    dur = 0.9
    t = _t(dur)
    x = np.zeros(len(t))
    for at, f in ((0.0, 2400.0), (0.05, 1700.0)):                         # trava: dois cliques
        seg = _t(0.04)
        click = _onepole(rng.standard_normal(len(seg)), f) * np.exp(-seg * 160)
        _place(x, click * 1.6, at)
    creak = np.sin(_sweep(190, 260, 0.25)) * _env(0.25, 0.02, 0.22) * 0.4
    _place(x, _onepole(np.sign(creak) * np.abs(creak) ** 0.7, 1500), 0.08)
    for k, f in enumerate((1046.5, 1568.0, 2093.0)):
        _place(x, 0.4 * _bell(f, 0.7, 5.0), 0.16 + k * 0.05)
    return _fade_out(_normalize(np.tanh(1.1 * x), -6.0), 40.0)


def boss_roar(rng: np.random.Generator) -> np.ndarray:
    dur = 1.6
    t = _t(dur)
    n = len(t)
    pitch = 70 + 25 * np.sin(np.pi * t / dur) - 20 * t                     # sobe e cai
    glottal = np.sign(np.sin(2 * np.pi * np.cumsum(pitch) / SR))
    breath = rng.standard_normal(n)
    src = 0.6 * glottal + 0.8 * breath
    x = np.zeros(n)
    for f, a in ((380, 1.0), (900, 0.6), (2100, 0.25)):                    # formantes "ôô"
        band = _onepole(src, f * 1.3) - _onepole(src, f * 0.7)
        x += a * band / (np.max(np.abs(band)) + 1e-9)
    sub_bass = np.sin(2 * np.pi * np.cumsum(pitch * 0.5) / SR) * 0.8
    shape = np.clip(t / 0.18, 0, 1) * np.exp(-np.clip(t - 0.9, 0, None) * 4.5)
    x = _onepole(_onepole((x + sub_bass) * shape, 2800), 2800)          # garganta escura
    return _fade_out(_normalize(np.tanh(1.3 * x), -5.0), 60.0)


def boss_slam(rng: np.random.Generator) -> np.ndarray:
    dur = 1.1
    t = _t(dur)
    n = len(t)
    boom = np.sin(_sweep(95, 28, dur, 2.0)) * _env(dur, 0.003, 0.9)
    crack = _onepole(rng.standard_normal(n), 3500 * np.exp(-t * 12) + 300) * _env(dur, 0.001, 0.4)
    debris = np.zeros(n)
    for k in range(14):                                                    # pedrinhas caindo
        at = 0.08 + rng.random() * 0.7
        seg = _t(0.03)
        debris_seg = _onepole(rng.standard_normal(len(seg)), 1800 + rng.random() * 2500) * np.exp(-seg * 140)
        _place(debris, debris_seg * (0.6 - at * 0.5), at)
    x = 1.5 * boom + 0.9 * crack + 0.7 * debris
    return _fade_out(_normalize(np.tanh(1.8 * x), -4.0), 50.0)


def boss_laser(rng: np.random.Generator) -> np.ndarray:
    dur = 0.9
    t = _t(dur)
    n = len(t)
    charge = np.sin(_sweep(200, 1200, dur, 0.5)) * np.clip(t / 0.3, 0, 1)
    beam = np.sign(np.sin(_sweep(90, 110, dur))) * 0.4 + np.sin(_sweep(180, 220, dur))
    beam = _onepole(beam, 1800) * np.clip((t - 0.25) / 0.08, 0, 1)
    fizz = _onepole(rng.standard_normal(n), 7000) * 0.25 * np.clip((t - 0.25) / 0.08, 0, 1)
    x = (0.5 * charge + beam + fizz) * np.exp(-np.clip(t - 0.6, 0, None) * 10)
    return _fade_out(_normalize(np.tanh(1.4 * x), -7.0), 30.0)


def ui_move(rng: np.random.Generator) -> np.ndarray:
    dur = 0.05
    t = _t(dur)
    x = np.sin(2 * np.pi * 2200 * t) * np.exp(-t * 120) + 0.3 * _onepole(rng.standard_normal(len(t)), 5000) * np.exp(-t * 300)
    return _fade_out(_normalize(x, -14.0), 4.0)


def ui_confirm(rng: np.random.Generator) -> np.ndarray:
    dur = 0.18
    x = np.zeros(len(_t(dur)))
    _place(x, _bell(1318.5, 0.1, 30.0), 0.0)
    _place(x, _bell(1975.5, 0.12, 24.0), 0.055)
    x += 0.15 * _onepole(rng.standard_normal(len(x)), 6000) * np.exp(-_t(dur) * 200)
    return _fade_out(_normalize(x, -11.0), 6.0)


def ui_back(rng: np.random.Generator) -> np.ndarray:
    dur = 0.16
    x = np.zeros(len(_t(dur)))
    _place(x, _bell(1568.0, 0.09, 34.0), 0.0)
    _place(x, _bell(1046.5, 0.1, 28.0), 0.05)
    x += 0.12 * _onepole(rng.standard_normal(len(x)), 4000) * np.exp(-_t(dur) * 220)
    return _fade_out(_normalize(x, -12.0), 6.0)


SOUNDS = {
    "pulse_fire": pulse_fire,
    "pulse_hit": pulse_hit,
    "enemy_death": enemy_death,
    "player_hurt": player_hurt,
    "dash": dash,
    "xp_pickup": xp_pickup,
    "level_up": level_up,
    "chain_zap": chain_zap,
    "overload": overload,
    # Issue #42 — sempre no fim (seed = SEED + índice)
    "unlock": unlock,
    "player_death": player_death,
    "victory": victory,
    "portal": portal,
    "chest_open": chest_open,
    "boss_roar": boss_roar,
    "boss_slam": boss_slam,
    "boss_laser": boss_laser,
    "ui_move": ui_move,
    "ui_confirm": ui_confirm,
    "ui_back": ui_back,
}


def write_wav(path: Path, x: np.ndarray) -> None:
    pcm = np.clip(np.round(x * 32767), -32768, 32767).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for i, (name, fn) in enumerate(SOUNDS.items()):
        x = fn(np.random.default_rng(SEED + i))
        write_wav(OUT / f"{name}.wav", x)
        print(f"{name}.wav  {len(x) / SR * 1000:.0f} ms")


if __name__ == "__main__":
    main()
