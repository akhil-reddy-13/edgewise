<div align="center">

# Edgewise

**Hold `fn`, and the edges of your MacBook's trackpad become controls.**<br>
Slide for volume and brightness, scrub a video, skip a song. Let go and it's a normal trackpad again.

<img src="demo/demo.gif" width="460" alt="Sliding along the edges of a trackpad to change volume and brightness, scrub, and skip tracks">

### [⬇ Download Edgewise for Mac](https://github.com/akhil-reddy-13/edgewise/releases/latest/download/Edgewise.dmg)

Free · macOS 14 or later · Apple silicon and Intel

</div>

## What each edge does

Hold `fn` and touch:

| Edge | Control |
|---|---|
| **Right** | Volume: slide up or down |
| **Left** | Brightness: slide up or down |
| **Bottom** | Scrub: slide left or right through a video, slides, or text |
| **Top** | Previous · Play/Pause · Next |

A small picture of your trackpad appears on screen while you hold the key, so you can see where your finger is.

You can change any of these. Edges can also switch tabs, zoom, or undo and redo. Top buttons can also mute, take a screenshot, show the desktop, or open Mission Control, Spotlight or Notes. If you use `fn` for something else, hold right `⌘` or right `⌥` instead.

## Install

1. **[Download Edgewise.dmg](https://github.com/akhil-reddy-13/edgewise/releases/latest/download/Edgewise.dmg)**, open it, and drag Edgewise into Applications.
2. **Open Edgewise.** macOS will say it can't verify the app. Click **Done**, not Move to Trash.
3. Go to **System Settings → Privacy & Security**, scroll down to the message about Edgewise, click **Open Anyway**, and confirm. You only do this once.
4. In the Edgewise window, click **Open Settings** and turn on Edgewise under **Accessibility**.

Then hold `fn` and slide a finger along an edge.

<details>
<summary><b>Why does macOS warn me?</b></summary>
<br>

Apple shows that warning for any app that hasn't been notarized, which requires a paid Apple developer account. Edgewise isn't notarized. All of the source code is here, so you can read it or [build it yourself](#build-it-yourself) instead of using the download.

</details>

<details>
<summary><b>Why does it need Accessibility?</b></summary>
<br>

macOS requires it for apps that press keys for you (play/pause, scrubbing) and to stop an edge touch from also moving the pointer or clicking. To notice when you hold `fn`, Edgewise receives keyboard events. It doesn't record or save what you type, and it contains no networking code.

Without the permission, volume and brightness still work.

</details>

## Tips

- **Touching an edge never makes the level jump.** Only sliding changes it.
- **Buttons fire when you lift your finger.** Slide off, or let go of `fn`, to cancel.
- **The middle still works normally**, even while you hold `fn`.
- **Can't find the menu bar icon?** The notch may be hiding it. Open Edgewise again and its settings window appears.

## If something isn't working

| Problem | Try |
|---|---|
| Only volume and brightness work | Turn on Edgewise in System Settings → Privacy & Security → Accessibility |
| It stopped working after an update | In that same list, remove Edgewise with **−**, then add it again |
| Holding `fn` opens emoji or dictation | System Settings → Keyboard → "Press 🌐 key to" → Do Nothing |
| Volume says "Not adjustable here" | Your current output, such as some HDMI displays, doesn't let the Mac set its volume |

Still stuck? [Open an issue](https://github.com/akhil-reddy-13/edgewise/issues) with your Mac model and macOS version.

**To uninstall:** quit Edgewise from the menu bar and drag it to the Trash.

## Build it yourself

You need Apple's command line tools (`xcode-select --install`). There are no other dependencies.

```sh
git clone https://github.com/akhil-reddy-13/edgewise.git
cd edgewise
./build.sh --install     # puts Edgewise in ~/Applications
```

<details>
<summary><b>How it works, and how to test it</b></summary>
<br>

Finger positions come from Apple's private MultitouchSupport framework and brightness from DisplayServices, both loaded at run time. That means Edgewise can't be on the App Store, and a macOS update could break it.

| File | Job |
|---|---|
| `Trackpad.swift` | Raw finger positions |
| `Input.swift` | Watches the hold key and keeps the pointer still |
| `Engine.swift` | Turns touches into slides and button presses |
| `Actions.swift` | Volume, brightness, and the keys it sends |
| `Views.swift` | On-screen pad and settings |

```sh
./build.sh
build/Edgewise.app/Contents/MacOS/Edgewise --selftest   # gesture logic
./livetest.sh    # the whole app with fake touches; briefly changes your volume and brightness
./build.sh --dmg # the shareable disk image
```

</details>
