# F-35B Pro: behaviour that must not change by accident

Read this before changing the aircraft, and run `python3 scripts/check_invariants.py` before and after every change. It takes under a second and does not start FlightGear.

- If you change something listed here on purpose, update this file and the check together. Do not loosen a check just to make it pass.
- The script only sees static rules. Flight behaviour and looks have to be checked in the simulator.
- **[C]** marks rules, or their main values, that the script checks.

## 1. Start-up, electrics and fuel (`Nasal/systems/electrical_fuel.nas`)
- **Cold and dark:** the aircraft starts with everything off. `}` = `power_up_electrical()`, `s` = `start_engine()`, `{` = `PCD._request_shutdown()` **[C]**. `{` works at once on the ground below 30 kt, otherwise it wants a second press within 3 s.
- **Stages (`/systems/f35/startup-stage`):** 0 off, 1 built-in test, 2 ready, 3 engine start, 4 engine ready, 5 flight.
- **Engine start takes about 20 s [C].** Starter with the fuel cut off, fuel at `LIGHT_OFF_N2` (20 %), idle at 68 % N2 / 42 % N1. JSBSim cranks an engine only while `cutoff` is set, so starter and fuel must never open together. The rates are in `Engines/F135-PW-600.xml`. `/f35/engine/egt-degf` adds the temperature peak for the display.
- **Start states [C]:** the `<state>` entries in `F-35B-Pro-set.xml` set `/f35/start-state`; `apply_start_state()` carries it out. FlightGear shows its own text for some names (`parked` reads "Parked, cold & dark"), so do not use those for anything else.
- **Only `engine[0]` is used.** `quickstart()` keeps its name because the Autoflight add-on calls it; it runs `exit_to_ctol()` and `instant_start()`.
- **Power [C]:** `Systems/power.xml` holds the physics (generator, IPP, battery, hydraulics), `electrical_fuel.nas` only the switches and alerts. Never write `main-bus-v` or the voltage from elsewhere. Below 20 V the control surfaces have no power. In flight the battery alone lasts about 100 s.
- **Actuators:** the surfaces are electro-hydrostatic and read `systems/eha/a-on` and `b-on`, one is enough. The hydraulics (`systems/hydraulics/ok`) only move the gear up, the bay doors and the nose wheel. The gear always extends.
- **`Systems/electrical.xml` is empty on purpose [C].** Without it FlightGear loads its generic system, which feeds the instruments whatever the bus does. `_feed_instruments()` feeds them.
- **Refuelling [C: type]:** the F-35B has a probe, so only tankers with a hose fit. `toggle_refuel_probe()` moves the probe (7 s) and is the only one that sets `/systems/refuel/serviceable`: no fuel unless the probe is fully out. `tools/airframe/build_probe.py` writes the probe and its movement; `systems/refuel/offset-*` must be the tip that it prints.
- **Tanker [C]:** `Systems/tanker.xml` moves the tanker in the steps of the FDM and holds the laws (alt-mode 9, roll-mode 5, speed-mode 2); `refuel.nas` only decides what comes next. The tanker is a part of our own model (`Models/Tanker/Tanker.xml`), placed by `fcs/aar/body-*`: moved by Nasal or as a model of its own it would shake. Never move our aircraft to the tanker. `fcs/aar/tip-*-ft` is the tip of the probe, `fcs/aar/drogue-*-ft` and `f35/tanker/drogue-*-m` are the same place. The parts in `Tanker.xml` need their names: SimGear applies movements without names in the opposite order.
- **Join-up [D]:** kept short on purpose, about 75 s from 230 to 360 kt and 105 s from 450 kt. Behind the tanker the throttle stays below the afterburner (0.85). `_join_time()` in `refuel.nas` runs the closing law of `tanker.xml` ahead for the clock on the PCD: change both together.
- **Failures:** `/f35/fail/*`, menu Failures, `failures.nas`. In flight the startup stage stays at 5 when the engine stops, `s` restarts it there.
- **Timers:** `_sys_timer` and the Auto GCAS timer run on simulation time, so that they stop with the pause. `DAMAGE.update()` measures its own time step. `DAMAGE.head()` moves the head every frame: the shudder is faster than the 20 Hz bus can draw. It also sets `/f35/effects/brake-flow`, which the speed brake sound follows.
- **Afterburner [C]:** the table `fcs/fadec-throttle` holds the threshold. `fcs/throttle-pos-norm` above 1 means afterburner; nozzle, flame and sound follow it through `stovl.nas`. `AB_LEVER` is the same lever position, the autothrottle stays below it.
- **Other F-35Bs in multiplayer [C]:** the exterior model reads relative paths only. `sim/multiplay/generic` in `F-35B-Pro-set.xml` sends the values, the load script in `Models/F-35B.xml` has the same list and puts them back. Stores, vapour and dust are not sent.
- **Limits [C]:** `VNE_KT`, `MACH_MAX`, `GEAR_MAX_KT`, `G_MAX`, `STALL_AOA` at the top of `damage_g.nas` are the only place for them.
- **PULL UP:** `AGCAS` decides. `DAMAGE.update()` has a simple sink rule only for the time in which Auto GCAS stands by (`/f35/gcas/ready` 0).
- **Messages [C]:** `ICAWS` shows the state of the aircraft, `notice()` answers an input of the pilot. No `gui.popupTip` and no `screen.log`, except in the QA bench.
- **Canopy and bay doors:** the FDM reads `/canopy/position-norm` and `/baydoors/position-norm` for the drag (`aero/coefficient/CDopen`).
- **Fuel dump [C]:**
  - Highest hover weight: `39500 lb * fcs/stovl-density-ratio` (`hover_max_lbs()`).
  - The target is 300 lb below that, the rate 400 lb/s, and 1500 lb always stay on board. The flow is shared between the tanks in proportion to their contents.
  - It stops at the target. The last step is not shortened: JSBSim ignores very small tank changes and the valve would stay open.
