# Gathering

A Lua plugin for [MacroQuest](https://macroquest.org/) that automatically finds, navigates to, and picks up ground-spawn items in EverQuest.

## Requirements

- MacroQuest with Lua support
- MQ2Nav plugin (loaded automatically if not active)

## Installation

Copy the `gathering` folder into your MQ2 Lua directory:

```
<MQRoot>/lua/gathering/
```

## Usage

Start the plugin from the MQ2 console:

```
/lua run gathering
```

Then begin gathering:

```
/gather
```

## Commands

| Command | Description |
|---|---|
| `/gather` | Start the gathering loop |
| `/gather stop` | Stop gathering |
| `/gather add <name>` | Add a spawn to the current zone's list |
| `/gather remove <name>` | Remove a spawn from the current zone's list |
| `/gather addglobal <name>` | Add a spawn to the global list (all zones) |
| `/gather removeglobal <name>` | Remove a spawn from the global list |
| `/gather invalidate` | Mark the current target spawn as unreachable and skip it |
| `/gather clear` | Clear all skipped spawns |
| `/gather list` | Print all visible ground spawns in the current zone |
| `/gather help` | Print the command list |

## Configuration

Settings are stored per character in your MQ2 config directory:

```
<MQ2Root>/config/gathering_<SERVER>_<CHARACTER>.ini
```

The file is created automatically on first run. Spawn names are case-sensitive and match the in-game display name of the ground item.

```ini
[global]
SpawnList=Glowing Globe,Ancient Chest

[eastkarana]
SpawnList=Drop12539
```

- **global** — spawns collected in every zone
- **[zonename]** — spawns collected only in that zone (use the zone's short name)

Both lists are merged when gathering starts. Changes made via `/gather add` and `/gather remove` are saved immediately and take effect on the next loop iteration without restarting.

## How It Works

On each loop iteration the plugin:

1. Merges the global and current zone spawn lists
2. Finds the closest valid ground item matching the list
3. Navigates to it using MQ2Nav if outside grab range (18 units)
4. Grabs the item and auto-inventories it
5. If a path cannot be found, the spawn is skipped for the session (cleared with `/gather clear`)

When no matching spawns are present the plugin waits 10 seconds before checking again.

## License

GNU General Public License v3 — see [LICENSE](LICENSE) for details.
