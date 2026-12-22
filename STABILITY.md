# Android stability build
Android uses the OpenGL ES compatibility renderer, a 1280x640 logical viewport
(expanded to the device aspect ratio), no MSAA, 30 fps in menus and 60 fps
while driving. The showroom starts without the city, traffic, navigation graph
or reflection probes. The first drive loads the city and eight traffic cars.
The original road graph, cars, tuning and recorded RPM banks remain. The
previous experimental per-car audio bus and low-pass effect are removed;
parked engine/road loops are paused except during engine audition.
Original textures remain in the sources; imported vehicle/city textures are
limited to 2K/1K and VRAM compressed. The optional surface pack remains in the APK.
 
Test: tools/stability_smoke.gd -- --safe-mode exercises 10 vehicle changes,
tuning, menu inactivity, lazy world startup, road contact, route and garage return.
These are automated desktop tests, not confirmation of a fix on Android hardware.
Logcat markers HAFEN_START, HAFEN_MENU_READY, HAFEN_WORLD_LOADING,
HAFEN_WORLD_READY identify the last completed stage.