- **If the hover is out of reach** even at the reserve, nothing is dumped and `NO HOVER AT THIS ALT/LOAD` appears **[C]**.
- **`stop_fuel_dump()` is the only way to stop.** It closes the valve and clears a pending hover entry **[C]**. Do not write to `dump-valve` from elsewhere.
- **Published properties (`/f35/fuel/`):** `hover-max-lbs`, `hover-target-lbs`, `dump-remaining-lbs`, `dump-progress`, `auto-stovl`, `dump-status` (empty, `ACTIVE`, `READY`, `RESERVE`, `NOHOVER`).
- **Messages:** no `screen.log` in `electrical_fuel.nas`, `stovl.nas`, `pcd.nas`, `hmds.nas`, `eodas.nas`, `hmds_visor.nas` **[C]**. Warnings go through `ICAWS`, short notes through `notice()`. Its window sits 120 px below the top so that the Autoflight strip (`y = 30..62`) stays free **[C]**.

## 2. STOVL, hover and vertical landing (`Systems/stovl.xml`, `Nasal/systems/stovl.nas`)
### Keys [C]
| Key | Function | Behaviour |
|---|---|---|
| `f` | `toggle_stovl()` | STOVL, trim throttle and hover. Dumps fuel first if too heavy, then enters by itself. Pressed again: cancels the dump, leaves the hover, or returns to it during the transition |
| `d` | `toggle_land_here()` | Lands here from the hover; pressed again, returns to the hover. Outside the hover it enters the hover first |
| `Shift+F` | `toggle_sto()` | Short takeoff: arm or cancel, on the ground only |
| `Shift+D` | `toggle_vl_sites()` | Landing sites within 5 NM |
| `Ctrl+F` | `toggle_fuel_dump()` | Manual fuel dump |

### Speed limits [C]
- **250 kt:** STOVL entry (`STOVL_MAX_KIAS`). A pending automatic entry is also cancelled above it.
- **255 kt:** automatic return to CTOL. `stovl.nas` (`STOVL_MAX_KIAS + 5`) and `stovl.xml` (`fcs/stovl-allowed`) must agree.
- **180 kt:** start of a landing (`LAND_MAX_KIAS`). Lower on purpose, because the descent starts only after the aircraft has slowed down.

- **Hover pitch law:** `fcs/hover-pitch-err-ftlb` and the rate term in `fcs/stovl-pitch-moment-ftlb` take `inertia/iyy-slugs_ft2` (2.2 rad/s, critically damped). Never put a fixed inertia there: the gains would be wrong after the next change of mass.

