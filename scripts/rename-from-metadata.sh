#!/usr/bin/env bash
#
# Renomme les photos et vidéos d'un dossier (récursif) d'après leur date de prise de vue.
# C'est l'inverse de fix-dates-from-filename.sh, avec le même format de nom :
#   IMG_3256.HEIC  →  2027-01-01-15h19m56.780.heic    (millisecondes si connues)
#   IMG_3257.JPG   →  2027-01-01-15h19m56-1.jpg       (suffixe si le nom est déjà pris)
#   IMG_3258.MOV   →  2027-01-01-15h20m03.mov
#
# Date utilisée :
#   - jpg/jpeg/heic : EXIF DateTimeOriginal + SubSecTimeOriginal, telle quelle (heure
#     locale de l'appareil) ;
#   - mov/mp4 : Keys:CreationDate (heure locale de l'appareil), sinon
#     QuickTime:CreateDate, lue comme de l'UTC et convertie dans le fuseau $TZ
#     (par défaut Europe/Brussels).
#
# Live Photos : la photo et la vidéo reçoivent le même nom, celui de la vidéo (la photo
# perd donc ses millisecondes si la vidéo n'en a pas). Deux fichiers d'un même dossier
# forment une paire s'ils ont le même ContentIdentifier (Apple) ou, si l'un d'eux n'en a
# pas, le même nom de base et des dates distantes de 5 secondes au plus.
#
# Fichiers XMP : "IMG.mov.xmp" et "IMG.xmp" suivent le fichier qu'ils accompagnent
# (→ "<nouveau nom>.mov.xmp" et "<nouveau nom>.xmp"). Leur contenu n'est pas modifié.
#
# - Un fichier dont la date est absente ou à 0 est signalé et laissé tel quel.
# - N'écrase jamais un fichier. Seul le nom change, pas le contenu.
# - Idempotent : un fichier dont le nom correspond déjà à sa date n'est pas touché.
#
# Options :
#   -v, --verbose   affiche, pour chaque fichier renommé, l'ancien et le nouveau nom,
#                   ainsi que la métadonnée utilisée.
#   -n, --dry-run   simulation : affiche l'ancien et le nouveau nom sans rien renommer
#                   (avec --verbose : affiche aussi la métadonnée utilisée).
#
# Usage : ./rename-from-metadata.sh [-v|--verbose] [-n|--dry-run] <dossier>

set -uo pipefail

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
[[ -d "$dir" ]] || { echo "Dossier introuvable : $dir" >&2; exit 1; }
command -v exiftool >/dev/null || { echo "exiftool est requis" >&2; exit 1; }
export TZ="${TZ:-Europe/Brussels}"

# Une ligne par fichier, triée par chemin. Le chemin est en dernier : il peut contenir
# des "|". "-m" donne une valeur vide pour un tag absent.
FORMAT='$ContentIdentifier|$EXIF:DateTimeOriginal|$EXIF:SubSecTimeOriginal|$Keys:CreationDate|$QuickTime:CreateDate|${FileName;s/.*\.//;$_=lc}|$Directory/$FileName'
list_files() {
  exiftool -q -r -m -api QuickTimeUTC -ext jpg -ext jpeg -ext heic -ext mov -ext mp4 \
    -p "$FORMAT" "$dir" | LC_ALL=C sort -t '|' -k 7
}

