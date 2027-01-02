# F-35B Lightning II Pro: pilot's manual

## Keys

Keys are defined in `F-35B-Pro-set.xml`. Upper and lower case are different keys; upper case is written as `Shift`.

### Power and engine
| Key | Action |
|---|---|
| `}` | Battery and electrical bus on, IPP start |
| `s` | Start the engine |
| `{` | Shut down (in the air or above 30 kt, press twice within 3 s) |
| `Ctrl+F` | Dump fuel to hover weight; stops by itself, press again to stop early |

### STOVL and flight
| Key | Action |
|---|---|
| `f` | Enter the hover (below 250 kt), dumping fuel first if too heavy; press again to cancel or fly away |
| `d` | In the hover: land here; press again to go back to the hover |
| `Shift+F` | On the ground: arm the short take-off, press again to cancel |
| `Shift+D` | Choose a landing site within 5 NM (PCD page `VL SITES`) |
| `Ctrl+B` | Speed brake in or out |
| `k` / `j` | Speed brake out / in, in steps |
| `Shift+L` | Refuelling probe out or in |
| `Shift+J` | Call the tanker and refuel automatically; again: leave the tanker |
| `Delete` | FBW override |
| `c` | Canopy: opens on the ground below 60 kt. The airflow pushes an open canopy shut from 90 kt |

### Displays
| Key | Action |
|---|---|
| `h` | Steps through canopy HUD, helmet display with EO-DAS, and off |
| `Shift+H` | HUD day mode (dark shadow behind the symbols) or night mode |
| `Shift+K` | Cockpit lights: automatic, off, dim, bright |
| `y` | Lean towards the PCD and back (clicking its side frame does the same) |
| `Shift+R` | HUD and helmet symbols: normal or IR (amber) |
| `Shift+C` | Canopy: clear, tinted, night vision |
| `Ctrl+Y` | PCD in a separate window |

### Radar and weapons
| Key | Action |
|---|---|
| `r` | Radar mode |
| `<` / `>` | Map and radar range down / up (5 to 160 NM) |
| `m` | Master arm |
| `q` | Next weapon |
| `Shift+Q` | Next target (needs master arm). With an air-to-air missile only aircraft are listed, with the bombs ships, vehicles and airports. Master arm off clears the target. The gun has no target list: the HUD and helmet point to the contact closest to your nose within 5 NM |
| `e` | Fire (needs master arm) |
| `Ctrl+O` | Weapon bay doors |

### Test
| Key | Action |
|---|---|
| `Shift+T` | Flight test bench |

## Starting and shutting down
1. Press `}` and wait for the built-in test to finish.
2. Throttle to idle, then press `s`. The IPP turns the engine, the fuel opens at 20% N2, the temperature peaks and the engine reaches idle (68% N2) after about 20 seconds. `{` stops a start.
3. Press `{` to shut down. On the ground below 30 kt this works at once. Otherwise press it again within 3 s to confirm. The PCD `START` key and the menu entry ask in the same way.

### Skipping the start
Pick a **State** in the FlightGear launcher, on the Summary page below the aircraft picture, or add `--state=<name>` on the command line:

| State | You begin with |
|---|---|
| `cold-and-dark` | everything off (also the default on the ground) |
| `parked-power-on` | battery and IPP on, displays up, engine off |
| `engine-running` | engine at idle, parking brake set |
| `stovl-ready` | engine at idle, nozzle down, fuel reduced to hover weight. Move the throttle above half to lift off |

If you start in the air, the engine is already running.

## Power and failures
Power comes from the engine generator, then from the IPP, then from the battery. The control surfaces have electric actuators, so without power there is no control.

- **Generator lost in flight:** the IPP starts by itself (battery on) and everything keeps working. It burns about 180 lb/h.
- **Battery only:** `BATTERY POWER ONLY`. About 100 seconds in flight, 15 minutes on the ground with the displays on.
- **Battery flat on the ground:** switch battery and IPP off. The ground power cart charges it in about a minute.
- **Engine stopped in flight:** `s` restarts it.
- **Engine fire:** switch the engine off within 60 seconds. Without fuel the fire goes out after about 8 seconds, and the engine can be started again.
- **No hydraulics:** the gear goes down but not up, the weapon bay doors and the nose wheel steering do not work.
- **Lift fan failed:** no hover and no short take-off, land on a runway.

