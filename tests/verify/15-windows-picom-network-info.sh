# Office entries (office-menu): exactly the installed office apps, only in the account's own copy, the format of 1.0
# recognized. Up to 1.0 the root helper also wrote them into /etc/skel – a file of the package simpleos, which then
# never got a newer menu again; migration 010-skel-office-menu takes them out on systems updated from 1.0.
OM=/usr/local/lib/simpleos/office-menu
check "office menu: sign-in step missing" \
      "grep -q 'timeout 10 $OM ' /etc/X11/Xsession.d/81simpleos-office-menu && sh -n /etc/X11/Xsession.d/81simpleos-office-menu && sh -n $OM"
check "helper writes office entries into the menus again (/etc/skel belongs to the package simpleos)" \
      "! grep -q 'openbox/menu.xml' /usr/local/sbin/simpleos-system-setup"
for i in office-writer office-calc office-impress office-draw; do
    check "menu icon $i missing (hook 11_menu_icons)" "[ -s /usr/share/simpleos/menu-icons/$i.svg ]"
done
om=$(mktemp -d)
cp /etc/skel/.config/openbox/menu.xml "$om/clean.xml"
printf '      <!-- simpleos-office-libreoffice -->\n      <item label="LibreOffice Writer">\n        <action name="Execute"><command>libreoffice --writer</command></action>\n      </item>\n' > "$om/block"
sed "/<!-- simpleos-office:/r $om/block" "$om/clean.xml" > "$om/old.xml"
cp "$om/old.xml" "$om/menu.xml"
SIMPLEOS_OFFICE_APPS="writer calc onlyoffice" $OM "$om/menu.xml"
check "office menu: entries not added, doubled or XML invalid" \
      "grep -q 'LibreOffice Calc\" icon=\"/usr/share/simpleos/menu-icons/office-calc.svg' $om/menu.xml &&
       grep -q '<command>flatpak run org.onlyoffice.desktopeditors</command>' $om/menu.xml && [ \$(grep -c 'LibreOffice Writer' $om/menu.xml) -eq 1 ] &&
       ! grep -q 'LibreOffice Draw' $om/menu.xml && python3 -c 'import sys, xml.dom.minidom as m; m.parse(sys.argv[1])' $om/menu.xml"
cp "$om/menu.xml" "$om/again.xml"
SIMPLEOS_OFFICE_APPS="writer calc onlyoffice" $OM "$om/again.xml"
check "office menu: changes the menu again without a reason" "cmp -s $om/menu.xml $om/again.xml"
SIMPLEOS_OFFICE_APPS="" $OM "$om/menu.xml"
check "office menu: entries of removed apps stay" "cmp -s $om/clean.xml $om/menu.xml"
grep -v '<!-- simpleos-office:' "$om/clean.xml" > "$om/nomarker.xml"; cp "$om/nomarker.xml" "$om/nm.xml"
SIMPLEOS_OFFICE_APPS="writer" $OM "$om/nm.xml"
check "office menu: a menu without the marker (removed by hand) was changed" "cmp -s $om/nomarker.xml $om/nm.xml"
MIG=/usr/share/simpleos/edition/migrations/system/010-skel-office-menu
printf '%s  etc/skel/.config/openbox/menu.xml\n' "$(sha256sum < "$om/clean.xml" | cut -c1-64)" > "$om/system.history"
cp "$om/old.xml" "$om/skel.xml"
SIMPLEOS_SKEL_MENU=$om/skel.xml SIMPLEOS_EDITION_SHARE=$om $MIG >/dev/null 2>&1
check "migration 010-skel-office-menu: /etc/skel not back to the shipped menu" "cmp -s $om/clean.xml $om/skel.xml"
cp "$om/old.xml" "$om/skel.xml"; sed 's/Text Editor/Text Editor NEW/' "$om/clean.xml" > "$om/skel.xml.dpkg-dist"
SIMPLEOS_SKEL_MENU=$om/skel.xml SIMPLEOS_EDITION_SHARE=$om $MIG >/dev/null 2>&1
check "migration 010-skel-office-menu: the waiting new menu (.dpkg-dist) not taken" \
      "grep -q 'Text Editor NEW' $om/skel.xml && [ ! -e $om/skel.xml.dpkg-dist ] && ! grep -q 'simpleos-office-' $om/skel.xml"
