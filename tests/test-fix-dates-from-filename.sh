#!/usr/bin/env bash
# Tests de scripts/fix-dates-from-filename.sh — usage : tests/test-fix-dates-from-filename.sh [filtre]
source "$(dirname "$0")/lib.sh"

SCRIPT="$SCRIPTS_DIR/fix-dates-from-filename.sh"
# Par défaut, on teste le fuseau par défaut du script (Europe/Brussels).
run() { env -u TZ bash "$SCRIPT" "$@"; }

# QuickTime:*Date lues brutes (sans QuickTimeUTC) : valeurs UTC stockées dans le fichier.
assert_video_dates() {  # <fichier> <date locale> <décalage> <date UTC>
  local f="$1" loc="$2" off="$3" utc="$4" t
  assert_tag "$f" Keys:CreationDate "$loc$off"
  for t in QuickTime:CreateDate QuickTime:ModifyDate TrackCreateDate TrackModifyDate \
           MediaCreateDate MediaModifyDate; do
    assert_tag "$f" "$t" "$utc"
  done
}

assert_photo_dates() {  # <fichier> <date> <décalage> <subsec ou vide>
  local f="$1" d="$2" off="$3" sub="$4" t
  for t in DateTimeOriginal CreateDate ModifyDate; do assert_tag "$f" "$t" "$d"; done
  for t in OffsetTimeOriginal OffsetTimeDigitized OffsetTime; do assert_tag "$f" "$t" "$off"; done
  for t in SubSecTimeOriginal SubSecTimeDigitized; do assert_tag "$f" "$t" "$sub"; done
}

# ---------- Photos ----------

test_jpg_dates_a_zero_avec_millisecondes() {
  copy_data 2026-01-07-10h44m37.941.jpg
  zero_photo_dates 2026-01-07-10h44m37.941.jpg
  run "$WORK" >/dev/null
  assert_photo_dates 2026-01-07-10h44m37.941.jpg "2026:01:07 10:44:37" "+01:00" 941
  assert_file 2026-01-07-10h44m37.941.jpg_original
}

test_jpg_dates_absentes_sans_millisecondes_heure_ete() {
  copy_data photo-test-whatsapp.jpg 2019-07-14-15h32m08.jpg
  delete_photo_dates 2019-07-14-15h32m08.jpg
  run "$WORK" >/dev/null
  assert_photo_dates 2019-07-14-15h32m08.jpg "2019:07:14 15:32:08" "+02:00" ""
}

test_jpg_suffixe_de_doublon() {
  copy_data photo-test-whatsapp.jpg 2019-07-14-15h32m08.123-1.jpg
  zero_photo_dates 2019-07-14-15h32m08.123-1.jpg
  run "$WORK" >/dev/null
  assert_photo_dates 2019-07-14-15h32m08.123-1.jpg "2019:07:14 15:32:08" "+02:00" 123
}

test_jpeg_et_majuscules() {
  copy_data photo-test-whatsapp.jpg 2020-02-29-23h59m59.jpeg
  copy_data photo-test-whatsapp.jpg 2020-03-01-00h00m00.JPG
  zero_photo_dates 2020-02-29-23h59m59.jpeg
  zero_photo_dates 2020-03-01-00h00m00.JPG
  run "$WORK" >/dev/null
  assert_photo_dates 2020-02-29-23h59m59.jpeg "2020:02:29 23:59:59" "+01:00" ""
  assert_photo_dates 2020-03-01-00h00m00.JPG "2020:03:01 00:00:00" "+01:00" ""
}

test_heic_dates_a_zero() {
  copy_data photo-test-ios.heic 2024-12-25-08h00m00.456.heic
  zero_photo_dates 2024-12-25-08h00m00.456.heic
  run "$WORK" >/dev/null
  assert_photo_dates 2024-12-25-08h00m00.456.heic "2024:12:25 08:00:00" "+01:00" 456
}

