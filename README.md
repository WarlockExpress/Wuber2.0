# Wuber2.0

**Warlock summons on demand.** Wuber2.0 is a World of Warcraft addon that lets you call a Warlock summon the way you would call a ride: see which Warlocks are online, where they are and what they charge, and book one with a click. Warlocks can drive too: the Drive tab runs a queue, invites riders, opens the trade for the fare and keeps a small ledger.

Wuber2.0 is a fork of [Wuber](https://github.com/WuberAddon/wuber) (GPL-3.0). It works on the same network, so it gets **every request from Wuber and Wyft players too**. It adds its own backup channels, so Wuber2.0 players still find each other when Wuber's channels are locked, full or down.

Summons are paid for in game gold between players. Wuber2.0 never takes or moves gold by itself, and never sends a chat line without a click of yours, except the optional auto-reply a driver switches on.

## What is different from Wuber
- **One network, more requests.** Wuber2.0 speaks Wuber's protocol (prefix `WUBER`, protocol level 4.2.0) on Wuber's own channels. Wuber and Wyft riders see Wuber2.0 drivers, and Wuber2.0 sees their drivers and requests.
- **Backup channels.** Besides Wuber's channels, Wuber2.0 holds one hidden `Wuber2` channel per faction while you use it: `Wuber2AH`, `Wuber2BH`, `Wuber2CH`… (Horde) and `Wuber2AA`, `Wuber2BA`… (Alliance). Every channel message is copied there. A name that is passworded, refuses you or stays silent is skipped for 30 minutes, and the next letter is used. The code is in `Wuber2/Net/Express.lua`.
- **A new look.** The default theme is *Express*: shadowflame purple with fel-green and soulfire-gold highlights, with new icon and art. The other themes are still in Settings, Window, Theme.
- **Farm tab for Warlocks.** Shows where to farm Soul Shards: zones with mobs 8 levels under you (never grey), your faction's and contested zones (hostile ones with a switch), each with a button that opens the map on it.
- **Drivers warn each other.** A rider who leaves without paying, and is blocked for it, is reported to other Wuber2.0 drivers. If that rider asks them for a summon, they see it. Reports count only from real rides and experienced drivers, lapse after 30 days, and are taken back when the rider is unblocked or the ride is paid. The setting is on the Driving page.
- **Its own name.** Type `/w2` or `/wuber2`. Saved data is `Wuber2DB`, so Wuber2.0 keeps its own settings.

Run only one of Wuber, Wyft or Wuber2.0 at a time: they answer the same requests.

## Install
1. Download `Wuber2-<version>.zip` from the [Releases](https://github.com/WarlockExpress/Wuber2.0/releases) page.
2. Unzip it so that the folder `Wuber2` sits inside your game's `Interface\AddOns` folder.
3. Start the game, tick Wuber2.0 on the AddOns list and type `/w2`.

Coming from WarlockExpress 0.0.1 or 0.0.2? Delete the old `WarlockExpress` folder first. Wuber2.0 is the same addon under its new name, but it keeps its settings in a new place, so set it up once more.

Useful commands: `/w2 drive`, `/w2 price`, `/w2 ping`, `/w2 map`, `/w2 minimap`, `/w2 status`, `/w2 tips`, `/w2 why`, `/w2 bug`, `/w2 test`.

## Run the checks
The tests run the whole addon against a fake copy of the game's API. You need Lua 5.1 (not LuaJIT) and Python 3.

    lua5.1 tools/check.lua                       # syntax, globals and bytecode
    lua5.1 tests/run.lua "express:"              # only tests whose name contains the text
    WUBER_LUA=lua5.1 bash tools/suite-par.sh .   # the whole suite in parallel shards (WUBER_SHARDS=n for fewer)

## Releases
Releases are built by GitHub Actions (`.github/workflows/release.yml`). Push a tag `v<version>`, for example `v0.0.1`. The workflow checks that the tag matches `## Version` in `Wuber2/Wuber2.toc` and `W.APP_VERSION`. It then runs the checks, builds `Wuber2-<version>.zip` and publishes a GitHub release with the notes from `CHANGELOG.md`. You can also start it by hand from the Actions tab (Run workflow, with a version).

## Layout
- `Wuber2/`: the addon (Core, Net, Drive, UI, FX, Theme, Media).
- `tests/`: the fake game (`tests/harness.lua`) and the tests.
- `tools/`: checks, and the scripts that draw the textures (`tools/brand/make_art.py` draws Wuber2.0's own art).
- `lab/`: an in-game test addon for what only the real game can show.

## Licence and credits
GNU General Public License, version 3 only (GPL-3.0-only; see `LICENSE`). Wuber2.0 is based on Wuber by Anita Lift. See `NOTICE` for what was changed and for the third-party material (Inter font, SIL OFL 1.1). Wuber2.0 is not made, endorsed or supported by the Wuber authors or by Blizzard Entertainment. World of Warcraft is a trademark of Blizzard Entertainment, Inc.
