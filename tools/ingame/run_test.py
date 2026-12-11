#!/usr/bin/env python3
"""Headless shader test: dedicated server + Fabric/Iris client under Xvfb, driven by
server console commands and xdotool key presses.
Usage: run_test.py <base_dir> <shaderpack.zip> <java_bin> <out_dir> [width height]"""
import json, os, shutil, subprocess, sys, time, glob

base, pack, java, out = [os.path.abspath(a) for a in sys.argv[1:5]]
W, H = (sys.argv[5], sys.argv[6]) if len(sys.argv) > 6 else ("1280", "720")
info = json.load(open(os.path.join(base, "launch.json")))
ver = info["version"]
os.makedirs(out, exist_ok=True)
logf = open(os.path.join(out, "driver.log"), "a", buffering=1)
def log(*a):
    print(time.strftime("%H:%M:%S"), *a, file=logf)

DISPLAY = ":77"
env = dict(os.environ, DISPLAY=DISPLAY, LIBGL_ALWAYS_SOFTWARE="1", GALLIUM_DRIVER="llvmpipe",
           LP_NUM_THREADS="4", SDL_VIDEO_FORCE_EGL="1", MESA_GL_VERSION_OVERRIDE="4.5COMPAT")
env.pop("_JAVA_OPTIONS", None)

# ---------- server ----------
sdir = os.path.join(base, "server"); os.makedirs(sdir, exist_ok=True)
open(os.path.join(sdir, "eula.txt"), "w").write("eula=true\n")
open(os.path.join(sdir, "server.properties"), "w").write("\n".join([
    "online-mode=false", "level-seed=Papillon", "spawn-protection=0", "view-distance=6",
    "simulation-distance=4", "gamemode=creative", "force-gamemode=true", "difficulty=peaceful",
    "spawn-monsters=false", "spawn-animals=false", "enable-command-block=true", "motd=papillon",
    "server-port=25565", "white-list=false", "enforce-whitelist=false", "max-players=2", "pause-when-empty-seconds=-1", ""]))
server = subprocess.Popen([java, "-Xmx2G", "-jar", os.path.join(base, f"server-{ver}.jar"), "nogui"],
                          cwd=sdir, stdin=subprocess.PIPE, stdout=open(os.path.join(out, "server.log"), "w"),
                          stderr=subprocess.STDOUT, env=env, text=True)
def cmd(c):
    log("CMD", c); server.stdin.write(c + "\n"); server.stdin.flush()

def wait_log(path, needle, timeout):
    t0 = time.time()
    while time.time() - t0 < timeout:
        if os.path.exists(path) and needle in open(path, errors="replace").read():
            return True
        if server.poll() is not None or (client and client.poll() is not None):
            return False
        time.sleep(2)
    return False

client = None
if not wait_log(os.path.join(out, "server.log"), "Done (", 600):
    log("server failed"); sys.exit(1)
log("server up")

# ---------- client ----------
game = os.path.join(base, "game")
for d in ("shaderpacks", "config", "screenshots"):
    os.makedirs(os.path.join(game, d), exist_ok=True)
for f in glob.glob(os.path.join(game, "screenshots", "*")): os.remove(f)
PACK_NAME = os.environ.get("PACK_NAME", "Papillon-Shaders.zip")
for old in glob.glob(os.path.join(game, "shaderpacks", "*")):
    os.remove(old)
shutil.copy(pack, os.path.join(game, "shaderpacks", PACK_NAME))
open(os.path.join(game, "shaderpacks", PACK_NAME + ".txt"), "w").close()
open(os.path.join(game, "config", "iris.properties"), "w").write(
    "enableShaders=true\nshaderPack=" + PACK_NAME + "\ndisableUpdateMessage=true\n")
open(os.path.join(game, "options.txt"), "w").write("\n".join([
    "version:4671", "renderDistance:6", "simulationDistance:5", "pauseOnLostFocus:false",
    "onboardAccessibility:false", "skipMultiplayerWarning:true", "joinedFirstServer:true",
    "tutorialStep:none", "narrator:0", "fov:0.0", "guiScale:2", "maxFps:260", "enableVsync:false",
    "soundCategory_master:0.0", "realmsNotifications:false", "hideServerAddress:true",
    "telemetryOptInExtra:false", "fullscreen:false", ""]))
