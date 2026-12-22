"""App icon and synthesised sound effects / music."""
import os, math, wave
import numpy as np
from PIL import Image
from .base import ROOT, rng, hexc, tiles

# icon: isometric obsidian cube with pig snout
def icon(sz, pad):
    im = Image.new("RGBA", (sz, sz), (0, 0, 0, 0)); px = im.load(); c = sz/2; r = sz*(.5-pad)
    for y in range(sz):
        for x in range(sz):
            u, v = (x+.5-c)/r, (y+.5-c)/r
            a, b = u/.866, v
            if abs(u) <= .866 and abs(v)+abs(u)*.577 <= 1.0:
                if b < -abs(a)*-.0 - 0 and b <= -abs(u)*.577+0 and True and v+abs(u)*.577 <= 0: # top
                    p = (v+1)+u*.577; q = (v+1)-u*.577; t = tiles["obsidian"]; m = 1.5; tx, ty = int(p*16) % 16, int(q*16) % 16
                elif u < 0: t = tiles["obsidian_bricks"]; m = 1.15; tx = int((u+.866)/.866*16) % 16; ty = int((v-u*-.577)*16) % 16
                else: t = tiles["obsidian_bricks"]; m = .85; tx = int(u/.866*16) % 16; ty = int((v+u*.577)*16) % 16
                col = np.clip(t[ty, tx, :3]*m+18*m, 0, 255).astype(int)
                px[x, y] = (*map(int, col), 255)
    sn = Image.fromarray(tiles["piggy_charm"], "RGBA").resize((int(r*.95),)*2, Image.NEAREST); im.alpha_composite(sn, (int(c-r*.475), int(c-r*.35)))
    return im
icon(512, .04).save(os.path.join(ROOT, "assets/icon.png")); fg = icon(432, .2); fg.save(os.path.join(ROOT, "assets/icon_fg.png"))
bg = Image.new("RGBA", (432, 432), (58, 37, 96, 255)); bg.save(os.path.join(ROOT, "assets/icon_bg.png"))

# ---------------------------------------------------------------- sounds
SR = 22050
def save(name, d, vol=.6):
    d = np.asarray(d); d = d/(np.abs(d).max()+1e-9)*vol
    with wave.open(os.path.join(ROOT, "assets/sounds", name+".wav"), "wb") as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((d*32767).astype("<i2").tobytes())
def T(s): return np.arange(int(SR*s))/SR
def lp(x, k): # one-pole low-pass
    y = np.empty_like(x); a = 0.
    for i, v in enumerate(x): a += k*(v-a); y[i] = a
    return y
for m, k, dec, tone in (("stone", .5, 28, 180), ("wood", .25, 24, 140), ("dirt", .15, 26, 70), ("grass", .6, 30, 0), ("sand", .8, 24, 0), ("snow", .35, 22, 0), ("wool", .08, 24, 60), ("glass", .95, 18, 2400)):
    for kind, l in (("step", .12), ("dig", .2)):
        for v in range(2):
            r = rng(m+kind+str(v)); t = T(l); x = lp(r.uniform(-1, 1, len(t)), k)*np.exp(-t*dec*(1 if kind == "dig" else 1.6))
            if tone: x = x/np.abs(x).max()+.5*np.sin(2*np.pi*tone*(1+v*.12)*t)*np.exp(-t*dec*1.4)
            save("%s_%s%d" % (kind, m, v), x, .5 if kind == "dig" else .22)
def sweep(f0, f1, l, dec=6, shape="sin", nz=0, vib=0):
    t = T(l); f = f0+(f1-f0)*t/l+vib*np.sin(2*np.pi*18*t); p = 2*np.pi*np.cumsum(f)/SR
    x = np.sin(p) if shape == "sin" else np.sign(np.sin(p))*.5+np.sin(p)*.5
    return (x+nz*rng(str(f0)).uniform(-1, 1, len(t)))*np.exp(-t*dec)*np.minimum(1, t*200)
