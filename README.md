# Immersive Pack

Four addons for WoW Forever that make Azeroth feel more like a place and less like a screen full of bars. Vibecoded by LUCRYN.

**All four: [download ImmersivePack-1.2.9.zip](https://github.com/lucrynalmasy/ImmersivePack/raw/main/downloads/ImmersivePack-1.2.9.zip)** or [pick the ones you want](#whats-in-it). See [what each one does, with pictures](https://claude.ai/artifact/PxAEr7u8YGN3sqPQYACFZP).

![Talking to an Ironforge Guard in ImmersiveQuest](pictures/hero.jpg)

## Install
1. Close the game.
2. Unzip into your WoW Forever `Interface\AddOns` folder.
3. Start the game. They're under **Immersive** in the AddOns list.

Don't want one of them? Untick it. None of them need each other.

**Turn these off first,** they do the same job: other minimap addons, like ForeverMinimap or OpenMiniMap, and other quest or NPC talk windows, like StoryQuest. If you use Acquainted, type `/inames switch` and the people you've met come along.

## What's in it
Every download is the newest version. Only want one? Grab the standalone zip.

### ImmersiveQuest
<img src="pictures/quest.jpg" width="420" alt="Turning in a quest in the ImmersiveQuest story window">

Talk to an NPC and it plays like a scene, with both of you in it and the zone behind you. Works as a window or full screen.

**[Download ImmersiveQuest 1.6.10](https://github.com/lucrynalmasy/ImmersivePack/raw/main/downloads/ImmersiveQuest-1.6.10.zip)** · Settings: `/iq`

### ImmersiveNames
<img src="pictures/names.jpg" width="800" alt="The same mage three times: grey name with a question mark, gold name, and only a question mark">

<sub>Left: a stranger, with the mouse on them. Middle: the same person after you've met. Right: a stranger with the setting on Icon only.</sub>

You don't know anyone's name until you've met them. When someone says "I'm Elyra" in chat, you've met, and their name shows from then on. Strangers have nothing over their heads until you mouse over one, then you see their name in grey with a question mark.

**[Download ImmersiveNames 1.5.11](https://github.com/lucrynalmasy/ImmersivePack/raw/main/downloads/ImmersiveNames-1.5.11.zip)** · Settings: `/inames`, turn it off: `/inames off`

### Immersive Map
<img src="pictures/map.jpg" width="420" alt="Immersive Map showing Stormwind in a wide gold frame">

A wide, gold-framed minimap that goes anywhere on the screen. Shows more land at the sides, zooms way out, and lights up your party.

**[Download Immersive Map 1.2.4](https://github.com/lucrynalmasy/ImmersivePack/raw/main/downloads/ImmersiveMap-1.2.4.zip)** · Settings: `/imap`

### ImmersiveLootFeed
<img src="pictures/loot.jpg" width="420" alt="Loot feed rows for items of every quality, money and cloth">

<sub>Picture drawn from the addon's own art, not a screenshot.</sub>

Your loot slides in at the bottom right. Scroll back through the last 100 lines. Works in dungeons too.

**[Download ImmersiveLootFeed 1.2.3](https://github.com/lucrynalmasy/ImmersivePack/raw/main/downloads/ImmersiveLootFeed-1.2.3.zip)** · Settings: `/ilf`, move it: `/ilf move`

## Something broke?
Open an issue here with a screenshot. For the map, add what `/imap check` says. For names, `/inames report`.

## Credits and licenses
- **Immersive Map** is GPL-3.0. Built from ForeverMinimap by TomLabs (GPL-3.0), with OpenMiniMap's art by Edward and the OpenMap contributors (MIT).
- **ImmersiveQuest** is GPL-3.0. Built from StoryQuest by nezroy (Apache 2.0), a fork of GW2 UI's quest window, with a pose list from cmangos classic-db (GPL-3.0). What we changed is in its `CHANGES.md`.
- **ImmersiveLootFeed** uses LibEditMode by p3lim and LibStub.
- **ImmersiveNames** has four fonts under the SIL Open Font License.

Each license is in its addon's folder. Not made by or connected to Blizzard Entertainment. World of Warcraft and the game art in the pictures belong to them.
