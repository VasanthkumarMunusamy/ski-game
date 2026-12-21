# Ski Game — Requirements (v1)

1. **Core race** — Timed downhill ski race over a 1500 m course. Dodge trees;
   crashing costs speed and time. Frequent jumps along the route and through
   tree sections (snow kickers, moguls, cliff ledges, fallen-log ramps):
   launch, steer in the air, land clean for a speed boost and air-time bonus;
   big air clears tree clusters. Slalom gates give time bonuses. Near-miss
   bonuses: skimming past a tree awards a time bonus + trick-meter fill with
   a "NEAR MISS!" popup and whoosh.
2. **Your face on the skier** — Anyone using the app can upload a photo
   in-app (photo library or selfie camera) from the menu. The face is
   auto-detected and cropped on-device (Vision framework), circular-masked
   onto the animated skier, and stored locally. Illustrated placeholder
   until a photo is chosen. The photo never leaves the device.
3. **Realistic look (as achievable in SpriteKit)** — Pseudo-3D perspective
   slope, shaded/layered pine trees with snow, parallax mountain ridges,
   gradient sky, falling snow, snow-spray particles, skier lean/carve
   animation, shadows that shrink in the air, streaming snow stripes for
   speed sensation.
4. **iPhone-first controls** — Full-screen portrait, thumb-drag steering
   (works in the air too, with less authority), big thumb-friendly TRICK
   button, pause and mute buttons. No scrolling/zooming.
5. **Native installable iOS app, free** — Swift + SwiftUI + SpriteKit, no
   external dependencies. Installed via Xcode on a Mac with a free Apple
   account (Personal Team); reinstall every 7 days when the free signing
   expires. No paid Apple Developer Program, no PWA.
6. **Race structure** — Countdown start, timer + speed + distance HUD,
   coin counter, ghost ahead/behind indicator, finish time, best time saved
   on device. Ghost rival: your best run is recorded locally and replayed
   as a translucent ghost skier on later runs (no ghost on the first run).
7. **Difficulty ramp + yeti** — Speed and tree density increase down the
   course. A SkiFree-style yeti spawns late in the run (or sooner if you
   dawdle), gains when you crash or slow down, falls back when you're fast,
   and tackles you for a +8 s penalty if it catches you. Roar + warning
   indicator on spawn; outrunning it earns a bonus.
8. **Coins, boost/trick meter, flow** — Gold coin lines/arcs on risky lines
   (near trees, over jumps) fill a BOOST meter; near misses, gates, and
   clean landings also fill it. When full it pulses: tap TRICK for a
   backflip in the air (-2 s) or a ground taunt + speed boost (-1 s).
   Pause/restart; crash recovery keeps the run going.
9. **Sound** — Procedural wind that rises with speed, coin chimes, jump/
   landing/crash sounds, near-miss whoosh, yeti roar, countdown beeps.
   Mute toggle. No audio files.
10. **GitHub check-in** — Code, this requirements list, and a README with
    exact Mac/Xcode install + weekly reinstall steps, in a private repo.
