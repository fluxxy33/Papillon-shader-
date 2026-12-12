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

## Rôles (du plus haut au plus bas, rangés automatiquement sous le rôle du bot)
| Rôle | Permissions |
|---|---|
| Creator | Administrateur, bleu papillon. Donné à celui qui lance `/do` |
| Admin | Administrateur |
| Moderator | Expulser, bannir, exclure temporairement, gérer messages, fils et pseudos, muter et déplacer en vocal, voir les logs |
| Support | Gère les messages et les fils dans SUPPORT, voit le staff-chat |
| Developer | Poste dans INFO et BETA, peut mentionner @everyone et les rôles, gère messages et fils |
| VIP | Accès au salon vip-lounge (les boosters Nitro aussi, si le rôle booster existe) |
| Beta Tester | Accès à la catégorie BETA |
| Content Creator | Rôle d'affichage (couleur, séparé dans la liste) |
| Updates Ping / Beta Ping | Pris par les membres avec les boutons du salon roles |
| Member | Donné par le bouton des règles (membre ayant accepté les règles) |

## Permissions vérifiées salon par salon
Légende : **W** = voit et écrit, **r** = lecture seule, **-** = ne voit pas. Creator et Admin ont tout.
Les salons publics sont ouverts à **@everyone** : c'est obligatoire pour l'Accueil Discord (Onboarding), qui demande au moins 7 salons par défaut, dont 5 où tout le monde peut écrire. Le bot le configure tout seul.

| Salon | Tout le monde | Beta Tester | Support | Moderator | Developer | VIP |
|---|---|---|---|---|---|---|
| welcome, rules | r | r | r | r | r | r |
| announcements, changelog, downloads, faq, roles | r | r | r | W | W | r |
| general, screenshots (lent : 30 s), off-topic, bot-commands | W | W | W | W | W | W |
| vip-lounge | - | - | - | - | - | W |
| questions, install-help, forums bug-reports et suggestions | W | W | W + modère | W | W | W |
| beta-announcements, beta-builds | - | r | - | W | W | - |
| beta-feedback | - | W | - | W | W | - |
| General, Gaming (vocal) | W | W | W | W | W | W |
| staff-chat, Staff Voice | - | - | W | W | W | - |
| mod-logs | - | - | - | r | - | - |

Le bouton des règles donne le rôle **Member** : c'est une confirmation, pas un verrou. Le bot configure aussi l'**Accueil Discord** : les salons par défaut et 2 questions de personnalisation (« What brings you here? », qui ouvre les salons adaptés, et « Which notifications? », qui donne Updates Ping ou Beta Ping). Le **Guide du serveur** (étape 4) ne peut pas être réglé par un bot : fais-le à la main dans *Paramètres du serveur → Accueil*.

Les tags Fixed, Planned, Done et Rejected des forums sont réservés au staff.

Les forums et le salon d'annonces demandent le mode **Communauté** : le bot l'active tout seul. Si Discord refuse, les forums deviennent des salons texte et le rapport l'indique.

Les liens Modrinth et CurseForge sont en haut de `bot.py` (`MODRINTH_URL`, `CURSEFORGE_URL`) : corrige-les une fois les projets validés.
