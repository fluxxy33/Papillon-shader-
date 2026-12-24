#!/usr/bin/env python3
"""Crée Papillon-Shaders.zip (ou Papillon-Shaders-1.1.2.zip avec l'argument "v2"),
prêt à glisser dans le dossier shaderpacks/.
Usage : python3 tools/package.py [v2]"""
import os, sys, zipfile
here = os.path.dirname(os.path.abspath(__file__))
root = os.path.normpath(os.path.join(here, ".."))
v2 = len(sys.argv) > 1 and sys.argv[1] == "v2"
src = os.path.join(root, "v2") if v2 else root
out = os.path.join(root, "Papillon-Shaders-1.1.2.zip" if v2 else "Papillon-Shaders.zip")
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for d, _, files in os.walk(os.path.join(src, "shaders")):
        for f in sorted(files):
            full = os.path.join(d, f)
            z.write(full, os.path.relpath(full, src))
    z.write(os.path.join(src, "README.md"), "README.md")
    z.write(os.path.join(root, "LICENSE"), "LICENSE")
print(out, os.path.getsize(out) // 1024, "Ko")
