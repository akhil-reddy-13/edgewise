# Edgewise

Hold **fn** and the edges of your MacBook trackpad become controls. Let go and it's a normal trackpad again.

![pad](demo/pad.png)

| Edge | Default |
|---|---|
| Right | Volume |
| Left | Brightness |
| Bottom | Scrub (← / → keys: video, text cursor, slides) |
| Top | Previous · Play/Pause · Next · Screenshot · Desktop |

Every edge and button can be changed in Settings, and the hold key can be right ⌘ or right ⌥ instead.
Open the app again to get to Settings if the notch hides the menu bar icon.

- Sliders are relative: touching an edge never jumps the level, sliding does.
- Buttons fire when you lift. Slide off, or let go of the key, to cancel.
- A touch that starts in the middle still moves the pointer.
- fn + another key works as usual and stands Edgewise down until you release fn.

## Build

    ./build.sh --install      # ~/Applications/Edgewise.app
    build/Edgewise.app/Contents/MacOS/Edgewise --selftest   # gesture logic
    ./livetest.sh             # whole app with a fake key and fingers

Turn on **Accessibility** when asked. Without it only volume, brightness, mute, Desktop, Mission Control and Notes work.

Touches come from Apple's private MultitouchSupport framework and brightness from DisplayServices, so this can't go
on the App Store and a macOS update could break it.
