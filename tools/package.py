#!/usr/bin/env python3
"""Crée Papillon-Shaders.zip, prêt à glisser dans le dossier shaderpacks/.
Usage : python3 tools/package.py"""
import os, zipfile
here = os.path.dirname(os.path.abspath(__file__))
root = os.path.normpath(os.path.join(here, ".."))
out = os.path.join(root, "Papillon-Shaders.zip")
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for d, _, files in os.walk(os.path.join(root, "shaders")):
        for f in sorted(files):
            full = os.path.join(d, f)
            z.write(full, os.path.relpath(full, root))
    for extra in ("README.md", "LICENSE"):
        z.write(os.path.join(root, extra), extra)
print(out, os.path.getsize(out) // 1024, "Ko")
