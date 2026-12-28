# Changelog

## 1.1.1

27 December 2026

### Fixed

- Items that MacroQuest has no name for, such as `Drop12539/18`, are now collected. The number after the slash belongs to that one item, so an entry like `Drop12539` never matched. `Drop12539`, `Drop12539/18` and `12539` now all match every item of that kind. Existing entries start working without changes.

## 1.1.0

27 December 2026

Gathering now picks the item with the shortest run, recovers from problems that used to stop it silently, and is safe to use on several characters at once.

### Before you upgrade

- Run `/gather stop` on **every** character, replace the `gathering` folder, then start the script again. A character still running 1.0.0 can overwrite the others' spawn lists.
- Your config file works as it is.

### New

- The next item is the one with the shortest run, so walls, detours and height count.
- `/gather reload` re-reads the settings and spawn lists. Use it after changing a list on another character or editing the file by hand.
- Gathering also pauses when something attacks you, when there is an item on your cursor, and when the zone has no navmesh.
- Unknown commands, a missing spawn name and a failed save print a message.

### Changed

- An item with no path is skipped for 3 minutes instead of until you zone.
- An item that can't be picked up is skipped after 3 tries, and failed tries no longer count as collected.
- `RetryWait` is now in real seconds. It used to depend on your frame rate.
- `GrabDistance` can be at most 19, because MacroQuest can't click items 20 or more units away.

### Fixed

- Gathering no longer stops silently when someone else takes the item, when you zone during a run, or after `/gather invalidate`. If an error does stop it, the error is printed and `/gather` starts it again.
- The pauses for combat, death and full bags now last until they clear, and stop a run in progress.
- Characters on the same server no longer overwrite each other's changes to the shared config file.
- Spaces after commas in `SpawnList` no longer stop items from matching.
- A config file without a `[global]` section no longer stops the script from starting.
- MQ2Nav loads automatically when it isn't already running.
- `/gather stop` during a pickup no longer leaves the item on your cursor.

## 1.0.0

31 May 2026

First stable release. See the [release page](https://github.com/Bishop-Software/gathering/releases/tag/v1.0.0) for its features.
