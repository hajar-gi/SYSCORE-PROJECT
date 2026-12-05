#!/usr/bin/env bash
# SysDash - Tableau de bord système Linux
# Projet de Systèmes d'exploitation - UIR

export LC_ALL=C
set -o pipefail

# 1 et 5. Arguments et sortie propre
trap 'echo; echo "SysDash : fermeture."' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

case $#:$1 in
    0:) ;;
    1:--help) echo "Usage : $0 [--help]"
              echo "Menu : moniteur, analyse des logs, audit des permissions."
              exit 0 ;;
    *) echo "Argument invalide. Utilisez --help." >&2; exit 2 ;;
esac

# Vérifier les commandes et fichiers nécessaires.
for cmd in awk grep sed sort uniq ps find stat sleep clear; do
    command -v "$cmd" >/dev/null || { echo "Commande absente : $cmd" >&2; exit 1; }
done
for fichier in /proc/stat /proc/meminfo /proc/loadavg /etc/passwd; do
    [[ -r "$fichier" ]] || { echo "Fichier inaccessible : $fichier" >&2; exit 1; }
done

# 2. Moniteur : temps CPU total et temps inactif (idle + iowait).
cpu_ticks() {
    awk '/^cpu / {total=0; for(i=2;i<=9;i++) total+=$i; printf "%.0f %.0f\n", total, $5+$6; exit}' /proc/stat
}

moniteur() {
    local tri=pcpu touche rc total1 idle1 total2 idle2
    while true; do
        read -r total1 idle1 < <(cpu_ticks) || return 1
        sleep 1
        read -r total2 idle2 < <(cpu_ticks) || return 1
        if [[ -t 1 && -n $TERM && $TERM != dumb ]]; then clear; fi
        echo "===== MONITEUR SYSTEME ====="
        # Utilisation CPU sur une seconde, pas depuis le démarrage.
        awk -v t1="$total1" -v t2="$total2" -v i1="$idle1" -v i2="$idle2" \
            'BEGIN {if(t2>t1) printf "CPU : %.1f%%\n", 100*(1-(i2-i1)/(t2-t1)); else print "CPU : indisponible"}'
        # RAM disponible : inclut la mémoire récupérable par Linux.
        awk '/^MemTotal:/ {t=$2} /^MemAvailable:/ {a=$2}
             /^SwapTotal:/ {s=$2} /^SwapFree:/ {f=$2}
             END {printf "RAM : %.0f / %.0f MiB\n", (t-a)/1024, t/1024;
                  printf "Swap : %.0f / %.0f MiB\n", (s-f)/1024, s/1024}' /proc/meminfo || return 1
        awk '{print "Charge (1, 5, 15 min) :", $1, $2, $3}' /proc/loadavg || return 1
        echo "--- Top 10 processus (tri : $tri) ---"
        # ps lit /proc et affiche PID, utilisateur, état, %CPU et %MEM.
        ps -eo pid,user,stat,pcpu,pmem,comm --sort="-$tri" | sed -n '1,11p' || return 1
        echo "Etats : R=actif, S=sommeil, D=attente E/S, T=arrete, Z=zombie"
        echo "c=tri CPU | m=tri RAM | q=menu | rafraichissement automatique"
        # Attente de 2 secondes, puis nouvelle mesure CPU.
        read -r -t 2 touche
        rc=$?
        if (( rc > 128 )); then continue; fi  # délai écoulé
        if (( rc != 0 )); then return 0; fi   # fin de l'entrée
        case "$touche" in
            c) tri=pcpu ;;
            m) tri=pmem ;;
            q) return 0 ;;
        esac
    done
}

# 3. Logs : choisir le premier fichier standard lisible, non vide si possible.
log_defaut() {
    local f
    for f in "$@"; do [[ -f $f && -r $f && -s $f ]] && { echo "$f"; return 0; }; done
    for f in "$@"; do [[ -f $f && -r $f ]] && { echo "$f"; return 0; }; done
    return 1
}

# grep retourne 1 s'il ne trouve aucune ligne : ce n'est pas une erreur ici.
compter() {
    local resultat rc
    resultat=$(grep -Eic -- "$1" "$2")
    rc=$?
    if (( rc > 1 )); then return "$rc"; fi
    echo "$resultat"
}