log_path = os.path.join(game, "logs", "latest.log")
if os.path.exists(log_path): os.remove(log_path)

xvfb = subprocess.Popen(["Xvfb", DISPLAY, "-screen", "0", f"{W}x{H}x24", "-nolisten", "tcp"], env=env)
time.sleep(2)
args = [java, "-Xmx4G", "-Xms1G", "-Djava.awt.headless=true", "-cp", ":".join(os.path.abspath(p) for p in info["classpath"]),
        info["mainClass"], "--username", "Dev", "--version", ver, "--gameDir", game,
        "--assetsDir", os.path.join(base, "assets"), "--assetIndex", info["assetIndex"],
        "--uuid", "00000000000000000000000000000001", "--accessToken", "0", "--userType", "legacy",
        "--versionType", "release", "--width", W, "--height", H,
        "--quickPlayMultiplayer", "localhost:25565"]
client = subprocess.Popen(args, cwd=game, env=env, stdout=open(os.path.join(out, "client_stdout.log"), "w"),
                          stderr=subprocess.STDOUT)
log("client pid", client.pid)

def xdo(*a):
    subprocess.run(["xdotool", *a], env=env, capture_output=True)
def focus():
    r = subprocess.run(["xdotool", "search", "--name", "Minecraft"], env=env, capture_output=True, text=True)
    for wid in r.stdout.split():
        xdo("windowfocus", wid)
    return r.stdout.split()
def key(k):
    focus(); xdo("key", "--delay", "100", k)

def shot(name, settle):
    time.sleep(settle)
    before = set(glob.glob(os.path.join(game, "screenshots", "*.png")))
    key("F2"); time.sleep(4)
    new = set(glob.glob(os.path.join(game, "screenshots", "*.png"))) - before
    dst = os.path.join(out, name + ".png")
    if new:
        shutil.move(new.pop(), dst)
    else:
        subprocess.run(["import", "-display", DISPLAY, "-window", "root", dst], env=env)
        log("F2 failed, used X capture for", name)
    log("shot", name)


def build_scene():
    """Plateforme fixe à y=150 autour de (0, 0) : bassin, verres, mur de lumières.
    Coordonnées absolues : identique d'une passe à l'autre, indépendante du relief.
    Le joueur finit en (0.5, 151, 0.5), face au sud (bassin) ; le mur est au nord."""
    for c in [
        "fill -16 140 -16 16 165 16 air",
        "fill -16 149 -16 16 149 16 stone",
        "fill -16 150 -16 16 150 16 grass_block",
        # bassin et murs de verre (sud)
        "fill -5 148 3 5 150 13 water",
        "fill -6 151 15 -1 155 15 glass",
        "fill 1 151 15 6 155 15 light_blue_stained_glass",
        "fill -1 151 2 -1 153 2 glass_pane",
        "setblock 2 151 2 glowstone",
        # verre teinté rouge (bloc) et vitre bleue devant l'eau (face au sud : x<0 à droite)
        "fill -3 151 6 -2 152 6 red_stained_glass",
        "fill 1 151 6 3 152 6 blue_stained_glass_pane",
        # mur de lumières (nord), sol d'herbe
        "fill -6 151 -11 6 156 -11 stone",
        "setblock -5 151 -8 torch",
        "setblock -3 151 -9 soul_torch",
        "setblock -1 151 -8 redstone_torch",
        "setblock 1 151 -9 glowstone",
        "setblock 5 152 -10 wall_torch[facing=south]",
        "setblock -5 153 -10 soul_wall_torch[facing=south]",
        "fill 3 150 -9 5 150 -7 lava",
    ]:
        cmd(c)
    cmd("tp Dev 0.5 151 0.5 0 15")

def set_pack_options(opts):
    """Écrit shaderpacks/Papillon-Shaders.zip.txt puis recharge les shaders (touche R d'Iris)."""
    path = os.path.join(game, "shaderpacks", PACK_NAME + ".txt")
    open(path, "w").write("".join(f"{k}={v}\n" for k, v in opts.items()))
    log("options", opts)
    key("r"); time.sleep(45)

