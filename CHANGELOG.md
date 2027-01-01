# Changelog

Versions follow [Semantic Versioning](https://semver.org) from 4.2.1 on: MAJOR.MINOR.PATCH, where PATCH is for fixes, MINOR for new features that keep working with earlier versions, and MAJOR for changes that don't.

## 4.2.1
Wuber2.0's version numbers now follow semantic versioning and continue from Wuber 4.2.0, the version it is based on. This release holds everything from 0.0.5; nothing changes in the game.

## 0.0.5
A new **Farm** tab for Warlocks: where to farm Soul Shards at your level.

- **Farm tab**, between Trips and Drive. Only Warlocks of level 10 and up see it.
- **The aim: mobs 8 levels under you, but never grey.** A Soul Shard only drops from a mob that gives experience, so when 8 levels under would be grey, the aim moves up to the lowest level that still gives experience. The tab shows the aim and how many Soul Shards are in your bags.
- **The best zones for that level**, nearest first (up to six), each with its level range and a **Map** button that opens the world map on it. "Open the map on the best zone" opens the top one.
- **Your faction's zones and contested zones by default.** Switch on "Show hostile zones" to include the other faction's zones too.
- The mail a driver asks for now has the subject "Wuber2.0".
- An update followed by /reload (without restarting the game) says to restart when the backup channels' file is not loaded yet.

## 0.0.4
Drivers now warn each other about riders who leave without paying.

- **Unpaid rides are shared between drivers.** When a rider you summoned leaves the group owing the fare and gets blocked for it (by Wuber2.0, or by your click on "Left after the summon"), other Wuber2.0 drivers learn who it was, how much and when. If that rider then asks one of them for a summon, the driver gets a toast, and the rider's row tooltip says so too. Reports from two or more drivers make it a warning. The driver still decides whether to summon.
- **Only real rides count.** A report is made only for a rider Wuber2.0 saw being summoned and leaving with the fare unpaid, never for a block typed by hand. Reports count only from drivers with at least 10 verified summons, at most 3 a day from one driver, and each one lapses after 30 days. Only the driver who made a report can take it back.
- **Reports are taken back by themselves** when you unblock the rider, or when the ride is marked as paid.
- **Riders are told.** A rider who was reported sees it in their own chat: who reported it, how much, and that mailing the gold to that driver settles it (the report goes once the driver marks the ride as paid).
- **New setting** on the Driving page: "Sharing unpaid rides with other drivers" (on). Switch it off and your reports are taken back, and you see none from others.
- Group Finder: the listing note reads "Wuber2.0 summons to …" (it said Wuber2.0 twice).
- Translations: compound words read "Wuber2.0-…" again, and the Express theme and the auto-accept help are translated.

## 0.0.3
WarlockExpress is now **Wuber2.0**.

- New name everywhere: the addon folder is `Wuber2`, the title is Wuber2.0, the chat commands are `/w2` and `/wuber2`, and settings are saved in `Wuber2DB`. Settings saved by WarlockExpress 0.0.1 or 0.0.2 don't carry over. Remove the old `WarlockExpress` folder from `Interface\AddOns` before installing.
- Backup channels are renamed `Wuber2AH`, `Wuber2BH`… (Horde) and `Wuber2AA`, `Wuber2BA`… (Alliance). 0.0.1 and 0.0.2 used the old `WExpress` names, so update to find other players on the backup channels. Wuber's own channels are unchanged.
- New wordmark and splash badge.
- Releases now come from github.com/WarlockExpress/Wuber2.0.

## 0.0.2
- Leaner build: a feature that isn't ready yet is switched off for now.
- Settings: the help text of "Auto-accept my driver's invite" is simpler.

## 0.0.1
First release of WarlockExpress, based on Wuber 4.2.0.

- Works on the Wuber network: requests from Wuber and Wyft players reach WarlockExpress drivers, and WarlockExpress riders see their drivers.
- New backup channels: `WExpressAH`, `WExpressBH`… (Horde) and `WExpressAA`, `WExpressBA`… (Alliance). WarlockExpress players keep finding each other when Wuber's channels are locked, full or down.
- New default theme, *Express*: shadowflame purple with fel-green and soulfire-gold highlights. New icon, splash, header and wordmark.
- New name everywhere: `/wx` and `/wexpress`, its own saved settings (`WExpressDB`) and its own key bindings.
- Wuber's "a newer version is out" notice is off. WarlockExpress releases are published on GitHub.