### Entering and leaving the hover
- Order in `enter_hover()`: speed, engine, weight, `release_autopilot()`, `set_hover_throttle()`, then the STOVL and hover commands.
- **The autopilot locks** (`speed`, `altitude`, `heading`) are released on entry **[C]**. Otherwise the autothrottle writes to the same lever.
- **In the hover the throttle commands vertical speed, not thrust [C].** Centre (0.44 to 0.56) holds altitude, full is +12 ft/s, idle is -10 ft/s. `fcs/hover-trim-thr` finds the thrust for the weight, so the lever feels the same at any load.
- **Pedals [C]:** right pedal turns the nose right. FlightGear passes the pedals to JSBSim with the sign flipped, so `fcs/hover-rud-dz` negates its input.
- **Taxiing [C]:** with the main wheels on the ground the yaw rate and side acceleration feedback to the rudders is off below 50 kt and complete from 80 kt (`fcs/fly-by-wire/yaw/damper-gain-raw`). Otherwise the rudders shake.
- **Nose wheel [C]:** the model turns with the real steering angle (`fcs/nose-wheel-deg`), not with `caster-angle-deg`, which stays 0 here. It is centred with the wheel off the ground.
- **Near the ground** the descent is limited by `fcs/hover-sink-limit-fps` (5 ft/s at touchdown). The hover law runs until both main wheels are down (`fcs/hover-landed`) and is not released at some height above the ground **[C]**.
- **Hardware throttle:** the lever is set to 0.5 on entry. If a joystick then reports its old position, `fcs/hover-lever-hold` holds altitude until the lever has passed the centre (`ALT HOLD - CENTER THROTTLE`).
- **Automatic landing [C]:** while `fcs/autoland-cmd` is 1 the stick is cut off from the hover control and the lever is ignored. Stick travel of 0.25 for 0.3 s or lever travel of 0.10 gives control back to the pilot. A single lever jump above 0.12 is a joystick reporting its position and does not count. After the touchdown `fcs/autoland-park` keeps the engine at idle until the lever has been at idle; both the switch in `stovl.xml` and `throttle-pos-norm` in `F-35B-jsbsim.xml` need it.
- **Leaving in the air [C]:** lift is not cut at once. `fcs/stovl-out-cmd` turns the nozzle back gradually, the aircraft climbs slightly and accelerates, and STOVL ends at 185 kt (`OUT_END_KIAS`). The pitch target (`fcs/stovl-out-theta-deg`) stays until the lift has faded.
- **On the ground** the throttle goes to idle and the aircraft does not lift off by itself. It takes off above 0.58, also after an automatic landing. Touchdown does not clear the hover command; `fcs/hover-landed` removes the lift.
- **Target selection:** `APG81.next_target()` is the only way to select a target, nothing is locked by itself. The gun is the exception: no contacts on the map, the HUD points to the one closest to the nose. `APG81._groups()` decides which contacts suit the weapon. Master arm on or off clears the selection.
- **One engine [C]:** the lift fan and roll posts are forces in `stovl.xml`, not engines. Their power comes out of the main jet.
- **Short takeoff [C]:** `fcs/sto-cmd` together with `stovl-cmd`, `auto-hover-cmd` and `stovl-out-cmd`. On the roll the nozzle stays at 48° and a nose-down moment holds the nose wheel down until `fcs/sto-vr-kts`. At the rotation the nozzle turns further down for lift, then `fcs/sto-tilt-rad` turns it aft on a fixed schedule over the speed and the nose holds 12°; the climb rate must not steer the nozzle, that made the aircraft porpoise. On the roll `fcs/sto-track-*` holds the runway centreline with nose wheel and nozzle while the pedals are centred; `set_sto_track()` in `stovl.nas` supplies the line and, on a ship, the deck velocity and the length of deck ahead (`fcs/sto-deck-ft`, 0 = runway): the aircraft rotates 1.5 s before the edge even below `fcs/sto-vr-kts`. `update_transition()` must not cancel it while the wheels are still on the ground. Back to the hover is refused while the aircraft is too heavy for it.
- **High angle of attack [C]:** `Systems/high-aoa.xml` takes tail, flaperons and rudders over between 22° and 31° and commands up to 50°. Off with the gear down, on the ground, in STOVL and above 300 kt; below 22° the normal law is untouched. The normal law fades out by `1 - fcs/high-aoa/w` and has no integrator in the air that could wind up.
- **Auto GCAS [C]:** `agcas.nas` decides, `Systems/gcas.xml` flies. The recovery replaces the stick inside the FDM (`fcs/gcas/stick-pitch`, `fcs/gcas/stick-roll`); the normal and the high angle of attack law must read these two and not `fcs/elevator-cmd-norm` / `fcs/aileron-cmd-norm`. Never write to `/controls/flight` for it, the joystick and the autopilot would fight it. The hover law keeps the plain stick, because the recovery is off in STOVL, with the gear down, on the ground and below 150 kt. The forecast (`AGCAS_MAX_G`, lift limit) has to stay below what the aircraft really pulls. The pilot can pull harder during a recovery, not push.
- **Autopilot [C]:** `Systems/autopilot.xml` only translates the FlightGear locks and settings, `Systems/ap.xml` holds the flight laws. They add a load factor and a roll rate to the normal law and never write to `/controls/flight`; only the autothrottle moves the lever, up to full afterburner. Off on the ground, in STOVL, at high angle of attack and during a GCAS recovery. Stick travel of 0.3 releases the locks, except in passive mode.
- **Load factor of the autopilot [C]:** the normal law closes the load factor itself (`fcs/law/load-cmd-g` against `accelerations/a_n`). `fcs/ap/pitch-g` is added to its command as it is; do not add a second load factor loop in `ap.xml`, the two would work against each other.
- **JSBSim integrators** keep counting behind their `clipto` limit. Set the input to 0 at the limit.
- **Start in the air [C]:** the pitch law has no integrator in the air. `fcs/fly-by-wire/pitch/ground-int` counts only on the main wheels and starts again at zero, so the trim of FlightGear cannot leave it wound up.
- **Autopilot page [C]:** `Nasal/systems/autopilot.nas` and `Nasal/displays/pcd_ap.nas` keep no state of their own about what is on. They set and read `/autopilot/locks`, `/autopilot/settings` and the route manager, so page, F11 dialog and Ctrl keys agree. Switching a lock off forgets its target; the next time it holds the present value.
- **Automatic landing on a runway [C]:** `autoland.nas` works out one line from the aircraft to the threshold and never changes it on the way; ground that was not loaded then is measured once when the aircraft is within 3 NM. `Nasal` steers along the line (`path-hold`, `fcs/ap/path-phi-deg`), `Systems/approach.xml` flies final, flare and roll (`approach-hold`) at the rate of the FDM. Both use the same frame of the runway (`_frame()`), otherwise the aircraft jumps sideways when the final begins. The turns are laid out for 25° of bank at 220 kt: a higher `ALAND_KT` needs wider ones, they follow by themselves. The height of the line has rounded corners and is level for the last 0.6 NM before the final; turns and speed are commanded gradually, and the speed brake opens only as far as the throttle cannot do it.
- **Altitude targets:** the altimeter needle lags some seconds. A hold starts from `settled_altitude_ft()`, and the target of the flight law gets `altimeter-error-ft`, never the difference to the needle.
- **Auto GCAS and the landing line [C]:** GCAS looks straight ahead and would take over in a turn beside a hill. It stands by only while `ALAND.on_line()` says that the aircraft is on its measured line; off it, or over ground that was not loaded, it is back at once.
- **Route:** FlightGear turns to the next waypoint only after passing the last one. `AP._lead_turn()` moves `current-wp` on earlier, by the turn radius. The bank limit (`fcs/ap/phi-limit-deg`, 30° to 45°) belongs to the same calculation. With the GPS steering, `autopilot.xml` compares the course with the ground track, not with the heading.
- **Keys 6 and 7 of the PCD** need the `mod-up` binding to `AP.release_key()`, otherwise `-` and `+` keep running.
- **Weapon bay switch:** `sw_wpn_bay` on the pedestal, the same as `Ctrl+O` and the switch on the stick.
- **Stores models [C]:** `Models/Payload/stores/` and `Models/Payload.xml` are written by `tools/stores/build_stores.py`. Stations 5 and 7 hang on the inner bay doors and turn with them. The inner doors open to 90°: more would run into the gun pod.
- **Fuel tanks [C]:** two internal tanks, no drop tanks. A `<feed>` to a tank that does not exist crashes JSBSim at start.
- **Altitude [C]:** no STOVL entry above 10,000 ft (`STOVL_MAX_ALT_FT`).
- The hover is cancelled by `f`, `Ctrl+F`, more than 250 kt, or an engine stop.

