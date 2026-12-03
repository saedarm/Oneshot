"""Synthesizes every placeholder sound effect for Overrun into ../sounds/*.wav.
Replace any file with a real recording of the same name and the game picks it up."""
import os, wave
import numpy as np

SR = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "sounds")
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(7)

def t(d): return np.linspace(0, d, int(SR * d), endpoint=False)
def noise(d): return rng.uniform(-1, 1, int(SR * d))
def env(d, a=0.002, decay=8.0):
    x = t(d); e = np.exp(-x * decay); n = int(SR * a)
    if n > 0: e[:n] *= np.linspace(0, 1, n)
    return e
def lowpass(x, k):
    k = max(1, int(k)); return np.convolve(x, np.ones(k) / k, mode="same")
def tone(f, d, kind="sine"):
    x = t(d); ph = 2 * np.pi * np.cumsum(np.broadcast_to(f, x.shape)) / SR
    if kind == "square": return np.sign(np.sin(ph))
    if kind == "saw": return 2 * ((ph / (2 * np.pi)) % 1) - 1
    return np.sin(ph)
def mix(*xs):
    n = max(len(x) for x in xs); o = np.zeros(n)
    for x in xs: o[:len(x)] += x
    return o
def cat(*xs): return np.concatenate(xs)
def save(name, x, gain=0.9):
    x = np.asarray(x, dtype=float); peak = np.max(np.abs(x)) or 1.0
    x = np.clip(x / peak * gain, -1, 1)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype(np.int16).tobytes())

def gunshot(d, body_f, crack, decay, lp, tail=0.0):
    n = noise(d) * env(d, 0.0005, decay)
    body = tone(np.linspace(body_f, body_f * 0.4, int(SR * d)), d) * env(d, 0.001, decay * 0.8)
    snap = noise(d) * env(d, 0.0002, crack)
    out = mix(lowpass(n, lp) * 1.0, body * 0.9, snap * 0.5)
    if tail: out = mix(out, lowpass(noise(d), lp * 3) * env(d, 0.05, 3.0) * tail)
    return out

save("pistol", gunshot(0.35, 180, 120, 18, 4))
save("smg", gunshot(0.22, 220, 150, 26, 3))
save("rifle", gunshot(0.4, 140, 110, 15, 5, 0.2))
save("lmg", gunshot(0.4, 110, 100, 14, 6, 0.25))
save("chaingun", gunshot(0.18, 90, 140, 30, 6))
save("shotgun", gunshot(0.7, 90, 60, 8, 9, 0.35))
save("sniper", gunshot(1.0, 80, 70, 6, 8, 0.5))
save("minigun", gunshot(0.12, 160, 200, 40, 3))
save("rocket", mix(lowpass(noise(0.9), 10) * env(0.9, 0.01, 3), gunshot(0.4, 70, 50, 10, 10) * 0.6))
x = t(0.5)
save("zap", mix(tone(np.linspace(1800, 300, len(x)), 0.5, "saw") * env(0.5, 0.001, 6) * 0.5, noise(0.5) * env(0.5, 0.001, 12) * 0.6))
d = 2.2
save("explosion", mix(lowpass(noise(d), 40) * env(d, 0.002, 2.2) * 1.5, tone(np.linspace(70, 25, int(SR * d)), d) * env(d, 0.002, 3.0), noise(d) * env(d, 0.0005, 25) * 0.4))
save("debris", mix(lowpass(noise(1.2), 25) * env(1.2, 0.01, 3), *[np.pad(noise(0.05) * env(0.05, 0, 60), (int(SR * o), 0)) * 0.5 for o in (0.1, 0.25, 0.4, 0.6, 0.75)]))
def click(f=2500, d=0.04): return mix(noise(d) * env(d, 0, 120), tone(f, d) * env(d, 0, 90) * 0.4)
save("reload", cat(click(1800), np.zeros(int(SR * 0.35)), click(1200, 0.06), np.zeros(int(SR * 0.25)), click(2600)))
save("empty", click(3000, 0.05))
save("switch", cat(click(1500), np.zeros(int(SR * 0.1)), click(2200)))
save("clink", click(4000, 0.08))
save("step", lowpass(noise(0.12), 18) * env(0.12, 0.005, 35))
save("throw", lowpass(noise(0.3), 6) * env(0.3, 0.08, 9))
save("swing", lowpass(noise(0.25), 4) * np.sin(np.linspace(0, np.pi, int(SR * 0.25))))
save("knife", mix(lowpass(noise(0.2), 8) * env(0.2, 0, 25), tone(np.linspace(400, 120, int(SR * 0.2)), 0.2) * env(0.2, 0, 20) * 0.6))
save("hitmarker", mix(tone(3200, 0.05) * env(0.05, 0, 70), noise(0.05) * env(0.05, 0, 150) * 0.3))
save("hurt", mix(lowpass(noise(0.3), 12) * env(0.3, 0.005, 10), tone(np.linspace(140, 70, int(SR * 0.3)), 0.3) * env(0.3, 0.005, 9)))
save("down", mix(tone(np.linspace(300, 60, int(SR * 1.5)), 1.5, "saw") * env(1.5, 0.01, 1.8) * 0.5, lowpass(noise(1.5), 30) * env(1.5, 0.01, 2.0)))
def chime(fs, step=0.09, d=0.5, kind="sine"):
    out = np.zeros(int(SR * (step * len(fs) + d)))
    for i, f in enumerate(fs):
        s = (tone(f, d, kind) * 0.7 + tone(f * 2, d) * 0.3) * env(d, 0.003, 7)
        o = int(SR * step * i); out[o:o + len(s)] += s
    return out
