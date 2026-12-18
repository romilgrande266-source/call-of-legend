# CALL OF LEGENDS V2 — Godot 4.8.0 (Android & iOS)

A complete, **mobile-only**, Call of Duty Mobile-inspired 3D tactical FPS built natively for **Godot 4.8.0-stable**. Every texture (`.png`), sound effect (`.wav`), UI icon (`.svg`), material (`.tres`), animation (`.tres`), character (`.tscn`), scene (`.tscn`), shader (`.gdshader`), and GDScript (`.gd`) is included — **zero missing files**.

## Quick Start (Godot 4.8.0)

1. Extract this `.zip` folder.
2. Open **Godot Engine 4.8.0** (Standard GDScript build).
3. Click **Import**, choose `project.godot`, and click **Import & Edit**.
   - Godot 4.8 will automatically import all `.png`, `.wav`, and `.svg` assets on first open and create `.uid` cache files.
4. Press **F5** to play. To test the touch buttons with a mouse in the editor, see the Editor note below.

## Build Settings Baked Into This Export

- **Platform:** Mobile Only (Android ARM64 / iOS ARM64, Sensor Landscape)
- **Renderer:** `Mobile` (ETC2/ASTC VRAM compression enabled)
- **Default Map:** `Sector 09`
- **Bots:** `6` · **Kill Target:** `20`
- **Auto-Fire Assist:** `OFF` · **Gyro Aim:** `OFF`
- **Touch Button Scale:** `standard`

## Exporting to Android / iOS in Godot 4.8.0

1. **Android:** Open **Editor → Manage Export Templates** (download 4.8.0 templates) and use Godot 4.8's built-in **Android SDK Manager** to install the SDK & debug keystore. Open **Project → Export → Android** (preset is pre-configured for `arm64-v8a`, min SDK 24, target SDK 35) and click **Export Project** (`.apk` / `.aab`).
2. **iOS:** On macOS with Xcode, open **Project → Export → iOS**, fill in your Apple Team ID, and export the Xcode project.

## Mobile Touch Controls

- **Left Thumbstick:** Move (push forward past 85% to auto-sprint)
- **Right Screen Drag:** Aim camera (full multi-touch, supports 3–4 finger claw)
- **Dual FIRE Buttons:** Left & right thumb shooting (hold for auto). Sliding a thumb on FIRE does not turn the camera. Taps on the screen do not fire; only the FIRE buttons do.
- **ADS:** Toggle/hold aim-down-sights scope
- **JUMP / CROUCH-SLIDE / RELOAD / FRAG / UAV:** Dedicated circular touch buttons
- **Bottom Weapon Strip:** Tap your gun or the knife to switch to it. The strip shows the gun you chose in Loadout and the knife.
- **SWITCH:** Toggles between your current gun and the combat knife
- **LOADOUT:** Pauses the match and opens the loadout picker (the same picker is on the main menu)
- **Optional:** Auto-Fire (shoots automatically when crosshair hovers an enemy) & Gyroscope Aim in Main Menu / Pause Menu

## Folder Map

- `assets/textures/` — 14 real RGBA `.png` textures (asphalt, sand, concrete, containers, crate, sandbag, hazard, desert & OpFor camo, gunmetal)
- `assets/materials/` — 12 `StandardMaterial3D` `.tres` resources wired to the PNG textures
- `assets/audio/` — 15 real 16-bit PCM `.wav` sound effects (gunshots, hitmarkers, reload, pump, footsteps, slide, explosion, UAV, hurt, UI tap)
- `assets/ui/` — mobile touch icons (7 `.png` button icons, 5 `.svg` icons, joystick) + `app_icon.png`
- `animations/` — `character_animations.tres` (9 clips) & `weapon_animations.tres` (7 clips) + 12 standalone `.tres` clips
- `characters/` — 4 articulated 3D `.tscn` rigs (`operator_player`, `opfor_soldier`, `opfor_heavy`, `opfor_scout`), `character_rig.gd`, and `character_preview.tscn`
- `scenes/` — 12 `.tscn` scenes (3 maps, mobile player, enemy, 3 animated weapons, touch controls, mobile HUD, grenade, main menu)
- `scripts/` & `autoload/` — Strictly-typed GDScript (zero 4.8 deprecations)
- `models/` — `.glb` models: the four loadout guns (`m4a1`, `mp7`, `m870`, `m24`, built by `scripts/gun_models.gd`), the sniper skins and the first-person arms
- `shaders/` — 3 mobile-compatible `.gdshader` shaders