To practise, open the menu `F-35B Pro` > `Failures`. One failure can also come at a random moment of the flight.

## Limits and warnings

| Warning | When |
|---|---|
| `OVERSPEED` | Above 630 kt or Mach 1.6 |
| `GEAR SPEED` | Gear down above 300 kt. Above 330 kt the gear doors are damaged |
| `OVER-G WARN` | Above 7 g or below -3 g. The structure fails at one and a half times that |
| `STALL` | Angle of attack above 35° (not in STOVL) |
| `PULL UP` | The ground is close, see the ground collision avoidance below |
| `CANOPY OPEN` | The aircraft moves with the canopy open |

Open weapon bay doors cost speed. The centre of gravity moves a little as the fuel burns and stores leave.

## Vertical take-off and landing
1. Slow down below **250 kt** and stay below **10,000 ft**. Above 255 kt the aircraft returns to conventional flight by itself.
2. Check the weight. The limit is **39,500 lb times the air density ratio**, so 39,500 lb at sea level on a standard day.
   - If you are too heavy, `f` dumps fuel at about 400 lb/s until you are 300 lb below the limit and then enters the hover. The PCD and the HUD show `AUTO-DUMP -> STOVL`. Pressing `f` again, going faster than 250 kt or losing the engine cancels it.
   - At least 1,500 lb of fuel always stays on board. If that is not enough, nothing is dumped and you see `NO HOVER AT THIS ALT/LOAD`. Descend or carry less.
   - At sea level and 15 °C you can hover with about **43% fuel** and four AIM-120, or about **33%** with the default load (two AIM-120, two GBU-32). On a hot day with a 38,400 lb limit it is about 36% and 26%.
3. Press `f`. The nozzle turns down and the lift fan takes up load. The throttle now sets the **vertical speed**: centre holds altitude, forward climbs (up to 12 ft/s), back descends (up to 10 ft/s, less near the ground). If you see `ALT HOLD - CENTER THROTTLE`, move your joystick throttle to the centre. The aircraft holds altitude until you do.
4. The stick sets the speed over the ground, the pedals turn the nose.
5. To take off vertically, press `f` on the ground (the throttle goes to idle), then move the throttle a little above half.
6. To land by hand, keep the throttle below the centre until the wheels are down. For an automatic landing press `d`, or pick a site with `Shift+D` below 180 kt.
   - During `AUTOLAND` the aircraft flies itself. Small stick and throttle movements are ignored; the pedals still work.
   - Move the stick or the throttle clearly and you have control: `AUTOLAND OFF - PILOT` appears and the aircraft stops its descent. If you pushed the throttle forward, it climbs. Pressing `d` again also ends the landing.
   - After the touchdown the engine stays at idle. If your joystick throttle is still forward you see `LANDED - THROTTLE TO IDLE`; pull it back before the next take-off.
7. To fly away, press `f` again. The aircraft climbs slightly and accelerates for 30 to 40 seconds. At 185 kt STOVL switches off and `CTOL - THROTTLE UP` appears; keep the throttle forward. Pressing `f` on the way brings you back to the hover.

In the hover the stick commands up to about 47 kt forward and 17 kt backward. The aircraft touches down at about 5 ft/s, a firm landing as on the real one.

### Automatic ground collision avoidance (Auto GCAS)
The aircraft works out all the time whether a recovery would still clear the ground, including rising terrain ahead. `PULL UP` comes first. If you do nothing, `AUTO GCAS` appears, the aircraft rolls wings level, pulls up with about 5 g and gives the controls back when the way ahead is clear. You can pull harder during the recovery, but not push.
- **Switch:** the `AUTO GCAS` knob at the top of the right outboard panel. The `A-GCAS` tile on the PCD shows the state: `ON`, `STBY` (on, but gear down, STOVL or too slow), `OFF` or `FLY UP` during a recovery. It is on at the start; `GCAS OFF` in the HUD reminds you when it is off. The `PULL UP` warning works in both positions.
- **Off by itself** with the gear down, in STOVL flight, on the ground and below 150 kt.
- The throttle stays yours. Recovery height grows with speed, so reduce power in a steep dive.

