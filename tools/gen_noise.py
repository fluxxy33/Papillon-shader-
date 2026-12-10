#!/usr/bin/env python3
"""Generate the 3D noise textures used by the volumetric clouds.

Outputs (raw, read by Iris through customTexture in shaders.properties):
  shaders/textures/cloud_shape.dat   64^3 RGBA8
      R = Perlin-Worley (base shape)
      G, B, A = Worley FBM at frequencies 4, 8, 16 (erosion of the base shape)
  shaders/textures/cloud_weather.png 256^2 RGBA8
      R = coverage, G = cloud type, B = high cloud layer amount
  shaders/textures/cloud_detail.dat  32^3 RGBA8
      R, G, B = Worley FBM at frequencies 2, 4, 8 (fine edges), A = 1

All textures tile seamlessly on the three axes.
Usage: python3 tools/gen_noise.py
"""
import os
import numpy as np

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "shaders", "textures")
RNG = np.random.default_rng(1337)


def grid(n):
    c = (np.arange(n) + 0.5) / n
    return np.stack(np.meshgrid(c, c, c, indexing="ij"), -1)  # [n,n,n,3] in [0,1)


def worley(p, freq):
    """Tileable inverted Worley noise in [0,1] (1 at feature points)."""
    pts = RNG.random((freq, freq, freq, 3))
    q = p * freq
    cell = np.floor(q).astype(int)
    f = q - cell
    best = np.full(p.shape[:-1], 9.0)
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for dz in (-1, 0, 1):
                o = np.array([dx, dy, dz])
                c = (cell + o) % freq
                fp = pts[c[..., 0], c[..., 1], c[..., 2]] + o
                d = np.sum((fp - f) ** 2, -1)
                best = np.minimum(best, d)
    return 1.0 - np.clip(np.sqrt(best), 0.0, 1.0)


def perlin(p, freq):
    """Tileable 3D gradient noise, roughly in [-1,1]."""
    g = RNG.normal(size=(freq, freq, freq, 3))
    g /= np.linalg.norm(g, axis=-1, keepdims=True)
    q = p * freq
    i0 = np.floor(q).astype(int)
    f = q - i0
    u = f * f * f * (f * (f * 6 - 15) + 10)
    res = 0.0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                o = np.array([dx, dy, dz])
                c = (i0 + o) % freq
                gv = g[c[..., 0], c[..., 1], c[..., 2]]
                d = np.sum(gv * (f - o), -1)
                w = (u[..., 0] if dx else 1 - u[..., 0]) * (u[..., 1] if dy else 1 - u[..., 1]) * (u[..., 2] if dz else 1 - u[..., 2])
                res = res + w * d
    return res


def perlin2(n, freq):
    """Tileable 2D gradient noise on an n x n grid, roughly in [-1,1]."""
    ang = RNG.random((freq, freq)) * 2 * np.pi
    g = np.stack([np.cos(ang), np.sin(ang)], -1)
    c = (np.arange(n) + 0.5) / n * freq
    x, y = np.meshgrid(c, c, indexing="xy")
    q = np.stack([x, y], -1)
    i0 = np.floor(q).astype(int)
    f = q - i0
    u = f * f * f * (f * (f * 6 - 15) + 10)
    res = 0.0
    for dx in (0, 1):
        for dy in (0, 1):
            o = np.array([dx, dy])
            cc = (i0 + o) % freq
            gv = g[cc[..., 0], cc[..., 1]]
            d = np.sum(gv * (f - o), -1)
            w = (u[..., 0] if dx else 1 - u[..., 0]) * (u[..., 1] if dy else 1 - u[..., 1])
            res = res + w * d
    return res


def fbm2(n, freq, octaves=4):
    a, s, tot = 1.0, 0.0, 0.0
    for o in range(octaves):
        s = s + perlin2(n, freq * (2 ** o)) * a
        tot += a
        a *= 0.5
    return s / tot


def fbm(fn, p, freq, octaves=3):
    a, s, tot = 1.0, 0.0, 0.0
    for o in range(octaves):
        s = s + fn(p, freq * (2 ** o)) * a
        tot += a
        a *= 0.5
    return s / tot


def remap(v, lo, hi, nlo, nhi):
    return nlo + (v - lo) * (nhi - nlo) / (hi - lo)


def to8(v):
    return (np.clip(v, 0, 1) * 255 + 0.5).astype(np.uint8)


def norm(v):
    return (v - v.min()) / (v.max() - v.min())


def main():
    os.makedirs(OUT, exist_ok=True)
    n = 64
    p = grid(n)
    pn = norm(fbm(perlin, p, 4, 4))
    w = fbm(worley, p, 4, 3)
    perlin_worley = np.clip(remap(pn, w - 1.0, 1.0, 0.0, 1.0), 0, 1)
    g = fbm(worley, p, 4, 3)
    b = fbm(worley, p, 8, 3)
    a = fbm(worley, p, 16, 3)
    shape = np.stack([norm(perlin_worley), norm(g), norm(b), norm(a)], -1)
    # x fastest in memory: OpenGL expects [z][y][x]
    shape = np.transpose(shape, (2, 1, 0, 3))
    open(os.path.join(OUT, "cloud_shape.dat"), "wb").write(to8(shape).tobytes())

    n = 32
    p = grid(n)
    d = np.stack([norm(fbm(worley, p, 2, 3)), norm(fbm(worley, p, 4, 3)), norm(fbm(worley, p, 8, 3)), np.ones((n, n, n))], -1)
    d = np.transpose(d, (2, 1, 0, 3))
    open(os.path.join(OUT, "cloud_detail.dat"), "wb").write(to8(d).tobytes())
    from PIL import Image
    n = 256
    w = np.stack([norm(fbm2(n, 4, 5)), norm(fbm2(n, 3, 4)), norm(fbm2(n, 5, 5)), np.ones((n, n))], -1)
    Image.fromarray(to8(w), "RGBA").save(os.path.join(OUT, "cloud_weather.png"))
    print("ok")


if __name__ == "__main__":
    main()
