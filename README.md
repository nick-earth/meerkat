<p align="center"><img src="docs/icon.png" width="128" alt="Meerkat icon"></p>

<h1 align="center">Meerkat</h1>

<p align="center">A lookout for your dev servers, in the menu bar.</p>

<p align="center">
  <a href="https://github.com/nick-earth/meerkat/releases/latest"><img src="https://img.shields.io/github/v/release/nick-earth/meerkat?label=download&color=e4663a" alt="Latest release"></a>
  <a href="https://github.com/nick-earth/meerkat/actions/workflows/check.yml"><img src="https://github.com/nick-earth/meerkat/actions/workflows/check.yml/badge.svg" alt="Check"></a>
  <a href="https://github.com/nick-earth/meerkat/attestations"><img src="https://img.shields.io/badge/build-attested-2ea44f" alt="Build attested"></a>
  <img src="https://img.shields.io/badge/macOS-15%2B-555" alt="macOS 15 or later">
  <a href="LICENSE"><img src="https://img.shields.io/badge/licence-MIT-555" alt="MIT licence"></a>
  <a href="https://github.com/sponsors/nick-earth"><img src="https://img.shields.io/badge/sponsor-GitHub-db61a2?logo=githubsponsors&logoColor=white" alt="Sponsor on GitHub"></a>
  <a href="https://ko-fi.com/nickearth"><img src="https://img.shields.io/badge/Ko--fi-support-FF5E5B?logo=ko-fi&logoColor=white" alt="Support on Ko-fi"></a>
</p>

Meerkat keeps a lookout in your menu bar: one meerkat for each dev server running on your Mac, up to five. A new one pops up when a server starts and ducks down when it stops, a busy one does a little hop, and with nothing running one just peeks over the edge. Click it to see every server with its port, folder, uptime, memory and processor use. From there you can open it in your browser, show its folder or stop it.

It lives only in the menu bar, with no window or Dock icon, and opening the panel never takes focus from the app you're in.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/panel-dark.png">
    <img src="docs/panel-light.png" width="388" alt="Meerkat's panel listing four dev servers with their ports, tools, uptime and memory, and two other listening processes">
  </picture>
</p>

## Install

Download `Meerkat.dmg` from the [latest release](https://github.com/nick-earth/meerkat/releases/latest), open it and drag Meerkat to Applications. Needs macOS 15 or later.

Meerkat is signed with a Developer ID and notarized by Apple, so it opens without a security warning. To keep it running, right-click its menu bar icon and turn on **Open at Login**.

## Updates

On its second launch Meerkat asks once whether to check for updates. If you say yes, it looks once a day; you can change that, or check now, from the menu you get by right-clicking the menu bar icon. When there's a new version, a small window opens to show what's new, and you can install it, leave it for later or skip that version. It installs with one click, but only if the download is signed with Meerkat's Developer ID, notarized by Apple and newer than the copy you have.

## Privacy

Meerkat collects nothing: no accounts, analytics or tracking. It reads your own processes on your Mac and only goes online to check for updates, if you allow it.

## Check a download

Every release from 1.0.1 on is built from its tag by GitHub Actions, never on a personal Mac, and GitHub records which commit and workflow made each file. (1.0.0 was built and signed on the developer's Mac, as its release notes say.) To check that a download came from this repository's code:

```bash
gh attestation verify Meerkat.dmg --repo nick-earth/meerkat
```

Each release's notes also list the files' SHA-256 checksums.

## Build

```bash
./build.sh           # build/Meerkat.app
./build.sh install   # build and copy to /Applications
```

Needs the Command Line Tools (`xcode-select --install`). With Xcode 26 or later installed too, the icon also gets its dark and tinted versions for macOS 26. To see what Meerkat would show without opening it:

```bash
build/Meerkat.app/Contents/MacOS/Meerkat --list
```

To run the checks (updates can't be faked, Stop only touches the process it found, the menu bar item keeps its size), and to redraw the README pictures:

```bash
./test.sh
Tools/snapshot/snapshot.sh
```

## Release

```bash
./release.sh 1.0.2
```

This tags `main` and pushes the tag. GitHub Actions then asks for the release to be approved, builds, signs and notarizes Meerkat, records where the files came from and makes a draft release with `Meerkat.dmg` (for people) and `Meerkat.zip` (for the updater). Read the draft and publish it.

GitHub runs the checks on every pull request and every push to `main`, and scans the code with CodeQL.
