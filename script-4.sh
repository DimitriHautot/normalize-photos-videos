#!/usr/bin/env bash

# script 4 - renommer tous les photos sur base de $DateTimeOriginal
exiftool -if '$DateTimeOriginal' -d %Y-%m-%d-%Hh%Mm%S '-filename<${datetimeoriginal}.${subsectimeoriginal;$_.=0 x(3-length)}%-c.%e' *.jpg
