# Simple OS 1.2.3

**SOS – Simple Operating System. Keep it Simple.**

Simple OS is a fast, quiet desktop built on Debian 12 "bookworm". It boots straight into a calm dark desktop
(Openbox, Catppuccin colors), sets itself up with a short wizard and keeps itself up to date. You don't
need a terminal.

## What's new in 1.2.3

A cleanup release before Simple OS 2.0. We went through Simple OS's own code three times, made it simpler, and fixed
what two code reviews found. Your desktop works as before, and a few things are fixed or faster. If you run Simple OS
1.0 to 1.2.2.1, you get 1.2.3 through **Software Updates** – no need to reinstall. It includes the security fixes of
1.2.2.1.

> **Known issue: shutting down can take up to 1½ minutes** (issue #266). If a program doesn't close when the
> computer shuts down – we saw it with Windows programs run through SOS Bridge – Simple OS waits up to 90 seconds
> before it ends that program and switches off. Nothing is lost, and the computer does switch off. To skip the wait,
> close your programs (especially SOS Bridge) before you shut down. This has been so since Simple OS 1.0 and will be
> fixed in 1.2.4.

### Fixed

- **Updates no longer get stuck on one broken source** (issues #226, #227). Software Updates now checks each package
  source on its own. A source that is gone for good, such as a Debian suite that was removed (one day
  `bookworm-backports`), is named in the log and skipped. Before, it stopped every update, including the Simple OS
  update that could fix it. A third-party source that can't be reached no longer marks every check as "could not be
  checked". Without a connection, the window says the updates could not be checked instead of "Your system is up to
  date", and it checks again the next time you open it.
- **A wrong Wi-Fi password no longer deletes the saved network** (issue #228). When a new password failed, the saved
  network was removed with its password, fixed IP and DNS settings. Now the new password replaces the old one only
  when it works. Network names with ":" and a VPN with the same name as a Wi-Fi network work too. An open network
  that doesn't connect shows its message again, so the Setup Wizard no longer stays on "Connecting …".
- **The computer always wakes up locked** (issue #247). If the screen could not be locked before sleep (the login
  screen refused or was too slow), Simple OS tries again at once and, if the desktop is still showing, right after
  waking up.
- **The Apps launcher finds "Files"** (issue #192). "files", "Dateien" and "fichiers" find the file manager. Pressing
  Enter on text that matches no app opens the search with it instead of showing the error "Failed to execute".
- **The installer in German and French** (issue #193) shows "Europe/Berlin" instead of "EuropeBerlin", translates the
  summary's erase line, spells "Größe" correctly, and suggests your first name plus "-pc" as the
  computer name instead of a name made from the model number.
- **"Run with SOS Bridge" only for Windows programs** (issue #190). It is no longer offered for the Linux kernel, EFI
  files and other files that aren't Windows programs.
- **Control Center → Users → "Change…"** (issue #242). "Save" for the full name works again.
- **Restarting from the search or the Control Center** (issue #220) now uses the power menu's checks. There is no
  screen lock in the live session, and Simple OS asks before restarting while the installer runs or someone else is
  signed in.
- **Smaller things** (issues #195, #196, #210, #233, #234):
  - GTK apps no longer print a CSS error.
  - The Setup Wizard's buttons are greyed out while it installs.
  - Control Center → Display names screens the same way in German and French as in English.
  - A failed screen lock says so.
  - The clipboard history no longer collides with itself.
  - USB sticks whose name starts with "-" work.
  - You can change your own password on an account that has none yet.
  - The problem report removes the names of all accounts.

### Faster and tidier inside

Three code sweeps (issues #197–#225) prepared Simple OS for the move to Debian 13 in 2.0. Most of it doesn't show, but
on older computers you may notice:

- **The Control Center opens its window at once** and loads the slow pages in the background (issue #201).
- **Signing in does less work.** It skips the menu translation and the folder setup when nothing changed (issue #209),
  and the taskbar no longer reloads after sleep, closing the lid or docking when nothing changed (issue #211).
- **Software Updates simulates the update once per check** instead of up to six times, which saves seconds on old
  hardware (issue #205).
- **The Wi-Fi menu shows the networks at once.** "Search again" scans for new ones, also while you are connected
  (issues #216, #264).
- **Fewer wake-ups in the background** (issue #215). The dynamic wallpaper has no loop of its own, the update check
  looks at the clock every 5 minutes, and a plugged-in device is set up once.
- **Menus and the search** build their rows without extra processes, and English texts in Simple OS's shell tools load
  without starting a translation program each time: 300 texts now take 24 ms instead of 355 ms (issues #206, #216).
- **One copy instead of several.** 16 Python tools share one module, and there is now one progress window, one
  Flathub installer, one list of reasons why an installation failed, and one helper each for sound, Bluetooth and
  power actions (issues #198, #199, #203, #204, #208, #212, #213, #214, #218). Two things you can see: SOS Bridge's
  notifications are no longer hidden by the battery filter, and the search finds Flatpak apps in every session.

### For testers and developers

- The verify hook is split into `tests/verify/NN-topic.sh` parts. Each part has its own sandbox and runs on its own
  with `tools/verify-local.sh --part NN`, without an ISO build (issues #197, #222).
- `tools/release.sh` checks again where four checks could pass without checking (issue #229). It also refuses a
  release that doesn't contain the last published one, such as a hotfix made on `main` (issue #254).
- `./build_iso.sh` asks for the password only once, at the start.
- The larger refactors (Control Center, Setup Wizard, GTK tools, build) and the other findings of the code review
  come in 1.2.4.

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

The other files attached here (`simpleos_1.2.3_all.deb`, `rofi_…deb`, `Packages`, `InRelease` …) are the signed update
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

- **Shutting down can take up to 1½ minutes** (issue #266) when a program doesn't close by itself, for example a
  Windows program run with SOS Bridge. Simple OS waits 90 seconds for it, then ends it and switches off – nothing is
  lost. Close your programs before you shut down to skip the wait. Will be fixed in 1.2.4.
- **Installer:** the "Toggle log" button on the install page stays in English in every language. Calamares has
  this text built in, so it can't be translated.
- **Languages:** Simple OS's own tools are translated into German and French; in other languages they stay English while your
  apps follow the language. The keyboard layout can be changed at any time in Control Center → Keyboard.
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
  Simple OS itself starts with Secure Boot on. Install the NVIDIA driver only after turning Secure Boot off.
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