rm -rf "${om:?}"
# Removing Firefox must not edit the package's browser defaults (1.0/1.0.1 did); migration 020 restores them
check "helper: Firefox removal edits the package's browser defaults" \
      "! grep -v '^[[:space:]]*#' /usr/local/sbin/simpleos-system-setup | grep -q 'defaults.list\\|mimeapps.list'"
bd=$(mktemp -d)
cp /etc/xdg/mimeapps.list "$bd/m.list"; cp /etc/xdg/mimeapps.list "$bd/clean.list"
sed -i 's/=firefox-esr.desktop/=net.mullvad.MullvadBrowser.desktop/' "$bd/m.list"
printf '%s  %s\n' "$(sha256sum < "$bd/clean.list" | cut -c1-64)" "${bd#/}/m.list" > "$bd/system.history"
cp "$bd/clean.list" "$bd/m.list.dpkg-dist"; echo "# newer" >> "$bd/m.list.dpkg-dist"
SIMPLEOS_BROWSER_FILES="$bd/m.list" SIMPLEOS_EDITION_SHARE=$bd sh /usr/share/simpleos/edition/migrations/system/020-browser-defaults >/dev/null 2>&1
check "migration 020-browser-defaults: browser default not restored / waiting new file not taken" \
      "grep -qx 'x-scheme-handler/https=firefox-esr.desktop' $bd/m.list && grep -qx '# newer' $bd/m.list && [ ! -e $bd/m.list.dpkg-dist ]"
rm -rf "${bd:?}"
# simpleos-browser: system default names a browser that is gone -> any installed one (Mullvad via Flatpak)
bd=$(mktemp -d); mkdir -p "$bd/ap/applications" "$bd/bin"
printf '[Desktop Entry]\nName=Mullvad\nExec=echo started-mullvad %%U\nCategories=Network;WebBrowser;\n' > "$bd/ap/applications/net.mullvad.MullvadBrowser.desktop"
printf '#!/bin/sh\necho firefox-esr.desktop\n' > "$bd/bin/xdg-mime"; chmod 0755 "$bd/bin/xdg-mime"
check "simpleos-browser: no fallback to another installed browser when the default is gone" \
      "[ \"\$(env -i HOME=$bd XDG_DATA_HOME=$bd/none XDG_DATA_DIRS=$bd/ap PATH=$bd/bin:/usr/bin:/bin /usr/local/bin/simpleos-browser https://example.org)\" = 'started-mullvad https://example.org' ]"
rm -rf "${bd:?}"
# EFI partition: Debian's postinst never refreshes EFI/Simple_OS (GRUB_DISTRIBUTOR differs) -> simpleos-efi-refresh does,
# and creates a fallback loader (EFI/BOOT/BOOTX64.EFI) only if none exists; a foreign one stays
ER=/usr/local/sbin/simpleos-efi-refresh
check "dpkg trigger for shim/GRUB updates missing" \
      "grep -qx 'interest-noawait /usr/lib/shim' /var/lib/dpkg/info/simpleos.triggers && grep -qx 'interest-noawait /usr/lib/grub/x86_64-efi-signed' /var/lib/dpkg/info/simpleos.triggers &&
       grep -q 'simpleos-efi-refresh' /var/lib/dpkg/info/simpleos.postinst"
