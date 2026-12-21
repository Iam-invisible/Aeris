# Aeris

Aeris, formerly Wisp, is a native WebKit browser for macOS 15.4 and later. Start with tabs, navigation, private windows, bookmarks, history, downloads, basic settings and a Mods store.

**Start browsing** skips every optional download. Choose **Get** during setup for Spaces, Shields or Passwords, or add them later from Mods. If you prefer another provider, the Extensions section accepts Chrome Web Store links. Compatibility depends on WebKit.

## Download Aeris

**[Download Aeris Preview 4 for Mac](https://github.com/Iam-invisible/Aeris/releases/download/v0.1.0-preview.4/Aeris-macOS.zip)** · Apple silicon and Intel

This testing build is signed with Apple Development and has **not been notarized**. macOS may block the browser or its native mods. See the [release notes and checksum](https://github.com/Iam-invisible/Aeris/releases/tag/v0.1.0-preview.4).

Unzip the download and drag Aeris into Applications. You only need the ZIP. The Mods store downloads the individual files when you choose Get.

**Using Preview 1, 2 or 3?** Install Preview 4 before downloading mods. The earlier package links have been retired.

**Check for updates** from the Aeris menu or Settings. Choose **What’s New** to read the notes for your version. The revised Preview 4 checks GitHub automatically while a regular window is active. Turn this off in Settings. Choose **Update** to download, verify and install the next release. Aeris restarts with your windows and tabs. Private windows open with fresh private sessions. Save unsent work before updating. macOS may ask for approval. If you have an earlier Preview 4, download this ZIP once to get one-click updates.

**Upgrading from Wisp?** Quit Wisp before opening Aeris. Bookmarks, history and the password vault keep their original locations. Open Mods → Installed and choose Update for any packages that need it. Older full-browser windows and locked Spaces do not migrate.

## Build from source

[Download the source](https://github.com/Iam-invisible/Aeris/archive/refs/heads/main.zip) or clone the repository. A notarized installer is pending. For a local build, use Xcode 26 or later, XcodeGen and a local Apple Development signing identity for native mods. The build script uses Homebrew if XcodeGen is missing.

```sh
scripts/run.sh
```

Quit Aeris first. The script builds and runs a temporary copy until you quit. It shares your browser profile and leaves the installed app alone. For a build without launching, use `scripts/build.sh` or `scripts/build.sh Release`. Each replaces its own ZIP in `build/`. The scripts discard compiler intermediates after each run, so subsequent builds can take longer.

A local Debug build reads packages from `build/mods-Debug`. Distribution builds fetch one package at a time from a versioned GitHub Release. The app checks each download against its own catalog. Pausing a mod keeps its file. Uninstalling it removes the file and preserves work such as notes and saved logins. Recommendations use installed mods on your Mac.

This preview uses a smaller browser interface. Some earlier tools have simpler controls and some still need to be ported. Review [what’s included and what carries over](docs/MODS.md) before switching from an older build.

[Testing and mod packaging](docs/MODS.md) · [Signing and releases](docs/RELEASING.md) · [Roadmap](docs/ROADMAP.md) · [Contributor notes](AGENTS.md)