### Aerodynamics and control laws (`F-35B-jsbsim.xml`)
- **The laws invert the tables [C].** `fcs/law/tail-power`, `roll-power`, `rudder-power` and `brake-tail-deg` are worked out from the tables in `<aerodynamics>`. Change a table and these have to be calculated again.
- **Stick feel [C]:** the load factor asked gets smaller with dynamic pressure (`fcs/law/load-cmd-g`), and both stick curves are soft around the centre. Without this a fifth of the stick moves the nose 15° in a second at 160 kt. Gear down, the roll has a curve of its own, about half the rate.
- **Speed stability [C]:** gear down and flown by hand, `fcs/law/slow-g` lowers the nose above 14° angle of attack. It is off with the autopilot, which holds the speed itself, and in STOVL.
- **After landing [C]:** `fcs/fly-by-wire/brake/ground-lift-dump` raises the flaperons with both main wheels down and the throttle at idle above 40 kt. The weight on the tyres makes the brakes work; do not raise the friction of the tyres instead.
- **One source for the flaps [C]:** `dCZ_tef`. `CLtef` takes the lift from it and `CXtef` its forward part less the induced drag it adds. No fixed flap lift next to the table.
- **Fuel flow [C]:** displays read `propulsion/fuel-flow-total-pps`. The engine alone leaves out the correction for speed and height and the IPP.

