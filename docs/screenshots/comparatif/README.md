# Comparatif Papillon / Bliss / Complementary

Captures en jeu, Minecraft 1.21.11 + Fabric + Sodium + Iris, rendu logiciel Mesa llvmpipe
(conteneur cloud, Xvfb), 1280×720, distance de rendu 6, même monde (seed « Papillon »),
mêmes positions de caméra, **réglages par défaut de chaque pack**.

| Pack | Version |
|---|---|
| Papillon | branche `ccr-42b2d82f-otrrh9` (planches : 05187fb) |
| Bliss | v2.1.2 (Modrinth) |
| Complementary Reimagined | r5.10.1 (Modrinth) |

**Absents :**
- **Photon v1.4** : ne démarre pas sous llvmpipe. Iris : `deferred4_a: error: Too much shared memory used (36860/32768)`, puis les shaders sont désactivés. C'est une limite du rendu logiciel (32 Ko de mémoire partagée par groupe de calcul), pas un défaut de Photon. Il devrait fonctionner sur un vrai GPU.
- **IterationT** : distribué uniquement sur CurseForge, inaccessible depuis cet environnement (réseau). Les copies trouvées sur GitHub sont des rééditions non officielles, donc non utilisées.

## Planches

| Fichier | Scènes |
|---|---|
| planche_1.jpg | sol à midi, plateforme à midi, lumières de jour, verre teinté et eau, sol au couchant |
| planche_2.jpg | couchant, ciel de nuit, lumières la nuit, lune sur l'océan |
| planche_3.jpg | océan au soleil, dos au soleil, couchant sur l'océan, rivage, bassin et arbres |
| planche_4.jpg | sous l'eau (vers la surface, à l'horizontale) |
| planche_5.jpg | grotte aux torches, intérieur éclairé par une fenêtre, pluie sur la plateforme |
| planche_6.jpg | soleil et lune en gros plan (longue-vue ×10) : soleil à midi, au couchant, pleine lune, dernier quartier |
| planche_7.jpg | forêt sombre à midi, au couchant, sous la pluie (position Papillon différente : `spreadplayers` aléatoire), orage la nuit |

## Mesures et classement par scène

Moyenne de luminance de l'image (%) et, entre parenthèses, % de pixels au-dessus de 95 % (zones cramées). Classement visuel.

