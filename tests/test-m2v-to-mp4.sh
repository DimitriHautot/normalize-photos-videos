#!/usr/bin/env bash
# Tests de scripts/m2v-to-mp4.sh — usage : tests/test-m2v-to-mp4.sh [filtre]
source "$(dirname "$0")/lib.sh"

SCRIPT="$SCRIPTS_DIR/m2v-to-mp4.sh"
run() { bash "$SCRIPT" "$@"; }

format_of() { ffprobe -v error -show_entries format=format_name -of default=nw=1:nk=1 "$1"; }
codec_of()  { ffprobe -v error -select_streams v:0 -show_entries stream=codec_name -of default=nw=1:nk=1 "$1"; }

assert_converted() {  # <source> <mp4> <codec attendu>
  assert_file "$2"
  assert_eq "mov,mp4,m4a,3gp,3g2,mj2" "$(format_of "$2")" "format de ${2##*/}"
  assert_eq "$3" "$(codec_of "$2")" "codec de ${2##*/}"
  assert_no_file "$1"
  assert_file "$WORK/_m2v-originaux/${1##*/}"
}

test_m2v_converti_sans_reencodage() {
  copy_m2v clip.m2v
  touch -t 201907141532.08 clip.m2v
  out="$(run "$WORK")"
  assert_converted "$WORK/clip.m2v" "$WORK/clip.mp4" mpeg2video
  assert_contains "$out" "Converties : 1 — ignorées : 0 — illisibles : 0 — en erreur : 0"
  # la date du fichier d'origine est conservée
  assert_eq "$(stat -f %m "$WORK/_m2v-originaux/clip.m2v")" "$(stat -f %m clip.mp4)" "mtime"
  compgen -G "$WORK/*.tmp-*" >/dev/null && fail "fichier temporaire restant"
  true
}

test_m2v_renomme_en_mov_mpg_mpeg_et_majuscules() {
  copy_m2v a.mov; copy_m2v b.mpg; copy_m2v c.mpeg; copy_m2v D.M2V
  out="$(run "$WORK")"
  assert_converted "$WORK/a.mov"  "$WORK/a.mp4" mpeg2video
  assert_converted "$WORK/b.mpg"  "$WORK/b.mp4" mpeg2video
  assert_converted "$WORK/c.mpeg" "$WORK/c.mp4" mpeg2video
  assert_converted "$WORK/D.M2V"  "$WORK/D.mp4" mpeg2video
  assert_contains "$out" "Converties : 4"
}

test_nom_avec_espaces() {
  copy_m2v "mon film 2019.m2v"
  run "$WORK" >/dev/null
  assert_converted "$WORK/mon film 2019.m2v" "$WORK/mon film 2019.mp4" mpeg2video
}

test_option_h264() {
  copy_m2v clip.m2v
  run --h264 "$WORK" >/dev/null
  assert_converted "$WORK/clip.m2v" "$WORK/clip.mp4" h264
}

test_option_h265() {
  copy_m2v clip.m2v
  run --h265 "$WORK" >/dev/null
  assert_converted "$WORK/clip.m2v" "$WORK/clip.mp4" hevc
  # étiquette hvc1 (et non hev1), indispensable pour QuickTime / Photos / iOS
  assert_eq hvc1 "$(ffprobe -v error -select_streams v:0 -show_entries stream=codec_tag_string \
                   -of default=nw=1:nk=1 clip.mp4)" "codec_tag de clip.mp4"
}

test_vrais_mov_ignores() {
  copy_data 2026-01-07-16h44m33.mov
  copy_data 2026-01-07-16h44m33.mov.xmp
  out="$(run "$WORK")"
  assert_same_content "$DATA_DIR/2026-01-07-16h44m33.mov" 2026-01-07-16h44m33.mov
  assert_same_content "$DATA_DIR/2026-01-07-16h44m33.mov.xmp" 2026-01-07-16h44m33.mov.xmp
  assert_no_file 2026-01-07-16h44m33.mp4
  assert_no_file _m2v-originaux
  assert_contains "$out" "Converties : 0 — ignorées : 1 — illisibles : 0 — en erreur : 0"
}

test_autres_extensions_ignorees() {
  copy_m2v clip.mp4          # extension non ciblée par le script
  copy_data 2026-01-07-10h44m37.941.jpg
  out="$(run "$WORK")"
  assert_eq mpegvideo "$(format_of clip.mp4)" "clip.mp4 inchangé"
  assert_contains "$out" "Converties : 0 — ignorées : 0"
}

