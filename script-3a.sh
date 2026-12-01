#!/usr/bin/env bash

# script 3a - photos: copier $CreateDate dans $DateTimeOriginal
exiftool -if 'not $DateTimeOriginal' "-DateTimeOriginal<CreateDate" *.jpg
