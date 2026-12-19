#!/usr/bin/env python3
"""Synthesize the instrument and SFX samples, BRR-encode them and write the
SPC700 pitch tables. Outputs are committed; run only when changing sounds.

  python3 tools/make_audio.py   -> assets/audio/*.brr, Audio/gen_tables.inc
"""
import os
import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
OUT = os.path.join(ROOT, 'assets', 'audio')
os.makedirs(OUT, exist_ok=True)
rng = np.random.RandomState(1993)
TAU = 2 * np.pi


# ------------------------------------------------------------------ BRR
def clamp16(v):
    return max(-32768, min(32767, v))


def predict(f, p1, p2):
    if f == 0:
        return 0
    if f == 1:
        return p1 + ((-p1) >> 4)
    if f == 2:
        return (p1 << 1) + ((-((p1 << 1) + p1)) >> 5) - p2 + (p2 >> 4)
    return (p1 << 1) + ((-(p1 + (p1 << 2) + (p1 << 3))) >> 6) - p2 + (((p2 << 1) + p2) >> 4)


def brr_encode(pcm, loop_start=None):
    """pcm: int array (multiple of 16 samples). loop_start: sample index (block aligned) or None."""
    pcm = [int(v) for v in pcm]
    assert len(pcm) % 16 == 0
    out = bytearray()
    p1 = p2 = 0
    nblocks = len(pcm) // 16
    for b in range(nblocks):
        blk = pcm[b * 16:b * 16 + 16]
        force0 = loop_start is not None and b * 16 == loop_start
        best = None
        for f in ((0,) if (b == 0 or force0) else (0, 1, 2, 3)):
            for shift in range(13):
                q1, q2, err, nib = p1, p2, 0, []
                for s in blk:
                    pr = predict(f, q1, q2)
                    # (n << shift) >> 1 approximates the residual
                    n = int(round((s - pr) * 2 / (1 << shift))) if shift else int(round((s - pr) * 2))
                    n = max(-8, min(7, n))
                    v = clamp16(((n << shift) >> 1) + pr)
                    v = ((v << 1) & 0xFFFF)
                    v = v - 0x10000 if v & 0x8000 else v
                    v >>= 1
                    err += (s - v) ** 2
                    nib.append(n & 15)
                    q2, q1 = q1, v
                    if best is not None and err >= best[0]:
                        break
                if best is None or err < best[0]:
                    best = (err, f, shift, nib, q1, q2)
        _, f, shift, nib, p1, p2 = best
        hdr = (shift << 4) | (f << 2)
        if b == nblocks - 1:                     # end block: end flag (+ loop flag)
            hdr |= 1 | (2 if loop_start is not None else 0)
        out.append(hdr)
        for i in range(0, 16, 2):
            out.append((nib[i] << 4) | nib[i + 1])
    return bytes(out)


def save(name, sig, loop_start=None, gain=0.9):
    sig = np.asarray(sig, float)
    n = (len(sig) + 15) // 16 * 16
    sig = np.pad(sig, (0, n - len(sig)))
    peak = np.max(np.abs(sig)) or 1
    pcm = np.round(sig / peak * gain * 15000).astype(int)
    data = brr_encode(pcm, loop_start)
    with open(os.path.join(OUT, name + '.brr'), 'wb') as f:
        f.write(data)
    return len(data)


def env(n, attack, decay, sr):
    t = np.arange(n) / sr
    a = np.minimum(1, t / max(attack, 1e-6))
    return a * np.exp(-t / decay)


def lowpass(x, k):
    y = np.zeros_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc += k * (v - acc)
        y[i] = acc
    return y


def highpass(x, k):
    return x - lowpass(x, k)


sizes = {}

# ------------------------------------------------------------------ instruments (32 kHz)
# Electric piano: 64-sample cycle -> 500 Hz at pitch $1000. Tine attack, mellow loop.
CYC = 64
att_cycles = 24
t = np.arange(CYC * att_cycles) / CYC                      # in cycles
ep_att = (np.sin(TAU * t) + 0.55 * np.exp(-t / 3) * np.sin(TAU * 2 * t) +
          0.35 * np.exp(-t / 1.5) * np.sin(TAU * 3 * t) + 0.25 * np.exp(-t / 0.6) * np.sin(TAU * 7 * t) +
          0.12 * np.sin(TAU * 2 * t))
tl = np.arange(CYC) / CYC
ep_loop = np.sin(TAU * tl) + 0.12 * np.sin(TAU * 2 * tl)
ep = np.tanh(np.concatenate([ep_att, ep_loop]) * 0.9)
sizes['ep'] = save('ep', ep, loop_start=CYC * att_cycles, gain=0.85)

