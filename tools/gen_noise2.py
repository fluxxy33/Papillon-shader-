#!/usr/bin/env python3
"""Bruits des nuages de la 2.0, calculés une fois pour toutes (v2/shaders/textures/) :
  cloud_noise.dat  64^3  8 bits   valeurs au hasard, motif de 60 cases (détail des bords)
  cloud_shape.dat  128^3 8 bits   2 couches de bosses superposées (motif de 124 points)
  cloud_base.dat   512^2 16 bits  3 couches : où sont les nuages (motif de 508 points)
Les 4 derniers points de chaque axe répètent les premiers : aucune couture, quel que soit le bouclage.
Usage : python3 tools/gen_noise2.py"""
import os
import numpy as np

out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "v2", "shaders", "textures")
rng = np.random.default_rng(1337)


def vnoise(coords, period):
    """bruit de valeurs lissé, bouclé tous les `period` cases, dans [0,1]"""
    n = len(coords)
    g = rng.random((period,) * n)
    i = [np.floor(c).astype(int) for c in coords]
    f = [c - np.floor(c) for c in coords]
    f = [x * x * (3 - 2 * x) for x in f]
    s = 0.0
    for k in range(2 ** n):
        b = [(k >> a) & 1 for a in range(n)]
        w = 1.0
        for a in range(n):
            w = w * (f[a] if b[a] else 1 - f[a])
        s = s + w * g[tuple((i[a] + b[a]) % period for a in range(n))]
    return s


def points(size, period):
    return np.arange(size) * period / (size - 4)


def save(name, a, kind):
    assert np.allclose(a[-4:], a[:4]) and np.allclose(a[..., -4:], a[..., :4])
    m = np.iinfo(kind).max
    (a * m + 0.5).astype(kind).tofile(os.path.join(out, name))


os.makedirs(out, exist_ok=True)
i = np.arange(64) % 60
rng.integers(0, 256, (60, 60, 60), "u1")[np.ix_(i, i, i)].tofile(os.path.join(out, "cloud_noise.dat"))

p = np.meshgrid(*[points(128, 4.0)] * 3, indexing="ij")
save("cloud_shape.dat", sum(w * vnoise([c * f for c in p], 4 * f) for f, w in ((3, 0.55), (7, 0.3))), "u1")

# chaque couche tourne de 27 degrés et serre 2,24 fois : matrice entière, donc le motif boucle toujours
y, x = np.meshgrid(*[points(512, 32.0)] * 2, indexing="ij")
s = 0.0
for a in (0.5, 0.25, 0.125):
    s = s + a * vnoise([y, x], 32)
    x, y = 2 * x - y, x + 2 * y
save("cloud_base.dat", s, "<u2")
