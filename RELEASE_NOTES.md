# Simple OS 2.0 "Rigi" (in development)

**SOS – Simple Operating System. Keep it Simple.**

Simple OS is a fast, quiet desktop built on Debian 13 "trixie". It boots straight into a calm dark desktop
(Openbox, Catppuccin colors), sets itself up with a short wizard and keeps itself up to date. You don't
need a terminal.

## What's new in 2.0 "Rigi"

> **Draft – 2.0 is not released yet.** This text grows with the work on the branch `trixie`. The current release is
> [Simple OS 1.2.x](https://github.com/FreakySneaky787/Simple-OS/releases/latest).

The first big release: Simple OS moves to **Debian 13 "trixie"**, the current Debian. Everything you know from 1.x
stays – the same calm desktop, the Setup Wizard, the Control Center, Software Updates – on a newer base. 2.0 is
named after the **Rigi**, the "Queen of the Mountains" above Lake Lucerne.

### The Rigi look

- **Peach is the default accent color** (Catppuccin Peach `#fab387`; in light mode the stronger `#fe640b`). Menus, taskbar,
  window frames, Setup Wizard and progress windows all start in peach. Blue, mauve, pink, green and teal stay
  available in Appearance. **Upgrading from 1.x switches every account to peach**, whatever color it had – the
  taskbar, menus and window frames change together; another color can be chosen again in Appearance.
- **New default wallpaper:** the view from the Rigi – the chain of the Alps, the lake far below, and a cog railway train
  coming into the station under its overhead line. At night it is really dark: the moon and stars, the moon's path on
  the lake and the lit train. The day variant of the dynamic wallpaper shows the sun and the same scene in light peach.

  | Night (default) | Day |
  |---|---|
  | <img src="docs/rigi-moon-night.webp" width="100%"> | <img src="docs/rigi-sun-day.webp" width="100%"> |
- **New logo colors:** the lifebuoy has a cream ring with four orange stripes; the two "S" run from peach to cream.
  Boot menu, installer, Setup Wizard and README use them.

### New base

- **Debian 13 "trixie"** with security updates from Debian for years to come (regular support until 2028, Debian LTS
  until 2030 – the dates will be checked before the release).
- **Newer drivers without extras:** kernel 6.12 LTS, newer Mesa graphics and firmware come straight from Debian, no
  more backports. NVIDIA graphics get Debian 13's newer driver (550).
- **Older NVIDIA cards (Kepler: most of the GeForce 600 and 700 series) stay with the open-source driver.** Debian 13 has
  no NVIDIA driver for them any more; Hardware & Drivers says so instead of offering one.
- **Newer apps:** Firefox ESR, LibreOffice, PipeWire and the rest in the versions of Debian 13.

### Coming from 1.x

- Planned: a guided **"Upgrade to Simple OS 2.0"** with a restore point and checks before anything changes
  (issue #52). Your files, apps from the Software Store and settings come along.
- Or a fresh install from the new ISO – make a backup of your files first.

### Fixed

- (filled in as the work goes on)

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

The other files attached here (`simpleos_2.0.0_all.deb`, `Packages`, `InRelease` …) are the signed update repository that
installed systems use. You don't need to download them yourself.

## System requirements

- 64-bit PC (x86-64) with UEFI or legacy BIOS. **Secure Boot is supported**, so you can leave it on.
- 2 GB RAM (1 GB minimum for the installer, 4 GB or more is recommended for browsing and gaming)
- 20 GB disk space (the installer accepts 10 GB)
- Internet for the setup wizard (browser, office suite, games) and for updates

## What's inside

- **Setup wizard** on first login: Wi-Fi, browser (Firefox, Chromium or Mullvad Browser), light/dark,
  accent color, office suite (LibreOffice or ONLYOFFICE) and an optional gaming setup (Steam, Lutris, MangoHud)
- **Control Center** (Super+I) for Wi-Fi, Bluetooth, sound, display, brightness and scaling, appearance, notifications,
  mouse & touchpad, keyboard, language & region, printers, power and screen lock, default and startup apps, date & time, storage and backups,
  password and firewall, updates and drivers
- **Software Store** (Flathub) and **Software Updates** with a single password prompt. Firmware and BIOS updates
  from the LVFS are included, and so are **new versions of Simple OS itself**: you don't need to reinstall to get
  the next Simple OS. Settings you changed yourself are kept.
- **Hardware & Drivers**: detects NVIDIA graphics, Wi-Fi chips and CPU microcode and installs what is missing
- **Backups**: restore points with Timeshift, optionally created before every update
- **Firewall** on by default: other devices can't connect to you, while browsing, printing and updates keep working
- **Battery care** (charge to 80 %) on laptops that support it, **power modes**, and protection against freezing
  when memory runs out (earlyoom)
- **Camera** app to see your webcam and take photos
- **Printers & scanners** are found automatically on the network and over USB
- **Report a Problem** (Menu → Help) saves the details of your computer to a file you can attach to a bug report.
  Your name, user name, network names and addresses are removed.
- Kernel 6.12 LTS and current firmware straight from Debian 13, for recent laptops

## Known issues

- **Installer:** the "Toggle log" button on the install page stays in English in every language. Calamares has
  this text built in, so it can't be translated.
- **Languages:** Simple OS's own tools are translated into German and French; in other languages they stay English while your
  apps follow the language. The keyboard layout can be changed at any time in Control Center → Keyboard.
- **Encrypted installation on a PC with legacy BIOS whose disk is not new** (it already has a partition table): the disk
  password is asked with the US keyboard there (#277). On UEFI PCs and on a new disk your own keyboard layout is used.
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
- **Debian 13 base:** security updates come from Debian until about August 2028, then from Debian LTS until June
  2030 (dates to be checked before the release).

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