# Bass: 128-sample cycle -> 250 Hz at $1000 (plays an octave below the EP table).
# Synth bass: saw + square, low-passed, with a plucky bright attack.
CYB = 128
def bandsaw(t, n, roll=1.0):
    return sum(np.sin(TAU * k * t) / k ** roll for k in range(1, n + 1))
t = np.arange(CYB * 6) / CYB
bright = np.exp(-t / 1.5)
bass_att = (bandsaw(t, 12) * (0.35 + 0.65 * bright) + 0.6 * np.sin(TAU * t) +
            0.25 * bright * np.sign(np.sin(TAU * t)))
tl = np.arange(CYB) / CYB
bass_loop = bandsaw(tl, 12) * 0.35 + 0.6 * np.sin(TAU * tl)
bass = np.tanh(np.concatenate([bass_att, bass_loop]) * 1.1)
sizes['bass'] = save('bass', bass, loop_start=CYB * 6, gain=0.9)

# Saw lead / stab: 64-sample cycle (same tuning as the EP), slightly detuned
# second partial set baked into the attack, band-limited loop.
t = np.arange(CYC * 16) / CYC
saw_att = bandsaw(t, 14, 1.0) * (1 + 0.5 * np.exp(-t / 2)) + 0.3 * np.sin(TAU * 2.005 * t) * np.exp(-t / 4)
tl = np.arange(CYC) / CYC
saw_loop = bandsaw(tl, 14, 1.0)
sizes['saw'] = save('saw', np.tanh(np.concatenate([saw_att, saw_loop]) * 0.7), loop_start=CYC * 16, gain=0.8)

