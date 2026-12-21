# Simple OS – for sed -f: a menu.xml without the block "Install Simple OS" (it belongs to the live session only).
# The one definition (#223) for simpleos-post-install, simpleos-live, the edition tool and the build (build_deb.sh,
# check_skel_merge.sh, managed_history.py: the installed copy of a menu is recognized by this very result).
/simpleos-installer-begin/,/simpleos-installer-end/d
