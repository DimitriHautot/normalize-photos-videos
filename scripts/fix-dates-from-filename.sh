#!/usr/bin/env bash
#
# Restaure les dates EXIF/QuickTime mises à 0 à partir du nom de fichier.
#
# Noms attendus (ceux produits par les scripts 4 et 5a) :
#   2019-07-14-15h32m08.jpg
#   2019-07-14-15h32m08.123.jpg       (millisecondes)
#   2019-07-14-15h32m08.123-1.jpg     (suffixe de doublon)
#   2019-07-14-15h32m08.mov
#
# - Ne touche qu'aux fichiers dont le nom correspond ET dont la date est absente ou à 0.
# - L'heure du nom est considérée comme l'heure locale du fuseau $TZ (par défaut
#   Europe/Brussels) ; le décalage horaire (+01:00 / +02:00) est calculé pour chaque
#   date, heure d'été comprise.
# - exiftool garde une copie "<fichier>_original" : vérifie, puis supprime-les avec
#   exiftool -delete_original! <dossier>
#
# Options :
#   -v, --verbose   affiche, pour chaque fichier modifié, l'ancienne et la nouvelle
#                   valeur de chaque date (vidéos : en heure locale).
#   -n, --dry-run   simulation : liste les fichiers à modifier sans rien écrire
#                   (avec --verbose : affiche aussi les valeurs).
#
# Usage : ./fix-dates-from-filename.sh [-v|--verbose] [-n|--dry-run] <dossier>

set -euo pipefail

usage() { echo "Usage: $0 [-v|--verbose] [-n|--dry-run] <dossier>" >&2; exit 1; }

verbose=0; dry_run=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    -v|--verbose) verbose=1; shift ;;
    -n|--dry-run) dry_run=1; shift ;;
    --) shift; break ;;
    -*) echo "Option inconnue : $1" >&2; usage ;;
    *) break ;;
  esac