## Practice Mode & Settings

- **Practice:** Pick a map, then tap **PRACTICE**. Choose how many bots (0-6) and whether you have unlimited ammo, then tap **START PRACTICE**. There is no timer and no kill target, and you and the bots respawn, so you can train as long as you like.
- **Settings:** Touch sensitivity, aim-down-sights sensitivity, gyro, auto-fire, button size, field of view, sound effects, glow, and shadows. Shadows are never used on Android, so that option is hidden there. On iOS they are off by default, and you can turn them on in SETTINGS > AUDIO & GRAPHICS (applies next match). Settings are saved on the device, so they stay after you close the app. **RESET TO DEFAULTS** restores everything.

## Customize Touch Buttons

Open **SETTINGS → CUSTOMIZE BUTTONS**, then drag any button to a new spot. Tap a button to select it, then use the **Size** slider (70% to 500%) to resize only that button. **SIZE ALL** copies its size to every button. Use the **Opacity** slider for transparency. The move stick keeps its size. Turn on **Left-handed layout** to mirror the buttons to the left side, with the move stick on the right. **RESET ALL** puts the buttons back where they started and returns every size to normal. The weapon strip is fixed at the bottom, and the pause button stays in the top-right corner. If two buttons overlap, a tap goes to the one whose centre it is closest to. Layouts are saved on the device.

## Aim Mode

In **SETTINGS → Aim mode**, choose how the ADS button works:

- **TAP TO AIM** (default): tap once to start aiming, tap again to stop.
- **HOLD TO AIM**: aim only while your finger is on the ADS button. Lift your finger to stop.

## Sniper

The **M24 Sniper** is a bolt-action rifle in the weapon strip. Tap **FIRE** to shoot once. Holding the button does not keep firing, so tap again for each shot. Press **ADS** to look through the scope. The view zooms in, shows a scope with a crosshair, and hides the gun model. Auto-fire does not apply to the sniper. Each M24 kill also draws a bolt from the muzzle to where the enemy was hit, and a ring over the target (red on a headshot). It plays on top of your equipped kill effect, and it is off in low graphics mode, like the other kill effects.

## Shotgun Skins

The shop's **SHOTGUN** tab sells skins for the M870. Each skin is its own model, fitted to the shotgun's size, grips and front sight. Aim down sights and the front sight sits on the crosshair, so what you see is where your shots go. The standard shotgun is free. Glorious Blaze puts a burst of fire at the muzzle on every shot. Its fire sound plays from `assets/audio/shot_glorious_blaze.wav` when you add that file; without it the standard M870 shot plays. Its kill sound plays from `assets/audio/kill_glorious_blaze.wav` on kills made with the skinned shotgun, with the same fallback. Use sounds you have the rights to.

## Combat Knife

Press **SWITCH** to draw the combat knife. Press it again to go back to the gun you were holding. Tap **FIRE** to stab whatever is in the middle of the crosshair, up to about 2.4 m away. Each stab does 100 damage. The knife has no ammo, so reload does nothing, and ADS is off. Holding FIRE does not repeat stabs, so tap again for each one.

## Loadout

Choose the one gun you carry into a match: M4A1, MP7, M870 or M24 Sniper. Tap a gun card and it is equipped straight away. The **LOADOUT** button is on the main menu, and during a match it is the button just below the minimap. Both open the same picker. **DEFAULT** equips the M4A1.

- The combat knife is always carried. Use **SWITCH** to draw it, or tap the knife tile in the weapon strip.
- Changes apply right away, also during a match.
- The loadout is saved on the device. Older saves with several guns keep only the first one.

