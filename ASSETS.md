# Assets

Die bestehenden Assetpakete sind laut ursprünglichem Projekt CC0. Der neue CarConcept-Wagen ist CC BY 4.0.

- Poly Haven, https://polyhaven.com : Asphalt, Beton, Ziegel, Gras, Fels, Metall, Holz, Putz, Schotter, Erde, Straße, Dach. 4K für Asphalt, Beton und Ziegel, sonst 2K. Normal- und Roughness-Maps liegen daneben.
- Kenney Car Kit, https://kenney.nl/assets/car-kit : Fahrzeuge, Räder, Spoiler, Kegel.
- Rgsdev, Free Low Poly Vehicles Pack, https://opengameart.org/content/free-low-poly-vehicles-pack : Bus, Limo, Pickup, Muscle, Roadster und weitere.
- Kenney City Kit Commercial und Suburban: Gebäude.
- Kenney Nature Kit: Bäume und Klippen.
- Kenney Racing Kit: Leitplanken und Streckenprops.

Motorsounds `assets/audio/*.wav` sind im Projekt erzeugt, eine Schleife je Motortyp.

## Harbor GT – realistisches Fahrzeug
- Car Concept, Eric Chadwick / Darmstadt Graphics Group GmbH (2024); basiert auf einem Public-Domain-Entwurf von Unity Fan. Quelle: https://github.com/KhronosGroup/glTF-Sample-Assets/tree/6927e3f720516e33929f0361d564a2c075f4b3d2/Models/CarConcept . Lizenz: https://creativecommons.org/licenses/by/4.0/ . Modifikationen: Markenlogos, Demo-Animationen und Kennzeichen entfernt, Glas für Mobile eingerichtet, umbenannt, Radgruppen an Fahrwerksphysik angebunden. Kein Zusammenhang mit Khronos oder PMM2.
- Kloppenheim 03 (Pure Sky) – Greg Zaal und Jarod Guest, Poly Haven, CC0: https://polyhaven.com/a/kloppenheim_03_puresky . 2K HDR-Panorama, lokal im APK.
- Hafenkurve: originale Stadtgeometrie, Hafen, Fahrbahnmarkierungen, Wasser-Shader, UI und Konfiguration.

Die Assets werden während des Builds in `assets/vehicles/premium` und `assets/sky` abgelegt; kein Download im Spielbetrieb.

Mint Originals, CC0 1.0, AI-generated static vehicle and architecture meshes, scaled and placed by Hafenkurve. https://github.com/mintdotgg/free-3d-models/tree/a028d38f220534dfbc9f1ec486f6d2a4f0470c64 (tools/city_pack.py lists each slug).

Offline 4K surface sets by Poly Haven, CC0, https://polyhaven.com/license. Included IDs in assets/streets/index.hkm, source pages https://polyhaven.com/a/<id>. Original diffuse, GL normal and roughness maps loaded on demand.

Motor loops 0–5, CC0 racing car engine sound loops https://opengameart.org/content/racing-car-engine-sound-loops via https://github.com/yashimosh/border-run/blob/38d6afa442a06bbd414f21ac05c0f1b4d08bd705/CREDITS.md . Five Mint Originals tree models (CC0) listed in tools/city_pack.py.


## Neuer Fahrzeugbestand
Die früheren Kenney-, Rgsdev-, Mint-, Harbor GT- und Spectral-/Classic-Fahrzeuge werden in dieser Version nicht mehr als Fahrzeuge exportiert. Die fünf neuen Modelle, Quellen und CC BY 4.0-Nachweise sind in [REAL-VEHICLE-ASSETS.md](REAL-VEHICLE-ASSETS.md) dokumentiert. Stadt, Natur, Streckengeometrie und 4K-Oberflächen bleiben bestehen.

Atlas expansion: original curved road network, scenery and collision, see ATLAS.md. New recorded sound banks replace simulated engine loops when available; sources in RECORDED-AUDIO.md.

Urban realism update: the existing CC0 elm, oak, poplar and sugar maple GLB assets from the pinned Mint Originals catalog are now used for instanced street and landscape trees. Oversized meshes are simplified locally by the existing Blender asset preparation step, while retaining their authored geometry/materials and attribution. Original district zoning, garden/plaza layouts and traffic routes are Hafenkurve source code; no new third-party content was introduced.
