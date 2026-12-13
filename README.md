# Astralis

![banner](docs/image.png)

Server emulator for Stella Sora. Astralis is not affiliated with the game's
publisher or developers.

Based on the original [Astralis](https://git.xeondev.com/nyan/astralis) by nyan.
This project keeps its [GNU AGPL v3](LICENSE) license and notices.

## Compatibility

Recruitment uses the `2.0.0.154` client tables for all 78 banners, including
Kaede, Leafia, and their featured Discs. Kaede and Labor of Love were tested
in the Steam client, including duplicate conversion, upgrades and a fresh
login. Other systems still use a mix of earlier client tables.

You also need [Asterism](https://git.xeondev.com/nyan/asterism) to redirect the
client to the local server.

## Features

The main supported systems are:

- Recruitment, including beginner banners, rewards, and collection progress.
  Normal pulls always award a five-star card and use the featured pool when
  available.
- Character levels, advancement, skills, talents, and potentials
- Disc strengthening, promotion, and limit breaks
- Ascension runs, combat rooms, events, shops, records, and rewards
- Daily and weekly missions, activity rewards, achievements, and progression
- Monolith Research and supported Research Project rewards
- Handbook and gallery unlocks, including the newer decor gallery
- Accounts, profiles, formations, and basic friend state
- Shop listings, daily rewards, gem conversion, monthly cards, packages, and
  in-game purchases

Real-money gem and monthly-card purchases are disabled by default. Packages grant
their configured rewards directly. Real-money purchases require a client patch
that handles the Steam payment callback.

## Known limitations

- Fate Cards and Cataclysm Survivor are not implemented.
- Dorm, potential presets, partner-trace details, and some activity systems are
  only partially implemented or acknowledged for client compatibility.
- Some advanced Monolith Research effects and Ascension events need refinement.
- Daily missions use 10 fixed entries and 2 rotating entries. The official
  rotation formula is unknown.
- Missions for unsupported systems will not progress.
- Affinity tasks are listed, but their progress is not tracked.
- Use individual upgrades and tier-ups for Trekkers and Discs. Quick Tier-Up
  can display level 0 until you log in again.
- Character emblems are not implemented.
- Some `2.0.0.154` shop packages and events are missing.

## Installation

### Prebuilt binaries

Download the latest build from the [release page](https://github.com/pepestunaa/server/releases),
extract it, and run both server executables.

### Automatic setup

Windows PowerShell:

```powershell
irm https://github.com/pepestunaa/server/raw/branch/main/scripts/install.ps1 | iex
```

Linux:

```sh
curl -fsSL https://github.com/pepestunaa/server/raw/branch/main/scripts/install.sh | sh
```

After installation, start Astralis with `scripts/start.cmd` on Windows or
`scripts/start.sh` on Linux. Use the matching `update` script to update it.

### Manual setup

Requirements: Git and Zig `0.16.0`.

```sh
git clone --depth=1 https://github.com/pepestunaa/server.git
cd astralis
zig build -Doptimize=ReleaseSafe serve-all
```

The SDK server listens on `127.0.0.1:20001` and the game server listens on
`127.0.0.1:20002` by default. To build without starting the servers:

```sh
zig build -Doptimize=ReleaseSafe
```

The servers can also be started separately with `run-sdk-server` and
`run-game-server`. Addresses and other settings are configured in
`servers/sdk/config.zon` and `servers/game/config.zon`. Player data is stored in
`store`.

## Documentation

See the [technical documentation](docs/README.md) for contributor information.

## Support

Report bugs in the [issue tracker](https://github.com/pepestunaa/server/issues).
Include reproduction steps, expected and actual behavior, logs, and the Astralis
and Asterism versions you are using.

You can also ask for help in the [Reversed Rooms Discord server](https://discord.xeondev.com/).

Focused pull requests are welcome. For larger changes, open an issue first.