## Profile

Tap the round picture in the top bar of the main menu to choose a new profile picture straight away. The **PROFILE** button opens your profile. It shows the picture (tap it there too to change it), your total kills, and your **favorite weapon**: the gun with the most kills. Only kills in real matches count, not practice or training kills. Below that is your collection, in three tabs: the four guns and the knife with their kill counts, the sniper skins, and the kill effects. The kill effects play their animation in the collection. Locked items are dimmed. Buy and equip skins and effects in the shop, and choose your gun in the loadout.

## Crouch, Slide and HP Bar

- **CROUCH** toggles crouching on and off.
- **SLIDE** slides in the direction you are moving, or forward if you are standing still. It has a short cooldown.
- The **HP bar** sits under the weapon strip. It changes color with health (green, amber, red), pulses when HP is low, and a pale ghost bar shows recent damage. Tick marks are at 25, 50, and 75 percent.

## Frame Rate

Pick the frame rate in **SETTINGS → AUDIO & GRAPHICS → Frame rate**: AUTO, 30, 60, 120, or 144. AUTO uses 30 FPS on LOW phones and 60 FPS on MEDIUM and HIGH. A rate you pick is kept on every preset, even on a LOW phone. Only the screen's refresh rate (when the phone reports it) and the overheat guard below can lower it. A higher rate uses more battery and makes the phone warmer. The new rate applies at once. Two switches are also in **SETTINGS → AUDIO & GRAPHICS**:

- **Show FPS counter (in match):** a small readout under the score line. It turns amber below 55 FPS and red below 40. When the resolution has been lowered, it also shows the percentage.
- **Keep the frame rate (lower resolution on weak phones):** if the frame rate stays under 87% of the target for two seconds (52 FPS at a 60 target), the 3D view steps down in resolution, to 60% at the lowest. It steps back up when there is room. The HUD and buttons stay at full sharpness.

The frame rate limit does not make a slow phone faster. The resolution step is what helps weak devices keep up.

## Graphics Presets (LOW, MEDIUM, HIGH)

The game can pick a graphics preset for the phone it runs on. Open **SETTINGS → AUDIO & GRAPHICS → Graphics preset**:

- **AUTO** (default): picks a preset from the phone's RAM, CPU cores and GPU. Phones with about 1 GB or 2 GB of RAM start on LOW, phones with about 3 GB on MEDIUM, and phones with about 4 GB and more than 4 cores on HIGH. A phone with 4 cores or fewer, or an older GPU, drops one level.
- **LOW** (for 1 GB and 2 GB phones): 30 FPS by default, a fixed 70% 3D resolution, no glow, no kill effects or sniper animation, and plain tiles instead of 3D skin previews in the shop.
- **MEDIUM** (for 3 GB phones): 60 FPS by default, with the 3D resolution adjusting to hold it, no glow, kill effects and the sniper animation on, and shop previews that refresh about four times a second.
- **HIGH** (for 4 GB phones): 60 FPS by default (any rate up to 144 if you pick it), with the resolution adjusting, glow on, and live shop previews.

The preset applies from the next match. The settings screen shows what the phone was detected as, and what the chosen preset is doing.

**Keeping the phone smooth and safe**

- **Overheating:** when the frame rate stays under 75% of the target for 8 seconds while the 3D resolution cannot drop any further, the phone is probably hot. The rate steps down one level (144 → 120 → 60 → 30) and the game says so. After a minute of steady frames near the target, it steps back up. Under AUTO, two steps in one session also lower the graphics preset to LOW for that session (effects and resolution). The rate you picked is never changed silently, and it is not capped at 30 until you restart.
- **Low memory:** an Android low-memory warning lowers the graphics preset to LOW for the session and frees the decoded shop effect images. The shop also frees them when it closes. The frame rate you picked is not changed.
- **Background:** going to the home screen or taking a call pauses a running match, as the pause button does.
- **Gaps between frames:** a frame gap longer than 0.1 seconds only counts as 0.1 seconds on the match clock and in the resolution governor, so a pause never drains the timer or drops the quality.

