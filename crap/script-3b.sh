#!/usr/bin/env bash

# script 3b - vidéos: copier $CreateDate dans $DateTimeOriginal
exiftool -if 'not $DateTimeOriginal' "-DateTimeOriginal<CreateDate" -ExtractEmbedded -v1 *.mov