check "simpleos-post-install does not create the fallback loader" "grep -q 'simpleos-efi-refresh' /usr/local/sbin/simpleos-post-install"
ef=$(mktemp -d); mkdir -p "$ef/esp/EFI/Simple_OS" "$ef/shim" "$ef/grub"
for f in shimx64 mmx64 fbx64; do echo "$f-new" > "$ef/shim/$f.efi.signed"; echo "$f-old" > "$ef/esp/EFI/Simple_OS/$f.efi"; done
echo grub-new > "$ef/grub/grubx64.efi.signed"; echo grub-old > "$ef/esp/EFI/Simple_OS/grubx64.efi"; echo stub > "$ef/esp/EFI/Simple_OS/grub.cfg"
efr() { SIMPLEOS_ESP=$ef/esp SIMPLEOS_SHIM_DIR=$ef/shim SIMPLEOS_GRUB_SIGNED_DIR=$ef/grub sh $ER >/dev/null 2>&1; }
efr
check "simpleos-efi-refresh: EFI/Simple_OS not updated" "grep -qx shimx64-new $ef/esp/EFI/Simple_OS/shimx64.efi && grep -qx grub-new $ef/esp/EFI/Simple_OS/grubx64.efi"
check "simpleos-efi-refresh: fallback loader not created" "grep -qx shimx64-new $ef/esp/EFI/BOOT/BOOTX64.EFI && grep -qx stub $ef/esp/EFI/BOOT/grub.cfg"
echo shimx64-newer > "$ef/shim/shimx64.efi.signed"; efr
check "simpleos-efi-refresh: our own fallback loader not refreshed" "grep -qx shimx64-newer $ef/esp/EFI/BOOT/BOOTX64.EFI"
echo windows > "$ef/esp/EFI/BOOT/BOOTX64.EFI"; echo shimx64-newest > "$ef/shim/shimx64.efi.signed"; efr
check "simpleos-efi-refresh: a foreign fallback loader was overwritten" "grep -qx windows $ef/esp/EFI/BOOT/BOOTX64.EFI && grep -qx shimx64-newest $ef/esp/EFI/Simple_OS/shimx64.efi"
# Nearly full EFI partition: a new shim beside the old GRUB may refuse to start it (Secure Boot revocations) – GRUB first,
# and without it nothing else changes. The folder in the way of the temporary file is the "no space left" here
echo grub-newer > "$ef/grub/grubx64.efi.signed"; echo shimx64-last > "$ef/shim/shimx64.efi.signed"; mkdir -p "$ef/esp/EFI/Simple_OS/grubx64.efi.simpleos-new/x"; efr
check "simpleos-efi-refresh: a new shim is written although GRUB could not be" "grep -qx shimx64-newest $ef/esp/EFI/Simple_OS/shimx64.efi && grep -qx grub-new $ef/esp/EFI/Simple_OS/grubx64.efi"
rm -rf "$ef/esp/EFI/Simple_OS/grubx64.efi.simpleos-new"; efr
check "simpleos-efi-refresh: not made up for when there is room again" "grep -qx shimx64-last $ef/esp/EFI/Simple_OS/shimx64.efi && grep -qx grub-newer $ef/esp/EFI/Simple_OS/grubx64.efi"
rm -rf "${ef:?}"
check "helper: Steam with the NVIDIA driver without its 32-bit libraries, or with the driver 470 Debian 13 does not have" \
      "grep -q 'if installed nvidia-driver; then' /usr/local/sbin/simpleos-system-setup &&
       grep -q 'nvidia=\"nvidia-driver-libs:i386\"' /usr/local/sbin/simpleos-system-setup && ! grep -q 470 /usr/local/sbin/simpleos-system-setup"
check "helper: the Steam license is not accepted beforehand" "grep -q 'steam/question select I AGREE' /usr/local/sbin/simpleos-system-setup"
# APT components: lb_config (--archive-areas) in the image; after the installation via simpleos-post-install,
# because Calamares' sources-final only writes "main non-free-firmware" (Steam is in contrib)
for comp in contrib non-free non-free-firmware; do
    check "APT component $comp missing in the image" "grep -rqsE '^(deb .* |Components:.* )$comp( |\$)' /etc/apt/sources.list /etc/apt/sources.list.d/"
done
check "simpleos-post-install does not add the APT components" "grep -q 'simpleos-system-setup --repos' /usr/local/sbin/simpleos-post-install"
check "helper: --repos missing" "grep -q -- '--repos)' /usr/local/sbin/simpleos-system-setup"
# #233: ensure_repos completes only Debian's own servers (by host, per deb822 stanza), never a third-party repository
# with "debian" in its path or the live medium, and never writes a short file (awk failed / empty result)
ER=$(mktemp -d); mkdir -p "$ER/apt/sources.list.d" "$ER/bin"
cat > "$ER/apt/sources.list" <<'ERS'
deb http://deb.debian.org/debian bookworm main non-free-firmware
deb [signed-by=/usr/share/keyrings/winehq.key] https://dl.winehq.org/wine-builds/debian/ bookworm main
deb http://security.debian.org/debian-security bookworm-security main
deb file:/run/live/medium bookworm main
# deb http://deb.debian.org/debian bookworm-backports main
ERS
cat > "$ER/apt/sources.list.d/mixed.sources" <<'ERS'
Types: deb
URIs: https://ftp.de.debian.org/debian/
Suites: bookworm-updates
Components: main

