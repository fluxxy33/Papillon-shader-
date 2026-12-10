#!/usr/bin/env python3
"""Download a Minecraft client + Fabric + Sodium/Iris/Fabric API, plus the server jar.
Usage: setup_mc.py <game_version> <base_dir>"""
import json, os, sys, hashlib, urllib.request, concurrent.futures as cf

ver, base = sys.argv[1], sys.argv[2]
os.makedirs(base, exist_ok=True)
LIB = os.path.join(base, "libraries"); ASSETS = os.path.join(base, "assets")

def get(url):
    with urllib.request.urlopen(url, timeout=120) as r:
        return r.read()

def fetch(url, path, sha1=None):
    if os.path.exists(path) and (sha1 is None or hashlib.sha1(open(path, "rb").read()).hexdigest() == sha1):
        return path
    os.makedirs(os.path.dirname(path), exist_ok=True)
    for i in range(4):
        try:
            data = get(url); break
        except Exception as e:
            if i == 3: raise
    if sha1 and hashlib.sha1(data).hexdigest() != sha1:
        raise RuntimeError("sha1 mismatch " + url)
    open(path + ".part", "wb").write(data); os.replace(path + ".part", path)
    return path

def allowed(rules):
    if not rules: return True
    ok = False
    for r in rules:
        os_ = r.get("os")
        if r.get("features"): continue
        if os_ is None or os_.get("name") == "linux":
            ok = r["action"] == "allow"
    return ok

def maven_path(name):
    parts = name.split(":")
    g, a, v = parts[0], parts[1], parts[2]
    cls = "-" + parts[3] if len(parts) > 3 else ""
    return f"{g.replace('.', '/')}/{a}/{v}/{a}-{v}{cls}.jar"

manifest = json.loads(get("https://piston-meta.mojang.com/mc/game/version_manifest_v2.json"))
entry = next(v for v in manifest["versions"] if v["id"] == ver)
vj = json.loads(get(entry["url"]))
json.dump(vj, open(os.path.join(base, f"{ver}.json"), "w"))

jobs = []
jobs.append((vj["downloads"]["client"]["url"], os.path.join(base, f"client-{ver}.jar"), vj["downloads"]["client"]["sha1"]))
jobs.append((vj["downloads"]["server"]["url"], os.path.join(base, f"server-{ver}.jar"), vj["downloads"]["server"]["sha1"]))
cp = []
for lib in vj["libraries"]:
    if not allowed(lib.get("rules")): continue
    art = lib.get("downloads", {}).get("artifact")
    if art:
        p = os.path.join(LIB, art["path"]); jobs.append((art["url"], p, art["sha1"])); cp.append(p)

# Fabric
loader = json.loads(get(f"https://meta.fabricmc.net/v2/versions/loader/{ver}"))[0]["loader"]["version"]
prof = json.loads(get(f"https://meta.fabricmc.net/v2/versions/loader/{ver}/{loader}/profile/json"))
fabric_names = set()
for lib in prof["libraries"]:
    p = os.path.join(LIB, maven_path(lib["name"]))
    jobs.append((lib.get("url", "https://maven.fabricmc.net/") + maven_path(lib["name"]), p, lib.get("sha1")))
    fabric_names.add(":".join(lib["name"].split(":")[:2]))
# drop vanilla libs that fabric overrides (asm)
cp = [p for p in cp if not any(("/" + n.split(":")[0].replace(".", "/") + "/" + n.split(":")[1] + "/") in p for n in fabric_names)]
cp += [os.path.join(LIB, maven_path(l["name"])) for l in prof["libraries"]]
cp.append(os.path.join(base, f"client-{ver}.jar"))

# assets
ai = vj["assetIndex"]
idx_path = fetch(ai["url"], os.path.join(ASSETS, "indexes", ai["id"] + ".json"), ai["sha1"])
for obj in json.load(open(idx_path))["objects"].values():
    h = obj["hash"]
    jobs.append((f"https://resources.download.minecraft.net/{h[:2]}/{h}", os.path.join(ASSETS, "objects", h[:2], h), h))

# mods
game = os.path.join(base, "game"); mods = os.path.join(game, "mods"); os.makedirs(mods, exist_ok=True)
modinfo = {}
for slug in ("fabric-api", "sodium", "iris"):
    vs = json.loads(get(f"https://api.modrinth.com/v2/project/{slug}/version?loaders=%5B%22fabric%22%5D&game_versions=%5B%22{ver}%22%5D"))
    v = vs[0]
    f = next(f for f in v["files"] if f["primary"]) if any(f["primary"] for f in v["files"]) else v["files"][0]
    jobs.append((f["url"], os.path.join(mods, f["filename"]), f["hashes"]["sha1"]))
    modinfo[slug] = v["version_number"]

with cf.ThreadPoolExecutor(16) as ex:
    list(ex.map(lambda j: fetch(*j), jobs))

info = {"version": ver, "loader": loader, "mainClass": prof["mainClass"], "classpath": cp,
        "assetIndex": ai["id"], "java": vj.get("javaVersion"), "mods": modinfo,
        "jvmArgs": prof.get("arguments", {}).get("jvm", [])}
json.dump(info, open(os.path.join(base, "launch.json"), "w"), indent=1)
print(json.dumps({k: info[k] for k in ("version", "loader", "mainClass", "java", "mods")}, indent=1))