def run_probe():
    """Isole un défaut du ciel nocturne : une variable à la fois."""
    cmd("op Dev")
    for g in ("doDaylightCycle false", "doWeatherCycle false", "minecraft:advance_time false",
              "minecraft:advance_weather false"):
        cmd("gamerule " + g)
    cmd("weather clear"); cmd("time set 18000")
    cmd("tp Dev 0 200 0"); cmd("spreadplayers 0 0 0 1 false Dev")
    time.sleep(5); build_scene()
    # ciel : loin des constructions, en spectateur 2 blocs au-dessus du sol
    cmd("spreadplayers 300 300 0 1 false Dev"); time.sleep(5)
    cmd("gamemode spectator Dev")
    cmd("execute as Dev at @s run tp @s ~ ~2 ~ 180 -20")
    time.sleep(60); key("F1")
    shot("a_night_sky", 20)
    cmd("execute as Dev at @s run tp @s ~ ~ ~ 225 -20"); shot("b_night_sky_yaw45", 20)
    cmd("execute as Dev at @s run tp @s ~ ~ ~ 180 -20")
    set_pack_options({"VOLUMETRIC_CLOUDS": "false"}); shot("c_no_volumetric_clouds", 10)
    set_pack_options({"VOLUMETRIC_LIGHT": "false"}); shot("d_no_volumetric_light", 10)
    set_pack_options({"TAA": "false"}); shot("e_no_taa", 10)
    set_pack_options({})
    cmd("time set 17000"); shot("f_time_17000", 20)
    cmd("time set 18000")
    cmd("execute as Dev at @s run tp @s ~ ~ ~ 180 -70"); shot("g_toward_zenith", 20)
    cmd("execute as Dev at @s run tp @s ~ ~ ~ 180 -20")
    cmd("execute as Dev at @s run tp @s ~ ~ ~ 180 -20 "); time.sleep(1)
    cmd("time set 18000")
    cmd("gamemode creative Dev"); cmd("tp Dev 0.5 151 0.5 0 15"); time.sleep(30)
    cmd("execute as Dev at @s run tp @s ~ ~1 ~ 180 22"); shot("night_lights", 25)
    cmd("time set 6000"); shot("day_lights", 20)
    key("F1"); key("F3"); shot("day_lights_f3", 10)


def run_v5():
    """Ciel nocturne (colonne), lumières, verre teinté, vues hautes, coucher de soleil."""
    cmd("op Dev")
    for g in ("doDaylightCycle false", "doWeatherCycle false", "minecraft:advance_time false",
              "minecraft:advance_weather false"):
        cmd("gamerule " + g)
    cmd("weather clear"); cmd("time set 18000")
    cmd("tp Dev 0 200 0"); cmd("spreadplayers 0 0 0 1 false Dev")
    time.sleep(5); build_scene()
    cmd("spreadplayers 300 300 0 1 false Dev"); time.sleep(5)
    cmd("gamemode spectator Dev")
    cmd("execute as Dev at @s run tp @s ~ ~2 ~ 180 -20")
    time.sleep(60); key("F1")
    shot("a_night_sky", 20)
    cmd("execute as Dev at @s run tp @s ~ ~ ~ 180 -70"); shot("g_toward_zenith", 20)
    cmd("gamemode creative Dev"); cmd("tp Dev 0.5 151 0.5 0 15"); time.sleep(30)
    cmd("execute as Dev at @s run tp @s ~ ~1 ~ 180 22"); shot("night_lights", 25)
    cmd("time set 6000"); shot("day_lights", 20)
    cmd("execute as Dev at @s run tp @s ~ ~-1 ~ 0 18"); shot("stained_glass_water", 20)
    cmd("gamemode spectator Dev")
    cmd("execute as Dev at @s run tp @s ~ ~22 ~ 135 22"); shot("noon_hill", 30)
    cmd("execute as Dev at @s run tp @s ~ ~ ~ 135 -8"); shot("noon_clouds", 15)
    cmd("execute as Dev at @s run tp @s ~ ~-22 ~ 0 15")
    cmd("gamemode creative Dev")
    cmd("time set 12600"); shot("overworld_sunset", 20)
    key("F1"); key("F3"); shot("overworld_f3", 10)


