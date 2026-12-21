# UnitScan-Octo (Hardcore Plus)

## Description
Warns hardcore players the moment a dangerous mob loads: elites, rares, rare-elites and bosses, plus a list of dangerous normal mobs per zone.

This is a fork of RetroCro's [unitscan-turtle-hc](https://github.com/RetroCro/unitscan-turtle-hc), adapted for OctoWoW. It builds on [unitscan-turtle](https://github.com/GryllsAddons/unitscan-turtle) by GryllsAddons and the original unitscan by shirsig.

## Requirements
[Nampower](https://github.com/brues-code/nampower) is strongly recommended. With it, the addon notices mobs without switching your target, even in combat. Without it, the addon falls back to the original scan, which switches your target and pauses in combat.

Two more mods are optional: UnitXP_SP3 gives the distance, and ClassicAPI gives the arrow and the volume of the hover sound. A setting that needs a missing mod is greyed out and says which one it needs. You can install both from the OctoWoW launcher.

## Download
If using the launcher use this url: https://github.com/GabbaGooner/unitscan-octo-hc-plus.git

Download: [https://github.com/GabbaGooner/unitscan-octo-hc-plus/archive/refs/heads/master.zip](https://github.com/GabbaGooner/unitscan-octo-hc-plus/archive/refs/heads/master.zip)

Copy the folder to `Interface\AddOns\` in your OctoWoW client folder. It must be named exactly `unitscan-octo-hc-plus`, so remove the `-master` suffix if you downloaded the zip.

Path should look like this:
```
<OctoWoW client folder>\
├───Interface\
│   └───AddOns\
│       ├───unitscan-octo-hc-plus\
│       │       unitscan-octo-hc-plus.toc
│       │       unitscan.lua
│       │       ...
```

## Preview
<video src="https://github.com/user-attachments/assets/835e06ea-c42f-464c-b2fb-cb5800e48db0" controls="controls" style="max-width: 730px;">
</video>

![Example1](https://raw.githubusercontent.com/GabbaGooner/unitscan-octo-hc-plus/refs/heads/master/preview/unitscan1.jpg)

![Example2](https://raw.githubusercontent.com/GabbaGooner/unitscan-octo-hc-plus/refs/heads/master/preview/unitscan2.jpg)

![Example3](https://raw.githubusercontent.com/GabbaGooner/unitscan-octo-hc-plus/refs/heads/master/preview/unitscan3.jpg)

The screenshots and video show the original alert. New ones will follow.

## Features
- **Alerts** as cards with a portrait or as compact rows. They show the name, level and type. Click one to target the mob.
- **Mute** a mob for 15 minutes, 1 hour, 8 hours or until you turn it back on. This applies to every mob with that name.
- **Types** each have their own color, sound and on/off setting: boss, rare-elite, rare, elite, dangerous and your own list.
- **Mob info** with health, damage, resistances and abilities from the OctoWoW database. It compares the mob with an ordinary one of its level and points out dangerous abilities such as stuns, fears and heals.
- **Info button** on the target frame (Blizzard's or pfUI's) opens the mob info with one click. The "i" turns red when the mob has a dangerous ability. Red means a known danger; no red does not mean safe. Out of combat, the target frame also glows red twice for such a mob, at most once every 30 seconds per name; you can turn that off.
- **Minimap button** opens and closes the settings. Drag it along the minimap's edge to move it; you can hide it on the Display tab.
- **Level limits** for elites and rares, so low-level mobs stay silent. By default, elites more than 10 levels below you are ignored.
- **Neutral mobs** (for example city leaders of the other faction, target dummies, goblins) stay silent unless they are rare or rare-elite. Mobs on your own list always alert.
- **Alarm volume** from 10 to 100 % for the addon's own horns. Game sounds always play at full volume.
- **Dungeons and raids** only alert for rares and your own list. You can turn this off.
- **Distance and arrow** on each alert show how far the mob is and in which direction. They need Nampower (plus UnitXP and ClassicAPI) and show on real alerts only, not on "Show test alert".
- **Symbol beside nameplates** marks dangerous mobs. It needs Nampower and nameplates turned on.
- **Hover sound**: a soft sound when you hover a dangerous mob. It uses the same filters as alerts (type switches, level limit, dungeon rule, mutes), but has no repeat wait. It stays silent in combat and plays at most every 30 seconds per mob. With ClassicAPI it has its own volume.
- **Look** follows your UI: the Modern look in the style of pfUI when pfUI is loaded, the Classic look otherwise. You can also pick either one.
- **Profiles**: settings per character, shared settings, or a copy from another character.

A mob name can alert again after 90 seconds when another one loads.

## Commands
- `/unitscan` lists your own names and the dangerous mobs of the zone
- `/unitscan name` adds or removes a name on your own list, for mobs or players
- `/unitscan config` opens the settings
- `/unitscan info` shows details about your target, `/unitscan info name` about any listed mob
- `/unitscan ignored` opens the list of muted mobs
- `/unitscantarget` targets the most recent find

To check your target with one key, make a macro with this line and put it on your action bar:
```
/unitscan info
```

Hold Ctrl and drag an alert to move it.

## Complementary Addons
[**SoloRaidTargetIcons**](https://github.com/refaim/SoloRaidTargetIcons) - This addon lets you put raid markers on units without being in a party (see video).

[Codex](https://github.com/nakda/codex/tree/main) - To see target abilities in the tooltip.

## Addon Compatibility
Outside combat, a backup scan checks every 5 seconds for mobs that Nampower missed, using [TargetByName](https://wowpedia.fandom.com/wiki/API_TargetByName). If it finds one, your target switches for a moment and is restored. Addons that react to target changes may notice this.

## Development
- `lua tests/run.lua` runs the offline tests from the addon folder.
- `python3 tools/build_mobdata.py CACHE_DIR` rebuilds `mobdata.lua`, and `tools/build_mobinfo.py` rebuilds `mobinfo.lua`, from the [OctoWoW database](https://octowow.st/db/).
- `python3 tools/make_arrow.py` regenerates `arrow.tga`.
- `python3 tools/make_volumes.py` regenerates the quieter horn copies in `sounds/` (needs ffmpeg).
