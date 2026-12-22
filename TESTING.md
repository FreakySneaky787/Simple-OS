# Release tests

Tick these off before uploading a new edition (the boxes start empty for every release). Ideally record any bug you find right away with **Menu → Help → Report a
Problem** – that tests the tool at the same time.

## 0. Build

- [x] Once: `./tools/release.sh key` – creates the release signing key and puts the public key into the image.
      Back up `~/.local/share/simpleos-release/gnupg` (without it no further update can be signed). Done for 1.0.
- [ ] `./tools/release.sh version X.Y.Z` (1.0.3: done), changes committed **and pushed** – `publish` tags exactly this
      commit and refuses one that is not on GitHub.
- [ ] `./build_iso.sh` runs without errors. At the end the verify hook reports `Simple OS verify: OK` (in `build/build.log`).
- [ ] `output/` contains `Simple-OS.iso`, `Simple-OS.iso.sha256`, `Simple-OS.packages.txt` and `repo/`
      (`simpleos_<version>_all.deb`, `Packages`, `Release`). The version is the one in `usr/lib/os-release`
      (the build stops if os-release and the installer's branding name different versions); inside the package it
      carries the build time, `X.Y.Z+YYYYMMDDHHMMSS` (since 1.1, #102), so a system installed from an earlier test build
      of the same version is offered the published build.
- [ ] `cd output && sha256sum -c Simple-OS.iso.sha256` reports `Simple-OS.iso: OK`.
- [ ] `./tools/qemu-test.sh` (since 1.2, #124): BIOS and UEFI both PASS (`output/.qemu-test`); otherwise look at
      `output/qemu-test/<mode>.png` and `.serial`. `publish` refuses an ISO without it.
- [ ] `output/repo` also contains `rofi_1.7.3-0.1-simpleos2_amd64.deb` (#144, #192, `tools/build_rofi.sh`).
- [ ] `./tools/i18n.py check` reports OK (#43) – `publish` refuses missing translations.

## 1. In the VM (no extra hardware)

> QEMU's standard graphics (`-vga std`, bochs-drm) loses part of the picture when the screen blanks (screen saver/DPMS
> with "Lock" off, e.g. in the live session): after waking up the upper half stays black until a window changes. Not a
> Simple OS bug – with `-vga virtio` (or virt-manager's default) it does not happen (checked 2026-10-15). Test screen
> blanking with virtio graphics or on real hardware.

`./test_vm.sh` boots the ISO, `./test_installed_vm.sh` then boots the installed system, each in the same mode.

| Mode | Command | What to check |
|---|---|---|
| BIOS | `./test_vm.sh` | the boot menu shows Simple OS (no Debian helmet), installation, restart from the disk |
| UEFI + Secure Boot | `./test_vm.sh --secureboot` | as above, **and** after the installation in a terminal: `mokutil --sb-state` → `SecureBoot enabled` |
| UEFI + encryption | `./test_vm.sh --uefi` | tick "Encrypt system" in the installer. After the restart the system asks for the password and then starts normally |

- [ ] The installer's welcome page and slideshow show the new version ("Simple OS 1.0.3").

Last results: 1.0 is installed and in daily use on the ThinkPad E16 (UEFI).

## 2. On real hardware

- [ ] **ThinkPad E16 (UEFI):** install, then:
  - The firewall in Control Center → Password & Security is on.
  - Power mode offers three profiles.
  - Software Updates shows a BIOS update, if there is one.
  - Install updates: clicking the "Updates installed" notification does **not** restart right away but asks
    first ("Restart now" / "Later"). After the restart Software Updates does not offer the same updates again.
    If a BIOS update was included and it shows up again anyway, a notification says it was not applied.
    If there are problems, keep `~/.cache/simpleos-update.log`.
  - Wi-Fi: run a large download (e.g. a Flatpak). The rate must not keep dropping to a few kB/s. If it does:
    Menu → Help → Report a Problem; the "Network" section lists the driver, link rate and power saving mode
    (`Power save: off` expected).
  - Report a Problem creates a file on the desktop.
- [ ] **Secure Boot on** (enable it in the BIOS): the installed system still starts.
- [ ] **Dual boot with Windows:** choose "Install alongside" in the installer. Afterwards the GRUB menu shows Simple OS
      **and** Windows, and Windows still starts. Make a Windows backup first or use a computer where nothing can be lost.
- [ ] **NVIDIA computer:** Control Center → System & Updates → Hardware & Drivers suggests the driver. Install it with Secure Boot
      **off**, restart, then check that `glxinfo -B` shows "NVIDIA" as the renderer.
- [ ] **NVIDIA computer with Secure Boot on** (#248): Hardware & Drivers does **not** suggest the NVIDIA driver, the card
      says "the NVIDIA driver needs Secure Boot turned off", and the note explains how; "Install Recommended Drivers"
      leaves `nvidia-driver` out.
- [ ] **AMD computer:** graphics, Wi-Fi and sound work. Hardware & Drivers reports nothing missing.

## 3. Report a Problem

- [ ] Menu → Help → Report a Problem → "Create report" → enter the password.
- [ ] Open the file on the desktop and check that it does **not** contain:
  - your name, your user name, your computer name
  - your Wi-Fi name
  - your IP addresses
- [ ] The GitHub page for a new bug report opens (only once the repo is public).

## 4. Publish

1. Once (done for 1.0): a public repo **`simple-os`** under `FreakySneaky787` on GitHub. The name must match,
   because the installer and Report a Problem link to `github.com/FreakySneaky787/simple-os`.
2. `git push` – the commit the ISO was built from must be on GitHub.
3. `./tools/release.sh sign && ./tools/release.sh publish` – creates the release `v<version>` with the text of
   `RELEASE_NOTES.md`, the three ISO files and the update repository, checks it as a draft and only then makes it
   "latest" (needs `gh auth login`). From then on installed systems are offered this edition.
   `publish` refuses while the repo is private – installed systems download updates without a GitHub login.
4. On an installed system (VM): `sudo apt-get update` shows the Simple OS source without errors
   (`…/releases/latest/download ./ InRelease`), and `/etc/apt/sources.list.d/simpleos.sources` has no `Enabled: no`.

## 5. Update to a new edition (from the second release on)

- [ ] Before publishing the new version: a VM installed from the **previous** ISO. Change something by hand in
      `~/.config/openbox/rc.xml` (e.g. a comment).
- [ ] After `publish`: Software Updates lists "Simple OS <new version>" at the top → Install now → the notification
      says "Simple OS … is installed". `cat /etc/os-release` shows the new version.
- [ ] Sign out and back in: files you did not change follow the new edition, your change in `rc.xml` is still there
      (`~/.cache/simpleos-edition.log` lists "updated …" / "kept …"). New packages of the edition are installed.

## 6. What changed in 1.1.1

Before publishing (Sunday 2026-11-08), with the new ISO (#114: every release has one):

- [x] **Slow clicks (issue #104)** – the table of the issue, on the ThinkPad E16 with the **touchpad** (firm click) and
      a **mouse**: desktop right-click, window title bar right-click, held 0.1 / 0.3 / 0.6 / 1 s – the menu stays open
      every time; a quick click on an entry still runs it. VM (2026-11-03, `xdotool mousedown/sleep/mouseup`): desktop
      menu open at 0.1–1.3 s with `hideDelay` 1500, closed from 0.3 s with the old 200.
- [x] **Speaker icon (#104)** – left of the network display: a click (short and held) opens the sound menu, a click
      never mutes; scroll up/down = louder/quieter with the on-screen display; middle click = mute, the icon turns grey;
      volume keys and the sound menu change the icon at once; Bluetooth headphones connected → the icon follows the new
      output. Only one speaker icon (no volumeicon in the tray). VM: sound menu open after 0.1–1.5 s holds.
- [x] **Update 1.1 → 1.1.1** (VM installed from the 1.1 ISO, Software Updates): after signing out and in, one speaker
      icon, `grep hideDelay ~/.config/openbox/rc.xml` = 1500, no `volumeicon` in `~/.config/openbox/autostart`; an
      account with its own autostart line keeps it (migration 110). Taskbar settings (Large, top, network off) still
      apply and the right icon is in the right place.
- [x] **Display scale 150/200 % (#115):** a notification with buttons (e.g. an update notification → right-click or
      the context key) shows its menu in the same size as the other menus.
- [x] **Camera / Language & Region (#116):** a photo is saved as before; with `LANG=de_DE.utf8` written by hand in
      `/etc/default/locale`, changing only the formats works.
- [x] **Window buttons (#121):** minimize/maximize/close are clear shapes (line, square, two squares when maximized,
      ×), noticeably bigger than in 1.1 and easy to hit with the touchpad; close turns red under the pointer, the others
      get a dark background. Control Center → Display → Scale 125/150/200 %: the buttons and their images grow with it
      (no tiny 6-pixel images in a big title bar). Another accent color (Appearance): images stay. Update from 1.1 with
      150 % or another accent: right after signing in the new buttons (migration 130). Container 2026-11-05 (Xvfb,
      Openbox 3.6.1): buttons 18/22/26/34 px with 10/12/15/20 px images at 100/125/150/200 %. VM update 1.1 → 1.1.1
      with accent mauve and an old theme copy (themerc only): after the restart the copy has the images and the
      bevel, mauve kept (migration 130); hideDelay 1500, no volumeicon, What's new 1.1.1 shown, 0 failed units.
- [x] **Updates in plain words (#120):** during the update 1.1 → 1.1.1 the window says "Downloading updates (n of
      m)", "Installing updates (n of m)", "Finishing up" – never a line with "Unpacking", "Setting up" or version
      numbers, and the bar does not jump back. `~/.cache/simpleos-update.log` has a section "apt/dpkg output".
      Pull the network cable during the download: the notification still names the reason (internet).
      VM 2026-11-05 (1.1 → 1.1.1 from ISO a9576af0's repository, then a second update with re-versioned test packages
      so the NEW code runs): "Downloading updates (1 of 2)", "(2 of 2)", "Installing updates (2 of 2)" 69 % → 80 % →
      "Updates installed" 100 %, no apt line in the window; a failed download (404) and a broken package still named
      the reason in the notification (stderr), an interrupted run was repaired by the next one (`dpkg --audit` clean).
- [x] **Restore point (#119):** Backup → "Restore point before updates" on, no restore point yet, then the update:
      while Timeshift prepares, the bar glides (no "0%", no "???"), the line below says "Copying system files · n
      files" and counts up, the hint says "This can take 10–20 minutes"; after 3 minutes "Still working, this is
      normal". Once Timeshift reports a percentage the normal bar with "… left" takes over.
      VM 2026-11-05: 1.1's window still showed "0%" / "??? left"; with 1.1.1's code: "Measuring the system" →
      "Copying system files · 3,593 … 192,081 files" with the gliding bar and the hint, no "0%", no "???" (the VM's
      first restore point took ~20 s, the slow case was not reproduced).
- [x] **Store icons (#117):** Menu/search (Super): Software Center (grid), Software Store (shop front), GNOME Software
      (bag) – three different icons, in dark and light mode. Open the Software Store once (Bazaar installed): the menu
      and the search show no separate "Bazaar" entry; `~/.local/share/applications/io.github.kolunmi.Bazaar.desktop`
      has `NoDisplay=true`. Update from 1.1 with Bazaar already installed: the "Bazaar" entry is gone after signing in
      (migration 120). Live ISO VM 2026-11-05: three different icons in the search (Bazaar case not tested in a VM).
- [x] **Fresh install from the 1.1.1 ISO** (BIOS + UEFI) – the usual checks of sections 0–3.
      ThinkPad E16 Gen 3 2026-11-05 (ISO a9576af0, installed): slow clicks with the touchpad, speaker icon, window
      buttons and store icons – all OK (user). Fresh install, #115 (notification menu at 150/200 %) and #116 (camera,
      Language & Region) checked by the user 2026-11-07 – OK.

## 7. What changed in 1.1.2

Before publishing (Sunday 2026-11-15), with the new ISO (built 2026-11-11 from fe2ed48, sha256 e397b5f9…, verify hook clean):

- [x] **Menus (#137)** – start menu, search and the Wi-Fi/Sound/Power flyouts: the row under the mouse is highlighted
      in the accent color like the arrow-key row; typing selects the best match ("Sound" first in the start menu);
      "display settings" in the search opens Control Center → Display; the sound menu stays open for Volume up/down,
      Mute, Set volume… (Back) and an output switch; "Advanced Audio Settings" closes it. Another accent color and
      light mode: the highlight follows. VM 2026-11-11 (1.1.1 + new files): all OK.
- [ ] **Speed on the ThinkPad E16** – start menu → Sound/Wi-Fi flyout and a taskbar click open without a noticeable
      wait (with a real touchpad click; VM: ~0.1 s, start menu → flyout 60–80 ms).
- [x] **Screen lock after a video (#134)** – VM without a battery: video (or `gdbus call … Inhibit`), screen off after
      1 minute → locks once, stays locked without a second lock, unlock OK; `pgrep -a xss-lock` the same process as
      before the video. VM 2026-11-11 with the fix: OK.
- [x] **Do Not Disturb (#135)** – on, sign out/in and restart: still on, notifications held; off: they appear.
      VM 2026-11-11: OK.
- [x] **Sign out 3× (#130)** – `pgrep -fc 'panel'` stays at the numbers of one session, `pgrep -c pactl` does not grow.
      VM 2026-11-11 (ISO build, after the update): 3 sessions – 7 panel processes and 1 pactl each time.
- [ ] **Software Updates (#129, #131)** – with a restore point first and a Flatpak app update: no old description
      under the new heading, "Update n of m" without "Installing updates" twice, no table header or "Info:" lines.
- [x] **Update 1.1.1 → 1.1.2** (VM installed from the 1.1.1 ISO, Software Updates): menus highlighted in the account's
      own accent (migration 140), What's new 1.1.2, `VERSION_ID` 1.1.2, 0 failed units.
      VM 2026-11-11 (local repo of the ISO build): offered "Simple OS 1.1.2" + 3 Debian updates, helper exit 0, What's
      new 1.1.2 after signing in, migration 140 done, `dpkg --audit` clean, 0 failed units. (This update itself still
      runs with 1.1.1's progress window – #129/#131 show from the next update on.)
- [ ] **Fresh install from the 1.1.2 ISO** (BIOS + UEFI) – sections 0–3; afterwards `/etc/sudoers.d/simple-nopasswd`,
      `/etc/polkit-1/rules.d/49-simpleos-live.rules` and `/etc/lightdm/lightdm.conf.d/01_autologin.conf` are gone (#136).
      UEFI VM 2026-11-11, account named **simple**: no autologin (login screen), `sudo -n` and polkit ask for the
      password, only `10-installer` in sudoers.d, only the update-refresh polkit rule, 0 failed units, Setup Wizard
      starts. **Still open: BIOS.**

## 8. What changed in 1.2

- [x] **German** (#43): install in German (or Control Center → Language & Region → Deutsch, sign out and in). Control
      Center, Setup Wizard, Software Center, search, taskbar menus (Wi-Fi, sound, power …), notifications, password
      prompts, the desktop right-click menu, start menu names, Welcome page, What's New and the shortcut list are German;
      nothing English is left over. Back to English: everything English again.
      VM 2026-11-21/23 (German BIOS install, i12b) and the E16 (German, 2026-11-26).
- [x] **French** (1.2): the same with Français – no English left over, no text cut off (French is longer), the Welcome
      page, Windows help page and What's New in French, file manager right-click actions in French.
      VM 2026-11-23: desktop, menus, help, password prompt, a user created in French; native-speaker check still
      welcome.
- [x] **Users** (#68): add a Standard user and an Administrator, sign in as the new user (desktop, wizard, no keyring
      prompt), their picture on the login screen, "Switch user" in the power menu, automatic sign-in on/off (also after
      an installation with "Log in automatically"), change your own password (keyring still opens), delete a user with
      and without files. The last administrator can't be demoted or deleted.
      VM 2026-11-21/24 (standard user created/deleted, Switch user); E16 2026-11-26 (#163).
- [x] **Windows programs** (#85): double-click a downloaded `.exe` (e.g. the Notepad++ installer) → the SOS Bridge
      window → Install → progress → "Preparing SOS Bridge" (first time, ~1 min) → the installer opens by itself, no
      Bottles window. After installing: the program is in the menu (search its name) and starts from there. Second
      double-click: opens within seconds. `SteamSetup.exe` → "Steam has its own version for Simple OS" → Software
      Center opens with Gaming Support; "Run the Windows version anyway" still works. `MediaCreationTool*.exe` →
      "made for Windows itself". Right-click "Run with SOS Bridge"; Menu → Help → Windows Programs (also in
      German).
      VM 2026-11-24: 21 programs (#153, docs/SOS-BRIDGE-APPS.md); E16 2026-11-26.
- [x] **Setup Wizard → Extras** (#126): all three off; turning on SOS Bridge + Developer Tools installs both with one
      password and one progress bar; offline the switches are off with a hint; Gaming Support installs `steam-devices`.
      VM 2026-11-21 (UEFI + BIOS installs).
- [x] **AppArmor** (#48): `sudo aa-status` shows the profiles enforced, `journalctl -k | grep DENIED` stays quiet while
      printing (a test page), LibreOffice, Firefox, Chromium and a Flatpak app run.
      VM 2026-11-24: 15 profiles enforced, no DENIED; again after the update on 2026-11-28.
- [x] **Search on real hardware** (#144, ThinkPad E16): pointer resting in the middle of the screen, Super, type
      "display settings", Enter → the Display page (3–4 tries); moving the mouse still highlights rows.
      ThinkPad E16 2026-11-26 (release ISO ef14ad77); VM after the update 2026-11-28.
- [x] **Updating from 1.1.2** through Software Updates: AppArmor, accountsservice and the new rofi are installed, the
      menu becomes German after signing in again on a German system, What's New shows 1.2.
      VM 2026-11-28 from the real GitHub release: fresh 1.1.2 install (ISO e397b5f9, UEFI) → the automatic check
      notified "24 updates" → Install now → password → "Simple OS 1.2 is installed"; after a restart What's New
      1.2, simpleos 1.2+20261125211355, rofi +simpleos1, apparmor (15 profiles enforced) + accountsservice, user
      migrations 150/160, /home/aaron gone, 0 failed units, `dpkg --audit` clean, nothing upgradable, search
      "display settings" → Display page. Also 2026-11-24 with RC a37be5c5 (local repo).

## 9. What changed in 1.2.1 (security hotfix)

- [x] **Lock screen** (Xorg `DontVTSwitch`): lock with Super+L, then Ctrl+Alt+F7 and Ctrl+Alt+F1 → nothing happens,
      the lock screen stays; the password unlocks. "Switch user" → the login screen; Ctrl+Alt+F7 does not lead back to
      the first account; signing in again as it needs the password. Also after the idle lock and after sleep.
      `grep DontVTSwitch /var/log/Xorg.*.log` lists the option for every X server.
      VM 2026-11-28 after the update (German, ISO 5db4d018): lock → Ctrl+Alt+F7 and F1 stay on the lock screen (tty8),
      a wrong password is refused, the right one unlocks; "Switch user" → Ctrl+Alt+F7 stays on the login screen;
      Xorg.0.log has the option. Idle lock/sleep use the same `dm-tool lock` path (VM test of the fix 2026-11-28).
- [x] **Update from 1.2** through Software Updates: "Simple OS 1.2.1 is installed" with the restart offer
      (migration 130); after the restart the lock screen test above passes, What's New shows 1.2.1.
      VM 2026-11-28 (1.2 install, local repo of the 1.2.1 build): "7 updates" → Install now → password → "Simple OS
      1.2.1 is installed … restart"; reboot-required.pkgs = simpleos (migration 130); after the restart 1.2.1, What's
      New 1.2.1 in German, 0 failed units. qemu-test BIOS + UEFI PASS.
- [x] **Debian updates without the Simple OS server** (German system): with `simpleos.sources` pointing to an
      address that does not answer, Software Updates still installs Debian updates (log: "Simple OS updates could
      not be checked … Debian updates go on").
      VM 2026-11-28, German: a Simple OS source with Release but no Packages (404) – apt prints a second German "E:"
      line without the address, which stopped 1.2's helper; 1.2.1: "Debian updates go on", exit 0. (An unreachable
      server is only a warning for apt and never stopped anything.)

## 10. What changed in 1.2.2

- [ ] **Code review fixes** (#169–#175): light/dark switch with an open file manager (check boxes keep their look),
      calculator "round(1.125,2)" / "max(1,5; 2)" in German, a camera photo after the update lands in the old folder,
      delete an account right after it signed out, the taskbar menus fully German/French.
- [ ] **Standard user checks for updates** (#178): sign in as a standard user, open Software Updates → no password
      dialog for checking; "Install now" asks for an administrator's password.
- [ ] **Software Updates is honest** (#177): a Flatpak update that fails (e.g. network cut during the app step) still
      ends with the restart offer after a kernel update; the "could not be updated" note for apps appears.
- [x] **Update from 1.2.1** through Software Updates: What's New shows 1.2.2, 0 failed units.
      VM 2026-12-07 (1.2 install → 1.2.1 from GitHub → local repo of the 1.2.2 build, German): "25 updates" → Install
      now → password → "Simple OS 1.2.2 ist installiert. Melde dich ab und wieder an …"; after a restart 1.2.2, What's
      New 1.2.2 in German, 0 failed units, no errors in the journal. qemu-test BIOS + UEFI PASS.
      After the release (2026-12-10) again through the real GitHub chain: 1.2 install → v1.2.1 repo → back to
      "latest" → notification "5 updates: Simple OS 1.2.2, bottles …" → Install now → password → "Simple OS 1.2.2 ist
      installiert"; Restart from the power menu = real reboot (#167), What's New 1.2.2, 0 failed units.
- [ ] **Calm restart** (#167) on the ThinkPad E16 with "lock when the screen turns off" ON (the default): power menu,
      Control Center and search → Restart / Shut down: the screen goes dark and the computer restarts – it must
      not end at the lock screen. The update test found exactly that (xset "force off" started the screensaver,
      xss-lock locked, the lock screen counts as a second session, logind wanted a password); fixed, VM: restart OK,
      refused restart (another user's inhibitor) → screen back, password dialog visible, xss-lock running again.
      Also look: after a refused restart, is the desktop fully drawn again? (In QEMU the top of the desktop stays
      black after any DPMS off/on – also without restarting; real panels should keep their picture.)

## 11. What changed in 1.2.2.1 (security hotfix)

- [x] **Sleep hook writes as the user** (GHSA-579f-4xx5-rmmj): as a signed-in account,
      `ln -s /etc/simpleos-test $XDG_RUNTIME_DIR/simpleos-lock`, `pkill -x xss-lock`, then sleep (or
      `sudo env -i /usr/lib/systemd/system-sleep/simpleos-lock pre suspend`) → `/etc/simpleos-test` does not exist,
      `$XDG_RUNTIME_DIR/simpleos-lock` is now a normal file of that account, the screen is locked.
      VM 2026-12-17 on 1.2.2 (u1221 overlay): before the fix a real `systemctl suspend` created `/etc/simpleos-pwned`
      owned by the account (writable without sudo); with the fixed hook nothing outside the folder changes.
- [x] **No SysRq keyboard control** (GHSA-h8vj-xf6h-2h2j): `sysctl kernel.sysrq` = 176 (right after the update, no
      restart); at the lock screen Alt+SysRq+R, then Alt+F7 / Ctrl+Alt+F7 / Alt+Left → the lock screen stays,
      `dmesg` says "This sysrq operation is disabled".
      VM 2026-12-17: before the fix the same keys showed the unlocked desktop and typing in its terminal worked.
- [x] **No switch to another session** (GHSA-h8vj-xf6h-2h2j): a second account (standard user) signs in with
      "Switch user" and runs `loginctl activate <id of the first account's session>` → "Access denied"; also
      `busctl call org.freedesktop.login1 /org/freedesktop/login1/seat/seat0 org.freedesktop.login1.Seat SwitchTo u 7`
      → "Access denied"; `dm-tool switch-to-user <first account>` → the login screen asks for its password. Locking,
      unlocking and "Switch user" back and forth still work.
      VM 2026-12-17: before the fix `loginctl activate 1` from sam's session showed alex's (administrator) desktop.
- [x] **Update from 1.2.2** through Software Updates: "Simple OS 1.2.2.1 is installed" without a restart request,
      `kernel.sysrq` = 176 at once, `/etc/polkit-1/rules.d/50-simpleos-no-session-switch.rules` there (folder still
      0700 polkitd), What's New shows 1.2.2.1; the three tests above pass without restarting.
      VM 2026-12-17 (fresh overlay on the 1.2.2 system, local repo of ISO 57de77e5): "15 updates: Simple OS 1.2.2.1,
      login, bluez, passwd …" → Install now → password → simpleos 1.2.2.1+20261217172708, VERSION_ID 1.2.2.1,
      migration 140-lock-sysrq done, kernel.sysrq 176, no reboot-required, rule there (rules.d 0700 polkitd),
      0 failed units, `dpkg --audit` clean, nothing upgradable. Without a restart: `pkcheck` chvt "Not authorized",
      hook as root leaves the symlink target alone, Alt+SysRq+R/Alt+F7 stays on the lock screen.
      qemu-test BIOS + UEFI PASS (ISO 57de77e5, commit 5f5d401, verify OK).
- [x] **Fresh install** (UEFI, erase disk): the installer says "Simple OS 1.2.2.1", first sign-in shows the setup
      with "Simple OS v1.2.2.1"; `kernel.sysrq` 176, both polkit rules there (rules.d 0700 polkitd), migration 140
      recorded, 0 failed units, `dpkg --audit` clean; the three attack tests above blocked, Alt+SysRq+R/Alt+F7 stays
      on the lock screen, the password unlocks. VM 2026-12-17, ISO 57de77e5.
- [x] **Update from 1.2** (two versions back) through Software Updates: "61 updates: Simple OS 1.2.2.1 …" →
      simpleos 1.2.2.1, restart asked (libc6/dbus, as expected), after it 0 failed units, sysrq 176, Xorg
      DontVTSwitch (1.2.1) on, What's New (German) shows 1.2.2.1 on top. VM 2026-12-17.
- [x] **Update 1.2.2.1 → 1.2.3** (test package from `next` with the merged fix, 1.2.3+20261217181332), on the
      updated-from-1.2 system (German) and on the fresh install (English): "2 updates: Simple OS 1.2.3, rofi" →
      no restart request, hooks incl. 18_session_switch re-run ok, sysrq 176, `pkcheck` chvt "Not authorized",
      hook as root leaves the symlink target alone (marker 0600 owned by the user), a FIFO marker does not hold up
      sleeping, the second hook run within 4 s sees "already locked"; after a restart 0 failed units, What's New
      lists 1.2.3, then 1.2.2.1, then 1.2.2. VM 2026-12-17.
- [x] **After the release: update 1.2.2 → 1.2.2.1 from GitHub** (the published release, not the local repo), fresh
      overlay on the 1.2.2 system (German): Software Updates offers "15 updates: Simple OS 1.2.2.1, login, bluez,
      passwd …" → Install now → password → simpleos 1.2.2.1+20261217172708, sleep hook with `as_owner`/`setpriv`,
      sysrq 176, `50-simpleos-no-session-switch.rules` there, `Seat.SwitchTo` as the user "Access denied", migration
      140-lock-sysrq done, `dpkg --audit` clean, 0 failed units. VM 2026-12-17 evening.
- [ ] **ThinkPad E16:** lid closed and opened (real sleep) → locked once, the password unlocks (#96 not back).

## 12. What changed in 1.2.3 (cleanup release)

**Release ISO f93162d6** (built 2026-12-19 from 88bcf4f, after the second code review of 2026-12-18 (#264) and the new
"What's new"; verify hook OK, `dirty=0`, `channel=on`); qemu-test BIOS + UEFI PASS (desktop "Simple OS 1.2.3" after
8/7 s). VM tests 2026-12-19 on a fresh overlay of the 1.2.2 system (German, alex):
- [x] **Update 1.2.2 → 1.2.2.1 → 1.2.3:** 1.2.2.1 from GitHub ("latest", simpleos 1.2.2.1+20261217172708), restart,
      then the local repo of this build: Software Updates "2 Updates verfügbar: Simple OS 1.2.3, rofi" → Jetzt
      installieren → password → "Simple OS 1.2.3 ist installiert …"; simpleos 1.2.3+20261219110009, rofi +simpleos2,
      `dpkg --audit` clean. After a restart "Neuigkeiten in Simple OS" shows only 1.2.3 ("Behoben in 1.2.3" …).
- [x] **A third-party source that is never reached** (2378daa): `repo.dead-host.invalid` added → "package source not
      reached: … not a Debian or Simple OS source, the other updates go on", Software Updates "Dein System ist
      aktuell."; network cut with the same source (lists made old) → "Updates konnten gerade nicht geprüft werden –
      bist du mit dem Internet verbunden?" as before.
- [x] **Wi-Fi without a password that fails** (e536baf, simulated Wi-Fi: mac80211_hwsim + hostapd with a MAC filter
      that refuses everyone): `connect_wifi` → "Das hat nicht geklappt. Geh näher an deinen Router …" after 26 s, no
      profile left; Setup Wizard (wired link unmanaged) shows that message and "Verbinden" works again (before: stayed
      on "Verbinde …"); Control Center → WLAN shows it in a dialog; no traceback in either log.
- [x] **Wi-Fi menu while connected** (b876330): WPA network `Lab\Net` with DHCP → connected; disconnected and
      `connect_wifi` without a password uses the saved profile ("Mit Lab\Net verbunden. Du bist online."); the
      taskbar menu shows "Verbunden: Lab\Net" and "Erneut suchen".
- [x] **Sleep lock** (#247, 367e793), fake suspend: with xss-lock one lock, one greeter, no marker; xss-lock stopped
      and the first Lock refused → "locking now" → locked once; every Lock before sleep refused → "sleeping anyway,
      locking again after waking up" → "woke up after a lock that did not happen (refused)" → locked, lock screen on
      screen, no marker left. Unlocked with the password each time.
- [x] **Browser Selector feed** (c714bab): `flathub-install --run net.mullvad.MullvadBrowser --no-window >> feed`
      after "STEP: first" → rc 0, "Installation complete.", 51 PROGRESS lines, the first line still there.
- [ ] **ThinkPad E16:** lid closed and opened (real sleep) → locked once, the password unlocks (#96, #247).

Earlier on ISO 61fd3b05 (2026-12-18, b5c8ce7 – before the second review), same 1.2.2 system (German, alex + sam):
- [x] **Update 1.2.2 → 1.2.2.1 → 1.2.3:** 1.2.2.1 from GitHub ("latest"), restart, then the local repo of this build:
      Software Updates "2 Updates verfügbar: Simple OS 1.2.3, rofi" → Install now → password → "Simple OS 1.2.3 ist
      installiert. Melde dich ab und wieder an …"; simpleos 1.2.3+20261218155416, rofi +simpleos2, `dpkg --audit`
      clean; after a restart 0 failed units, the edition log updated `~/.config/openbox/autostart`.
- [x] **Sleep lock is tried again** (#247), fake suspend (systemd-suspend runs the sleep hooks pre/5 s/post), counted in
      lightdm.log: with xss-lock (default) one lock, one greeter, no marker; xss-lock stopped and LightDM refusing the
      first Lock (busctl wrapper) → asked again, locked once; refusing every Lock before sleep → "sleeping anyway,
      locking again after waking up", marker `refused`, locked right after waking (lock screen on screen).
- [x] **Software Updates and broken sources** (#226, #227): an extra `buster-backports` source → "package source
      skipped, it fails for good", "Dein System ist aktuell", `--upgrade` exit 0; network cut → "Updates konnten gerade
      nicht geprüft werden – bist du mit dem Internet verbunden?", no time stamp; network back → checks at once.
- [x] **Software Updates result** (#218): a pending update (tzdata) → password cancelled → "Kein Passwort eingegeben –
      nichts wurde geändert."; installed → "Dein System ist aktuell." (as before the split).
- [x] **Users → Change…** (#242): Sam's full name changed and saved (password asked, `/etc/passwd` and the list show
      it); account type Standard → Administrator puts sam into `sudo`.
- [x] **SOS Bridge** (#208, #190): `--status`, `--decide` (kernel → not-windows, .exe → open); an .exe double-click →
      "test.exe wird gestartet …", started in Bottles.
- [x] **Apps launcher** (#192): "Dateien" finds Thunar-Dateiverwaltung; Enter on text without a match opens the search
      with that text (no "Failed to execute").

## 13. What changed in 1.2.4 (cleanup release, part 2)

Test ISO of 2026-12-22 from `60d4614` (SHA-256 `9cd12fb3…`): `tools/qemu-test.sh` passed with BIOS and UEFI, installed
once with BIOS (English) and once with UEFI + encryption (German). The points without a tick need real hardware:
- [x] (2026-12-22 VM, updated from 1.2.3) **Shutdown with a program that does not stop** (#266): as the user, `systemd-run --user --scope sh -c 'trap "" TERM;
      sleep 1000' &`, then Shut down from the power menu → the computer is off within about 15 s (before: 90 s).
      `systemctl --user show -p DefaultTimeoutStopUSec` → `10s`.
- [x] (2026-12-22 VM, updated from 1.2.3) **Names with "&" in notifications** (#246): a USB stick labelled `A&B` (`mkfs.vfat -n 'A&B'`), plugged in →
      "“A&B” is ready" and later "can now be removed safely" show the name, no literal `<b>`; a screenshot saved into a
      folder named `R&D` shows the path.
- [x] (2026-12-22 VM, updated from 1.2.3) **Search with unusual file names** (#245): `touch "$(printf 'M\374nchen.txt')"` in ~/Downloads, Super+Space,
      "nchen" + Enter → the row "M�nchen.txt — ~/Downloads", Enter opens it (Mousepad; not a .zip: File Roller itself
      refuses such names); "R&D" + Enter → "Nothing found
      for “R&D” …" in the line above the list; `~/.cache` has no traceback from simpleos-search.
- [ ] **NVIDIA + Secure Boot** (#248): see section 2.
- [x] (2026-12-22 VM, updated from 1.2.3) **Shut down while updating** (#249): Software Updates → Install now, then the power menu → Shut down → "Simple OS
      is installing updates or software" with "Keep working" (nothing happens) and "Shut down anyway" (asks for the
      administrator password, then shuts down). `systemd-inhibit --list` shows "Simple OS … shutdown:sleep:handle-lid-switch
      … block" while it runs and not after. The same while a restore point is created (Control
      Center → Restore points).
- [x] (2026-12-22, ThinkPad E16, ISO `f756d5a5`) **Lid closed while updating** (#249): the computer stays on until the update is done.
- [x] (2026-12-22 VM, updated from 1.2.3) **Setup Wizard again** (#250): with Chromium as the default and Firefox installed, open the wizard from the menu,
      change only the accent color, Finish → Firefox stays (`dpkg -l firefox-esr`). Choose Firefox → Chromium in a new run
      → "Remove Firefox ESR?"; No keeps it, Yes removes it after Chromium is there.
- [x] (2026-12-22 VM, updated from 1.2.3) **Wizard window closed during the install** (#250): Extras → Developer Tools, Finish, password, then `pkill -f
      simpleos-welcome-wizard` → the install still finishes (`/var/log/apt/history.log`, `flatpak list` has VSCodium).
- [x] (2026-12-22 VM, mac80211_hwsim + hostapd on 2.4 GHz) **Wrong Wi-Fi password, then Next** (#250): the error shows; Next goes to the next page instead of trying again.
- [x] (2026-12-22 VM, updated from 1.2.3) **Software Center → Gaming Support** (#250): "Install Gaming Support?" with the Steam license line first.
- [x] (2026-12-22 VM, updated from 1.2.3) **Small things** (#265): in a VM the Sound menu (Super+A) shows "Dummy Output", not "1"; Do Not Disturb on →
      Control Center → Display → another scale → `dunstctl is-paused` says true; Super+V shows the German header on a
      German system; Wi-Fi off → Software Updates → "Install now" says it could not check, not "up to date"; if it
      installed something from a source it could reach: "… not every update source could be reached".
- [x] (2026-12-22 VM, updated from 1.2.3) **SOS Bridge with ":" in the folder** (#244): copy an installer to `~/Downloads/Game: Deluxe/`, double-click →
      it starts (before: Bottles saw nothing). `flatpak info --show-permissions com.usebottles.bottles` unchanged.
- [x] (2026-12-22 VM, mac80211_hwsim + hostapd on 2.4 GHz) **Wi-Fi band** (#243): Control Center → Wi-Fi → "5 GHz only" at a 2.4 GHz-only router (or hostapd on 2.4 GHz) →
      "This network did not connect with that Wi-Fi band …", online again, the chooser shows "Automatic".
- [x] (2026-12-22 VM, live from the test ISO) **Power menu in German during the installer** (Live session, Calamares running): the second line of "Der
      Installer arbeitet noch" is German.
- [x] (2026-12-22 VM, updated from 1.2.3) **Display page** (#211): Control Center → Display with one and with two screens – the names ("Built-in
      display", "HDMI 1"), resolutions and refresh rates as in Super+P; Apply a resolution → Revert and Keep; with two
      screens Extend left, Duplicate, Only …; after Keep, sign out and in – the setting is back, and
      both screens show the wallpaper, the icons only on the first (also after another wallpaper and after replugging).
- [x] (2026-12-22 VM, updated from 1.2.3) **SOS Bridge menu entries** (#261): install a program with a start menu shortcut (7-Zip, Notepad++) – its menu
      entry appears when the installer closes, and within 15 seconds when a program it started is still open; uninstalling it
      removes the entry.
- [x] (2026-12-22 VM, updated from 1.2.3) **SOS Bridge shortcuts and windows** (#261 part 2): install VLC, LibreOffice (Windows) and ShareX in SOS Bridge –
      the menu has the programs (VLC, LibreOffice Writer/Calc/…, ShareX) but no uninstaller, help, web link, "reset
      preferences" or "Safe mode" entry, also on a German system; open a GIMP Windows installer and a Media Creation
      Tool .exe – both windows look as before (title, text, buttons, width).
- [x] (2026-12-22 VM, updated from 1.2.3) **Task Manager** (#217): open it, "All users" on – the list and CPU column update every 2 s; minimize it for a
      minute and bring it back – the list is up to date at once; start Firefox from a terminal – it shows as
      "firefox-esr", not "sh"; end a task.
- [x] (2026-12-22 VM, updated from 1.2.3) **Search in French** (#217): Super+Space on a French system, "affichage" → "Réglages d’affichage" opens
      Control Center → Display; "clavier" → the keyboard page.
- [x] (2026-12-22 VM, updated from 1.2.3) **Wizard accent clicks** (#202): Setup Wizard → Appearance, click through all accents and light/dark quickly –
      the window reacts at once, the check boxes and switches follow within a second, and end in the last choice.
- [x] (2026-12-22 VM, updated from 1.2.3; link opened with `gio open`) **Default browser, three ways** (#207): set Chromium in the Setup Wizard, Firefox in Control Center → Default
      Apps, Chromium again with the Browser Selector (Super menu) – after each, a link from Thunderbird/a PDF opens in
      the chosen browser, and Control Center → Default Apps shows it. Each accent in light and dark: taskbar, menus,
      wizard, progress window, Rofi.
- [x] (2026-12-22 VM: 20 s of the window cost 85–112 CPU ticks, 132–137 with 1.2.3; Xorg 62–72, before 113–121) **Progress window** (#217): Software Updates → Install now (or a Flatpak app): the circle turns smoothly, the
      bar glides, texts and "noch 3 min" (German) update; `top` shows simpleos-progress well below its CPU use in 1.2.3
      (compare with the same update on 1.2.3, or by its CPU time in `ps -o time`). Hover over × and move away: drawn
      right. Light and dark mode.
- [x] (2026-12-22 VM: update, restore point, German → French → German) **German root helpers** (#260): on a German system Software Updates → Install now, a Flatpak app from the
      Software Center, Control Center → Restore points → Create: the progress window shows percentages and German
      steps ("Pakete werden heruntergeladen" …), and a failure ("no internet") is a German sentence. Control Center →
      Language → Français: the progress window is French.
- [x] (2026-12-22 VM: live and installed, BIOS and UEFI, encrypted; the password prompt opened by hand, because GRUB
      asks for the password; a short grey screen before the live desktop is in 1.2.3 too) **Boot splash** (#224, #223): BIOS and UEFI, live and installed: our colors and logo, no Debian swirl, no flash of
      another color; with an encrypted disk the password prompt has readable text. `plymouth-set-default-theme` says
      `simpleos`; `lsinitramfs /initrd.img | grep themes/simpleos` lists the pictures; `dpkg -V plymouth-themes` is empty.
      `apt-get install --reinstall plymouth-themes` → still our colors.
- [x] (2026-12-22 VM, UEFI, German; package built from `5b6bbcf`, installed through Software Updates) **Update 1.2.3 → 1.2.4** on an installed 1.2.3: `dpkg --audit` empty, no failed unit, `plymouth-set-default-theme`
      says `simpleos` and the next start shows it; the menu has no "Install Simple OS"; a theme you had chosen yourself
      (`plymouth-set-default-theme solar` before the update) stays.
- [x] (2026-12-22 VM) **Menus with long texts** (found in this test): in German and French, Report a Problem, the power menu during an
      update and Backups → a restore point → Restore show all rows, no text over a row; also at 150 %.
- [x] (2026-12-22, ThinkPad E16, ISO `f756d5a5`) **Sound output and Bluetooth in Control Center** (#268): choose another output (it changes and stays), Connect a
      paired device. Without a Bluetooth adapter the taskbar icon and the page say so at once. (2026-12-22 VM: the output
      and "no adapter" passed; connecting a device: E16.)
- [x] (2026-12-22 VM, updated from 1.2.3) **Setup Wizard with a Flatpak app** (#269): the password is asked, the progress window follows, no traceback in
      `~/.xsession-errors`; without internet the error names the connection.
- [x] (2026-12-22 VM, updated from 1.2.3) **SOS Bridge entries** (#270): install a JDK, VLC and 7-Zip → each program once, no uninstaller; a program in a
      folder with a version (`jdk-17.0.12+7`) starts.
- [x] (2026-12-22 VM with simulated sleep, and ThinkPad E16 with real sleep) **Sleep while updating** (#271): power menu → Sleep during an update → "Sleep anyway" → administrator password →
      the computer sleeps and is **locked** when it wakes up.
- [x] (2026-12-22 VM, updated from 1.2.3) **Two screens, one unplugged** (#274): Keep a layout with two screens, unplug one, sign in → the other one shows
      the desktop with its saved resolution; plug it in again → both as saved.
- [x] (2026-12-22 VM, updated from 1.2.3) **LibreOffice in dark mode** (#194): Writer's bold, italic and alignment buttons are visible; switch to light mode,
      start Writer again → dark icons on light. An icon set chosen in Tools → Options → View stays.
- [x] (2026-12-22 VM, files of `4deb7e8` in an installed 1.2.4) **Second review and stress tests**: sign in with a completely full disk → the desktop comes, after making
      room the next sign-in is normal; a monitor plugged in and out while locked; a half-installed package is offered as
      "Repair the software installation"; a hotspot's login page does not count as "up to date"; the network cut during
      an installation and two update runs at once leave no broken package; two accounts signed in, each with its own
      screens; 20 × USB stick in and out; 168 random clicks in Control Center without an error.
- [x] (2026-12-22 VM, ISO `f756d5a5` from `eb9b0d7`) **Final ISO**: `sha256sum -c`, `tools/qemu-test.sh` BIOS + UEFI; installed with BIOS
      (English) and with UEFI + encryption (German): no failed unit, `dpkg --audit` empty, boot splash theme `simpleos`; on the
      installed systems a monitor in and out while locked, signing in with a full disk, an encrypted USB stick opened
      with its password, "End task" without load afterwards, Bitwarden installed and removed in the Software Center.
- [x] (2026-12-22 VM, package `1.2.4+20261222135955` of the final ISO) **Update 1.2.3 → 1.2.4 with the final package**: offered by
      Software Updates of an installed 1.2.3, one password, then a restart: `dpkg --audit` empty, no failed unit, theme `simpleos`,
      `libblockdev-crypto2` came with it, an own change in `rc.xml` is still there, What's new opens.
- [x] (2026-12-22, ThinkPad E16, ISO `f756d5a5`) **The same from the final ISO, on the ThinkPad E16:** lock, plug a monitor in, unlock → both screens show the
      desktop; lock, unplug it, unlock → the laptop's screen is right.
- [x] (2026-12-22 VM; closed without a code change: only a second lock past our tools still fails, a LightDM bug) **Two accounts at the lock screen** (#239): Super+L, choose the other account, sign in → its desktop; back the
      same way.
