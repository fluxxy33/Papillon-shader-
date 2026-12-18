#!/usr/bin/env python3
"""Crée Papillon-Shaders.zip (ou Papillon-Aurore.zip avec l'argument "aurore"),
prêt à glisser dans le dossier shaderpacks/.
Usage : python3 tools/package.py [aurore]"""
import os, sys, zipfile
here = os.path.dirname(os.path.abspath(__file__))
root = os.path.normpath(os.path.join(here, ".."))
aurore = len(sys.argv) > 1 and sys.argv[1] == "aurore"
src = os.path.join(root, "aurore") if aurore else root
out = os.path.join(root, "Papillon-Aurore.zip" if aurore else "Papillon-Shaders.zip")
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for d, _, files in os.walk(os.path.join(src, "shaders")):
        for f in sorted(files):
            full = os.path.join(d, f)
            z.write(full, os.path.relpath(full, src))
    for extra in ("README.md", "LICENSE"):
        z.write(os.path.join(root, extra), extra)
print(out, os.path.getsize(out) // 1024, "Ko")
