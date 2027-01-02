#!/usr/bin/env bash
# Tests de scripts/rename-from-metadata.sh — usage : tests/test-rename-from-metadata.sh [filtre]
source "$(dirname "$0")/lib.sh"

SCRIPT="$SCRIPTS_DIR/rename-from-metadata.sh"
# Par défaut, on teste le fuseau par défaut du script (Europe/Brussels).
run() { env -u TZ bash "$SCRIPT" "$@"; }

# Liste exacte des fichiers de $WORK (sensible à la casse, contrairement à -f sur macOS)
assert_files() { assert_eq "$(printf '%s\n' "$@" | LC_ALL=C sort)" "$(files)" "fichiers"; }
files() { find . -type f | sed 's|^\./||' | LC_ALL=C sort; }

# ---------- Photos ----------

test_heic_et_jpg_avec_millisecondes() {
  copy_data photo-test-ios.heic IMG_3256.HEIC
  copy_data photo-test-whatsapp.jpg
  copy_data photo-test-whatsapp.jpg sub/b.JPEG
  run "$WORK" >/dev/null
  assert_files 2026-12-01-22h34m53.979.heic 2026-12-01-22h35m11.184.jpg \
               sub/2026-12-01-22h35m11.184.jpeg
  assert_same_content "$DATA_DIR/photo-test-ios.heic" 2026-12-01-22h34m53.979.heic
}

test_fraction_de_seconde_normalisee() {
  for s in 5 18 123456 ""; do
    copy_data photo-test-whatsapp.jpg "s$s/a.jpg"
    exiftool -q -overwrite_original -SubSecTimeOriginal="$s" "s$s/a.jpg"
  done
  run "$WORK" >/dev/null
  assert_files s/2026-12-01-22h35m11.jpg s5/2026-12-01-22h35m11.500.jpg \
               s18/2026-12-01-22h35m11.180.jpg s123456/2026-12-01-22h35m11.123.jpg
}

test_photo_sans_date_ignoree() {
  copy_data photo-test-whatsapp.jpg zero.jpg
  copy_data photo-test-whatsapp.jpg absente.jpg
  zero_photo_dates zero.jpg
  delete_photo_dates absente.jpg
  out="$(run "$WORK")"
  assert_files absente.jpg zero.jpg
  assert_contains "$out" "sans date, ignoré : $WORK/zero.jpg"
  assert_contains "$out" "sans date : 2"
}

test_nom_conforme_mais_date_differente() {
  copy_data photo-test-whatsapp.jpg 2000-01-01-00h00m00.jpg
  run "$WORK" >/dev/null
  assert_files 2026-12-01-22h35m11.184.jpg
}

# ---------- Vidéos ----------

test_mov_iphone() {
  copy_data img_9029.mov_original IMG_9029.MOV
  # CreationDate est déjà en heure locale : $TZ n'intervient pas
  TZ=America/New_York bash "$SCRIPT" "$WORK" >/dev/null
  assert_files 2026-07-27-21h54m04.mov
}

test_mp4_sans_creationdate_utc_converti() {
  copy_mp4 ete/a.mp4
  copy_mp4 hiver/a.mp4
  exiftool -q -overwrite_original -QuickTime:CreateDate="2019:07:14 13:32:08" ete/a.mp4
  exiftool -q -overwrite_original -QuickTime:CreateDate="2019:01:14 23:32:08" hiver/a.mp4
  run "$WORK" >/dev/null
  assert_files ete/2019-07-14-15h32m08.mp4 hiver/2019-01-15-00h32m08.mp4
}

test_video_dates_a_zero_ignoree_dans_tous_les_fuseaux() {
  copy_mp4 a.mp4
  run "$WORK" >/dev/null
  TZ=America/New_York bash "$SCRIPT" "$WORK" >/dev/null
  assert_files a.mp4
}

test_millisecondes_du_nom_conservees() {
  copy_data img_9029.mov_original 2026-07-27-21h54m04.123.mov
  copy_data img_9029.mov_original maj/2026-07-27-21h54m04.123.MOV
  run "$WORK" >/dev/null
  assert_files 2026-07-27-21h54m04.123.mov maj/2026-07-27-21h54m04.123.mov
}

