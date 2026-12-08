#!/bin/bash
# Holt alle Quellen für den Pixel-6-Port. Fortschritt: tail -f sources/fetch.log
set -e
cd "$(dirname "$0")"
G=https://gitlab.com/ubports/porting/community-ports
clone() { # name url branch
  if [ -d "$1/.git" ]; then echo "[$(date +%T)] ✔ $1 schon vorhanden"; return; fi
  echo "[$(date +%T)] ⇣ $1 ($3) ..."
  git clone --progress --depth 1 -b "$3" "$2" "$1" 2>&1 | stdbuf -oL tr '\r' '\n' | grep --line-buffered -E 'Receiving objects: +[0-9]+% .*(0|5)%|done' || true
  echo "[$(date +%T)] ✔ $1 fertig ($(du -sh "$1" | cut -f1))"
}
clone build-tools            $G/halium-generic-adaptation-build-tools.git personal/notkit/build-kleaf-modules
clone kernel-common          $G/android12/generic/kernel-android-common.git android14-6.1-halium
clone kernel-devices         $G/android16/google-pixel-9/kernel-google-gs-6.1-devices.git halium-16.0
clone kernel-google-modules  $G/android16/google-pixel-9/kernel-google-gs-6.1-google-modules.git halium-16.0
echo "[$(date +%T)] ALLE DOWNLOADS FERTIG"
