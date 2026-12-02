#!/usr/bin/env bash
#
# Remplace le script 2b : place chaque flux MPEG-2 brut dans un vrai conteneur MP4,
# sans réencodage par défaut.
#
# Les fichiers sont choisis d'après leur CONTENU (ffprobe), pas leur extension :
#   - *.m2v, mais aussi les *.mov / *.mpg déjà renommés par l'ancien script 2b ;
#   - tout fichier qui est déjà un vrai MP4/MOV (ou autre chose) est ignoré.
#
# Un fichier illisible est signalé sur stderr puis ignoré (non bloquant, n'influence
# pas le code de sortie). Seuls les échecs de conversion donnent un code de sortie 1.
#
# Idempotent : le fichier source traité est déplacé dans <dossier>/_m2v-originaux/,
# l'écriture passe par un fichier temporaire, et une erreur sur un fichier
# n'interrompt pas les autres. Relancer le script ne refait rien.
#
# Option --h264 : réencode en H.264 (plus petit, lisible partout, légère perte).
# Option --h265 : réencode en H.265/HEVC (encore plus petit, légère perte ; marqué
#                 « hvc1 » pour être lisible par QuickTime / Photos / iOS).
#
# Ensuite : ./fix-dates-from-filename.sh <dossier>
#
# Usage : ./m2v-to-mp4.sh [--h264|--h265] <dossier>

set -uo pipefail
shopt -s nullglob nocaseglob

mode="copy"
case "${1:-}" in
  --h264) mode="h264"; shift ;;
  --h265) mode="h265"; shift ;;
esac
dir="${1:?Usage: $0 [--h264|--h265] <dossier>}"
archive="$dir/_m2v-originaux"

converted=0; skipped=0; unreadable=0; failed=0

for src in "$dir"/*.m2v "$dir"/*.mov "$dir"/*.mpg "$dir"/*.mpeg; do
  if ! format=$(ffprobe -v error -show_entries format=format_name -of csv=p=0 "$src" 2>/dev/null) \
     || [[ -z "$format" ]]; then
    echo "✗ illisible, ignoré : $src" >&2
    unreadable=$((unreadable + 1))      # non bloquant : on passe au fichier suivant
    continue
  fi
  if [[ "$format" != "mpegvideo" ]]; then
    skipped=$((skipped + 1))            # déjà un vrai conteneur : on ne touche pas
    continue
  fi

  base="${src%.*}"
  dst="$base.mp4"
  if [[ -e "$dst" ]]; then
    echo "⚠ $dst existe déjà, $src ignoré (à vérifier à la main)"
    failed=$((failed + 1))
    continue
  fi

  tmp="$base.tmp-$$.mp4"
  echo "→ $src ($format)"
  case "$mode" in
    copy) ffmpeg -nostdin -loglevel error -y -i "$src" -map 0:v -c:v copy -movflags +faststart "$tmp" ;;
    h264) ffmpeg -nostdin -loglevel error -y -i "$src" -map 0:v -c:v libx264 -crf 18 -preset slow \
                 -pix_fmt yuv420p -movflags +faststart "$tmp" ;;
    h265) ffmpeg -nostdin -loglevel error -y -i "$src" -map 0:v -c:v libx265 -crf 22 -preset slow \
                 -x265-params log-level=error -tag:v hvc1 \
                 -pix_fmt yuv420p -movflags +faststart "$tmp" ;;
  esac

  if [[ $? -eq 0 && -s "$tmp" ]]; then
    touch -r "$src" "$tmp"              # garde la date de fichier d'origine
    mv -n "$tmp" "$dst"
    mkdir -p "$archive"
    mv -n "$src" "$archive/"
    converted=$((converted + 1))
  else
    echo "✗ échec : $src"
    rm -f "$tmp"
    failed=$((failed + 1))
  fi
done

echo "Converties : $converted — ignorées : $skipped — illisibles : $unreadable — en erreur : $failed"
[[ $failed -eq 0 ]]