# Rapproche les Live Photos : la photo est suivie de sa vidéo. Chaque ligne est préfixée
# par "+|" si la suivante appartient à la même paire, par "-|" sinon.
pair_live_photos() {
  LC_ALL=C awk -F '|' '
    # secondes depuis une origine arbitraire ; -1 si la date est absente ou à 0
    function seconds(s,   y, m) {
      if (s !~ /^[0-9][0-9][0-9][0-9]:[0-9][0-9]:[0-9][0-9] [0-9][0-9]:[0-9][0-9]:[0-9][0-9]/ ||
          s ~ /^(0000|190[34])/) return -1
      y = substr(s, 1, 4) + 0; m = substr(s, 6, 2) + 0
      if (m <= 2) { y--; m += 12 }
      return (365*y + int(y/4) - int(y/100) + int(y/400) + int((153*(m-3) + 2)/5) \
              + substr(s, 9, 2)) * 86400 \
             + substr(s, 12, 2)*3600 + substr(s, 15, 2)*60 + substr(s, 18, 2)
    }
    function match_pair(p, v) { partner[p] = v; partner[v] = p }
    {
      line[NR] = $0; id[NR] = $1
      video[NR] = ($6 == "mov" || $6 == "mp4")
      sec[NR] = video[NR] ? seconds($4) : seconds($2)
      if (video[NR] && sec[NR] < 0) sec[NR] = seconds($5)
      path = $0; for (k = 1; k <= 6; k++) sub(/^[^|]*[|]/, "", path)
      folder = path; sub(/[^\/]*$/, "", folder)
      base = path; sub(/\.[^.\/]*$/, "", base); base = tolower(base)
      byid[NR] = folder "|" id[NR]; bybase[NR] = base
      if (video[NR]) {
        vid[byid[NR], ++nid[byid[NR]]] = NR
        vbase[base, ++nbase[base]] = NR
      }
    }
    END {
      # 1. même nom de base, et même identifiant ou (identifiant manquant) dates proches
      for (p = 1; p <= NR; p++) if (!video[p])
        for (k = 1; k <= nbase[bybase[p]] && !(p in partner); k++) {
          v = vbase[bybase[p], k]; gap = sec[p] - sec[v]
          if (v in partner) continue
          if (id[p] != "" && id[v] != "") { if (id[p] == id[v]) match_pair(p, v) }
          else if (sec[p] >= 0 && sec[v] >= 0 && gap >= -5 && gap <= 5) match_pair(p, v)
        }
      # 2. même identifiant, noms différents
      for (p = 1; p <= NR; p++) if (!video[p] && id[p] != "")
        for (k = 1; k <= nid[byid[p]] && !(p in partner); k++)
          if (!(vid[byid[p], k] in partner)) match_pair(p, vid[byid[p], k])
      for (i = 1; i <= NR; i++) {
        if (i in done) continue
        if (!(i in partner)) { print "-|" line[i]; continue }
        p = video[i] ? partner[i] : i; v = partner[p]
        print "+|" line[p]; print "-|" line[v]
        done[p] = done[v] = 1
      }
    }'
}

# Date valide ; les dates à 0 des vidéos sont lues comme 1904 (ou fin 1903 à l'ouest
# de Greenwich), epoch QuickTime.
DATE_RE='^([0-9]{4}):(0[1-9]|1[0-2]):(0[1-9]|[12][0-9]|3[01]) ([01][0-9]|2[0-3]):([0-5][0-9]):([0-5][0-9])'
valid_date() { [[ "$1" =~ $DATE_RE && "$1" != 0000* && "$1" != 190[34]* ]]; }

# --dry-run : noms libérés et noms attribués par les renommages simulés, un par ligne
freed=$'\n'; planned=$'\n'
# XMP "<nom de base>.xmp" déjà attribués à un fichier (IMG.xmp, pour IMG.jpg et IMG.mov)
claimed=$'\n'

same_name() {  # <a> <b> : identiques à la casse près
  local status=1
  shopt -s nocasematch
  [[ "$1" == "$2" ]] && status=0
  shopt -u nocasematch
  return $status
}

# is_taken <source> <destination> : la destination est-elle occupée par un autre fichier ?
is_taken() {
  [[ "$planned" == *$'\n'"$2"$'\n'* ]] && return 0
  [[ -e "$2" || -L "$2" ]] || return 1
  # IMG.JPG → IMG.jpg sur un système insensible à la casse : c'est le même fichier
  [[ "$1" -ef "$2" ]] && same_name "$1" "$2" && return 1
  [[ "$freed" != *$'\n'"$2"$'\n'* ]]
}

