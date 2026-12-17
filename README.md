![Living Leonida — The story ends. Your crew sticks around.](living-leonida.svg)

# Living Leonida

Find Brian at the marina during the day or in his backyard after work. Drop by Stockport and you might hear Andrea and Karim arguing about a radio. Walk up, press **Talk**, and take someone along for the ride. They have their own loadouts, outfits, and will tag along and defend when you get into trouble.

**[Download Living Leonida 0.4.0](Living-Leonida-0.4.0.zip?raw=true)** · [Install](#installation) · [Meet the crew](#meet-the-crew) · [Controls](#controls)

## Installation

This private build runs in GTA VI free roam on Windows with **VODKA**, **VISE** and the VISE script libraries. The development setup uses game build **1.0.2.1**. The download includes the mod only. (Not tested on other ports but should work just the same)

1. Close the game. Back up any existing `crew.luau`, `stockport_probe.luau` and `crew_assets` in your VODKA `scripts` folder.
2. Download **Living-Leonida-0.4.0.zip** above and extract it. Copy its **scripts** folder into the VODKA folder, merging it with the existing folder. Check that you have `Vodka/scripts/crew.luau` and `Vodka/scripts/crew_assets/`.
3. Start free roam and open the **Crew** App on the in-game phone. You should see nine names. Select Brian and press **Down** on his card to try a waypoint.

The ZIP contains the matching custom portraits, 53 outfit previews and four custom menu sounds. The separate Luau files in this repository are for reviewing the source. Leave the **optional** folder aside for a normal installation.

## Meet the crew

| Character | Where to find them | Outfit previews |
| --- | --- | ---: |
| Raul | Stockport, downstairs | 21 |
| Andrea | Stockport, upstairs | 21 |
| Brian | Marina from 9 AM to 6 PM, backyard otherwise | 11 |
| Felipe | Stockport, downstairs | — |
| Karim | Stockport, upstairs | — |
| Nicole | Stockport, upstairs | — |
| Vicki | Delights | — |
| Pilot Pete | Use his Crew waypoint outdoors | — |
| Dre'Quan | Follow his Crew waypoint and enter the building | — |

Residents appear when you get close or enter their building. They walk between local stops occasionally stopping to do things like check their phones, smoke, talk, and pause when you approach. At Stockport, nearby crew members can greet each other or trade subtitled remarks. The room script restores the planning interior on your first visit. 

## Controls

| Action | Keyboard | Controller |
| --- | --- | --- |
| Browse crew or outfits | ↑ / ↓ | D-pad up / down |
| Select | Enter or Shift | A |
| Back | Backspace or R | B |
| Set a waypoint on a supported card | ↓ | D-pad down |

**In person** — Stand within about two metres of someone and use **Talk**. Close your phone first.

**By phone** — Pick **Call**. For Raul, Andrea and Brian, choose an outfit to place the call. The mod remembers the selection. If you're driving, stop to let your companion catch up. Select **Send home** on their card to dismiss them.

## Troubleshooting

- **No Crew tile?** Check `vise.log` for `crew: loaded: 9 in the crew`. Check that VISE includes `ui_kit`, `ui_kit_draw`, `game_ui`, `npc_director`, `world_nav`, `vehicle_helpers`, `vise_helpers` and `prompt_helpers` under `scripts/lib`, plus `scripts/examples/ui_kit_examples/contact.png`.
- **Someone missing?** Finish any active mission, step away from their exact spawn point and check their card. A downed companion can be unavailable for ten minutes.
- **Empty Stockport room?** Inside the building, hold the grave accent key and tap **7** to toggle the planning room. The residents need the restored room active.
- **Optional locker** — `optional/hq_locker.luau` is an experimental selector for owned inventory. It does not reproduce the full trunk loadout screen. Leave it disabled if you encounter instability.
- **Uninstall** — Close the game, remove the two installed scripts and the mod's `crew_assets` folder, then restore any backups. Remove the optional locker script if you installed it.

### Build notes

The repository tracks a private snapshot of the Crew scripts and Stockport changes. The ZIP excludes the game, runtime, SDK, saves, logs and development backups. Keep this build private while asset permissions are unverified.

**ZIP SHA-256**  
`67d4cc5790dc26cc99ea9a255d7ec0de58b0cdb0d0d2f635dabfebbef30f5627`



## Copyright and affiliation

Living Leonida is an independent, unofficial single-player mod. It is not affiliated with, sponsored by or endorsed by Rockstar Games or Take-Two Interactive.

The Luau scripts in this project are mod code written for VISE. The package does not include Rockstar's game scripts, game executables, source code or game asset archives. You must supply your own lawfully acquired copy of Grand Theft Auto VI. The mod references characters, locations and other content from that installation at runtime.

The download includes character portraits, outfit previews and menu sounds. Some previews are cropped from in-game screenshots. Rockstar Games, Take-Two Interactive and their respective rights holders retain all rights to their trademarks, characters, artwork and other game content. This project claims no ownership of that material and grants no permission to redistribute it.

See [Rockstar Games' single-player mod policies and guidelines](https://support.rockstargames.com/articles/5NVOAYjcTomO8v6SX2k76k/pc-single-player-mods).