Types: deb
Components: main
URIs: https://repo.example.org/debian/
Suites: stable
ERS
cat > "$ER/run.sh" <<'ERR'
. "$SETUPLIB"
ensure_repos "$ER/apt" >/dev/null; echo "rc=$?"
ERR
check "APT sources: contrib/non-free not added to Debian's servers (classic + deb822 stanza) (#233)" \
      "env ER=$ER SETUPLIB=$SETUPLIB sh $ER/run.sh | grep -qx 'rc=0' &&
       grep -qx 'deb http://deb.debian.org/debian bookworm main non-free-firmware contrib non-free' $ER/apt/sources.list &&
       grep -qx 'deb http://security.debian.org/debian-security bookworm-security main contrib non-free non-free-firmware' $ER/apt/sources.list &&
       [ \$(grep -c '^Components: main contrib non-free non-free-firmware\$' $ER/apt/sources.list.d/mixed.sources) -eq 1 ] &&
       sed -n '1,4p' $ER/apt/sources.list.d/mixed.sources | grep -qx 'Components: main contrib non-free non-free-firmware'"
check "APT sources: a third-party repository, the live medium or a comment changed (#233)" \
      "grep -qx 'deb \[signed-by=/usr/share/keyrings/winehq.key\] https://dl.winehq.org/wine-builds/debian/ bookworm main' $ER/apt/sources.list &&
       grep -qx 'deb file:/run/live/medium bookworm main' $ER/apt/sources.list && grep -qx '# deb http://deb.debian.org/debian bookworm-backports main' $ER/apt/sources.list &&
       sed -n '6,\$p' $ER/apt/sources.list.d/mixed.sources | grep -qx 'Components: main' && ! ls -A $ER/apt | grep -q simpleos-repos"
cp "$ER/apt/sources.list" "$ER/before"; sed -i 's/ contrib non-free non-free-firmware$//; s/ non-free-firmware contrib non-free$/ non-free-firmware/' "$ER/apt/sources.list"
cp "$ER/apt/sources.list" "$ER/short-before"
printf '#!/bin/sh\nexit 2\n' > "$ER/bin/awk"; chmod 0755 "$ER/bin/awk"
check "APT sources: a failing awk (full disk) cuts sources.list short (#233)" \
      "env PATH=$ER/bin:\$PATH ER=$ER SETUPLIB=$SETUPLIB sh $ER/run.sh | grep -qx 'rc=1' && cmp -s $ER/short-before $ER/apt/sources.list"
rm -rf "$ER"
# #233: a failing "apt-get purge calamares" (set -e) skipped everything after it – the update channel stayed off on an
# ISO built offline, no GRUB install device on BIOS. Run in a fake root (all absolute paths below $PR) with a purge
# that fails.
PR=$(mktemp -d); mkdir -p "$PR/etc/apt/sources.list.d" "$PR/usr/local/sbin" "$PR/usr/local/lib/simpleos" "$PR/bin" "$PR/boot/grub"
printf 'Types: deb\nURIs: https://example.invalid/\n# hook 98: not reachable during the build\nEnabled: no\n' > "$PR/etc/apt/sources.list.d/simpleos.sources"
for t in usr/local/sbin/simpleos-efi-refresh usr/local/lib/simpleos/grub-pc-devices usr/local/sbin/simpleos-system-setup; do
    printf '#!/bin/sh\necho "%s $*" >> "%s/ran"\n' "${t##*/}" "$PR" > "$PR/$t"; chmod 0755 "$PR/$t"
