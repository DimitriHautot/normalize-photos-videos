#!/usr/bin/env bash

# script 2b - *.m2v -> *.mov
shopt -s nullglob

for f in *.m2v;
do
	mv "$f" "${f%.m2v}.mov";
done
