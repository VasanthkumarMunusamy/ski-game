# ⛷️ Ski Race

A native iOS downhill ski racing game: dodge trees, hit jumps, collect coins,
backflip for style, race the ghost of your best run — and don't let the yeti
catch you. Put your own face on the skier, right in the app.

Built with Swift + SwiftUI + SpriteKit. No external dependencies.
See [REQUIREMENTS.md](REQUIREMENTS.md) for the v1 feature list.

## Install on your iPhone (free, no developer account fee)

You need a Mac with Xcode (free from the Mac App Store) and your iPhone.

1. Clone this repo and open **`SkiGame.xcodeproj`** in Xcode:
   ```bash
   git clone https://github.com/VasanthkumarMunusamy/ski-game.git
   cd ski-game
   open SkiGame.xcodeproj
   ```
2. In Xcode, select the **SkiGame** project in the left sidebar, then the
   **SkiGame** target → **Signing & Capabilities** tab.
3. Check **Automatically manage signing** and set **Team** to your personal
   team (it shows as "*Your Name* (Personal Team)"). If it's not listed:
   Xcode → Settings → Accounts → **+** → sign in with your Apple ID first.
4. If Xcode complains the bundle identifier is taken, change
   `com.vasanthkumar.skigame` to something unique (e.g. add a number).
5. Plug your iPhone into the Mac with a cable, unlock it, and tap
   **Trust This Computer** if asked.
6. At the top of Xcode, choose your iPhone as the run destination, then
   press **▶ Run** (Cmd+R).
7. First time only: on the iPhone, go to **Settings → General → VPN &
   Device Management**, tap your Apple ID under "Developer App", and tap
   **Trust**. (iOS may also ask you to enable Developer Mode under
   **Settings → Privacy & Security → Developer Mode** — enable it and
   restart if prompted.)
8. The Ski Race app is now on your Home Screen. 🎉

### The 7-day reinstall

Free Apple accounts sign apps for **7 days**. After that the app won't open
until you plug the iPhone back into the Mac and press **▶ Run** in Xcode
again (pull the latest code first with `git pull`). That's the whole
routine — no fee, ever. Your best time/ghost may survive a reinstall over
the top, but if the app is deleted first they're wiped, and you may need to
re-pick your face photo.

> Want to skip the weekly reinstall or share the app with others? That
> needs the paid Apple Developer Program ($99/yr) + TestFlight/App Store.
> The code doesn't change — only the signing.

## Put your face on the skier

On the menu screen tap **Use your face** (photo library) or **Take a
selfie** (camera). The app detects your face on-device, crops around it,
and puts it on the skier. Anyone who uses the app can do this with their
own photo.

**Privacy:** your photo is processed and stored only on your phone
(app Documents folder). It is never uploaded anywhere — the app has no
network code at all. **Remove photo** on the menu deletes it.

## How to play

- **Steer:** drag your thumb left/right. You can steer in the air too.
- **Race:** 1500 m downhill against the clock. Trees slow you down a lot
  when hit — skim past them for **NEAR MISS** bonuses instead.
- **Jumps:** kickers, moguls, cliff ledges, and log ramps are everywhere,
  including right before tree clusters. Big air flies *over* trees.
  Clean landings give a speed boost and an air-time bonus.
- **Coins 🪙:** lines and arcs on risky lines fill the **BOOST** meter
  (near misses, gates, and clean landings help too).
- **TRICK button:** when the meter is full and pulsing, tap it —
  **backflip** in the air (-2 s) or **taunt + speed boost** on the ground
  (-1 s).
- **Ghost 👻:** your best run is recorded and replayed as a translucent
  ghost next time, with an ahead/behind indicator. First run: no ghost.
- **Yeti 🦍:** shows up late in the run (sooner if you dawdle). It gains
  when you crash or slow down and falls back when you're fast. If it
  catches you: tackle, +8 s. Outrun it for a bonus.
- **Pause / mute:** ⏸ and 🔊 at the top right. **Menu** returns to the
  start screen.

## Project layout

```
SkiGame.xcodeproj/        Xcode project (open this)
SkiGame/
  SkiGameApp.swift        App entry point
  ContentView.swift       Menu, photo picker, camera, game host
  FaceStore.swift         On-device face detection/crop + local storage
  GameScene.swift         The whole game (SpriteKit pseudo-3D)
  SoundEngine.swift       Procedural wind/effects audio
  Assets.xcassets/        App icon slot
REQUIREMENTS.md           The 10 v1 requirements
```

Deployment target: iOS 17+. Portrait iPhone.

## Known caveats

- This code was written on a Linux machine that can't compile iOS, so the
  first Xcode build is the real test. If Xcode shows a compile error, send
  the exact error back and it'll be fixed — the project structure
  (hand-written `project.pbxproj`, generated Info.plist, automatic signing)
  is standard, so any issues should be small.
- The app icon slot is empty (Xcode shows a warning, builds fine with a
  placeholder icon). Drop a 1024×1024 PNG into
  `Assets.xcassets/AppIcon.appiconset` in Xcode to set one.