done
printf '#!/bin/sh\necho "apt-get $*" >> "%s/ran"\ncase "$1" in purge) [ -n "$PURGE_OK" ] || exit 100 ;; esac\n' "$PR" > "$PR/bin/apt-get"; chmod 0755 "$PR/bin/apt-get"
mkdir -p "$PR/etc/calamares/branding/simpleos/lang" "$PR/usr/share/calamares/lang"
touch "$PR/etc/calamares/branding/simpleos/lang/calamares-simpleos_de.qm" "$PR/usr/share/calamares/lang/calamares_de.qm"
sed -e "s#^/\(etc\|usr\|home\|root\|boot\)/#$PR/\1/#" -e "s#\([ \"'=(]\)/\(etc\|usr\|home\|root\|boot\)/#\1$PR/\2/#g" /usr/local/sbin/simpleos-post-install > "$PR/post-install.sh"
cp "$PR/post-install.sh" "$PR/post-install"   # it removes itself at the end
check "post-install: a failed installer purge skips the update channel / EFI / GRUB steps (#233)" \
      "env PATH=$PR/bin:\$PATH sh $PR/post-install 2>/dev/null && ! grep -q 'Enabled: no\|hook 98' $PR/etc/apt/sources.list.d/simpleos.sources &&
       grep -qx 'URIs: https://example.invalid/' $PR/etc/apt/sources.list.d/simpleos.sources &&
       grep -q '^simpleos-efi-refresh' $PR/ran && grep -q '^grub-pc-devices' $PR/ran && grep -q '^simpleos-system-setup --repos' $PR/ran &&
       [ \$(grep -n '^grub-pc-devices' $PR/ran | cut -d: -f1) -lt \$(grep -n '^apt-get purge' $PR/ran | cut -d: -f1) ] &&
       [ -e $PR/usr/share/calamares/lang/calamares_de.qm ]"
# A source the edition itself ships switched off (2.0 until #106) stays off: the 1.x channel must not come back that way
printf 'Types: deb\nURIs: https://example.invalid/\nEnabled: no\n' > "$PR/etc/apt/sources.list.d/simpleos.sources"
cp "$PR/post-install.sh" "$PR/post-install"
check "post-install: switches on an update channel that is off on purpose (#106)" \
      "env PATH=$PR/bin:\$PATH sh $PR/post-install 2>/dev/null && grep -qx 'Enabled: no' $PR/etc/apt/sources.list.d/simpleos.sources"
check "post-install: Simple OS's installer translations and settings stay after the installer is removed (#265)" \
      "cp $PR/post-install.sh $PR/post-install && env PATH=$PR/bin:\$PATH PURGE_OK=1 sh $PR/post-install 2>/dev/null && [ ! -e $PR/etc/calamares ] && [ ! -e $PR/usr/share/calamares ]"
# Debian's installer writes trixie-backports into the new system's sources (sources-final); 2.0 takes nothing from there
printf 'deb http://deb.debian.org/debian trixie main non-free-firmware\n\n# Backports allow you to install newer versions of software made available for this release\ndeb http://deb.debian.org/debian trixie-backports main\ndeb-src http://deb.debian.org/debian trixie-backports main\n' > "$PR/etc/apt/sources.list"
rm -f "$PR/ran"; cp "$PR/post-install.sh" "$PR/post-install"
check "post-install: backports stay in the installed system's sources, or other lines go with them" \
      "env PATH=$PR/bin:\$PATH PURGE_OK=1 sh $PR/post-install 2>/dev/null && ! grep -qi backports $PR/etc/apt/sources.list &&
       grep -qx 'deb http://deb.debian.org/debian trixie main non-free-firmware' $PR/etc/apt/sources.list"
check "post-install: the QML modules of the installer's slideshow stay (~20 packages, updated forever)" \
      "grep '^apt-get purge' $PR/ran | grep -q ' calamares .*qml6-module-qtquick qml6-module-qtquick-window'"
rm -rf "$PR"
check "Calamares: sources-final not before the Simple OS cleanup" "awk '/^  - sources-final\$/{s=NR} /^  - shellprocess@simpleos-cleanup\$/{c=NR} END{exit !(s && c && s < c)}' /etc/calamares/settings.conf"
# (browser choice: pkexec and the progress window, no terminal – run with dummies in part 20, #83)

