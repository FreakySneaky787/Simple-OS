# Simple OS 2.0 "Rigi" – the port to Debian 13

Status: **approved by the maintainer on 2026-12-23.** On 2026-12-29 steps 1 and 2 are done and step 3 is nearly done: one more
ISO and the test on the ThinkPad E16 are left ([work plan](PORT-DEBIAN-13-PLAN.md)). The text below is the design as approved.

This document says what 2.0 contains, in which order it is built, and in detail how the first three steps go (merge,
first build, everything works again). The later steps are listed with their order; each larger one gets its own short
design before it starts. Issues: #50–#53 (port), #106 (update channels), #107 (inventory), #221 and #225 (rebuilds).

## Why

Simple OS 1.x stands on Debian 12, which only gets long-term support until 30 June 2028. 2.0 moves to Debian 13 and
uses the move to replace mechanisms that have collected fix upon fix, so that 2.x starts on a base that can be
surveyed.

## Decided

- **By the maintainer, 2026-12-23: all rebuilds of #221 and #225 belong to 2.0.** This widens the scope written in
  `ROADMAP.md` on 2026-11-03 ("the new base and nothing that is not needed for it"); the roadmap is adjusted in step 1.
- By the maintainer, 2026-12-23: `next` stays frozen until 1.2.4 is released (planned for 2026-12-26). Until then the
  port happens only on `trixie`.
