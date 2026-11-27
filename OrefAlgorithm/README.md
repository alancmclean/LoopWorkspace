# OrefAlgorithm

Loop links this package to run the OpenAPS (oref) dosing algorithm from Trio.

- Algorithm source: Trio (MIT License, see TrioSources/LICENSE.txt after fetching),
  fetched at build time by `Scripts/fetch_trio_algorithm.sh` at the commit in `trio-source.txt`.
- `Facade/OrefEngine.swift` is the Loop-facing API (inputs/outputs in plain types).

To update the algorithm, change the commit in `trio-source.txt` (and re-run the script locally).
