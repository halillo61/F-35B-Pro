# Third-party sources

Aircraft authors are listed in `README.md`; licence headers inside the files stay authoritative.
Names of other aircraft appear here only to say where material came from.

## Aircraft this package builds on

All of them are GPL and part of FGAddon. Author lists are copied from the aircraft themselves.

| Aircraft | Authors |
|---|---|
| F-35B (the original FGAddon package) | Petar Jedvaj, Detlef Faber, F-GTUX, Stuart Cassie, Gary Brown |
| F-16 | Erik Hofman, Martin "Pegasus" Schmitt, Pensacola, Nikolai V. Chr., J Maverick 16, Richard Harrison, Josh Davidson, Martien Van Der P., Jonathan Redpath, Gary Brown, Justin Nicholson, Enrico Castaldi, Timi, Barszczisbad, PH-JAKE, Bat Campion, LJQCN101 |
| Mirage 2000 | Helijah, 5H1N0B1, Richard Harrison, Leto, Josh Davidson, hardball, Domokos Juttner (Rudolf), F-Sig, J Maverick 16, legoboyvdlp, onox, ravenclaw_007, Niall "Salmon" Roe, Marsdolphin, R. "Wolf" Roquefort, Rick Gruber-Riemer |
| JA37 Viggen | Anders Lejczak, Justin Nicholson, Enrico Castaldi, Josh Davidson, Nicola B. Bernardelli, Isaac Protiva, Colin Geniet, Nikolai V. Chr. |

## What came from where

| Material in this package | Source |
|---|---|
| `F-35B-jsbsim.xml`: FLCS structure and aerodynamic tables | FlightGear F-16 (FGAddon / NikolaiVChr/f16): Erik Hofman, Nikolai V. Chr. and contributors; rescaled to the F-35B. Data: NASA TP-1538, AD-A055417, AD-A189675. Control laws follow F-16 Block 15; the 9 G limit follows Block 50; the tail area factor (+25%) comes from Block 15 and later |
| "Flight manual (CREDITS.md)" page references in `F-35B-jsbsim.xml` | T.O. GR1F-16CJ-1 / 1F-16CJ-1 flight manual |
| `Sounds/Samples/f35-afterburner-int-left.wav`, `-right.wav` | FlightGear F-16, `Sounds/Timi/F-16_In_Afterburner-*.wav`: Timi "MrChillStorm" |
| `Sounds/Samples/deep-noise.wav`, `roar-medium.wav`, `stall-buffet.wav` | FlightGear F-16, unchanged |
| `Models/Effects/HaveGlass/`, `Models/Effects/EODAS/das-cockpit.vert`, `f35_nozzle.eff`, `f35_canopy_glass.eff`, vapour `.eff` files | Adapted from the FlightGear F-16 effects |
| `f35_das_tub.eff` | Adapted from the FlightGear JA37 `ci.eff` |
| Canopy sound in `Sounds/Sound.xml` | FlightGear A-6E |
| Stall horn entry in `Sounds/Sound.xml` | FlightGear A340 |
| "Pull up" voice | FlightGear base package, `Sounds/mk-viii/pull-up.wav` (not copied) |
| `Systems/f35-wingflexer*.xml` | FlightGear Wingflexer, as set up for the F-16 |
| Tanker: `Models/Tanker/KC-130J-USMC.jpg` | Repainted from the KC-130 of the FlightGear base package by Emmanuel Baranger (GPL); its 3D model is loaded from there, not copied |
| Map on the PCD (loaded at run time, not part of the package) | Map data © OpenStreetMap contributors, SRTM; map style © OpenTopoMap (CC-BY-SA) |
| `Data/elevation-5min.dat` | Averaged from NOAA ETOPO1 (public domain) with `tools/terrain/make_elevation.py` |