# Un groupe = un fichier, ou les deux fichiers d'une Live Photo : ils partagent le même
# nom de base. Tableaux du groupe en cours :
reset_group() {
  srcs=(); exts=(); stems=(); infos=()      # fichiers ; stems vide si sans date
  xmps=(); xmp_tails=(); xmp_owners=()      # XMP : source, fin du nom, indice du fichier
}

# add_file <id|dates|...|extension|chemin> : ajoute un fichier au groupe
add_file() {
  local line="${1#*|}" exif_date exif_ms keys_date qt_date ext src name tag date ms="" stem="" d
  exif_date="${line%%|*}";  line="${line#*|}"
  exif_ms="${line%%|*}";    line="${line#*|}"
  keys_date="${line%%|*}";  line="${line#*|}"
  qt_date="${line%%|*}";    line="${line#*|}"
  ext="${line%%|*}";        src="${line#*|}"
  name="${src##*/}"

  case "$ext" in
    mov|mp4)
      tag="Keys:CreationDate"; date="$keys_date"
      valid_date "$date" || { tag="QuickTime:CreateDate"; date="$qt_date"; } ;;
    *)
      tag="DateTimeOriginal"; date="$exif_date"
      # SubSecTime est une fraction décimale : "5" = 500 ms, "123456" = 123 ms
      if [[ "$exif_ms" =~ ^[0-9]+ ]]; then ms="${BASH_REMATCH[0]}00"; ms="${ms:0:3}"; fi ;;
  esac

  if valid_date "$date"; then
    [[ "$date" =~ $DATE_RE ]]
    d=("${BASH_REMATCH[@]}")
    stem="${d[1]}-${d[2]}-${d[3]}-${d[4]}h${d[5]}m${d[6]}"
    # Millisecondes absentes des métadonnées mais présentes dans un nom déjà conforme :
    # on les garde.
    if [[ -z "$ms" && "$name" =~ ^"$stem"\.([0-9]{3})(-[0-9]+)?\.[^.]+$ ]]; then
      ms="${BASH_REMATCH[1]}"
    fi
    stem="$stem${ms:+.$ms}"
  fi
  srcs+=("$src"); exts+=("$ext"); stems+=("$stem"); infos+=("$tag : $date${ms:+ (ms : $ms)}")
}

