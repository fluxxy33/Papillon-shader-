# Papillon Shaders — bot d'installation du serveur Discord

Tape `/do` : le bot **supprime tous les salons** (après une confirmation par bouton), puis crée tout le serveur :
- les rôles, avec leurs permissions ;
- les catégories et les salons ;
- les forums de bugs et de suggestions, avec leurs tags ;
- les règles, avec le bouton « I accept the rules » qui donne le rôle Member ;
- les messages de bienvenue, de téléchargement, de FAQ et de changelog.

## Installation (une seule fois)
1. https://discord.com/developers/applications → **New Application** (« Papillon Bot ») → onglet **Bot** → **Reset Token** → copie le token. Ne le montre à personne.
2. Onglet **OAuth2 → URL Generator** : coche `bot` et `applications.commands`, puis la permission **Administrator**. Ouvre l'URL générée et invite le bot sur ton serveur.
3. Dans ton serveur : *Paramètres → Rôles* → fais glisser le rôle du bot **tout en haut**. Sinon il ne peut pas gérer les rôles.
4. Ouvre `bot.py` avec le Bloc-notes, colle ton token entre les guillemets de `TOKEN = ""` (ligne 18), puis enregistre.
   ⚠️ Ne mets jamais ce fichier rempli sur GitHub (ton dépôt est public) et ne l'envoie à personne.
5. Dans PowerShell, va dans le dossier où se trouve `bot.py`, puis lance-le :
   ```
   pip install -U discord.py
   cd $HOME\Downloads
   python bot.py
   ```
6. Dans Discord, tape `/do` et confirme. Le rapport arrive en message privé.

Vérifier la structure sans se connecter : `python bot.py --plan`

## Rôles (du plus haut au plus bas)
| Rôle | Permissions |
|---|---|
| Admin | Administrateur (donné automatiquement à celui qui lance `/do`) |
| Moderator | Expulser, bannir, exclure temporairement, gérer messages, fils et pseudos, muter et déplacer en vocal, voir les logs |
| Developer | Poster dans INFO et BETA, @everyone, gérer messages et fils |
| Beta Tester | Accès à la catégorie BETA |
| Content Creator | Rôle d'affichage (couleur, séparé dans la liste) |
| Member | Donné par le bouton des règles : accès au serveur |

## Salons et qui peut quoi
| Catégorie | Qui voit | Qui écrit |
|---|---|---|
| 👋 START (welcome, rules) | tout le monde, même avant le bouton | admins seulement |
| 📢 INFO (announcements, changelog, downloads, faq) | Member | Developer, Moderator, Admin |
| 💬 COMMUNITY (general, screenshots (lent : 30 s), off-topic, bot-commands) | Member | Member |
| 🛠 SUPPORT (install-help, forums bug-reports et suggestions) | Member | Member (les tags Fixed, Planned, Done et Rejected sont réservés au staff) |
| 🧪 BETA (beta-announcements, beta-builds, beta-feedback) | Beta Tester, Developer, Moderator | builds et annonces : Developer ; feedback : tous les testeurs |
| 🔊 VOICE (General, Gaming) | Member | Member |
| 🛡 STAFF (staff-chat, mod-logs, Staff Voice) | Moderator et Developer (mod-logs : modérateurs seulement, lecture seule) | staff |

Les forums et le salon d'annonces demandent le mode **Communauté** : le bot l'active tout seul. Si Discord refuse, les forums deviennent des salons texte et le rapport l'indique.

Les liens Modrinth et CurseForge sont en haut de `bot.py` (`MODRINTH_URL`, `CURSEFORGE_URL`) : corrige-les une fois les projets validés.
