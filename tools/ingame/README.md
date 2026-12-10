# Banc de test en jeu (sans écran, sans GPU)

Lance un vrai client Minecraft + Fabric + Sodium + Iris avec le pack, sous Xvfb
et Mesa llvmpipe (OpenGL 4.5 logiciel), le fait entrer dans un monde sans
intervention humaine et prend des captures (midi, coucher de soleil, nuit,
eau/verre, ciel, Nether, End, écrans F3).

## Principe

- `setup_mc.py` télécharge le client, ses bibliothèques et ressources
  (piston-meta / resources.download.minecraft.net), le chargeur Fabric
  (meta.fabricmc.net) et Fabric API, Sodium et Iris (API Modrinth), ainsi que le
  serveur dédié de la même version.
- `run_test.py` démarre un serveur dédié local (mode hors ligne, créatif,
  liste blanche désactivée), puis le client sous Xvfb avec
  `--quickPlayMultiplayer localhost:25565`. Les commandes (`/time set`, `/fill`,
  `/execute in ...`) passent par la console du serveur ; F1/F2/F3 sont envoyées
  à la fenêtre avec `xdotool`. Les captures et `latest.log` sont copiés dans le
  dossier de sortie.

## Prérequis

```sh
apt-get install -y xvfb mesa-utils xdotool imagemagick glslang-tools
apt-get install -y openjdk-21-jre   # 1.21.x
apt-get install -y openjdk-25-jre   # 26.x
```

## Utilisation

```sh
python3 tools/package.py
python3 tools/ingame/setup_mc.py 1.21.11 /tmp/mc/1.21.11
python3 tools/ingame/run_test.py /tmp/mc/1.21.11 Papillon-Shaders.zip \
    /usr/lib/jvm/java-21-openjdk-amd64/bin/java /tmp/sortie-1.21.11

python3 tools/ingame/setup_mc.py 26.4 /tmp/mc/26.4
python3 tools/ingame/run_test.py /tmp/mc/26.4 Papillon-Shaders.zip \
    /usr/lib/jvm/java-25-openjdk-amd64/bin/java /tmp/sortie-26.4
```

Chaque passe dure environ 6 minutes sous llvmpipe (4 cœurs). Le dossier de
sortie contient `*.png`, `latest.log` (client), `server.log` et `driver.log`.
Pour relire les messages d'Iris :

```sh
grep -nE "WARN|ERROR" /tmp/sortie-1.21.11/latest.log | grep -viE "authlib|refmap|minecraftservices"
```

## Pièges rencontrés

- **26.x : « Couldn't find matching GLX visual »** — le client 26.x (SDL3) exige
  un framebuffer sRGB, que le GLX de Xvfb ne propose pas. `run_test.py` force
  EGL (`SDL_VIDEO_FORCE_EGL=1`), ce qui règle le problème avec Mesa.
- **26.x : « You are not white-listed »** — le serveur active la liste blanche
  par défaut ; `white-list=false` est écrit dans `server.properties`.
- Les erreurs réseau vers `sessionserver.mojang.com`, `api.minecraftservices.com`
  etc. sont normales (mode hors ligne) et sans rapport avec le pack.
- `glslangValidator` (`tools/validate.py`) ne voit pas le code qu'Iris injecte
  (terrain Sodium, par ex. `signNotZero`) : seul ce test en jeu détecte ces
  collisions de noms.