def run_v6():
    """Plateforme (lumières, verre), ciel nocturne, vues au sol naturelles, vent dans l'herbe."""
    settle = int(os.environ.get("SETTLE", "20"))
    cmd("op Dev")
    for g in ("doDaylightCycle false", "doWeatherCycle false", "minecraft:advance_time false",
              "minecraft:advance_weather false"):
        cmd("gamerule " + g)
    cmd("weather clear"); cmd("time set 18000")
    cmd("tp Dev 0 200 0"); cmd("spreadplayers 0 0 0 1 false Dev")
    time.sleep(5); build_scene()
    time.sleep(int(os.environ.get("FIRST_WAIT", "60"))); key("F1")
    cmd("execute as Dev at @s run tp @s ~ ~1 ~ 180 22"); shot("night_lights", settle + 5)
    cmd("time set 6000"); shot("day_lights", settle)
    cmd("tp Dev 0.5 151 0.5 0 18"); shot("stained_glass_water", settle)
    cmd("tp Dev 0.5 151 0.5 0 8"); shot("overworld_noon", settle)
    cmd("time set 12600"); shot("overworld_sunset", settle)
    # ciel nocturne loin de la plateforme
    cmd("time set 18000")
    cmd("spreadplayers 300 300 0 1 false Dev"); time.sleep(5)
    cmd("gamemode spectator Dev")
    cmd("execute as Dev at @s run tp @s ~ ~2 ~ 180 -20"); shot("a_night_sky", settle + 25)
    # vue au sol, terrain naturel (loin de l'ombre de la plateforme)
    cmd("gamemode creative Dev")
    cmd("time set 6000")
    cmd("spreadplayers 160 -160 0 1 false Dev"); time.sleep(5)
    cmd("execute as Dev at @s run tp @s ~ ~ ~ 200 4"); shot("ground_noon", settle + 25)
    cmd("time set 12600"); shot("ground_sunset", settle)
    # vent : herbe haute devant le joueur, deux images à 1 s d'intervalle
    cmd("time set 6000")
    cmd("execute at Dev run fill ~-5 ~ ~-1 ~5 ~ ~-8 short_grass replace air")
    cmd("execute as Dev at @s run tp @s ~ ~ ~ 180 30"); time.sleep(settle + 5)
    before = set(glob.glob(os.path.join(game, "screenshots", "*.png")))
    key("F2"); time.sleep(1.0); key("F2"); time.sleep(5)
    new = sorted(set(glob.glob(os.path.join(game, "screenshots", "*.png"))) - before)
    for i, f in enumerate(new[:2]):
        shutil.move(f, os.path.join(out, f"wind_{i}.png"))
    log("wind shots", len(new))
    if os.environ.get("ENTITY_PROBE") == "1":
        # ombres d'entités : villageois NoAI + porte-armure à 4 blocs devant la caméra,
        # matin (soleil bas = ombres longues), joueur au sol sur la plateforme
        cmd("time set 3000")
        cmd("gamemode creative Dev")
        cmd("tp Dev 0.5 151 -1 180 20")
        cmd("summon villager -0.5 151 -5 {NoAI:1b,Rotation:[0f,0f]}")
        cmd("summon armor_stand 2.5 151 -5 {Rotation:[0f,0f]}")
        shot("entity_shadow", settle + 10)
        key("F5"); shot("entity_shadow_f5", settle)
        key("F5"); key("F5")
    key("F1"); key("F3"); shot("ground_f3", 10)


def locate(what):
    """/locate biome via la console ; renvoie (x, z) lu dans server.log."""
    import re
    path = os.path.join(out, "server.log")
    n0 = len(open(path, errors="replace").read())
    cmd(f"locate biome {what}")
    for _ in range(60):
        time.sleep(2)
        txt = open(path, errors="replace").read()[n0:]
        m = re.search(r"nearest " + re.escape(what) + r" is at \[(-?\d+), [^,]+, (-?\d+)\]", txt)
        if m:
            return int(m.group(1)), int(m.group(2))
    return None

