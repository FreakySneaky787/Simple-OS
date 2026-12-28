# Port to Debian 13 – work plan for steps 1 to 3

> **For agentic workers:** work through it task by task (superpowers:executing-plans). Steps use checkboxes.

**Goal:** `trixie` holds everything of 1.2.4, builds on Debian 13, and passes the verify hook.

**Architecture:** First the merge on the old base, then the switch of the base in small commits, then the failures of the
verify hook part by part. No rebuild of #221/#225 happens here.

**Tech stack:** live-build in a Podman container, shell and Python tools, the verify hook (`tests/verify/`), QEMU.

**Design:** [PORT-DEBIAN-13.md](PORT-DEBIAN-13.md). This file goes away when step 3 is done.

## Rules for every task

- Only on `trixie`, local commits, no push without the maintainer's word. `next` and `main` are not touched.
- Commit messages without co-author lines.
- A check of the verify hook is rewritten for Debian 13 or removed with a reason in the commit message, never just dropped.
- Test first: the check fails for the right reason before the fix is written.
- The first run of a full ISO build is the maintainer's (`sudo`).

## Most likely to bite somebody

1. A system installed from a 2.0 test ISO gets the 1.x update channel back, because `simpleos-post-install` switches it on (task 5).
2. A computer with a Kepler card is offered a driver that Debian 13 does not have, and the installation fails (task 6).
3. An ISO with failed checks is published by mistake (task 2).
4. The installer shows an empty slideshow or English texts in a German installation (task 7).
5. An account from 1.x keeps a blue selected row in the menus next to the peach accent (task 1).

## Task 1 – merge 1.2.4

- [x] Merge `next` (278e748), resolve the 12 conflicts: documents stay `trixie`'s, tools and translations take `next`'s.
- [x] Peach as the default in the new places: `palette.py` (`read()`, `theme_state()`), `wizard/window.py`, `cc/pages/screen_sound.py`.
- [x] #230, part 2: `sel` in `config.rasi` and in migration 200; the fixtures get a real 1.x value.
- [x] `tools/verify-local.sh`: 0 failed (5 expected). Commit the merge.
- [x] `ROADMAP.md`: scope of 2.0 as decided on 2026-12-23, the port has started. Commit.

## Task 2 – a test build that does not stop

Files: `build_iso.sh`, `tests/verify/99-end.sh`, `tools/release.sh`, `tools/verify-local.sh`.

- `./build_iso.sh --test` passes `SIMPLEOS_VERIFY=report` into the build: `lb_config.sh` writes `verify_report=1` into the joined
  hook and turns its `set -e` into `set +e` (as `tools/verify-local.sh` does), and `99-end.sh` then prints
  `Simple OS verify: finished (test build)` and exits 0, never the "OK" of a normal build. Without it nothing changes.
- The ISO is `output/Simple-OS-test.iso`; `.build-state` gets the line `test=0` or `test=1`.
- `release.sh publish` wants `test=0`, before it talks to GitHub and also with `--no-iso`: an older `Simple-OS.iso` next to the
  files of a test build would pass every other check.

- [x] Test: `99-end.sh` with `fail=1` exits 1 without the switch and 0 with it, and never prints `Simple OS verify: OK` then.
- [x] Test (in a throwaway copy with a fake `gh`): `release.sh publish` with `test=1` or without the line stops, `gh` is not called.
- [x] Implement, `./build_iso.sh --config-only` runs, commit.

## Task 3 – switch the base

Files: `Containerfile`, `tools/lb_config.sh`, `build_iso.sh`, `config/package-lists/`, `usr/lib/os-release`,
`etc/apt/preferences.d/simpleos-backports.pref` (deleted), `os_release.py`, `cc/pages/apps_system.py`, tests 10 and 85.

- `osr_value VERSION_CODENAME` (`tools/lib.sh`) is where the build scripts get the code name: `lb_config.sh` (`--distribution`; it stops when
  the build container is another Debian), `build_iso.sh` (package lists in the image), `build_rofi.sh`. `--backports false`, no pin file.
- Image names with the code name: `simple-os-builder-trixie`, `localhost/simpleos-verify-trixie` – the ones of 1.x stay.
- About page: `Based on Debian {number} "{name}"`, the name from `os_release.codename()`, the number from `/etc/debian_version`.
- Package lists: `libblockdev-crypto2` → `libblockdev-crypto3`; the comments about backports go.
- Checks: "kernel from bookworm-backports" → "kernel ≥ 6.12 and no package with `bpo` or `deb12` in its version"; the three pin checks go
  (there is no pin); a new check: no pin file, no `bookworm` in any apt source.

