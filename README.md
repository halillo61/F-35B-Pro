# F-35B Lightning II Pro for FlightGear

An F-35B for FlightGear 2024.1 or later, using JSBSim. It started from the F-35B in FGAddon and keeps that airframe. The flight model, the STOVL system, the cockpit and most of the effects have been reworked.

## Screenshots
| | |
|---|---|
| ![On the runway](Previews/preview-exterior.jpg)<br>On the runway | ![Short take-off](Previews/preview-takeoff.jpg)<br>Short take-off |
| ![In flight](Previews/preview-flight.jpg)<br>In flight | ![Hover](Previews/preview-stovl.jpg)<br>Hover |
| ![Approach, gear down](Previews/preview-approach.jpg)<br>Approach, gear down | ![Cockpit](Previews/preview-cockpit.jpg)<br>Cockpit |
| ![Main display: choosing a runway on the map](Previews/preview-map.jpg)<br>Main display: choosing a runway on the map | ![Autopilot page during an automatic landing](Previews/preview-autoland.jpg)<br>Autopilot page during an automatic landing |
| ![Helmet display](Previews/preview-helmet.jpg)<br>Helmet display | ![EO-DAS: looking through the aircraft](Previews/preview-eodas.jpg)<br>EO-DAS: looking through the aircraft |

![Refuelling from a KC-130](Previews/preview-refuelling.jpg)

Refuelling from a KC-130 of the US Marine Corps.

![Night vision off and on](Previews/preview-night-vision.jpg)

The same view at night, night vision off (left) and on (right).

## What is in it
- **Start-up from cold and dark.** Battery, IPP, built-in test, then a 20-second engine start. Or pick a state in the launcher: power on, engine running, or ready for a vertical take-off.
- **STOVL and hover.** Lift fan, swivel nozzle and roll posts share the thrust of the one engine (40,500 lb in total) and act where they sit on the airframe. In the hover the throttle commands climb rate and the stick commands ground speed. Too heavy to hover? Fuel is dumped down to hover weight first.
- **High angle of attack.** Full aft stick at low speed holds up to 50°, with roll and yaw still under control.
- **Automatic landing.** Choose a runway on the map: the aircraft works out an approach clear of the terrain, draws it, flies it and lands, with or without an ILS.
- **Aerial refuelling.** `Shift+L` brings out the probe, `Shift+J` calls a KC-130. The autopilot flies to the hose, makes contact, fills the tanks and backs off; the display shows distance, time left and fuel. You can take over at any time and fly the probe into the drogue yourself.
- **Panoramic display.** Topographic map with clickable airports and runways, direct routes to an airport, the way flown and radar contacts out to 160 NM (contour lines when offline), flight and engine data, stores, and a landing page that shows slope, water and the predicted touchdown point.
- **HUD and helmet display.** A HUD on the canopy, or helmet symbology with a see-through cockpit (EO-DAS). Both turn amber at night.
- **Cockpit.** Levers, switches and knobs that have a function can be clicked. Panel lettering lights up at night. Night vision brightens the view outside and leaves the cockpit as it is.
- **Weapons.** AIM-120C, AIM-9X, GBU-32, GBU-12 and the 25 mm gun pod on eleven stations, with master arm and bay doors.
- **Liveries.** VMFA-121, VMFAT-501 (weathered), RAF 617 Squadron and factory primer, with panel seams, stencils and repair patches. Pick one under **Select Livery** in the aircraft menu.
- **Failures.** Engine, fire, IPP, generator, hydraulics, flight control actuators and lift fan, chosen in a menu or at random.
- **Automatic ground collision avoidance.** `PULL UP` on the HUD and the display; if you do not react, the aircraft rolls wings level and pulls up by itself. Can be switched off on the right panel.

The cockpit layout follows photographs where they were available. The pages on the panoramic display are my own design and do not copy the real aircraft.

## Not modelled
- Electronic checklists
- Ejection
- The dynamics of the lift fan clutch and the nozzle actuators, which are simple lags

## Main keys
| Key | Action |
|---|---|
| `}` / `s` / `{` | Battery on / start engine / shut down |
| `Shift+B` | Parking brake |
| `f` | Enter the hover (below 250 kt), press again to fly away |
| `d` | In the hover: land here, press again to stop the landing |
| `Shift+F` | Short take-off: arm or cancel on the ground, then full throttle |
| `Shift+D` | List of landing sites within 5 NM |
| `Ctrl+F` | Dump fuel to hover weight |
| `h` / `Shift+H` | Canopy HUD, helmet display with EO-DAS, off / day or night mode |
| `Shift+C` | Canopy: clear, tinted, night vision |
| `m` / `q` / `Shift+Q` / `e` | Master arm / next weapon / next target / fire |
| `r`, `<`, `>` | Radar mode, map range down, map range up |
| `y` | Lean towards the panoramic display and back |
| `Ctrl+B`, `k`, `j` | Speed brake: toggle, extend, retract |
| `c` | Canopy |
| `Shift+L` | Refuelling probe out or in |
| `Shift+J` | Call the tanker and refuel automatically (4,000 to 28,000 ft, gear up); press again to leave it |

## Aircraft menu

The **F-35B Pro** menu stays compact: **Select Livery**, **Mission Loadouts**,
**System Controls...**, **Autostart** and **Cold & Dark Shutdown**.
**System Controls** opens a two-column dialog grouping Startup & Power,
Flight / STOVL & Fuel, Weapons / Radar & Loadouts, Displays / HUD & Canopy, and
Systems / Failures & Utilities, with live status values. FlightGear 2024.1's
classic menubar does not render nested submenus, so the grouped commands live
in this dialog.

Everything else is in the [manual](docs/F-35B-Pro-Manual.md).

How the flight model was calculated, with all tables, checks and sources, is in the [engineering manual (PDF)](docs/F-35B-Pro-Engineering-Manual.pdf).

## Installation
1. Download the zip of the [latest release](https://github.com/halillo61/F-35B-Pro/releases/latest). That is the only file you need.
2. Remove an older `F-35B-Pro` folder, then unpack the zip into a directory of your choice, for example `~/fgfs-aircraft/`. The folder must keep the name `F-35B-Pro`.
3. In the FlightGear launcher, open **Add-ons** and add that directory under **Additional aircraft folders**.
4. Select **Lockheed Martin F-35B Lightning II Pro (JSBSim)**.

## Rating
FDM 3, systems 3, cockpit 4, model 4. This is my own estimate and I am open to suggestions.

## Authors
- Halil Atas (`halillo61`): F-35B Pro
- Petar Jedvaj, Detlef Faber, F-GTUX, Stuart Cassie, Gary Brown: the original F-35B in FGAddon
- Erik Hofman, Nikolai V. Chr.: the flight control system this one grew out of. The aerodynamics are now calculated from our own 3D model

Sounds, effects and other material came from several FlightGear aircraft. [CREDITS.md](CREDITS.md) lists them with their authors.

## Licence
GNU General Public License, version 2 or later. The text is in [COPYING](COPYING).
