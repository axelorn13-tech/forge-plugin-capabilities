# DJ Simulator (Roblox)

You walk up to the DJ booth and pick a track. Then you hit the four neon pads (**D F J K**, or tap them) as notes reach the line. Hits build **Hype**, and combos multiply it. At the end of the set your Hype is paid out as **Cash**. Spend cash in the Gear Shop:

| Upgrade | Effect |
|---|---|
| Speakers | +50% cash per set, per level |
| Light Rig | +25% hype per hit, per level |
| Pro Decks | unlocks the next track (3 tracks: 124, 128 and 140 BPM) |

## Files

```
default.project.json         Rojo project
src/shared/Config.lua        -> ReplicatedStorage.Shared.Config (asset ids, tracks, upgrades, charts)
src/server/init.server.lua   -> ServerScriptService.DJServer (data, booth, hit validation, shop)
src/client/init.client.lua   -> StarterPlayerScripts.DJClient (HUD, picker, gameplay, shop UI)
tools/build_place.py         builds DJSimulator.rbxlx, a place file you can open in Studio
assets/                      UI art made with ForgeGUI (style "Neon Club DJ")
```

## Quick start

Run `python3 tools/build_place.py` in this folder. It writes `DJSimulator.rbxlx` with all the scripts in place. Double-click it to open it in Roblox Studio, then press **Play**. Walk to the neon desk and hold **E** to start a set.

## Setup

1. **Get the code into Studio.** Run `rojo serve` and connect the Rojo plugin. Or create the three scripts by hand at the paths above and paste the code in. Config must be a **ModuleScript**.
2. **Turn on data saving.** Go to Game Settings > Security and enable *Studio Access to API Services*.
3. **Upload the art.** Upload the PNGs in `assets/` with Studio's Asset Manager or Creator Hub. Then paste the ids into `Config.Images`.
4. **Add audio.** Use music you own or licensed audio from the Creator Store. Paste the ids into `Config.Tracks[*].SoundId` and `Config.Sounds`. **Set each track's `BPM` and `Offset`** so they match the song. Otherwise notes won't line up with the beat.
5. **Optional: use a nicer booth.** Put a model named `DJBooth` in Workspace. Otherwise the server builds a simple neon desk at (0, 2, -20).

Every asset id starts as `0`. In that state the game still runs: it falls back to plain shapes and a clock instead of the song, so you can play-test right away.

## How it works

- Charts are generated the same way on server and client from each track's `Seed`, `BPM` and `Density`. Tweak those three values to make new songs.
- Cheating is limited on the server. A set must start near the booth. Each hit has to match a real note, arrive in order and come at the right time (allowing for ping). Cash is only paid when a set finishes. Quitting early pays nothing.
