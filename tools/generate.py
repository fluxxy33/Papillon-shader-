#!/usr/bin/env python3
"""Génère les fichiers d'entrée (.vsh/.fsh) de chaque programme et dimension.
Usage : python3 tools/generate.py   (depuis la racine du dépôt)"""
import os

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "shaders")

PROGRAMS = {
    "shadow":                 ("shadow", []),
    "prepare":                ("prepare", []),
    "gbuffers_terrain":       ("gbuffers_solid", ["TERRAIN"]),
    "gbuffers_block":         ("gbuffers_solid", ["BLOCK"]),
    "gbuffers_entities":      ("gbuffers_solid", ["ENTITIES"]),
    "gbuffers_damagedblock":  ("gbuffers_damaged", []),
    "gbuffers_water":         ("gbuffers_translucent", []),
    "gbuffers_hand":          ("gbuffers_forward", ["HAND"]),
    "gbuffers_hand_water":    ("gbuffers_forward", ["HAND"]),
    "gbuffers_textured":      ("gbuffers_forward", ["PARTICLES"]),
    "gbuffers_textured_lit":  ("gbuffers_forward", ["PARTICLES"]),
    "gbuffers_basic":         ("gbuffers_forward", ["BASIC"]),
    "gbuffers_line":          ("gbuffers_forward", ["BASIC"]),
    "gbuffers_weather":       ("gbuffers_forward", ["WEATHER"]),
    "gbuffers_spidereyes":    ("gbuffers_forward", ["EMISSIVE_GEO"]),
    "gbuffers_beaconbeam":    ("gbuffers_forward", ["EMISSIVE_GEO"]),
    "gbuffers_armor_glint":   ("gbuffers_forward", ["GLINT"]),
    "gbuffers_skybasic":      ("gbuffers_sky", ["SKYBASIC"]),
    "gbuffers_skytextured":   ("gbuffers_sky", ["SKYTEXTURED"]),
    "gbuffers_clouds":        ("gbuffers_sky", ["SKYBASIC"]),
    "deferred":               ("deferred_clouds", []),
    "deferred1":              ("deferred", []),
    "composite":              ("composite", []),
    "composite1":             ("composite_taa", []),
    "composite2":             ("composite_bloom", []),
    "final":                  ("final", []),
}

DIMENSIONS = {"": [], "world-1": ["NETHER"], "world1": ["END"]}

COMPUTE = {"shadowcomp": "shadowcomp"}

for folder, dimdefs in DIMENSIONS.items():
    outdir = os.path.join(ROOT, folder) if folder else ROOT
    os.makedirs(outdir, exist_ok=True)
    for name, src in COMPUTE.items():
        lines = ["#version 430 compatibility", "#define CSH"]
        lines += [f"#define {d}" for d in dimdefs]
        lines.append(f'#include "/program/{src}.glsl"')
        with open(os.path.join(outdir, f"{name}.csh"), "w") as f:
            f.write("\n".join(lines) + "\n")

    outdir = os.path.join(ROOT, folder) if folder else ROOT
    os.makedirs(outdir, exist_ok=True)
    for name, (src, defs) in PROGRAMS.items():
        for stage, macro in (("vsh", "VSH"), ("fsh", "FSH")):
            lines = ["#version 330 compatibility", f"#define {macro}"]
            lines += [f"#define {d}" for d in dimdefs + defs]
            lines.append(f'#include "/program/{src}.glsl"')
            with open(os.path.join(outdir, f"{name}.{stage}"), "w") as f:
                f.write("\n".join(lines) + "\n")
print("ok")