# Window rules (Openbox) and VM resolution
for home in /etc/skel /home/simple; do
    rc=$home/.config/openbox/rc.xml
    for app in 'class="Chromium"' 'class="firefox-esr"' 'class="DesktopEditors"' 'class="Lutris"' \
               'class="\*ullvad\*"' 'class="steam"' 'title="Simple OS Setup"'; do
        check "window rule $app missing in $rc" "grep -q '<application $app' '$rc'"
    done
    check "rc.xml: XML invalid in $home" "python3 -c 'import sys, xml.dom.minidom as m; m.parse(sys.argv[1])' '$rc' 2>/dev/null"
    check "autostart: VM resolution without fallback in $home" "grep -q 'xrandr -s 1920x1080 .*|| xrandr --auto' '$home/.config/openbox/autostart'"
done
check "spice-vdagentd: udev activation missing" "[ -f /lib/udev/rules.d/70-spice-vdagentd.rules ]"

# Snappiness: picom with short fades for windows only (GLX + VSync, xrender fallback), Openbox without menu/animation delay,
# fast shutdown
check "systemd: DefaultTimeoutStopSec=5s missing" "grep -qx 'DefaultTimeoutStopSec=5s' /etc/systemd/system.conf.d/10-simpleos-timeout.conf"
# the session's programs run under the user manager, which reads user.conf – there 90 s applied (#266)
check "systemd: DefaultTimeoutStopSec=10s for the user manager missing (#266)" \
      "grep -qx '\[Manager\]' /etc/systemd/user.conf.d/10-simpleos-timeout.conf && grep -qx 'DefaultTimeoutStopSec=10s' /etc/systemd/user.conf.d/10-simpleos-timeout.conf"
for home in /etc/skel /home/simple; do
    picom=$home/.config/picom/picom.conf
    # GPU compositing only for changed areas (use-damage), Intel-friendly GLX options – otherwise picom
    # redraws the whole screen all the time (high CPU/GPU load)
    for kv in 'backend = "glx";' 'vsync = true;' 'fading = true;' 'use-damage = true;' 'glx-no-stencil = true;' \
              'glx-no-rebind-pixmap = true;'; do
        check "picom: '$kv' missing in $home" "grep -qxF '$kv' '$picom'"
    done
    check "picom: fading still active in $home" "! grep -q 'fade = true' '$picom'"
    check "autostart: compositor start (simpleos-picom) missing in $home" "grep -qx 'simpleos-picom --start' '$home/.config/openbox/autostart'"
    rc=$home/.config/openbox/rc.xml
    for tag in '<doubleClickTime>200</doubleClickTime>' '<submenuShowDelay>0</submenuShowDelay>' \
               '<submenuHideDelay>0</submenuHideDelay>' '<animateIconify>no</animateIconify>'; do
        check "rc.xml: $tag missing in $home" "grep -qF '$tag' '$rc'"
    done
done

# Orientation: LAN IP in tint2 (tooltip + click), network info (Super+N), fastfetch
check "simpleos-netinfo: shell syntax error" "sh -n /usr/local/bin/simpleos-netinfo"
check "simpleos-netinfo --panel prints nothing" "[ -n \"\$(/usr/local/bin/simpleos-netinfo --panel 2>/dev/null)\" ]"
check "a tool finds, reloads or ends another signed-in account's picom, tint2, xsettingsd or blueman (pgrep/pkill without -u, #274)" \
      "! grep -rnE '(pgrep|pkill) .*-x (picom|tint2|xsettingsd|blueman-applet)' /usr/local/bin /usr/local/lib/simpleos | grep -v -- ' -u '"