test_aller_retour_avec_fix_dates() {
  copy_data photo-test-whatsapp.jpg 2019-07-14-15h32m08.123-1.jpg
  zero_photo_dates 2019-07-14-15h32m08.123-1.jpg
  copy_mp4 2019-07-14-15h32m08.mp4
  env -u TZ bash "$SCRIPTS_DIR/fix-dates-from-filename.sh" "$WORK" >/dev/null
  rm ./*_original
  mv 2019-07-14-15h32m08.123-1.jpg a.jpg
  mv 2019-07-14-15h32m08.mp4 b.mp4
  run "$WORK" >/dev/null
  assert_files 2019-07-14-15h32m08.123.jpg 2019-07-14-15h32m08.mp4
}

# ---------- Doublons ----------

test_doublons_suffixes_sans_ecrasement() {
  echo "autre contenu" > 2026-12-01-22h35m11.184-1.jpg   # sans date, garde son nom
  for f in a b c; do
    copy_data photo-test-whatsapp.jpg $f.jpg
    exiftool -q -overwrite_original -Comment="$f" $f.jpg
  done
  run "$WORK" >/dev/null 2>&1
  assert_files 2026-12-01-22h35m11.184{,-1,-2,-3}.jpg
  assert_eq "autre contenu" "$(cat 2026-12-01-22h35m11.184-1.jpg)"
  assert_tag 2026-12-01-22h35m11.184.jpg Comment a
  assert_tag 2026-12-01-22h35m11.184-2.jpg Comment b
  assert_tag 2026-12-01-22h35m11.184-3.jpg Comment c
}

test_extension_majuscule_seule() {
  copy_data photo-test-whatsapp.jpg 2026-12-01-22h35m11.184.JPG
  run "$WORK" >/dev/null
  assert_files 2026-12-01-22h35m11.184.jpg
}

test_idempotent() {
  for f in a b; do copy_data photo-test-whatsapp.jpg $f.jpg; done
  run "$WORK" >/dev/null
  before="$(files)"
  out="$(run "$WORK")"
  assert_eq "$before" "$(files)"
  assert_contains "$out" "Renommés : 0 (+ 0 XMP) — déjà conformes : 2"
}

# ---------- Live Photos ----------

copy_xmp() { copy_data 2026-01-07-16h44m33.mov.xmp "$1"; }

# copy_live <nom de base photo> <nom de base vidéo> <date photo> <date vidéo>
copy_live() {
  copy_data photo-test-ios.heic "$1.HEIC"
  copy_mp4 "$2.MOV"
  exiftool -q -overwrite_original -DateTimeOriginal="$3" "$1.HEIC"
  exiftool -q -overwrite_original -Keys:CreationDate="$4+01:00" "$2.MOV"
}

# set_content_id <photo ou vidéo> <identifiant de 36 caractères>. Pour une photo, exiftool
# ne sait pas créer les MakerNotes : on écrit un bloc Apple minimal (tag 0x11 seul).
set_content_id() {
  case "$1" in
    *.MOV) exiftool -q -overwrite_original -Keys:ContentIdentifier="$2" "$1" ;;
    *) printf 'Apple iOS\0\0\1MM\0\1\0\21\0\2\0\0\0\45\0\0\0\40\0\0\0\0%s\0' "$2" > "$WORK.mn"
       exiftool -q -overwrite_original "-MakerNoteApple<=$WORK.mn" "$1" ;;
  esac
  assert_tag "$1" ContentIdentifier "$2"
}
ID_A=AAAAAAAA-0000-0000-0000-000000000000
ID_B=BBBBBBBB-0000-0000-0000-000000000000

test_live_photo_meme_nom_de_base() {
  copy_live IMG_1 IMG_1 "2026:12:01 22:34:53" "2026:12:01 22:34:52"
  out="$(run -v "$WORK")"
  assert_files 2026-12-01-22h34m52.heic 2026-12-01-22h34m52.mov
  assert_contains "$out" "(Live Photo)"
  out="$(run "$WORK")"     # idempotent
  assert_contains "$out" "Renommés : 0 (+ 0 XMP) — déjà conformes : 2"
  assert_files 2026-12-01-22h34m52.heic 2026-12-01-22h34m52.mov
}

test_live_photo_video_avec_millisecondes_dans_le_nom() {
  n=2026-12-01-22h34m52.123
  copy_live $n $n "2026:12:01 22:34:53" "2026:12:01 22:34:52"
  run "$WORK" >/dev/null
  assert_files $n.heic $n.mov
}

test_live_photo_changement_d_annee() {
  copy_live IMG_1 IMG_1 "2027:01:01 00:00:01" "2026:12:31 23:59:59"
  run "$WORK" >/dev/null
  assert_files 2026-12-31-23h59m59.heic 2026-12-31-23h59m59.mov
}

test_meme_nom_de_base_mais_dates_eloignees() {
  copy_live IMG_1 IMG_1 "2026:12:01 22:34:53" "2026:12:01 22:35:53"
  run "$WORK" >/dev/null
  assert_files 2026-12-01-22h34m53.979.heic 2026-12-01-22h35m53.mov
}

test_live_photo_par_identifiant() {
  copy_live IMG_1 autre "2026:12:01 22:34:53" "2026:12:01 22:34:52"
  set_content_id IMG_1.HEIC $ID_A
  set_content_id autre.MOV $ID_A
  # même nom de base et dates proches, mais identifiants différents : pas une paire
  copy_live s/IMG_2 s/IMG_2 "2026:12:01 22:34:53" "2026:12:01 22:34:52"
  set_content_id s/IMG_2.HEIC $ID_A
  set_content_id s/IMG_2.MOV $ID_B
  run "$WORK" >/dev/null
  assert_files 2026-12-01-22h34m52.heic 2026-12-01-22h34m52.mov \
               s/2026-12-01-22h34m53.979.heic s/2026-12-01-22h34m52.mov
}

test_live_photo_video_sans_date_prend_le_nom_de_la_photo() {
  copy_data photo-test-ios.heic IMG_1.HEIC
  copy_mp4 IMG_1.MOV
  set_content_id IMG_1.HEIC $ID_A
  set_content_id IMG_1.MOV $ID_A
  run "$WORK" >/dev/null
  assert_files 2026-12-01-22h34m53.979.heic 2026-12-01-22h34m53.979.mov
}

test_live_photos_doublons_meme_suffixe() {
  copy_live IMG_1 IMG_1 "2026:12:01 22:34:52" "2026:12:01 22:34:52"
  copy_live IMG_2 IMG_2 "2026:12:01 22:34:52" "2026:12:01 22:34:52"
  echo x > 2026-12-01-22h34m52.mov     # occupe le nom de la vidéo seulement
  run "$WORK" >/dev/null 2>&1
  assert_files 2026-12-01-22h34m52.mov 2026-12-01-22h34m52-{1,2}.{heic,mov}
  before="$(find . -type f -exec shasum {} + | sort)"
  run "$WORK" >/dev/null 2>&1
  assert_eq "$before" "$(find . -type f -exec shasum {} + | sort)" "contenu du dossier"
}

# ---------- XMP ----------

test_xmp_suit_son_fichier() {
  copy_data photo-test-ios.heic a.HEIC;     copy_xmp a.HEIC.xmp
  copy_data photo-test-whatsapp.jpg b.jpg;  copy_xmp b.XMP
  out="$(run -v "$WORK")"
  assert_files 2026-12-01-22h34m53.979.heic{,.xmp} 2026-12-01-22h35m11.184.{jpg,xmp}
  assert_same_content "$DATA_DIR/2026-01-07-16h44m33.mov.xmp" 2026-12-01-22h35m11.184.xmp
  assert_contains "$out" "→ $WORK/a.HEIC.xmp → 2026-12-01-22h34m53.979.heic.xmp"
  assert_contains "$out" "Renommés : 2 (+ 2 XMP)"
}

test_xmp_live_photo() {
  copy_live IMG_1 IMG_1 "2026:12:01 22:34:53" "2026:12:01 22:34:52"
  for x in IMG_1.xmp IMG_1.HEIC.xmp IMG_1.MOV.xmp; do copy_xmp $x; done
  run "$WORK" >/dev/null
  assert_files 2026-12-01-22h34m52.{heic,mov,xmp,heic.xmp,mov.xmp}
}

test_xmp_jamais_ecrase() {
  copy_data photo-test-whatsapp.jpg a.jpg
  copy_xmp a.jpg.xmp
  echo "orphelin" > 2026-12-01-22h35m11.184.jpg.xmp
  run "$WORK" >/dev/null
  assert_files 2026-12-01-22h35m11.184.jpg.xmp 2026-12-01-22h35m11.184-1.jpg{,.xmp}
  assert_eq "orphelin" "$(cat 2026-12-01-22h35m11.184.jpg.xmp)"
}

test_xmp_deux_candidats_pour_un_nom() {
  copy_live A B "2026:12:01 22:34:53" "2026:12:01 22:34:52"
  set_content_id A.HEIC $ID_A
  set_content_id B.MOV $ID_A
  copy_xmp A.xmp; copy_xmp B.xmp
  code=0; out="$(run "$WORK")" || code=$?
  assert_eq 1 "$code" "code de sortie"
  assert_contains "$out" "$WORK/B.xmp ignoré"
  assert_files 2026-12-01-22h34m52.{heic,mov,xmp} B.xmp
}

test_xmp_fichier_sans_date_ou_conforme_non_renomme() {
  copy_mp4 a.mp4; copy_xmp a.mp4.xmp; copy_xmp a.xmp
  n=2026-12-01-22h35m11.184
  copy_data photo-test-whatsapp.jpg $n.jpg; copy_xmp $n.xmp
  run "$WORK" >/dev/null
  assert_files a.mp4 a.mp4.xmp a.xmp $n.jpg $n.xmp
}

test_dry_run_live_photos_et_xmp_identique_au_reel() {
  for i in 1 2; do
    copy_live IMG_$i IMG_$i "2026:12:01 22:34:53" "2026:12:01 22:34:52"
    copy_xmp IMG_$i.xmp; copy_xmp IMG_$i.MOV.xmp
  done
  before="$(files)"
  simulated="$(run -n -v "$WORK" | grep -E '^(→|    )')"
  assert_eq "$before" "$(files)"
  assert_eq "$simulated" "$(run -v "$WORK" | grep -E '^(→|    )')"
  assert_files 2026-12-01-22h34m52{,-1}.{heic,mov,xmp,mov.xmp}
}

# ---------- Comportement général ----------

test_noms_speciaux() {
  copy_data photo-test-whatsapp.jpg "a b|é/x | 'y' \$z.jpg"
  copy_data photo-test-whatsapp.jpg "c/-n.jpg"
  run "$WORK" >/dev/null
  assert_files "a b|é/2026-12-01-22h35m11.184.jpg" c/2026-12-01-22h35m11.184.jpg
}

test_autres_fichiers_non_renommes() {
  copy_data 2026-01-07-16h44m33.mov.xmp orphelin.mov.xmp
  copy_data img_9029.mov_original
  copy_m2v a.m2v
  run "$WORK" >/dev/null
  assert_files a.m2v orphelin.mov.xmp img_9029.mov_original
}

test_echec_de_renommage() {
  copy_data photo-test-whatsapp.jpg ro/a.jpg
  copy_data photo-test-whatsapp.jpg z.jpg
  chmod a-w ro
  code=0; out="$(run -v "$WORK" 2>/dev/null)" || code=$?
  chmod u+w ro
  assert_eq 1 "$code" "code de sortie"
  assert_contains "$out" "Renommés : 1"
  assert_contains "$out" "en erreur : 1"
  assert_files 2026-12-01-22h35m11.184.jpg ro/a.jpg
}

test_arguments_invalides() {
  run 2>err.txt && fail "code de sortie 0 attendu non nul"
  assert_contains "$(cat err.txt)" "Usage"
  run --nimporte "$WORK" 2>err.txt && fail "code de sortie 0 attendu non nul"
  assert_contains "$(cat err.txt)" "Option inconnue : --nimporte"
  run "$WORK/absent" 2>err.txt && fail "code de sortie 0 attendu non nul"
  assert_contains "$(cat err.txt)" "Dossier introuvable"
}

# ---------- --verbose / --dry-run ----------

test_verbose() {
  copy_data photo-test-ios.heic IMG_3256.HEIC
  copy_data img_9029.mov_original IMG_9029.MOV
  out="$(run -v "$WORK")"
  assert_contains "$out" "→ $WORK/IMG_3256.HEIC → 2026-12-01-22h34m53.979.heic"
  assert_contains "$out" "DateTimeOriginal : 2026:12:01 22:34:53 (ms : 979)"
  assert_contains "$out" "Keys:CreationDate : 2026:07:27 21:54:04+02:00"
  assert_files 2026-07-27-21h54m04.mov 2026-12-01-22h34m53.979.heic
}

# La simulation doit annoncer exactement les renommages effectués ensuite, doublons et
# noms libérés en cours de route compris.
test_dry_run_ne_renomme_rien_et_annonce_le_resultat_reel() {
  # occupe le nom visé par les suivants, mais sera lui-même renommé avant eux
  copy_data photo-test-ios.heic 2026-12-01-22h35m11.184.heic
  for f in a b; do
    copy_data photo-test-ios.heic $f.heic
    exiftool -q -overwrite_original -DateTimeOriginal="2026:12:01 22:35:11" \
      -SubSecTimeOriginal=184 $f.heic
  done
  before="$(files)"
  out="$(run -n "$WORK")"
  assert_eq "$before" "$(files)"
  assert_contains "$out" "Simulation"
  assert_contains "$out" "→ $WORK/a.heic → 2026-12-01-22h35m11.184.heic"
  assert_contains "$out" "→ $WORK/b.heic → 2026-12-01-22h35m11.184-1.heic"
  assert_contains "$out" "À renommer : 3"
  [[ "$out" == *"DateTimeOriginal"* ]] && fail "métadonnées affichées sans --verbose"
  simulated="$(run --dry-run --verbose "$WORK" | grep -E '^(→|    )')"
  assert_eq "$simulated" "$(run --verbose "$WORK" | grep -E '^(→|    )')"
  assert_files 2026-12-01-22h34m53.979.heic 2026-12-01-22h35m11.184{,-1}.heic
}

run_suite rename-from-metadata "${1:-}"