### Flight model (`Systems/stovl.xml`)
- **`fcs/stovl-power-norm`** is 1.0 with the engine running and N1 at 42 or more, 0 when stopped **[C]**. No ramp above idle: the thrust already comes from the engine (`fcs/stovl-gross-lbs`).
- **`fcs/stovl-density-ratio`** = `atmosphere/rho-slugs_ft3 / 0.0023769` and is part of `hover-trim-thr` **[C]**. JSBSim has no `atmosphere/density-ratio`.
- **Speed targets [C]:** -30 to 85 ft/s fore and aft, ±35 ft/s sideways.
- **Nozzle:** 0 to 95° (1.6581 rad). In the hover it tilts back up to 0.35 rad (`fcs/hover-tilt-limit-rad`) and forward only 5°. The rest of the braking comes from raising the nose (`fcs/hover-brake-pitch-deg`, up to 7° above 80 ft). If the aircraft sinks at full thrust, the tilt is reduced to 0.05 rad.
- **Nozzle speed [C]:** `fcs/nozzle-actuator` limits it to 0.663 rad/s (95° in 2.5 s), so no mode change can make it jump. `fcs/stovl-blend` does not fade out before the nozzle is up, and `stovl.nas` closes the doors only after that.
- **Swivel duct model [C]:** three parts, nested: part 1 carries part 2, part 2 carries part 3 with the nozzle and the flame. Bearings 2 and 3 turn against each other by the same angle and bearing 1 cancels the sideways swing, so the jet stays in the middle from 0 to 95°. Geometry, texture and angle tables come from `tools/engine/build_engine.py`; do not edit the `F35-Swivel-*` files by hand. The duct has to stay inside a radius of 0.64 m (fuselage bay).
- **Liveries:** the four painted ones (`USMC_*`, `RAF_*`, `Factory_Primer`) and `HaveGlass/normalmap.png` are written by `tools/livery/build_liveries.py` from the mesh and texture coordinates of `Models/F-35B.ac`. Manual edits are lost with the next run; run it again after changing the airframe.
- **Firewall of the engine bay (`seals()` in `build_bays.py`):** it reaches the skin all round. A smaller one lets the view pass under the swivel duct and through the empty fuselage to the sky. Its rim sits at x 3.59, ahead of the toothed front edge of the door opening.
- **Afterburner flame:** `Models/Effects/Afterburner/flame.frag` draws the fire in the duct (`Furnace`, only its far side, so the petals hide it from the side) and the plume (`Plume`). `flame.ac` is written by `tools/effects/build_flame.py`. The fire is symmetrical round the engine axis: 15 fixed vanes, streaks that move aft only. No noise that drifts sideways or upwards, that looks like a wood fire. The furnace must stay inside the duct and the petals. Both read `f35/engine/reheat-glow` through the emission of their material (0.32 = full dry thrust, 1 = full afterburner), so the fire grows without a jump and other pilots' aircraft show their own state. FlightGear seems to ignore `<factor>` next to `<factor-prop>`: do not scale there. `ab-scale` drives the sound. It uses `vapor-cloud.png` of the vapour.
- **Nozzle petals [C]:** they follow `/f35/engine/nozzle-norm`, written by `stovl.nas` only. FlightGear writes its own figure to `engines/engine[0]/nozzle-pos-norm` in every step of the FDM; sharing that property makes the nozzle flicker. The same goes for every value FlightGear or the FDM writes: one writer only (`check_one_writer`).
- **Hover thrust [C]:** the climb rate control goes through `fcs/hover-auto-thr-smooth` (0.1 s). Without the filter it answers its own thrust in the next step of the FDM, and thrust, N1 and the petals tremble in gusty air.
- **Vapour over the wing [C]:** `Models/Effects/vapor/vapor.frag` follows each ray through a box and finds the cloud over the surface map. Box, maps and noise are written by `tools/effects/build_vapor.py`; run it after a change of the airframe. The pictures must stay grey with alpha (FlightGear compresses coloured ones, the heights then turn into steps) and must be read with `PICTURE()` (normal filtering makes stripes). `damage_g.nas` sets the strength from the load (nothing below 4 g, full at the 7 g limit), height and humidity; a high angle of attack alone makes no vapour. It is a translucent mist: at most two thirds opaque, also from behind.
- **Lift fan and door interiors [C]:** `Models/Airframe/` is written by `tools/airframe/build_bays.py`, which measures the doors and bays of `Models/F-35B.ac` and copies the door movements. Run it after changing a door or a hinge.
- **Landing gear [C]:** `tools/airframe/build_gear.py` writes `Models/Gear.xml` and the locking struts and hinges in `Models/Gear.ac`. Each leg swings about one fixed hinge while its shock strut is drawn into the cylinder; the main strut also turns about its own axis, so the wheel lies along the door. All parts move with the leg and lie inside the bay before the doors close. The `select` animation only saves drawing behind shut doors, it must never hide a part that sticks out. The ceiling of the main bays is raised to 0.49-0.56 m for the wheels. The torque links fold when the struts are pressed in. The legs move between 0.30 and 0.90 of `position-norm`, the doors outside of that.
- **Thrust budget [C]:** 40,500 lb (Lockheed Martin product card), all from the one engine: lift fan 19,210, rear nozzle 18,000, roll posts 2 × 1,645. The split between fan and nozzle follows from the moment balance. The forces act where the parts sit on the 3D model (fan `x 212.1`, nozzle `x 528.0`: the axis of the jet with the nozzle down, same point for the thruster, roll posts `x 408.9, y ±107.1 in`). No lift is added that does not come from the engine.
- **Fan power is taken from the jet** (`fcs/stovl-nozzle-sched`). Pitch control moves thrust one for one between fan and nozzle (`fcs/stovl-shift-lbs`); the total does not grow. Yaw comes from swivelling the nozzle (±12.25°), not from a separate force. The roll posts do not change the total either.
- **Tail and jets are one control law.** While the hover law is active `fcs/stovl-tail-deg` drives the tail; `fcs/stovl-tail-w` mixes it with the normal law, which works from the present tail angle and takes over without a jump. Do not multiply the tail command by `stovl-blend`: the nose pitches up to 60° on the way out.
- The hover limit of 39,500 lb leaves 2.5% for control and differs from 40,500 lb on purpose.

