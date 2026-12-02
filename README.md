<p align="center">
  <img src="docs/icon.png" width="128" alt="Nunchi icon">
</p>

<h1 align="center">Nunchi</h1>

<p align="center">
  Look at a screen — that's where your Mac acts.<br>
  A tiny menu bar app for stacked displays, driven by your webcam.
</p>

<p align="center">
  <sub><i>Nunchi (눈치)</i> — Korean for reading the room: sensing what's wanted without being told.</sub>
</p>

<p align="center">
  <b>English</b> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a>
</p>

---

With two displays, macOS acts on the screen under the **mouse pointer**, not the one you're looking at.
Nunchi watches which screen you face through the webcam and fixes that for two things:

| | What happens |
|---|---|
| **Switch Spaces where you look** | `⌃←` / `⌃→` and the trackpad swipe switch the Space of the screen you're looking at. |
| **Move windows with your eyes** | Hold `⌥F` while looking at a window's screen, then look at another screen — the window follows. Keep holding and it keeps following. A full-screen window comes back full screen when you let go. |

A small translucent eye at the top of the screen shows where Nunchi thinks you're looking.

## Requirements

- macOS 14 Sonoma or later (Apple silicon or Intel)
- A webcam (built-in or display camera)
- Two or more displays — built and tuned for one **above** the other

## Install

```bash
brew trust --cask jeongjaesoon/tap/nunchi   # recent Homebrew only loads trusted third-party casks
brew install --cask jeongjaesoon/tap/nunchi
```

Or build from source (needs the Xcode command line tools):

```bash
git clone https://github.com/JeongJaeSoon/nunchi.git
cd nunchi
sh scripts/make-signing-cert.sh   # optional: keeps permissions across rebuilds
sh build.sh                       # installs to ~/Applications
open ~/Applications/Nunchi.app
```

## First run

1. Allow **Camera** when asked.
2. Turn on Nunchi in **System Settings → Privacy & Security → Accessibility**. It picks this up on its own within two seconds.
3. Open the 👁 menu bar item → **Calibrate…** and follow the red dot with your eyes (about 10 seconds per screen).
4. Sit differently sometimes — leaning back, standing desk? Do **Add Another Posture…** in that posture.
   Each posture is kept separately, like adding another face or fingerprint.

> If you use a menu bar manager such as Bartender, Nunchi's icon may start out hidden there.

## Menu

| Item | |
|---|---|
| Looking at / Calibration | Current reading, and how many postures are registered and how well they fit |
| Calibrate from Scratch… / Add Another Posture… | Replace all calibration, or add one for the current posture |
| Record New Shortcut… | Press any combination with a modifier to replace `⌥F` (Esc cancels) |
| Camera | Which camera to use |
| Pause Tracking | Turns the camera off |
| Pause on Battery | Turns the camera off while on battery (on by default) |
| Show Eye on the Screen I'm Looking At | The translucent eye indicator |

## Privacy

- Camera frames are processed in memory by Apple's Vision framework and dropped right away. Nothing is recorded.
- The only thing saved is calibration: six numbers per sample describing face geometry, in the app's preferences.
- Nunchi makes no network connections.

## Good to know

- **Not notarized.** Releases are ad-hoc signed; the Homebrew cask clears the download quarantine so macOS opens it.
  Because the signature changes with every release, re-enable Nunchi under Accessibility after updating.
- `⌥F` is taken while Nunchi runs, so the terminal's "forward word" (Meta-F) won't reach your shell. Record another shortcut if you need it.
- The trackpad swipe works through an undocumented event type and may stop following your gaze after a macOS update; `⌃←` / `⌃→` use public APIs only.

## How it works

- **Gaze:** Vision face landmarks → six ratios (eye–nose, nose–mouth, eye–chin distances, eyelid opening, pupil height, head pitch),
  independent of where the face sits in the frame. Calibration keeps every sample, and each reading goes to the screen most of its five nearest samples belong to,
  each feature scaled by its noise. Edge samples decide the boundary, so the bottom of the upper screen stays upper.
- **Spaces:** macOS switches the Space of the display under the pointer, so Nunchi moves the pointer there first. `⌃←` / `⌃→` is held
  back for two fresh camera frames (~70 ms) so turning your head and pressing at the same time still lands on the right screen.
- **Windows:** Accessibility API. Windows are scaled by the screens' size ratio; full-screen windows leave full screen for the move and go back in on release.

## License

[MIT](LICENSE)