def build_water_scenes():
    """Rivage peu profond (sable sous 1-3 blocs) et arbres autour du bassin, coordonnées fixes."""
    for c in [
        "fill 28 144 -12 52 160 12 air",
        "fill 28 144 -12 52 147 12 stone",
        "fill 29 148 -11 51 150 11 stone",
        "fill 30 148 -10 50 150 10 sand",
        "fill 34 150 -10 38 150 10 water",
        "fill 39 149 -10 44 149 10 air", "fill 39 149 -10 44 150 10 water",
        "fill 45 148 -10 50 150 10 water",
        "fill 30 151 -10 33 151 10 sand",
        "place feature minecraft:oak -9 151 6", "place feature minecraft:birch -9 151 13",
        "place feature minecraft:oak 9 151 8", "place feature minecraft:fancy_oak 10 151 14",
    ]:
        cmd(c)

def wshot(name, settle):
    shot(name, settle)

def run_water():
    settle = int(os.environ.get("SETTLE", "20"))
    cmd("op Dev")
    for g in ("doDaylightCycle false", "doWeatherCycle false", "minecraft:advance_time false",
              "minecraft:advance_weather false"):
        cmd("gamerule " + g)
    cmd("weather clear"); cmd("time set 4000")
    cmd("tp Dev 0 200 0"); cmd("spreadplayers 0 0 0 1 false Dev")
    time.sleep(5); build_scene(); build_water_scenes()
    oc = locate("minecraft:ocean") or locate("minecraft:deep_ocean")
    log("ocean", oc)
    cmd("gamemode spectator Dev")
    ox, oz = oc if oc else (0, 0)
    # (1) océan, matin haut, regard vers le soleil (est)
    cmd(f"tp Dev {ox} 66 {oz} -90 8")
    time.sleep(int(os.environ.get("FIRST_WAIT", "60"))); key("F1")
    shot("w1_ocean_sun", settle + 10)
    # animation : deux images à 1 s
    before = set(glob.glob(os.path.join(game, "screenshots", "*.png")))
    key("F2"); time.sleep(1.0); key("F2"); time.sleep(5)
    new = sorted(set(glob.glob(os.path.join(game, "screenshots", "*.png"))) - before)
    for i, f in enumerate(new[:2]):
        shutil.move(f, os.path.join(out, f"w_anim_{i}.png"))
    # (2) dos au soleil, nuages reflétés
    cmd(f"tp Dev {ox} 66 {oz} 90 6"); shot("w2_ocean_backsun", settle)
    # (3) coucher vers le soleil (ouest)
    cmd("time set 12200"); cmd(f"tp Dev {ox} 66 {oz} 90 6"); shot("w3_ocean_sunset", settle)
    # (7) nuit, lune (à l'est en début de nuit)
    cmd("time set 14500"); cmd(f"tp Dev {ox} 66 {oz} -90 6"); shot("w7_ocean_moon", settle)
    # (6) sous l'eau, regard vers la surface
    cmd("time set 6000"); cmd(f"tp Dev {ox} 57 {oz} -90 -55"); shot("w6_underwater", settle)
    # sous l'eau à l'horizontale, soleil du matin (rayons obliques)
    cmd("time set 3500"); cmd(f"tp Dev {ox} 55 {oz} 90 0"); shot("w6h_underwater_horizontal", settle + 5)
    cmd("time set 6000")
    # (4) rivage peu profond vu à 45°
    cmd("tp Dev 29.5 156 0.5 -90 45"); shot("w4_shore", settle + 10)
    # (5) bassin avec arbres (reflets)
    cmd("gamemode creative Dev"); cmd("tp Dev 0.5 152 0.5 0 22"); shot("w5_pond_trees", settle)
    key("F1"); key("F3"); cmd(f"gamemode spectator Dev"); cmd(f"tp Dev {ox} 66 {oz} -90 8"); shot("w_ocean_f3", settle)