save("click", sweep(900, 700, .06, 50), .3); save("pop", sweep(400, 900, .1, 22), .35); save("hurt", sweep(320, 150, .28, 9, "sq", .3), .5); save("eat", np.concatenate([sweep(200, 120, .09, 30, "sin", 1.5)]*3), .4); save("break_tool", sweep(1200, 200, .3, 10, "sq", .8), .5)
save("level", np.concatenate([sweep(f, f, .13, 8) for f in (523, 659, 784, 1047)]), .4); save("xp", sweep(1100, 1500, .12, 18), .25); save("splash", lp(rng("sp").uniform(-1, 1, int(SR*.5)), .3)*np.exp(-T(.5)*7)[:int(SR*.5)], .4); save("bow", sweep(500, 120, .2, 14, "sin", .4), .4); save("ember", sweep(260, 90, .45, 6, "sin", .9), .45)
save("door", np.concatenate([sweep(150, 260, .12, 9, "sq", .5), sweep(110, 90, .1, 25, "sin", .8)]), .35); save("chest", sweep(120, 240, .3, 7, "sq", .3), .3)
save("oink", np.concatenate([sweep(260, 170, .13, 6, "sq", .3, 30), sweep(220, 140, .16, 7, "sq", .3, 30)]), .35); save("moo", sweep(150, 105, .9, 1.8, "sq", .05, 4), .35); save("baa", sweep(330, 290, .6, 3, "sq", .05, 45), .3); save("cluck", np.concatenate([sweep(700, 500, .07, 20, "sq"), sweep(900, 600, .1, 18, "sq")]), .25)
save("hum", sweep(190, 230, .3, 5, "sq", 0, 6), .3); save("growl", sweep(95, 60, .8, 2.5, "sq", .5, 14), .45); save("hiss", lp(rng("hi").uniform(-1, 1, int(SR*.5)), .9)*np.exp(-T(.5)*5)[:int(SR*.5)], .3); save("squish", sweep(180, 420, .2, 12, "sin", .6, 40), .35); save("rumble", sweep(55, 38, 1.1, 2, "sq", .9), .5)
th = lp(rng("th").uniform(-1, 1, int(SR*2.6)), .05)*np.exp(-T(2.6)*1.6)[:int(SR*2.6)]; save("thunder", th, .8)
rn = lp(rng("rn").uniform(-1, 1, SR*3), .4); n = SR//4; w_ = np.linspace(0, 1, n); rn[:n] = rn[:n]*w_+rn[-n:]*(1-w_); save("rain", rn[:-n], .18)
def music(name, scale, bpm, seed, bars):
    r = rng(seed); beat = 60/bpm; L_ = int(SR*beat*4*bars); out = np.zeros(L_+SR*4)
    def note(f, at, l, a):
        t = T(l); x = (np.sin(2*np.pi*f*t)+.35*np.sin(4*np.pi*f*t)*np.exp(-t*2)+.12*np.sin(6*np.pi*f*t)*np.exp(-t*4))*np.exp(-t*1.4)*np.minimum(1, t*60)*a; i = int(at*SR); out[i:i+len(x)] += x[:len(out)-i]
    chords = [(0, 2, 4), (3, 5, 7), (4, 6, 8), (2, 4, 6)]
    f = lambda d: scale[d % len(scale)]*2**(d//len(scale))
    for b in range(bars):
        ch = chords[(b+int(b > bars/2)) % 4]
        for i, c in enumerate(ch): note(f(c)/2, b*4*beat+i*.04, 4, .35)
        for q in range(8):
            if r.random() < .5: note(f(int(r.choice(ch))+int(r.choice([0, 5, 5, 6]))), (b*4+q/2)*beat, 2.4, .3*r.uniform(.6, 1))
    d = .28*SR; i = int(d); out[i:] += .3*out[:-i]
    save(name, out, .4)
music("music_day", [261.6, 293.7, 329.6, 392, 440], 72, "a1", 16); music("music_night", [220, 261.6, 293.7, 329.6, 392], 56, "b2", 12)
# --------------------------------------------------- expansion effects
def bell(f, l=1.6, dec=3): t = T(l); return sum(a*np.sin(2*np.pi*f*m*t)*np.exp(-t*dec*(1+i*.6)) for i, (m, a) in enumerate(((1, 1), (2.01, .6), (2.76, .5), (5.4, .25))))
nz = lambda n, l, k: lp(rng(n).uniform(-1, 1, int(SR*l)+1), k)[:int(SR*l)]
save("bell", bell(520), .5); save("anvil", bell(1240, .7, 9)+.5*sweep(300, 180, .7, 20), .45); save("note", sweep(440, 440, .7, 5)+.3*sweep(880, 880, .7, 8), .4)
save("brew", np.sin(2*np.pi*np.cumsum(240+90*np.sin(2*np.pi*7*T(.6)))/SR)*np.exp(-T(.6)*4), .3); save("teleport", sweep(300, 1400, .5, 4, "sin", .1, 60), .4); save("explode", nz("ex", 1.2, .12)*np.exp(-T(1.2)*4)+sweep(80, 35, 1.2, 3), .8)
save("shield", sweep(420, 260, .16, 18, "sq", .6), .4); save("equip", nz("eq", .16, .5)*np.exp(-T(.16)*22), .3); save("reel", np.concatenate([sweep(900, 850, .03, 40)]*7), .25); save("boss", sweep(70, 45, 1.6, 1.2, "sq", .4, 8), .6); save("magic", bell(980, .6, 7)+sweep(700, 1600, .6, 6)*.5, .35)
save("machine", np.concatenate([sweep(140, 110, .11, 14, "sq", .4)]*3), .25); save("trade", np.concatenate([sweep(f, f, .09, 14) for f in (880, 1175)]), .3); save("howl", sweep(300, 520, 1.1, 1.6, "sin", .04, 5), .35); save("wind", nz("wd", 3.0, .04), .2); save("crackle", rng("ck").uniform(-1, 1, SR*2)*(rng("ckg").random(SR*2) > .9985)*1., .35)
