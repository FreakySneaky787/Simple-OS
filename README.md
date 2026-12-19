# Simple OS

<!-- simpleos-next-branch: this notice belongs to the branch "next" only. Remove it when next is merged into main for a
     release – ./tools/release.sh publish refuses while it is here (docs/MAINTAINING.md, section 7). -->
> **You are on the branch `next`: Simple OS 1.2.3, a cleanup release that is still being worked on and tested.** This
> is not the released Simple OS – that is the [`main` branch](https://github.com/FreakySneaky787/Simple-OS/tree/main) and
> the [latest release](https://github.com/FreakySneaky787/Simple-OS/releases/latest). What 1.2.3 brings:
> [ROADMAP](ROADMAP.md#123--cleanup-before-the-port) and the
> [milestone 1.2.3](https://github.com/FreakySneaky787/Simple-OS/milestone/15). Pull requests go here.

<!-- simpleos-next-branch: the progress of 1.2.3 on this branch – remove it together with the notice above. -->
<details>
<summary><b>1.2.3 so far – what is already done on <code>next</code></b> (updated 2026-12-18)</summary>

A cleanup release: the same behavior, except the few points marked *visible*. One commit per item, each one checked
with `tools/verify-local.sh` (the whole verify hook in about 3 minutes, without an ISO build) and with a broken copy of
the change that the new checks must catch.

**Tests and tools**
- #222 (part 1): the verify hook (about 5,900 lines) is split into `tests/verify/NN-topic.sh`, joined at build time;
  the program list check can fail again, checks that repeated another one are gone.
- `tools/verify-local.sh`: run the verify hook against the last build's system, optionally compared with another
  commit (`--baseline HEAD`) – see [DEVELOPING](docs/DEVELOPING.md).
- #222: every test part starts with its own sandbox and runs on its own (`tools/verify-local.sh --part 35`, seconds);
  all temporary files go to one folder that is removed; `--baseline` also reports checks that no longer run.
- #197, #205: Python tools are loaded with `exec_module` (`load_module` is gone in Python 3.15); the hook uses the
  functions of `simpleos-system-setup` instead of cutting out line ranges.

**One shared Python module** (`lib/simpleos/python/simpleos`, #198, #199) instead of copies in 16 tools:
translations, the version, Wi-Fi (the Control Center no longer loads the whole Setup Wizard), running a program,
notifications, the live-session test, the `.desktop` folders, the settings folder, the log files, the system
language file. *Visible:* SOS Bridge's
notifications are no longer hidden by the battery filter, the Search finds Flatpak apps in every session, one rule
for "is this the live session?" everywhere, the Setup Wizard follows `XDG_CONFIG_HOME` like the other tools.

**Shared shell code** (#205, #206, #219): Software Updates simulate apt once per check instead of up to six times
(seconds on old hardware), with one rule for the update window and the root helper; one reader for
`/etc/default/locale`; the network info asks for the public IP once per window; dead code for Debian versions before
bookworm is gone; one copy of the screen-lock rules for the power tool and the sleep hook (#213).

**One copy instead of several** (#203, #204, #212, #214): one way to open, feed and close the progress window
(7 tools); one list of failure causes – no space, no internet, no password – for the five tools that install software,
and one way to install a Flathub app with one table of the space each app needs (Software Store, SOS Bridge, Software
Center, Setup Wizard);
sound and Bluetooth read once in the menus and the Control Center (a volume key press starts `pactl` 3 times instead of
5, the Bluetooth menu asks each device once instead of up to three times); one live-session test and one
"end with the session" watcher for the taskbar icons in the shell tools; SOS Bridge restarts itself and says
"Starting …" in one place each (#208), and the result of Software Updates is reported by one function per outcome
(#218).

**Faster on old hardware** (#201, #209, #211, #215, #216): the Control Center shows its window first and loads
the slow pages in the background, one tool call per answer; signing in skips the menu translation and the folder
setup when nothing changed and probes the screens once; no taskbar reload when nothing changed (resume, lid, dock);
fewer wake-ups in the background (no own loop for the dynamic wallpaper, the update check looks at the clock every
5 minutes, the Do Not Disturb icon every hour, a plugged-in device is set up once); the menus build their rows
without extra processes, Super+arrows asks X once, the search loads the calculator only when needed.
*Visible:* the Wi-Fi menu shows NetworkManager's list at once – "Search again" scans for new networks.

**Fixes**
- #226, #227 (*visible*): Software Updates judges every package source on its own. A source that is gone for good
  (a removed suite, one day `bookworm-backports`) is named in the log and skipped. Before, it stopped every update, also
  the Simple OS one that could repair it. Without a connection the window says "could not be checked" instead of
  "Your system is up to date", and it checks again the next time it opens.
- #220 (*visible*): the search and the Control Center use the power menu's checks – no screen lock in the live
  session, a question before restarting while the installer runs or someone else is signed in.
- #195: no more CSS error message from every GTK app (the accent colors).
- #196: the Setup Wizard's buttons are greyed out while it installs.
- #206: English texts in the shell tools without one `gettext` process each (300 texts: 355 ms → 24 ms).
- #214: closing the password dialog of the Browser Selector reports "no password entered", not a failed installation.
- #210: Control Center → Display names the screens the same way in German and French as in English.
- #192 (*visible*): in the Apps launcher, "Dateien" / "files" / "fichiers" find the file manager, and Enter on text
  that matches no program opens the search with it instead of the error "Failed to execute" (a small Rofi patch).

**Bugs from the code review of 2026-12-17** (round 7)
- #235: four slips of the cleanup fixed before they shipped – a broken menu-language stamp no longer ends the
  sign-in, the scale follows a changed resolution again, Flathub's network check reports its reason, the update helper
  works without its shared files.
- #228 (*visible*): a wrong new Wi-Fi password no longer deletes the saved network (password, fixed IP, DNS) – the new
  one replaces it only when it works; names with ":" and a VPN of the same name are handled.
- #229: the release checks check again (skel merge in the real build, full git history, translations in the build
  state, boot test needs a running system).
- #233: the installer clean-up does its must-do steps first; APT source files are completed only for Debian's own
  servers and never cut short; the backup helper's temp files; the problem report replaces the names of all accounts.
- #234: a failed screen lock says so; the clipboard history no longer collides with itself; USB sticks named "-…";
  changing the own password works for an account without one.
- #190 (*visible*): the Linux kernel and EFI files are no longer "Windows programs" (no "Run with SOS Bridge").
- #193 (*visible*): the installer in German/French: "Europe/Berlin", the partition line in the summary translated,
  "Größe"; the suggested computer name is "<first name>-pc".

**Bugs from the code review of 2026-12-18**
- #247 (*visible*): when the screen lock does not happen before sleep (LightDM refused it or was too slow), it is
  tried again at once and, if the desktop is still there, right after waking up – the computer no longer wakes up
  unlocked.
- #242: Control Center → Users → "Change…": "Save" for the full name works again.
- #254: a release must contain the last published one (a hotfix made on `main`), the release tool refuses it
  otherwise.

**Second code review of 2026-12-18, on the release candidate** (#264)
- Wi-Fi (*visible*): a network without a password that does not connect gets its message again – the Setup Wizard
  stayed on "Connecting …"; "Search again" is in the Wi-Fi menu also while connected.
- Software Updates (*visible*): a third-party package source that is never reached no longer turns every check into
  "could not be checked".
- Sleep lock: two gaps in the #247 fix closed. Display: a monitor of another size with the same resolution refreshes
  the scale. Browser Selector: the progress window keeps its first lines. A new check finds Python names that are
  never set.

**Still to do:** the release ISO again (these fixes), with tests in a VM and on real hardware. The larger refactors and the other findings of
the code review go into 1.2.4 (see [ROADMAP](ROADMAP.md)).
</details>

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

**Wanted right now** (1.2.2 is out):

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
- [Roadmap](ROADMAP.md) – what comes next (1.2.3, 1.2.4, 2.0 on Debian 13)
- [Contributing](CONTRIBUTING.md) – reporting bugs, ideas, pull requests
- [For developers](docs/DEVELOPING.md) – building the ISO, updates and one-time steps, how we work, the structure
- [The tools](docs/TOOLS.md) – what each of Simple OS's own tools does
- [Maintaining](docs/MAINTAINING.md) – releasing a new version · [Testing checklist](TESTING.md) · [Security](SECURITY.md)

## License

Simple OS's own files are licensed under the [GPL-3.0](LICENSE); the Debian packages in the image keep their own licenses.