done
[[ $# -eq 1 && -n "$1" ]] || usage
dir="$1"
export TZ="${TZ:-Europe/Brussels}"

args_dir="$(mktemp -d)"
trap 'rm -f "$args_dir"/*; rmdir "$args_dir"' EXIT

# Expressions communes
DATE='${FileName;s/^(\d{4})-(\d\d)-(\d\d)-(\d\d)h(\d\d)m(\d\d).*/$1:$2:$3 $4:$5:$6/}'
SUBSEC='${FileName;$_ = /^\d{4}-\d\d-\d\d-\d\dh\d\dm\d\d\.(\d{3})/ ? $1 : undef}'
OFFSET='${FileName;require POSIX;my @a=/^(\d{4})-(\d\d)-(\d\d)-(\d\d)h(\d\d)m(\d\d)/;$_=POSIX::strftime("%z",localtime(POSIX::mktime($a[5],$a[4],$a[3],$a[2],$a[1]-1,$a[0]-1900,0,0,-1)));s/(\d\d)$/:$1/}'
NAME_OK='$FileName =~ /^\d{4}-\d\d-\d\d-\d\dh\d\dm\d\d/'

# ---------- Photos ----------
# *.select : fichiers à traiter ; *.write : valeurs à écrire ; *.fmt : ancienne et
# nouvelle valeur de chaque tag écrit (à garder synchronisé avec *.write).
cat > "$args_dir/photos.select" <<EOF
-if
$NAME_OK and (not \$DateTimeOriginal or \$DateTimeOriginal =~ /^0000/)
-ext
jpg
-ext
jpeg
-ext
heic
EOF
cat > "$args_dir/photos.write" <<EOF
-DateTimeOriginal<$DATE
-CreateDate<$DATE
-ModifyDate<$DATE
-SubSecTimeOriginal<$SUBSEC
-SubSecTimeDigitized<$SUBSEC
-OffsetTimeOriginal<$OFFSET
-OffsetTimeDigitized<$OFFSET
-OffsetTime<$OFFSET
EOF
{
  printf 'F\t$Directory/$FileName\n'
  for t in DateTimeOriginal CreateDate ModifyDate; do
    printf 'T\t%s\t$EXIF:%s\t%s\n' "$t" "$t" "$DATE"
  done
  for t in SubSecTimeOriginal SubSecTimeDigitized; do
    printf 'T\t%s\t$EXIF:%s\t%s\n' "$t" "$t" "$SUBSEC"
  done
  for t in OffsetTimeOriginal OffsetTimeDigitized OffsetTime; do
    printf 'T\t%s\t$EXIF:%s\t%s\n' "$t" "$t" "$OFFSET"
  done
} > "$args_dir/photos.fmt"

# ---------- Vidéos ----------
# Avec QuickTimeUTC, une date à 0 est lue comme 1904:01:01 (epoch QuickTime).
# QuickTime:*Date est en UTC (QuickTimeUTC convertit depuis l'heure locale) ;
# Keys:CreationDate garde l'heure locale + décalage, comme l'iPhone (et Immich la lit en priorité).
cat > "$args_dir/videos.select" <<EOF
-if
$NAME_OK and (not \$QuickTime:CreateDate or \$QuickTime:CreateDate =~ /^(0000|1904)/)
-api
QuickTimeUTC
-ext
mov
-ext
mp4
EOF
cat > "$args_dir/videos.write" <<EOF
-Keys:CreationDate<$DATE
-QuickTime:CreateDate<$DATE
-QuickTime:ModifyDate<$DATE
-TrackCreateDate<$DATE
-TrackModifyDate<$DATE
-MediaCreateDate<$DATE
-MediaModifyDate<$DATE
EOF
{
  printf 'F\t$Directory/$FileName\n'
  for t in Keys:CreationDate QuickTime:CreateDate QuickTime:ModifyDate TrackCreateDate \
           TrackModifyDate MediaCreateDate MediaModifyDate; do
    printf 'T\t%s\t$%s\t%s%s\n' "$t" "$t" "$DATE" "$OFFSET"
  done
} > "$args_dir/videos.fmt"

# plan <photos|videos> : anciennes et nouvelles valeurs des fichiers à traiter
# (lecture seule). "-m" donne une valeur vide pour un tag absent ; ne pas utiliser
# "-f", qui fausserait la condition -if (tag absent remplacé par "-").
plan() {
  exiftool -q -r -m -@ "$args_dir/$1.select" -p "$args_dir/$1.fmt" "$dir" \
    > "$args_dir/$1.plan" || true
}

# show <photos|videos> [liste de fichiers] : affiche le plan, limité à la liste si donnée
show() {
  awk -F '\t' -v verbose="$verbose" -v list="${2:-}" '
    BEGIN { if (list != "") while ((getline f < list) > 0) keep[f] = 1 }
    $1 == "F" { on = (list == "" || ($2 in keep)); if (on) { print "→ " $2; n++ } }
    # nouvelle valeur vide : rien à écrire pour ce tag (pas de millisecondes dans le nom)
    $1 == "T" && on && verbose && $4 != "" {
      printf "    %s : %s → %s\n", $2, ($3 == "" ? "(absent)" : $3), $4
    }
    END { if (list == "") printf "    %d fichier(s) à modifier\n", n }
  ' "$args_dir/$1.plan"
}

process() {  # <photos|videos>
  if [[ $dry_run -eq 1 ]]; then
    plan "$1"
    show "$1"
  elif [[ $verbose -eq 1 ]]; then
    plan "$1"
    : > "$args_dir/$1.updated"
    # -efile8 : liste des fichiers réellement modifiés (exclut ceux en erreur)
    exiftool -r -@ "$args_dir/$1.select" -@ "$args_dir/$1.write" \
      -efile8! "$args_dir/$1.updated" "$dir" || true
    show "$1" "$args_dir/$1.updated"
  else
    exiftool -r -@ "$args_dir/$1.select" -@ "$args_dir/$1.write" "$dir" || true
  fi
}

[[ $dry_run -eq 0 ]] || echo "Simulation (--dry-run) : aucun fichier ne sera modifié"
echo "Fuseau horaire utilisé : $TZ"
echo "--- Photos"
process photos
echo "--- Vidéos"
process videos