### High angle of attack
Hold the stick fully back below about 250 kt with the gear up: the nose goes on to **50°** angle of attack, half stick gives 30°. The stick then commands the angle, roll is slow (about 20° per second) and goes around the flight path, and the rudders keep the aircraft straight. Let the stick go and it lowers the nose by itself. You sink fast up there, so keep some thousand feet below you. Under 80 kt the limit comes down, at higher speed too, to stay within 7 g. With the gear down the usual lower limit applies.

### Fuel and range
Full internal fuel (13,100 lb) gives about **1,500 nm** of cruise at Mach 0.78 and 30,000 ft without external stores, 1,400 nm at 35,000 ft, with 1,000 lb left at the end. Take-off and climb are not included. At 30,000 ft the engine burns about 4,400 lb/h when heavy and 3,200 lb/h when light, the hover about 320 lb per minute.

The F-35B carries no drop tanks. For long flights use aerial refuelling: `Shift+L` (or **F-35B Pro > Refuelling Probe Out / In**) brings the probe out on the right side of the nose in 7 seconds: the door opens, the arm swings out and the tube extends forward. Fuel flows only while the probe is fully out.

`Shift+J` (or **F-35B Pro > Call Tanker and Refuel**) calls a KC-130 that appears about 1,200 m ahead (farther when you are fast) at your height and flies straight on at 240 kt. The autopilot goes straight behind its left hose; it takes about a minute. With the probe out it closes at walking pace, pushes the probe into the drogue and holds while the tanks fill: about 2 minutes from empty, faster than in reality so that you do not have to wait. With the probe in it waits behind the drogue until you press `Shift+L`. When the tanks are full it backs off, the tanker reels the hose in and turns away to the right. Then stow the probe with `Shift+L`.

- `Shift+J` during the refuelling leaves the tanker at any time.
- A firm stick movement gives you control and the tanker stays: you can fly the probe into the drogue yourself. `Shift+J` gives it back to the autopilot, **Send Tanker Away** in the menu ends it.
- The tanker comes between 4,000 and 28,000 ft, at least 3,000 ft above the ground, with the gear up, in CTOL mode and with room in the tanks.
- While a tanker is there the PCD shows it on the map, and below it the step, the time left to the contact or to full tanks, the distance to the drogue and the closing speed. The helmet shows distance and time as well.
- The last row of the autopilot page on the PCD shows the state, the fuel, the distance to the drogue and the flow.
- Tankers from the FlightGear AI menu work as well if they have a hose.

### Autopilot
Press `AP` on the main display. The right half becomes the autopilot page, the map stays on the left.

| Key | Function |
|---|---|
| `BACK` | Main page. The autopilot stays on |
| `AP ON` / `AP OFF` | Holds the present altitude and heading / switches everything off |
| `ALT`, `HDG`, `SPD` | First press: hold the present value. Then `-` and `+` change it. Press again to switch it off. With several modes on, a press first selects the one that `-` and `+` change |
| `ROUTE` | Follows the route of the FlightGear route manager (menu Autopilot > Route Manager). Press again to leave it and hold the heading |
| `-`, `+` | 100 ft, 1° or 5 kt per press. Hold the key to run through the values, after a moment in bigger steps |

- Blue is the mode that `-` and `+` change, green is on, amber is on but not possible at the moment; the reason is at the top right.
- The map shows the route in pink. The aircraft begins each turn before the waypoint. After the last waypoint it holds its heading.
- With `ALT` on the aircraft also flies the altitudes of the route: when a waypoint with an altitude is next, FlightGear sets it as the new target. Without `ALT` the route is followed in heading only.
- On the main page the active modes are above the attitude indicator, and `AP` is lit.
- It is the FlightGear autopilot: the dialog (F11) and the keys `Ctrl+A` altitude, `Ctrl+H` heading, `Ctrl+S` speed, `Ctrl+P` pitch and `Ctrl+W` wings level do the same, and the page shows their modes too.
- Turns use up to 30° of bank, from 350 kt up to 45°. The autothrottle uses the afterburner when the speed needs it, which costs a lot of fuel; the page then shows `AB` instead of `THR`.
- Move the stick firmly to take over. The autopilot is off on the ground, in STOVL and during an Auto GCAS recovery.

### Automatic landing on a runway
1. Choose a runway on the map (see the panoramic display below) and wait for `READY`.
2. Press `LAND` in the box (it closes, the state stays at the bottom of the map) or `ROUTE` on the autopilot page. The aircraft follows the pink line, slows down, lowers the gear, lands, brakes and sets the parking brake.

