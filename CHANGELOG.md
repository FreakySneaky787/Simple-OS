# Simple OS changelog

What changed in each release of Simple OS, newest first. The release notes of the current version – with download,
system requirements and known issues – are in [RELEASE_NOTES.md](RELEASE_NOTES.md) and on the
[releases page](https://github.com/FreakySneaky787/Simple-OS/releases), which also has the notes of versions before
1.1.

## 1.2.5 – not released yet

Errors that were found while Simple OS moves to Debian 13, and that 1.x had too.

### Fixed

- **The login and lock screen use the keyboard layout you chose** (issue #282). Control Center → Keyboard wrote the layout
  to `/etc/default/keyboard`, but the installer had written its own into `/etc/X11/xorg.conf.d/00-keyboard.conf`, and Xorg
  prefers that file: the right password was refused on the login and lock screen when it had letters that are on other
  keys. These screens now set the layout from `/etc/default/keyboard` every time they start, without a restart. The
  installer's file goes aside (`00-keyboard.conf.replaced`) when you choose a layout, so a USB keyboard or a dock that is
  plugged in at the lock screen gets the right one too. Computers where the layout was changed with 1.2.4 or older are
  corrected by the update.
- **Russian and Ukrainian keyboards can type your password** (issue #283). The layout was set alone, without Latin letters
  and without a key to switch, so a password in Latin letters couldn't be typed in any password window. As in the
  installer, it now comes as English (US) + Russian, starts with English and switches with Alt+Shift; a message says so.
  Accounts that chose it earlier get it at the next sign-in. A way to switch that you set up yourself stays.
- **The desktop comes back after a power cut** (issue #284). Files that are younger than about half a minute can be empty
  after a power cut. With an empty `rc.xml`, `menu.xml`, `autostart` or `tint2rc` there was no taskbar or no menu, at every
  sign-in from then on. Before the desktop starts, Simple OS now replaces its settings files that are empty, cut off or
  unreadable with the ones it ships, keeps what was in them as `FILE.broken`, sets your accent color and light mode again and finds
  your home folders by their real names. An account whose merge copies were left empty gets new versions of its
  settings again, and what an update changes in your settings is written to the disk at once.
- **Check boxes and switches stay visible after a power cut** (issue #290). With an accent color other than blue, the
  pictures of ticked boxes, chosen radio buttons and switches that are on could be left empty when the power went off a few
  seconds after choosing the color: they were not drawn at all any more. They now go to the disk right away, and empty ones are
  made again when you sign in.
- **The Setup Wizard shows the accent color you pick** (issue #287). Opened again on an account with another color than
  blue, the preview kept the old one: the "Next" button, the radio buttons and the circle itself.
- **The installer shows the letters on the picture of your keyboard** (issue #285, package `console-setup`). The package is
  only there for the picture: its services for text consoles stay off in the live system, where they failed now and then,
  and the installation removes it together with the installer.
- **The "About" button of the installer can be read** (issue #289): it was black on the dark side bar.
- **The installer no longer accepts an account without a password** (issue #288). Two empty fields counted as fine.
- `simpleos-keyboard-setup --set` refused layouts with a hyphen or a capital letter in their name, such as
  `us:dvorak-intl` and `de:T3` (issue #286).

## 1.2.4 – 25 December 2026

The second part of the cleanup before Simple OS 2.0, and fixes for what the code reviews of 1.2.3 found.

### Fixed

- **Shutting down is quick again** (issue #266). Programs started in your session – apps, Windows programs run
  through SOS Bridge, Flatpak apps – got up to 90 seconds to close when the computer shut down, because the 5-second
  limit Simple OS sets since 1.0 only applied to system services. Now they get 10 seconds, enough to save their state,
  before Simple OS ends them and switches off. Takes effect after the next sign-in.
- **Names with "&" or "<" show up correctly in notifications** (issue #246). Notifications can show bold and other
  styles, and Simple OS put names it doesn't control into them as they were: a Wi-Fi network, a Bluetooth device, a
  USB stick's label, a file name. A name with "&" – "AT&T Wi-Fi", a stick called "A&B" – made the whole message show
  up garbled, and a nearby device could pick a name that changed how the message looked. Every Simple OS
  notification now shows such names as plain text.
- **The search copes with unusual file names** (issue #245). A file whose name isn't valid UTF-8 – common on old FAT
  USB sticks and in ZIP archives made on Windows ("M?nchen.zip") – ended the file search with an error, cutting the
  list off at that file and losing the "Back" row. Such names now show with a "�" and still open. Typing "R&D" or
  "a<b" no longer blanks the line above the list. The file search stops after 3 seconds or 180 hits; it used to say
  "Nothing found" even when it hadn't reached every folder, and now says that it stopped early.
- **No NVIDIA driver while Secure Boot is on** (issue #248). Hardware & Drivers recommended the NVIDIA driver also
  when Secure Boot was on, and "Install Recommended Drivers" installed it with one click. The computer then refuses
  to load it, and since the driver turns off the open-source one, the screen could stay at a basic picture after the
  restart. Now the card says the NVIDIA driver needs Secure Boot turned off and explains how; the driver is no longer
  part of the recommended ones until then.
- **Shut down no longer cuts off updates** (issue #249). While Simple OS installed updates or drivers, set up what you
  chose in the Setup Wizard, or created or restored a restore point, nothing stopped Shut down, Restart, Sleep or the
  laptop lid – the update was ended after 5 seconds, which can leave half-installed packages or a system half old and
  half restored. Now these steps hold Shut down, Restart, Sleep and the lid until they are done. The power menu says
  "Simple OS is installing updates or software" and lets you wait or go ahead anyway; the power button on the lock
  screen does nothing meanwhile (holding it for 4 seconds still switches off).
- **The Setup Wizard keeps Firefox unless you pick a new browser** (issue #250). Someone whose default browser was
  already Chromium or Mullvad, and who opened the wizard again to change the accent color, lost Firefox – and
  everything apt considered unused, with its settings – by clicking through to Finish. Now Firefox is removed only
  when you choose another browser in this run, the wizard asks once before it does, and the cleanup after it keeps
  the settings of other programs.
- **Installs from the Setup Wizard and the Software Center finish even if the window ends** (issue #250). Their
  output came through a pipe: if the window ended mid-install (signing out, a crash), the installer stopped at its
  next line and could leave a program half installed. Now it writes to a file and finishes on its own.
- **"Next" after a wrong Wi-Fi password goes on** (issue #250). With a password typed, "Next" connects first – also
  with the password that had just failed, again and again, although the page says "Not now? Just click Next".
- **Gaming Support from the Software Center asks first** (issue #250), naming the Steam license agreement, like the
  Setup Wizard does.
- **The Browser Selector writes the default browser into the right place** (issue #250). If your own `defaults.list`
  had a second section, the new browser landed in it and was ignored.
- **Choosing a Wi-Fi band can't leave you offline** (issue #243). In Control Center → Wi-Fi, picking "5 GHz only" at a
  router without 5 GHz (or out of its range) changed the saved network for good: the computer went offline, and the
  band chooser – only shown while connected – was gone. Now the previous setting comes back when the network
  doesn't connect with the new band. A network called "id", "uuid" or "path" no longer confuses the setting either.
- **SOS Bridge is more careful** (issue #244):
  - A Windows program in a folder with ":" in its name (`Game: Deluxe`) did not see its own files and did not start.
  - If SOS Bridge's Windows setup lost its settings file while programs were installed in it, the next double-click
    on an `.exe` deleted it with every program and its saved games. Now it is only replaced when nothing is in it.
  - Its log kept every line Wine printed; it now keeps the newest part once it passes 2 MB.
  - A start menu shortcut whose name has a line break no longer becomes a menu entry, and the install window can no
    longer get stuck greyed out after an unexpected error.
  - "Did the program open?" no longer counts an editor or a second SOS Bridge window that happens to name an `.exe`.
  - If that settings file is missing and no program is installed, but there are files that Windows didn't put there (a
    game without an installer, saved games), the old setup moves to a folder `kept` next to the new one instead of
    being deleted.
- **A monitor plugged in or out while the screen is locked** is set up once you unlock. Before, the desktop could stay
  black after unlocking: a monitor that came while the screen was locked stayed dark, and when the only active one was
  pulled out, none was on. A mouse or touchpad plugged in while the screen is locked gets its settings then too.
- **"Your system is up to date" is only said when it is true:**
  - Behind the login page of a hotel, train or café Wi-Fi, every address answers with a web page. Software Updates
    took that for package sources that are gone for good, said "up to date" and did not look again for 30 minutes. Now it
    says that the check wasn't possible.
  - After a power cut in the middle of an update, packages can be half installed. Software Updates said "up to date";
    now it offers "Repair the software installation". That repair no longer fails when you changed one of a program's
    settings files (yours is kept).
- **Encrypted USB drives open.** A part of Debian's disk service was missing in Simple OS, so the right password was refused
  too. Existing systems get it with this update.
- **The Task Manager calms down after "End task".** It read all processes again and again without a pause and used most of
  a processor core until it was closed.
- **You can sign in when the disk is full.** With no space left, the password was accepted and the login screen came right
  back, without a word – Debian's session start ends when it can't write its log. Now the log and the session's
  temporary files go to memory in that case, so you can sign in and make room. Removing an app in the Software Center
  works on a full disk too.
- **GRUB updates on older computers (BIOS) after moving to another disk:** if the disk GRUB was installed on no longer
  exists – the system was copied to an SSD –, every GRUB update failed from then on. Simple OS now finds the new disk.
- **Boot files on a full EFI partition:** Simple OS replaces GRUB first and the Secure Boot loader ("shim") only when
  that worked. A new shim with an old GRUB may refuse to start.
- **Computers with 32-bit UEFI** (some tablets and small laptops): the installer says at once that Simple OS can't be
  installed there. Before, it failed after the disk had been erased.
- **Two-line messages are translated** in the power menu: "Wait until the installer is finished" now shows in
  German and French too.
- **A Debian update no longer undoes Simple OS's changes to other programs** (issue #224, part 1): when an app's
  launcher, an autostart entry or the Papirus icons are updated, the settings Simple OS derives from them (hidden
  launchers, the battery guard, menu icons) are made again right away instead of at the next Simple OS update.
- **Smaller fixes from the second review of 1.2.3** (issue #265):
  - The Sound menu showed an output without ports ("Dummy Output" in a virtual machine) as a row called "1".
  - Changing the display scale switched Do Not Disturb off without a word.
  - "Add device…" in the Bluetooth menu asks for details only of new devices with a name again (slow in a room with
    many Bluetooth devices).
  - The clipboard history's header line is translated.
  - "Install now" in Software Updates said "up to date" when a package source could not be reached; it now says the
    check was not complete, also when it installed updates from the other sources.
  - The menu's translation is made again after every Simple OS update (an update that only changed a menu text could
    be missed), and not marked as done when it failed.
  - Shared code: program output that is not UTF-8 no longer stops a tool; "Couldn't resolve host name" counts as "no
    internet"; `i18n.sh` no longer ends a script with `set -e` when no language is set.
  - The installer's translations and settings (about 325 KB) are removed from the installed system together with the
    installer.
  - Sleeping at the login screen with nobody signed in no longer leaves a note to lock the screen again after waking
    up (the login screen's own session counted as a signed-in person).

### For testers and developers

- The verify hook's checks that could never fail now can (issue #251): a "chmod" right before "is it executable?",
  a restart-marker check whose first half was thrown away by a `;`, loops over a list that might be empty, and
  "is this rejected?" checks that ran the real helper. Python syntax is checked without leaving `__pycache__` behind.
- Cleanup (issue #200, step 1): the Control Center's window – 17 pages, the dialogs, the window and the application,
  about 1600 lines – moved out of `main()` (where it was defined two indent levels deep) into the module
  `simpleos/cc/`. The program keeps the logic without GTK; the window reaches it as `c.`. No behavior change:
  every reference was resolved with Python's scope rules, pyflakes finds no undefined name, all translations stay,
  and the GUI self-tests open every page (they fail when a reference is broken – tried).
- Cleanup (issue #202, part 1): the Setup Wizard and the Software Center read the helpers' `PROGRESS:` lines and
  write "about 4 min left" with the same code (`simpleos.progress_protocol.State`, `time_left`) instead
  of two copies each.
- Setup Wizard (issue #202, part 2): clicking an accent color or light/dark no longer freezes the window for a moment.
  The accent of check boxes and switches (Arc's images recolored, up to 1.5 seconds on old computers) is made once per
  accent and mode, and after a click in the background; `gtk-accent` uses images it made before for the same Arc
  theme files again instead of recoloring them for every choice.
- Cleanup (issue #260): the root helpers no longer export `LANGUAGE` to get their progress texts translated –
  apt, flatpak and every other program read it too, so each call whose output is parsed had to clear it again. The
  language goes to Simple OS's own Python filters as `SIMPLEOS_LANG`, and one wrapper, `c_run` (shell) and
  `simpleos.run.c_run` (Python), runs a program for parseable English output everywhere: apt, flatpak, fwupdmgr,
  timeshift, nmcli, xrandr, pactl.
- Cleanup (issue #211): one implementation of the display settings. The Control Center's Display page read xrandr,
  named the screens, grouped the refresh rates and built the Duplicate/Extend layouts itself – a second copy of
  what `simpleos-display` (Super+P) does, and the two had already drifted apart once (#210). The page now asks
  `simpleos-display --status`, `--layout`, `--snapshot` and `--save` and keeps only its own dialog.
- Tests (issue #259, rest): the other tools' checks run them instead of grepping their code – the task manager,
  progress window, Software Center and camera (self-tests, Broadway), the shortcut overview in three languages,
  picom's start options, migration 160, network info → Wi-Fi menu, the "Rofi already running" retries, the welcome
  viewer's page and title (`--probe`). The Setup Wizard's "pipe or file" dummy could never fail (it tested stdout
  inside its own redirection) – fixed. Text checks stay for root helpers, configuration files and "must never
  contain" rules (see the top of `tests/verify/00-head.sh`).
- Cleanup (issue #211, rest): the display question after a change ("Keep these display settings?") goes through
  the shared `sos_rofi` like every other menu: a grab error right after the mode change asks again, the 15 s time
  limit stays (`SOS_ROFI_TIMEOUT`), and a Rofi that cannot open reverts the change instead of opening the advanced
  settings. The verify hook's Rofi mock can fail one question (`ROFI_AT=TEXT:grab|hang|broken`).
- Cleanup (issue #261, part 2): SOS Bridge decides which start-menu shortcuts become menu entries by what they
  start, in every language: no uninstaller, document, web link or help file, not Windows' own viewer, and one entry
  per program and arguments ([MS-SHLLINK] string data). The en/de/fr word list only decides when the target can't be
  read, or when one program has several shortcuts with other arguments ("Safe mode"). Its two windows share one
  `windows_dialog()`; a Broadway check looks at both and a check with synthetic shortcuts at the filter.
- Cleanup (issue #261, part 1): while a Windows program runs, SOS Bridge makes the menu entries again only when a
  start menu folder in the bottle changed – before, it read the whole start menu every 15 seconds for up to three
  hours. Its three waits (the program start, Wine's end, the first setup) use one helper, and the command-line option
  `--anyway` is documented.
- Cleanup (issue #207, part 1): the accent colors are one list, `/usr/share/simpleos/palette`, read by
  `simpleos-theme`, the Setup Wizard, the Control Center and the progress window – before, five copies (the values
  are exactly the same). GTK apps keep their own, deliberately different shades in `gtk-accent`.
- Cleanup (issue #207, part 2): one reader of the chosen mode and accent (`simpleos.palette.theme_state`) – the
  Control Center and the Setup Wizard started `simpleos-theme --show` for it, the progress window read the file its own
  way; an unknown value now gives the default everywhere.
- Cleanup (issue #207, part 3): one writer of default apps (`simpleos.defaults`, for shell tools
  `lib/simpleos/set-default`) – the Browser Selector wrote with `xdg-mime` and its own awk, the Control Center with
  its own Python; both write the same lines now. The Browser Selector also sets XHTML pages
  (`application/xhtml+xml`) when the browser opens them, as the Control Center did.
- Fixed (issue #207): the Setup Wizard and the Software Center could disagree whether Gaming Support, Developer
  Tools or SOS Bridge is installed – the wizard looked for files (a `gcc` from elsewhere counted), the Software
  Center for packages. Both ask the packages and Flatpak apps now (`simpleos.components`).
- Cleanup (issue #262, rest): the update window and the root helper read `fwupdmgr get-updates --json` with one
  parser, `sos_fw_devices` in `lib/simpleos/apt-sim.sh` – the window listed devices with awk, the helper only grepped.
- Verify hook (issue #259, part 1): the Control Center's self-test writes down what every page shows
  (`SIMPLEOS_CC_SELFTEST_DUMP`); eight checks that grepped its code for a row (lock switch, keyboard layout, Do Not
  Disturb, dynamic wallpaper, Date & Time, Wi-Fi band, Report a problem) check the page instead – they survive the
  split of #200. A mutation run (two rows renamed) failed exactly those checks.
- Verify hook (issue #259, part 2): no check greps the Control Center's code any more. The self-test also runs on
  a "laptop" (battery, backlight, power profiles, a screen, a recommended driver, Windows in GRUB, two office
  suites) and in a live session, writes down which program each button starts, and flips every switch once while
  dummies write down the commands (`SIMPLEOS_CC_SELFTEST_ACT`); logic moved out of the window where a check needed
  it (`locale_args`, `display_applied`); two GTK rules (no widget read in a background job, none after
  `destroy()`) are checked over every module.
- Cleanup (issue #200, step 2): `simpleos.gtkui` holds the GTK building blocks the Control Center and the Software
  Center repeated – background work (`bg`), label, framed rows, button, a slider that applies when it rests
  (`debounce`, four hand-written copies before), a two-button question (both "Sign out?" dialogs) and the error
  message. The Software Center's background jobs no longer hang the window silently when one fails.
- Cleanup (issue #200, step 3): the Control Center's window is the package `simpleos/cc` instead of one file of
  1,700 lines – `base` (the page), `pages/` (one module per group of the sidebar: connections, screen & sound,
  devices, apps & system) and `window` (window, application, self-test). No behavior changes.
- Cleanup (issue #200, step 4): the Control Center's logic – 1,000 lines of tool calls, settings files and lists –
  is `simpleos/cc/logic/` (sound & display, connections, desktop, region, apps, users); the program is the page
  list, the old page names and the start. The accent colors' names are one list (`palette.name`), shared with the
  Setup Wizard. No behavior changes.
- Cleanup (issue #202, rest): the Setup Wizard is `simpleos/wizard` – `state` (what it offers and what is there,
  the helper's arguments as a function of the choices, no GTK) and `window` (its pages); one row for "name ·
  status + description" (browsers, office suites, extras). The helpers' progress lines are read by one class
  (`simpleos.progress_protocol.State`) in the progress window, the Setup Wizard and the Software Center; a time
  left like "???" is no longer shown. The Setup Wizard has a self-test (every page, Next, an extra on, Finish
  with a dummy helper, Close) whose page list the verify hook checks instead of lines of its code (#259).
- Cleanup (issue #217, rest): the windows of the Software Center, the camera, the Task Manager and the progress
  window were classes defined inside a function; they are modules of their own now (`simpleos/*_window.py`),
  loaded only when a window opens. A check makes sure loading the tools and the Software Center's `--list` need
  no GTK.
- Cleanup (issue #207, rest): what Simple OS offers is one list, `/usr/share/simpleos/components` – the Software
  Center's catalog, the Setup Wizard's optional components and office launchers, SOS Bridge's "there is a
  version for Simple OS" installers and the office menu's ONLYOFFICE launcher read it. The root helper keeps its
  own package lists; the verify hook checks that every helper argument and package of the list is in it.
- Fixed (issue #257): six switches of the Control Center (Wi-Fi radio, Bluetooth, dynamic wallpaper and theme, Do
  Not Disturb, keyboard layout) read their state in the background thread – GTK is not thread-safe; they read it
  before the job starts now.
- Cleanup (issue #217, part 1): the clipboard service keeps the history in memory and reads the file again only when
  the Super+V window or `--clear` changed it, instead of parsing it on every copy.
- Cleanup (issue #217): "the translated file next to it" – the welcome pages and What's New – is one function,
  `simpleos.i18n.localized()`, instead of two copies.
- Cleanup (issue #217): the search's list of Control Center pages is the Control Center's own
  (`simpleos/cc_pages.py`) instead of a copy – a new or renamed page can no longer drop out of the search. The
  search finds the settings by French words too ("affichage", "clavier", "paramètres").
- Cleanup (issue #217): the Task Manager reads what stays the same while a process lives (its command line, its
  owner's name) once instead of every 2 seconds – with "all users" that was about 750 file reads per refresh – and
  does not read at all while it is minimized.
- Cleanup (issue #217): the progress window of updates and installs redrew itself completely 30 times a second for
  the whole update, laying out every text again each time, while apt and dpkg needed the same CPU. It now redraws
  only the turning circle (and the swinging bar while there is no percentage) until a text or the bar changes, and
  lays out each text once. Its "… left" is translated (it was English in German and French windows).
- Cleanup (issue #262): `simpleos-taskbar-select` reads the Do Not Disturb, Sound and live badge blocks from
  `/usr/share/simpleos/tint2/` instead of printing a second copy line by line, and its `apply()` is split into
  colors, sizes, items, settings and rewrite (the result is byte for byte the same – compared in 72 combinations of
  old and new tint2rc files, settings, languages and live mode). Software Updates says so when it cannot make a temp
  file instead of losing apt's error lines.
- New verify part `88-security.sh` (issue #252): the update package must not carry the live session's passwordless
  sudo, autologin or polkit rule, nor re-run hooks 01/16; every Simple OS polkit action needs the admin password for
  all three defaults; `/etc/polkit-1/rules.d` holds only known files, is polkitd's with 0700, and each rule's
  brackets and quotes are balanced; no APT source or option allows unsigned packages, and Simple OS's key has the
  published fingerprint; what runs as root is root's and not group/world-writable; sudoers files are 0440 and parse.
  The GUI self-tests' Broadway server listens on 127.0.0.1 only.
- `build_iso.sh` only accepts an ISO whose build log ends the verify hook with "Simple OS verify: OK";
  `tools/release.sh` stops when it cannot read the latest release instead of skipping two checks;
  `tools/calamares-l10n.sh` uses Debian's image by its full name and mounts the project read-only (#265).
- What the cleanup itself had broken (never released, found in the code review of 20 December):
  - Control Center → Sound did not switch to another output, and Connect/Disconnect of a paired Bluetooth device did
    nothing: a combo box and a flag were called `c`, like the logic module they then used (issue #268). A new check
    finds such names in every page, the Control Center's self-test now chooses an output and clicks
    Connect/Disconnect, and an error in a background job fails it.
  - The Setup Wizard and the Software Center lost the lines after a Flatpak app, also "could not be installed", and
    the wizard could wait for the password forever on a full disk; "Temporary failure in name resolution" counts as
    "no internet" again (issue #269).
  - SOS Bridge read a shortcut's program by searching for the first text that looks like a path: programs in folders
    like `jdk-17.0.12+7` or `MyApp-1.10-x64` got no menu entry, two programs that both have a `Launcher.exe` shared
    one, and uninstallers with unusual file names were back in the menu (issue #270). It now reads the full path from
    the shortcut's own structure. If SOS Bridge lost its settings file, it says so and names the folder instead of
    blaming the internet connection, and its log stays small while one program runs for hours.
  - The new "Simple OS is installing updates" question (issue #271) also came for the installer, right after the
    installer's own question; "Sleep anyway" locked the screen in front of the password window it needs, so the
    computer stayed awake; and a cancelled password window opened a second time. If the system can't hold Shut down
    back, updates and restore points now run without that instead of failing.
- The ISO no longer contains what the build's own checks left behind (issue #272): a file `/comp-words` in the root
  folder, logs, caches and pictures in `/root` and `/tmp`, and a Python package (pyflakes) in `/usr/local/bin`. The
  checks now work in one temporary folder and fail if anything is left. The same goes for `/run` and `/dev/shm`, where
  the window self-tests left 47 MB of picture buffers.
- Stricter checks (issue #273): a background job that reads a window's fields is found in every thread and in the
  functions it calls; dialogs and the restart from the search are run instead of searched for in the code; `.list`
  package sources, Debian's key folder and a second key in Simple OS's keyring are looked at.
  `tools/verify-local.sh` names what it expects to fail, runs with `set -e` like the build, says when its image is
  older than the last build, and removes what that build's checks left behind (only the ISO build saw new leftovers). The boot test (`tools/qemu-test.sh`) also fails on a failed service of the user's
  session, a desktop program that crashes and restarts, or a screen of one color. An ISO built with uncommitted
  changes in `tests/` can't be published.
- Build side tidied up (issue #223): the version's reading and comparing, the list of what an ISO is built from and the
  "Install Simple OS" block of the menu are defined once (`tools/lib.sh`, `no-installer-entry.sed`). The backports
  pinning of the build is the installed system's file. `/usr/share/applications/defaults.list` is a link to
  `/etc/xdg/mimeapps.list`. Hooks 02 and 05 are one, hook 13 is a check, hook 01 stops the build at the first error.
  The build also looks at apt's package lists in the image itself.
- The boot splash is a theme of its own (`simpleos`) instead of changed files in Debian's "spinner" (issue #224): an
  update of Debian's `plymouth-themes` no longer brings back Debian's colors. Existing systems change over with the
  update, unless you chose another theme yourself.
- LibreOffice in dark mode: bold, italic, the alignment and many other buttons were dark on dark (LibreOffice 7.4 always
  takes the icons for light windows). They now follow the look, unless you chose an icon set yourself (issue #194).
- Opening the Epic Games Launcher's installer: the window says what Heroic is, instead of calling it Epic's own launcher
  for Simple OS (issue #185).
- Older faults the same review found (issue #274; all of them are in 1.2.3 too):
  - Docks with two monitors: when only one of the two saved monitors is plugged in, it is switched on (it stayed dark).
  - "Switch user": the second account gets its window effects, and a new look or taskbar setting no longer reaches into
    the other account's session.
  - Computers without Bluetooth: the Bluetooth menu and the Control Center page say so at once, not after 15 seconds.
  - A USB stick that can't be opened now says so. udiskie, the program that opens drives, stopped with an error of its
    own instead.
  - Restore points keep umlauts and accents in their names; one without a name is named in the system language.
  - Restore points: the space check counts apps from Flathub in full. With several of them the first point needed more
    than it said and could fill the disk.
  - Search: more than 60 files found are counted right, with a note that only the best 60 are shown; a file with a line
    break in its name can be opened.
  - Setup Wizard: another default browser (Brave, Chrome) is shown as chosen, not Firefox ESR.
  - Control Center → Apps: the apps' names are in the system language ("Atril-Dokumentenbetrachter").
  - Control Center → Language & Region: the progress window no longer shows English lines of `locale-gen`.
  - Report a Problem: the browser and the file manager it opens are in your language.
  - German and French: volume, brightness, night light, the taskbar button of Live Mode, the current look in the
    Appearance menu; "Working" as a driver's status. The heading "Network & clock" in the taskbar settings shows again.
  - System Cleaner in French: unused Flatpak runtimes are shown with their real size.
  - Updates and installations wait only for a running installation of the system, not for any program named "apt".
  - The Openbox menu is translated again at the next sign-in if it could not be written.
  - Menus with a longer text above their rows (most often in German and French): the text covered the first row and the
    last one was cut off, such as "Shut down anyway" while updates are installed; Report a Problem had it in 1.2.3 too.
  - The password window opens in front of an update's progress window instead of behind it.
  - Two screens: after signing in the second one was black and showed the trash and the desktop icons once more; a new
    wallpaper only reached the first screen, and on a larger or newly connected one the picture repeated itself. Now
    every screen shows the wallpaper, and the icons are on the first one only.
  - A USB stick pulled out without "Safely remove": the message "is ready" with its buttons stayed. Now it says that the
    stick was unplugged.
  - Build and release: an ISO is refused when the package lists could not be downloaded because of a server error;
    `tools/release.sh publish` looks at the committed texts, wants the commit on `main`, and goes on with the draft of
    an interrupted run.

## 1.2.3 – 19 December 2026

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

## 1.2.2.1 – 17 December 2026

**An important security update – please install it.** We found these problems ourselves, in another code review of
Simple OS after 1.2.2, and confirmed them on a test computer. Nobody has reported that they were used against anyone.
If you run Simple OS 1.0 to 1.2.2, you get 1.2.2.1 through **Software Updates** – no need to reinstall, and no restart
needed: the fixes work as soon as the update is installed.

### Security

- **Any account could become an administrator** ([GHSA-579f-4xx5-rmmj](https://github.com/FreakySneaky787/Simple-OS/security/advisories/GHSA-579f-4xx5-rmmj)).
  Before the computer sleeps, Simple OS locks the screen and leaves a small note for itself in a folder that belongs
  to the person signed in. It wrote that note with full system rights, so a prepared folder could make it create or
  change any file on the computer – enough for an account without administrator rights, also a standard user, to
  take over the whole system. It needed someone who can already sign in on the computer; it did not work over the
  network. Simple OS 1.0.7 to 1.2.2 are affected. The note is now written with the rights of that person only.
- **Two more ways around the lock screen** ([GHSA-h8vj-xf6h-2h2j](https://github.com/FreakySneaky787/Simple-OS/security/advisories/GHSA-h8vj-xf6h-2h2j)).
  After the fix in 1.2.1, the locked desktop could still be reached without the password: with the key combination
  Alt+SysRq+R followed by Alt+F7, and – on computers with several accounts – by a second person who signed in with
  "Switch user" and switched to the locked desktop with one command. Every version up to 1.2.2 is affected. Both are
  closed; locking, unlocking and "Switch user" work as before and always ask for the password. The emergency keys
  Alt+SysRq+S, U and B (save, read-only, restart) still work.

## 1.2.2 – 10 December 2026

A bugfix release: the smaller problems our code review after 1.2 found, a calmer restart, and SOS Bridge after a
second, larger test with Windows programs. If you run Simple OS 1.0 to 1.2.1, you get it through **Software Updates** –
no need to reinstall.

### Fixed

- **A calm restart** (issue #167). Restarting or shutting down could flash a window full screen – often a minimized
  Firefox – just before the screen went dark. Now the screen turns off first. If the computer needs a password to
  restart (someone else is still signed in), the screen comes back on before it asks.
- **Software Updates tells you what really happened** (issue #177). Updates that can't be installed automatically
  (because they would remove other software) are named instead of "up to date"; a damaged software installation
  shows "Repair the software installation", and "Install now" repairs it without removing anything; an app from the
  Software Center that fails to update no longer fails the whole update.
- **Standard users can check for updates** (issue #178) without an administrator's password. Installing updates still
  asks for one.
- **Updates wait for each other** (issue #179): an interrupted installation is only repaired once a running update in
  the background has finished, and Software Updates no longer offers firmware updates in a virtual machine.
- **Check boxes and switches keep their look** (issue #169) when you switch between light and dark mode while apps
  are open.
- **The calculator in the search** (issue #170) understands `round(1.125,2)` and `max(1,5; 2)` on German and French
  systems.
- **Camera photos stay in one folder** (issue #171): after the update to 1.2, new photos went to a new
  "Pictures/Kamera" folder next to the old "Pictures/Camera".
- **Deleting an account** (issue #172) works right after that person signed out – before, Control Center said they
  were still signed in until a restart.
- **The file manager's sidebar** (issue #173) shows your folders even when the list of personal folders is incomplete.
- **About 20 words of the taskbar menus** (issue #174) are now translated into German and French.
- **Small things from the code review** (issue #175): changing a password in Control Center is more reliable, a
  cancelled account picture leaves no file behind, SOS Bridge's menu helper no longer shows up as a startup app, and
  "Open in the Software Center" also searches when the Software Center is already open.

### SOS Bridge (Windows programs)

We tested more Windows programs – the full list is in [docs/SOS-BRIDGE-APPS.md](docs/SOS-BRIDGE-APPS.md) and on the
website. What changed:

- **The Windows installers of Anki, HandBrake, Calibre, GeoGebra and FileZilla** now point you to their Simple OS
  versions, which are new in the Software Center (issues #181, #182, #185). Their Windows versions crash, don't open
  or don't install under Wine. As before, "Run the Windows version anyway" stays possible.
- **A program that doesn't open says so** (issues #180, #183, #184). When a Windows program still opens nothing on the
  second try, a notification says plainly that it can't run with SOS Bridge, with a button: the program's Simple OS
  version in the Software Center if there is one, otherwise "What works?".
- **No double menu entries** (issue #185): programs that start themselves with Windows (ShareX) appeared twice in the
  menu.

## 1.2.1 – 28 November 2026

**An important security update – please install it.** We found these two problems ourselves, in a full code review
of Simple OS after the 1.2 release. Nobody has reported that they were used against anyone. If you run Simple OS 1.0
to 1.2, you get 1.2.1 through **Software Updates** – no need to reinstall. **Restart your computer once afterwards:**
Software Updates asks you to, and the lock screen fix only takes effect after the restart.

### Security

- **The lock screen could be left without a password.** At the lock screen, Ctrl+Alt+F7 switched back to the
  desktop behind it – unlocked, without asking for the password. This affected every way the screen locks: Super+L,
  locking after some time without use, locking before sleep, and "Switch user". Anyone with access to the keyboard of
  a locked computer could use the account that was signed in. Every version from Simple OS 1.0 to 1.2 is affected. The screens of
  Simple OS no longer switch with Ctrl+Alt+F1 … F12 at all; unlocking, signing in and "Switch user" work as before
  and always ask for the password.
- **Debian's security updates always arrive.** On systems in another language than English, Software Updates stopped
  with "package lists could not be downloaded" whenever only the Simple OS update server (GitHub) answered with an
  error, for example while a release was still being uploaded – and with it Debian's own security updates. Now
  Debian's updates go on, as it was always meant to be.

Everything else the code review found (14 smaller bugs, none of them a security problem) comes in 1.2.2.

## 1.2 – 28 November 2026

The last feature release of Simple OS 1.x – after it, 1.2.x gets fixes and the work goes into Simple OS 2.0 on Debian 13.
If you run Simple OS 1.0 to 1.1.2, you get it through **Software Updates** – no need to reinstall. The first time you
sign in afterwards, "What's new" shows the highlights.

### New

- **Simple OS speaks German and French** (issue #43). Every Simple OS window, menu, notification, password prompt and help page
  follows the language you choose in the installer or in Control Center → Language & Region: the Control Center, the
  Setup Wizard, the menus of the taskbar, Software Updates, the right-click menu of the desktop, the app names in the
  start menu and the search. German and French are the first languages (the French translation is new and not yet checked by a native
  speaker – corrections welcome); others fall back to English, and more can be added without touching the tools (`po/`).
- **Users** in Control Center (issue #68): see who has an account on this computer, add people (name, password,
  Standard user or Administrator), change names, pictures and passwords, delete accounts (keeping or deleting their
  files), and turn on automatic sign-in. Pictures show on the login screen. "Switch user" is in the power menu and the
  search as soon as a second person has an account. Changing your own password keeps your keyring (saved passwords)
  working.
- **Windows programs** (issue #85): double-click a `.exe` or `.msi` file (or right-click → "Run with SOS Bridge").
  **SOS Bridge** – the free app Bottles with Wine – runs many Windows programs. If it is not there yet, a small window
  explains what works and installs it from Flathub with one click, then opens your program. The program opens
  straight away – no Bottles window, no "bottle" to choose (the first time SOS Bridge sets itself up, about a minute).
  Programs you install with their setup file appear in the menu afterwards like any other app, and their
  Documents, Downloads, Pictures, Music and Videos are your own folders (issue #153: tested with 21 programs –
  7-Zip, Notepad++, WinSCP, PuTTY, KeePass, GIMP, Inkscape, LibreOffice, Python and more work; the full list is in [docs/SOS-BRIDGE-APPS.md](docs/SOS-BRIDGE-APPS.md)). The Windows
  installer of an app that has its own Simple OS version (Steam, Discord, Spotify, VLC …) points you to that version
  in the Software Center instead. Menu → Help → Windows
  Programs says honestly what usually works, what doesn't (Microsoft 365, current Adobe apps, games with anti-cheat,
  and never Windows itself: installation media, drivers, antivirus), the alternatives, and where Steam's own
  "Steam Play for all other titles" switch is.
- **Extras in the Setup Wizard** (issue #126): its step "Extras" (the old "Gaming" step) offers SOS Bridge, **Gaming
  Support** (Steam, Lutris, MangoHud – now with game controller support) and **Developer Tools** (Git, compilers,
  Python tools and the code editor VSCodium). All are off unless you turn them on, each shows its download size, and
  one that fails (no internet, no space) no longer ends the setup with an error. The Software Center offers the same
  bundles under the same names.
- **AppArmor** (issue #48): the security profiles that your apps bring along – printing, LibreOffice and more – are
  now loaded at every start. Debian's kernel had the security module on, but no profile was ever used.

### Fixed

- **The search picks the best match** (issue #144). When the mouse pointer rested where the search opened, the row
  under it was selected, and typing "display settings" + Enter could open the Control Center's main page instead.
  Simple OS now ships Rofi with two small fixes: opening a menu no longer selects under a resting pointer, and typing
  always selects the best match again. Moving the mouse still highlights the row under it.
- **No keyring prompt in Chromium** (issue #148). A few minutes after the first sign-in of a new account, Chromium
  asked "Choose password for new keyring": the keyring service that sign-in started quit after two minutes.
- **Chromium in your language** (issue #149): its translations are installed with the system language, like
  Firefox's and LibreOffice's.
- **Your accent color and light mode everywhere** (issue #158). Radio buttons, check boxes, switches, progress bars,
  the selected row and the "Install" buttons of apps now follow the accent you chose (they stayed blue). In light
  mode the file manager's sidebar and the "Open"/"Save" windows are light too, and the Setup Wizard shows the mode and
  accent you pick right away.
- **Folders in your language** (issue #157): a new account on a German or French system gets Dokumente, Bilder,
  Musik … / Documents, Images, Musique …; existing accounts keep their folders.
- **SOS Bridge polish**: the menu calls it "SOS Bridge", not "Bottles" (issue #156); no more empty "Games" folder in
  your home folder (issue #154); while SOS Bridge is removed, your Windows programs disappear from the menu and come
  back when you install it again – and they open at the first click (issue #165).
- **USB sticks** (issues #159, #161): "… is ready" stays until you click it or close it, and ejecting a stick in the
  file manager shows one message, not two.
- **One name for the app store** (issue #155): the Setup Wizard always points to the Software Center; GNOME Software
  is no longer a third store in the menu (it is still under "More apps" in the Software Center).
- **Installer** (issue #160): the time zone starts at Berlin instead of New York (no location lookup on the internet),
  and the last window ("remove the USB stick") and the slideshow are in the language you chose.
- **Installing to an external SSD or USB drive** (issue #166): the live session opened the drive by itself, so the
  installer only offered manual partitioning for it and then stopped with "failed to create partition". USB drives
  are now closed before the installer starts, and nothing is opened by itself while it runs.
- **Welcome window without terminal commands** (issue #162): everything it explains works with clicks.
- **Small things** (issue #147): the calculator in the search understands `round(3.14159,2)`, `max(1,2)` and German
  numbers like `1.234,5`, and shows German results with a decimal comma; the first restore point checks the space it
  really needs (the size of the system) before it starts instead of a fixed 5 GB.

### For testers and developers

- **Automatic boot test** (issue #124): `tools/qemu-test.sh` starts a new ISO in QEMU (BIOS and UEFI) and waits until
  the live desktop runs without failed services; no ISO is published without it.
- **A shorter README** (issue #125): the details moved to `docs/DEVELOPING.md` and `docs/TOOLS.md`.

## 1.1.2 – 15 November 2026

A bugfix update for 1.1 with better menus. If you run Simple OS 1.0 to 1.1.1, you get it through **Software Updates**
– no need to reinstall. The first time you sign in afterwards, "What's new" shows the highlights.

### Better menus (issue #137)

- **The row under the mouse is highlighted** in the start menu, the search and the taskbar menus (Wi-Fi, sound,
  power …) – the same way as the row picked with the arrow keys, now in your accent color instead of a faint gray.
  Typing still selects the best match; only moving the mouse afterwards moves the highlight.
- **The best match comes first.** Typing "Sound" in the start menu showed Control Center and PulseAudio first; now
  the closest match is at the top.
- **Control Center pages in the search.** "display settings", "sound settings", "Wi-Fi settings" … (also with German
  words like "bildschirm" or "einstellungen") open that page of the Control Center.
- **The sound menu stays open** while you turn the volume up or down, mute, or switch the output – before, it closed
  and opened again after every click.
- **Menus opened from the start menu appear faster.** When the previous menu was still closing, Simple OS waited a
  fixed 0.3 seconds; it now checks every 0.05 seconds.

### Fixed

- **Desktop PCs lock again after a video** (issue #134). On computers without a battery, the service that keeps the
  screen on during a video restarted the screen lock outside your session when the video ended – from then on the
  screen never locked when it turned off. It now only gives the screen time back.
- **Do Not Disturb stays on** (issue #135). After signing out and back in, the bell in the taskbar still said "on"
  while notifications came through again. Do Not Disturb now stays on – also after a restart – until you turn it off.
- **Clearer update window** (issues #129, #131). The window no longer repeats its heading ("Update 3 of 14" under
  "Installing updates"), a new step no longer shows the old step's last line, "Finishing up" no longer flickers, and
  Flatpak's technical lines (table headers, end-of-life notices) and apt's error codes stay in the log.
- **Nothing left behind after signing out** (issue #130). The taskbar's speaker and Do Not Disturb helpers kept
  running after signing out, and one more set was added with every sign-in.
- **Installer: the live session's rights are removed first** (issue #136). If the last installer step failed early,
  the live user's passwordless administrator rights could stay on the installed system.

## 1.1.1 – 8 November 2026

A bugfix update for 1.1. If you run Simple OS 1.0 to 1.1, you get it through **Software Updates** – no need to
reinstall. Coming from 1.0.x, you get everything of 1.1 below as well.

### Fixed

- **Menus stay open after a slow click** (issue #104). If you held the mouse button a little longer – or pressed the
  touchpad firmly – the desktop and window menus closed again as soon as you let go. They now stay open.
- **The speaker icon opens the sound menu** (issue #104). A click on the speaker in the taskbar used to mute the
  sound without asking; now it opens the sound menu (volume, outputs, advanced settings), like the network
  display next to it. Scroll over it for louder/quieter, middle-click to mute. It shows the volume and mute state.
- **The action menu of notifications follows the display scale** (issue #115). On 2.8K/4K screens it was tiny.
- **Camera: no empty photo files** (issue #116). If a picture could not be read, the camera saved an empty file and
  said "Saved"; now it says the photo could not be saved.
- **Language & Region: changing only the formats** (issue #116) works again on systems whose language setting was
  written in an unusual way by hand.
- **Bigger window buttons** (issue #121). Minimize, maximize and close at the top right of every window were tiny
  (Openbox's 6-pixel defaults). They now have clear shapes of their own, a larger click area, follow the display
  scale, and the close button turns red under the pointer.
- **Updates in plain words** (issue #120). While installing, the progress window said things like "Unpacking apt
  (2.6.2) over (2.6.1) ..." and flickered. It now says "Downloading updates (3 of 14)", "Installing updates (5 of
  14)" and "Finishing up"; apt's own lines are only in the log.
- **The restore point before an update no longer looks frozen** (issue #119). The first restore point can take 10–20
  minutes; the window stood at "0%" and "??? left" the whole time. Now the bar shows that it is working, it counts
  the files already copied, and a line explains that the wait is normal.
- **Each software store has its own icon** (issue #117). The Software Center and the Software Store looked the same
  in the menu and the search; the Software Store now has a shop icon, and Bazaar no longer shows up as a second
  store entry.

## 1.1 – 4 November 2026

The first feature update. If you run Simple OS 1.0 to 1.0.7, you get it through **Software Updates** – no need to
reinstall. The first time you sign in afterwards, a short **"What's new"** window shows the highlights.

### New

- **Display scaling** (issue #41). Control Center → Display → **Scale** makes text, the taskbar, menus,
  notifications, the mouse pointer and the login screen bigger: 100, 125, 150 or 200 %. "Automatic" picks it from the
  screen's real size – 2.8K and 4K laptops start at 150 or 200 %, Full HD screens stay as they are. It applies at
  once, without signing out.
- **A larger taskbar** for older eyes: Control Center → Appearance → Taskbar → Layout → **Large** gives a higher bar
  with a bigger clock.
- **Language & Region** (issue #42). A new Control Center page changes the language of your apps and the format of
  dates, numbers and currency. Spell checking and the Firefox and LibreOffice languages are installed with it. Sign out
  and back in – no restart needed. Simple OS's own tools stay in English for now (see Known issues).
- **Camera** (issue #44). Menu → Apps → Camera shows your webcam as a mirror and takes photos (Space), saved in
  Pictures/Camera. It tells you plainly when another app is using the camera or none is found.
- **Starting up is quicker** (issue #47). The startup files of an installed system shrink from about 160 MB to
  15–20 MB, so the computer starts about a second sooner and kernel updates finish faster. The new system tries it
  first and keeps the old way if anything doesn't fit; disk mode changes and USB keyboards (for the disk password)
  still work.
- **Faster live system and installation** (issue #19). The ISO is packed with zstd instead of xz: unpacking takes half
  the time, the download is about 6 % bigger.

### Fixed

- **"Safely remove" only for USB drives** (issue #100). A second internal disk with Windows or another Linux on it
  showed up as a USB drive with a "Safely remove" button.
- **Encrypted installations start 20 seconds sooner.** With "Encrypt system" in the installer, every start waited
  about 30 seconds for the encrypted swap until the first kernel update. New installations start without the wait;
  existing ones lose it with this update (at the latest with the next kernel update).
- **Test builds no longer block updates** (issue #102). A computer installed from a test build now gets the published
  version.
