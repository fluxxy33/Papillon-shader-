# 🦋 Papillon Shaders

Shaderpack pour **Minecraft Java Edition**, pensé pour être magnifique tout en restant fluide.
Conçu pour **Iris** (avec Sodium) sur **1.21.11** et les versions **26.x**. Version actuelle : **1.0.0** (voir [CHANGELOG](CHANGELOG.md)).

## Installation

1. Installer [Iris](https://irisshaders.dev) (il installe Sodium automatiquement) pour votre version de Minecraft.
2. Télécharger `Papillon-Shaders.zip` (à la racine de ce dépôt) **sans le décompresser**.
3. Le placer dans le dossier `.minecraft/shaderpacks/`.
4. En jeu : *Options → Vidéo → Packs de shaders* → choisir **Papillon-Shaders**.

> Pour recréer le zip après une modification : `python3 tools/package.py`

## Effets

**Lumière & ombres**
- Ombres douces réalistes (PCSS) : nettes au contact, floues avec la distance
- Ombres **colorées** à travers le verre teinté, **caustiques** sous l'eau, ombres des nuages
- Occlusion ambiante (SSAO) + AO vanilla dosée
- Lumière qui traverse les feuilles et l'herbe (diffusion sous-surfacique)
- Blocs lumineux qui brillent vraiment (lave, glowstone, torches, lanternes, froglights...)
- Objet lumineux tenu en main = lumière dynamique

**Ciel & atmosphère**
- Ciel physique (diffusion Rayleigh, Mie et ozone) : couchers de soleil rouge-orangé, crépuscules bleutés
- Nuages volumétriques 3D avec diffusion de la lumière
- Rayons de lumière volumétriques (god rays), plus denses au lever / coucher du soleil
- Étoiles scintillantes qui tournent avec le ciel, lune vanilla conservée
- Brouillard atmosphérique, brouillard d'horizon, ambiances du Nether et de l'End (ciel violet étoilé)

**Eau**
- Vagues procédurales, réfraction, absorption de la lumière selon la profondeur
- Reflets en espace écran (le décor se reflète) + reflets du ciel et des nuages
- Couleur de l'eau qui suit le biome (marais, océans chauds...)
- Ronds de pluie à la surface
- Sous l'eau : fenêtre de Snell, brouillard, rayons de lumière
- **Fonctionne à travers le verre teinté**, dans les deux sens

**Météo & matériaux**
- Sol mouillé et flaques réfléchissantes sous la pluie (pas dans les déserts ni les biomes enneigés)
- Support des packs de textures **PBR (LabPBR)** : relief, brillance, métaux, émission
- Herbe, fleurs et feuilles qui ondulent au vent

**Image**
- Anti-aliasing temporel (TAA) sans traînées + netteté adaptative
- Exposition automatique (l'œil s'adapte entre une grotte et le plein soleil)
- Vision nocturne bleutée (effet Purkinje), bloom, rendu filmique AgX (ou ACES / Reinhard)

## Profils de performance

Dans le menu du shader, choisir un profil : **Faible**, **Moyen**, **Élevé** (par défaut), **Ultra**.
Tous les réglages sont ensuite ajustables un par un (menu en français et en anglais).

Si le jeu rame, dans l'ordre : baisser la *Résolution des ombres*, la *Qualité des nuages*,
puis désactiver la *SSAO*.

## Limites connues

- Pensé pour **Iris**. OptiFine (1.21.x) devrait fonctionner mais n'est pas la cible principale.
- Distant Horizons / Voxy ne sont pas pris en charge (les chunks lointains ne recevront pas les effets).
- Le verre **non teinté** de Minecraft est un bloc « découpé » : il n'a pas de reflets.

## Structure du projet

```
shaders/
  lib/           bibliothèques partagées (atmosphère, ombres, eau, nuages, éclairage...)
  program/       code des programmes (un fichier = un programme, avec VSH/FSH)
  *.vsh/*.fsh    points d'entrée générés (Overworld), world-1/ = Nether, world1/ = End
  block.properties, item.properties, entity.properties, shaders.properties, lang/
tools/
  generate.py    régénère les points d'entrée .vsh/.fsh
  validate.py    compile et lie tous les programmes (glslangValidator)
  package.py     crée le zip installable
  preview/       mini-émulateur du pipeline Iris (OpenGL logiciel) pour tester en images
```

Pipeline de rendu : `shadow` → `prepare` (table du ciel) → gbuffers (G-buffer) → `deferred`
(éclairage, ciel, nuages) → `gbuffers_water` (eau et verre) → `composite` (brouillards, rayons)
→ `composite1` (TAA) → `composite2` (bloom, exposition) → `final` (tonemapping).

## Papillon Shaders 2.0 (en préparation)

Grosse mise à jour : moteur réécrit de zéro dans `v2/` (la 1.0 reste dans `shaders/` pour l'instant),
≈2,4× plus rapide sur le banc de rendu, nouvelle ambiance : jours pastel dorés, couchers roses, nuits bleu
papillon avec aurore boréale et eau bioluminescente, caustiques, ombres colorées du verre.
Voir `v2/README.md`. Paquet : `python3 tools/package.py v2` → `Papillon-Shaders-2.0.zip`.

## Licence

Tous droits réservés : voir [LICENSE](LICENSE). Utilisation libre pour jouer et faire des vidéos ; toute copie, modification ou redistribution du code ou du pack est interdite sans autorisation écrite.
