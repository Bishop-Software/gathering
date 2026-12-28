# Gathering

A Lua plugin for [MacroQuest](https://macroquest.org/) that automatically finds, navigates to, and picks up ground-spawn items in EverQuest.

## Requirements

- MacroQuest with Lua support
- MQ2Nav plugin (loaded automatically if not active)

## Installation

Download the zip from the [latest release](https://github.com/Bishop-Software/gathering/releases/latest) and copy its `gathering` folder into your MQ Lua directory:

```text
<MQRoot>/lua/gathering/
```

### Upgrading

Run `/gather stop` on every character, replace the `gathering` folder, then start the script again. Your config file is kept, because it is in a different folder. Check the [changelog](CHANGELOG.md) for anything else to do.

## Usage

Start the plugin via:

```text
/lua run gathering
```

Then begin gathering:

```text
/gather
```

## Commands

### Control

| Command | Description |
| --- | --- |
| `/gather` | Start the gathering loop |
| `/gather stop` | Stop gathering and end the script. Use `/lua run gathering` to start it again |
| `/gather pause` | Pause gathering (stops movement and item grabbing, can be resumed) |
| `/gather resume` | Resume gathering from paused state |

### Configuration

| Command | Description |
| --- | --- |
| `/gather add <name>` | Add a spawn to the current zone's list |
| `/gather remove <name>` | Remove a spawn from the current zone's list |
| `/gather addglobal <name>` | Add a spawn to the global list (all zones) |
| `/gather removeglobal <name>` | Remove a spawn from the global list |

### Utility

| Command | Description |
| --- | --- |
| `/gather status` | Show current state, active target, spawn list size, invalidated count, and session item totals |
| `/gather invalidate` | Mark the current target spawn as unreachable and skip it |
| `/gather clear` | Clear all skipped spawns |
| `/gather reload` | Reload settings and spawn lists from the config file |
| `/gather list` | Print all visible ground spawns in the current zone |
| `/gather help` | Print the command list |

## Settings Configuration

Settings are stored per server in your MacroQuest config directory:

```text
<MQRoot>/config/gathering_<SERVER>.ini
```

The file is created automatically on first run. Spawn names are case-sensitive and match the in-game display name of the ground item. Any missing keys are added automatically with defaults on the next load.

```ini
[global]
SpawnList=Glowing Globe,Ancient Chest
GrabDistance=18
RetryWait=10
MaxDistance=0

[eastkarana]
SpawnList=Drop12539
```

Items that MacroQuest has no name for show up as `Drop12539/18`. The first number is the kind of item, and the second belongs to that one spawn. Use `Drop12539` or just `12539` to collect all of them.

- **global** — spawns collected in every zone
- **[zonename]** — spawns collected only in that zone (use the zone's short name)

Both lists are merged when gathering starts. Changes made via `/gather add` and `/gather remove` are saved immediately and take effect on the next loop iteration without restarting.

Characters on the same server share the file and can change it at the same time. A running character picks up another's changes when it zones, changes a list itself, or runs `/gather reload`. Use `/gather reload` after editing the file by hand, too.

### Global Settings

| Key | Default | Description |
| --- | --- | --- |
| `GrabDistance` | `18` | How close (in units) the bot must be to grab an item. Also the navigation stop distance. Maximum `19`; MacroQuest can't click items 20 or more units away. |
| `RetryWait` | `10` | Seconds to wait between scans when no matching spawns are visible. |
| `MaxDistance` | `0` | Skip spawns further than this many units away, in a horizontal straight line. `0` disables the limit. |

## Architecture

The plugin uses a **coroutine-based asynchronous design** to keep the command handler responsive while gathering runs continuously:

- **Main Event Loop** — The top-level loop in `init.lua` checks for commands and resumes the gathering coroutine on each MQ iteration
- **Gathering Coroutine** — A long-running task that searches for spawns, navigates, and grabs items, yielding control back to the main loop on each iteration
- **Non-blocking Commands** — All `/gather` commands return immediately; pause/resume state is checked during coroutine execution

This design ensures that you can pause, resume, or stop gathering at any time without delays, and commands remain responsive even during long pathfinding operations.

### File Organization

- **init.lua** — Main entry point, command handler, and gathering loop orchestration
- **util/spawns.lua** — Spawn detection and item interaction logic
- **util/navigation.lua** — Wrapper around MQ2Nav for movement and pathfinding
- **util/fileutils.lua** — Settings and spawn lists
- **util/ini.lua** — INI file access that is safe when several characters share a file
- **util/utils.lua** — Helper functions for string/table manipulation

## How It Works

On each loop iteration the plugin:

1. Finds the ground item on the configured spawn list with the shortest run from you, ignoring any beyond `MaxDistance` (if set)
2. Navigates to it using MQ2Nav if outside grab range (`GrabDistance` units)
3. If the item disappears mid-navigation (grabbed by someone else), navigation is cancelled immediately
4. If the bot arrives but is still out of grab range, it retries with a tighter stop distance
5. If still out of grab range after the retry, the spawn is skipped until you zone or use `/gather clear`
6. Grabs the item, confirms it reached the cursor, and auto-inventories it; after 3 failed grabs the spawn is skipped until you zone or use `/gather clear`
7. If an item has no path but others do, it is skipped for 3 minutes; if nothing has a path, the plugin keeps checking

When no matching spawns are present the plugin waits `RetryWait` seconds before checking again. Changing the spawn list, `/gather clear`, or zoning makes it check right away.

### Zone Changes

When you change zones the plugin automatically:

- Clears the invalid spawn list (spawns marked unreachable are forgotten)
- Reloads the config so zone-specific spawn lists take effect immediately

No restart or `/gather clear` is needed after zoning.

### Pause and Resume

Pausing is fully safe and responsive:

- `/gather pause` immediately stops the gathering loop without attempting to grab the current target
- Navigation is halted gracefully
- `/gather resume` continues from where you left off
- The pause state is checked before every action, ensuring no items are grabbed while paused

The bot also pauses automatically in these situations, and resumes on its own when the condition clears:

- **Combat** — navigation stops immediately when you enter combat, including when something attacks you
- **Death** — gathering halts while you are dead
- **Bags full** — stops until inventory space is available
- **Item on cursor** — stops until the cursor is cleared
- **No navmesh** — stops until MQ2Nav has a mesh loaded for the zone

### Status

`/gather status` prints a full snapshot of the current session:

```text
=========== Gathering Status ===========
  Version:     1.1.1
  State:       Running
  Zone:        eastkarana
  Spawn list:  3 configured
  Invalidated: 1 currently skipped
  Target:      Glowing Globe  dist: 42.17
  Collected:   7 total this session
               Glowing Globe x5
               Ancient Chest x2
========================================
```

The state is `Running`, `Paused`, `Stopped`, or the reason for an automatic pause: `In Combat`, `Dead`, `Bags Full`, `Item On Cursor` or `No Navmesh`.

Item counts reset when the script is reloaded or you start a new `/lua run gathering` session.

### Logging

When targeting a spawn, the plugin logs detailed information:

```text
Going for spawn: <item name> at location: <X>, <Y>, <Z> distance: <dist>
```

This helps you monitor what the plugin is doing and diagnose any navigation or spawn detection issues.

## Troubleshooting

### Plugin doesn't load

- Verify MacroQuest is installed and running EverQuest
- Ensure the `gathering` folder is in `<MQRoot>/lua/`
- Check that you're using `/lua run gathering` (not just `/lua gathering`)

### Bot stops gathering

- If your bags are full the bot automatically pauses and prints a message — free up inventory space and it will resume on its own
- If you enter combat or die the bot automatically pauses and stops navigation — it resumes on its own when combat ends or you're alive again
- If `MaxDistance` is set and all visible spawns are beyond that distance, the bot will wait and retry as if no spawns are present
- If a script error stops gathering, the error is printed; use `/gather` to start again
- Use `/gather status` to check the current state

### Items aren't being picked up

- Use `/gather list` to see if ground items are visible to the plugin
- Verify spawn names in your config match the names in `/gather list` exactly (case-sensitive). For names like `Drop12539/18`, `Drop12539` is enough
- Use `/gather invalidate` if the plugin keeps trying the same unreachable spawn
- Check the console output for "Going for spawn" messages to see what the plugin is targeting

### MQ2Nav errors

- MQ2Nav is loaded automatically, but verify it's enabled: `/plugin MQ2Nav`
- Ensure navigation is available in the current zone
- If only some items have no path, they are skipped for 3 minutes and the plugin moves on to the next target

### Configuration not updating

- Changes via `/gather add`/`remove` are saved to disk immediately
- Verify your config file exists in `<MQRoot>/config/gathering_<SERVER>.ini`
- Check file permissions if you're having trouble saving

## Development

The tests run the real script against a mocked `mq` module, so they don't need EverQuest. Run them from the repository root with LuaJIT, the Lua version MacroQuest uses:

```text
luajit tests/run.lua
```

## Branches and Releases

- **develop** — the default branch. Start `feature/*` and `fix/*` branches here and open pull requests back to it.
- **main** — released code only. Every merge into it publishes a release.

To release:

1. Create `release/x.y.z` from `develop`.
2. Set `version` in `init.lua` and add a `## x.y.z` section to `CHANGELOG.md`. That section becomes the release notes.
3. Open a pull request to `main` and merge it with a merge commit. GitHub Actions tags `vx.y.z` and publishes the zip.
4. Open a pull request from `main` to `develop` and merge it with a merge commit.

For an urgent fix, do the same from a `hotfix/x.y.z` branch created from `main`.

## License

GNU General Public License v3 — see [LICENSE](LICENSE) for details.
