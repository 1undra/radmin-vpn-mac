# Changelog

## 0.3.4 — 2026-12-27

- Closing the window no longer quits: the VPN stays connected, the Dock icon
  disappears and a menu bar icon reopens the window. Use Quit (⌘Q) to exit.
- The menu bar icon can also connect, disconnect and quit without opening the window.
- The Mac can reach its own Radmin address, so a local server also answers on its
  `26.x.x.x` IP. This needs the updated adapter service.
- After an application update, connecting offers to update an outdated adapter service.
- Creating a network whose name is already taken now says so; every other failure
  is also explained in plain words, with the technical text kept in connection details.
- Leaving a network works again: the engine now receives its identifier.
- When its last administrator leaves, a network is deleted after a warning.
- Interface wording follows the labels published in the official Radmin VPN help.
- Dialogs, text boxes and confirmations follow the Windows client, including the
  searchable list of game networks; the full-screen button is removed.
- The application is now simply named RadminVPN, and builds to `dist/RadminVPN.app`.
- Interface translations for all macOS interface languages, selected automatically.

## 0.3.3 — 2026-10-28

First public macOS community release.

- Native SwiftUI client backed by a pinned OpenRad protocol engine.
- Existing private Radmin networks, direct TCP/UDP and relay, IPv4 over utun.
- One-time adapter-service installation and a separate stable Keychain component.
- Per-network peer selection, responsive rows, and recent authenticated RTT bars.
- Mac/Windows integrity and throughput test tools.
- Fresh profiles use macOS Application Support; existing development profiles
  retain their original path and device identity.
- Portable SDK discovery, privacy checks, macOS CI, English/Russian documentation,
  and preserved third-party licenses.

Apple Silicon is the tested platform. Distribution is locally signed and not
Apple notarized. IPv6, automatic LAN discovery, Intel interoperability and some
Windows-client actions remain outside the validated feature set.
