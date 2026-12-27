# Maintaining Simple OS

How Simple OS is released and kept alive, written so that someone else *could* take over if needed (issue #94).
Today one person does everything; this page is there so that no step lives only in one head. It contains no secrets.

## 1. What runs on its own, and what doesn't

| | Keeps working without the maintainer? |
|---|---|
| **Debian updates** (security fixes, Firefox ESR, kernel …) on installed systems | **yes** – they come straight from Debian, not from this project |
| Apps from the Software Store (Flathub) | **yes** |
| **New Simple OS editions** (the package `simpleos`) | **no** – only the maintainer can sign them (section 3) |
| The download (ISO) and the website | yes, as long as the GitHub account exists |

So if nothing happens here for a while, installed systems stay safe until Debian 12 support ends (Debian LTS, June
2028). Only new Simple OS features and fixes stop.

One exception: kernel, firmware and microcode come from `bookworm-backports` (pinned, `config/includes.chroot/etc/apt/preferences.d/simpleos-backports.pref`).
When Debian removes that suite from its mirrors (as it did with `buster-backports`), they stay at their last version.
Since 1.2.3 the removed source no longer stops the other updates. Software Updates names it in the log and skips it
(#226). Before 1.2.3 it stopped every update, also the Simple OS edition that could repair it. Moving these systems back
to Debian's own kernel needs a new edition.

## 2. Releasing an edition (1.0.x, 1.x)

The details are in [TESTING.md](../TESTING.md) (checklist) and the developer overview, section
[Updates to new Simple OS editions](DEVELOPING.md#updates-to-new-simple-os-editions). In short:

1. **Plan:** a milestone per release on GitHub (e.g. "1.0.7"), the date in [ROADMAP.md](../ROADMAP.md) and on the
   website's roadmap page. Cadence: bugfix every 2–3 weeks, feature release every 2–3 months (ROADMAP "How we release"); 1.2 is the last feature release of 1.x, after it only bugfixes (ROADMAP "After 1.2").
2. **Work:** everything for the next release on `next` (section 7) – at the moment 1.2.4. `main` is
   pushed only on release day, so it always matches the published edition; `next` is pushed as the work goes on. Close issues when
   the work is done and tested ("done, ships in X.Y.Z"), project board item → Done; things that need real hardware stay
   open with the label `verify`.
3. **Version:** `./tools/release.sh version X.Y.Z`, then `RELEASE_NOTES.md` (it is the release text and the target of
   the installer's "Known issues" button), the "What's new" text (`config/includes.chroot/usr/share/simpleos/whats-new`),
   the ROADMAP table, a TESTING section. `RELEASE_NOTES.md` and "What's new" (all three languages) are about **this
   version only**: the previous version's section moves out, and the new section goes to the top of `CHANGELOG.md`
   (heading "X.Y.Z – not released yet", the date on release day). "What's new" has an "All changes" button for the
   release on GitHub. After the release, remove the version from ROADMAP.md, its TESTING section
   and the website's roadmap page – they only show what is still coming.
4. **Release day:** `git fetch origin` (merge if something was changed on GitHub), `git push`.
5. **Review:** a full code review of what goes out, **before** the ISO is built and before the test on real
   hardware – then one build is enough and the laptop test happens once, on the final ISO. Three passes: (a) every
   line that changed since the last review; (b) the whole diff against the previous release, old and new code side by
   side ("does it still behave the same?"); (c) the release-critical paths in full, changed or not: root helpers and
   polkit, lock and sleep, the update path with its migrations, the installer. Every finding is checked again (run it
   or read both sides) before it becomes an issue. Into this release go only: security, data loss, a regression
   against the previous release, a broken update, boot, sign-in or lock – each with a check in `tests/verify/`.
   Everything else gets an issue in the next milestone. A code fix after the build means a new build and the tests
   of step 7 again.
6. **Build:** `./build_iso.sh` – sudo asks for the password once, at the start; the steps after the build need none,
   so you can leave the computer alone (`sudo ./build_iso.sh` works too). Podman container from `Containerfile`, log
   in `build/build.log`; the verify hook must end with `Simple OS verify: OK`. Then `cd output && sha256sum -c Simple-OS.iso.sha256`. Build as often as
   needed: the package version carries the build time (`X.Y.Z+YYYYMMDDHHMMSS`), so machines installed from an earlier
   test build still get the published build. Careful: `./build_iso.sh --config-only` also rebuilds `output/repo` –
   never run it between the final build and `publish`.
7. **Test:** first `./tools/qemu-test.sh` (#124): it boots the new ISO headless in QEMU, BIOS and UEFI, presses
   Enter in the boot menu and waits for the live session's report on the serial port – the desktop runs and no system
   service failed (about 2–3 minutes per mode, screenshots in `output/qemu-test/`). `publish` refuses an ISO without
   a passed test of both modes. Then TESTING.md – at least a fresh VM install (BIOS and UEFI) and an **update from the
   previous release** through Software Updates (a VM installed from the old ISO).
8. **Publish:** `./tools/release.sh sign && ./tools/release.sh publish` (asks for the key's passphrase). **Every
   release comes with a new ISO** (#114): `publish` marks the release as "latest", and README and website send new
   users to the latest release for the ISO – one without an ISO would leave them without a download. `--no-iso` is
   refused unless `SIMPLEOS_ALLOW_NO_ISO=1` (an emergency hotfix only; then point README, website and the release text
   to the last ISO by hand).
   `publish` creates a draft, uploads the ISO and the signed repository, checks everything, and only then marks it as
   "latest" – from that moment installed systems are offered the new edition. If it stops in between (network), run it
   again: it goes on with the draft and uploads only what is missing. The commit must be on `main`.
   The ISO must be the one that was built together with `output/repo` (`build_iso.sh` records its checksum there). When
   you sign and publish on another computer than the one that built, bring that build's ISO along, with its `.sha256`,
   `Simple-OS.packages.txt` and `output/.qemu-test` – `publish` refuses the ISO of the release before, which may still
   lie in `output/` there.
9. **After publishing:** the website (section 6), close the milestone, an announcement in Discussions → Announcements
   (title "Simple OS X.Y.Z is out", the previous one is the template), thank testers in their issues. Merge `main` into
   `next` and `trixie` (section 7).

Never publish a "latest" release without the repository files – `publish` refuses it, because it would break
"Check for updates" on every installed system.

## 3. The release signing key

Installed systems only accept Simple OS updates signed with this key:

```
Simple OS Release Signing Key   ed25519, created 2026-10-06, does not expire
Fingerprint: F5F7 17EB B8B4 F372 49E6  9022 81DB EC50 266B 69EB
```

- **Public key:** `config/includes.chroot/usr/share/keyrings/simpleos-archive-keyring.asc` (in every image and in the
  package `simpleos`).
- **Private key:** on the maintainer's computer in `~/.local/share/simpleos-release/gnupg`, protected by a
  passphrase. A **backup** of it exists outside that computer (encrypted cloud storage). Where exactly, and the
  passphrase, are never written into this repository.
- **Check the backup** now and then: restore it into an empty directory and sign a test file –
  `SIMPLEOS_GNUPGHOME=/tmp/keytest` + `gpg --import`, `gpg --clearsign`, then delete `/tmp/keytest`.

**Changing the key (rotation)** – only while the old key still exists:

1. Create the new key in a separate `GNUPGHOME` and add its public key **next to** the old one in
   `simpleos-archive-keyring.asc` (one file, both keys).
2. Release that as a normal edition, still signed with the **old** key. Installed systems now trust both keys.
3. Wait until most systems have updated (at least one more release cycle), then sign with the new key and remove the
   old public key in a later release.

**If the private key is lost:** installed systems can no longer get Simple OS updates through Software Updates
(Debian's updates keep working). The only way back is a new key that users install by hand (download the new
keyring package and check its fingerprint against an announcement), or a reinstall from a new ISO. That is why the
backup matters more than anything else in this project.

## 4. Issues, labels, milestones

- **New issue:** reproduce if possible (VM), ask for the report file from Menu → Help → Report a Problem, then label
  and give it a milestone:
  - `bug` – something doesn't work; hotfix if it breaks starting, installing, data, security or Wi-Fi/sound/login,
    otherwise the next bugfix release.
  - `enhancement` + `roadmap` – planned feature, milestone 1.1/1.2/2.0; `idea` – not scheduled (milestone "Ideas").
  - `verify` – needs a check on real hardware; `debian-13` – part of 2.0; `accessibility`; `documentation`.
  - `good first issue` / `help wanted` – for newcomers (section 5).
- **Project board:** "Simple OS Roadmap" (GitHub project 2), Status Todo → In Progress → Done.
- **Questions** belong in Discussions (Q&A), not in issues – move them politely.
- Be kind; the [Code of Conduct](../CODE_OF_CONDUCT.md) applies. Security reports come in privately
  ([SECURITY.md](../SECURITY.md)) – fix them first, publish the details after the release.

## 5. Good tasks for newcomers

No code needed for most of them:

- **Hardware reports:** install on a computer and report what works (issue #49, label `verify`).
- **Docs:** typos, clearer help texts, screenshots for the help pages.
- **Translations** of Simple OS's own tools (German and French since 1.2, `po/`): corrections, a native speaker's check of
  French, or a new language (say which in Discussions).
- Small bugs with the label `good first issue`.

## 6. Website

The website is its own repository, `FreakySneaky787/FreakySneaky787.github.io` (GitHub Pages, plain HTML). After
every release – and only after `publish`, because the links point to the new release:

- `download.html`: version, date, ISO size, SHA-256 (from `output/Simple-OS.iso.sha256`), links to `vX.Y.Z`.
- `index.html`: news, version, "Coming next"; `simple-os.html`: version history row.
- `roadmap.html`: mirrors ROADMAP.md – only what is still coming; a released version is removed (its notes are in
  the GitHub release).

## 7. Branches

- `main` – the published Simple OS 1.x edition on Debian 12. Releases are tagged `vX.Y.Z` on it; it changes only on
  release day (when `next` is merged into it) or for an urgent hotfix.
- `next` – **the branch for the next release**, bugfix or feature release: at the moment **1.2.4** (1.2 was the last feature release of 1.x),
  then the further 1.2.x fixes. Pushed as the work goes on, so others can follow it. Test ISOs are built from it like from `main`
  (the package version carries the build time, so test systems still get the published build later).
  - Release: when `next` is tested (TESTING.md), `git switch main && git merge next` (a fast-forward), then release from
    `main` as in section 2.
  - A hotfix that cannot wait (starting, installing, data, security): on `main`, released, then
    `git switch next && git merge main`.
  - Docs that are already true for the published edition (website links, issue forms) may go to `main` directly.
  - `next` says what it is: it carries the version of the coming release (`./tools/release.sh version 1.1.1`, with its
    "What's new" notes – test ISOs from `next` show "Simple OS 1.1.1"), and a notice at the top of `README.md`
    with a list of what is already done (marker `simpleos-next-branch`; update the list with the work). Before the
    release: write `RELEASE_NOTES.md` for it (the list helps) and remove both – `./tools/release.sh publish` refuses
    otherwise. When `next` starts the following release, both come back.
  - Merging a hotfix (`main`) into `next` conflicts in `usr/lib/os-release`, the installer branding and `whats-new`:
    keep `next`'s version (only its own notes), and add the hotfix to `CHANGELOG.md`.
- `trixie` – Simple OS 2.0 "Rigi" on Debian 13 (ROADMAP "2.0"). Merge `main` into it regularly so fixes are not lost.
  Before 2.0 is published, 1.x systems need their own update channel (ROADMAP, issue #106).

## 8. Accounts and access

- GitHub account `FreakySneaky787`: owns the repository, the releases (= the update channel of every installed
  system: `https://github.com/FreakySneaky787/simple-os/releases/latest/download/`), the website and Discussions.
  Keep two-factor authentication on and the recovery codes in a safe place.
- A fork elsewhere could continue the code, but **not** the updates of already installed systems – they only look at
  this repository's releases and only trust the key in section 3.
