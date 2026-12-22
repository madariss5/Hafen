# V32 – staged Android gameplay startup
- Compatibility renderer retained; 30 FPS menus, 120 FPS driving target, VSync disabled when driving.
- Staged terrain tiles, building blocks, road network, batched geometry, navigation graph and traffic.
- Imported city meshes load one at a time near the player, with ten detailed meshes maximum;
  distant buildings use lightweight geometry. Road and building collisions remain available.
- Eight street cars share two real model variants to lower peak memory, all five playable cars retained.
- Higher quality textures (4K general, 3K player, 2K buildings; 1K foliage and traffic),
  2x MSAA, 2K shadows, 8x anisotropic filtering and day HDR panorama restored.
- Logical viewport remains 1280x640, reflection probes remain disabled on Android.
- The full map, recorded RPM banks, tuning and optional surface pack are retained.
- Tests: repeated menu vehicle changes, staged load, wheel contact, navigation, garage return,
  nearby asset streaming and distant asset unloading.
- Desktop tests are not proof of Android stability or measured 120 FPS.
- Logcat markers HAFEN_START, HAFEN_MENU_READY, HAFEN_LOAD, HAFEN_WORLD_READY,
  HAFEN_GAMEPLAY_ENTER identify the last completed stage.
