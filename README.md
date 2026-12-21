![Living Leonida — The story ends. Your crew sticks around.](living-leonida.svg)

# Living Leonida

Find Brian at the marina during the day or in his backyard after work, where Lori keeps the house running. Catch Cal leaning on the bar at the Rusty Anchor. Drop by Stockport and you might hear Andrea and Karim arguing about a radio. Walk up, press **Talk**, and take someone along for the ride. They carry their own guns and wear their own outfits. They back you up when you draw on someone and fight with you when it goes loud.

**[Download Living Leonida 0.8.0](Living-Leonida-0.8.0.zip?raw=true)** · [Install](#installation) · [Meet the crew](#meet-the-crew) · [Backup](#backup) · [Relationships](#relationships-and-fees) · [Abilities](#abilities) · [Niko's contracts (beta)](#nikos-contracts-beta) · [Controls](#controls) · [What's new](#whats-new-in-080)

## Installation

This mod runs in GTA VI free roam on Windows with **VODKA**, **VISE** and the VISE script libraries. It's built and tested on game build **1.0.2.1** with **VISE 0.9.1**. The download includes the mod only. It hasn't been tested on other ports but should work the same.

> **Use VISE 0.9.1 or later.** VISE 0.8.0 can't spawn people, so your crew never show up on it. VISE 0.9.0 fixed that, and 0.9.1 adds the bank deposits the mod uses for payments.

1. Close the game. Back up any existing `crew.luau`, `stockport_room.luau` and `crew_assets` in your VODKA `scripts` folder. Updating from an earlier version? Just copy over it: your crew's progress is kept.
2. Download **Living-Leonida-0.8.0.zip** above and extract it. Copy its **scripts** folder into the VODKA folder, merging it with the existing folder. Check that you have:
   - `Vodka/scripts/crew.luau` and `Vodka/scripts/stockport_room.luau`
   - `Vodka/scripts/crew_assets/`
   - `Vodka/scripts/lib/cash.luau`
   - eleven `Vodka/scripts/lib/leonida_*.luau` files. The mod is now split into these, and crew needs all of them.
3. Start free roam and open the **Crew** app on the in-game phone. Select Brian and press **Down** on his card to try a waypoint.

The ZIP contains custom portraits for everyone, 192 outfit previews, the app icon, seven custom menu, money and message sounds, and the `cash` library the fees and payments use. The separate Luau files in this repository are for reviewing the source. Leave the **optional** folder aside for a normal installation.

## Meet the crew

| Character | Where to find them | Fee to bring along | Outfit previews |
| --- | --- | ---: | ---: |
| Raul | Stockport, downstairs | $12,000 | 21 |
| Andrea | Stockport, upstairs | $10,000 | 21 |
| Brian | Marina from 9 AM to 6 PM, backyard otherwise | Free | 11 |
| Lori | Brian's house, usually in the yard | Free | 10 |
| Felipe | Stockport, downstairs | $7,000 | 10 |
| Karim | Stockport, upstairs | $5,000 | 18 |
| Nicole | Stockport, upstairs | $7,000 | 12 |
| Vicki | Delights | $1,200 | 13 |
| Pilot Pete | Use his Crew waypoint outdoors | $5,000 | 3 |
| Dre'Quan | Follow his Crew waypoint and enter the building | $1,500 | 33 |
| Cal | The Rusty Anchor | Free | 37 |
| Niko | Messages only, see [Niko's contracts (beta)](#nikos-contracts-beta) | — | 3 |

Residents appear when you get close or enter their building. They walk between local stops, stop to check their phones, smoke or talk, and pause when you walk up. They also look for spots the game itself sets aside for people, up to about 45 metres away, and move between them to lean on a bar or a wall. Brian, Lori, Cal, Pete, Dre'Quan and Vicki each have places of their own to use. Crew members near you, at their spots or along for the ride, greet each other and trade voiced remarks. They talk less while they're walking with you. The room script (`stockport_room.luau`) restores the planning interior on your first visit.

## Backup

Your crew follow your lead, so sneaking in stays quiet until you decide otherwise.

- **Draw your gun** and they draw theirs a few seconds later. Put it away and they put theirs away too.
- **Aim at someone, or hold up a store,** and everyone with you covers the people around your target. They hold their fire.
- **They spread out.** Each one stands a few metres from the person they're covering, so the room is covered. With two or more along, one of them watches the door you came in by.
- **Fire,** and they go for your target. They also fight back whenever someone shoots at you.
- **Lower your gun** for a few seconds and they stand down and fall back in with you.

In a car, everyone gets their own seat and keeps it, a pickup's bed included. They stay in until you get out or send them home.

## Relationships and fees

Everyone has a relationship with you, shown on their Crew card: **Acquaintance**, **Associate**, **Friend**, **Close friend** and **Family**. Brian, Lori and Cal start as friends; everyone else starts as an acquaintance.

- **It grows** when you call them, when you stop for a chat in person, and with time spent together.
- **It drops** when they go down while they're with you.
- **Bringing someone along costs a fee** from your bank, shown on their card's button. The fee drops as you get closer: 10% off as an associate, 20% as a friend, 40% as a close friend, and 80% as family. If you cancel the call, or a mission starts before they arrive, the fee comes back.

Your crew are tough but not invincible. They have twice a normal person's health, a headshot won't drop them instantly, you can't hurt them, and they heal up between fights. If they do go down, they're in hospital for ten minutes.

## Abilities

Karim, Andrea, Felipe and Raul can each do something for you, wherever they are. Open the **Abilities** tab at the top of the Crew app to see who has one and whether it's ready. Each card shows what the ability does, its cost and its cooldown.

Every ability works from the start. Until you're **Friends**, each use costs double, and the card shows what it will cost once you are. Money comes from your bank.

| Who | Ability | What it does | Each use as a friend (before) | Cooldown |
| --- | --- | --- | ---: | ---: |
| Karim | **Lose a star** | Scrambles police dispatch and takes a star off. At one star he wipes you from the police system, so it stays off. | $1,000 a star, $2,000 for the last ($2,000 / $4,000) | 1 minute |
| Andrea | **Clear description** | Once you've lost the cops, she gets your description out of police records, so officers stop recognising your face and outfit. | $3,000 ($6,000) | 5 minutes |
| Felipe | **Clean plates** | Once you've lost the cops, he swaps the plates and gets your vehicle off the police hot list, so officers stop recognising it. | $2,500 ($5,000) | 5 minutes |
| Raul | **Raul's cut** | Always on while he's with you: money you earn comes with 20% on top (10% until you're friends). Nothing to press. | Free | None |

The line above the button says what the ability will do right now and what it costs, or why it can't be used yet (not wanted, still on cooldown, during a mission, not enough in the bank). A notification confirms each use and what you paid. Raul's cut counts money you earn ($100 or more at a time); moving money between your wallet, bank and stash doesn't count.

## Niko's contracts (beta)

> **Beta:** Niko's contracts are new and still being worked on. Expect rough edges, and please report anything odd along with your `vise.log`.

Niko doesn't come along. He works through the **Messages** tab in the Crew app, an encrypted line the crew use for work. New messages appear in the bottom-right corner of the screen with their own sound, even with the phone away, and don't stop you moving. Select **Call** on Niko's card to open his thread.

Every so often he offers a hit, with the pay in the offer. Take it and a red circle on the map marks where the target was last seen. Find him inside it and he's marked. Once he's down, Niko gets word to you and pays into your bank when the heat dies down: about 15 seconds later, or as soon as you lose the cops. If the target gets away, you take too long or you die, the job is off. One job at a time.

## Controls

| Action | Keyboard | Controller |
| --- | --- | --- |
| Browse crew or outfits | ↑ / ↓ | D-pad up / down |
| Switch between the Crew, Abilities and Messages tabs | ← / → | D-pad left / right |
| Move between a card's buttons | ↑ / ↓ | D-pad up / down |
| Select | Enter or Shift | A |
| Back | Backspace or R | B |
| Set a waypoint on a supported card | ↓ | D-pad down |

**In person:** stand within about two metres of someone and use **Talk**. Close your phone first.

**By phone:** pick **Call** (it shows the fee, if there is one), then choose an outfit to place the call. The mod remembers the selection. If you're driving, stop to let your companion catch up. Select **Send home** on their card to dismiss them.

## Troubleshooting

- **No Crew tile?** Check `vise.log` for `crew: loaded: 12 in the crew`. Check that `scripts/lib` has the eleven `leonida_*.luau` files and `cash.luau` from the ZIP, and VISE's own `ui_kit`, `ui_kit_draw`, `game_ui`, `npc_director`, `world_nav`, `vehicle_helpers`, `vise_helpers` and `prompt_helpers`.
- **Other phone mods installed?** The phone has a limited number of free slots for mod apps. With more mod apps than free slots, VISE adds a **Next Page** tile: tap it to page through the mod apps, Crew included. With only one free slot, the mod apps take turns in it instead: move the selection off that slot and back to switch.
- **Called someone and they never arrive?** If the call is called off with "can't make it right now", your VISE version can't spawn people (VISE 0.8.0 can't). Your fee is refunded. Update to VISE 0.9.1.
- **Someone missing?** Finish any active mission, step away from their exact spawn point and check their card. A downed companion can be unavailable for ten minutes.
- **Empty Stockport room?** Inside the building, hold the grave accent key and tap **7** to toggle the planning room. The residents need the restored room active.
- **Optional locker:** `optional/hq_locker.luau` is an experimental selector for owned inventory. It doesn't reproduce the full trunk loadout screen. Leave it disabled if you run into instability.
- **Grey outfit picture or a letter instead of a portrait?** VISE has a small shared memory budget for pictures. The app frees older pictures and tries again. If it persists, check `vise.log` for `not loaded: out_of_memory` and remove other scripts that load pictures.
- **Uninstall:** close the game, remove `crew.luau`, `stockport_room.luau`, the `crew_assets` folder and the `leonida_*.luau` files from `scripts/lib`, then restore any backups. Leave `scripts/lib/cash.luau` if another mod uses it. Remove the optional locker script if you installed it.

## What's new in 0.8.0

- **Backup** — the crew draw when you draw, cover the room when you aim at someone or hold up a store, spread out with one on the door, hold fire until you shoot, and put their guns away when you do.
- **Lori joins the crew** — Brian's wife, at home in the yard. Free to bring along, with 10 outfits.
- **Niko's contracts (beta)** — Niko is in the Crew list now, on the encrypted line only. He offers paid hits through the new **Messages** tab, with search areas on the map and payment once the heat dies down.
- **Messages tab and notifications** — new messages appear at the bottom right of the screen with their own sound, without stopping you.
- **Felipe's Clean plates** — gets your vehicle off the police hot list.
- **Ability prices** — no more one-off unlocks. Every ability works from the start at double price until you're friends, and the cards show cost and cooldown on their own lines.
- **Payments go through BuckMe** — fees come out of your bank and payouts go into it as real bank transactions (VISE 0.9.1). When BuckMe can't take more at your point in the story, the rest is paid as cash.
- **Livelier hangouts** — Brian (home and marina), Lori, Cal, Pete, Dre'Quan and Vicki find standing spots up to 45 metres away and move between them.
- **Car rides** — with four or more along, everyone keeps their own seat, a pickup's bed included, and stays in until you get out.
- **Less chatter on the move** — companions walking with you no longer greet you every few seconds.
- **Pictures** — when the picture memory is full, portraits and outfit previews free the oldest pictures instead of failing to load.
- **Under the hood** — the script is split into `crew.luau` and eleven `leonida_*.luau` files in `scripts/lib`. Install them all.

## What's new in 0.7.0

- **Abilities** — Karim takes stars off your wanted level, Andrea clears the police's description of you, and Raul adds 20% to what you earn while he's with you.
- **Abilities tab** — a new tab at the top of the Crew app lists just the crew members with abilities and whether each one is ready.
- **Money sounds** — a register sound when money leaves your bank, and a chime when Raul's cut comes in.
- **Fixes** — the app frees its outfit picture when VISE reloads the script, so outfit pictures don't go grey after reloads.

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

The repository tracks a snapshot of the Crew scripts and Stockport changes: `crew.luau` and `stockport_room.luau` at the top, and the mod's library files in `lib/`.

**ZIP SHA-256 (0.8.0)**  
`afa1b8fd67a14b0db118c3c8fee181efd58235c9ef293d235b732b324274212a`

## Copyright and affiliation

Living Leonida is an independent, unofficial single-player mod. It is not affiliated with, sponsored by or endorsed by Rockstar Games or Take-Two Interactive.

The Luau scripts in this project are mod code written for VISE. The package does not include Rockstar's game scripts, game executables, source code or game asset archives. You must supply your own lawfully acquired copy of Grand Theft Auto VI. The mod references characters, locations and other content from that installation at runtime.

The download includes custom character portraits, outfit previews and menu sounds. Previews are cropped from in-game screenshots. Rockstar Games, Take-Two Interactive and their respective rights holders retain all rights to their trademarks, characters, artwork and other game content. This project claims no ownership of that material and grants no permission to redistribute it.

See [Rockstar Games' single-player mod policies and guidelines](https://support.rockstargames.com/articles/5NVOAYjcTomO8v6SX2k76k/pc-single-player-mods).