logs() {
    local web auth chemin nombre erreur=0
    web=$(log_defaut /var/log/apache2/access.log /var/log/nginx/access.log)
    auth=$(log_defaut /var/log/auth.log /var/log/secure /var/log/syslog)
    read -r -p "Log web [${web:-aucun}] (Entree=defaut) : " chemin || return 1
    web=${chemin:-$web}
    read -r -p "Log auth [${auth:-aucun}] (Entree=defaut) : " chemin || return 1
    auth=${chemin:-$auth}
    # Préfixer les chemins relatifs pour éviter leur lecture comme options.
    [[ -z $web || $web = /* ]] || web="./$web"
    [[ -z $auth || $auth = /* ]] || auth="./$auth"

    if [[ -n $web && -f $web && -r $web ]]; then
        echo "--- Top 10 IP ($web) ---"
        # Format access.log standard : adresse IP dans le premier champ.
        awk '$1 ~ /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$/ || ($1 ~ /:/ && $1 ~ /^[0-9a-fA-F:.]+$/) {print $1}' "$web" |
            sort | uniq -c | sort -nr | sed -n '1,10p' || erreur=1
        if nombre=$(compter '"[[:space:]]+404([[:space:]]|$)' "$web"); then
            echo "Erreurs HTTP 404 : $nombre"
        else erreur=1; fi
    else
        echo "Log web absent ou non lisible." >&2; erreur=1
    fi

    if [[ -n $auth && -f $auth && -r $auth ]]; then
        # Nombre de lignes correspondant à un échec (pas forcément des tentatives uniques).
        if nombre=$(compter 'failed password|authentication failure|failed publickey|failed login' "$auth"); then
            echo "Echecs d'authentification (lignes) : $nombre"
        else erreur=1; fi
    else
        echo "Log auth absent ou non lisible." >&2; erreur=1
    fi
    return "$erreur"
}

# 4. Audit en lecture seule : ne modifie aucun fichier ni permission.
# Limiter l'affichage à 20 résultats sans interrompre find.
afficher_resultats() {
    awk 'NR<=20 {print} END {if(NR==0) print "Aucun resultat visible"; if(NR>20) print "Total :", NR, "(20 affiches)"}'
}

audit() {
    local dossier masque erreur=0
    read -r -p "Dossier a auditer [/etc] : " dossier || return 1
    dossier=${dossier:-/etc}
    [[ $dossier = /* ]] || dossier="./$dossier"
    [[ -d $dossier && -r $dossier && -x $dossier ]] || { echo "Dossier inaccessible." >&2; return 1; }
    echo "--- Comptes : nom / UID / GID (/etc/passwd) ---"
    awk -F: '{printf "%s\t%s\t%s\n", $1,$3,$4}' /etc/passwd || return 1
    echo "--- Permissions du dossier : octal / symbolique / proprietaire ---"
    stat -c '%a %A %U:%G %n' -- "$dossier" || erreur=1
    echo "--- Permissions faibles : ecriture autorisee a others ---"
    find "$dossier" -xdev \( -type f -o -type d \) -perm -0002 -printf '%m %u:%g %p\n' 2>/dev/null |
        afficher_resultats || { echo "Recherche partielle : acces refuse ou autre erreur." >&2; erreur=1; }
    echo "Attention : un dossier partage avec sticky bit (1777) peut etre normal."
    echo "--- Fichiers SUID (dossier audite + /usr/bin + /usr/sbin) ---"
    find "$dossier" /usr/bin /usr/sbin -xdev -type f -perm -4000 -printf '%m %p\n' 2>/dev/null |
        afficher_resultats || { echo "Recherche SUID partielle." >&2; erreur=1; }
    echo "--- Fichiers SGID (memes dossiers) ---"
    find "$dossier" /usr/bin /usr/sbin -xdev -type f -perm -2000 -printf '%m %p\n' 2>/dev/null |
        afficher_resultats || { echo "Recherche SGID partielle." >&2; erreur=1; }
    masque=$(umask)
    echo "Umask actuel : $masque ($(umask -S))"
    printf 'Permissions de creation usuelles : fichier %03o, dossier %03o\n' \
        "$((0666 & ~8#$masque))" "$((0777 & ~8#$masque))"
    echo "Exemple octal : rwxr-xr-- = (4+2+1)(4+0+1)(4+0+0) = 754"
    return "$erreur"
}

# 1. Menu principal : chaque fonction revient au menu.
while true; do
    printf '\n===== SYSDASH =====\n1. Moniteur systeme\n2. Analyse des logs\n3. Audit des permissions\n0. Quitter\n'
    read -r -p "Votre choix : " choix || exit 0
    case "$choix" in
        1) moniteur || echo "Moniteur : erreur." >&2 ;;
        2) logs || echo "Analyse incomplete." >&2 ;;
        3) audit || echo "Audit incomplet." >&2 ;;
        0) exit 0 ;;
        *) echo "Choix invalide." >&2 ;;
    esac
done
