#!/usr/bin/env python3
"""Vérifie la compilation de tous les shaders avec glslangValidator.
Résout les #include comme Iris et ajoute les macros injectées par Iris."""
import os, re, subprocess, sys, tempfile

ROOT = os.environ.get("PACK_DIR") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "shaders")
IRIS_MACROS = """#define MC_VERSION 12111
#define IRIS_VERSION 10800
#define MC_GL_VENDOR_NVIDIA
#define MC_RENDER_STAGE_NONE 0
#define MC_RENDER_STAGE_SKY 1
#define MC_RENDER_STAGE_SUNSET 2
#define MC_RENDER_STAGE_SUN 4
#define MC_RENDER_STAGE_MOON 5
"""

def resolve(path, seen_stack):
    out = []
    for line in open(path, encoding="utf-8"):
        m = re.match(r'\s*#include\s+"([^"]+)"', line)
        if m:
            inc = m.group(1)
            p = os.path.join(ROOT, inc.lstrip("/")) if inc.startswith("/") else os.path.join(os.path.dirname(path), inc)
            out.append(resolve(p, seen_stack + [path]))
        else:
            out.append(line)
    return "".join(out)

# macros présentes quand Iris prend en charge les images personnalisées / compute
FEATURE_MACROS = """#define IRIS_FEATURE_CUSTOM_IMAGES
#define IRIS_FEATURE_COMPUTE_SHADERS
#define MC_RENDER_STAGE_TERRAIN_SOLID 6
#define MC_RENDER_STAGE_TERRAIN_CUTOUT_MIPPED 7
#define MC_RENDER_STAGE_TERRAIN_CUTOUT 8
#define MC_RENDER_STAGE_TERRAIN_TRANSLUCENT 13
"""
EXTRA = ""

def prep(full, ext):
    src = resolve(full, [])
    lines = src.split("\n")
    src = lines[0] + "\n" + IRIS_MACROS + EXTRA + "\n".join(lines[1:])
    d = tempfile.mkdtemp()
    tmp = os.path.join(d, "s." + ext)
    open(tmp, "w").write(src)
    return tmp

fails = 0
count = 0
for EXTRA in ("", FEATURE_MACROS):
  for dirpath, _, files in os.walk(ROOT):
    for fn in sorted(files):
        if fn.endswith(".csh"):
            c = prep(os.path.join(dirpath, fn), "comp")
            r = subprocess.run(["glslangValidator", c], capture_output=True, text=True)
        elif fn.endswith(".vsh"):
            base = os.path.join(dirpath, fn[:-4])
            v = prep(base + ".vsh", "vert")
            f = prep(base + ".fsh", "frag")
            r = subprocess.run(["glslangValidator", "-l", v, f], capture_output=True, text=True)
        else:
            continue
        count += 1
        if r.returncode != 0:
            fails += 1
            print("ECHEC", os.path.relpath(os.path.join(dirpath, fn), ROOT), "(fonctions Iris)" if EXTRA else "")
            print("\n".join(l for l in r.stdout.splitlines() if "ERROR" in l)[:3000])
print(f"{count - fails}/{count} programmes OK (vertex + fragment liés)")
sys.exit(1 if fails else 0)
