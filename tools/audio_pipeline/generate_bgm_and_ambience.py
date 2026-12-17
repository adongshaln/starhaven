#!/usr/bin/env python3
"""
Phase 5.5 Wave 1 (Prompt F3) — Original Cozy BGM & Natural Ambience Synthesizer.

Generates 6 seamless-looping 32 kHz 16-bit stereo PCM .wav files into:
  /Users/mac/Documents/all project/模拟/assets/audio/

Tracks:
  1. bgm_town_day.wav      — F Major, 92 BPM (~20.87s), sunny Kivotos daytime cafe feel
  2. bgm_room_cozy.wav     — C Major, 76 BPM (~25.26s), warm Rhodes + music box indoor calm
  3. bgm_night_starry.wav  — Eb Major / C Minor, 66 BPM (~29.09s), dreamy starry night celesta & pad
  4. bgm_rainy_cafe.wav    — Bb Major, 72 BPM (~26.67s), mellow lo-fi jazz Rhodes cafe
  5. amb_rain_soft.wav     — 12.0s seamless soft rain bed with gentle droplets
  6. amb_breeze_soft.wav   — 14.0s seamless spring breeze with distant gentle birdsong

Run with Blender's bundled Python (numpy 2.3.4):
  "/Applications/Blender.app/Contents/Resources/5.2/python/bin/python3.13" \
    "/Users/mac/Documents/all project/模拟/tools/audio_pipeline/generate_bgm_and_ambience.py"
"""

from __future__ import annotations

import math
import os
import sys
import wave
from pathlib import Path
from typing import Dict, List, Sequence, Tuple

import numpy as np

SR: int = 32000
TWO_PI: float = 2.0 * math.pi

NOTE_BASE: Dict[str, int] = {
    "C": 0,
    "D": 2,
    "E": 4,
    "F": 5,
    "G": 7,
    "A": 9,
    "B": 11,
}


def note_to_midi(name: str) -> int:
    """Convert note name like 'C4', 'Bb3', 'F#5' to MIDI note number."""
    s = name.strip()
    letter = s[0].upper()
    idx = 1
    accidental = 0
    while idx < len(s) and s[idx] in ("#", "b"):
        accidental += 1 if s[idx] == "#" else -1
        idx += 1
    octave = int(s[idx:])
    return (octave + 1) * 12 + NOTE_BASE[letter] + accidental


def midi_to_hz(midi: float) -> float:
    return 440.0 * (2.0 ** ((midi - 69.0) / 12.0))


def note_hz(name: str) -> float:
    return midi_to_hz(note_to_midi(name))


def pan_gains(pan: float) -> Tuple[float, float]:
    """Constant-power stereo panning in [-1.0, 1.0]."""
    p = max(-1.0, min(1.0, pan))
    angle = (p + 1.0) * 0.25 * math.pi
    return math.cos(angle), math.sin(angle)


