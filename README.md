# Hafenkurve – Harbor GT / Realism Edition

Eigenständiges Offline-3D-Fahrspiel für Android ARM64, Godot 4.5.1. Die Realism Edition ergänzt einen detaillierten Harbor GT mit separaten Rädern, Innenraum, PBR-Lack und anpassbaren Felgen. Die bestehende Garage und Fahrzeuge bleiben erhalten. Die Hafenstadt wurde mit maßstäblichen Straßen, Fahrbahnmarkierungen, Fassaden, Parkplätzen, Kai, Lagerhallen, Containern, Wasser und kollisionsfähigem welligem Gelände neu aufgebaut.

Gas/Bremse als unabhängige Multitouch-Slider, Lenkslider, Blinker, Licht, Kamera und Garage. Tastatur: WASD/Pfeile, Leertaste = Handbremse.

## APK

Push auf main startet GitHub Actions. Der Build lädt die eindeutig lizenzierten HD-Assets, aktiviert mobile Texturkompression, importiert das Projekt, prüft den HD-Wagen und dessen Fahrwerksbewegung, exportiert, signiert und lädt die APK als Artifact hoch. Die App selbst benötigt kein Internet. Lokal ist vor dem ersten Import `python3 tools/high_quality_assets.py` auszuführen.

Die Fahrzeug- und Kartenmodelle sind eigenständig bzw. separat lizenziert (siehe ASSETS.md). 120 FPS sind ein Ziel, kein auf Android gemessener Wert. Die vorherigen Low-Poly-Fahrzeuge sind noch nicht alle auf HD umgestellt.

## Hafenstadt XL

Lenktasten oder Slider, D/R im Stand umschalten. 20 weitere statische Karosseriemodelle mit physikalischen Rädern, Dachkamera und 24 Architekturmodelle. Die Garage wechselt 4K-Straßen-, Wand- und Betonoberflächen zur Laufzeit. Vor dem Import zusätzlich python3 tools/city_pack.py starten, nach dem Export vor der Signatur python3 tools/surfaces.py. Motor- und Fahrgeräusche werden synthetisiert.