### Geometry and ground handling (`F-35B-jsbsim.xml`)
- **One coordinate system [C]:** structural x (in) = 328.94 + model x / 0.0254, z (in) = 20 + model z / 0.0254. Wheels, structure contacts, tanks, stations, eye point and jets all come from the 3D model this way.
- **Heights [C]:** `position/h-agl-ft` and FlightGear's `/position/altitude-agl-ft` are the height of the centre of gravity, about 7 ft on the ground. Everything that looks for the ground uses `fcs/wheel-height-ft`, 0 with the wheels on the ground. It contains the position of the main wheels.
- **Vertical centre of gravity:** on the axis of the engine, so full power does not pitch the aircraft.
- **Stores [C]:** every station has a point mass and a drag area at the same place. `SMS` in `weapons.nas` writes both.
- **Steering:** at most 0.4 g sideways at full pedal. The aircraft tips over its outer main wheel from about 0.8 g.
- **Rotation:** with the main wheels on the ground the stick also moves the tail directly (`fcs/fly-by-wire/pitch/ground-weight`); a load factor cannot be commanded there.
- **Doors:** `/f35/stovl/doors-closed-norm`, 1 closed. It is no longer kept in the mixture lever.
- **Control surfaces [C]:** the model turns them by the angles of the FDM at 1.0: tail 25°, leading edge flaps 25°, rudders 30°, flaperons 21.5°.

## 3. Displays (`Nasal/displays/`, `Models/Instruments/PCD/pcd_3d.xml`, `Models/Cockpit.xml`)
- **Altitude and heading:** all displays, the autopilot and its page use the altitude of the altimeter (`alt_ft` of `f35_bus`) and magnetic headings (`mag_deg()`). The altimeter setting follows the local pressure for 20 s after the start, because the weather arrives late, or until the pilot turns the knob.
- **Canopy HUD [C]:** it lies 1:1 on the outside world, seen from the normal eye point. `HUD_PX`, `HUD_PY` and `HUD_NOSE_Y` are measured on `hud_3d.ac`: measure again after a change of the glass or of the eye point. Ladder, flight path marker, target box and impact point go through `_hud_xy()`; the helmet display uses the same direction functions.
- **Time to touchdown on the hover page [C]:** `SINK` in `pcd.nas` is a copy of the table of `fcs/hover-sink-limit-fps`.
- **Multiplayer [C]:** animations and effects use relative property paths. With an absolute path every other F-35B shows the state of the viewer's own aircraft.
- **PCD bottom keys [C: labels and `btn_N` to `PCD.press_key(N)`]:**

| Page | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 |
|---|---|---|---|---|---|---|---|---|
| Flight | `DUMP` | `LAND HERE` | `START` | `STOVL/HVR` | `VL SITES` | `ARM` | `AP` | `HMDS` |
| Engine off, starting | `BATT` | `IPP` | same | same | same | same | same | same |
| VL SITES | `BACK` | `STOVL/HVR` | `LAND HERE` | `NEAR 5NM` | `PREV` | `NEXT` | `GO LAND` | `ROUTE WP` / `ABORT` |
| AP | `BACK` | `AP ON` / `AP OFF` | `ALT` | `HDG` | `SPD` | `ROUTE` | `-` | `+` |

- The same label calls the same function on every page (`STOVL/HVR` = `f`, `LAND HERE` = `d`).
- **`HMDS` = `h` = `EODAS.cycle_hud()` [C]:** canopy HUD (green), helmet display with EO-DAS (cyan), off (dim).
- **Left panel [C]:** `sw_left_stovl` = `f`, `sw_left_hover` = `d`, `sw_jettison` = `Ctrl+F`.
- **PCD right half [C: tiles]:** sections `ENG`, `STORES`, `FUEL` and the status tiles (`_build_*` / `_update_*` in `pcd.nas`). The fuel dump box sits on the map, because the lower strip is full.
- **Weapon reach [C]:** `ENVELOPE` in `weapons.nas` is the only source for the `SHOOT` cue, the range text and the arc on the map. `speed` has to match `Submodels.xml`. Bombs are checked by azimuth only, since the target is far below the nose at the moment of release.
- **Stations [C]:** `/sim/weight[n]/selected` (n = station - 1) is the only place that says what hangs where. Models, weight, drag, counts and the PCD read it, and a release sets it to `none` (`SMS._take()`, order in `STATION_ORDER`). `SMS.spent` keeps the outline on the PCD and the pylon on the wing. The aircraft outline (`PLANFORM` in `pcd.nas`) is the output of `tools/planform.py`; run it again when the shape of `F-35B.ac` changes.
- **Topographic map (`pcd_map.nas`) [C]:** a tile stays in its place of the list and keeps its old picture until the new one is loaded, so the map never goes dark. The server belongs to volunteers: at most two downloads at a time, a growing wait after every failure, no loading ahead, and the credit line stays on the map. Tiles are stretched between their true edges, so that they agree with `_map_xy()`.
- **Map keys and trail (`pcd_map.nas`, `pcd_trail.nas`) [C]:** `PCD_MAP.TOP` holds place and width of the keys for drawing and clicks. `arrived()` removes the plan only at rest near the chosen airport and never while `ALAND.phase` is set. `APT` and `TRK` only hide markers: the selected target always stays on the map. The trail is recorded whether it is shown or not.
- **Clicks on the PCD [C]:** the first placement of the canvas needs `capture-events`; a second placement on the same object does not match. `PCD_MAP.click()` does the whole hit test of the map. A click on a softkey ends with `AP.release_key()`, because the screen reports no release.
- **Contour map [C]:** fills the whole left half without a ring. The grid is fixed to the ground and one step runs per tick; lines are drawn on a hidden layer and swapped in when complete. Outside the loaded scenery, and above 20 NM range, the elevation comes from `elevation-5min.dat` (2160 × 4320 bytes, `tools/terrain/make_elevation.py`). A map point and a symbol at the same place must coincide (`_move_topo`, `_project_tsd`). The lines run only while the topographic map is off or has gaps. Step first, then move: the new layer has to appear in the tick in which the old one is hidden.
- **Fuel dump box:** `AUTO-DUMP -> STOVL` or `FUEL DUMP ACTIVE` with fuel, weight, target, remainder and percentage; the HUD status line gives the short form. The old `DUMP [Ctrl+F]` prompt stays removed **[C]**.
- **Stencil labels [C]:** `lbl_master_arm`, `lbl_right_batt`, `lbl_auto_rec`, `lbl_jettison`, `lbl_left_stovl`, `lbl_left_hover`, `lbl_gear_ind`.
- **Canopy modes (`/f35/canopy-tint-mode`) [C]:** 0 clear (default), 1 tinted, 2 night vision. From inside, the canopy is visible only in 1; the ALS night filter runs only in 2.
- **`f35_cockpit_unfiltered.eff`:** `use_filtering`, `use_night_vision` and `use_IR_vision` stay `false` **[C]**, so the night filter does not touch the cockpit. This includes the gear handle, the pedals and the outer shell (`case` in `F-35B.xml`): with the filter on they glow bright orange under the cockpit lights. New cockpit objects must be added to the effect lists in `Cockpit.xml` or `pcd_3d.xml`.