- [x] Checks first, then the change; `./build_iso.sh --config-only` writes `LB_DISTRIBUTION="trixie"`. Commit.

## Task 4 – our own packages

- Rofi: `DEBIAN_VERSION` is Debian's current 1.7.5 (with its revision), `SUFFIX=+simpleos1`, patch 0003 with `source/modes/drun.c`. The
  build stops when Debian's source version is not `DEBIAN_VERSION` any more (#236), before it looks into its cache. Not "newer than ours":
  `+simpleos1` sorts above `+deb13u1`, a security update would never be noticed.
- fastfetch: `fastfetch` in `30-apps.list.chroot`, the download in `lb_config.sh` goes.
- `etc/dkms/broadcom-sta.conf` and its check go. Hook 07: `python3.13`, `*6` instead of `*5`, checked against the files in the image.

- [x] The rofi package builds in the container, all three patches are applied. Commit.

## Task 4b – dress rehearsal without an ISO

- A Debian 13 container without `sudo`: all package lists, our packages, `includes.chroot` and the hooks in the order of the build, kept as
  `localhost/simpleos-verify-trixie`. Package conflicts and broken hooks show up before the first ISO build, and tasks 5 to 8 are
  checked against Debian 13. The script is a throwaway.

- [x] Every hook runs through; the failures of the verify hook are listed under task 10. (2026-12-23: 1233 packages, no conflict. One
  hook of live-build itself, 5000-update-apt-file-cache, needs files only the real build has.)

What it found, all fixed: no `ca-certificates` (no HTTPS at all), menu icons that hook 11 could not make, GNOME Software without system
packages, and an installer that would have run Debian's own boot loader script, which needs the internet.

## Task 5 – update channel off until #106

