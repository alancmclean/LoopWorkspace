#!/bin/bash
# Fetch the OpenAPS (oref) algorithm sources from Trio (MIT) into OrefAlgorithm/TrioSources.
set -euo pipefail
cd "$(dirname "$0")/../OrefAlgorithm"
# Plain sed (not `source <(...)`): macOS's bash 3.2 can't source a process substitution.
repo=$(sed -n 's/^repo=//p' trio-source.txt | tr -d '\r"' | head -1)
commit=$(sed -n 's/^commit=//p' trio-source.txt | tr -d '\r"' | head -1)
if [ -z "$repo" ] || [ -z "$commit" ]; then
  echo "trio-source.txt must contain repo= and commit= lines" >&2; exit 1
fi
if [ -f TrioSources/.commit ] && [ "$(cat TrioSources/.commit)" = "$commit" ]; then
  echo "Trio algorithm already at $commit"; exit 0
fi
rm -rf TrioSources && mkdir TrioSources && cd TrioSources
git init -q
git remote add origin "$repo"
git config core.sparseCheckout true
cat > .git/info/sparse-checkout <<SPARSE
/LICENSE.txt
/Trio/Sources/APS/OpenAPSSwift/
/Trio/Sources/APS/Extensions/DecimalExtensions.swift
/Trio/Sources/Models/
/Trio/Sources/Helpers/
SPARSE
git fetch -q --depth 1 origin "$commit"
git checkout -q FETCH_HEAD
echo "$commit" > .commit
echo "Fetched Trio algorithm at $commit"
