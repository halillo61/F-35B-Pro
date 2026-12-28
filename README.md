# Lockheed Martin F-35B Lightning II Pro (JSBSim) — FlightGear 2024.1+

A high-fidelity, modern FlightGear 2024.1+ (Compositor) F-35B Lightning II featuring JSBSim flight dynamics, true STOVL / Auto-Hover unified control laws, a live 20×8" Panoramic Cockpit Display (PCD), a real canopy-projected optical HUD, and Cold & Dark guided startup.

## Key Features
- **True Cold & Dark Guided Startup (`}` → `s`):** Full 28V Battery / IPP (APU) power-up with live Built-In Test (BIT) and real-time F135-PW-600 N2/N1 ignition telemetry on the PCD.
- **JSBSim-Verified STOVL & Auto-Hover (`f` / `d`):** Zero-lag LiftFan + Roll-Post force balance, full-fuel vertical takeoff, 4-way precision translation (stick forward/back/left/right), 50% throttle altitude hold, and seamless Auto-Hover → CTOL transition.
- **20×8" Panoramic Cockpit Display (PCD) + Standby SFD:**
  - Live heading-up **topographic contour (isohypse) map**, live airports (`5–160 NM`), and APG-81 AESA AI/MP contacts.
  - Auto-switching **STOVL Vertical Landing Map** with runway overlay, hazard classification (runway/flat/slope/water), live throttle-cut touchdown predictor, airport homing arrow, 4-way drift rose, AGL/sink-rate bar, and 50% hover throttle indicator.
- **Canopy-Projected Optical HUD (`h` / `Shift+H`):**
  - Physically conformed to the inner front canopy glass above the glareshield.
  - Automatic Day (high-contrast black) / Night (luminous `Effects/hud` optical green) switching + golden ITO canopy night clarity enhancement.
  - **Master Arm (`m`) Combat Mode:** 3D target designation box, DLZ range bar, ASE circle (`AIM-120C`), EEGS gun pipper (`GAU-22 25mm`), CCIP fall line (`GBU-32`), and `SHOOT` cue.
- **Pull-Out Arc Auto-GCAS:** Flashing `Break-X` and `PULL UP` terrain warning on HUD & PCD.
- **Volumetric Afterburner & Realistic Gear:** Procedural `Effects/thrust-flame` Mach shock diamonds, dynamic Compositor exhaust & landing lights, heavy oleo-pneumatic landing gear with rebound damping, runway slab thumps, and G-load seat pressure.

## Quick Keybindings
| Key | Action |
|---|---|
| `}` | Power ON Battery & Electrical Bus (IPP/APU) |
| `s` | Ignition & Start F135-PW-600 Engine |
| `{` | Cold & Dark Shutdown |
| `Shift+B` | Toggle Parking Brake |
| `f` | Toggle STOVL Mode (< 250 KIAS) |
| `d` | Toggle Auto-Hover (50% Throttle = Hold Alt; press again for CTOL) |
| `h` / `Shift+H` | Toggle Canopy HUD ON/OFF / Switch Day (Black) ↔ Night (Green) |
| `m` / `q` / `e` | Master Arm / Cycle Weapon / Fire Weapon |
| `r` / `<` `>` | Cycle APG-81 Radar Mode / TSD Map Zoom (5–160 NM) |
| `Ctrl+B` / `k` `j` | Speedbrake Toggle / Extend & Retract |
| `c` | Open / Close Canopy |

## Installation
1. Extract `F-35B-Pro` into your FlightGear custom `Aircraft/` directory (e.g. `~/fgfs-workspace/Aircraft/F-35B-Pro`).
2. Add that parent `Aircraft/` folder in **FlightGear Launcher → Add-ons → Additional aircraft folders**.
3. Select **Lockheed Martin F-35B Lightning II Pro (JSBSim)** and fly!

## Authors & Credits
- **Halil Atas** (`halillo61`) — F-35B Pro overhaul (JSBSim STOVL/Auto-Hover control laws, Canvas 20×8" PCD & Standby SFD, canopy-projected optical HUD, Auto-GCAS, Cold & Dark electrical/IPP/F135 systems, 3BSM curved STOVL nozzle & FlightGear 2024.1+ Compositor effects).
- **Original FGAddon F-35B Authors** — Petar Jedvaj, Detlef Faber, F-GTUX, Stuart Cassie, and Gary Brown (base 3D airframe, liveries, and original FGAddon package; with upstream JSBSim aero heritage from Erik Hofman and Nikolai V. Chr.).
- Third-party sources and their authors: see [CREDITS.md](CREDITS.md).

## License
GNU General Public License v2.0 or later (GPL-2.0-or-later) — compatible with FlightGear FGAddon.
