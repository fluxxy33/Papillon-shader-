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
| planche_6.jpg | soleil et lune en gros plan (longue-vue ×10) : soleil à midi, au couchant, pleine lune, dernier quartier |

Tableau des mesures et classement par scène : à venir (grotte, intérieur, forêt, pluie, soleil et lune en cours de capture).
