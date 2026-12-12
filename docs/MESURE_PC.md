# Mesurer les fps sur ton PC (Papillon vs Bliss vs Complementary)

À coller dans une session Claude Code ouverte sur ton PC (dossier « papillon shader »), ou à suivre à la main.

## Préparation
1. Minecraft 1.21.11 + Iris (même version pour les trois packs), plein écran, même résolution.
2. Réglages vidéo identiques pour les trois : distance de rendu 12, V-Sync **off**, fps max **illimité**.
3. Packs : `Papillon-Shaders.zip` (branche `ccr-42b2d82f-otrrh9`), Bliss et Complementary **en réglages par défaut**.
4. Un monde créatif, `/gamerule doDaylightCycle false`, `/weather clear`.

## Les 4 vues (même endroit, même direction pour les 3 packs)
| Vue | Commande | Où regarder |
|---|---|---|
| Midi plaine | `/time set 6000` | horizon avec terrain et arbres |
| Midi océan | `/time set 6000` | horizon de l'océan |
| Nuit torches | `/time set 18000` | une zone avec 10-20 torches et un peu de lave |
| Coucher | `/time set 12500` | vers le soleil |

Astuce : `/tp @s X Y Z yaw pitch` avec les mêmes valeurs pour chaque pack.

## Mesure
- Après chaque changement de pack ou de vue, attendre 10 s (chargement, exposition).
- Lire les fps moyens sur 20 s (F3, ou l'overlay de la carte graphique) : noter une moyenne, pas un pic.
- Ordre : Papillon → Bliss → Complementary → Papillon (le 2e passage vérifie que le PC n'a pas dérivé).

## À renvoyer
Un tableau `vue | Papillon | Bliss | Complementary`, plus le nom de la carte graphique.
