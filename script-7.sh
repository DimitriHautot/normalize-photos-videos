#!/usr/bin/env bash

# script 7 - rendre les vidéos streamable
# https://superuser.com/a/912099
shopt -s nullglob
for FN in *.mov *.mp4;
do
  filename=$(basename -- "${FN##*/}");
  extension="${filename##*.}";
  name="${filename%.*}";
  echo $filename $name $extension;
#FNBE=`basename "$FN"`;
#echo ">>>>>>>>>> $FNBE >>>>>>>>>>";
#FNBEB=`basename "$FNBE" .mov`-before.mov;
  filename_before="$name"-before."$extension"
  echo $filename_before;
  
#mv "$FNBE" "$FNBEB";
  mv "$filename" "$filename_before"

#ls -l "$FNBEB";
  
#ffmpeg -i "$FNBEB" -movflags +faststart -c copy "$FNBE" || return 1;
  ffmpeg -i "$filename_before" -map_metadata 0 -movflags +faststart+use_metadata_tags -c copy "$filename" || return 1;
  
#rm "$FNBEB";
  rm "$filename_before"
#echo "<<<<<<<<<< $FNBE <<<<<<<<<<\n";
done