### EO-DAS and helmet display (`eodas.nas`, `hmds_visor.nas`)
- **Optional:** `/f35/hmds/das-active` and `ir-mode` default to `false`, all `alpha-*` to 1.0 **[C]**. With EO-DAS off nothing looks different.
- **Keys [C]:** `h` = `EODAS.cycle_hud()`, `Shift+L` = `toggle_refuel_probe()`, `Shift+J` = `AAR.key()`, `Shift+R` = `EODAS.toggle_ir()`.
- **Look direction:** looking down (-20° to -35°) or to the side and back (8° to 32°) fades tub, seat, centre console and side panels to 0.06. `hide-airframe` is 1 at every angle while EO-DAS is on in the cockpit view **[C]**; tied to the angle, parts would pop out of sight. The path is relative, so multiplayer aircraft are not affected.
- **Approach:** below 180 kt in the air with more than 6° AoA or the gear down, the PCD goes to 0.45 and the tub to 0.30 whatever the look direction. On the ground only when looking down. PCD screen, frame, keys and hood follow `alpha-panel`, the other PCD parts follow the tub.
- **Return:** switching EO-DAS off or leaving the cockpit view sets all three opacities to 1.0 at once.
- **Fading is done in the effects, not with `alpha-prop` [C: effect assignments].** `alpha-prop` flattens objects with several materials to one colour, and `model-combined` disables transparency. The effects are `f35_das_*.eff`.
- **Write opacities only when they change** (`_das_set`). Writing the same value already invalidates the technique and the object stays opaque.
- **No `canvas.Window` for the helmet display [C].** FlightGear 2024.1 blocks clicks under the window even with `capture-events = 0`. The symbols go straight onto `canvas.getDesktop()`.
- **One set of symbols:** the helmet display uses `HMDS._build_hud()` and `_draw()` and thins them out with `_restyle()`. Add new symbols in `hmds.nas` only.
- **Bottom rows of the canopy HUD [C]:** they stay between `y = 832` and `862`: the pitch ladder ends at 814, and below about 875 the hood covers the glass. The helmet display keeps its own positions.
- **Two depths:** horizon, pitch ladder, nose marker, flight path and target are fixed to the world (`_place()`, every frame). Numbers move with the head. Size: `/f35/hmds/visor-scale` (0.66).
- **Layout [C]:** numbers stay above the edge over the PCD. When zoomed out `_set_lift()` raises them by up to `VISOR_LIFT_MAX`; the scale stays. `_limit_fpm()` keeps the flight path marker inside `VISOR_BOX` and draws it dashed at the limit.
- **Colour:** with `ir-mode` on, both displays are amber, otherwise both are teal, by day and night (`_hmds_colors`) **[C]**. By day the canopy HUD draws a dark offset copy behind its symbols (`HMDS.shade`), the helmet display always. `ir-mode` switches on when the sun angle passes 1.38 rad and off by day; `Shift+R` holds until the next change.

### Cockpit night lighting (`cockpit_lights.nas`, `Models/Lights/cockpit_lights.xml`)
- Five amber point lights, brightness `/f35/lighting/cockpit-norm`. `Shift+K` = `COCKPIT_LIGHTS.cycle()`: automatic (default, 0.60 at night), off, dim, bright **[C]**. Off below 18 V.
- The `dim-factor` path is relative **[C]**, so the lamps of multiplayer aircraft stay dark.