save("buy", chime([1046, 1318]))
save("deny", chime([220, 196], 0.12, 0.25, "square"))
save("revive", chime([523, 659, 784, 1046], 0.08))
save("levelup", chime([523, 659, 784, 1046, 1318, 1568], 0.07, 0.7))
save("upgrade", mix(chime([392, 523, 784, 1046, 1568], 0.15, 0.8, "saw") * 0.6, tone(np.linspace(60, 600, int(SR * 1.5)), 1.5, "saw") * env(1.5, 0.3, 1.5) * 0.3))
save("crate", chime([784, 988, 1175, 1568, 1175, 988, 784, 988, 1175, 1568, 1976, 1568], 0.22, 0.6))
save("bear", chime([392, 370, 349, 330, 311, 294, 277, 262], 0.25, 0.7, "square") * 0.7)
save("deploy", cat(click(1000, 0.06), np.zeros(int(SR * 0.15)), chime([880, 1320], 0.08, 0.3)))
x = t(0.12)
save("beep", tone(2200, 0.12, "square") * env(0.12, 0.002, 8) * 0.6)
def bark(d=0.22, f=380):
    x = t(d); fm = f * (1 + 0.6 * np.sin(np.pi * x / d))
    return lowpass(mix(tone(fm, d, "saw") * 0.6, noise(d) * 0.5), 4) * np.sin(np.pi * x / d) ** 0.5
save("bark", cat(bark(), np.zeros(int(SR * 0.08)), bark(0.18, 420)))
save("bite", mix(bark(0.25, 260), noise(0.25) * env(0.25, 0, 20) * 0.5))
save("yelp", tone(np.linspace(1100, 500, int(SR * 0.3)), 0.3, "saw") * env(0.3, 0.005, 6) * 0.6)
save("death", lowpass(mix(tone(np.linspace(220, 110, int(SR * 0.6)), 0.6, "saw"), noise(0.6) * 0.6), 6) * env(0.6, 0.02, 4))
# rotor loop: chopping noise at ~11 Hz, exactly 1 s so it loops cleanly
x = t(1.0)
chop = (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * 11 * x))) ** 2
save("rotor", mix(lowpass(noise(1.0), 30) * (0.35 + 0.65 * lowpass(chop, 60)), tone(55, 1.0) * 0.2))
d = 3.0
save("jet", lowpass(noise(d), 8) * np.sin(np.pi * t(d) / d) ** 2 * (0.6 + 0.4 * np.sin(2 * np.pi * 0.3 * t(d))))
x = t(2.0)
save("alarm", tone(600 + 250 * np.sign(np.sin(2 * np.pi * 2 * x)), 2.0, "square") * env(2.0, 0.01, 0.8) * 0.4)
save("jugg", mix(tone(np.linspace(55, 45, int(SR * 2.5)), 2.5, "saw") * env(2.5, 0.2, 1.2), tone(82, 2.5, "saw") * env(2.5, 0.4, 1.0) * 0.6, lowpass(noise(2.5), 50) * env(2.5, 0.05, 1.5) * 0.4))
save("wavestart", mix(tone(110, 2.0, "saw") * env(2.0, 0.05, 1.3), tone(165, 2.0, "saw") * env(2.0, 0.3, 1.3) * 0.6, tone(220, 2.0) * env(2.0, 0.6, 1.5) * 0.4))
save("waveend", chime([392, 494, 587, 784], 0.18, 0.9, "saw") * 0.8)
print("wrote", len(os.listdir(OUT)), "sounds")
