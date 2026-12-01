#!/usr/bin/env bash

# script 1 - tous les fichiers en minuscules
for f in *;
do
	mv "$f" "$(echo "$f" | tr '[:upper:]' '[:lower:]')";
done
