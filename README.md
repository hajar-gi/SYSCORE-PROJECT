# SYSCORE-PROJECT
# SysDash — Tableau de bord système

Projet 1 du module Systèmes d'exploitation — Université Internationale de Rabat (UIR), ESIN.

**Équipe : SysCore**  
**Section : 1 TPE**  
**Encadré par : Pr. Ilias Tougui**  
**Année universitaire : 2026-2027**

### Membres de l'équipe

- Hajar El Gorgi
- Mohamed Amine Ahrar
- Mohamed Abou-lahcen
- Yasmine Chatabi

## Description et objectifs

SysDash est un tableau de bord interactif développé en Bash. Il permet d'observer le système Linux sans modifier sa configuration. Le projet met en pratique les commandes Linux et les notions étudiées dans le module de systèmes d'exploitation.

## Fonctionnalités principales

- Surveillance du CPU, de la RAM, du swap et de la charge du système.
- Affichage des processus, tri par CPU ou mémoire et rafraîchissement automatique.
- Analyse des logs : top 10 des adresses IP, erreurs HTTP 404 et échecs d'authentification.
- Audit des utilisateurs, des permissions, des fichiers SUID/SGID et de l'umask.
- Menu interactif, aide (`--help`), gestion des erreurs et sortie propre.

## Exécution

Prérequis : Linux ou WSL (Ubuntu conseillé), Bash, commandes Linux usuelles (awk, grep, sed, sort, uniq, ps, find, stat, sleep, clear).
Télécharger ou cloner le dépôt GitHub, puis ouvrir un terminal Linux ou WSL dans le dossier contenant ce README (la racine du projet) :

```bash
chmod +x code/sysdash.sh
bash -n code/sysdash.sh
./code/sysdash.sh --help
./code/sysdash.sh
```

Aucune installation supplémentaire ni privilège administrateur n'est normalement nécessaire pour le moniteur. Certains journaux et dossiers exigent des droits de lecture ; le script le signale. Ne pas modifier les droits des fichiers système pour les rendre lisibles.

## Utilisation

- **1 — Moniteur :** CPU global mesuré sur une seconde via `/proc/stat`, RAM et swap via `/proc/meminfo`, charge à 1/5/15 minutes via `/proc/loadavg`. `ps` interroge `/proc` pour lister les processus. Le pourcentage CPU de `ps` est une moyenne depuis le démarrage du processus, pas une mesure instantanée. Taper `c` puis Entrée pour trier par CPU, `m` puis Entrée pour trier par mémoire, `q` puis Entrée pour revenir au menu. Rafraîchissement environ toutes les 3 secondes.
- **2 — Logs :** Entrée pour choisir les fichiers proposés de `/var/log`, ou saisir un autre chemin. Le programme traite les journaux texte non compressés ; le format web attendu est le format access.log Apache/Nginx (IP en premier champ, statut HTTP après la requête entre guillemets). Il lit un fichier web et un fichier d'authentification à la fois. Les échecs sont comptés par lignes correspondant aux motifs, pas par tentatives uniques. Les journaux absents ou protégés sont signalés.
- **3 — Audit :** Entrée pour `/etc` ou saisir un autre dossier. Affiche les comptes locaux de `/etc/passwd`, leurs UID/GID, les permissions du dossier, les fichiers/dossiers accessibles en écriture à tous, les fichiers SUID/SGID dans le dossier et `/usr/bin`, `/usr/sbin`, ainsi que l'umask. Les recherches restent sur chaque système de fichiers de départ (`-xdev`) et affichent au maximum 20 résultats par catégorie ; les erreurs d'accès sont signalées. Un dossier avec sticky bit (1777) peut être légitime. L'audit ne change aucune permission.
- **0 — Quitter :** code 0. Argument invalide : 2. `Ctrl+C` : 130. SIGTERM : 143. Les fonctions signalent leurs erreurs au menu, qui reste utilisable.

## Démonstration des logs si WSL n'en contient pas

Les deux fichiers du dossier `demo-logs/` sont **fictifs**, uniquement destinés à vérifier le fonctionnement. Ils ne remplacent pas les journaux réels utilisés par défaut.

Lancer le script depuis la racine du projet, choisir 2, puis entrer :

```text
demo-logs/access.log
demo-logs/auth.log
```

Résultat attendu : IP `192.0.2.1` = 2 requêtes, deux autres IP = 1 requête chacune, 2 erreurs HTTP 404 et 2 lignes d'échec d'authentification.

Pour démontrer une permission faible sans toucher au système :

```bash
mkdir -p audit-demo
touch audit-demo/exemple.txt
chmod 666 audit-demo/exemple.txt
./code/sysdash.sh
```

Choisir 3 et saisir `audit-demo`. Le fichier `exemple.txt` doit être signalé avec la permission 666.

## Concepts du cours

- `/proc` : pseudo-système de fichiers exposant les informations du noyau.
- Charge moyenne : tâches exécutables ou en attente non interruptible, moyenne sur 1/5/15 minutes ; ce n'est pas un pourcentage CPU.
- RAM : mémoire physique ; swap : espace utilisé pour déplacer des pages mémoire.
- États des processus : R (exécution ou prêt), S (sommeil), D (attente non interruptible), T (arrêté), Z (zombie).
- `|` : pipe entre processus ; `2>/dev/null` redirige les erreurs (descripteur 2).
- BRE : expressions régulières de base de grep ; ERE : expressions étendues (`grep -E`, `awk`), avec `|`, `+`, `()` sans échappement.
- UID/GID : identifiants utilisateur et groupe ; octal : r=4, w=2, x=1, pour propriétaire/groupe/autres. Exemple 754 = rwxr-xr--.
- Umask : retire les bits des permissions demandées ; pour les valeurs usuelles 666/777, un masque 027 donne 640/750, et non une soustraction arithmétique.
- SUID (4000) : exécution avec l'identité effective du propriétaire lorsque le système l'autorise ; SGID (2000) : identité effective du groupe pour un exécutable, héritage du groupe pour un répertoire.
- `trap` : traitement de la sortie et des signaux INT/TERM.

## Vérifications réalisées

Le script a été exécuté dans un environnement Linux : syntaxe Bash, aide, argument invalide, menu, mesures réelles CPU/RAM/swap/charge/processus, tri CPU/mémoire, rafraîchissement automatique, logs fictifs avec résultats connus, logs vides et manquants, détection de permissions 666/SUID/SGID sur fichiers de test, umask 027, dossier absent, fin d'entrée, Ctrl+C et SIGTERM. Tous ces tests ont réussi. Les journaux réels de l'environnement de test étaient limités (pas de log d'authentification lisible). Le projet a également été testé sur WSL (Ubuntu) et les principales fonctionnalités fonctionnent correctement. Les résultats affichés peuvent varier selon la configuration et les journaux disponibles sur chaque système.

## Structure du projet

```text
SYSCORE-PROJECT/
├── code/
│   └── sysdash.sh
├── demo-logs/
│   ├── access.log
│   └── auth.log
├── README.md
├── report.pdf
└── demo.mp4
```

- `code/sysdash.sh` : code source Bash commenté.
- `demo-logs/` : fichiers fictifs pour les tests et la démonstration.
- `README.md` : présentation et instructions d'utilisation.
- `report.pdf` : rapport du projet.
- `demo.mp4` : vidéo de démonstration.