def smooth_envelope(
    n_samples: int,
    sr: int,
    attack_s: float,
    hold_s: float,
    decay_tau_s: float,
    release_s: float,
) -> np.ndarray:
    """Click-free raised-cosine attack + natural exponential decay + smooth tail fade."""
    t = np.arange(n_samples, dtype=np.float64) / sr
    env = np.exp(-np.maximum(0.0, t - attack_s) / max(decay_tau_s, 0.015))

    # Raised-cosine attack starting strictly at 0.0
    n_att = max(1, int(round(attack_s * sr)))
    if n_att < n_samples:
        att_curve = 0.5 * (1.0 - np.cos(math.pi * np.arange(n_att, dtype=np.float64) / n_att))
        env[:n_att] *= att_curve
    else:
        env *= 0.5 * (1.0 - np.cos(math.pi * np.arange(n_samples, dtype=np.float64) / max(1, n_samples)))

    # Smooth release after hold_s
    rel_start = int(round(hold_s * sr))
    if rel_start < n_samples:
        rel_t = np.arange(n_samples - rel_start, dtype=np.float64) / sr
        rel_tau = max(0.025, release_s * 0.35)
        env[rel_start:] *= np.exp(-rel_t / rel_tau)

    # Tiny fade-out over the last 12ms so buffer ends strictly at 0.0
    n_tail = min(n_samples // 4, int(round(0.012 * sr)))
    if n_tail > 1:
        tail_curve = 0.5 * (1.0 + np.cos(math.pi * np.arange(n_tail, dtype=np.float64) / (n_tail - 1)))
        env[-n_tail:] *= tail_curve

    return env


def add_stereo_wrapped(
    buf_l: np.ndarray,
    buf_r: np.ndarray,
    start_sec: float,
    sig_l: np.ndarray,
    sig_r: np.ndarray,
    sr: int = SR,
) -> None:
    """Add stereo note buffer into loop buffers with exact circular wrap-around."""
    loop_len = buf_l.shape[0]
    n = sig_l.shape[0]
    if n == 0:
        return
    start_idx = int(round(start_sec * sr)) % loop_len
    pos = 0
    while pos < n:
        idx = (start_idx + pos) % loop_len
        chunk = min(n - pos, loop_len - idx)
        buf_l[idx : idx + chunk] += sig_l[pos : pos + chunk]
        buf_r[idx : idx + chunk] += sig_r[pos : pos + chunk]
        pos += chunk


# ---------------------------------------------------------------------------
# Warm Acoustic & Electric Instruments
# ---------------------------------------------------------------------------


def synth_rhodes(
    freq: float,
    dur_s: float,
    vel: float = 0.75,
    pan: float = 0.0,
    trem_rate: float = 3.4,
    trem_depth: float = 0.13,
    brightness: float = 1.0,
    sr: int = SR,
) -> Tuple[np.ndarray, np.ndarray]:
    """Warm Rhodes / Wurlitzer electric piano with tine bell transient & gentle stereo tremolo."""
    release_s = min(1.35, max(0.45, dur_s * 0.65))
    total_s = dur_s + release_s
    n = int(round(total_s * sr))
    t = np.arange(n, dtype=np.float64) / sr

    nyq_safe = sr * 0.42
    vel_bright = (0.55 + 0.45 * vel) * brightness

    # Warm fundamental
    body = np.sin(TWO_PI * freq * t)
    # Warm 2nd harmonic
    if 2.0 * freq < nyq_safe:
        body += (0.21 * vel_bright) * np.exp(-t / 0.72) * np.sin(TWO_PI * 2.0 * freq * t + 0.08)
    # Soft 3rd harmonic
    if 3.0 * freq < nyq_safe:
        body += (0.078 * vel_bright) * np.exp(-t / 0.30) * np.sin(TWO_PI * 3.0 * freq * t + 0.2)
    # Delicate Rhodes tine bell ping (slightly inharmonic ~7x / ~4x)
    if 4.0 * freq < nyq_safe:
        body += (0.032 * vel_bright) * np.exp(-t / 0.14) * np.sin(TWO_PI * 4.0 * freq * t)
    if 6.98 * freq < nyq_safe:
        body += (0.038 * vel_bright * vel) * np.exp(-t / 0.075) * np.sin(TWO_PI * 6.98 * freq * t)
    # Soft felt keybed thump warmth
    body += (0.025 * vel) * np.exp(-t / 0.032) * np.sin(TWO_PI * max(55.0, 0.5 * freq) * t)

    decay_tau = max(1.55, dur_s * 1.55)
    env = smooth_envelope(n, sr, attack_s=0.011, hold_s=dur_s, decay_tau_s=decay_tau, release_s=release_s)
    mono = np.tanh(1.12 * body * env * vel) / 1.12

    # Gentle classic Rhodes stereo autopan tremolo
    gl, gr = pan_gains(pan)
    lfo = np.sin(TWO_PI * trem_rate * t)
    sig_l = mono * gl * (1.0 + trem_depth * lfo)
    sig_r = mono * gr * (1.0 - trem_depth * lfo)
    return sig_l, sig_r


def synth_celesta(
    freq: float,
    dur_s: float,
    vel: float = 0.70,
    pan: float = 0.0,
    music_box: bool = False,
    sr: int = SR,
) -> Tuple[np.ndarray, np.ndarray]:
    """Crystalline warm celesta / cozy music box with zero harsh aliasing."""
    release_s = min(1.55, max(0.55, dur_s * 0.9))
    total_s = dur_s + release_s
    n = int(round(total_s * sr))
    t = np.arange(n, dtype=np.float64) / sr
    nyq_safe = sr * 0.42

    sig = np.sin(TWO_PI * freq * t)
    if 2.0 * freq < nyq_safe:
        h2_amp = 0.28 if not music_box else 0.34
        sig += h2_amp * np.exp(-t / 0.48) * np.sin(TWO_PI * 2.0 * freq * t + 0.05)
    if 3.0015 * freq < nyq_safe:
        h3_amp = 0.11 if not music_box else 0.145
        sig += h3_amp * np.exp(-t / 0.22) * np.sin(TWO_PI * 3.0015 * freq * t)
    if 4.0 * freq < nyq_safe:
        sig += 0.042 * np.exp(-t / 0.10) * np.sin(TWO_PI * 4.0 * freq * t)

    attack_s = 0.0045 if music_box else 0.0065
    decay_tau = 1.05 if music_box else 1.35
    env = smooth_envelope(n, sr, attack_s=attack_s, hold_s=dur_s, decay_tau_s=decay_tau, release_s=release_s)
    mono = sig * env * vel * 0.92

    gl, gr = pan_gains(pan)
    return mono * gl, mono * gr


def synth_wood_bass(
    freq: float,
    dur_s: float,
    vel: float = 0.75,
    pan: float = -0.04,
    sr: int = SR,
) -> Tuple[np.ndarray, np.ndarray]:
    """Warm upright acoustic bass with round fundamental & gentle wood finger-pluck."""
    release_s = min(0.55, max(0.22, dur_s * 0.35))
    total_s = dur_s + release_s
    n = int(round(total_s * sr))
    t = np.arange(n, dtype=np.float64) / sr

    sig = np.sin(TWO_PI * freq * t)
    sig += 0.34 * np.exp(-t / 0.55) * np.sin(TWO_PI * 2.0 * freq * t + 0.15)
    sig += 0.10 * np.exp(-t / 0.15) * np.sin(TWO_PI * 3.0 * freq * t)
    sig += 0.03 * np.exp(-t / 0.055) * np.sin(TWO_PI * 4.0 * freq * t)

    decay_tau = max(0.95, dur_s * 1.25)
    env = smooth_envelope(n, sr, attack_s=0.015, hold_s=dur_s, decay_tau_s=decay_tau, release_s=release_s)
    mono = np.tanh(1.18 * sig * env * vel) / 1.18

    gl, gr = pan_gains(pan)
    return mono * gl, mono * gr


def synth_warm_pad(
    freq: float,
    dur_s: float,
    vel: float = 0.45,
    pan: float = 0.0,
    sr: int = SR,
) -> Tuple[np.ndarray, np.ndarray]:
    """Silky chorused warm pad for nocturnal / cozy harmonic glow."""
    release_s = 1.35
    total_s = dur_s + release_s
    n = int(round(total_s * sr))
    t = np.arange(n, dtype=np.float64) / sr
    nyq_safe = sr * 0.40

    detunes = (-5.5, 0.0, 5.5)  # cents
    voice_pans = (-0.28, 0.0, 0.28)
    sig_l = np.zeros(n, dtype=np.float64)
    sig_r = np.zeros(n, dtype=np.float64)

    for idx, (cents, vp) in enumerate(zip(detunes, voice_pans)):
        f = freq * (2.0 ** (cents / 1200.0))
        ph = idx * 1.37
        v = np.sin(TWO_PI * f * t + ph)
        if 2.0 * f < nyq_safe:
            v += 0.22 * np.sin(TWO_PI * 2.0 * f * t + ph * 0.5)
        if 3.0 * f < nyq_safe:
            v += 0.055 * np.sin(TWO_PI * 3.0 * f * t + ph * 0.7)
        gl, gr = pan_gains(max(-1.0, min(1.0, pan + vp)))
        sig_l += v * gl
        sig_r += v * gr

    # Slow breathing envelope
    att_s = min(0.85, max(0.28, dur_s * 0.35))
    env = smooth_envelope(n, sr, attack_s=att_s, hold_s=dur_s, decay_tau_s=dur_s * 2.5, release_s=release_s)
    # Subtle slow stereo drift
    drift = 0.08 * np.sin(TWO_PI * 0.22 * t)
    scale = (vel / 3.0) * env
    return sig_l * scale * (1.0 + drift), sig_r * scale * (1.0 - drift)


def synth_harp_pluck(
    freq: float,
    dur_s: float,
    vel: float = 0.55,
    pan: float = 0.0,
    sr: int = SR,
) -> Tuple[np.ndarray, np.ndarray]:
    """Gentle warm nylon/harp arpeggio pluck."""
    release_s = min(1.05, max(0.45, dur_s * 0.8))
    total_s = dur_s + release_s
    n = int(round(total_s * sr))
    t = np.arange(n, dtype=np.float64) / sr
    nyq_safe = sr * 0.42

    sig = np.sin(TWO_PI * freq * t)
    if 2.0 * freq < nyq_safe:
        sig += 0.30 * np.exp(-t / 0.38) * np.sin(TWO_PI * 2.0 * freq * t + 0.1)
    if 3.0 * freq < nyq_safe:
        sig += 0.11 * np.exp(-t / 0.16) * np.sin(TWO_PI * 3.0 * freq * t)
    if 4.0 * freq < nyq_safe:
        sig += 0.035 * np.exp(-t / 0.075) * np.sin(TWO_PI * 4.0 * freq * t)

    env = smooth_envelope(n, sr, attack_s=0.005, hold_s=dur_s, decay_tau_s=0.88, release_s=release_s)
    mono = sig * env * vel * 0.82
    gl, gr = pan_gains(pan)
    return mono * gl, mono * gr


def synth_soft_kick(vel: float = 0.30, pan: float = 0.0, sr: int = SR) -> Tuple[np.ndarray, np.ndarray]:
    """Ultra-pillowy soft lo-fi felt kick pulse."""
    n = int(round(0.18 * sr))
    t = np.arange(n, dtype=np.float64) / sr
    freq_inst = 48.0 + 44.0 * np.exp(-t / 0.028)
    phase = TWO_PI * np.cumsum(freq_inst) / sr
    env = smooth_envelope(n, sr, attack_s=0.006, hold_s=0.05, decay_tau_s=0.065, release_s=0.11)
    mono = np.sin(phase) * env * vel
    gl, gr = pan_gains(pan)
    return mono * gl, mono * gr


def synth_soft_brush(
    vel: float = 0.12,
    dur_s: float = 0.075,
    pan: float = 0.16,
    rng: np.random.Generator | None = None,
    sr: int = SR,
) -> Tuple[np.ndarray, np.ndarray]:
    """Feather-light brushed shaker / hi-hat whisper."""
    if rng is None:
        rng = np.random.default_rng(0)
    n = int(round(dur_s * sr))
    noise = rng.standard_normal(n)
    # Soft bandpass in frequency domain (3000 Hz .. 7200 Hz)
    freqs = np.fft.rfftfreq(n, d=1.0 / sr)
    spec = np.fft.rfft(noise)
    bp = np.exp(-0.5 * ((freqs - 5000.0) / 1450.0) ** 2)
    bp[freqs < 1800.0] *= 0.0
    filtered = np.fft.irfft(spec * bp, n=n)
    peak = float(np.max(np.abs(filtered))) + 1e-9
    filtered /= peak

    env = smooth_envelope(n, sr, attack_s=0.011, hold_s=dur_s * 0.25, decay_tau_s=dur_s * 0.32, release_s=dur_s * 0.65)
    mono = filtered * env * vel
    gl, gr = pan_gains(pan)
    return mono * gl, mono * gr


# ---------------------------------------------------------------------------
# Circular Stereo Reverb & Warm Mastering EQ (100% Periodic Seam-Free!)
# ---------------------------------------------------------------------------


def make_warm_stereo_ir(
    loop_len: int,
    rt60: float,
    damping_hz: float,
    seed: int,
    sr: int = SR,
) -> Tuple[np.ndarray, np.ndarray]:
    """Create a silky, frequency-damped stereo room impulse response."""
    rng = np.random.default_rng(seed)
    ir_len = min(loop_len, int(round(min(3.6, rt60 * 1.45) * sr)))
    t = np.arange(ir_len, dtype=np.float64) / sr

    ir_l = np.zeros(ir_len, dtype=np.float64)
    ir_r = np.zeros(ir_len, dtype=np.float64)

    # Subtle cozy early reflections (no metallic comb!)
    early_taps = [
        (0.017, 0.22, 0.07),
        (0.025, 0.08, 0.20),
        (0.037, 0.16, 0.11),
        (0.049, 0.09, 0.15),
        (0.063, 0.12, 0.08),
        (0.079, 0.07, 0.11),
    ]
    for delay_s, gl, gr in early_taps:
        idx = int(round(delay_s * sr))
        if idx < ir_len:
            ir_l[idx] += gl
            ir_r[idx] += gr

    # Diffuse tail: blend a warm longer low-mid tail + shorter airy tail
    # Smooth onset after pre-delay (~16ms)
    predelay_n = int(round(0.016 * sr))
    onset = np.ones(ir_len, dtype=np.float64)
    fade_in_n = int(round(0.035 * sr))
    onset[:predelay_n] = 0.0
    end_fade = min(ir_len, predelay_n + fade_in_n)
    if end_fade > predelay_n:
        onset[predelay_n:end_fade] = np.linspace(0.0, 1.0, end_fade - predelay_n)

    tau_warm = rt60 / 6.9078
    tau_air = (rt60 * 0.55) / 6.9078

    freqs = np.fft.rfftfreq(ir_len, d=1.0 / sr)
    lpf_warm = 1.0 / np.sqrt(1.0 + (freqs / (damping_hz * 0.45)) ** 4)
    lpf_air = 1.0 / np.sqrt(1.0 + (freqs / damping_hz) ** 4)
    hpf_tail = 1.0 / np.sqrt(1.0 + (110.0 / np.maximum(freqs, 1.0)) ** 4)
    hpf_tail[0] = 0.0

    for ch, target in ((0, ir_l), (1, ir_r)):
        w_noise = rng.standard_normal(ir_len)
        a_noise = rng.standard_normal(ir_len)
        w_filt = np.fft.irfft(np.fft.rfft(w_noise) * lpf_warm * hpf_tail, n=ir_len)
        a_filt = np.fft.irfft(np.fft.rfft(a_noise) * lpf_air * hpf_tail, n=ir_len)
        tail = (0.72 * w_filt * np.exp(-t / tau_warm) + 0.38 * a_filt * np.exp(-t / tau_air)) * onset
        target += tail * 0.20

    # Normalize IR wet energy cleanly
    rms_energy = math.sqrt(float(np.sum(ir_l * ir_l) + np.sum(ir_r * ir_r)) * 0.5) + 1e-9
    ir_l /= rms_energy
    ir_r /= rms_energy

    # Zero-pad to loop_len for exact circular FFT convolution
    out_l = np.zeros(loop_len, dtype=np.float64)
    out_r = np.zeros(loop_len, dtype=np.float64)
    out_l[:ir_len] = ir_l
    out_r[:ir_len] = ir_r
    return out_l, out_r


def align_seamless_phase(
    left: np.ndarray,
    right: np.ndarray,
    max_shift_samples: int,
) -> Tuple[np.ndarray, np.ndarray]:
    """
    Circularly rotate an already-periodic stereo loop by at most `max_shift_samples`
    so the sample[-1] -> sample[0] seam sits on a natural flat-slope stereo crossing.
    Zero distortion, zero amplitude dip, mathematically identical infinite loop!
    """
    n = left.shape[0]
    if max_shift_samples <= 0 or n < 8:
        return left, right
    span = min(max_shift_samples, n // 4)
    # Candidate loop-start indices near 0 (both positive and negative small shifts)
    pos_idx = np.arange(0, span + 1, dtype=np.int64)
    neg_idx = np.arange(n - span, n, dtype=np.int64)
    cand = np.concatenate([pos_idx, neg_idx])

    prev1 = (cand - 1) % n
    prev2 = (cand - 2) % n
    d1 = np.maximum(np.abs(left[cand] - left[prev1]), np.abs(right[cand] - right[prev1]))
    d2 = np.maximum(
        np.abs(left[cand] - 2.0 * left[prev1] + left[prev2]),
        np.abs(right[cand] - 2.0 * right[prev1] + right[prev2]),
    )
    score = d1 + 0.35 * d2
    best = int(cand[int(np.argmin(score))])
    if best == 0:
        return left, right
    return np.roll(left, -best), np.roll(right, -best)


def circular_master(
    buf_l: np.ndarray,
    buf_r: np.ndarray,
    wet_mix: float = 0.28,
    rt60: float = 1.8,
    reverb_damping_hz: float = 5400.0,
    master_lpf_hz: float = 7200.0,
    target_peak_dbfs: float = -3.0,
    seed: int = 100,
    sr: int = SR,
    warm_tilt: bool = True,
    max_phase_shift_samples: int = 48,
) -> Tuple[np.ndarray, np.ndarray]:
    """
    Apply circular stereo reverb + circular warm mastering EQ + gentle soft limiter
    and peak normalization. Because convolution and EQ happen circularly on `loop_len`,
    the loop boundary (sample[-1] -> sample[0]) remains mathematically seamless!
    """
    n = buf_l.shape[0]
    spec_l = np.fft.rfft(buf_l)
    spec_r = np.fft.rfft(buf_r)

    if wet_mix > 0.0:
        ir_l, ir_r = make_warm_stereo_ir(n, rt60=rt60, damping_hz=reverb_damping_hz, seed=seed, sr=sr)
        ir_spec_l = np.fft.rfft(ir_l)
        ir_spec_r = np.fft.rfft(ir_r)
        # Subtle cross-feed in reverb tail for lush envelopment
        wet_l = 0.82 * spec_l * ir_spec_l + 0.18 * spec_r * ir_spec_l
        wet_r = 0.82 * spec_r * ir_spec_r + 0.18 * spec_l * ir_spec_r
        dry = 1.0 - wet_mix * 0.35
        spec_l = dry * spec_l + wet_mix * wet_l
        spec_r = dry * spec_r + wet_mix * wet_r

    # Circular Mastering EQ (zero-phase periodic filter)
    freqs = np.fft.rfftfreq(n, d=1.0 / sr)
    # Clean sub-bass HPF at 38 Hz + DC removal
    hpf = 1.0 / np.sqrt(1.0 + (38.0 / np.maximum(freqs, 1.0)) ** 4)
    hpf[0] = 0.0
    # Cozy smooth LPF removing any harsh high-frequency sheen
    lpf = 1.0 / np.sqrt(1.0 + (freqs / master_lpf_hz) ** 4)
    eq = hpf * lpf

    if warm_tilt:
        # Gentle balanced warmth: keep low-mids cozy while letting upper melodies sing clearly
        warm_glow = 1.0 + 0.08 * np.exp(-0.5 * ((np.log2(np.maximum(freqs, 20.0) / 240.0)) / 0.85) ** 2)
        melody_air = 1.0 + 0.16 * np.exp(-0.5 * ((np.log2(np.maximum(freqs, 20.0) / 1450.0)) / 0.90) ** 2)
        harsh_dip = 1.0 - 0.08 * np.exp(-0.5 * ((np.log2(np.maximum(freqs, 20.0) / 4200.0)) / 0.65) ** 2)
        eq *= warm_glow * melody_air * harsh_dip

    out_l = np.fft.irfft(spec_l * eq, n=n)
    out_r = np.fft.irfft(spec_r * eq, n=n)

    # Gentle soft-knee warm saturation before peak normalization
    peak_pre = max(float(np.max(np.abs(out_l))), float(np.max(np.abs(out_r))), 1e-9)
    out_l /= peak_pre
    out_r /= peak_pre
    out_l = np.tanh(1.12 * out_l) / math.tanh(1.12)
    out_r = np.tanh(1.12 * out_r) / math.tanh(1.12)

    # Final exact peak normalization to target_peak_dbfs
    peak_post = max(float(np.max(np.abs(out_l))), float(np.max(np.abs(out_r))), 1e-9)
    target_linear = 10.0 ** (target_peak_dbfs / 20.0)
    gain = target_linear / peak_post
    out_l *= gain
    out_r *= gain

    return align_seamless_phase(out_l, out_r, max_shift_samples=max_phase_shift_samples)


def add_chord(
    buf_l: np.ndarray,
    buf_r: np.ndarray,
    start_sec: float,
    notes: Sequence[str],
    dur_s: float,
    vel: float,
    pan_center: float,
    strum_s: float = 0.014,
    trem_rate: float = 3.4,
    trem_depth: float = 0.13,
    brightness: float = 1.0,
) -> None:
    """Play a Rhodes chord with subtle natural hand-rolled strum stagger."""
    count = max(1, len(notes))
    for i, nname in enumerate(notes):
        frac = (i / max(1, count - 1)) - 0.5 if count > 1 else 0.0
        note_pan = max(-0.85, min(0.85, pan_center + frac * 0.28))
        note_vel = vel * (0.94 + 0.10 * (i / count))
        sl, sr_ch = synth_rhodes(
            note_hz(nname),
            dur_s=dur_s,
            vel=note_vel,
            pan=note_pan,
            trem_rate=trem_rate,
            trem_depth=trem_depth,
            brightness=brightness,
        )
        add_stereo_wrapped(buf_l, buf_r, start_sec + i * strum_s, sl, sr_ch)


# ---------------------------------------------------------------------------
# Track 1: bgm_town_day.wav — F Major, 92 BPM, 8 bars (~20.87s)
# ---------------------------------------------------------------------------


def compose_bgm_town_day() -> Tuple[np.ndarray, np.ndarray]:
    bpm = 92.0
    beat = 60.0 / bpm
    bars = 8
    total_sec = bars * 4.0 * beat  # 20.8696s
    loop_len = int(round(total_sec * SR))
    buf_l = np.zeros(loop_len, dtype=np.float64)
    buf_r = np.zeros(loop_len, dtype=np.float64)
    rng = np.random.default_rng(101)

    # 8-bar sunny F Major progression:
    # Fmaj7 | Dm7 | Bbmaj7 | C9 | Am7 | Dm9 | Gm7 | C13
    chords: List[Tuple[List[str], str, str]] = [
        (["F3", "A3", "C4", "E4"], "F2", "C3"),
        (["D3", "F3", "A3", "C4"], "D2", "A2"),
        (["Bb2", "F3", "A3", "D4"], "Bb2", "F2"),
        (["C3", "G3", "Bb3", "D4", "E4"], "C2", "G2"),
        (["A2", "E3", "G3", "C4"], "A2", "E2"),
        (["D3", "A3", "C4", "E4", "F4"], "D2", "A2"),
        (["G2", "D3", "F3", "Bb3"], "G2", "D3"),
        (["C3", "G3", "Bb3", "D4", "A4"], "C2", "G2"),
    ]

    for bar_i, (voicing, bass_root, bass_fifth) in enumerate(chords):
        bar_t = bar_i * 4.0 * beat

        # Sunny bouncy Rhodes comping: beat 0 (1.5b), beat 1.5 (1.0b), beat 2.5 (1.3b)
        add_chord(buf_l, buf_r, bar_t + 0.0 * beat, voicing, 1.55 * beat, vel=0.42, pan_center=-0.12, strum_s=0.015, trem_rate=3.8, brightness=1.10)
        add_chord(buf_l, buf_r, bar_t + 1.5 * beat, voicing[1:], 0.85 * beat, vel=0.30, pan_center=0.10, strum_s=0.010, trem_rate=3.8, brightness=1.02)
        add_chord(buf_l, buf_r, bar_t + 2.5 * beat, voicing, 1.25 * beat, vel=0.36, pan_center=-0.06, strum_s=0.014, trem_rate=3.8, brightness=1.08)

        # Gentle harp sparkling arpeggio touches
        arp_beats = [0.5, 1.0, 2.0, 3.0, 3.5]
        for k, ab in enumerate(arp_beats):
            nname = voicing[k % len(voicing)]
            # Lift an octave for sparkling sunlit air
            hz = note_hz(nname) * (2.0 if k >= 2 else 1.0)
            sl, sr_ch = synth_harp_pluck(hz, dur_s=0.75 * beat, vel=0.28, pan=-0.35 + 0.17 * k)
            add_stereo_wrapped(buf_l, buf_r, bar_t + ab * beat, sl, sr_ch)

        # Warm bouncy wood bass groove
        bass_pattern = [
            (0.0, bass_root, 1.35, 0.50),
            (1.5, bass_fifth, 0.85, 0.40),
            (2.5, bass_root, 0.90, 0.46),
            (3.5, bass_fifth, 0.45, 0.36),
        ]
        for b_off, b_note, b_dur, b_vel in bass_pattern:
            sl, sr_ch = synth_wood_bass(note_hz(b_note), dur_s=b_dur * beat, vel=b_vel, pan=-0.05)
            add_stereo_wrapped(buf_l, buf_r, bar_t + b_off * beat, sl, sr_ch)

        # Ultra-soft daytime café bounce pulse (pillow kick + feather brush)
        for k_beat, k_vel in ((0.0, 0.16), (2.5, 0.12)):
            sl, sr_ch = synth_soft_kick(vel=k_vel)
            add_stereo_wrapped(buf_l, buf_r, bar_t + k_beat * beat, sl, sr_ch)
        for s_idx in range(8):
            b_vel = 0.085 if s_idx % 2 == 0 else 0.055
            sl, sr_ch = synth_soft_brush(vel=b_vel, dur_s=0.062, pan=0.22 if s_idx % 2 == 0 else 0.12, rng=rng)
            add_stereo_wrapped(buf_l, buf_r, bar_t + s_idx * 0.5 * beat, sl, sr_ch)

    # Bright, joyful Kivotos café celesta melody (bar_beat, note, dur_beats, vel)
    melody: List[Tuple[float, str, float, float]] = [
        # Bar 1 (Fmaj7)
        (0.0, "A5", 0.75, 0.66),
        (0.75, "C6", 0.75, 0.62),
        (1.5, "D6", 1.0, 0.68),
        (2.5, "C6", 0.5, 0.58),
        (3.0, "A5", 0.85, 0.60),
        # Bar 2 (Dm7)
        (4.0, "G5", 0.5, 0.56),
        (4.5, "A5", 1.0, 0.65),
        (5.5, "F5", 1.0, 0.60),
        (6.5, "G5", 0.5, 0.55),
        (7.0, "A5", 0.85, 0.62),
        # Bar 3 (Bbmaj7)
        (8.0, "D6", 1.0, 0.70),
        (9.0, "C6", 0.5, 0.60),
        (9.5, "A5", 1.0, 0.64),
        (10.5, "Bb5", 0.5, 0.58),
        (11.0, "A5", 0.85, 0.60),
        # Bar 4 (C9)
        (12.0, "G5", 1.5, 0.66),
        (13.5, "A5", 0.5, 0.56),
        (14.0, "C6", 1.25, 0.64),
        (15.5, "D6", 0.45, 0.54),
        # Bar 5 (Am7) — uplifting second phrase!
        (16.0, "E6", 1.0, 0.70),
        (17.0, "D6", 0.5, 0.60),
        (17.5, "C6", 1.0, 0.66),
        (18.5, "A5", 0.5, 0.58),
        (19.0, "C6", 0.85, 0.64),
        # Bar 6 (Dm9)
        (20.0, "F6", 1.0, 0.70),
        (21.0, "E6", 0.5, 0.62),
        (21.5, "D6", 1.0, 0.65),
        (22.5, "C6", 0.5, 0.58),
        (23.0, "A5", 0.85, 0.60),
        # Bar 7 (Gm7)
        (24.0, "Bb5", 0.75, 0.64),
        (24.75, "C6", 0.75, 0.64),
        (25.5, "D6", 1.0, 0.68),
        (26.5, "C6", 0.5, 0.58),
        (27.0, "Bb5", 0.85, 0.58),
        # Bar 8 (C13 -> warm resolution into Fmaj7)
        (28.0, "A5", 1.0, 0.64),
        (29.0, "G5", 1.0, 0.60),
        (30.0, "C6", 1.25, 0.64),
        (31.25, "G5", 0.65, 0.52),
    ]

    for m_beat, m_note, m_dur, m_vel in melody:
        pitch_pan = max(-0.4, min(0.45, (note_to_midi(m_note) - 80) * 0.035 + 0.14))
        sl, sr_ch = synth_celesta(note_hz(m_note), dur_s=m_dur * beat, vel=m_vel, pan=pitch_pan, music_box=False)
        add_stereo_wrapped(buf_l, buf_r, m_beat * beat, sl, sr_ch)

    return circular_master(
        buf_l,
        buf_r,
        wet_mix=0.25,
        rt60=1.45,
        reverb_damping_hz=6000.0,
        master_lpf_hz=7600.0,
        target_peak_dbfs=-3.0,
        seed=201,
    )


# ---------------------------------------------------------------------------
# Track 2: bgm_room_cozy.wav — C Major, 76 BPM, 8 bars (~25.26s)
# ---------------------------------------------------------------------------


def compose_bgm_room_cozy() -> Tuple[np.ndarray, np.ndarray]:
    bpm = 76.0
    beat = 60.0 / bpm
    bars = 8
    total_sec = bars * 4.0 * beat  # 25.2632s
    loop_len = int(round(total_sec * SR))
    buf_l = np.zeros(loop_len, dtype=np.float64)
    buf_r = np.zeros(loop_len, dtype=np.float64)

    # Prompt progression: Cmaj9 -> Am7 -> Fmaj7 -> G6 -> Em7 -> Am7 -> Dm9 -> G13
    chords: List[Tuple[List[str], str, List[str]]] = [
        (["C3", "G3", "B3", "D4", "E4"], "C2", ["C4", "E4", "G4", "B4", "D5"]),
        (["A2", "E3", "G3", "C4", "E4"], "A2", ["A3", "C4", "E4", "G4", "B4"]),
        (["F2", "C3", "E3", "A3", "C4"], "F2", ["F3", "A3", "C4", "E4", "G4"]),
        (["G2", "D3", "E3", "B3", "D4"], "G2", ["G3", "B3", "D4", "E4", "A4"]),
        (["E2", "B2", "D3", "G3", "B3"], "E2", ["E3", "G3", "B3", "D4", "G4"]),
        (["A2", "E3", "G3", "C4", "E4"], "A2", ["A3", "C4", "E4", "G4", "C5"]),
        (["D3", "A3", "C4", "E4", "F4"], "D2", ["D4", "F4", "A4", "C5", "E5"]),
        (["G2", "D3", "F3", "B3", "E4"], "G2", ["G3", "B3", "D4", "E4", "F4"]),
    ]

    for bar_i, (voicing, bass_root, arp_notes) in enumerate(chords):
        bar_t = bar_i * 4.0 * beat

        # Warm slow-rolled vintage Rhodes chord on beat 0
        add_chord(
            buf_l,
            buf_r,
            bar_t,
            voicing,
            dur_s=3.4 * beat,
            vel=0.35,
            pan_center=-0.10,
            strum_s=0.032,
            trem_rate=3.1,
            trem_depth=0.15,
            brightness=0.92,
        )

        # Gentle Rhodes flowing arpeggio pearls inside the bar
        arp_steps = [0.5, 1.0, 1.5, 2.0, 2.5, 3.0, 3.5]
        arp_order = [0, 1, 2, 4, 3, 2, 1]
        for idx, (ab, ni) in enumerate(zip(arp_steps, arp_order)):
            nname = arp_notes[ni % len(arp_notes)]
            vel = 0.25 if idx in (0, 3) else 0.20
            pan = -0.22 + 0.08 * idx
            sl, sr_ch = synth_rhodes(
                note_hz(nname),
                dur_s=1.15 * beat,
                vel=vel,
                pan=pan,
                trem_rate=3.1,
                trem_depth=0.10,
                brightness=0.88,
            )
            add_stereo_wrapped(buf_l, buf_r, bar_t + ab * beat, sl, sr_ch)

        # Ultra-gentle warm sunlight Pad cushion (3 core notes)
        for pi, pnote in enumerate((voicing[0], voicing[2], voicing[-1])):
            sl, sr_ch = synth_warm_pad(note_hz(pnote), dur_s=3.75 * beat, vel=0.11, pan=(pi - 1) * 0.22)
            add_stereo_wrapped(buf_l, buf_r, bar_t, sl, sr_ch)

        # Warm grounded acoustic bass on beat 0 & soft echo on beat 2.5
        sl, sr_ch = synth_wood_bass(note_hz(bass_root), dur_s=2.4 * beat, vel=0.40, pan=-0.04)
        add_stereo_wrapped(buf_l, buf_r, bar_t, sl, sr_ch)
        sl2, sr_ch2 = synth_wood_bass(note_hz(voicing[1]), dur_s=1.25 * beat, vel=0.25, pan=0.04)
        add_stereo_wrapped(buf_l, buf_r, bar_t + 2.5 * beat, sl2, sr_ch2)

    # Tender, comforting music-box upper response melody (generous breathing space!)
    melody: List[Tuple[float, str, float, float]] = [
        # Bar 1 (Cmaj9)
        (0.5, "E5", 1.0, 0.56),
        (1.5, "G5", 1.0, 0.60),
        (2.5, "D6", 1.25, 0.62),
        # Bar 2 (Am7)
        (4.0, "C6", 1.5, 0.60),
        (5.5, "B5", 0.5, 0.50),
        (6.0, "G5", 1.5, 0.54),
        # Bar 3 (Fmaj7)
        (8.5, "A5", 1.0, 0.58),
        (9.5, "C6", 1.0, 0.62),
        (10.5, "E6", 1.25, 0.64),
        # Bar 4 (G6)
        (12.0, "D6", 2.0, 0.60),
        (14.5, "B5", 1.0, 0.50),
        # Bar 5 (Em7)
        (16.5, "G5", 1.0, 0.56),
        (17.5, "B5", 1.0, 0.60),
        (18.5, "D6", 1.25, 0.62),
        # Bar 6 (Am7)
        (20.0, "E6", 1.25, 0.64),
        (21.25, "D6", 0.75, 0.54),
        (22.0, "C6", 1.5, 0.58),
        # Bar 7 (Dm9)
        (24.5, "A5", 0.75, 0.56),
        (25.25, "C6", 0.75, 0.58),
        (26.0, "E6", 1.0, 0.60),
        (27.0, "D6", 0.85, 0.56),
        # Bar 8 (G13 -> warm soft resolve)
        (28.0, "C6", 1.25, 0.58),
        (29.25, "B5", 1.0, 0.52),
        (30.5, "G5", 1.25, 0.48),
    ]

    for m_beat, m_note, m_dur, m_vel in melody:
        pitch_pan = max(-0.35, min(0.42, (note_to_midi(m_note) - 76) * 0.03 + 0.14))
        sl, sr_ch = synth_celesta(note_hz(m_note), dur_s=m_dur * beat, vel=m_vel * 1.18, pan=pitch_pan, music_box=True)
        add_stereo_wrapped(buf_l, buf_r, m_beat * beat, sl, sr_ch)

    return circular_master(
        buf_l,
        buf_r,
        wet_mix=0.31,
        rt60=1.95,
        reverb_damping_hz=5400.0,
        master_lpf_hz=6800.0,
        target_peak_dbfs=-3.0,
        seed=202,
    )


# ---------------------------------------------------------------------------
# Track 3: bgm_night_starry.wav — Eb Major / C Minor, 66 BPM, 8 bars (~29.09s)
# ---------------------------------------------------------------------------


def compose_bgm_night_starry() -> Tuple[np.ndarray, np.ndarray]:
    bpm = 66.0
    beat = 60.0 / bpm
    bars = 8
    total_sec = bars * 4.0 * beat  # 29.0909s
    loop_len = int(round(total_sec * SR))
    buf_l = np.zeros(loop_len, dtype=np.float64)
    buf_r = np.zeros(loop_len, dtype=np.float64)

    # Dreamy nocturnal Eb Major / C Minor progression
    chords: List[Tuple[List[str], str]] = [
        (["Eb3", "Bb3", "D4", "G4"], "Eb2"),
        (["C3", "G3", "Bb3", "D4", "Eb4"], "C2"),
        (["Ab2", "Eb3", "G3", "C4"], "Ab2"),
        (["Bb2", "F3", "G3", "D4"], "Bb2"),
        (["Eb3", "Bb3", "D4", "F4", "G4"], "Eb2"),
        (["C3", "G3", "Bb3", "D4", "F4"], "C2"),
        (["F2", "C3", "Eb3", "G3", "Ab3"], "F2"),
        (["Bb2", "F3", "Ab3", "C4", "D4"], "Bb2"),
    ]

    for bar_i, (voicing, bass_root) in enumerate(chords):
        bar_t = bar_i * 4.0 * beat

        # Airy slow-swelling starry Pad
        for pi, pnote in enumerate(voicing):
            pan = -0.32 + 0.64 * (pi / max(1, len(voicing) - 1))
            sl, sr_ch = synth_warm_pad(note_hz(pnote), dur_s=3.85 * beat, vel=0.30, pan=pan)
            add_stereo_wrapped(buf_l, buf_r, bar_t, sl, sr_ch)

        # Very soft, widely-spaced Rhodes broken-chord droplets
        for ni, nname in enumerate(voicing[:4]):
            offset_b = ni * 0.75 + 0.25
            pan = -0.25 + 0.16 * ni
            sl, sr_ch = synth_rhodes(
                note_hz(nname),
                dur_s=2.0 * beat,
                vel=0.30,
                pan=pan,
                trem_rate=2.4,
                trem_depth=0.14,
                brightness=0.72,
            )
            add_stereo_wrapped(buf_l, buf_r, bar_t + offset_b * beat, sl, sr_ch)

        # Soft nocturnal sustained deep bass
        sl, sr_ch = synth_wood_bass(note_hz(bass_root), dur_s=3.5 * beat, vel=0.52, pan=0.0)
        add_stereo_wrapped(buf_l, buf_r, bar_t, sl, sr_ch)

    # Sparse, twinkling starlight celesta phrases with tranquil night air
    stars: List[Tuple[float, str, float, float, float]] = [
        # (beat, note, dur_beats, vel, pan)
        # Bar 1 (Ebmaj7)
        (0.5, "G5", 1.5, 0.56, -0.18),
        (2.0, "Bb5", 1.25, 0.54, 0.16),
        (3.25, "D6", 1.25, 0.58, 0.28),
        # Bar 2 (Cm9)
        (5.0, "Eb6", 1.75, 0.56, -0.12),
        (7.0, "D6", 1.0, 0.48, 0.20),
        # Bar 3 (Abmaj7)
        (8.5, "C6", 1.5, 0.58, -0.22),
        (10.0, "G5", 1.5, 0.52, 0.14),
        (11.5, "Bb5", 1.0, 0.48, -0.05),
        # Bar 4 (Bb6)
        (13.0, "F5", 2.0, 0.52, 0.18),
        (15.25, "G5", 0.75, 0.44, -0.15),
        # Bar 5 (Ebmaj9) — delicate starlight cascade
        (16.5, "Bb5", 1.25, 0.58, 0.22),
        (17.75, "D6", 1.25, 0.60, -0.18),
        (19.0, "F6", 1.5, 0.60, 0.30),
        # Bar 6 (Cm11)
        (20.5, "Eb6", 1.5, 0.58, -0.20),
        (22.0, "D6", 1.0, 0.52, 0.12),
        (23.0, "Bb5", 1.25, 0.50, -0.08),
        # Bar 7 (Fm9)
        (24.5, "C6", 1.5, 0.56, 0.24),
        (26.0, "Ab5", 1.25, 0.50, -0.22),
        (27.25, "G5", 1.0, 0.48, 0.10),
        # Bar 8 (Bb9sus4 -> dreamy hush)
        (28.5, "F5", 1.5, 0.50, -0.14),
        (30.25, "Bb5", 1.5, 0.46, 0.18),
    ]

    for s_beat, s_note, s_dur, s_vel, s_pan in stars:
        sl, sr_ch = synth_celesta(note_hz(s_note), dur_s=s_dur * beat, vel=s_vel, pan=s_pan, music_box=False)
        add_stereo_wrapped(buf_l, buf_r, s_beat * beat, sl, sr_ch)

    return circular_master(
        buf_l,
        buf_r,
        wet_mix=0.38,
        rt60=2.75,
        reverb_damping_hz=4800.0,
        master_lpf_hz=6600.0,
        target_peak_dbfs=-3.0,
        seed=203,
    )


# ---------------------------------------------------------------------------
# Track 4: bgm_rainy_cafe.wav — Bb Major, 72 BPM, 8 bars (~26.67s)
# ---------------------------------------------------------------------------


def compose_bgm_rainy_cafe() -> Tuple[np.ndarray, np.ndarray]:
    bpm = 72.0
    beat = 60.0 / bpm
    bars = 8
    total_sec = bars * 4.0 * beat  # 26.6667s
    loop_len = int(round(total_sec * SR))
    buf_l = np.zeros(loop_len, dtype=np.float64)
    buf_r = np.zeros(loop_len, dtype=np.float64)
    rng = np.random.default_rng(104)

    # Classic lazy jazz swing ratio (~58% on offbeat 8th)
    swing_off = 0.58

    # Bbmaj7 -> Gm9 -> Cm9 -> F13 | Dm7 -> Gm9 -> Cm9 -> F13
    chords: List[Tuple[List[str], List[Tuple[float, str, float]]]] = [
        (["Bb2", "F3", "A3", "C4", "D4"], [(0.0, "Bb2", 1.9), (2.0, "F2", 1.2), (3.3, "A2", 0.65)]),
        (["G2", "D3", "F3", "A3", "Bb3"], [(0.0, "G2", 1.9), (2.0, "D2", 1.2), (3.3, "F2", 0.65)]),
        (["C3", "G3", "Bb3", "D4", "Eb4"], [(0.0, "C2", 1.9), (2.0, "G2", 1.2), (3.3, "E2", 0.65)]),
        (["F2", "C3", "Eb3", "A3", "D4"], [(0.0, "F2", 1.9), (2.0, "C2", 1.2), (3.3, "E2", 0.65)]),
        (["D3", "A3", "C4", "E4", "F4"], [(0.0, "D2", 1.9), (2.0, "A2", 1.2), (3.3, "Ab2", 0.65)]),
        (["G2", "D3", "F3", "A3", "Bb3"], [(0.0, "G2", 1.9), (2.0, "D2", 1.2), (3.3, "F2", 0.65)]),
        (["C3", "G3", "Bb3", "D4", "Eb4"], [(0.0, "C2", 1.9), (2.0, "G2", 1.2), (3.3, "E2", 0.65)]),
        (["F2", "C3", "Eb3", "G3", "D4"], [(0.0, "F2", 1.9), (2.0, "C2", 1.2), (3.3, "A2", 0.65)]),
    ]

    for bar_i, (voicing, bass_walk) in enumerate(chords):
        bar_t = bar_i * 4.0 * beat

        # Warm mellow low-passed jazz Rhodes chords with laid-back syncopation
        add_chord(
            buf_l,
            buf_r,
            bar_t + 0.02,  # gentle behind-the-beat pocket
            voicing,
            dur_s=2.15 * beat,
            vel=0.40,
            pan_center=-0.12,
            strum_s=0.026,
            trem_rate=2.9,
            trem_depth=0.14,
            brightness=0.78,
        )
        # Lazy jazz comping hit on beat 2 + swing offbeat
        add_chord(
            buf_l,
            buf_r,
            bar_t + (2.0 + swing_off) * beat,
            voicing[1:],
            dur_s=1.25 * beat,
            vel=0.32,
            pan_center=0.10,
            strum_s=0.022,
            trem_rate=2.9,
            trem_depth=0.12,
            brightness=0.72,
        )

        # Feather-light cozy café pad glue
        sl_p, sr_p = synth_warm_pad(note_hz(voicing[2]), dur_s=3.75 * beat, vel=0.10, pan=0.0)
        add_stereo_wrapped(buf_l, buf_r, bar_t, sl_p, sr_p)

        # Warm walking upright jazz bass
        for b_off, b_note, b_dur in bass_walk:
            sl, sr_ch = synth_wood_bass(note_hz(b_note), dur_s=b_dur * beat, vel=0.48, pan=-0.06)
            add_stereo_wrapped(buf_l, buf_r, bar_t + b_off * beat, sl, sr_ch)

        # Subtle lo-fi café brush swing + pillowy felt pulse
        for k_b, k_v in ((0.0, 0.17), (2.0 + swing_off, 0.12)):
            sl, sr_ch = synth_soft_kick(vel=k_v)
            add_stereo_wrapped(buf_l, buf_r, bar_t + k_b * beat, sl, sr_ch)
        brush_times = [0.0, 1.0, 1.0 + swing_off, 2.0, 3.0, 3.0 + swing_off]
        for bi, bt in enumerate(brush_times):
            bv = 0.088 if bi in (1, 4) else 0.055
            sl, sr_ch = synth_soft_brush(vel=bv, dur_s=0.072, pan=0.24, rng=rng)
            add_stereo_wrapped(buf_l, buf_r, bar_t + bt * beat, sl, sr_ch)

    # Lazy, syncopated rainy-day jazz top bell/Rhodes phrases
    melody: List[Tuple[float, str, float, float]] = [
        # Bar 1 (Bbmaj7)
        (0.58, "D5", 0.75, 0.56),
        (1.58, "F5", 0.85, 0.58),
        (2.58, "A5", 1.25, 0.62),
        # Bar 2 (Gm9)
        (4.0, "G5", 1.25, 0.58),
        (5.58, "F5", 0.75, 0.52),
        (6.58, "D5", 1.25, 0.54),
        # Bar 3 (Cm9)
        (8.58, "Eb5", 0.75, 0.56),
        (9.58, "G5", 0.85, 0.58),
        (10.58, "Bb5", 1.15, 0.62),
        # Bar 4 (F13)
        (12.0, "A5", 1.35, 0.60),
        (13.58, "G5", 0.75, 0.52),
        (14.58, "F5", 1.15, 0.54),
        # Bar 5 (Dm7) — soulful lift
        (16.58, "A5", 0.85, 0.60),
        (17.58, "C6", 0.90, 0.62),
        (18.58, "A5", 1.15, 0.58),
        # Bar 6 (Gm9)
        (20.0, "Bb5", 1.0, 0.60),
        (21.0, "A5", 0.58, 0.54),
        (21.58, "G5", 1.25, 0.56),
        (23.0, "F5", 0.85, 0.50),
        # Bar 7 (Cm9)
        (24.58, "G5", 0.85, 0.58),
        (25.58, "Bb5", 0.85, 0.60),
        (26.58, "D6", 1.15, 0.62),
        # Bar 8 (F13 -> cozy nostalgic fall)
        (28.0, "C6", 1.0, 0.58),
        (29.0, "A5", 0.85, 0.54),
        (30.0, "G5", 0.85, 0.50),
        (31.0, "F5", 0.90, 0.48),
    ]

    for m_beat, m_note, m_dur, m_vel in melody:
        pitch_pan = max(-0.35, min(0.40, (note_to_midi(m_note) - 74) * 0.03 + 0.12))
        # Blend delicate celesta kiss with warm Rhodes top note for authentic lo-fi jazz bell
        sl_c, sr_c = synth_celesta(note_hz(m_note), dur_s=m_dur * beat, vel=m_vel * 0.72, pan=pitch_pan, music_box=False)
        sl_r, sr_r = synth_rhodes(note_hz(m_note), dur_s=m_dur * beat, vel=m_vel * 0.45, pan=pitch_pan * 0.6, trem_rate=2.9, brightness=0.80)
        add_stereo_wrapped(buf_l, buf_r, m_beat * beat + 0.015, sl_c, sr_c)
        add_stereo_wrapped(buf_l, buf_r, m_beat * beat + 0.015, sl_r, sr_r)

    return circular_master(
        buf_l,
        buf_r,
        wet_mix=0.29,
        rt60=1.70,
        reverb_damping_hz=4200.0,
        master_lpf_hz=5200.0,
        target_peak_dbfs=-3.0,
        seed=204,
    )


# ---------------------------------------------------------------------------
# Ambience 5: amb_rain_soft.wav — 12.0s seamless soft rain + gentle droplets
# ---------------------------------------------------------------------------


def periodic_shaped_noise(
    n: int,
    sr: int,
    rng: np.random.Generator,
    shape_fn,
) -> np.ndarray:
    """Synthesize strictly periodic noise of length n by shaping random phases in FFT."""
    freqs = np.fft.rfftfreq(n, d=1.0 / sr)
    mag = shape_fn(freqs)
    mag[0] = 0.0
    phases = rng.uniform(0.0, TWO_PI, size=freqs.shape[0])
    spec = mag * np.exp(1j * phases)
    if n % 2 == 0:
        spec[-1] = abs(spec[-1])
    sig = np.fft.irfft(spec, n=n)
    rms = math.sqrt(float(np.mean(sig * sig))) + 1e-9
    return sig / rms


def compose_amb_rain_soft() -> Tuple[np.ndarray, np.ndarray]:
    dur_s = 12.0
    n = int(round(dur_s * SR))
    t = np.arange(n, dtype=np.float64) / SR
    rng = np.random.default_rng(505)

    def rain_spectrum(freqs: np.ndarray) -> np.ndarray:
        f = np.maximum(freqs, 1.0)
        pink = 1.0 / np.sqrt(f)
        hpf = 1.0 / np.sqrt(1.0 + (175.0 / f) ** 4)
        lpf = 1.0 / np.sqrt(1.0 + (f / 5400.0) ** 4)
        # Soft warm rain body around 650-2400 Hz, gently rolling off harsh hiss
        mid_soft = 1.0 + 0.35 * np.exp(-0.5 * ((np.log2(f / 1100.0)) / 1.1) ** 2)
        return pink * hpf * lpf * mid_soft

    # Natural stereo rain bed: 28% shared center + 72% independent stereo L/R
    center_bed = periodic_shaped_noise(n, SR, rng, rain_spectrum)
    left_indep = periodic_shaped_noise(n, SR, rng, rain_spectrum)
    right_indep = periodic_shaped_noise(n, SR, rng, rain_spectrum)

    # Very subtle periodic rain breathing (integer harmonics of 1/dur_s -> seamless!)
    swell_l = 1.0 + 0.07 * np.sin(TWO_PI * 1.0 * t / dur_s + 0.3) + 0.04 * np.sin(TWO_PI * 2.0 * t / dur_s + 1.4)
    swell_r = 1.0 + 0.07 * np.sin(TWO_PI * 1.0 * t / dur_s + 1.1) + 0.04 * np.sin(TWO_PI * 2.0 * t / dur_s + 2.6)

    buf_l = (0.28 * center_bed + 0.72 * left_indep) * 0.42 * swell_l
    buf_r = (0.28 * center_bed + 0.72 * right_indep) * 0.42 * swell_r

    # Add ~150 soft stereo raindrop taps on leaves / windowpane (wrapped circularly!)
    num_drops = 150
    for _ in range(num_drops):
        start_s = float(rng.uniform(0.0, dur_s))
        drop_len_s = float(rng.uniform(0.014, 0.036))
        dn = max(32, int(round(drop_len_s * SR)))
        dt = np.arange(dn, dtype=np.float64) / SR
        base_f = float(rng.uniform(520.0, 2100.0))
        # Realistic tiny upward water-bubble pitch glide
        glide_f = base_f * (1.0 + 0.22 * (dt / drop_len_s))
        phase = TWO_PI * np.cumsum(glide_f) / SR
        env = smooth_envelope(dn, SR, attack_s=0.0022, hold_s=0.003, decay_tau_s=drop_len_s * 0.28, release_s=drop_len_s * 0.55)
        amp = float(rng.uniform(0.045, 0.145))
        pan = float(rng.uniform(-0.88, 0.88))
        gl, gr = pan_gains(pan)
        drop = np.sin(phase) * env * amp
        add_stereo_wrapped(buf_l, buf_r, start_s, drop * gl, drop * gr)

    return circular_master(
        buf_l,
        buf_r,
        wet_mix=0.14,
        rt60=0.85,
        reverb_damping_hz=4400.0,
        master_lpf_hz=6200.0,
        target_peak_dbfs=-3.6,
        seed=605,
        warm_tilt=False,
        max_phase_shift_samples=4800,
    )


# ---------------------------------------------------------------------------
# Ambience 6: amb_breeze_soft.wav — 14.0s spring breeze + 4 distant birds
# ---------------------------------------------------------------------------


def synth_distant_bird(
    chirps: Sequence[Tuple[float, float, float, float]],
    vel: float,
    pan: float,
    sr: int = SR,
) -> Tuple[np.ndarray, np.ndarray]:
    """
    Synthesize a soft, distant spring warbler / sparrow phrase.
    Each chirp tuple is (offset_s, f_start_hz, f_end_hz, dur_s).
    """
    total_s = max(off + dur for off, _, _, dur in chirps) + 0.05
    n = int(round(total_s * sr))
    mono = np.zeros(n, dtype=np.float64)

    for off_s, f0, f1, dur_s in chirps:
        cn = max(32, int(round(dur_s * sr)))
        ct = np.arange(cn, dtype=np.float64) / sr
        u = ct / max(dur_s, 1e-6)
        # Smooth arched glide + tiny gentle vibrato
        freq_curve = f0 + (f1 - f0) * (0.5 - 0.5 * np.cos(math.pi * u))
        freq_curve *= 1.0 + 0.012 * np.sin(TWO_PI * 26.0 * ct)
        phase = TWO_PI * np.cumsum(freq_curve) / sr
        sig = np.sin(phase) + 0.06 * np.sin(2.0 * phase)
        # Smooth bell envelope (strictly 0 at ends)
        bell = np.sin(math.pi * u) ** 1.35
        start_idx = int(round(off_s * sr))
        end_idx = min(n, start_idx + cn)
        mono[start_idx:end_idx] += sig[: end_idx - start_idx] * bell[: end_idx - start_idx] * vel

    gl, gr = pan_gains(pan)
    return mono * gl, mono * gr


def compose_amb_breeze_soft() -> Tuple[np.ndarray, np.ndarray]:
    dur_s = 14.0
    n = int(round(dur_s * SR))
    t = np.arange(n, dtype=np.float64) / SR
    rng = np.random.default_rng(506)

    # Layer 1: Gentle warm breeze (120 .. 520 Hz)
    def low_wind_spec(freqs: np.ndarray) -> np.ndarray:
        f = np.maximum(freqs, 1.0)
        brown = 1.0 / (f ** 0.85)
        hpf = 1.0 / np.sqrt(1.0 + (115.0 / f) ** 4)
        lpf = 1.0 / np.sqrt(1.0 + (f / 520.0) ** 4)
        return brown * hpf * lpf

    # Layer 2: Soft cherry-blossom / leaf rustle (850 .. 2800 Hz)
    def leaf_rustle_spec(freqs: np.ndarray) -> np.ndarray:
        f = np.maximum(freqs, 1.0)
        pink = 1.0 / np.sqrt(f)
        bp = np.exp(-0.5 * ((np.log2(f / 1650.0)) / 0.72) ** 2)
        hpf = 1.0 / np.sqrt(1.0 + (550.0 / f) ** 4)
        lpf = 1.0 / np.sqrt(1.0 + (f / 3400.0) ** 4)
        return pink * bp * hpf * lpf

    w_c = periodic_shaped_noise(n, SR, rng, low_wind_spec)
    w_l = periodic_shaped_noise(n, SR, rng, low_wind_spec)
    w_r = periodic_shaped_noise(n, SR, rng, low_wind_spec)

    leaf_l = periodic_shaped_noise(n, SR, rng, leaf_rustle_spec)
    leaf_r = periodic_shaped_noise(n, SR, rng, leaf_rustle_spec)

    # Slow, soothing periodic breeze gusts drifting across stereo field
    gust_l = 0.62 + 0.28 * np.sin(TWO_PI * 1.0 * t / dur_s + 0.2) + 0.14 * np.sin(TWO_PI * 2.0 * t / dur_s + 1.5)
    gust_r = 0.62 + 0.28 * np.sin(TWO_PI * 1.0 * t / dur_s + 1.1) + 0.14 * np.sin(TWO_PI * 2.0 * t / dur_s + 2.4)

    buf_l = (0.35 * w_c + 0.65 * w_l) * 0.42 * gust_l + leaf_l * 0.15 * (gust_l ** 1.4)
    buf_r = (0.35 * w_c + 0.65 * w_r) * 0.42 * gust_r + leaf_r * 0.15 * (gust_r ** 1.4)

    # 4 distant, sweet, restrained spring birdsong moments
    bird_events: List[Tuple[float, List[Tuple[float, float, float, float]], float, float]] = [
        # (start_sec, [(off, f0, f1, dur), ...], vel, pan)
        (1.75, [(0.0, 2350.0, 2950.0, 0.085), (0.13, 2850.0, 2450.0, 0.105)], 0.16, -0.52),
        (5.45, [(0.0, 2600.0, 3250.0, 0.075), (0.11, 3150.0, 3450.0, 0.070), (0.22, 3300.0, 2750.0, 0.115)], 0.14, 0.56),
        (9.10, [(0.0, 2200.0, 2780.0, 0.095), (0.16, 2650.0, 2980.0, 0.095)], 0.13, -0.28),
        (12.05, [(0.0, 2500.0, 3120.0, 0.080), (0.13, 3050.0, 2550.0, 0.110)], 0.15, 0.42),
    ]

    for b_start, chirps, b_vel, b_pan in bird_events:
        sl, sr_ch = synth_distant_bird(chirps, vel=b_vel, pan=b_pan)
        add_stereo_wrapped(buf_l, buf_r, b_start, sl, sr_ch)

    return circular_master(
        buf_l,
        buf_r,
        wet_mix=0.26,
        rt60=1.50,
        reverb_damping_hz=4200.0,
        master_lpf_hz=5600.0,
        target_peak_dbfs=-3.6,
        seed=606,
        warm_tilt=False,
        max_phase_shift_samples=4800,
    )


# ---------------------------------------------------------------------------
# WAV Export & Automated Quality Self-Check
# ---------------------------------------------------------------------------


def write_wav_16bit_stereo(path: Path, left: np.ndarray, right: np.ndarray, sr: int = SR) -> Dict[str, float]:
    """Write 16-bit signed PCM stereo WAV and compute quality metrics."""
    assert left.shape == right.shape and left.ndim == 1
    clipped_l = np.clip(left, -1.0, 1.0)
    clipped_r = np.clip(right, -1.0, 1.0)

    interleaved = np.empty(left.shape[0] * 2, dtype=np.int16)
    interleaved[0::2] = np.round(clipped_l * 32767.0).astype(np.int16)
    interleaved[1::2] = np.round(clipped_r * 32767.0).astype(np.int16)

    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(interleaved.tobytes())

    # Read back quantized float values to measure true on-disk PCM quality!
    q_l = interleaved[0::2].astype(np.float64) / 32768.0
    q_r = interleaved[1::2].astype(np.float64) / 32768.0
    peak_lin = max(float(np.max(np.abs(q_l))), float(np.max(np.abs(q_r))), 1e-12)
    peak_dbfs = 20.0 * math.log10(peak_lin)
    rms_lin = math.sqrt(float(np.mean(0.5 * (q_l * q_l + q_r * q_r))) + 1e-12)
    rms_dbfs = 20.0 * math.log10(rms_lin)
    seam_jump = max(abs(float(q_l[-1] - q_l[0])), abs(float(q_r[-1] - q_r[0])))
    size_kb = os.path.getsize(path) / 1024.0
    dur_s = left.shape[0] / float(sr)

    return {
        "size_kb": size_kb,
        "duration_s": dur_s,
        "sample_rate": float(sr),
        "channels": 2.0,
        "peak_dbfs": peak_dbfs,
        "rms_dbfs": rms_dbfs,
        "seam_jump": seam_jump,
        "frames": float(left.shape[0]),
    }


def main() -> int:
    project_root = Path(__file__).resolve().parents[2]
    out_dir = project_root / "assets" / "audio"
    out_dir.mkdir(parents=True, exist_ok=True)

    tracks = [
        ("bgm_town_day.wav", compose_bgm_town_day),
        ("bgm_room_cozy.wav", compose_bgm_room_cozy),
        ("bgm_night_starry.wav", compose_bgm_night_starry),
        ("bgm_rainy_cafe.wav", compose_bgm_rainy_cafe),
        ("amb_rain_soft.wav", compose_amb_rain_soft),
        ("amb_breeze_soft.wav", compose_amb_breeze_soft),
    ]

    print(f"[AUDIO_GEN] Output directory: {out_dir}")
    print(
        f"{'Filename':<22} {'Size(KB)':>9} {'Dur(s)':>8} {'SR(Hz)':>8} {'Ch':>3} "
        f"{'Peak(dBFS)':>11} {'RMS(dBFS)':>10} {'SeamJump':>10} {'Status':>8}"
    )
    print("-" * 97)

    all_ok = True
    for filename, fn in tracks:
        left, right = fn()
        out_path = out_dir / filename
        m = write_wav_16bit_stereo(out_path, left, right, sr=SR)

        peak_ok = -6.0 <= m["peak_dbfs"] <= -1.5
        seam_ok = m["seam_jump"] < 0.015
        ok = peak_ok and seam_ok
        all_ok = all_ok and ok
        status = "PASS" if ok else "FAIL"

        print(
            f"{filename:<22} {m['size_kb']:9.1f} {m['duration_s']:8.2f} {int(m['sample_rate']):8d} "
            f"{int(m['channels']):3d} {m['peak_dbfs']:11.2f} {m['rms_dbfs']:10.2f} "
            f"{m['seam_jump']:10.6f} {status:>8}"
        )

    print("-" * 97)
    if not all_ok:
        print("[AUDIO_GEN] ERROR: One or more tracks failed quality self-check!", file=sys.stderr)
        return 1

    print("[AUDIO_GEN] All 6 seamless stereo audio tracks generated and passed quality self-check.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