# find_xmps : complète le groupe avec les XMP de ses fichiers
find_xmps() {
  local i x
  for ((i = 0; i < ${#srcs[@]}; i++)); do
    for x in "${srcs[i]}.xmp" "${srcs[i]}.XMP"; do
      [[ -f "$x" ]] || continue
      xmps+=("$x"); xmp_tails+=(".${exts[i]}.xmp"); xmp_owners+=("$i")
      break
    done
    for x in "${srcs[i]%.*}.xmp" "${srcs[i]%.*}.XMP"; do
      [[ -f "$x" ]] || continue
      if [[ "$claimed" != *$'\n'"$x"$'\n'* ]]; then
        claimed+="$x"$'\n'
        xmps+=("$x"); xmp_tails+=(".xmp"); xmp_owners+=("$i")
      fi
      break
    done
  done
}

# is_conform <nom de base> : le groupe porte-t-il déjà ce nom (avec un même suffixe -N) ?
is_conform() {
  local i suffix="" first=""
  for ((i = 0; i < ${#srcs[@]}; i++)); do
    [[ "${srcs[i]##*/}" =~ ^"$1"(-[0-9]+)?\."${exts[i]}"$ ]] || return 1
    suffix="${BASH_REMATCH[1]:-}"
    [[ $i -eq 0 ]] && first="$suffix"
    [[ "$suffix" == "$first" ]] || return 1
  done
}

# is_group_taken <chemin sans extension> : un des noms du groupe est-il déjà pris ?
is_group_taken() {
  local i
  for ((i = 0; i < ${#srcs[@]}; i++)); do
    is_taken "${srcs[i]}" "$1.${exts[i]}" && return 0
  done
  for ((i = 0; i < ${#xmps[@]}; i++)); do
    is_taken "${xmps[i]}" "$1${xmp_tails[i]}" && return 0
  done
  return 1
}

# rename_file <source> <destination> : renomme (ou simule) et affiche
rename_file() {
  if [[ $dry_run -eq 1 ]]; then
    freed+="$1"$'\n'; planned+="$2"$'\n'
  # Pas de "mv -n" : il refuse un simple changement de casse. is_taken vient de vérifier
  # que la destination est libre.
  elif ! mv -- "$1" "$2"; then
    echo "✗ échec : $1" >&2
    failed=$((failed + 1))
    return 1
  fi
  if [[ $verbose -eq 1 || $dry_run -eq 1 ]]; then echo "→ $1 → ${2##*/}"; fi
}

process_group() {
  local n=${#srcs[@]} stem i k=0 target note="" has_base_xmp=0
  find_xmps

  # Live Photo : le nom vient de la vidéo (en dernier), sinon de la photo
  stem="${stems[n-1]}"
  [[ -n "$stem" ]] || stem="${stems[0]}"
  if [[ -z "$stem" ]]; then
    for ((i = 0; i < n; i++)); do echo "⚠ sans date, ignoré : ${srcs[i]}"; done
    undated=$((undated + n))
    return
  fi
  if is_conform "$stem"; then
    unchanged=$((unchanged + n))
    return
  fi

  target="${srcs[0]%/*}/$stem"
  while is_group_taken "$target"; do
    k=$((k + 1)); target="${srcs[0]%/*}/$stem-$k"
  done

  [[ $n -eq 1 ]] || note=" (Live Photo)"
  local moved=()
  for ((i = 0; i < n; i++)); do
    moved[i]=1
    if [[ "${srcs[i]}" == "$target.${exts[i]}" ]]; then
      unchanged=$((unchanged + 1))
    elif rename_file "${srcs[i]}" "$target.${exts[i]}"; then
      renamed=$((renamed + 1))
      if [[ $verbose -eq 1 ]]; then echo "    ${infos[i]}$note"; fi
    else
      moved[i]=0
    fi
  done
  for ((i = 0; i < ${#xmps[@]}; i++)); do
    [[ ${moved[${xmp_owners[i]}]} -eq 1 ]] || continue     # reste avec son fichier
    if [[ "${xmp_tails[i]}" == ".xmp" ]]; then
      # A.jpg + A.xmp et B.mov + B.xmp : une seule place pour deux XMP
      if [[ $has_base_xmp -eq 1 ]]; then
        echo "⚠ $target.xmp existe déjà, ${xmps[i]} ignoré (à vérifier à la main)"
        failed=$((failed + 1))
        continue
      fi
      has_base_xmp=1
    fi
    [[ "${xmps[i]}" == "$target${xmp_tails[i]}" ]] && continue
    rename_file "${xmps[i]}" "$target${xmp_tails[i]}" && renamed_xmp=$((renamed_xmp + 1))
  done
}

[[ $dry_run -eq 0 ]] || echo "Simulation (--dry-run) : aucun fichier ne sera modifié"
echo "Fuseau horaire utilisé : $TZ"

renamed=0; renamed_xmp=0; unchanged=0; undated=0; failed=0

reset_group
while IFS= read -r line; do
  add_file "${line#*|}"
  [[ "$line" == "+|"* ]] && continue        # la vidéo de la Live Photo suit
  process_group
  reset_group
done < <(list_files | pair_live_photos)

label="Renommés"
[[ $dry_run -eq 0 ]] || label="À renommer"
echo "$label : $renamed (+ $renamed_xmp XMP) — déjà conformes : $unchanged — sans date : $undated — en erreur : $failed"
[[ $failed -eq 0 ]]