test_photo_avec_date_valide_non_modifiee() {
  copy_data 2026-01-07-10h44m37.941.jpg
  # nom et date incohérents : la date existante doit primer
  copy_data photo-test-whatsapp.jpg 2000-01-01-00h00m00.jpg
  copy_data photo-test-ios.heic 2000-01-01-00h00m01.heic
  run "$WORK" >/dev/null
  assert_same_content "$DATA_DIR/2026-01-07-10h44m37.941.jpg" 2026-01-07-10h44m37.941.jpg
  assert_same_content "$DATA_DIR/photo-test-whatsapp.jpg" 2000-01-01-00h00m00.jpg
  assert_same_content "$DATA_DIR/photo-test-ios.heic" 2000-01-01-00h00m01.heic
  compgen -G "*_original" >/dev/null && fail "copie _original inattendue"
  true
}

test_photo_nom_non_conforme_ignoree() {
  copy_data photo-test-whatsapp.jpg
  copy_data photo-test-whatsapp.jpg IMG_20190714_153208.jpg
  zero_photo_dates photo-test-whatsapp.jpg
  zero_photo_dates IMG_20190714_153208.jpg
  run "$WORK" >/dev/null
  assert_tag photo-test-whatsapp.jpg DateTimeOriginal "0000:00:00 00:00:00"
  assert_tag IMG_20190714_153208.jpg DateTimeOriginal "0000:00:00 00:00:00"
}

# ---------- Vidéos ----------

test_mov_dates_a_zero_heure_hiver() {
  copy_data 2026-01-07-16h44m33.mov
  run "$WORK" >/dev/null
  assert_video_dates 2026-01-07-16h44m33.mov "2026:01:07 16:44:33" "+01:00" "2026:01:07 15:44:33"
  assert_file 2026-01-07-16h44m33.mov_original
}

test_mov_dates_a_zero_heure_ete_identique_a_l_original_iphone() {
  copy_data 2026-07-27-21h54m04.mov
  copy_data img_9029.mov_original ref/img_9029.mov   # même vidéo, métadonnées d'origine
  run "$WORK" >/dev/null
  assert_video_dates 2026-07-27-21h54m04.mov "2026:07:27 21:54:04" "+02:00" "2026:07:27 19:54:04"
  # mêmes valeurs que celles écrites par l'iPhone
  assert_tag 2026-07-27-21h54m04.mov Keys:CreationDate "$(tag ref/img_9029.mov Keys:CreationDate)"
  assert_tag 2026-07-27-21h54m04.mov QuickTime:CreateDate "$(tag ref/img_9029.mov QuickTime:CreateDate)"
}

test_mov_avec_date_valide_non_modifiee() {
  copy_data img_9029.mov_original 2000-01-01-00h00m00.mov
  run "$WORK" >/dev/null
  assert_same_content "$DATA_DIR/img_9029.mov_original" 2000-01-01-00h00m00.mov
  assert_no_file 2000-01-01-00h00m00.mov_original
}

test_mov_nom_non_conforme_ignore() {
  copy_data 2026-01-07-16h44m33.mov IMG_0001.mov
  run "$WORK" >/dev/null
  assert_same_content "$DATA_DIR/2026-01-07-16h44m33.mov" IMG_0001.mov
}

test_mp4_dates_a_zero() {
  copy_mp4 2019-07-14-15h32m08.mp4
  run "$WORK" >/dev/null
  assert_video_dates 2019-07-14-15h32m08.mp4 "2019:07:14 15:32:08" "+02:00" "2019:07:14 13:32:08"
}

test_enchainement_apres_m2v_to_mp4() {
  copy_m2v 2019-07-14-15h32m08.m2v
  bash "$SCRIPTS_DIR/m2v-to-mp4.sh" "$WORK" >/dev/null
  run "$WORK" >/dev/null
  assert_video_dates 2019-07-14-15h32m08.mp4 "2019:07:14 15:32:08" "+02:00" "2019:07:14 13:32:08"
}

