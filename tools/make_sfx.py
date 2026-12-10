# -*- coding: utf-8 -*-
"""生成落子 / 翻转 / 获胜三个短音效（16bit 单声道 WAV），写入 entry/src/main/resources/rawfile/。"""
import math
import random
import struct
import wave
from pathlib import Path

RATE = 44100
OUT = Path(__file__).resolve().parent.parent / "entry" / "src" / "main" / "resources" / "rawfile"


def write_wav(path: Path, samples: list[float]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    data = bytearray()
    for s in samples:
        v = max(-1.0, min(1.0, s))
        data += struct.pack("<h", int(v * 32767))
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(bytes(data))
    print(f"{path.name}: {len(samples) / RATE * 1000:.0f} ms, {len(data)} bytes")


def place_click() -> list[float]:
    """木质落子：一段快速衰减的低频 + 高频泛音 + 极短噪声起音。"""
    dur = 0.085
    n = int(RATE * dur)
    out = []
    for i in range(n):
        t = i / RATE
        env = math.exp(-t / 0.016)
        noise = (random.random() * 2 - 1) * math.exp(-t / 0.003) * 0.35
        body = (math.sin(2 * math.pi * 520 * t) * 0.55
                + math.sin(2 * math.pi * 1180 * t) * 0.28
                + math.sin(2 * math.pi * 240 * t) * 0.35)
        out.append((body * env + noise) * 0.55)
    return out


def flip_click() -> list[float]:
    """翻子：比落子更短、更脆。"""
    dur = 0.055
    n = int(RATE * dur)
    out = []
    for i in range(n):
        t = i / RATE
        env = math.exp(-t / 0.010)
        noise = (random.random() * 2 - 1) * math.exp(-t / 0.002) * 0.5
        body = math.sin(2 * math.pi * 1650 * t) * 0.45 + math.sin(2 * math.pi * 2600 * t) * 0.2
        out.append((body * env + noise) * 0.45)
    return out


def win_chime() -> list[float]:
    """获胜：简短三音上行。"""
    notes = [523.25, 659.25, 783.99]
    total = 0.55
    n = int(RATE * total)
    out = [0.0] * n
    for k, f in enumerate(notes):
        start = int(RATE * 0.11 * k)
        length = int(RATE * 0.30)
        for i in range(length):
            idx = start + i
            if idx >= n:
                break
            t = i / RATE
            env = math.exp(-t / 0.10) * (1 - math.exp(-t / 0.004))
            out[idx] += math.sin(2 * math.pi * f * t) * env * 0.30
    return out


if __name__ == "__main__":
    write_wav(OUT / "place.wav", place_click())
    write_wav(OUT / "flip.wav", flip_click())
    write_wav(OUT / "win.wav", win_chime())
