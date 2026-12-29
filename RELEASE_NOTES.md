# Simple OS 1.2.4

**SOS – Simple Operating System. Keep it Simple.**

Simple OS is a fast, quiet desktop built on Debian 12 "bookworm". It boots straight into a calm dark desktop
(Openbox, Catppuccin colors), sets itself up with a short wizard and keeps itself up to date. You don't
need a terminal.

## What's new in 1.2.4

The second and last part of the cleanup before Simple OS 2.0, and fixes for what our code reviews found. Your desktop
works as before. If you run Simple OS 1.0 to 1.2.3, you get 1.2.4 through **Software Updates** – no need to reinstall.

### Fixed

- **Shutting down is quick again** (issue #266). A program that doesn't close, for example a Windows program run with
  SOS Bridge, gets 10 seconds instead of 1½ minutes. Takes effect after the next sign-in.
- **Shut down no longer cuts off updates** (issue #249). While Simple OS installs updates, drivers or software, or works
  on a restore point, Shut down, Restart, Sleep and closing the lid wait. The power menu tells you what is going on
  and lets you go ahead anyway.
- **LibreOffice is easy to read in dark mode** (issue #194). Bold, italic, the alignment and many other buttons were
  dark on dark. The icons now follow light and dark mode, unless you picked an icon set yourself. After switching the
  mode, restart LibreOffice once.
- **The Setup Wizard keeps Firefox unless you pick a new browser** (issue #250), and asks before it removes it. "Next"
  after a wrong Wi-Fi password goes on. An install finishes even if the window ends.
- **No NVIDIA driver while Secure Boot is on** (issue #248). The computer would refuse to load it. Hardware & Drivers
  explains how to turn Secure Boot off first.
- **Names with "&" or "<" show up correctly** in notifications (issue #246), and a name can no longer change how a
  message looks.
- **The search copes with unusual file names** (issues #245, #274), says when it stopped early, and counts more than 60
  hits correctly.
- **Choosing a Wi-Fi band can't leave you offline** (issue #243). If the network doesn't connect with the new band, the
  previous setting comes back.
- **Software Updates says "up to date" only when it is true.** It no longer mistakes the login page of a hotel or train
  Wi-Fi for a finished check, and after a power cut in the middle of an update it offers to repair the installation.
- **You can sign in when the disk is full.** Before, the login screen came right back.
- **Encrypted USB drives open.** Before, even the right password was refused.
- **The Task Manager calms down after "End task".** Before, it used most of a processor core until you closed it.
- **Monitors plugged in or out while the screen is locked** work after unlocking. The desktop could stay black.
- **Computers with 32-bit UEFI:** the installer says at once that Simple OS can't be installed there, before the disk is
  touched.
- **SOS Bridge is more careful** (issues #244, #261). Windows programs in a folder with ":" in its name start, a damaged
  setup with programs in it is never deleted, and the menu gets each program once – no uninstallers or help files.
- **Docks with two monitors** (issue #274). If only one of your two saved monitors is plugged in, it turns on instead of
  staying dark.
- **Two accounts at the same time** (issue #274). After "Switch user" the second account gets its window effects, and a
  new look no longer reaches into the other account's session.
- **A Debian update no longer undoes Simple OS's changes** (issue #224): hidden launchers, menu icons and the colors of
  the boot splash stay.
- **Menus with a longer text show all their rows.** In German and French the text could cover the first row and hide the
  last one, for example in Report a Problem.
- **Two screens:** the second one shows the wallpaper too. After signing in it was black, with a second set of icons.
- **Smaller things** (issues #265, #274): a USB stick that can't be opened or was pulled out says so, restore points
  keep umlauts and accents in their names, computers without Bluetooth say so at once, the Sound menu shows every
  output by its name, a new display scale keeps Do Not Disturb on, and more messages are translated into German and
  French.

### Tidier inside

- The Control Center and the Setup Wizard are split into modules, and settings that existed several times – accent
  colors, default apps, the list of programs, display settings – exist once (issues #200, #202, #207, #211, #217,
  #260, #261, #262).
- The progress window and the Task Manager use less CPU time (issue #217).
- Accent colors in the Setup Wizard react at once, also on old computers (issue #202).

### For testers and developers

- `tools/verify-local.sh` runs all checks of the build in about three minutes, without an ISO build (issue #273).
- Stricter checks: they run the tools instead of reading their code, look at what each page shows, and fail when
  something is left behind in the image (issues #251, #252, #259, #272, #273).
- The build side is tidied up (issue #223), and `tools/release.sh publish` can go on after an interruption (issue #274).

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

The other files attached here (`simpleos_1.2.4_all.deb`, `rofi_…deb`, `Packages`, `InRelease` …) are the signed update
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
- **Keyboard layout changed after the installation:** the login and lock screen keep the layout chosen in the installer
  (#282). If your password is refused there, type it as on that keyboard.
- **Russian and Ukrainian keyboard layout** (chosen in Control Center → Keyboard): there are no Latin letters then, so a
  password with Latin letters can't be typed in password windows (#283). Choose another layout and cancel the password window.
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