# ---------- Comportement général ----------

test_fuseau_horaire_tz() {
  copy_data photo-test-whatsapp.jpg 2019-07-14-15h32m08.jpg
  zero_photo_dates 2019-07-14-15h32m08.jpg
  copy_mp4 2019-01-14-15h32m08.mp4
  out="$(TZ=America/New_York bash "$SCRIPT" "$WORK")"
  assert_contains "$out" "Fuseau horaire utilisé : America/New_York"
  assert_photo_dates 2019-07-14-15h32m08.jpg "2019:07:14 15:32:08" "-04:00" ""
  assert_video_dates 2019-01-14-15h32m08.mp4 "2019:01:14 15:32:08" "-05:00" "2019:01:14 20:32:08"
}

test_fuseau_par_defaut_bruxelles() {
  out="$(run "$WORK")"
  assert_contains "$out" "Fuseau horaire utilisé : Europe/Brussels"
}

test_sous_dossiers_recursifs() {
  copy_data photo-test-whatsapp.jpg a/b/2019-07-14-15h32m08.jpg
  zero_photo_dates a/b/2019-07-14-15h32m08.jpg
  copy_mp4 a/2019-07-14-15h32m09.mp4
  run "$WORK" >/dev/null
  assert_photo_dates a/b/2019-07-14-15h32m08.jpg "2019:07:14 15:32:08" "+02:00" ""
  assert_tag a/2019-07-14-15h32m09.mp4 Keys:CreationDate "2019:07:14 15:32:09+02:00"
}

test_autres_fichiers_non_modifies() {
  copy_data 2026-01-07-16h44m33.mov.xmp
  copy_data img_9029.mov_original
  run "$WORK" >/dev/null
  assert_same_content "$DATA_DIR/2026-01-07-16h44m33.mov.xmp" 2026-01-07-16h44m33.mov.xmp
  assert_same_content "$DATA_DIR/img_9029.mov_original" img_9029.mov_original
}

