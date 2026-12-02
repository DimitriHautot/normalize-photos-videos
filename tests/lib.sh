# Mini-framework de tests en bash (aucune dépendance hors exiftool/ffmpeg/ffprobe).
#
# Chaque test est une fonction "test_*" exécutée dans un sous-shell, avec un dossier
# de travail neuf : $WORK = <repo>/target/tests/<suite>/<test>/
# Les médias de tests/data sont TOUJOURS copiés dans $WORK : on ne travaille jamais
# sur tests/data. Une empreinte de tests/data est vérifiée avant et après la suite.

set -uo pipefail

TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$TESTS_DIR")"
DATA_DIR="$TESTS_DIR/data"
SCRIPTS_DIR="$ROOT_DIR/scripts"
TARGET_DIR="$ROOT_DIR/target/tests"

# ---------- Fixtures ----------

# copy_data <fichier de tests/data> [nom de destination relatif à $WORK]
copy_data() {
  local src="$DATA_DIR/$1" dst="$WORK/${2:-$1}"
  [[ -f "$src" ]] || { echo "fixture introuvable : $src" >&2; return 1; }
  mkdir -p "$(dirname "$dst")"
  cp -p "$src" "$dst"
}

# zero_photo_dates <fichier> : met les dates EXIF à 0 (cas à réparer).
# "#=" écrit la valeur brute : sinon exiftool refuse silencieusement une date à 0.
zero_photo_dates() {
  local z="0000:00:00 00:00:00"
  exiftool -q -overwrite_original -m \
    -DateTimeOriginal#="$z" -CreateDate#="$z" -ModifyDate#="$z" \
    -SubSecTimeOriginal= -SubSecTimeDigitized= -SubSecTime= \
    -OffsetTimeOriginal= -OffsetTimeDigitized= -OffsetTime= "$1"
}

# delete_photo_dates <fichier> : supprime les dates EXIF (tags absents)
delete_photo_dates() {
  exiftool -q -overwrite_original -m \
    -AllDates= -SubSecTimeOriginal= -SubSecTimeDigitized= -SubSecTime= \
    -OffsetTimeOriginal= -OffsetTimeDigitized= -OffsetTime= "$1"
}

# copy_m2v <nom de destination> : copie du flux MPEG-2 brut de tests/data
# (elementary stream), sous le nom voulu, quelle que soit l'extension
copy_m2v() { copy_data flux-mpeg2-brut.m2v "$1"; }

# copy_mp4 <nom de destination> : copie d'un petit vrai MP4 de tests/data,
# dont les dates QuickTime sont à 0
copy_mp4() { copy_data video-dates-nulles.mp4 "$1"; }

# tag <fichier> <tag> [options exiftool...] : valeur brute d'un tag
tag() {
  local f="$1" t="$2"; shift 2
  exiftool -s3 -m "$@" "-$t" "$f"
}

# ---------- Assertions ----------

fail() { echo "    ✗ $*" >&2; exit 1; }

assert_eq() {  # <attendu> <obtenu> [message]
  [[ "$1" == "$2" ]] || fail "${3:-valeur} : attendu «$1», obtenu «$2»"
}
assert_file()    { [[ -f "$1" ]] || fail "fichier attendu absent : ${1#"$WORK"/}"; }
assert_no_file() { [[ ! -e "$1" ]] || fail "fichier inattendu : ${1#"$WORK"/}"; }
assert_contains() {  # <texte> <motif>
  [[ "$1" == *"$2"* ]] || fail "sortie sans «$2» :"$'\n'"$1"
}
assert_tag() {  # <fichier> <tag> <attendu> [options exiftool...]
  local f="$1" t="$2" exp="$3"; shift 3
  assert_eq "$exp" "$(tag "$f" "$t" "$@")" "${f##*/} $t"
}
assert_same_content() {  # <a> <b>
  cmp -s "$1" "$2" || fail "contenu modifié : ${2#"$WORK"/}"
}

# ---------- Exécution ----------

data_fingerprint() {
  (cd "$DATA_DIR" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 shasum)
}

run_suite() {
  local suite="$1"; shift
  local filter="${1:-}"
  local suite_dir="$TARGET_DIR/$suite"
  local pass=0 fails=() t

  for cmd in exiftool ffmpeg ffprobe; do
    command -v "$cmd" >/dev/null || { echo "$cmd est requis" >&2; exit 2; }
  done

  local before; before="$(data_fingerprint)"
  rm -rf "$suite_dir"
  echo "== $suite"

  for t in $(declare -F | awk '{print $3}' | grep '^test_' | sort); do
    [[ -n "$filter" && "$t" != *"$filter"* ]] && continue
    WORK="$suite_dir/${t#test_}"
    mkdir -p "$WORK"
    # Hors d'un "if" pour que set -e reste actif dans le sous-shell.
    ( set -e; cd "$WORK"; "$t" ) >"$WORK.log" 2>&1
    if [[ $? -eq 0 ]]; then
      echo "  ✓ $t"; pass=$((pass + 1))
    else
      echo "  ✗ $t (log : ${WORK#"$ROOT_DIR"/}.log)"
      sed 's/^/      /' "$WORK.log" | tail -n 15
      fails+=("$t")
    fi
  done

  if [[ "$before" != "$(data_fingerprint)" ]]; then
    echo "  ✗ tests/data a été modifié pendant les tests !" >&2
    fails+=("tests/data intact")
  fi

  echo "  → ${pass} réussi(s), ${#fails[@]} échoué(s)"
  [[ ${#fails[@]} -eq 0 ]]
}