check "network info launcher missing" "[ -f /usr/share/applications/simpleos-netinfo.desktop ]"
check "Appearance launcher missing" "grep -qx 'Exec=simpleos-theme --pick' /usr/share/applications/simpleos-appearance.desktop"
# (simpleos-theme --pick: its menu opens – part 25 runs it with the Rofi dummy)
for home in /etc/skel /home/simple; do
    tint2rc=$home/.config/tint2/tint2rc
    check "tint2: network widget missing in $home" "grep -qx 'execp_command = simpleos-netinfo --panel' '$tint2rc'"
    check "tint2: network widget not in panel_items in $home" "grep -qE '^panel_items = [A-Z]*E' '$tint2rc'"
    check "tint2: a click does not open the Wi-Fi menu (absolute path) in $home" "grep -qx 'execp_lclick_command = /usr/local/bin/simpleos-wifi' '$tint2rc'"
    check "tint2: a right-click does not open the network info in $home" "grep -qx 'execp_rclick_command = simpleos-netinfo' '$tint2rc'"
    # Do Not Disturb: its own executor BEFORE the network block (tint2 assigns the Es in order), always in
    # panel_items (it only shows something while DND is on), a click toggles it
    check "tint2: DND icon missing/wrong (command, permanent, click) in $home" \
          "awk '/^#---- Do Not Disturb/,/^#---- Do Not Disturb End/' '$tint2rc' > /tmp/dndblock.\$\$ &&
           grep -qx 'execp_command = /usr/local/bin/simpleos-dnd --panel' /tmp/dndblock.\$\$ && grep -qx 'execp_interval = 0' /tmp/dndblock.\$\$ &&
           grep -qx 'execp_continuous = 1' /tmp/dndblock.\$\$ && grep -qx 'execp_markup = 1' /tmp/dndblock.\$\$ &&
           grep -qx 'execp_lclick_command = /usr/local/bin/simpleos-dnd --toggle' /tmp/dndblock.\$\$; rc=\$?; rm -f /tmp/dndblock.\$\$; [ \$rc -eq 0 ]"
    check "tint2: DND block not before the network block in $home" \
          "[ \$(grep -n '^execp_command = /usr/local/bin/simpleos-dnd --panel' '$tint2rc' | cut -d: -f1) -lt \$(grep -n '^execp_command = simpleos-netinfo --panel' '$tint2rc' | cut -d: -f1) ]"
    check "tint2: DND + sound icon not in panel_items (three Es) in $home" "grep -qE '^panel_items = PTEEE' '$tint2rc'"
    # Sound (1.1.1, #104): the taskbar's own speaker icon instead of volumeicon, between the DND and the network block
    check "tint2: sound icon missing/wrong (command, permanent, clicks) in $home" \
          "awk '/^#---- Sound \\(/,/^#---- Sound End/' '$tint2rc' > /tmp/sndblock.\$\$ &&
           grep -qx 'execp_command = /usr/local/bin/simpleos-volume --panel' /tmp/sndblock.\$\$ &&
           grep -qx 'execp_continuous = 1' /tmp/sndblock.\$\$ && grep -qx 'execp_markup = 1' /tmp/sndblock.\$\$ &&
           grep -qx 'execp_lclick_command = /usr/local/bin/simpleos-volume' /tmp/sndblock.\$\$ &&
           grep -qx 'execp_uwheel_command = /usr/local/bin/simpleos-osd volume up' /tmp/sndblock.\$\$ &&
           grep -qx 'execp_mclick_command = /usr/local/bin/simpleos-osd volume mute' /tmp/sndblock.\$\$; rc=\$?; rm -f /tmp/sndblock.\$\$; [ \$rc -eq 0 ]"
    check "tint2: sound block not between the DND and the network block in $home" \
          "d=\$(grep -n '^execp_command = /usr/local/bin/simpleos-dnd --panel' '$tint2rc' | cut -d: -f1);
           v=\$(grep -n '^execp_command = /usr/local/bin/simpleos-volume --panel' '$tint2rc' | cut -d: -f1);
           n=\$(grep -n '^execp_command = simpleos-netinfo --panel' '$tint2rc' | cut -d: -f1);
           [ -n \"\$d\" ] && [ -n \"\$v\" ] && [ -n \"\$n\" ] && [ \$d -lt \$v ] && [ \$v -lt \$n ]"
    check "autostart: volumeicon still started in $home (#104)" "! grep -qx 'volumeicon &' '$home/.config/openbox/autostart'"
    check "rc.xml: menus still close after a slow click (hideDelay not 1500, #104) in $home" \
          "grep -q '<hideDelay>1500</hideDelay>' '$home/.config/openbox/rc.xml'"
    check "fastfetch: LAN IP (localip) missing in $home" "grep -q '\"type\": \"localip\"' '$home/.config/fastfetch/config.jsonc'"
done
# (XDG_CACHE_HOME: it takes the home folder from the account, not from HOME, and left its cache in the ISO, #272)
check "fastfetch: configuration invalid" "XDG_CACHE_HOME=$VERIFY_TMP/cache fastfetch -c /etc/skel/.config/fastfetch/config.jsonc --logo none --pipe >/dev/null 2>&1"

