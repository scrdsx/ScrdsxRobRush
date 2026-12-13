# Scrdsx Rob Rush

Script for Rob Rush (Roblox, place 134478737307892) on the v7 "Slate" GUI. Built from a full dump of the game (`ScrdsxDumper`).

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/scrdsx/ScrdsxRobRush/main/loader.lua?t=" .. os.time()))()
```

RightShift toggles the menu.

- **Combat:** aimbot (hold key, camera or mouse, FOV circle, wall check, sticky), silent aim (hooks `GunFeel.computeShot`), no spread,
  triggerbot. Targets follow your role: Police -> Criminals, Criminal -> Police (+ options for civilians / other criminals / NPCs).
- **Visuals:** player ESP (boxes, role-coloured plates, health/armor, weapon, state flags, skeleton, tracers, off-screen arrows),
  loot ESP (`RRLootNode` / `RRPickup`), store tags per `LootyMap/Lots` folder (doors open/closed from `RROpen`, loot left).
- **Loot:** quick prompts (hold time 0, no line of sight), auto press, take-all when a container opens, inventory message log.

## What is verified and what is not
Everything above was written from the dump's decompiled client scripts. Nothing has been run in a live game yet.
- Not verified: whether the server accepts shots redirected by silent aim, 0-second loot prompts, or `takeall` without the `flow` calls.
  The server scripts are not in the dump. Turn on "Log inventory messages" and try one feature at a time.
- "OPEN / CLOSED" on store tags is the doors' `RROpen` attribute (a door-mover state), not a confirmed shop-hours flag.
- The server checks your position (`RRACGuardEvent`: "Actions paused - your position could not be checked") and the client sends an `RRPulse`
  heartbeat. This script does not touch either, and has no teleport or speed features.

`python build.py` writes the module list into loader.lua and bundles `dist/ScrdsxRobRush.lua`.
