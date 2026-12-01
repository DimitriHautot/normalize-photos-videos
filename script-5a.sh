#!/usr/bin/env bash

# script 5a - renommer les vidéos Apple
exiftool -if '$CreationDate' -d %Y-%m-%d-%Hh%Mm%S.mov "-CreationDate>filename" -ExtractEmbedded *.mov