- From before: the Rigi look and the lifebuoy (#113), the simple partitioning page (#101), the guided upgrade tool (#52),
  Openbox on X11 for all of 2.0.x, every feature and fix of 1.x is in 2.0.

## Goals

- Everything Simple OS 1.2.4 can do works on Debian 13.
- The rebuilds of #221 and #225 are done, one at a time, each tested on its own.
- A 1.x system is never offered 2.0 as a normal update (#106) and gets there through the upgrade tool (#52).

## Not goals

- Wayland (#87) and the new features planned for 2.1 and later.
- New Control Center pages or new programs.

## What must not happen

- The base and a mechanism change in the same step, so that nobody can tell which one broke something.
- A check of the verify hook disappears because it was in the way. A check may be rewritten for Debian 13 or removed
  with a reason in the commit message.
- 1.x suffers: fixes for 1.2.x stay possible at any time.

## What we know (tested 2026-12-23 against Debian 13.8)

Tested in throwaway containers with the configuration of `next` (278e748). No ISO was built and no real session was
started.

| Area | Result |
|---|---|
| Package lists | everything resolves together; one name is gone: `libblockdev-crypto2` → `libblockdev-crypto3` |
| Kernel, firmware | 6.12 and the split firmware packages are in Debian 13 itself: no backports, no pins |
| Python 3.13 | all tools compile, all shared modules load (the camera module was not loaded: GStreamer was missing in the test container) |
| GTK 3, WebKit2 4.1 | present under the same names |
| picom 12.5 | starts with both of our configurations (software rendering); one outdated type prefix (`_GTK_FRAME_EXTENTS@:c`). OpenGL rendering is not tested |
| dunst 1.12 | starts; `offset` and `height` use the old notation and will stop working one day |
| tint2, rofi | start with our configuration |
| Rofi patches (#144, #192) | Debian 13 has **1.7.5** (not 1.7.8 as `build_rofi.sh` says); 0001 and 0002 apply, 0003 applies after the path change `source/dialogs/` → `source/modes/` |
| APT 3.0 | the summary and size lines, the "does not have a Release file" error and exit code 0 without a network read as before; the checks in `tests/verify/90-editions.sh` still have to confirm the rest |
| Calamares 3.3 | runs on Qt 6, but only the Qt 5 QML modules get installed: our slideshow needs `qml6-module-qtquick` and probably `qml6-module-qtquick-window` |
| NVIDIA | 550 instead of 535; **the 470 driver (Kepler) is gone**, also from backports |
| Broadcom `wl` | Debian's package has the 6.12 header fix: `etc/dkms/broadcom-sta.conf` is no longer needed |
| fastfetch | in Debian 13 (2.40.4) |
| `/etc/timezone` | not in a fresh Debian 13; we only read it as a fallback |

## Ways considered

1. **Only what Debian 13 forces; the rebuilds in 2.x.** Smallest 2.0 and the easiest to test, but the old workarounds are
   ported once and replaced later. The maintainer decided against it.
2. **Rebuild first, then change the base.** The rebuilds would have to be written and tested on Debian 12, and some of
   them again on Debian 13.
3. **Change the base first, then one rebuild after the other, all in 2.0.** Every rebuild starts from a Debian 13 system
   that works, so a new fault comes from the rebuild. **This is the plan**; the scope is the maintainer's, the order is
   a proposal.

## The order

| Step | What | Done when |
|---|---|---|
| 1 | Merge 1.2.4 into `trixie` | the verify hook passes on the old base as it does on `next` |
| 2 | First build on Debian 13 (#50) | a test ISO starts in a VM, BIOS and UEFI, up to the desktop |
| 3 | Make it work (#51) | `Simple OS verify: OK`, `qemu-test.sh` passes, an installation in each mode works |
| 4 | Installer, boot, drivers | #221 (7, 8, 9), #101, #236, the Calamares part of #225 |
| 5 | Files and packaging | the packaging part of #225, #221 (4), #253, #263 |
| 6 | Session | #221 (1, 6, 5, 3), and the lock screen (2) last |
| 7 | Smaller ISO | the size part of #225 |
| 8 | Rigi look and lifebuoy | #113, #138–#142, #230 |
| 9 | Update channels (#106), upgrade tool (#52), beta (#53) | see the issues |

Why this order:

- **Installer and boot (4) first,** because testers meet them first. The public preview ISO (#50) can come after this step.
- **Files (5) before the session (6):** the session helpers then get written once, in their new places.
- **The lock screen last in 6:** it builds on the session services and the power manager, and both security hotfixes of 1.2
  had to fix it. It gets its own design and its own security review.
- **The upgrade tool (9) last:** it has to know where every file ends up.
- #106 needs a 1.2.x update that reaches 1.x systems before 2.0 is published. That work happens on `next` and can start any
  time after 1.2.4.

## Step 1 – merge 1.2.4

- Work in a separate worktree, so `next` stays checked out and untouched.
- Merge `next` (1.2.4 release candidate) into `trixie`. After the release, `main` is merged as usual and only brings the
  release day's changes.
- 12 files conflict (trial merge): six documentation files, three translation files, and three tools
  (`simpleos-control-center`, `simpleos-progress`, `simpleos-welcome-wizard`) whose code 1.2.4 moved into modules. In the
  tools `next` wins, and the peach default is entered again in the module.
- `ROADMAP.md`: the scope of 2.0 and the phases say what is decided here.

## Step 2 – first build

- `Containerfile` and `tools/calamares-l10n.sh`: `debian:trixie`.
- `tools/lb_config.sh`: `--distribution trixie`, no backports, no pin file. `simpleos-backports.pref` is deleted.
- **The code name stands in one place** (`VERSION_CODENAME` in os-release). `build_iso.sh` (check of the package lists in the
  image) and the About page read it from there, so "says Debian 13, builds Debian 12" (#230) cannot happen again.
- Package lists: `libblockdev-crypto3`, the Qt 6 QML modules for the installer.
- Rofi: 1.7.5 with the three patches; the build stops when Debian has a newer version (#236).
- fastfetch: Debian's package instead of the download.
- `etc/dkms/broadcom-sta.conf` is dropped; the versioned names in hook 07 (`python3.11`, `*5`) are updated.
- Version 2.0 (`tools/release.sh version 2.0`). The package version carries the build time, so test systems get the
  published 2.0 later.
- **A test build that does not stop at a failed check.** Today one failed check of the verify hook ends the build, so there
  would be no ISO before step 3 is finished. A new option (`./build_iso.sh --test`) lists the failures and still writes an ISO,
  under another name (`Simple-OS-test.iso`) and marked in `output/repo/.build-state`; `release.sh` refuses it. The normal
  build stays as strict as it is.
- **The Simple OS update channel is off in every 2.0 build until #106 is solved.** `releases/latest` serves the 1.x package.
- The container images get their own names on `trixie` (`simple-os-builder`, `simpleos-verify`), so that a build here does not
  replace the ones used to check 1.2.4.
- The maintainer starts the ISO build (it needs `sudo`).

## Step 3 – make it work

- Go through the failures of the verify hook part by part (`tools/verify-local.sh` with the image of the test build, so not
  every fix needs a new ISO). A check that only describes Debian 12 (backports kernel, pins,
  NVIDIA 535) is rewritten for what 2.0 promises instead.
- Real programs instead of mocks once for each: Software Updates (APT 3.0), restore points (Timeshift 24), night light, power
  settings (xfce4-power-manager 4.20), Bluetooth, network, sound (PipeWire 1.4), Flatpak 1.16.
- Test, don't assume: is hook 17 (login keyring) still needed with gnome-keyring 48? Does the lock screen work with LightDM
  1.32 as it does today (all ways around it that were closed in 1.2.1 and 1.2.2.1)?
- Kepler cards: Hardware & Drivers says that Debian 13 has no driver for them and leaves the open one in place.
- Installations in a VM: BIOS, UEFI, UEFI with Secure Boot, UEFI with encryption, next to another system.
- A full code review comes before the first test on the ThinkPad E16.

## Risks

- **Time.** The rebuilds are the larger part of the work. 2.0 is planned for spring 2027; if it takes longer, 2.0 waits, as the
  roadmap already says.
- **Merging 1.x fixes gets harder** once step 5 moves files and step 6 replaces helpers. Fixes of 1.2.x may have to be made
  twice from then on.
- **Lock screen and boot path** can lock people out or let others in. Both are tested on real hardware, and we have one
  machine. Outside testers are needed for NVIDIA, AMD and Secure Boot.

## Left to whoever builds it

- How the verify hook's Debian 12 fixtures (recorded APT output) are renewed.
- Whether the first build keeps the new Qt modules at two or needs more; the installer's log shows it.
- The design of each rebuild in steps 4–7, written before it starts.
