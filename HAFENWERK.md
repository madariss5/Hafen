# Hafenwerk — showroom and tuning workshop

Enter **Hafenwerk · 3D-Tuning** from the main menu or tap GARAGE while driving.
The selected drivable model itself is parked in an isolated workshop. Drag the
uncovered 3D area, choose Front/Seite/Heck, and use +/- to zoom. Fahren returns
to the previous road location at rest. Parts can be installed without currency,
accounts, network access or purchases.

- Karosserie: fitted carbon front splitter, rear diffuser, sculpted side sills,
  fender extensions, additional wing and hollow exhaust tips. The components
  are original parametric meshes following the licensed vehicle silhouette.
  They are additions, not bespoke replacement bumper/hood meshes.
- Räder: nine accessory alloy geometries, eight finishes, three larger alloy
  diameters (constant outer tyre diameter), width, six caliper colours, rounded
  tyre carcass and tread grooves. The custom disc rotates while the caliper
  follows the steering frame. Original wheels remain available.
- Lack & Folie: factory paint, 16 swatches, custom colour picker, four finishes,
  three stripe layouts, six stripe colours, and recognised window tinting.
  Audi's source glass remains opaque. Stripe shader is applied to paint
  surfaces only.
- Motor, Fahrwerk, Antrieb: six engine selections (including stock), upgrades
  for engine, turbo, intake, ECU, fuel, exhaust, brakes, spring rates, ride
  height, tyre grip, weight, drivetrain, shift delay, final gearing. Simulation
  power figures are not certified manufacturer specifications. Engine swaps
  select from six recorded vehicle sound banks. The M2 shares the M4 recording.
  Motor audition, headlights, underglow, plate presets, canards, tow ring, visual camber,
  front/rear spring bias, damping, anti-roll, steering lock, throttle response,
  grip assist and aero settings are now available.
- Garage: three persistent setup slots per vehicle, reset to stock, existing
  optional 4K city surface choices and model credits.

Existing per-car entries in user://hafen_tune.json are normalized without
changing the file location. Presets live under _profiles. Invalid values are
clamped and writes go through a temporary file. No city, parking, driving
camera or original model is removed. No multiplayer, account system, character
editor or real-money store is introduced.

Regression: tools/workshop_smoke.gd tests native control signals, the workshop
camera, all five cars' body parts, paint, tires, powertrain, original/tuned
road contact, save/reset and profile restoration. The other existing smoke
tests still check city, lights, driving and multi-touch camera controls.

## Modellpakete
Karosserie → Modellpaket offers Street and Club for all five models. Each car has a different splitter cross section, rocker return and diffuser channel layout, fitted at runtime from 15 measured stations per bumper, tyre width and axle locations. Selecting Einzelteile restores individual lip/side/diffuser choices. These are original 3D add-ons. No manufacturer CAD, trademarked body kits or replacements for the underlying bumpers are included.

Design references (links only):
- [G82 front lip and diffuser](https://global.adro.com/products/bmw-g82-m4-widebody-complete-v2)
- [F87 splitter and sills](https://arnoldclarkbmwparts.com/products/f87-m-performance-splitter-side-skirt-kit)
- [R35 circuit aero](https://varis.co.jp/product/nissan/cba-r35-circuit-ver-gt-r/)
- [R8 aero](https://vorsteiner.com/collections/audi-r8-aero)
- [FD under sweep](https://www.nengun.com/re-amemiya/under-sweep-rx7-fd3s)

Engine playback now has a dedicated per-vehicle low pass filter varying with load, rpm and exhaust setting. Audio sources unchanged.