test_idempotent() {
  copy_data 2026-01-07-16h44m33.mov
  copy_data photo-test-whatsapp.jpg 2019-07-14-15h32m08.jpg
  zero_photo_dates 2019-07-14-15h32m08.jpg
  run "$WORK" >/dev/null
  rm ./*_original
  cp 2026-01-07-16h44m33.mov ref.mov.bak
  cp 2019-07-14-15h32m08.jpg ref.jpg.bak
  run "$WORK" >/dev/null
  compgen -G "*_original" >/dev/null && fail "2e passage : fichiers modifiés"
  assert_same_content ref.mov.bak 2026-01-07-16h44m33.mov
  assert_same_content ref.jpg.bak 2019-07-14-15h32m08.jpg
}

test_sans_argument() {
  run 2>err.txt && fail "code de sortie 0 attendu non nul"
  assert_contains "$(cat err.txt)" "Usage"
}

# ---------- --verbose / --dry-run ----------

test_verbose_photo_ancienne_et_nouvelle_valeur() {
  copy_data photo-test-whatsapp.jpg 2019-07-14-15h32m08.123.jpg
  copy_data photo-test-whatsapp.jpg 2019-07-14-15h32m09.jpg
  copy_data photo-test-whatsapp.jpg 2000-01-01-00h00m00.jpg   # date valide
  zero_photo_dates 2019-07-14-15h32m08.123.jpg
  delete_photo_dates 2019-07-14-15h32m09.jpg
  out="$(run --verbose "$WORK")"
  assert_contains "$out" "→ $WORK/2019-07-14-15h32m08.123.jpg"
  assert_contains "$out" "DateTimeOriginal : 0000:00:00 00:00:00 → 2019:07:14 15:32:08"
  assert_contains "$out" "SubSecTimeOriginal : (absent) → 123"
  assert_contains "$out" "DateTimeOriginal : (absent) → 2019:07:14 15:32:09"
  assert_contains "$out" "OffsetTime : (absent) → +02:00"
  [[ "$out" == *"→ $WORK/2000-01-01"* ]] && fail "fichier non modifié affiché"
  # pas de millisecondes dans le nom : seul le premier fichier a des SubSec
  assert_eq 1 "$(grep -c SubSecTimeOriginal <<<"$out")" "lignes SubSecTimeOriginal"
  assert_photo_dates 2019-07-14-15h32m08.123.jpg "2019:07:14 15:32:08" "+02:00" 123
}

test_verbose_video_valeurs_affichees_egales_aux_valeurs_ecrites() {
  copy_mp4 2019-07-14-15h32m08.mp4
  out="$(run -v "$WORK")"
  assert_contains "$out" "Keys:CreationDate : (absent) → 2019:07:14 15:32:08+02:00"
  for t in Keys:CreationDate QuickTime:CreateDate QuickTime:ModifyDate TrackCreateDate \
           TrackModifyDate MediaCreateDate MediaModifyDate; do
    new="$(TZ=Europe/Brussels tag 2019-07-14-15h32m08.mp4 "$t" -api QuickTimeUTC)"
    grep -qF "    $t : " <<<"$out" || fail "$t non affiché"
    assert_eq "$new" "$(grep -F "    $t : " <<<"$out" | sed 's/.* → //')" "$t"
  done
  assert_video_dates 2019-07-14-15h32m08.mp4 "2019:07:14 15:32:08" "+02:00" "2019:07:14 13:32:08"
}

test_verbose_fichier_en_erreur_non_affiche() {
  copy_data photo-test-whatsapp.jpg 2019-07-14-15h32m08.jpg
  zero_photo_dates 2019-07-14-15h32m08.jpg
  touch 2019-07-14-15h32m08.jpg_exiftool_tmp   # bloque l'écriture par exiftool
  out="$(run -v "$WORK" 2>/dev/null)"
  [[ "$out" == *"→ $WORK/"* ]] && fail "fichier en erreur affiché comme modifié"
  assert_tag 2019-07-14-15h32m08.jpg DateTimeOriginal "0000:00:00 00:00:00"
}

test_dry_run_ne_modifie_rien() {
  copy_data photo-test-whatsapp.jpg "a b/2019-07-14-15h32m08.jpg"
  zero_photo_dates "a b/2019-07-14-15h32m08.jpg"
  copy_mp4 2019-07-14-15h32m09.mp4
  copy_data photo-test-whatsapp.jpg 2019-07-14-15h32m10.jpg
  delete_photo_dates 2019-07-14-15h32m10.jpg    # tags absents, et non à 0
  before="$(find . -type f -exec shasum {} + | sort)"
  out="$(run --dry-run "$WORK")"
  assert_contains "$out" "Simulation"
  assert_contains "$out" "→ $WORK/a b/2019-07-14-15h32m08.jpg"
  assert_contains "$out" "→ $WORK/2019-07-14-15h32m09.mp4"
  assert_contains "$out" "→ $WORK/2019-07-14-15h32m10.jpg"
  assert_contains "$out" "2 fichier(s) à modifier"
  [[ "$out" == *"CreateDate"* ]] && fail "valeurs affichées sans --verbose"
  out="$(run -n -v "$WORK")"
  assert_contains "$out" "DateTimeOriginal : 0000:00:00 00:00:00 → 2019:07:14 15:32:08"
  assert_contains "$out" "→ 2019:07:14 15:32:09+02:00"
  assert_eq "$before" "$(find . -type f -exec shasum {} + | sort)" "contenu du dossier"
}

test_option_inconnue() {
  run --nimporte "$WORK" 2>err.txt && fail "code de sortie 0 attendu non nul"
  assert_contains "$(cat err.txt)" "Option inconnue : --nimporte"
}

run_suite fix-dates-from-filename "${1:-}"