test_fichier_illisible_non_bloquant() {
  echo "pas une vidéo" > casse.mov
  copy_m2v clip.m2v
  out="$(run "$WORK" 2>err.txt)" || fail "code de sortie non nul"
  assert_contains "$(cat err.txt)" "illisible, ignoré : $WORK/casse.mov"
  assert_eq "pas une vidéo" "$(cat casse.mov)" "casse.mov"
  assert_converted "$WORK/clip.m2v" "$WORK/clip.mp4" mpeg2video
  assert_contains "$out" "Converties : 1 — ignorées : 0 — illisibles : 1 — en erreur : 0"
}

test_destination_existante_en_erreur() {
  copy_m2v clip.m2v
  echo "existant" > clip.mp4
  copy_m2v autre.m2v
  out="$(run "$WORK")" && fail "code de sortie 0 attendu non nul"
  assert_contains "$out" "clip.mp4 existe déjà"
  assert_eq "existant" "$(cat clip.mp4)" "clip.mp4 écrasé"
  assert_file clip.m2v
  # l'erreur n'interrompt pas les autres fichiers
  assert_converted "$WORK/autre.m2v" "$WORK/autre.mp4" mpeg2video
  assert_contains "$out" "Converties : 1 — ignorées : 0 — illisibles : 0 — en erreur : 1"
}

test_idempotent() {
  copy_m2v clip.m2v
  run "$WORK" >/dev/null
  cp clip.mp4 premier.bak
  out="$(run "$WORK")" || fail "2e passage en erreur"
  assert_contains "$out" "Converties : 0"
  assert_same_content premier.bak clip.mp4
}

test_dossier_vide() {
  out="$(run "$WORK")" || fail "code de sortie non nul"
  assert_contains "$out" "Converties : 0 — ignorées : 0 — illisibles : 0 — en erreur : 0"
}

test_sans_argument() {
  bash "$SCRIPT" 2>err.txt && fail "code de sortie 0 attendu non nul"
  assert_contains "$(cat err.txt)" "Usage"
}

test_verbose_ancienne_et_nouvelle_valeur() {
  copy_m2v clip.m2v
  size="$(stat -f %z clip.m2v)"
  out="$(run --verbose --h264 "$WORK")"
  assert_converted "$WORK/clip.m2v" "$WORK/clip.mp4" h264
  assert_contains "$out" "fichier : clip.m2v → clip.mp4"
  assert_contains "$out" "conteneur : mpegvideo → mp4"
  assert_contains "$out" "codec : mpeg2video → h264"
  assert_contains "$out" "taille : $size octets → $(stat -f %z clip.mp4) octets"
}

test_dry_run_ne_modifie_rien() {
  copy_m2v clip.m2v
  out="$(run --dry-run "$WORK")"
  assert_contains "$out" "→ $WORK/clip.m2v"
  assert_contains "$out" "À convertir : 1 — ignorées : 0 — illisibles : 0 — en erreur : 0"
  [[ "$out" == *"codec :"* ]] && fail "valeurs affichées sans --verbose"
  out="$(run --h265 -n -v "$WORK")"
  assert_contains "$out" "fichier : clip.m2v → clip.mp4"
  assert_contains "$out" "codec : mpeg2video → hevc"
  assert_eq "clip.m2v" "$(ls)" "contenu du dossier"
  assert_same_content "$DATA_DIR/flux-mpeg2-brut.m2v" clip.m2v
}

test_dry_run_signale_les_memes_conflits() {
  copy_m2v clip.m2v; copy_m2v clip.mpg   # même destination clip.mp4
  sim="$(run -n "$WORK")" && fail "simulation : code de sortie 0 attendu non nul"
  assert_contains "$sim" "À convertir : 1 — ignorées : 0 — illisibles : 0 — en erreur : 1"
  out="$(run "$WORK")" && fail "code de sortie 0 attendu non nul"
  assert_contains "$out" "Converties : 1 — ignorées : 0 — illisibles : 0 — en erreur : 1"
}

test_option_inconnue() {
  run --nimporte "$WORK" 2>err.txt && fail "code de sortie 0 attendu non nul"
  assert_contains "$(cat err.txt)" "Option inconnue : --nimporte"
}

run_suite m2v-to-mp4 "${1:-}"
