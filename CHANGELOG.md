# Changelog

## 1.5.0

- Sound Map: place apps around you, so that a call sounds in front while the music stays behind. Made for headphones.
- Mute the speakers if headphones disconnect, so that nothing plays out loud. They return to normal when the
  headphones do. Off by default.
- "What made that sound?" lists the last apps that played something, with the time and a button to mute each one.
- Every output can be muted, including those with no mute of their own.
- A single output with no volume control, such as an HDMI monitor, can now have its volume changed too.
- Fixed What's New cutting off the longer changes.

## 1.4.1

- Each output shows when it is muted, with a button to mute or unmute it. An app sent to a muted output was silent
  with no sign of why.
- Changing an output's volume, from the window or by scrolling over the icon, unmutes it, as the keyboard keys do.

## 1.4.0

- Scroll over the menu bar icon to change the volume of the Mac's current output.
- Save your own equalizer presets, and use them with any app.
- Remember an app's volume, balance, leveling and equalizer for each output, from the app's details.

## 1.3.2

- Fixed the update check failing on shared networks, such as universities and offices.

## 1.3.1

- A Check Now button, to look for a new version at any time.

## 1.3.0

- A welcome screen on first launch, which explains the audio permission and the main options.
- A What's New screen after each update, also available from the Volumist window.
- Play an app on two outputs at once.
- A general volume for each output, including outputs that have no volume control of their own.
- Choose more apps that count as calls, including a browser for calls such as Google Meet.
- Known call apps stay in their call when you mute yourself, even if they release the microphone.
- Balance now says when it can't work because the output is mono, as with Bluetooth headphones during a call.
- Fixed balance changing the volume on mono outputs.

## 1.2.1

- Fixed the window sometimes reopening when closing it from the menu bar icon.

## 1.2.0

- Automatic leveling for each app, to even out loud and quiet parts.
- 10-band equalizer for each app, with presets.
- Left/right balance for each app.
- Level meters, active only while the Volumist window is open.
- System volume slider.
- Optional update check, off by default.
- The window now stays anchored to the menu bar and the app list scrolls when it doesn't fit.
- Apps are always listed alphabetically.
- Reset a single app from its details, close the window with Escape or by clicking elsewhere.
- System sounds are listed as System Sounds.
- Fixed muting having no effect the first time on an app with default settings.

## 1.1.0

- Lower other apps automatically during calls, with a configurable level.
- Choose whether any app using the microphone counts as a call, or only known call apps.
- Exclude individual apps from being lowered.

## 1.0.0

First public release.

- Per-app volume from 0% to 150%, with a soft limiter above 100%.
- Per-app mute.
- Per-app output routing, with automatic fallback when a device disconnects.
- Settings remembered for each app.
- Helper processes grouped under their parent app.
- Open at login.
