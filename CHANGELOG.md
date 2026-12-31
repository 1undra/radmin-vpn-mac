# Changelog

## 1.0.0 — 2026-12-31

- Clicking a member in the chat, including yourself, opens a small profile card like on
  Windows, with the full name, the address and the available actions. Names are no
  longer cut in the member lists: they wrap when they are too long.
- A network can be disabled without leaving it: this Mac then stops contacting and
  answering its members, unless they share another enabled network. The choice is kept.
  Other members are not told, and still see this device as online.
- The network menu can also delete a network you administer, copy its name and show its
  properties. The last administrator is told to delete the network instead of leaving.
- Member properties show the identifier, the IPv6 address, the role and the channel type.
- Confirmations, the chat menus and the start tip follow the Windows client.
- A turning arc marks a member whose connection is being set up, and the selected
  network is highlighted.

## 0.3.6 — 2026-12-31

- While connecting, the window shows only the "Connecting…" badge, then "Online", as
  on Windows. The current step is in the badge's tooltip.
- Members have the same avatar color as on Windows. It depends on their Radmin
  identifier, so it no longer changes with their name.
- The chat, its switches, the power button and the rows under the pointer use the
  colors of the Windows client, in the dark and light themes.
- The disk image opens as a small, plain window: the app, an arrow and the Applications
  folder.

## 0.3.5 — 2026-12-31

- Administrators can remove a member, and grant or revoke administrator rights, from
  the member's right-click menu, which now follows the Windows client. It also opens
  shared folders and the member's properties.
- The device can be renamed from the System menu or by double-clicking its name.
- The Help menu opens the log, online help, bug reports, feature requests, the
  community and Discord; the About window shows the identification code.
- An optional chat analysis mode, off by default, records unrecognized Radmin data in a
  private file on this Mac to help study the chat protocol.
- Menus, right-click menus, title bars and switches are drawn like the Windows client
  instead of using the standard macOS ones. Windows keep the red and yellow macOS
  buttons; only the chat window also has the green one.
- A log in the Windows client's format is kept in `~/Library/Logs/RadminVPN`.
- Notifications tell when a member joins or leaves a network; clicking one opens its
  network's chat window.
- Chat buttons beside the menus and on each network open a chat window with members,
  arrivals and departures, and notifications per network. Messages are exchanged with
  Windows members while connected: write, reply, edit, delete, add emoji, open a private
  chat, and restrict a member as an administrator. A member can be blocked on this Mac
  from the right-click menu.
- The chat history is loaded as on Windows, older messages following when scrolling up,
  with members who joined, left or were removed, and a mark before what is new. The chat
  button beside the menus opens the list with nothing selected, or says that Radmin VPN
  is offline.
- Icons are redrawn in the style of the Windows client.
- VoiceOver and other assistive tools can reach the chat button of each network.
- Settings gain a searchable language list applied at once, notifications, an update
  check and an HTTP proxy for the server and relay connections.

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