- The line is a turn, a straight leg and a final of 5 NM; 4 or 3 NM, or a downwind and base leg on the free side, if the ground asks for it, and a longer final only if nothing else works. The ground below is measured every 0.2 NM. The line stays 1,000 ft above it on the way where that is possible, at least 300 ft, and 150 ft under the glide path, less close to the runway. The glide path is 3°, up to 4.5° over high ground.
- If the aircraft is too high it circles down in the last turn of the line.
- If there is no free way, the reason is shown, for example `TERRAIN 2.4 NM FINAL`, and `TRY 29` if the opposite runway works. `NO GO AROUND PATH` is only a warning.
- More than 25 NM away the aircraft first flies straight to the airport, and works out the approach when it is near.
- No ILS is needed and none is used: the aircraft works with the coordinates of the runway.
- Limits: 25 kt crosswind, 10 kt tailwind. A go-around follows if the approach becomes unstable; after the second one the pilot has to decide.
- Move the stick firmly to take over. During the landing roll push the throttle forward to take off again.

### Landing by hand
Fly the final at 13 to 14° angle of attack: about 138 kt at 35,000 lb, 147 kt at 40,000 lb, 158 kt at 45,700 lb. The throttle stands between 43 and 52%. When you get slower than that the nose goes down a little by itself; add thrust. With both main wheels down and the throttle at idle the flaperons go up and put the weight on the tyres, so brake then. The speed brake (`Ctrl+B`) helps too. Throttle forward brings the flaperons back.

### Short take-off
For loads that are too heavy for a vertical take-off, up to 55,000 lb.

1. On the runway press `Shift+F`. The nozzle turns down to 48°, the fan vanes turn aft, and `STO ARMED - FULL THROTTLE` appears.
2. Push the throttle fully forward. The aircraft keeps to the runway centreline by itself, also in a crosswind; the pedals take over as soon as you touch them. Do not pull the stick: the aircraft rotates by itself at the right speed for its weight.
3. After lift-off it climbs and turns the nozzle aft. Raise the gear. At 185 kt STOVL switches off as after a hover.

Pulling the throttle back below half stops the take-off while the wheels are on the ground. Full internal fuel without weapons (45,600 lb) needs about **950 ft** and 92 kt on a standard day, 600 ft into 20 kt of wind; 53,300 lb needs about 1,950 ft.

**From a carrier** the same keys apply. Line up with the deck, set the parking brake, press `Shift+F`, then release the brake and push the throttle fully forward. The aircraft knows where the deck ends on the Nimitz class (Nimitz, Eisenhower, Truman, Vinson) and on Kuznetsov and Liaoning: it rotates just before the edge, whatever the speed, and turns the nozzle further down for more lift. On other ships it rotates by speed only.

| Deck ahead | Wind over the deck | Weight that works |
|---|---|---|
| 310 ft | 10 kt | up to 45,600 lb |
| 310 ft | 25 kt | up to 47,500 lb |
| 600 ft | 10 kt | up to 48,300 lb |

48,300 lb from 310 ft with 10 kt of wind ends in the water or close to it: use a longer run or less fuel.

The nozzle turns to 95° at most, 5° forward of vertical. Slowing from 200 kt to the hover takes about 45 to 50 seconds, with the nose a few degrees up.

### Where the lift comes from
The total is 40,500 lb at full thrust, all from the one engine:

| Source | Thrust | Job |
|---|---|---|
| Lift fan (cold air) | 19,210 lb | Lift. Pitch is controlled by moving thrust between the fan and the rear nozzle |
| Rear nozzle (hot gas) | 18,000 lb | Lift, moving forward and back, yaw by swivelling ±12.25° |
| Two roll posts (cold air) | 2 × 1,645 lb | Roll |

The power that drives the fan is taken from the rear jet, so more fan means less jet. Close to the ground, the air trapped between fan and jet carries some of the weight, while hot air drawn into the engine costs a little thrust.

