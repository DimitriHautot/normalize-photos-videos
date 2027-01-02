# scripts-photos-videos

Scripts bash de maintenance de médias (photos/vidéos). Langue du projet : français
(commentaires, messages, noms de tests).

## Scripts

- `scripts/fix-dates-from-filename.sh [-v] [-n] <dossier>` : restaure, d'après le nom
  (`AAAA-MM-JJ-HHhMMmSS[.mmm][-N].ext`), les dates EXIF (jpg/jpeg/heic) et QuickTime
  (mov/mp4) absentes ou à 0. Récursif. Fuseau : `$TZ`, défaut `Europe/Brussels`.
  Vidéos : `QuickTime:*Date` en UTC, `Keys:CreationDate` en heure locale + décalage.
  exiftool laisse des copies `*_original`.
- `scripts/m2v-to-mp4.sh [--h264|--h265] [-v] [-n] <dossier>` : remet les flux MPEG-2 bruts
  (détectés par ffprobe, format `mpegvideo`, extensions m2v/mov/mpg/mpeg) dans un vrai
  MP4, sans réencodage par défaut (`--h264` : libx264 ; `--h265` : libx265 étiqueté
  `hvc1` pour QuickTime/iOS). Sources déplacées dans `_m2v-originaux/`. Idempotent.
- `scripts/rename-from-metadata.sh [-v] [-n] <dossier>` : l'inverse de `fix-dates` ; renomme
  jpg/jpeg/heic/mov/mp4 au même format d'après `DateTimeOriginal` (photos) ou
  `Keys:CreationDate`, sinon `QuickTime:CreateDate` (UTC → `$TZ`) (vidéos). Récursif,
  idempotent, n'écrase rien (suffixe `-N`), ignore les fichiers sans date.
  Les XMP (`X.mov.xmp`, `X.xmp`) suivent leur fichier. Live Photos : photo et vidéo prennent
  le nom de la vidéo ; paire = même `ContentIdentifier`, sinon (absent, fréquent après export)
  même nom de base et dates à 5 s près.

Options communes : `-v`/`--verbose` (ancienne → nouvelle valeur par fichier modifié) et
`-n`/`--dry-run` (simulation, n'écrit rien) ; combinables, à placer avant `<dossier>`.
Dans `fix-dates`, les fichiers `*.fmt` (affichage) doivent lister les mêmes tags que
`*.write` (écriture).

Dépendances : `exiftool`, `ffmpeg`, `ffprobe` (Homebrew). Les scripts ne sont pas
exécutables : les lancer avec `bash`.

## Tests

```sh
tests/run-all.sh                             # toutes les suites
tests/test-m2v-to-mp4.sh [filtre]            # une suite, éventuellement filtrée par nom
tests/test-fix-dates-from-filename.sh [filtre]
tests/test-rename-from-metadata.sh [filtre]
```

- Framework bash maison dans `tests/lib.sh` (bats n'est pas installé). Un test = une
  fonction `test_*`, exécutée dans un sous-shell avec `set -e`, cwd = `$WORK`.
- **Règle absolue : ne jamais travailler sur `tests/data/*`.** Chaque test a un dossier
  neuf `target/tests/<suite>/<test>/` (ignoré par git) et y copie ses médias via
  `copy_data`, `copy_m2v`, `copy_mp4`. Une empreinte shasum de `tests/data` est
  vérifiée avant/après chaque suite.
- Les tests ne génèrent aucun média : toutes les fixtures sont dans `tests/data`
  (dont `flux-mpeg2-brut.m2v` et `video-dates-nulles.mp4`, générés une fois avec ffmpeg).
  `img_9029.mov_original` est la référence iPhone de `2026-07-27-21h54m04.mov`.
- Piège exiftool : `-AllDates="0000:00:00 00:00:00"` est ignoré silencieusement ; pour
  simuler une date à 0, écrire la valeur brute (`-DateTimeOriginal#=...`, cf.
  `zero_photo_dates`).
- Piège bash : une ligne `cmd && fail ...` en fin de fonction de test la fait échouer
  quand `cmd` échoue ; ajouter `true` après.
