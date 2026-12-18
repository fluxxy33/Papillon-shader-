# Changelog

## 2.0 — en préparation

Grosse mise à jour : moteur réécrit de zéro (dossier `v2/`, la 1.0 reste disponible pour l'instant).
- Éclairage à l'écriture, ombres à filtrage matériel, ciel/nuages/aurore analytiques : ~2,4× plus rapide sur le banc de rendu
- Nouvelle ambiance : jours pastel dorés, couchers roses, nuits bleu papillon avec aurore boréale
- Eau : réfraction, absorption turquoise, reflets en espace écran, bioluminescence la nuit, caustiques au fond
- Ombres colorées à travers le verre teinté
- Nuages peints volumineux + voile de cirrus
- Prise en charge LabPBR (normal maps, reflets du ciel et du soleil sur les surfaces lisses et le métal)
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
