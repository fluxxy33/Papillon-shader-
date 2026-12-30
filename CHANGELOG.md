# Changelog

## 1.1.3

- End : nouveau ciel, avec nébuleuse violette et bleue, rideaux d'aurores et étoiles
- End : la lueur des aurores glisse sur le sol, et les îles au bord de la distance d'affichage se fondent dans le ciel
- End : obsidienne et ombres violettes
- Lave : la surface ondule lentement comme un liquide épais, et la texture du jeu garde ses vraies couleurs au lieu d'être brûlée en jaune
- Tête dans la lave : même vue que dans le jeu sans shader
- Nether : un peu plus lumineux
- Overworld : aucun changement à part la lave
- Optimisations sans changement visible : aurores de l'End calculées sur un pixel sur 4 (et plus lisses), angles des ombres et de l'occlusion, reflets et rayons de soleil allégés

## 1.1.2

Grosse mise à jour : moteur réécrit de zéro (dossier `v2/`, la 1.0 reste dans `shaders/`).
- Nouvelle ambiance : journées claires et dorées, couchers roses, nuits bleu papillon avec aurores boréales
- Nuages : cumulus en 3D éclairés par le soleil, avec leur ombre au sol et leur reflet dans l'eau
- Eau : transparence turquoise, vagues, réfraction, reflets du décor, caustiques, lueurs bleues la nuit
- Lumière : ombres douces, ombres colorées à travers le verre teinté, rayons de soleil, lumière qui rebondit, occlusion ambiante
- Torche, lanterne ou bloc lumineux tenu en main : éclaire autour du joueur
- Pluie : sol mouillé et flaques qui reflètent le décor
- Lissage temporel (TAA), halo lumineux, prise en charge LabPBR
- Ambiances refaites pour le Nether et l'End
- Profils Rapide / Équilibré / Beau / Sublime

## 1.0.1 — 12/12/2026

- Brume de jour plus grise, moins bleu-violet (plus proche du gris acier)
- Entrées de grottes lointaines voilées par la brume (elles restaient noires)
- Nuages lointains sans scintillement près de l'horizon
- Nuages lointains un peu moins coûteux
- Nuages entièrement déterministes : plus aucun grain ni scintillement (tous les profils)
- Journée nettement plus sombre (exposition -37 %), nouveau thème « cinéma » doré en journée (lumière de fin d'après-midi)
- Nuages de jour bien moins lumineux ; bords lisses (pas fins dès qu'on entre dans un nuage), plus d'aspect pixelisé (nuit inchangée)
- Ombres un peu moins coûteuses (résultat identique)

## 1.0.0 — 12/12/2026

Première version publique.

- Ombres douces PCSS, ombres colorées à travers le verre teinté, caustiques, ombres des nuages
- Ciel physique (Rayleigh, Mie, ozone), nuages volumétriques 3D, rayons de lumière volumétriques
- Brume de jour façon « couche basse » gris-bleu ; nuit profonde et lisible
- Eau : vagues, réfraction, reflets en espace écran + ciel et nuages, traînée dorée au couchant
- Reflets à travers le verre teinté, dans les deux sens
- Sous l'eau : fenêtre de Snell, brouillard sans limite de couleur, puits de lumière
- Éclairage coloré des blocs lumineux (propagation en volume)
- Relief généré sur les textures vanilla (réglable), support LabPBR
- 4 profils (Faible, Moyen, Élevé, Ultra), Overworld, Nether et End
- Compatible Iris sur Minecraft 1.21.11 et 26.x
