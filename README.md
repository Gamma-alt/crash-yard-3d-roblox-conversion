# Crash Yard for Roblox

A Roblox (Luau) port of *Crash Yard 3D*.

## Fastest way: build and open the place file
Run `python3 tools/build_place.py`. It writes **CrashYard.rbxlx** from the scripts in `src/`.
Open that file in Roblox Studio (File > Open from File), then press **Play**.

## Or add the scripts to your own place
| File | Create this in Studio | Name it | Put it in |
|---|---|---|---|
| src/CrashYardShared.lua | ModuleScript | `CrashYardShared` | ReplicatedStorage |
| src/CrashYardServer.server.lua | Script | `CrashYardServer` | ServerScriptService |
| src/CrashYardClient.client.lua | LocalScript | `CrashYardClient` | StarterPlayer > StarterPlayerScripts |

Paste each file's contents into the matching script. The names must match exactly.

Settings:
- Game Settings > Avatar: use **R15** (the default). Ragdolls and punch/kick swings need it.
- Workspace > **StreamingEnabled = off**, so the mini-map can show every gas station.
- Delete the default Baseplate. The script builds its own ground.
- Optional: Game Settings > Security > **Enable Studio Access to API Services** saves each player's cash between visits.

## Controls
W A S D drive / walk, Space handbrake, Shift run, E get in / out, Q bail out,
J or left click punch, K or right click kick, F refuel at a pump, T roadside assist,
mouse wheel zoom, R start over, H help.
