# Simple OS

<!-- simpleos-next-branch: this notice belongs to the branch "next" only. Remove it when next is merged into main for a
     release – ./tools/release.sh publish refuses while it is here (docs/MAINTAINING.md, section 7). -->
> **You are on the branch `next`: Simple OS 1.2.4, the second cleanup release, still being worked on and tested.**
> This is not the released Simple OS – that is the [`main` branch](https://github.com/FreakySneaky787/Simple-OS/tree/main)
> and the [latest release](https://github.com/FreakySneaky787/Simple-OS/releases/latest). What 1.2.4 brings:
> [ROADMAP](ROADMAP.md#123-and-124--cleanup-before-the-port) and the
> [milestone 1.2.4](https://github.com/FreakySneaky787/Simple-OS/milestone/16). Pull requests go here.
>
> **What's already done on `next`** (coded and checked by the verify hook; the VM click-through is still to come –
> details in [CHANGELOG.md](CHANGELOG.md), list updated with the work):
> - Fixes: quick shutdown (#266), "&"/"<" in notifications (#246), odd file names in the search (#245), no NVIDIA
>   driver with Secure Boot (#248), shutdown waits for updates (#249), Setup Wizard / Software Center / Browser
>   Selector fixes (#250), Wi-Fi band can't leave you offline (#243), a more careful SOS Bridge (#244), Debian
>   updates keep Simple OS's changes (#224 part 1), six Control Center switches no longer read GTK from a thread
>   (#257), smaller fixes from the 1.2.3 review (#265).
> - Cleanup: Control Center split into a package – window, one module per group of pages, logic per area, shared
>   GTK building blocks `simpleos.gtkui` (#200); Setup Wizard split into state and window, one reader
>   of progress lines for every window (#202); one display implementation, its question with the shared Rofi retry (#211); no `LANGUAGE` export in root helpers (#260);
>   SOS Bridge menu refresh, menu entries by the shortcut's target, one dialog frame (#261); one list each for accent colors, theme state, default apps,
>   "is a component installed" and what Simple OS offers (#207); one firmware/taskbar reader (#262); less work in the clipboard,
>   task manager, progress window and search; GTK windows as modules of their own (#217).
> - Tests: checks that could never fail now can (#251); `88-security.sh` (#252); the Control Center checks look at
>   what its pages show and run, not at its code; the Setup Wizard has a self-test; the other tools' checks run them
>   with dummies, self-tests or Broadway – text checks stay only for root helpers, config files and "never" rules (#259).
>
> **Next**: an ISO build and the VM click-through in [TESTING.md](TESTING.md) – nothing of the 1.2.4 cleanup is left
> to code.

<p align="center"><img src="docs/sos-banner.png" alt="SOS – Simple Operating System. Keep it Simple." width="100%"></p>

**A fast, calm Linux desktop based on Debian 12. It sets itself up, updates itself, and you never need a terminal.**

<p align="center">
  <a href="https://github.com/FreakySneaky787/Simple-OS/releases/latest"><b>⬇ Download Simple OS (latest release, about 1.5 GB)</b></a>
  &nbsp;·&nbsp; <a href="RELEASE_NOTES.md#known-issues">Known issues</a>
  &nbsp;·&nbsp; <a href="https://github.com/FreakySneaky787/Simple-OS/discussions">Questions</a>
  &nbsp;·&nbsp; <a href="https://github.com/FreakySneaky787/Simple-OS/issues/new/choose">Report a bug</a>
</p>

| | |
|---|---|
| <img src="docs/screenshots/desktop.webp" alt="The desktop with the file manager" width="100%"><br>The desktop | <img src="docs/screenshots/setup-wizard.webp" alt="Setup Wizard, choosing the web browser" width="100%"><br>Setup Wizard on the first login |
| <img src="docs/screenshots/control-center.webp" alt="Control Center, Appearance page" width="100%"><br>Control Center | <img src="docs/screenshots/app-menu.webp" alt="App menu with search" width="100%"><br>App menu |

## System requirements

- 64-bit PC (x86-64) with **UEFI or legacy BIOS**. **Secure Boot is supported**, so you can leave it on.
- 2 GB RAM (1 GB minimum for the installer, 4 GB or more recommended for browsing and gaming)
- 20 GB disk space (the installer accepts 10 GB)
- Internet for the setup wizard (browser, office suite, games) and for updates

Which computers Simple OS is known to work on, what didn't work, and how to add yours:
[hardware compatibility](docs/HARDWARE.md).

## Install

1. **Download** `Simple-OS.iso` and `Simple-OS.iso.sha256` from the [latest release](https://github.com/FreakySneaky787/Simple-OS/releases/latest).
2. **Check the download** (optional, recommended):
   - Linux: `sha256sum -c Simple-OS.iso.sha256` should print `Simple-OS.iso: OK`
   - Windows (PowerShell): `Get-FileHash Simple-OS.iso` and compare the hash with the one in `Simple-OS.iso.sha256`
3. **Make a USB stick** (4 GB or larger, everything on it is erased):
   - Windows / macOS / Linux: [balenaEtcher](https://etcher.balena.io) – pick the ISO, pick the stick, Flash.
   - Windows: [Rufus](https://rufus.ie) also works. If it asks, choose **"Write in DD Image mode"**.
   - Linux: *Disks* (gnome-disks) → select the stick → *Restore Disk Image…*, or
     `sudo dd if=Simple-OS.iso of=/dev/sdX bs=4M status=progress oflag=sync` (replace `sdX` with the stick – check with `lsblk`!)
4. **Start from the stick.** Usually F12, F9, F2 or Esc right after power-on, depending on the brand. The live
   session needs no password. If something unexpected asks: user `simple`, password `live`.
5. **Install** with **Install Simple OS** on the desktop.

Already running Simple OS? New versions arrive through **Software Updates** – no need to reinstall.

## Testing Simple OS

Thank you for testing! Every report helps, especially from real hardware.

**Wanted right now** (1.2.3 is out):

- **German or French:** set Deutsch or Français in Control Center → Language & Region (or install in that language).
  Is anything of Simple OS still English – a window, a menu, a message, a password prompt? Does a French text sound
  wrong? The French translation is new and not yet checked by a native speaker.
- **Users:** add a second account in Control Center → Users, sign in with it, switch between both (power menu →
  Switch user). Does the picture show on the login screen?
- **Windows programs:** double-click a downloaded `.exe`. Does SOS Bridge install and open it? Which programs work?
- **Setup Wizard → Extras:** turn on Gaming Support or Developer Tools – do they install cleanly?
- **The search:** leave the mouse pointer in the middle of the screen, press Super, type "display settings" and
  Enter – does the Display page open?
- **Restart and shut down** from the power menu: does the screen go dark calmly, without a window flashing up?
- **Updating from 1.2.1 or older** through Software Updates, and **installing on real hardware** (BIOS and UEFI, also next to
  Windows).

**How to report:**

1. Open **Menu → Help → Report a Problem**. It saves a report file to your Desktop (your name, user name, network
   names and addresses are removed).
2. Open a [bug report](https://github.com/FreakySneaky787/Simple-OS/issues/new/choose), fill in the form and drag the
   report file into it.
3. Useful extra logs, if something went wrong:
   - errors of the current start: `journalctl -b -p err`
   - errors of the previous start (e.g. after a hang at shutdown): `journalctl -b -1 -p err`
   - an install that did not finish (still in the live session): `sudo cat /root/.cache/calamares/session.log`

Not sure if it's a bug, or a question like "does it run on my PC?" – ask in [Discussions](https://github.com/FreakySneaky787/Simple-OS/discussions).

## Thanks

Thanks to all Testers & Users <3

Every test on real hardware, every bug report and every idea makes Simple OS better.

## Documentation

- [Hardware compatibility](docs/HARDWARE.md) – which computers Simple OS runs on, and how to add yours
- [Release notes](RELEASE_NOTES.md) – what is new, known issues
- [Roadmap](ROADMAP.md) – what comes next (1.2.4, 2.0 on Debian 13)
- [Contributing](CONTRIBUTING.md) – reporting bugs, ideas, pull requests
- [For developers](docs/DEVELOPING.md) – building the ISO, updates and one-time steps, how we work, the structure
- [The tools](docs/TOOLS.md) – what each of Simple OS's own tools does
- [Maintaining](docs/MAINTAINING.md) – releasing a new version · [Testing checklist](TESTING.md) · [Security](SECURITY.md)

## License

Simple OS's own files are licensed under the [GPL-3.0](LICENSE); the Debian packages in the image keep their own licenses.