The RAM figure is read from the system's memory report on Android. The cut-offs between presets are estimates and need testing on real phones.

## Interface

Every screen uses the same colours, cards and buttons from `scripts/ui_kit.gd`. Change a colour or a button style there and the whole game follows.

## License

MIT — free to edit, reskin, and publish.

### Third-party models

The shotgun skin **Glorious Blaze (KRM)** (`models/shotgun_glorious_blaze.glb`) is by Tetra (https://sketchfab.com/Tetraart), from https://sketchfab.com/3d-models/glorious-blaze-krm-81dc340cccc5492290b4e1972f4fe58c, licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). It is fitted to the M870, stretched and squashed to the shotgun's size, rather than used unmodified. Keep this credit if you redistribute it.

The four loadout guns in `models/` (`m4a1.glb` Assault Rifle, `mp7.glb` Submachine Gun, `m870.glb` Pump Shotgun, `m24.glb` Sniper Rifle) are by vinish.dev (https://vinish.dev/free-3d-models/), licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). They are used unmodified apart from how the game loads and animates them. Keep this credit if you redistribute them.


## Editor note

The project sets `pointing/emulate_touch_from_mouse=false`, so a real mouse click is not also
sent as a touch. To test the touch HUD in the editor, turn that setting back on temporarily.

## 32-bit and 64-bit APK

The Android export preset selects both armeabi-v7a (32-bit) and arm64-v8a (64-bit).
Export from Project > Export > Android and check the architecture list in the export dialog.

Both Android presets use Gradle build (Min SDK 24, Target SDK 35). The Gradle project is not kept in the
repo. Before a local Gradle export, run Project > Install Android Build Template in the editor. On the
command line, `--install-android-build-template` works together with `--export-release`. The GitHub
workflow does this for you.

Build status (1.0.9): checked on a clean copy. The template installs, and the export reaches the Android
SDK check. Not yet checked: a full Gradle APK build. That needs the Android SDK and Gradle downloads,
which the build sandbox could not reach. The first GitHub Actions run is the first full test.

## Online multiplayer (1v1 and free for all)

Main menu > PLAY > ONLINE MATCH. The server is this same project, run headless over WebSocket. It can run free on Render (the render.yaml blueprint, with a GitHub repo) or on your own VPS. See README_ONLINE.md for setup and the rules.

## LAN multiplayer (same Wi-Fi or phone hotspot)

Main menu > LAN MULTIPLAYER. The host taps CREATE ROOM and shares the 4-digit room ID. Players tap SEARCH ROOMS and join, or type the ID. If no rooms show up, the hotspot may block broadcasts: type the host IP shown in the lobby. The host picks the mode (shown on the scoreboard), the map (SECTOR 09, KILLHOUSE, SHIPMENT) and the match time (1 to 30 minutes). Rooms play like practice mode: there is no kill limit and no death limit, and you respawn. The timer ends the match, and the player with the most kills wins. The top bar shows your kills, deaths and time left. The scoreboard lists every player's kills and deaths, and your profile picture shows in the match. Room matches have no bots, and kills and deaths are shared between phones.

## APKs

Export both Android presets: **Android 64-bit** (arm64-v8a) and **Android 32-bit** (armeabi-v7a).

### Installing an update over the old app

Android installs an APK as an update only if all three match the app already on the phone:

1. **Unique Name** (package): the same every time. This project uses `com.Calloflegends.mobile`. A different name installs as a second app.
2. **Keystore**: the same release keystore every time. In the export dialog, set Keystore > Release to that file. Without it, Godot signs with the debug key, which is different on each computer. CI needs the `ANDROID_KEYSTORE_BASE64` and `ANDROID_KEYSTORE_PASSWORD` secrets, and the build stops without them.
3. **Version Code**: higher than the installed one. Run `python3 tools/bump_version.py patch` (or `minor` / `major`) and use the Code values it writes. Do not type the code by hand. A code lower than the installed one is refused.

The 32-bit and 64-bit APKs share the same unique name, so each one updates the other as long as its code is higher.

