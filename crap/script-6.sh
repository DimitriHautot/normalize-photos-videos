#!/usr/bin/env bash

# script 6 - fix pour $CreateDate et $ModifyDate à 0000:00:00 00:00:00 à partir du nom de fichier (à cause de mes anciens scripts) - Google Gemini -> A TESTER !!!
# exiftool -if '$CreateDate eq "0000:00:00 00:00:00" or $ModifyDate eq "0000:00:00 00:00:00"' \
# '-CreateDate<${FileName;s/(\d{4}):(\d{2}):(\d{2})-(\d{2}):(\d{2}):(\d{2})\.\d{3}/$1:$2:$3 $4:$5:$6/}' \
# '-ModifyDate<${FileName;s/(\d{4}):(\d{2}):(\d{2})-(\d{2}):(\d{2}):(\d{2})\.\d{3}/$1:$2:$3 $4:$5:$6/}' \
# .
# ou alors ceci, qui en plus crée $DateTimeOriginal sur base du nom de fichier
exiftool -if '$CreateDate eq "0000:00:00 00:00:00" or $ModifyDate eq "0000:00:00 00:00:00"' -api QuickTimeUTC "-CreateDate<FileName" "-ModifyDate<FileName" "-MediaCreateDate<FileName" "-MediaModifyDate<FileName" "-TrackCreateDate<FileName" "-TrackModifyDate<FileName" "-DateTimeOriginal<FileName" -v1 .