- `simpleos.sources` ships with `Enabled: no` and a comment that names #106; hook 98 leaves that alone. When hook 98 itself switches the
  channel off (a build without a network), it marks the line, and `simpleos-post-install` switches on only a marked one (#233).
- `build_iso.sh` writes `channel=off`. `release.sh publish` refuses as long as the source is off in the tree, also with `--no-iso`: 2.0 as
  "latest" would be offered to every 1.x system.

- [x] Test (part 15): after `post-install` the shipped `Enabled: no` is still there; one marked by hook 98 is gone.
- [x] Implement, commit.

## Task 6 – drivers

Files: `simpleos-drivers`, `simpleos-system-setup` (`DRIVER_PACKAGES`), test 65, `po/`.

- `nvidia-tesla-470-driver` leaves both lists, and its 32-bit libraries leave the Steam installation. Kepler cards: no package, status
  "Open-source driver – Debian 13 has no NVIDIA driver for this card any more". Asked before Secure Boot: turning that off does not help them.
- RTX 50: the same rule as today with "Debian 13" in the texts.
- MediaTek Wi-Fi: `firmware-mediatek`; Ralink too – its files are in the same package in Debian 13.

- [x] Test first: a Kepler card (0x1184) recommends nothing, with Secure Boot on or off, and its text does not name Secure Boot. Implement, translate, commit.

## Task 7 – installer

- `qml6-module-qtquick`, `qml6-module-qtquick-window` in `50-installer.list.chroot`; `show.qml` loads with Qt 6 (`qml6` offscreen).
- `tools/calamares-l10n.sh` on `debian:trixie` with Qt 6's `lrelease`; the new `.qm` files and `CALAMARES_VERSION` 3.3.14.
- `finished.conf`, `users.conf`, `bootloader.conf`, `locale.conf`: every key checked against the module schemas of Calamares 3.3.14.

- `/usr/share/calamares/helpers/calamares-bootloader-config` is what the installer runs now, no longer `/usr/sbin/bootloader-config`: our
  script moves there. `trixie-backports`, which `sources-final` writes, goes again after the installation, the QML modules too.
- An account needs a password: `minLength: 1` (Calamares 3.3 ignores `nonempty`).

- [x] Check: every QML import of `show.qml` can be resolved in the image. Implement, commit.

## Task 8 – version 2.0

- [x] `tools/release.sh version 2.0`, "What's new" in three languages, `welcome*.html`, `copyright`. `tools/i18n.py check`: OK. Commit.

## Task 9 – first ISO

- [x] The maintainer runs `./build_iso.sh --test` on `trixie` (2026-12-27, commit 74dc16e, ISO 83db4138, 1.6 GB).
- [x] `tools/qemu-test.sh` with the test ISO, BIOS and UEFI: the desktop comes up (20 s, no failed service). That is the end of step 2.

## Task 10 – the verify hook green

On the container of task 4b no check fails any more (2026-12-27; `localectl` was the last one, the first item here).

- [x] Keyboard: `localectl set-x11-keymap` is "Access denied" in Debian 13 (its systemd only reads `/etc/default/keyboard`). A new layout
  reaches the account, not the login screen; the tool says so. Needs a command of its own in `simpleos-system-setup` (root, only
  layouts and variants XKB knows), used by `simpleos-keyboard-setup` instead of `localectl`. The login and lock screen take the layout
  from the file at every start (`greeter-screen`): udev keeps the one from the start of the computer.
- [x] Workarounds for Debian 12 to test again, and to drop where they are not needed:
  - [x] Hook 17 (gnome-keyring): **needed.** Without it the first sign-in has no usable login keyring in Debian 13 either.
  - [x] gammastep's `-m randr`: **needed**, Debian 13 has the same version.
  - [x] The account's `defaults.list` (`simpleos/defaults.py`): **gone**, neither GLib nor xdg-utils 1.2.1 goes by it.
  - [x] The `libreoffice` starter (dark icons, 7.4): **gone.** LibreOffice 25.2 picks the icons by itself and changes them while it runs;
    with the starter they vanished on a change of the look. Migration `user/210-libreoffice-icons` for accounts from 1.x.
- [x] Test data with APT output of Debian 12 (parts 01, 15, 25, 90): recorded again with APT 3.0.4. The lines Software Updates goes by are the
  same; new is a case with a missing key (Debian 13 checks signatures with `sqv`).
- [ ] The upgrade from 1.x (#52) has to remove what 2.0 no longer ships: `/etc/apt/preferences.d/simpleos-backports.pref`,
  `/etc/dkms/broadcom-sta.conf`, a Kepler card's `nvidia-tesla-470-driver`, `bookworm-backports` in the sources. Part of the upgrade tool
  (step 9 of the design), noted here so that it is not lost.
- [x] `tools/verify-local.sh --rebuild`, then part by part, one commit per cause. Two checks failed in the build, one cause: live-build keeps
  its own archive in `/packages` now. All 20 parts pass in the image of that build.
- [x] `./build_iso.sh` (without `--test`): `Simple OS verify: OK` (2026-12-28, commit 87e741a, ISO d8529e9d, 1.7 GB).

## Task 11 – the real programs

- [x] The list in step 3 of the design on a running system in a VM (2026-12-27): Software Updates (9 updates), restore points
  (made and restored with Timeshift 24, on an encrypted disk, while the block is held), night light, network (also without),
  the lock screen (all ways around it that 1.2.1 and 1.2.2.1 closed stay closed, also for a second account).
- [ ] The rest of that list needs hardware or a download: power settings (they start only with a battery), Bluetooth, sound with
  a real output, installing a Flatpak app (Flathub answers).
- [x] A new keyboard layout: it is there on the lock screen (Super+L) and, after signing out, on the login screen, without a restart
  (2026-12-27, VM installed from the first test ISO: German, a password with z and y).
- [x] Found with the first test ISO and corrected; **seen only with the next ISO** (two checks fail until then):
  - The installer's list of steps was black on black (Calamares 3.3 has other names for the colors).
  - "Restart anyway" was only refused: systemd 257 holds a block against everybody, `systemctl -i` asks for the password.
  - `hwclock` is a package of its own (`util-linux-extra`).
  - `install-debian` is `calamares-install-debian`; mount options moved to `mount.conf` (`noatime`).
- [x] The keyboard picture in the installer was empty, in 1.x too: `console-setup` is in the package list now (`ckbcomp`). It is
  also needed for the keyboard layout at the disk password (`setupcon`, `loadkeys`). Three checks need the next ISO.
- [x] LibreOffice in dark mode: light icons, also after a change of the look while it runs (VM, 2026-12-27).
- [x] Installations in a VM (2026-12-27, first test ISO): UEFI as it is; then with the corrections above put in by hand: BIOS,
  German, encrypted; Secure Boot without a network; next to another system (both start), with `noatime` in the new fstab.
- [x] Two empty password fields are refused.
- [x] **#277:** `/boot` is a partition of its own (1 GB), outside the encrypted part. The start screen asks for the disk password,
  with the layout chosen in the installer, as often as needed, once for the system and swap. Tried with a test image in VMs: BIOS +
  German, UEFI + Secure Boot, UEFI next to Windows. **Not solved for BIOS PCs whose disk is not
  new** (it has a partition table): Calamares 3.3.14 offers "replace a partition" there, also for free space, and crashes when it
  makes two partitions, so GRUB still asks, with the US keyboard. The cause is in Calamares: "replace" works in a second thread and
  changes the list "Bootloader location" while it is shown. "Erase", "alongside" and UEFI PCs do not have that problem.
- [x] Russian, Ukrainian and every other layout without Latin letters: English (US) comes first, Alt+Shift switches (decided
  2026-12-27). Tried in a VM: password window, lock screen, disk password after `update-initramfs -u`. The start screen shows no name
  next to the keyboard symbol then (Plymouth has no picture for "us,ru").
- [x] The text at the disk password: "Password for the encrypted disk", "Wrong password. Please try again.", in the system's language,
  asked until it is right (`disk-password-text`, `tries=0` in `crypttab`). Debian's scripts stay, only the texts in the copies in
  the start files change. Tried in a VM: installation in German, 5 wrong passwords, then the right one.
- [ ] Small: a keyboard that is connected while the login or lock screen is shown gets the installer's layout
  (`/etc/X11/xorg.conf.d/00-keyboard.conf`), not the one chosen later. From the code, not tried.
- [ ] Small: after a power cut right after the first sign-in the copies in `~/.local/state/simpleos/base` can be empty; `edition` then
  takes `tint2rc` and `xsettingsd.conf` for changed by the user and no longer updates them (seen on 1.2.4, same code: #284).
- [ ] Small: password windows for systemd's own actions are in English on a German system (seen: unlocking a session), although
  Debian has the German texts. Not compared with 1.x.
- [x] Code review of the port's code (2026-12-27, by its author; without the tests, gen_branding.py and the film): one finding,
  corrected – the helper refused layouts like `us:dvorak-intl`. That was only half of it: `simpleos-keyboard-setup` refused them
  too, corrected as well.
- [x] Stress test in VMs (2026-12-27), the machine switched off hard each time:
  - Fine: power cut while the start files are built, while a kernel is installed (Software Updates finishes it), while a restore
    point is made and while one is put back (again, then complete); `/boot` full and the disk full; memory full (only the greedy
    program ends); 1 GB of memory; processor and disk busy; 38 rounds of themes, windows and messages (no leak); 8 times locked and
    unlocked; 4 restarts; network gone 12 times; the year 2019 and 2038.
  - Corrected: with an empty `rc.xml` or `autostart` the desktop did not start any more (`config-rescue`). Files written just before
    the cut were empty in the VM; that these two are among them was made by hand, not seen.
  - Corrected, new with Debian 13: the screen locked and the lid closed right after – 50 s until the computer slept, 50 s black
    after waking up (systemd freezes the user sessions before our sleep hook).
  - Corrected: the crash of the installer above, found by installing again after a power cut in the middle of an installation.
  - Only real hardware can tell: sleeping itself – the VM's firmware does not wake up reliably.
- [x] Which of these errors does 1.2.4 have too (VM, 2026-12-27)? Issues, to be corrected on `next`: #282 (login screen keeps the
  installer's layout; not in 2.0), #283 (Russian and Ukrainian), #284 (empty settings files), #285 (keyboard picture), #286
  (`us:dvorak-intl`). Known before: #277. Not in 1.2.4: the crash of the installer (8 of 8 runs fine), the 50 s before sleep.
- [x] The next ISO (2026-12-28, 87e741a) in VMs: boot test BIOS and UEFI; German, encrypted, on an empty disk, UEFI and BIOS (`/boot`
  is a partition of its own on both, a password with z and y, no failed service, nothing of the installer left). What the first
  test ISO showed is corrected in it: list of steps, keyboard picture, `hwclock`.
- [x] Found with that ISO and corrected, tried in a VM with the corrections put in by hand; **in an ISO only with the next one**:
  - The disk password was asked for in English after a German installation: the installer runs in English and
    `disk-password-text` went by its language, not by the new system's.
  - So was the window "Simple OS is installed": Calamares 3.3 has unmounted the new system before, the language file is kept now.
  - The installer's "About" button was black on dark.
- [x] Full code review of everything changed since 1.2.4 (2026-12-28, without the film). Corrected, each with a test; **in an ISO only
  with the next one**:
  - After a change of the keyboard layout the question for the disk password kept the old one until the next kernel update, and
    refused the usual keys from then on. The initramfs is made anew right away (VM: the error, then the correction).
  - Switches and selected rows were blue in the live session and in an account that skipped the Setup Wizard (VM).
  - `config-rescue` brought `user-dirs.dirs` back with English names for German or French folders (VM).
  - `tests/release-publish.sh` covers all locks of `publish`; the test of three was missing.
  - The checks themselves: 17 errors put in on purpose, all 17 reported.
- [ ] Found on the way, in 1.2.4 too: #287 (Setup Wizard opened again: the preview keeps the old accent color).
- [ ] One more ISO, tried in VMs, then the ThinkPad E16.
