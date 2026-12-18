# Papillon Shaders 2.0

Grosse mise à jour de Papillon Shaders : moteur réécrit de zéro, pensé d'abord pour les **fps**, avec une
nouvelle ambiance : journées pastel et dorées, couchers roses, nuits bleu papillon avec **aurores boréales**.

## Ce qui la rend rapide
- Éclairage calculé pendant le dessin des blocs (pas de passe d'éclairage plein écran séparée).
- Ombres : 4 lectures avec filtrage matériel (pénombre douce, coût minime).
- Ciel, nuages et aurore dessinés par des formules (aucune marche de rayons volumétrique).
- Exposition fixe selon l'heure (pas de mesure de l'image), halo lumineux tiré des niveaux de réduction.
- Nether et End : carte d'ombre désactivée.

Sur le banc de rendu du dépôt (même scène, rendu logiciel) : environ **2,4× plus rapide** que la 1.0.

## Effets
Ombres douces, plantes qui ondulent, feuillage translucide en contre-jour, eau turquoise avec réfraction,
absorption, reflets en espace écran et caustiques au fond, ombres colorées du verre teinté, nuages peints, étoiles, lune avec phases, aurore boréale, rayons de
soleil, brume colorée par le ciel, halo lumineux, étalonnage doré.

## Profils
Rapide, Équilibré, Beau (par défaut), Sublime : premier bouton du menu du pack.

## Installation
Glisser `Papillon-Shaders-2.0.zip` dans `.minecraft/shaderpacks/` (Iris, Minecraft 1.21.11 et 26.x).

Licence : voir `LICENSE` (tous droits réservés).