## 4. Models and materials (`Models/`)
- **AC3D files [C]:** in `Cockpit.ac`, `Gear.ac` and `pcd_3d.ac` the object count matches the sum of `kids`, and material and vertex indices are valid.
- **Object names [C]:** animations, effects and click actions refer to objects by name. A renamed object loses them without an error. Adding objects is fine.
- **Pivots (`Cockpit.xml`) [C]:** `stick` `(-5.10, 0.46, 0.40)`, `handle` `(-5.44, -0.43, 0.63)`. `throttle` does not rotate; it slides 0.22 m forward on a rail.
- **PCD position:** `x-m = -5.525`, `y-m = -0.0087` (aligned with the tub, **[C]**), `z-m = 0.715`, `pitch = -17°`.
- **PCD frame [C]:** `pcd_bezel_left` and `pcd_bezel_right` exist together and are symmetric about `Z = 0` (`|Z| = 0.360..0.372`). The frame is 12 mm wide and stands 5 mm proud of the screen, at the bottom 2 mm so that the keys stay in front.
- **PCD screen [C]:** `pcd_screen` is 720 × 270 mm (`SCR` in `ckpath.py`), the same 8:3 as the image. The texture is 2048 × 768, the drawing units stay 1024 × 384.
- **PCD hood [C]:** `glare_top` is the shell of the instrument panel: a single open sheet from the display frame out to both wings and up to the lip (`hood()` in `model.py`), with only `f35_das_panel`. `pcd_bezel_top` does not rise behind it (limit 0.176 m). The upper side (`deck()`) belongs to `cockpit` and has to reach under the windscreen arch, otherwise the outside shows through the gap. A second layer would darken the outside view in EO-DAS.
- **PCD close look (`pcd_view.nas`) [C]:** `y` = `PCD_VIEW.toggle()`. The frame (except its lower part) and the shell do the same on a click. The field of view is chosen so that the display fills the width of the window. It adds its eye offset as a difference only, because `damage_g.nas` uses the same values.
- **Screen brightness [C]:** `pcd_screen` = `/f35/lighting/pcd-norm`, `sfd_screen` = `/f35/lighting/sfd-norm` (battery times knob), default 1.0.
- **Side consoles [C]:** `console_panel_L` and `console_panel_R` sit outside the throttle and stick, `|Z_ac| = 0.515..0.615`. In AC axes `+Z` is left (FlightGear `-y`).
- **Gear lever:** `controls.gearDown(-1)` is refused with weight on the wheels (`electrical_fuel.nas`). Retracting the gear on the ground can crash JSBSim.
- **Cockpit textures [C]:** `Models/Cockpit/ck_tub.png`, `ck_seat.png`, `ck_ctl.png` and `Instruments/PCD/ck_pnl.png` contain colour, wear and shading; the materials are white. A `material` animation on these objects darkens them. Sizes must be powers of two.
- **`panel_legends`** (in both models) is the panel lettering at night, drawn only when `f35/lighting/cockpit-norm > 0.01` **[C]**. The path is relative.
- **Cockpit generator (`tools/cockpit/`):** `Cockpit.ac`, `pcd_3d.ac` and `ck_*.png` are generated by `build.sh`. Manual edits are lost with the next run.
- **Clickable controls [C]:** the parts between `BEGIN/END generated controls` in `Cockpit.xml` and `pcd_3d.xml` are written by `genxml.py`, which holds the table of actions and tooltips. The logic is in `cockpit_switches.nas` (`CKPT`). Every generated `pick` object must exist in the model, have a label and do something.
- **Labels of the controls [C]:** `tooltips.nas` replaces two methods of FlightGear's label window: a label needs a resting mouse, goes away after 2.5 s or with a change of the view, and does not pop up on a click. Do not change the archived mouse preferences, they apply to every aircraft. The labels of the PCD keys come from `PCD.key_name()`, which must keep the order of `press_key()`.
- **Cockpit walls:** side walls, floor and front wall belong to the object `cockpit` and cover the inside of the fuselage. They must stay inside `case` and `arch`, or the outside paint shows through.
- **The old `panel` object** stays in the file but is hidden in `Cockpit.xml`, so that it does not flicker against the PCD.
- **Canopy [C]:**
  - An object in `F-35B.xml` has only one `<effect>`. SimGear keeps the first one and ignores a `<condition>` inside `<effect>`.
  - `canopy` uses `f35_canopy_glass`. `rendering-hint = transparent`, `transparent = true` and `DepthSortedBin` are required, otherwise `model-combined` draws the glass opaque.
  - `ac3dmat4`: `emis 0 0 0` and `0 < trans < 1`. `rgb` tints the reflection; making it darker removes the reflection. `eots` uses this material too.
  - Opacity is 0.72 from outside and 0.20 from inside (tinted). If `trans` of `ac3dmat4` changes, the `offset` in `F-35B.xml` has to change with it.

## 5. Known limits
- **Autoflight add-on:** while `autoland` or `autotaxi` runs, the add-on writes to the throttle itself. `release_autopilot()` releases only the stock autopilot locks, so switch the add-on off before entering the hover.
- **`f` on the ground when too heavy** dumps the fuel on the ground and then switches to STOVL. Press `f` again to cancel.
- **High altitude:** with the default load there is no hover above about 3,700 ft, even at reserve fuel.
- **Harmless log line:** `Cannot add listener to tied property .../replay-state` comes from FlightGear's own `view.nas`.
