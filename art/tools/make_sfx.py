"""Generate crisp procedural WAV sound effects for Godot 4.8 How to Fish."""
import math
import os
import random
import struct
import wave

OUT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "game", "assets", "sfx"))
os.makedirs(OUT, exist_ok=True)
SR = 22050


def save_wav(name: str, samples):
    path = os.path.join(OUT, f"{name}.wav")
    with wave.open(path, "w") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        data = bytearray()
        for s in samples:
            v = max(-1.0, min(1.0, s))
            data.extend(struct.pack("<h", int(v * 32767)))
        wf.writeframes(bytes(data))
    print(f"[SFX] {name}.wav")


def gen(dur, fn):
    n = int(SR * dur)
    return [fn(i / SR, dur) for i in range(n)]


def main():
    random.seed(42)
    # Cast swoosh
    save_wav("cast", gen(0.24, lambda t, d: (math.sin(2 * math.pi * (460 - 280 * t / d) * t) * 0.4 + (random.random() * 2 - 1) * 0.25) * (1 - t / d)))
    # Water splash
    save_wav("splash", gen(0.38, lambda t, d: ((random.random() * 2 - 1) * 0.65 + math.sin(2 * math.pi * (180 - 90 * t / d) * t) * 0.25) * math.exp(-t * 6.5)))
    # Reel click
    save_wav("reel", gen(0.05, lambda t, d: math.sin(2 * math.pi * 1050 * t) * math.exp(-t * 55) * 0.5))
    # Bite alert ding-ding
    save_wav("bite", gen(0.26, lambda t, d: (math.sin(2 * math.pi * (680 if t < 0.12 else 1040) * t)) * math.exp(-(t if t < 0.12 else t - 0.12) * 14) * 0.6))
    # Pistol
    save_wav("pistol", gen(0.16, lambda t, d: ((random.random() * 2 - 1) * 0.8 + math.sin(2 * math.pi * (170 - 110 * t / d) * t) * 0.5) * math.exp(-t * 20)))
    # Shotgun
    save_wav("shotgun", gen(0.32, lambda t, d: ((random.random() * 2 - 1) * 0.95 + math.sin(2 * math.pi * (110 - 60 * t / d) * t) * 0.65) * math.exp(-t * 9.5)))
    # Sniper
    save_wav("sniper", gen(0.36, lambda t, d: ((random.random() * 2 - 1) * 0.9 + math.sin(2 * math.pi * (240 - 160 * t / d) * t) * 0.55) * math.exp(-t * 8.5)))
    # Melee
    save_wav("melee", gen(0.11, lambda t, d: ((random.random() * 2 - 1) * 0.5 + math.sin(2 * math.pi * 160 * t) * 0.4) * math.exp(-t * 28)))
    # Explosion
    save_wav("explosion", gen(0.75, lambda t, d: ((random.random() * 2 - 1) * 0.95 + math.sin(2 * math.pi * (85 - 50 * t / d) * t) * 0.7) * math.exp(-t * 4.2)))
    # Cash register
    save_wav("cash", gen(0.30, lambda t, d: (math.sin(2 * math.pi * (987 if t < 0.11 else 1480) * t) * 0.6) * math.exp(-(t if t < 0.11 else t - 0.11) * 11)))
    # Eat crunch
    save_wav("eat", gen(0.24, lambda t, d: (random.random() * 2 - 1) * 0.55 * (1.0 if (t < 0.08 or (0.12 < t < 0.20)) else 0.1)))
    # Hitmarker tick
    save_wav("hit", gen(0.06, lambda t, d: math.sin(2 * math.pi * 1650 * t) * math.exp(-t * 50) * 0.6))
    # Boss roar
    save_wav("boss_roar", gen(0.85, lambda t, d: (math.sin(2 * math.pi * (115 - 55 * t / d) * t) * 0.65 + (random.random() * 2 - 1) * 0.45) * math.exp(-t * 2.5)))


if __name__ == "__main__":
    main()