def run_glass():
    """Ombres colorées du verre teinté sur l'herbe : soleil du matin (ombres longues vers l'ouest)."""
    settle = int(os.environ.get("SETTLE", "20"))
    cmd("op Dev")
    for g in ("doDaylightCycle false", "doWeatherCycle false", "minecraft:advance_time false",
              "minecraft:advance_weather false"):
        cmd("gamerule " + g)
    cmd("weather clear"); cmd("time set 2500")
    cmd("tp Dev 0 200 0"); cmd("spreadplayers 0 0 0 1 false Dev")
    time.sleep(5); build_scene()
    # verre à l'est (x=10..11) : le soleil du matin (est) projette les ombres vers l'ouest,
    # sur l'herbe entre la caméra (x=1,5) et le verre
    red, lime = ("red_stained_glass", "lime_stained_glass")
    if os.environ.get("GLASS_SWAP") == "1":
        red, lime = lime, red  # échange des emplacements du rouge et du vert
    for c in [f"fill 10 151 -6 11 153 -5 {red}",
              f"fill 10 151 -3 11 153 -2 {lime}",
              "fill 10 151 0 10 153 2 blue_stained_glass_pane",
              "fill 10 151 -9 11 153 -8 glass"]:
        cmd(c)
    cmd("tp Dev 1.5 155 -3 -90 32")
    time.sleep(int(os.environ.get("FIRST_WAIT", "60"))); key("F1")
    shot("glass_shadow_morning", settle + 10)
    cmd("time set 4500"); shot("glass_shadow_late_morning", settle)


def run_water_min():
    """Rivage (w4) et sous l'eau (w6 vers la surface, w6h à l'horizontale)."""
    settle = int(os.environ.get("SETTLE", "20"))
    cmd("op Dev")
    for g in ("doDaylightCycle false", "doWeatherCycle false", "minecraft:advance_time false",
              "minecraft:advance_weather false"):
        cmd("gamerule " + g)
    cmd("weather clear"); cmd("time set 6000")
    cmd("tp Dev 0 200 0"); cmd("spreadplayers 0 0 0 1 false Dev")
    time.sleep(5); build_scene(); build_water_scenes()
    oc = locate("minecraft:ocean") or locate("minecraft:deep_ocean")
    log("ocean", oc)
    ox, oz = oc if oc else (0, 0)
    cmd("gamemode spectator Dev")
    cmd("tp Dev 29.5 156 0.5 -90 45")
    time.sleep(int(os.environ.get("FIRST_WAIT", "60"))); key("F1")
    shot("w4_shore", settle + 10)
    cmd(f"tp Dev {ox} 57 {oz} -90 -55"); shot("w6_underwater", settle + 10)
    # le matin : soleil bas à l'est, rayons obliques ; vue horizontale vers l'ouest et vers l'est
    cmd("time set 3500")
    cmd(f"tp Dev {ox} 55 {oz} 90 0"); shot("w6h_underwater_horizontal", settle + 5)
    cmd(f"tp Dev {ox} 55 {oz} 0 0"); shot("w6h_underwater_side", settle)


def run_player_shadow():
    """Ombre du joueur en première personne : midi, survie, debout sur l'herbe, regard vers les pieds."""
    settle = int(os.environ.get("SETTLE", "20"))
    cmd("op Dev")
    for g in ("doDaylightCycle false", "doWeatherCycle false", "minecraft:advance_time false",
              "minecraft:advance_weather false"):
        cmd("gamerule " + g)
    cmd("weather clear"); cmd("time set 6000"); cmd("difficulty peaceful")
    cmd("tp Dev 0 200 0"); cmd("spreadplayers 0 0 0 1 false Dev")
    time.sleep(5); build_scene()
    cmd("gamemode survival Dev")
    cmd("tp Dev 0.5 151 -3.5 180 60")
    time.sleep(int(os.environ.get("FIRST_WAIT", "60"))); key("F1")
    shot("ps_noon_down60", settle + 5)
    cmd("tp Dev 0.5 151 -3.5 180 85"); shot("ps_noon_down85", settle)
    cmd("time set 3000"); cmd("tp Dev 0.5 151 -3.5 90 50"); shot("ps_morning_west50", settle)

