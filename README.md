![Living Leonida — The story ends. Your crew sticks around.](living-leonida.svg)

# Living Leonida

Find Brian at the marina during the day or in his backyard after work, where Lori keeps the house running. Catch Cal leaning on the bar at the Rusty Anchor. Drop by Stockport and you might hear Andrea and Karim arguing about a radio. Walk up, press **Talk**, and take someone along for the ride. They carry their own guns and wear their own outfits. They back you up when you draw on someone, empty the registers while you hold the room, and fight with you when it goes loud. Leave them alone for a while and they'll text you to hang out.

**[Download Living Leonida 0.10.0](Living-Leonida-0.10.0.zip?raw=true)** · [Install](#installation) · [Meet the crew](#meet-the-crew) · [Hanging out](#hanging-out) · [Texts](#texts-and-pickups) · [Backup](#backup) · [Robberies](#robberies) · [Relationships](#relationships-and-fees) · [Abilities](#abilities) · [Niko's contracts (beta)](#nikos-contracts-beta) · [Controls](#controls) · [What's new](#whats-new-in-0100)

## Installation

This mod runs in GTA VI free roam on Windows with **VODKA**, **VISE** and the VISE script libraries. It's built and tested on game build **1.0.2.1** with **VISE 0.9.1**. The download includes the mod only. It hasn't been tested on other ports but should work the same.

> **Use VISE 0.9.1 or later.** VISE 0.8.0 can't spawn people, so your crew never show up on it. VISE 0.9.0 fixed that, and 0.9.1 adds the bank deposits the mod uses for payments.

1. Close the game. Back up any existing `crew.luau`, `stockport_room.luau` and `crew_assets` in your VODKA `scripts` folder. Updating from an earlier version? Just copy over it: your crew's progress and messages are kept. If you've written [your own chats](#write-your-own-chats), keep a copy of `scripts/lib/leonida_chats.luau` first, as updating replaces it. That file hasn't changed since 0.9.0, so you can put your copy straight back.
2. Download **Living-Leonida-0.10.0.zip** above and extract it. Copy its **scripts** folder into the VODKA folder, merging it with the existing folder. Check that you have:
   - `Vodka/scripts/crew.luau` and `Vodka/scripts/stockport_room.luau`
   - `Vodka/scripts/crew_assets/`
   - `Vodka/scripts/lib/cash.luau`
   - nineteen `Vodka/scripts/lib/leonida_*.luau` files. The mod needs all of them.
3. Start free roam and open the **Crew** app on the in-game phone. Select Brian and press **Down** on his card to try a waypoint.

The ZIP contains custom portraits for everyone, 201 outfit previews, the app icon, seven custom menu, money and message sounds, and the `cash` library the fees and payments use. The separate Luau files in this repository are for reviewing the source. Leave the **optional** folder aside for a normal installation.

## Meet the crew

| Character | Where to find them | Fee to bring along | Outfit previews |
| --- | --- | ---: | ---: |
| Raul | Stockport, downstairs | $12,000 | 21 |
| Andrea | Stockport, upstairs | $10,000 | 21 |
| Brian | Marina from 9 AM to 6 PM, backyard otherwise | Free | 11 |
| Lori | Brian's house, usually in the yard | Free | 10 |
| Mandy | Her place in Key Lento | $500 | 9 |
| Felipe | Stockport, downstairs | $7,000 | 10 |
| Karim | Stockport, upstairs | $5,000 | 18 |
| Nicole | Stockport, upstairs | $7,000 | 12 |
| Vicki | Delights | $1,200 | 13 |
| Pilot Pete | Use his Crew waypoint outdoors | $5,000 | 3 |
| Dre'Quan | Jack of Hearts, Upstairs Studio | $1,500 | 33 |
| Cal | The Rusty Anchor | Free | 37 |
| Niko | Messages only, see [Niko's contracts (beta)](#nikos-contracts-beta) | — | 3 |

Residents appear when you get close or enter their building. They walk between local stops, stop to check their phones, smoke or talk, and pause when you walk up. They also look for spots the game itself sets aside for people, up to about 45 metres away, and move between them to lean on a bar or a wall. Brian, Lori, Mandy, Cal, Pete, Dre'Quan and Vicki each have places of their own to use. Crew members near you, at their spots or along for the ride, greet each other and trade voiced remarks. They talk less while they're walking with you. The room script (`stockport_room.luau`) restores the planning interior on your first visit.

## Hanging out

- **Talk to them.** Walk up to someone who's with you and talk, and they answer in their own voice.
- **Share a drink.** Hold a drink close to someone who's with you and press **Give**. They take it and drink it in their own time.
- **Dance.** Start dancing and everyone with you joins in where they stand, in the same style with moves of their own. Stop, and they fall back in with you.
- **Go to a club.** Stay around one spot for a few seconds and they settle in too: a free stool, sofa or place at the bar, or a drink, a smoke or a gentle dance where they stand. It has to be a club with people dancing or a DJ. A quiet bar doesn't count.
- **Take a boat out.** They come aboard boats and yachts with you. Stop the boat and stand around on deck, and they fish, drink, smoke or sit down.

They get up and come along when you move on, or if a fight starts.

## Texts and pickups

Cal and Brian text you when they're not with you: to go fishing, shoot some bottles, take a boat out, grab a beer at the Rusty Anchor, or just to complain. There are 59 chats so far.

- **Reply** from the **Messages** tab of the Crew app. Pick one of up to three answers. What you say changes what they say next, and some answers bring you closer.
- **Go get them, or call them over.** Tell someone you'll pick them up and they wait for you somewhere within about a mile, marked on your map with a route. Pull up next to them or walk over and they come along. Rather not drive? Call them from **Contacts** instead. They give up after 15 minutes.
- **They remember what you did.** Some texts only come after a robbery together, a hospital stay, a few drinks or a night of dancing.
- **No spam.** One chat at a time, 25 to 45 minutes apart, and never during a mission. Invites to hang out come round again once someone has sent you all of theirs. Everything else comes once.
- **Jason and Lucia each have their own phone.** The app follows whoever you're playing, with separate messages for each. Contracts, relationships, abilities and outfits are shared.

### Write your own chats

Every chat is plain text in `scripts/lib/leonida_chats.luau`, and any crew member can have some. The top of the file explains it all. Save it while the game is running and it's picked up right away; anyone with you goes home when that happens.

```
=== cal_example
from: cal
hangout: yes

you busy?
> Nah what's up
   let's get out of here
   > I'll come get you
      ok sending you the location
      [pickup]
   > Come to me
      k call me
> Yeah
   all good, later
```

To try one straight away, put its name on the `test:` line near the top of the chats. A mistake in one chat only leaves out that chat, and the game tells you which line it's on.

## Backup

Your crew follow your lead, so sneaking in stays quiet until you decide otherwise.

- **Draw your gun** and they draw theirs a few seconds later. Put it away and they put theirs away too.
- **Aim at someone, or hold up a store,** and everyone with you covers the people around your target. They hold their fire. Locking on with empty hands or a drink doesn't count as a threat.
- **They spread out.** Each one stands a few metres from the person they're covering, so the room is covered. With two or more along, one of them watches the door you came in by.
- **Fire,** and they go for your target. They also fight back whenever someone shoots at you.
- **Lower your gun** for a few seconds and they stand down and fall back in with you.

They only carry guns on their backs while you have yours out.

In a car, everyone gets their own seat and keeps it, a pickup's bed included. They stay in until you get out or send them home.

## Robberies

Give your crew jobs before you hit a store or a bank. Open someone's card in the Crew app, select **Options** and pick their role. You can do it before you call them or while they're with you, and it's remembered for next time.

| Role | What they do |
| --- | --- |
| **Backup** | Covers people, or the door if nobody else has it. Everyone starts with this one. |
| **Collector** | Empties the registers into their own bag. |
| **Crowd control** | Keeps a gun on people the whole time. |
| **Door** | Watches the way you came in. |

- **Collectors get on with it.** They go over the counter to reach a register, pick up money a teller has put on the counter, and keep working through a fight unless they drop below half their health. They empty registers only, not safes or vaults.
- **Hand over a bag.** Carrying one? Stand close to someone and press **Give bag**. Each of them can hold two. With no bag on you, stand still next to someone who has one to take it back.
- **Mind the dye packs.** Money your collectors took is safe once you're outside. Money you put in a bag yourself isn't, so take that bag back before you leave.
- **Getting paid.** Collectors hold on to what they took while they're with you. Send them home and they fence it, which takes two to three minutes. They keep 10% and send you the rest on BuckMe, once you've lost the cops. If BuckMe is full, they hold the rest until there's room.
- **Don't lose them.** If a collector goes down with the money still in their bag, it's gone.

## Relationships and fees

Everyone has a relationship with you, shown on their Crew card: **Acquaintance**, **Associate**, **Friend**, **Close friend** and **Family**. Brian, Lori and Cal start as friends; everyone else starts as an acquaintance.

- **It grows** when you call them, when you stop for a chat in person, and with time spent together.
- **It drops** when they go down while they're with you.
- **Bringing someone along costs a fee** from your bank, shown on their card's button. The fee drops as you get closer: 10% off as an associate, 20% as a friend, 40% as a close friend, and 80% as family. If you cancel the call, or a mission starts before they arrive, the fee comes back.

Your crew are tough but not invincible. They have twice a normal person's health, a headshot won't drop them instantly, you can't hurt them, and they heal up between fights. If they do go down, they're in hospital for ten minutes.

## Abilities

Karim, Andrea and Felipe can each do something for you, wherever they are. Raul's works while he's with you. Open the **Abilities** tab at the top of the Crew app to see who has one and whether it's ready. Each card shows what the ability does, its cost and its cooldown.

Every ability works from the start. Until you're **Friends**, each use costs double, and the card shows what it will cost once you are. Money comes from your bank.

| Who | Ability | What it does | Each use as a friend (before) | Cooldown |
| --- | --- | --- | ---: | ---: |
| Karim | **Lose a star** | Scrambles police dispatch and takes a star off. At one star he wipes you from the police system, so it stays off. | $1,000 a star, $2,000 for the last ($2,000 / $4,000) | 1 minute |
| Andrea | **Clear description** | Once you've lost the cops, she gets your description out of police records, so officers stop recognising your face and outfit. | $3,000 ($6,000) | 5 minutes |
| Felipe | **Clean plates** | Once you've lost the cops, he swaps the plates and gets your vehicle off the police hot list, so officers stop recognising it. | $2,500 ($5,000) | 5 minutes |
| Raul | **Raul's cut** | Always on while he's with you: money you earn comes with 10% on top, 50% once you're friends and 75% as family. Nothing to press. | Free | None |

The line above the button says what the ability will do right now and what it costs, or why it can't be used yet (not wanted, still on cooldown, during a mission, not enough in the bank). A notification confirms each use and what you paid. Raul's cut counts money you earn ($100 or more at a time); moving money between your wallet, bank and stash doesn't count.

## Niko's contracts (beta)

> **Beta:** Niko's contracts are new and still being worked on. Expect rough edges, and please report anything odd along with your `vise.log`.

Niko doesn't come along. He works through the **Messages** tab in the Crew app, an encrypted line the crew use for work. It's the same line whether you're playing Jason or Lucia. New messages appear in the bottom-right corner of the screen with their own sound, even with the phone away, and don't stop you moving. Select **Call** on Niko's card to open his thread.

Every so often he offers a hit, with the pay in the offer. Take it and a red circle on the map marks where the target was last seen. Find him inside it and he's marked. Once he's down, Niko gets word to you and pays into your bank when the heat dies down: about 15 seconds later, or as soon as you lose the cops. If the target gets away, you take too long or you die, the job is off. One job at a time.

## Controls

| Action | Keyboard | Controller |
| --- | --- | --- |
| Browse crew or outfits | ↑ / ↓ | D-pad up / down |
| Switch between the Contacts, Abilities and Messages tabs | ← / → | D-pad left / right |
| Move to a card's ability button, or between your replies to a text | ↑ / ↓ | D-pad up / down |
| Move between Call (or Send home) and Options on a card | ← / → | D-pad left / right |
| Select | Enter or Shift | A |
| Back | Backspace or R | B |
| Set a waypoint on a supported card | ↓ | D-pad down |

**In person:** stand within about two metres of someone and use **Talk**. Close your phone first.

**By phone:** pick **Call** (it shows the fee, if there is one) and they're on their way in the outfit they last wore. To change the outfit or their robbery role first, pick **Options** instead. Both are remembered. If you're driving, stop to let your companion catch up. Select **Send home** on their card to dismiss them.

## Troubleshooting

- **No Crew tile?** Check `vise.log` for `crew: loaded: 13 in the crew`. Check that `scripts/lib` has the nineteen `leonida_*.luau` files and `cash.luau` from the ZIP, and VISE's own `ui_kit`, `ui_kit_draw`, `game_ui`, `npc_director`, `world_nav`, `vehicle_helpers`, `vise_helpers` and `prompt_helpers`.
- **Other phone mods installed?** The phone has a limited number of free slots for mod apps. With more mod apps than free slots, VISE adds a **Next Page** tile: tap it to page through the mod apps, Crew included. With only one free slot, the mod apps take turns in it instead: move the selection off that slot and back to switch.
- **Called someone and they never arrive?** If the call is called off with "can't make it right now", your VISE version can't spawn people (VISE 0.8.0 can't). Your fee is refunded. Update to VISE 0.9.1.
- **No texts?** The first one can take a while. They only come from people who aren't with you, in free roam, with no wanted level and the Crew app closed. No more come while three chats are waiting for your answer.
- **Collectors not collecting?** Check their role under **Options** and that you're inside the place with a gun on someone. Reading the registers only works on game build 1.0.2.1; on any other build, collectors act as backup.
- **Haven't been paid?** The money comes after you send them home, once two to three minutes have passed and you're not wanted. Once you're outside with it, it's kept even if you quit the game.
- **Someone missing?** Finish any active mission, step away from their exact spawn point and check their card. A downed companion can be unavailable for ten minutes.
- **Empty Stockport room?** Inside the building, hold the grave accent key and tap **7** to toggle the planning room. The residents need the restored room active.
- **Optional locker:** `optional/hq_locker.luau` is an experimental selector for owned inventory. It doesn't reproduce the full trunk loadout screen. Leave it disabled if you run into instability.
- **Grey outfit picture or a letter instead of a portrait?** VISE has a small shared memory budget for pictures. The app frees older pictures and tries again. If it persists, check `vise.log` for `not loaded: out_of_memory` and remove other scripts that load pictures.
- **Uninstall:** close the game, remove `crew.luau`, `stockport_room.luau`, the `crew_assets` folder and the `leonida_*.luau` files from `scripts/lib`, then restore any backups. Leave `scripts/lib/cash.luau` if another mod uses it. Remove the optional locker script if you installed it.

## What's new in 0.10.0

- **Robbery roles** — make someone a collector, put them on crowd control or give them the door. Set it under **Options** on their card.
- **Collectors** — they go over the counter, empty the registers into their own bags and keep at it through a fight.
- **Your share on BuckMe** — send your collectors home and they fence the take, keep 10% and send you the rest.
- **Hand over loot bags** — give someone the bag you're carrying, or take one back. Two bags each.
- **Boats and yachts** — the crew come aboard with you now, and fish, drink, smoke or sit down on deck when you stop.
- **Clubs** — they find a stool, a sofa or a place at the bar, or have a drink and a dance where they stand.
- **Quicker calls** — **Call** brings them straight over in the outfit they last wore. Picking an outfit moved to **Options**.
- **Guns on backs** — they only carry them there while you have a gun out.
- **Fixes** — companions no longer climb in and out of your car over and over after a fight.

## What's new in 0.9.0

- **Texts** — Cal and Brian text you to hang out, check in or complain, and you choose what to say back. 59 chats, some of them only after a robbery, a hospital stay, drinks or dancing together.
- **Pickups** — offer to come get someone and they wait at one of 51 spots around Leonida, or by the roadside, with a marker and a route on your map.
- **Your own chats** — write them in `leonida_chats.luau`, a plain text format with replies, conditions and pickups.
- **Jason's phone, Lucia's phone** — the app follows whoever you're playing, with separate messages for each.
- **Mandy joins the crew** — Brian's tenant, at her place in Key Lento. $500 to bring along, with 9 outfits.
- **Companions talk back** — talk to someone who's with you and they answer in their own voice.
- **Share a drink** — hand the drink you're holding to someone who's with you.
- **Dancing** — start dancing and the crew with you join in.
- **Raul's cut is bigger** — 10% at first, 50% once you're friends, 75% as family (was 10% and 20%).
- **Contacts** — the Crew tab is now called Contacts, and everyone is listed by name.
- **Fixes** — people you call over now arrive from behind you, whichever way you're facing. Locking on with empty hands or a drink no longer makes the crew draw their guns.
- **Under the hood** — nineteen `leonida_*.luau` files in `scripts/lib` now. Install them all.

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

**ZIP SHA-256 (0.10.0)**  
`9593238f03e5b163e6e7a84c0e5197fd23c491d418f2865e1db189859eb4b7c5`

## Copyright and affiliation

Living Leonida is an independent, unofficial single-player mod. It is not affiliated with, sponsored by or endorsed by Rockstar Games or Take-Two Interactive.

The Luau scripts in this project are mod code written for VISE. The package does not include Rockstar's game scripts, game executables, source code or game asset archives. You must supply your own lawfully acquired copy of Grand Theft Auto VI. The mod references characters, locations and other content from that installation at runtime.

The download includes custom character portraits, outfit previews and menu sounds. Previews are cropped from in-game screenshots. Rockstar Games, Take-Two Interactive and their respective rights holders retain all rights to their trademarks, characters, artwork and other game content. This project claims no ownership of that material and grants no permission to redistribute it.

See [Rockstar Games' single-player mod policies and guidelines](https://support.rockstargames.com/articles/5NVOAYjcTomO8v6SX2k76k/pc-single-player-mods).
