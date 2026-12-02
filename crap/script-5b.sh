#!/usr/bin/env bash

# script 5b - vidéos Apple: affecter une valeur à $DateTimeOriginal (pour Immich)
exiftool -if '$CreationDate and not $DateTimeOriginal' "-CreationDate>DateTimeOriginal" -ExtractEmbedded -v1 *.mov
