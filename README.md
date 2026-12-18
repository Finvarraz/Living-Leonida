![Living Leonida — The story ends. Your crew sticks around.](living-leonida.svg)

# Living Leonida

Find Brian at the marina during the day or in his backyard after work. Catch Cal leaning on the bar at the Rusty Anchor. Drop by Stockport and you might hear Andrea and Karim arguing about a radio. Walk up, press **Talk**, and take someone along for the ride. They have their own loadouts, outfits, and will tag along and defend when you get into trouble.

**[Download Living Leonida 0.6.0](Living-Leonida-0.6.0.zip?raw=true)** · [Install](#installation) · [Meet the crew](#meet-the-crew) · [Relationships](#relationships-and-fees) · [Controls](#controls) · [What's new](#whats-new-in-060)

## Installation

This mod runs in GTA VI free roam on Windows with **VODKA**, **VISE** and the VISE script libraries. The development setup uses game build **1.0.2.1** and **VISE 0.6.2**. The download includes the mod only. (Not tested on other ports but should work just the same)

> **VISE 0.8.0 can't spawn people,** so on 0.8.0 your crew never show up. Stay on **VISE 0.6.2** for now. The fix is already merged into VISE ([letilav0/VISE#325](https://github.com/letilav0/VISE/pull/325)) and should arrive in its next release.

1. Close the game. Back up any existing `crew.luau`, `stockport_room.luau` and `crew_assets` in your VODKA `scripts` folder. Updating from an earlier version? Just copy over it: your crew's progress is kept. **Delete the old `stockport_probe.luau`** from `scripts`; it's now `stockport_room.luau`.
2. Download **Living-Leonida-0.6.0.zip** above and extract it. Copy its **scripts** folder into the VODKA folder, merging it with the existing folder. Check that you have `Vodka/scripts/crew.luau`, `Vodka/scripts/stockport_room.luau`, `Vodka/scripts/crew_assets/` and `Vodka/scripts/lib/cash.luau`.
3. Start free roam and open the **Crew** App on the in-game phone. You should see ten names. Select Brian and press **Down** on his card to try a waypoint.

The ZIP contains custom portraits for everyone, 179 outfit previews, the app icon, four custom menu sounds and the `cash` library the recruit fees use. The separate Luau files in this repository are for reviewing the source. Leave the **optional** folder aside for a normal installation.

## Meet the crew

| Character | Where to find them | Fee to bring along | Outfit previews |
| --- | --- | ---: | ---: |
| Raul | Stockport, downstairs | $12,000 | 21 |
| Andrea | Stockport, upstairs | $10,000 | 21 |
| Brian | Marina from 9 AM to 6 PM, backyard otherwise | Free | 11 |
| Felipe | Stockport, downstairs | $7,000 | 10 |
| Karim | Stockport, upstairs | $5,000 | 18 |
| Nicole | Stockport, upstairs | $7,000 | 12 |
| Vicki | Delights | $1,200 | 13 |
| Pilot Pete | Use his Crew waypoint outdoors | $5,000 | 3 |
| Dre'Quan | Follow his Crew waypoint and enter the building | $1,500 | 33 |
| Cal | The Rusty Anchor | Free | 37 |

Residents appear when you get close or enter their building. They walk between local stops occasionally stopping to do things like check their phones, smoke, talk, and pause when you approach. They also seek out spots the game itself sets aside for people, up to about 20 metres away, to lean on a bar or a wall. Crew members near you, at their spots or along for the ride, greet each other and trade voiced remarks. The room script (`stockport_room.luau`) restores the planning interior on your first visit. 

## Relationships and fees

Everyone has a relationship with you, shown on their Crew card: **Acquaintance**, **Associate**, **Friend**, **Close friend** and **Family**. Brian and Cal start as friends; everyone else starts as an acquaintance.

- **It grows** when you call them, when you stop for a chat in person, and with time spent together.
- **It drops** when they go down while they're with you.
- **Bringing someone along costs a fee** from your bank, shown on their card's button. The fee drops as you get closer: 20% off as a friend, 40% as a close friend, and 80% as family. If you cancel the call, or a mission starts before they arrive, the fee comes back.

Your crew are tough but not invincible. They have twice a normal person's health, a headshot won't drop them instantly, you can't hurt them, and they heal up between fights. If they do go down, they're in hospital for ten minutes.

## Controls

| Action | Keyboard | Controller |
| --- | --- | --- |
| Browse crew or outfits | ↑ / ↓ | D-pad up / down |
| Select | Enter or Shift | A |
| Back | Backspace or R | B |
| Set a waypoint on a supported card | ↓ | D-pad down |

**In person** — Stand within about two metres of someone and use **Talk**. Close your phone first.

**By phone** — Pick **Call** (it shows the fee, if there is one), then choose an outfit to place the call. The mod remembers the selection. If you're driving, stop to let your companion catch up. Select **Send home** on their card to dismiss them.

## Troubleshooting

- **No Crew tile?** Check `vise.log` for `crew: loaded: 10 in the crew`. Check that VISE includes `ui_kit`, `ui_kit_draw`, `game_ui`, `npc_director`, `world_nav`, `vehicle_helpers`, `vise_helpers` and `prompt_helpers` under `scripts/lib`, and that `scripts/lib/cash.luau` from the ZIP is there.
- **Other phone mods installed?** The phone has a limited number of free slots for mod apps. With more mod apps than free slots, VISE adds a **Next Page** tile: tap it to page through the mod apps, Crew included. With only one free slot, the mod apps take turns in it instead: move the selection off that slot and back to switch.
- **Called someone and they never arrive?** If the call is called off with "can't make it right now", your VISE version can't spawn people (VISE 0.8.0 can't). Your fee is refunded. Use VISE 0.6.2 until the next VISE release.
- **Someone missing?** Finish any active mission, step away from their exact spawn point and check their card. A downed companion can be unavailable for ten minutes.
- **Empty Stockport room?** Inside the building, hold the grave accent key and tap **7** to toggle the planning room. The residents need the restored room active.
- **Optional locker** — `optional/hq_locker.luau` is an experimental selector for owned inventory. It does not reproduce the full trunk loadout screen. Leave it disabled if you encounter instability.
- **Grey outfit picture or a letter instead of a portrait?** VISE has a small shared memory budget for pictures. The app frees what it can and tries again; if it persists, check `vise.log` for `not loaded: out_of_memory` and remove other scripts that load pictures.
- **Uninstall** — Close the game, remove the two installed scripts and the mod's `crew_assets` folder, then restore any backups. Leave `scripts/lib/cash.luau` if another mod uses it. Remove the optional locker script if you installed it.

