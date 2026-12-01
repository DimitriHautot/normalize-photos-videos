#!/usr/bin/env bash

# script 2a - *.jpeg -> *.jpg
shopt -s nullglob

for f in *.jpeg;
do
	ls -l "$f";
	mv "$f" "${f%.jpeg}.jpg";
done
