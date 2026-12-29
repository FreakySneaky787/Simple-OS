# Simple OS 1.2.5

**SOS – Simple Operating System. Keep it Simple.**

Simple OS is a fast, quiet desktop built on Debian 12 "bookworm". It boots straight into a calm dark desktop
(Openbox, Catppuccin colors), sets itself up with a short wizard and keeps itself up to date. You don't
need a terminal.

## What's new in 1.2.5

A bugfix release: errors that turned up while Simple OS moves to Debian 13, and that 1.x had too. Your desktop works as
before. If you run Simple OS 1.0 to 1.2.4, you get 1.2.5 through **Software Updates** – no need to reinstall.

### Fixed

- **The login and lock screen use the keyboard layout you chose** (issue #282). After a change in Control Center →
  Keyboard they kept the layout from the installation, and the right password could be refused.
- **Russian and Ukrainian keyboards can type your password** (issue #283). The layout now comes together with English
  (US), which it starts with; Alt+Shift switches. Before, a password in Latin letters couldn't be typed in any password
  window.
- **The desktop comes back after a power cut** (issue #284). A settings file that was written seconds before could be left
  empty: no taskbar, no menu, at every sign-in from then on. Simple OS now replaces such a file when you sign in and keeps
  what was in it as `FILE.broken`. All others stay as they are.
- **The Setup Wizard shows the accent color you pick** (issue #287), also when you open it again with another color in use.
- **The installer shows the letters on the picture of your keyboard** (issue #285), and it no longer accepts an account
  without a password (issue #288).
- `simpleos-keyboard-setup --set` takes every layout of the system, also `us:dvorak-intl` and `de:T3` (issue #286).

The notes of earlier versions are in the [changelog](CHANGELOG.md).

## Download

| File | What it is |
|---|---|
| `Simple-OS.iso` | The live and installer image (about 1.7 GB) |
| `Simple-OS.iso.sha256` | Checksum to make sure the download is complete and unchanged |
| `Simple-OS.packages.txt` | Every Debian package with its exact version (for source code requests) |

### Check the download

- **Linux:** `sha256sum -c Simple-OS.iso.sha256` (in the download folder) should print `Simple-OS.iso: OK`
- **Windows (PowerShell):** `Get-FileHash Simple-OS.iso` and compare the hash with the one in `Simple-OS.iso.sha256`

### Make a USB stick (4 GB or larger, everything on it is erased)

- **Windows / macOS / Linux:** [balenaEtcher](https://etcher.balena.io) – pick the ISO, pick the stick, Flash.
- **Windows:** [Rufus](https://rufus.ie) also works. If it asks, choose **"Write in DD Image mode"**.
- **Linux:** open *Disks* (gnome-disks), select the stick, choose *Restore Disk Image…* and pick the ISO.

Start the computer from the stick. Usually that's F12, F9, F2 or Esc right after power-on, depending on the brand.
The live system needs no password – not for the installer either. Only if something unexpected asks: the user is
`simple` and the password is `live`.
To install, use **Install Simple OS** on the desktop.

The other files attached here (`simpleos_1.2.5_all.deb`, `rofi_…deb`, `Packages`, `InRelease` …) are the signed update
repository that installed systems use. You don't need to download them yourself.

## System requirements

- 64-bit PC (x86-64) with UEFI or legacy BIOS. **Secure Boot is supported**, so you can leave it on.
- 2 GB RAM (1 GB minimum for the installer, 4 GB or more is recommended for browsing and gaming)
- 20 GB disk space (the installer accepts 10 GB)
- Internet for the setup wizard (browser, office suite, games) and for updates

## What's inside

- **Setup wizard** on first login: Wi-Fi, browser (Firefox, Chromium or Mullvad Browser), light/dark,
  accent color, office suite (LibreOffice or ONLYOFFICE) and optional extras: SOS Bridge for Windows programs, Gaming
  Support (Steam, Lutris, MangoHud, game controllers) and Developer Tools
- **In your language:** every Simple OS window and message in English, German or French (more languages can be added)
- **Control Center** (Super+I) for Wi-Fi, Bluetooth, sound, display, brightness and scaling, appearance, notifications,
  mouse & touchpad, keyboard, language & region, printers, power and screen lock, default and startup apps, date & time, storage and backups,
  password and firewall, user accounts, updates and drivers
- **Software Store** (Flathub) and **Software Updates** with a single password prompt. Firmware and BIOS updates
  from the LVFS are included, and so are **new versions of Simple OS itself**: you don't need to reinstall to get
  the next Simple OS. Settings you changed yourself are kept.
- **Hardware & Drivers**: detects NVIDIA graphics, Wi-Fi chips and CPU microcode and installs what is missing
- **Backups**: restore points with Timeshift, optionally created before every update
- **Windows programs** with SOS Bridge (Bottles): double-click a `.exe` – many programs run, Menu → Help explains which
- **Firewall** on by default, **AppArmor** profiles for the apps that bring them: other devices can't connect to you, while browsing, printing and updates keep working
- **Battery care** (charge to 80 %) on laptops that support it, **power modes**, and protection against freezing
  when memory runs out (earlyoom)
- **Camera** app to see your webcam and take photos
- **Printers & scanners** are found automatically on the network and over USB
- **Report a Problem** (Menu → Help) saves the details of your computer to a file you can attach to a bug report.
  Your name, user name, network names and addresses are removed.
- Kernel 6.12 and current firmware from Debian backports, for recent laptops

## Known issues

- **Installer:** the "Toggle log" button on the install page stays in English in every language. Calamares has
  this text built in, so it can't be translated.
- **Languages:** Simple OS's own tools are translated into German and French; in other languages they stay English while your
  apps follow the language. The keyboard layout can be changed at any time in Control Center → Keyboard.
- **Encrypted installation:** the question for the disk password at the start always uses the US keyboard (#277). Choose a
  disk password without umlauts, and without letters and characters that are on other keys there (on a German keyboard: y, z and
  most special characters).
- **Windows programs** run with SOS Bridge only if Wine supports them: many older programs and lots of games do,
  Microsoft 365, current Adobe apps and games with kernel anti-cheat don't. Programs made for Windows itself –
  Windows installation media and setup tools, drivers, antivirus – never do. Electron apps such as the Windows
  versions of Visual Studio Code and Obsidian don't work in our test (#153) – see the
  [list of tested programs](docs/SOS-BRIDGE-APPS.md). Menu → Help → Windows Programs has alternatives.
- **Formats in English installations:** the installer preselects the time zone Europe/Berlin (no location lookup,
  for privacy), so an English installation gets German number and date formats. Change them in Control Center →
  Language & Region.
- **The network icon's right-click menu** (next to the network display in the taskbar) closes again if you hold the
  mouse button for more than half a second – a limit of that GTK menu, it has no setting. Click quickly, or use the
  network display itself (a click opens the Simple OS network menu).
- **Firewall and LAN games:** hosting a game for others on your local network, and Steam Remote Play as the host,
  are blocked by the firewall. Turn it off for that time in Control Center → Password & Security.
- **Lenovo laptops:** the first start after installing may show "Self-Healing BIOS ESP" once. That's
  Lenovo's firmware restoring its backup on the new disk layout and is harmless. It does not come back.
- **NVIDIA with Secure Boot:** the NVIDIA driver (Control Center → System & Updates → Hardware & Drivers) only works
  with Secure Boot turned off in the firmware settings, because the firmware doesn't know the key it is signed with.
  Simple OS itself starts with Secure Boot on. Hardware & Drivers only installs the driver once Secure Boot is off.
- **BIOS/firmware updates** only install while the laptop is plugged in. Whether your model gets them depends on
  the manufacturer (LVFS).
- **Battery care** is only shown if the laptop supports a charge limit (most Lenovo, ASUS, Dell, HP and
  Framework models do).
- **Debian 12 base:** security updates come from Debian until June 2028 (Debian LTS). A version based on
  Debian 13 is planned.

## Found a bug?

Open **Menu → Help → Report a Problem**. It saves a report file to your Desktop and opens the
[issue page](https://github.com/FreakySneaky787/Simple-OS/issues). Drag the file into the issue and describe
what happened.

## License and source code

Simple OS's own scripts and settings are licensed under the GNU GPL, version 3 or later (see `LICENSE`).
Simple OS is built from Debian packages. Each keeps its own license in `/usr/share/doc/<package>/copyright`. The
source code of every package (versions in `Simple-OS.packages.txt` of this release; Debian's own updates since then
come straight from Debian) is available from
[snapshot.debian.org](https://snapshot.debian.org) and [sources.debian.org](https://sources.debian.org).