## EO-DAS and helmet display
- Switch it on with `h` (second press), the PCD key `HMDS` or the F-35B Pro menu. It is off by default and needs a running engine and 18 V.
- Speed, altitude and heading move with your head. Horizon, nose marker, flight path and target stay fixed to the outside world. The canopy HUD is hidden.
- The airframe, canopy frame, wheels, weapon bay and outside lights are not drawn. The cockpit fades when you look down (20° to 35°) or to the side and back.
- On a slow approach (below 180 kt with the gear down or more than 6° AoA) the PCD becomes partly transparent. Its keys still work.
- When the flight path marker reaches the edge of the display it is drawn dashed. It then no longer shows the true flight path.
- Both displays turn amber at night and back by day. `Shift+R` overrides this until the next change between day and night.
- Symbol size: `/f35/hmds/visor-scale` (0.3 to 1.0, default 0.66).

## Cockpit
- Hold the mouse over a part to see its name and its key, if it has one.
- Knobs and brightness keys: left click or wheel up increases, middle click or wheel down decreases.

| Where | Control | Function |
|---|---|---|
| Left panel | `HOOK / STOVL`, left and right half | `STOVL` = `f`, `LAND` = `d` |
| | `LDG GEAR` | Gear lever (`g`), locked with weight on the wheels |
| | `ALT GEAR EXTENSION` | Lowers the gear |
| | `LAND / TAXI LIGHTS` | Landing light (works with the gear down) |
| | `JETTISON` | Dumps fuel to hover weight (`Ctrl+F`) |
| | `PARKING BRAKE` | Parking brake |
| Left console | `RUDDER`, `FCS/ENG RESET` | Rudder trim; resets trims, FBW and master caution |
| | `CANOPY` | Canopy (`c`) |
| | `ENGINE RUN / OFF` | Starts (`s`) or stops the engine. In the air click twice within 3 s to stop it |
| Throttle | Top, front and side button | Map and radar range, speed brake, radar mode |
| Below the PCD | `HMD` group | HUD brightness; off, night, automatic, day; EO-DAS (`VIDEO BRT`); canopy filter (`VIDEO CONT`) |
| | `MFD` group | PCD off, night, automatic, day; brightness |
| Centre | `MASTER ARM` | `m` |
| | `A`, `B`, `C/BUR` | COM1, COM2 and master volume |
| | Standby display `BRT` and corner knob | Brightness, altimeter setting |
| | `PEDAL ADJ` | Moves the pedals forward or back |
| Stick | Red button and trigger, top buttons | Fire (`e`), next weapon (`q`), bay doors (`Ctrl+O`) |
| Right panel | `AUTO RECOVERY`, `BATT`, `IPP` | Hover, battery, IPP |
| Right console | `INT LIGHTS`, `HUD COLOR` | Cockpit lights (`Shift+K`), HUD colour (`Shift+R`) |
| Right of the seat | `SAFE` lever | Moves only; ejection is not modelled |

The standby display shows attitude, bank, speed, altitude, heading, Mach, altimeter setting and vertical speed.

All altitudes are those of the altimeter and follow the `BARO` knob (standby display, corner knob). The setting starts at the local sea level pressure. All headings and bearings are magnetic.