## What's new in 0.6.0

- **Relationships** — everyone has a relationship level with you, from Acquaintance to Family, shown on their Crew card. It grows as you call them, chat and spend time together. Brian and Cal start as friends.
- **Recruit fees** — bringing most of the crew along now costs money from your bank, and gets cheaper the closer you are. Brian and Cal are free.
- **Tough, but not invincible** — the crew can go down now. They have twice a normal person's health, survive headshots, heal between fights, and can't be hurt by you. Going down sends them to hospital and costs you some relationship.
- **More chatter, everywhere** — crew near you talk to each other wherever you are, not only at Stockport, and even mid-activity.
- **Messages that don't freeze you** — the mod's messages now use the game's objective line at the bottom of the screen, which doesn't stop you moving.
- **Round app icon** — the Crew tile now matches the phone's own app icons.
- **Fixes** — a call that can't be completed is called off and refunded instead of staying "on the way" forever.
- **Renamed** — `stockport_probe.luau` is now `stockport_room.luau`. Delete the old file when you update.

## What's new in 0.5.0

- **Cal joins the crew** — find him at the Rusty Anchor.
- **Everyone has outfits now** — portraits and outfit previews for all ten, 179 previews in all.
- **The crew act alive** — residents seek out the game's own spots within about 20 metres and lean, smoke, drink or use their phone there.
- **Smoother car rides** — with three or more companions, each one goes straight to their own seat instead of climbing out to shuffle seats.
- **Voiced chatter only** — the subtitled remarks at Stockport are gone; the crew still trade voiced lines.
- **Fixes** — long bios no longer overlap the waypoint hint, and outfit pictures and portraits recover when the picture memory is full.
- **Smaller download** — outfit previews are now JPEGs, so the ZIP is 12 MB.

### Build notes

The repository tracks a snapshot of the Crew scripts and Stockport changes. 

**ZIP SHA-256 (0.6.0)**  
`c41c116ea9991d0f9bf76565b7ff7455d79fdf95b0d7fdec34371f46e7e9e75d`



## Copyright and affiliation

Living Leonida is an independent, unofficial single-player mod. It is not affiliated with, sponsored by or endorsed by Rockstar Games or Take-Two Interactive.

The Luau scripts in this project are mod code written for VISE. The package does not include Rockstar's game scripts, game executables, source code or game asset archives. You must supply your own lawfully acquired copy of Grand Theft Auto VI. The mod references characters, locations and other content from that installation at runtime.

The download includes custom character portraits, outfit previews and menu sounds. Previews are cropped from in-game screenshots. Rockstar Games, Take-Two Interactive and their respective rights holders retain all rights to their trademarks, characters, artwork and other game content. This project claims no ownership of that material and grants no permission to redistribute it.

See [Rockstar Games' single-player mod policies and guidelines](https://support.rockstargames.com/articles/5NVOAYjcTomO8v6SX2k76k/pc-single-player-mods).
