# Sunward

Sunward is a client for iPhone and iPad that connects to a [Sunshine](https://github.com/LizardByte/Sunshine) server and streams your PC's games, apps and desktop to your device.

## Features

- Dark interface built for iPhone, iPad and foldable displays
- MacBook-style trackpad mode: tap and two-finger click, scrolling with momentum, pinch to zoom, three- and four-finger swipes, all configurable in Settings → Trackpad & Keyboard
- Touchscreen mode: tap to click, scroll with one finger, pinch to zoom, hold for a right click, and three- and four-finger gestures. Or let one finger drag and two scroll.
- A setup page that asks for permissions and shows what's left to turn on
- iPad with Magic Keyboard: the mouse and keyboard stay locked into the stream
  - Ctrl+Option+Shift+Z releases them to the iPad and captures them again
  - Cmd+Option+Q (or Ctrl+Option+Shift+Q) ends the stream
- The stream stays connected when you switch to another app, in a small floating window if you like (Settings → When you switch apps)
- Option with a two-finger swipe on the iPad keyboard's trackpad switches desktops and opens Task View, since iPadOS keeps three- and four-finger swipes to itself
- Cmd+Tab and Cmd+Space on the PC without locking the iPad, by swapping two keys (Settings → Cmd+Tab on the PC)
- Ctrl+Option+Shift with S shows statistics, with V types the clipboard on the PC, and with M switches between trackpad and touchscreen
- Every keyboard shortcut can get other keys or be turned off, separately on each device (Settings → Keyboard shortcuts)
- Built-in Tailscale: reach your PC from anywhere without the Tailscale app (Settings → Tailscale)
- A round menu during the stream for the keyboard, Windows shortcuts and stream settings
- Pictures in the shape and resolution of your screen
- Mac shortcuts sent as their Windows equivalents: Cmd as Ctrl, Cmd on its own as the Windows key, Cmd+Tab as Alt+Tab, Cmd+Space as Windows search, Cmd+Q as Alt+F4, Cmd+Option+← and → as the previous and next tab, and more

## Install

Every push to the `redesign` branch builds the app:

- **TestFlight:** signed builds go to TestFlight for the account's internal testers
- **Sideloading:** an unsigned IPA is published on the [Releases](../../releases) page; install it with Sideloadly or AltStore

## Building

- Install Xcode 27 or newer
- Clone with submodules: `git clone --recursive <this repository>`
  - If you already cloned without `--recursive`, run `git submodule update --init --recursive`
- Run `python3 setup-deps.py` to download prebuilt dependencies (again after each pull)
- Install [Go](https://go.dev/dl/) and run `./tailnet/build.sh` to build the Tailscale library (again when the `tailnet` folder changes)
- Open `Moonlight.xcodeproj` and select the `Moonlight` target. The project and target keep their original names so changes from the original project can still be merged.
- For a real device, open Signing & Capabilities, choose your team and set a bundle identifier of your own

## License and credits

Sunward is a modified version of [Moonlight for iOS](https://github.com/moonlight-stream/moonlight-ios), copyright the Moonlight Game Streaming Project contributors. Like the original, it is licensed under the GNU General Public License version 3; see [LICENSE.txt](LICENSE.txt). The complete source of every build is in this repository.

Modified by Rasoul Bousaeedi, 2026: new name and icon, redesigned interface, trackpad gestures, keyboard capture and Mac shortcut mapping, foldable and iPad layout fixes, and build automation. The copyright notices in the original source files are kept as they are.

Sunward is an independent project. It is not affiliated with or endorsed by the Moonlight project, LizardByte or NVIDIA. The names Moonlight and Sunshine are used only to say where Sunward comes from and what it connects to.

Third-party components, each under its own license:

- [moonlight-common-c](https://github.com/moonlight-stream/moonlight-common-c): GPLv3
- [ENet](http://enet.bespin.org): MIT
- [nanors](https://github.com/sleepybishop/nanors): MIT
- Roboto font: Apache License 2.0
- [Tailscale](https://github.com/tailscale/tailscale) (tsnet): BSD 3-Clause. Tailscale is a trademark of Tailscale Inc., which is not involved in this project.
- [gVisor](https://github.com/google/gvisor): Apache License 2.0
- [WireGuard for Go](https://git.zx2c4.com/wireguard-go): MIT
- Prebuilt libraries from [moonlight-mobile-deps](https://github.com/moonlight-stream/moonlight-mobile-deps): FFmpeg, SDL3, Opus and Expat