try:
    ok = wait_log(os.path.join(out, "server.log"), "Dev joined the game", 900)
    if not ok:
        log("client never joined; client rc", client.poll()); raise SystemExit(2)
    log("joined")
    if os.environ.get("SCENARIO") == "probe":
        run_probe(); raise SystemExit(0)
    if os.environ.get("SCENARIO") == "v5":
        run_v5(); raise SystemExit(0)
    if os.environ.get("SCENARIO") == "v6":
        run_v6(); raise SystemExit(0)
    if os.environ.get("SCENARIO") == "water":
        run_water(); raise SystemExit(0)
    if os.environ.get("SCENARIO") == "glass":
        run_glass(); raise SystemExit(0)
    if os.environ.get("SCENARIO") == "water_min":
        run_water_min(); raise SystemExit(0)
    if os.environ.get("SCENARIO") == "player_shadow":
        run_player_shadow(); raise SystemExit(0)
    cmd("op Dev")
    for g in ("doDaylightCycle false", "doWeatherCycle false", "minecraft:advance_time false",
              "minecraft:advance_weather false"):
        cmd("gamerule " + g)
    cmd("weather clear")
    cmd("time set 6000")
    cmd("tp Dev 0 200 0")
    cmd("spreadplayers 0 0 0 1 false Dev")  # land on the surface
    time.sleep(5)
    build_scene()
    cmd("execute as Dev at @s run tp @s ~ ~ ~ 0 15")
    time.sleep(60)  # chunk build + shader compile
    cmd("execute as Dev at @s run tp @s ~ ~ ~ 0 15")
    time.sleep(5)
    key("F1")
    shot("overworld_noon", 20)
    cmd("execute as Dev at @s run tp @s ~ ~ ~ 0 32"); shot("water_glass_noon", 20)
    cmd("execute as Dev at @s run tp @s ~ ~ ~ 180 -20"); shot("overworld_sky", 15)
    # vue en hauteur (spectateur) : arbres, ombres, nuages
    cmd("gamemode spectator Dev")
    cmd("execute as Dev at @s run tp @s ~ ~22 ~ 135 22"); shot("noon_hill", 30)
    cmd("execute as Dev at @s run tp @s ~ ~ ~ 135 -8"); shot("noon_clouds", 15)
    cmd("execute as Dev at @s run tp @s ~ ~-22 ~ 0 15")
    cmd("gamemode creative Dev")
    cmd("time set 12600"); shot("overworld_sunset", 20)
    cmd("execute as Dev at @s run tp @s ~ ~ ~ 90 -10"); shot("sunset_sky_west", 15)
    cmd("execute as Dev at @s run tp @s ~ ~ ~ -90 -10")
    cmd("time set 23300"); shot("sunrise_sky_east", 20)
    cmd("execute as Dev at @s run tp @s ~ ~ ~ 0 15")
    cmd("time set 18000"); shot("overworld_night", 20)
    cmd("execute as Dev at @s run tp @s ~ ~ ~ 180 -20"); shot("night_sky", 15)
    cmd("execute as Dev at @s run tp @s ~ ~1 ~ 180 22"); shot("night_lights", 25)
    cmd("time set 6000"); shot("day_lights", 20)
    cmd("execute as Dev at @s run tp @s ~ ~-1 ~ 0 18"); shot("stained_glass_water", 20)
    cmd("time set 6000")
    key("F1"); key("F3"); shot("overworld_f3", 15); key("F3"); key("F1")
    cmd("execute in minecraft:the_nether run spreadplayers 0 0 0 48 under 100 false Dev")
    time.sleep(20)
    cmd("execute as Dev at @s run tp @s ~ ~ ~ 180 10")
    cmd("execute at Dev run fill ~-12 ~ ~-32 ~12 ~12 ~-1 air")
    cmd("execute at Dev run fill ~-12 ~-1 ~-32 ~12 ~-1 ~-14 lava")
    cmd("execute at Dev run fill ~-3 ~ ~-10 ~-1 ~2 ~-8 glowstone")
    cmd("execute at Dev run fill ~4 ~ ~-12 ~6 ~3 ~-10 glass")
    time.sleep(30); shot("nether", 15)
    key("F1"); key("F3"); shot("nether_f3", 5); key("F3"); key("F1")
    cmd("execute in minecraft:the_end run fill -2 75 58 2 75 62 obsidian")
    cmd("execute in minecraft:the_end run tp Dev 0 76 60 180 5")
    time.sleep(45); shot("end", 15)
finally:
    log("stopping")
    if client.poll() is None:
        client.terminate()
        try: client.wait(30)
        except Exception: client.kill()
    try: cmd("stop"); server.wait(60)
    except Exception: server.kill()
    xvfb.terminate()
    if os.path.exists(log_path): shutil.copy(log_path, os.path.join(out, "latest.log"))
    log("done")