## Panoramic cockpit display (PCD)
- **Left half:** topographic map with airports and radar contacts, heading up. The ticks ahead of the aircraft mark half and full range. The map comes from OpenTopoMap over the internet and is kept on your disk (`cache/maps/opentopomap` in the FlightGear home folder), so a place you have visited also works offline. Beyond 10 NM range only airports with a longer runway are shown (800 m at 20 NM, 1,500 m at 40 NM, 2,200 m above); in a new area they appear one after the other. Where airports are close together only the one with the longest runway is drawn: shorten the range to see the others.
- **`TOPO` / `LINES`** at the top left of the map: click to change between the topographic map and contour lines. `NO NET` means that pictures are missing and cannot be loaded; after 3 s the lines are drawn as well. Coastlines are cyan; the other lines are at 180, 500, 1,000 and 1,800 m. Up to 20 NM the lines use the loaded scenery, further out a coarser world elevation table, so small islands and narrow valleys are missing at long range.
- **Choosing a runway:** click an airport on the map. A box shows its distance, bearing, elevation, the fuel left on arrival and four runways with length and ILS frequency; `1/2>` turns the page. Click a runway to choose it: the aircraft works out the approach once (`COMPUTING APPROACH` with a percentage and a bar), then the map shows the whole line in pink with a mark where the final begins. `X` closes the box.
- **`ROUTE`** in the box flies straight to the airport without a runway: the autopilot follows at once and keeps its altitude, or holds the present one. Over the airport it goes on with the same heading; it does not land. You can choose a runway on the way. `ROUTE` again takes the airport out. On the ground it only sets the destination.
- **`ICAO`** next to `TOPO`: enter the code of any airport with the keys on the screen, also one far off the map. Two letters are enough for a list of matches. An arrow at the edge of the map points to a chosen airport that is not on it.
- **`CLR`** next to `ICAO` removes the chosen runway or airport with its line; if nothing is chosen on the map, it removes the route of the route manager. After a landing at the chosen airport this happens by itself as soon as the aircraft stands still.
- **`APT`** and **`TRK`** switch the airports, and the aircraft, ships and vehicles, on the map on and off, for example to clear the map for air combat. The chosen airport and the selected target stay. The radar and the target list are not affected.
- **`TRAIL`** shows the way flown as a yellow-green line. It is always recorded, so it is complete even when you switch it on late. A new one begins with the next take-off after a stop.
- **`LAND`** in the box flies the line and lands, see below.
- **`V-LND`** in the box lands vertically on the middle of the chosen runway, also on one that is too short for the wheels (`RUNWAY SHORT, USE V-LND`). From far away or at high speed the aircraft flies the same approach as with `LAND`, dumps fuel on the final if it is too heavy, slows down into the hover shortly before the runway and sets itself down on its middle, on a long runway already in its first part. Within 5 NM and below 180 kt it goes straight there. The other key changes the kind of landing during the approach.
- The screen itself can be clicked in the cockpit: the bottom keys, the `ICAWS` line, the visor field and the map.
- **Right half:** the attitude indicator and four sections:
  - `ENG`: N1, throttle and nozzle angle (0° = aft, 90° = down).
  - `STORES`: the aircraft from above with its stations. White is the selected weapon, red the same with master arm on, an outline is an empty station. Open bay doors are amber. Below are the selected weapon and all rounds.
  - `FUEL`: quantity with an amber mark at bingo (2,000 lb), flow, and time and range to empty tanks at the present flow and ground speed. A fuel dump is not part of the flow.
  - Status tiles: gear, lift fan, speed brake, weapon bay, Auto GCAS, canopy. Climb rate and height above ground are in the line above them.
- With master arm on the left edge of the map lists the targets, nearest first, with the same numbers as on the map. The selected one is red.
- With master arm on the selected target takes the place of the attitude indicator: type, name, distance, bearing, speed, heading, altitude and closure (`VC`); for an airport the longest runway and the elevation.
- The last line of the target box says whether the weapon can reach the target: `IN RANGE`, `OUT OF RANGE`, `TOO CLOSE` or `OFF BORESIGHT`. For bombs it is `IN ZONE` with the seconds to go; press the trigger at `DROP`. After the release it counts down to the impact. For missiles that time is an estimate.
- The orange arc on the map is the reach of the selected weapon.
- In STOVL flight the landing map opens by itself.
- The `ICAWS` line at the top left shows the most urgent message: warnings red, cautions yellow. `+N` is the number of further messages, `[MC]` is the master caution. Touch the line to acknowledge.
- Contacts come from the radar: within 60° of the nose and inside the selected range. There are none in `STBY`.
- **Bottom keys in flight:** `DUMP`, `LAND HERE`, `START`, `STOVL/HVR`, `VL SITES`, `ARM`, `AP`, `HMDS`. `AP` opens the autopilot page. `HMDS` steps through canopy HUD, helmet display and off. With the engine stopped the first two are `BATT` and `IPP`. The `VL SITES` and `AP` pages have their own sets. The weapon bay switch is on the pedestal below the master arm, `Ctrl+O` and the switch on the stick do the same.
- `y`, or a click on the display frame or the panel round it, brings your head closer to the display; view, angle and zoom return to where they were. If you have already zoomed in on the display by hand, the first press goes to the wide cockpit view and the next one leans in. A smaller `/f35/pcd-view/fov` (default 62) makes it larger. The canopy HUD lies exactly on the outside world only from the normal seat position, not while you lean in. It shows about 8° below the nose; a dashed flight path marker is held at the edge (typical on a slow approach). The helmet display (`h`) shows it in full.
