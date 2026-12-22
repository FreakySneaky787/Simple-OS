"""Why an installation failed, from apt's or Flatpak's English output (#204: five keyword lists had drifted apart –
Software Store, Software Center, SOS Bridge, Software Updates, Setup Wizard; "failed to fetch" or "unable to connect"
were known to some only, two compared case-sensitively). One list, case ignored; each tool says it in its own words.

    reason(text) -> "space" | "network" | "auth" | "lock" | "flathub" | None

Shell tools: printf '%s' "$out" | /usr/local/lib/simpleos/progress-filter --reason   (prints the reason or nothing)
Space before network, and never the bare word "network": Flatpak lists an app's permissions ("network") on every
installation, otherwise every failure would read "no internet"."""

SPACE = ("min-free-space", "no space left", "not enough space", "not enough free space", "not enough disk space",
         "no usable temporary directory",    # Python's tempfile on a full disk
         "enough free space")    # apt: "You don't have enough free space in /var/cache/apt/archives/."
# "couldn't resolve": libcurl (Flatpak); "… in name resolution": glibc
NETWORK = ("could not resolve", "couldn't resolve", "temporary failure resolving", "temporary failure in name resolution",
           "failed to fetch", "could not connect", "unable to connect", "failed to connect", "network is unreachable",
           "timeout was reached")
AUTH = ("not authorized", "not allowed", "dismissed")    # polkit: "Request dismissed"
LOCK = ("could not get lock", "unable to acquire", "is locked by another process")
FLATHUB = ("no remote",)


def reason(text):
    t = (text or "").lower()
    for name, keys in (("space", SPACE), ("network", NETWORK), ("auth", AUTH), ("lock", LOCK), ("flathub", FLATHUB)):
        if any(k in t for k in keys):
            return name
    if "flathub" in t and "not found" in t:
        return "flathub"
    return None
