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
# Usage : ./fix-dates-from-filename.sh <dossier>

set -euo pipefail

dir="${1:?Usage: $0 <dossier>}"
export TZ="${TZ:-Europe/Brussels}"

args_dir="$(mktemp -d)"
trap 'rm -f "$args_dir"/*.args; rmdir "$args_dir"' EXIT

# Expressions communes
DATE='${FileName;s/^(\d{4})-(\d\d)-(\d\d)-(\d\d)h(\d\d)m(\d\d).*/$1:$2:$3 $4:$5:$6/}'
SUBSEC='${FileName;$_ = /^\d{4}-\d\d-\d\d-\d\dh\d\dm\d\d\.(\d{3})/ ? $1 : undef}'
OFFSET='${FileName;require POSIX;my @a=/^(\d{4})-(\d\d)-(\d\d)-(\d\d)h(\d\d)m(\d\d)/;$_=POSIX::strftime("%z",localtime(POSIX::mktime($a[5],$a[4],$a[3],$a[2],$a[1]-1,$a[0]-1900,0,0,-1)));s/(\d\d)$/:$1/}'
NAME_OK='$FileName =~ /^\d{4}-\d\d-\d\d-\d\dh\d\dm\d\d/'

# ---------- Photos ----------
cat > "$args_dir/photos.args" <<EOF
-if
$NAME_OK and (not \$DateTimeOriginal or \$DateTimeOriginal =~ /^0000/)
-DateTimeOriginal<$DATE
-CreateDate<$DATE
-ModifyDate<$DATE
-SubSecTimeOriginal<$SUBSEC
-SubSecTimeDigitized<$SUBSEC
-OffsetTimeOriginal<$OFFSET
-OffsetTimeDigitized<$OFFSET
-OffsetTime<$OFFSET
-ext
jpg
-ext
jpeg
-ext
heic
EOF

# ---------- Vidéos ----------
# Avec QuickTimeUTC, une date à 0 est lue comme 1904:01:01 (epoch QuickTime).
# QuickTime:*Date est en UTC (QuickTimeUTC convertit depuis l'heure locale) ;
# Keys:CreationDate garde l'heure locale + décalage, comme l'iPhone (et Immich la lit en priorité).
cat > "$args_dir/videos.args" <<EOF
-if
$NAME_OK and (not \$QuickTime:CreateDate or \$QuickTime:CreateDate =~ /^(0000|1904)/)
-api
QuickTimeUTC
-Keys:CreationDate<$DATE
-QuickTime:CreateDate<$DATE
-QuickTime:ModifyDate<$DATE
-TrackCreateDate<$DATE
-TrackModifyDate<$DATE
-MediaCreateDate<$DATE
-MediaModifyDate<$DATE
-ext
mov
-ext
mp4
EOF

echo "Fuseau horaire utilisé : $TZ"
echo "--- Photos"
exiftool -r -@ "$args_dir/photos.args" "$dir" || true
echo "--- Vidéos"
exiftool -r -@ "$args_dir/videos.args" "$dir" || true