# Engine: one 512-sample loop = two firing pulses (62.5 Hz at $1000, 32 kHz).
# Each pulse is a damped low resonance plus a little exhaust noise.
CYE = 512
te = np.arange(CYE)
eng = np.zeros(CYE)
for k, amp in ((0, 1.0), (CYE // 2, 0.8)):
    tt = (te - k) % CYE
    eng += amp * np.exp(-tt / 70) * np.sin(TAU * tt / 95)
    eng += 0.35 * amp * np.exp(-tt / 25) * np.sin(TAU * tt / 31)
noise = lowpass(rng.randn(CYE * 3), 0.25)[CYE * 2:]
eng += 0.25 * noise
eng = lowpass(np.tile(eng, 3), 0.3)[CYE:CYE * 2]
eng -= eng.mean()
sizes['engine'] = save('engine', np.tanh(eng * 1.5), loop_start=0, gain=0.9)

# Hat (32 kHz, played at $1000)
n = int(0.06 * 32000)
hat = highpass(rng.randn(n), 0.35) * env(n, 0.0005, 0.014, 32000)
sizes['hat'] = save('hat', hat, gain=0.7)

# ------------------------------------------------------------------ drums + SFX (16 kHz, played at $0800)
SR = 16000


def tone_sweep(dur, f0, f1, tau):
    n = int(dur * SR)
    tt = np.arange(n) / SR
    f = f1 + (f0 - f1) * np.exp(-tt / tau)
    return np.sin(TAU * np.cumsum(f) / SR), tt


k, tt = tone_sweep(0.32, 150, 46, 0.035)
kick = k * np.exp(-tt / 0.22) + 0.4 * rng.randn(len(tt)) * np.exp(-tt / 0.004)
sizes['kick'] = save('kick', np.tanh(kick * 1.4), gain=0.95)

n = int(0.2 * SR)
tt = np.arange(n) / SR
snare = (lowpass(rng.randn(n), 0.45) * np.exp(-tt / 0.07) +
         0.6 * np.sin(TAU * 185 * tt) * np.exp(-tt / 0.05))
sizes['snare'] = save('snare', snare, gain=0.85)

# hit: thud + crunch
n = int(0.24 * SR)
tt = np.arange(n) / SR
hit = (np.sin(TAU * np.cumsum(90 * np.exp(-tt / 0.08) + 45) / SR) * np.exp(-tt / 0.09) +
       0.8 * highpass(rng.randn(n), 0.2) * np.exp(-tt / 0.05))
sizes['hit'] = save('sfx_hit', np.tanh(hit * 1.5), gain=0.95)

# clank (block): inharmonic metal
n = int(0.3 * SR)
tt = np.arange(n) / SR
clank = sum(a * np.sin(TAU * f * tt) * np.exp(-tt / d) for f, a, d in
            ((523, 1, 0.12), (1187, 0.7, 0.08), (1733, 0.5, 0.06), (2391, 0.35, 0.05)))
clank += 0.5 * rng.randn(n) * np.exp(-tt / 0.008)
sizes['clank'] = save('sfx_clank', clank, gain=0.9)

# whoosh (fireball): swept band noise + rumble
n = int(0.45 * SR)
tt = np.arange(n) / SR
noise = rng.randn(n)
sweep = np.zeros(n)
acc1 = acc2 = 0.0
for i in range(n):
    kk = 0.05 + 0.4 * (i / n)
    acc1 += kk * (noise[i] - acc1)
    acc2 += kk * (acc1 - acc2)
    sweep[i] = acc1 - acc2
whoosh = sweep * np.sin(np.pi * tt / tt[-1]) ** 0.6 * 3 + 0.4 * np.sin(TAU * 70 * tt) * np.exp(-tt / 0.2)
sizes['whoosh'] = save('sfx_whoosh', whoosh, gain=0.9)

# crash (KO)
n = int(0.55 * SR)
tt = np.arange(n) / SR
crash = (lowpass(rng.randn(n), 0.5) * np.exp(-tt / 0.25) + 0.5 * highpass(rng.randn(n), 0.6) * np.exp(-tt / 0.12) +
         0.7 * np.sin(TAU * np.cumsum(70 * np.exp(-tt / 0.1) + 38) / SR) * np.exp(-tt / 0.2))
sizes['crash'] = save('sfx_crash', np.tanh(crash * 1.3), gain=0.95)

# blip (menu)
n = int(0.09 * SR)
tt = np.arange(n) / SR
f = np.where(tt < 0.04, 880, 1320)
blip = np.sign(np.sin(TAU * np.cumsum(f) / SR)) * np.exp(-tt / 0.05) * 0.6
sizes['blip'] = save('sfx_blip', blip, gain=0.6)

# jump: hydraulic hiss + chirp
n = int(0.16 * SR)
tt = np.arange(n) / SR
jump = (np.sin(TAU * np.cumsum(200 + 2600 * tt) / SR) * np.exp(-tt / 0.08) +
        0.4 * highpass(rng.randn(n), 0.5) * np.exp(-tt / 0.05))
sizes['jump'] = save('sfx_jump', jump, gain=0.8)

# tyre chirp (diegetic hat): short squeal
n = int(0.11 * SR)
tt = np.arange(n) / SR
f = 1750 + 180 * np.sin(TAU * 31 * tt)
chirp = (np.sin(TAU * np.cumsum(f) / SR) * 0.8 + 0.4 * highpass(rng.randn(n), 0.4)) * \
    np.minimum(1, tt / 0.008) * np.exp(-tt / 0.05)
sizes['chirp'] = save('chirp', chirp, gain=0.8)

# turbo blow-off (diegetic open hat): noise burst with flutter
n = int(0.32 * SR)
tt = np.arange(n) / SR
flutter = 0.55 + 0.45 * np.sign(np.sin(TAU * (34 - 30 * tt) * tt * 2))
turbo = highpass(lowpass(rng.randn(n), 0.55), 0.08) * np.exp(-tt / 0.11) * flutter * np.minimum(1, tt / 0.01)
sizes['turbo'] = save('turbo', turbo, gain=0.8)

# door slam (diegetic snare): body thud + latch click + rattle
n = int(0.22 * SR)
tt = np.arange(n) / SR
door = (np.sin(TAU * np.cumsum(120 * np.exp(-tt / 0.03) + 70) / SR) * np.exp(-tt / 0.06) +
        0.9 * highpass(rng.randn(n), 0.5) * np.exp(-tt / 0.012) +
        0.3 * np.sin(TAU * 410 * tt) * np.exp(-tt / 0.05) +
        0.25 * lowpass(rng.randn(n), 0.3) * np.exp(-((tt - 0.04) / 0.03) ** 2))
sizes['door'] = save('door', np.tanh(door * 1.3), gain=0.9)

print('BRR sizes:', sizes, 'total', sum(sizes.values()))

# ------------------------------------------------------------------ pitch table (EP: 500 Hz at $1000)
lo, hi = [], []
for midi in range(24, 96):
    f = 440.0 * 2 ** ((midi - 69) / 12)
    p = min(0x3FFF, round(4096 * f / 500.0))
    lo.append(p & 0xFF)
    hi.append(p >> 8)
with open(os.path.join(ROOT, 'Audio', 'gen_tables.inc'), 'w') as fo:
    fo.write('; generated by tools/make_audio.py - do not edit\n')
    fo.write('; pitch for MIDI notes 24..95 (index = note - 24), EP sample at 500 Hz\n')
    fo.write('PitchLo: .byte ' + ', '.join(f'${v:02x}' for v in lo) + '\n')
    fo.write('PitchHi: .byte ' + ', '.join(f'${v:02x}' for v in hi) + '\n')
