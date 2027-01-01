> [!CAUTION]
> **This repository has reached its end of life.** Quiet Guest continues at [tomorrowflow/quiet-guest](https://github.com/tomorrowflow/quiet-guest/tree/main/macos).

# Quiet Guest for the Mac

A menu bar app for [Quiet Guest](../README.md). It shows what is being recorded, sends
notifications, and records meetings in the room with the microphone. Everything else opens in
the browser. It needs macOS 14 and a running Quiet Guest server.

## Install

[Download the app](https://github.com/tomorrowflow/quiet-guest/releases/latest/download/Quiet-Guest.dmg), open the file and drag Quiet Guest to Applications.

## Build

With Xcode installed:

```bash
./build.sh
```

This writes `build/release/Quiet Guest.app`; move it to your Applications folder. The app is
signed with your Apple Development certificate if you have one, or with `SIGN_IDENTITY`.
Without a certificate, macOS asks for the microphone again after every build.

## The server

The app looks for a server on the same Mac first. "Server…" in the menu changes that: enter the
address you open in the browser, for example `http://server:3000`. The name alone is enough if
the server uses one of the usual ports. If there is no server on this Mac yet, the app offers to
[install it](../install/README.md) in the Terminal.

The connection to a server in your own network is usually not encrypted. The app asks before it
uses such an address anywhere else.

The app opens at login until you switch that off in its menu. If the server runs in Docker on
the same Mac, the app also starts Docker when it is opened.

## For other people

`./package.sh` makes `build/Quiet Guest.dmg` for Macs with Apple silicon and with Intel. It needs a
"Developer ID Application" certificate. If the login for it is saved (see the top of the file), Apple
checks the app, and it opens on other Macs without a warning.

For a new version, raise both version numbers in `Info.plist`, then add the image to a release on
GitHub as `Quiet-Guest.dmg`, which is the name the download link uses. Its tag must not begin with
`v`, because such tags publish Docker images.

## Recording in the room

- The sound is first saved on the Mac, in `~/Library/Application Support/Quiet Guest`. It is
  deleted there once the server has it. If the server cannot be reached, the app tries again
  every 30 seconds.
- A recording survives a crash. It is sent when the app is opened the next time.
- The Mac does not fall asleep by itself while it records. Closing the lid still interrupts it.
- The microphone can be chosen before and during the recording. Until then, it is the one the system uses.
  If that belongs to Bluetooth headphones, the Mac uses its own instead: theirs hears mostly whoever wears
  them, and opening it interrupts their sound. They can still be chosen.
- Language and speech model are those in the settings of Quiet Guest.
- The recording is announced first, in the language chosen under "Settings" on the web pages. If the
  announcement is switched off there, it is only shown on the screen. Recording starts afterwards.
- If the sound goes to headphones, the announcement is played on the loudspeakers of the Mac.
- While it records, the guest stays visible on top of all windows. Drag it where you like, or make
  it smaller. "Announce again" is for people who come later; nothing is recorded meanwhile.
- Still make sure that everyone in the room agrees.

## Test

`swift test` runs the tests. Debug builds (`./build.sh debug`) can also run without a microphone
and a click, see `Sources/QuietGuest/Preview.swift`. Always give them a test server with
`-address`.