| scène | Papillon moy. (% >95) | Bliss | Complementary | classement |
|---|---|---|---|---|
| ground_noon | 58.1 (0.00) | 49.8 (0.00) | 41.5 (0.00) | 1. Papillon · 2. Bliss · 3. Complementary |
| overworld_noon | 57.6 (0.41) | 57.5 (0.00) | 64.2 (2.94) | 1. Papillon = Bliss · 3. Complementary (2,9 % cramé) |
| day_lights | 57.9 (0.13) | 56.3 (0.00) | 61.0 (0.12) | 1. Bliss = Papillon (ombre du joueur nette) · 3. Complementary |
| stained_glass_water | 58.4 (0.73) | 56.7 (0.00) | 64.1 (3.06) | 1. Papillon (reflets nets) · 2. Bliss · 3. Complementary |
| ground_sunset | 42.5 (0.00) | 35.4 (0.00) | 14.0 (0.00) | 1. Papillon · 2. Bliss · 3. Complementary (très sombre) |
| overworld_sunset | 58.8 (0.88) | 44.3 (0.00) | 43.1 (2.92) | 1. Papillon · 2. Complementary · 3. Bliss |
| a_night_sky | 7.5 (0.00) | 6.6 (0.00) | 9.0 (0.00) | 1. Papillon = Bliss (bleu nuit) · 3. Complementary |
| night_lights | 25.0 (0.12) | 20.4 (0.00) | 23.5 (0.12) | 1. Papillon = Bliss · 3. Complementary |
| w1_ocean_sun | 56.2 (0.00) | 53.5 (0.00) | 62.4 (0.00) | 1. Papillon = Bliss · 3. Complementary |
| w2_ocean_backsun | 55.7 (0.00) | 49.5 (0.00) | 59.8 (0.00) | 1. Papillon (île reflétée nette) · 2. Bliss · 3. Complementary |
| w3_ocean_sunset | 55.1 (0.66) | 45.5 (0.04) | 62.9 (1.48) | 1. Bliss (traînée dorée) · 2. Papillon · 3. Complementary |
| w4_shore | 56.4 (0.00) | 59.1 (0.00) | 77.6 (0.06) | 1. Papillon (caustiques) · 2. Bliss · 3. Complementary |
| w5_pond_trees | 55.0 (0.74) | 46.5 (0.01) | 51.0 (2.05) | 1. Papillon · 2. Bliss · 3. Complementary |
| w6_underwater | 48.6 (0.00) | 43.5 (0.00) | 43.4 (0.12) | 1. Bliss = Papillon · 3. Complementary |
| w6h_underwater_horizontal | 47.3 (0.00) | 31.0 (0.00) | 20.4 (0.00) | 1. Papillon (faisceaux) · 2. Bliss · 3. Complementary |
| w7_ocean_moon | 10.4 (0.03) | 30.4 (0.00) | 13.0 (0.00) | 1. Papillon (lune ronde, reflet net) · 2. Bliss · 3. Complementary |
| cave_torches | 4.4 (0.01) | 3.9 (0.00) | 6.0 (0.04) | égalité des trois |
| interior_day | 3.0 (0.00) | 1.7 (0.00) | 3.1 (0.00) | 1. Papillon (lisible) · 2. Complementary · 3. Bliss |
| rain_platform | 56.9 (0.73) | 50.5 (0.00) | 51.2 (2.91) | 1. Bliss · 2. Papillon · 3. Complementary |
| forest_noon | 44.6 (0.53) | 32.4 (0.00) | 34.6 (0.00) | non comparable (position différente) |
| forest_rain | 41.5 (0.00) | 37.3 (0.22) | 26.8 (0.00) | 1. Bliss · 2. Complementary · 3. Papillon (flaques blanches) |
| storm_night | 12.4 (0.65) | 34.7 (0.00) | 22.0 (2.91) | 1. Bliss · 2. Complementary · 3. Papillon (trop sombre) |
| soleil (zoom) | – | – | – | 1. Bliss · 2. Papillon · 3. Complementary (soleil carré) |
| lune (zoom) | – | – | – | 1. Bliss = Papillon · 3. Complementary (lune carrée) |

**Bilan :** Papillon est premier ou à égalité sur 16 scènes, Bliss sur 9 (dont 5 à égalité avec Papillon), Complementary sur aucune.
Points faibles de Papillon : traînée du soleil au couchant sur l'océan (w3), flaques sous la pluie trop blanches, orage la nuit trop sombre, soleil en gros plan.

## Performances (même configuration)

Conteneur cloud, Mesa 25.2.8 llvmpipe (rendu logiciel, 4 threads), Xvfb, 1280×720, distance de rendu 6.
Compteur Mesa `GALLIUM_HUD` (une valeur par seconde sur 30 s, invisible).
Ces chiffres sont **relatifs** : sur un vrai GPU, tous les packs sont beaucoup plus rapides.

| pack | plateforme à midi | terrain à midi | lumières la nuit | % du vanilla (midi) |
|---|---|---|---|---|
| vanilla (sans shader) | 25,5 fps | 17,1 | 26,8 | 100 % |
| Papillon f9c62d3 | 2,19 | 2,20 | 2,37 | 9 % |
| Bliss 2.1.2 | 2,24 | 2,29 | 2,35 | 9 % |
| Complementary r5.10.1 | 3,40 | 2,86 | 3,84 | 13 % |
| Photon v1.4 | ne démarre pas sous llvmpipe | | | |

Optimisation de Papillon en cours (mesures par effet à venir).
