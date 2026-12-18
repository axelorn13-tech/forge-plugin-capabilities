# DJ Simulator: Rave Edition (Roblox)

This is a rave game set on a huge festival mainstage. The stage has a giant arch gateway, a 128-panel LED wall, stepped towers with neon bands, moving-head lights on a truss, lasers, smoke machines, fire jets, confetti cannons and a dancefloor that pulses to the beat.

**DJ:** walk up the stairs to the booth and hold **E** to *Take the Decks*. One player can DJ at a time. The **DJ Control Panel** has:

| Section | Controls |
|---|---|
| Music | 5 tracks (House 124 · Big Room 128 · Trance 140 · **Hardcore 165** · **Gabber 180**); a box to paste any audio ID and LOAD it; stop, volume, BPM, sync beat |
| Lights | Pulse · Chase · Rainbow · Wave · Blackout; 6 colors; strobe and laser toggles |
| FX | Smoke on/off, smoke burst, fire, confetti, **DROP!** (everything at once plus camera shake). Keys: Z fire, X confetti, C smoke, V drop |
| Beat set | The rhythm game. It plays the track for the whole crowd while you hit D F J K on the beat for Hype, which pays out as Cash |

**Ravers:** stand in the crowd while music plays to earn cash every 5 seconds. The DJ also earns for every raver. Use **DANCE** to dance, and **FLASH: OFF** to turn off strobes and white flashes.

Shop upgrades:

| Upgrade | Effect |
|---|---|
| Speakers | +50% cash per beat set, per level |
| Light Rig | +25% hype per hit, per level |
| Pro Decks | unlocks the next track |

## Files

```
default.project.json         Rojo project
src/shared/Config.lua        -> ReplicatedStorage.Shared.Config (asset ids, tracks, upgrades, charts)
src/server/DJServer.server.lua   -> ServerScriptService.DJServer (data, DJ claiming, stage music, show commands, hit validation, shop, crowd payouts)
src/server/StageBuilder.lua      -> ServerScriptService.StageBuilder (builds the mainstage and tags every effect fixture)
src/client/DJClient.client.lua   -> StarterPlayerScripts.DJClient (HUD, track picker, beat game, shop UI)
src/client/ShowClient.client.lua -> StarterPlayerScripts.ShowClient (stage animation for everyone, DJ control panel, dance/flash buttons)
tools/build_place.py         builds DJSimulator.rbxlx, a place file you can open in Studio
assets/                      UI art made with ForgeGUI (style "Neon Club DJ")
```

## Quick start

Run `python3 tools/build_place.py` in this folder. It writes `DJSimulator.rbxlx` with all the scripts in place. Double-click it to open it in Roblox Studio, then press **Play**. Walk up the stairs to the DJ booth on the mainstage and hold **E** to take the decks.

## Setup

1. **Get the code into Studio.** Run `rojo serve` and connect the Rojo plugin. Or create the five scripts by hand at the paths above and paste the code in. Config and StageBuilder must be **ModuleScripts**.
2. **Turn on data saving.** Go to Game Settings > Security and enable *Studio Access to API Services*.
3. **Upload the art.** Upload the PNGs in `assets/` with Studio's Asset Manager or Creator Hub. Then paste the ids into `Config.Images`.
4. **Add audio.** Studio's Toolbox has an Audio tab with Roblox-licensed music; search "hardcore", "techno" or "EDM". Right-click a track, copy its asset ID, and paste it into the DJ panel's ID box to test. Use music you own or licensed audio from the Creator Store. Paste the ids into `Config.Tracks[*].SoundId` and `Config.Sounds`. **Set each track's `BPM` and `Offset`** so they match the song. Otherwise notes won't line up with the beat.
5. **Optional: use your own stage.** Put a model named `MainStage` in Workspace with a part named `DJDesk`. Tag fixtures `LEDPanel`, `MovingHead`, `Laser`, `FireJet`, `SmokeMachine` or `Confetti` (the same way StageBuilder does) and the show animates them.

Every asset id starts as `0`. In that state the game still runs: it falls back to plain shapes and a clock instead of the song, so you can play-test right away.

## How it works

- Charts are generated the same way on server and client from each track's `Seed`, `BPM` and `Density`. Tweak those three values to make new songs.
- Cheating is limited on the server. Only the player holding the decks can run the show or start a beat set, and show commands are rate-limited. Each hit has to match a real note, arrive in order and come at the right time (allowing for ping). Cash is only paid when a set finishes. Quitting early pays nothing.
