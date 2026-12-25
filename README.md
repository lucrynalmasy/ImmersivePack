# Immersive Pack

Five addons for WoW Forever that make Azeroth feel more like a place and less like a screen full of bars. Vibecoded by LUCRYN.

**All five: [download ImmersivePack-1.1.4.zip](https://github.com/lucrynalmasy/ImmersivePack/raw/main/downloads/ImmersivePack-1.1.4.zip)** or [pick the ones you want](#whats-in-it). See [what each one does, with pictures](https://claude.ai/artifact/PxAEr7u8YGN3sqPQYACFZP).

![Talking to an Ironforge Guard in ImmersiveQuest](pictures/hero.jpg)

## Install
1. Close the game.
2. Unzip into your WoW Forever `Interface\AddOns` folder.
3. Start the game. They're under **Immersive** in the AddOns list. Talent Guide is under OneForAll.

Don't want one of them? Untick it. None of them need each other. Talent Guide also needs [OneForAll](https://www.curseforge.com/wow/addons/oneforall) by Smoergi.

**Turn these off first,** they do the same job: other minimap addons, like ForeverMinimap or OpenMiniMap, and other quest or NPC talk windows, like StoryQuest. If you use Acquainted, type `/names switch` and the people you've met come along.

## What's in it
Every download is the newest version. Only want one? Grab the standalone zip.

<table>
<tr>
<td width="320"><img src="pictures/map.jpg" width="300" alt="Immersive Map showing Stormwind in a wide gold frame"></td>
<td>
<h3>Immersive Map</h3>
A wide, gold-framed minimap that goes anywhere on the screen. Shows more land at the sides, zooms way out, and lights up your party.<br><br>
Settings: <code>/imap</code><br>
<b><a href="https://github.com/lucrynalmasy/ImmersivePack/raw/main/downloads/ImmersiveMap-1.2.2.zip">Download Immersive Map 1.2.2</a></b>
</td>
</tr>
<tr>
<td width="320"><img src="pictures/names.jpg" width="300" alt="A rider shown only as Human stranger with a question mark overhead"></td>
<td>
<h3>ImmersiveNames</h3>
You don't know anyone's name until you've met them. When someone says "I'm Tobin" in chat, you've met, and their name shows from then on.<br><br>
Settings: <code>/names</code>, turn it off: <code>/names off</code><br>
<b><a href="https://github.com/lucrynalmasy/ImmersivePack/raw/main/downloads/ImmersiveNames-1.5.5.zip">Download ImmersiveNames 1.5.5</a></b>
</td>
</tr>
<tr>
<td width="320"><img src="pictures/quest.jpg" width="300" alt="Turning in a quest in the ImmersiveQuest story window"></td>
<td>
<h3>ImmersiveQuest</h3>
Talk to an NPC and it plays like a scene, with both of you in it and the zone behind you. Works as a window or full screen.<br><br>
Settings: <code>/iq</code><br>
<b><a href="https://github.com/lucrynalmasy/ImmersivePack/raw/main/downloads/ImmersiveQuest-1.6.4.zip">Download ImmersiveQuest 1.6.4</a></b>
</td>
</tr>
<tr>
<td width="320"><img src="pictures/loot.jpg" width="300" alt="Loot feed rows for items of every quality, money and cloth"></td>
<td>
<h3>ImmersiveLootFeed</h3>
Your loot slides in at the bottom right, then gets out of the way. Scroll back through the last 100 lines, and it keeps working in dungeons.<br><br>
Settings: <code>/ilf</code>, move it: <code>/ilf move</code><br>
<b><a href="https://github.com/lucrynalmasy/ImmersivePack/raw/main/downloads/ImmersiveLootFeed-1.2.2.zip">Download ImmersiveLootFeed 1.2.2</a></b><br>
<sub>Picture drawn from the addon's own art, not a screenshot.</sub>
</td>
</tr>
<tr>
<td width="320"><img src="pictures/talents.jpg" width="300" alt="The next talent glowing in OneForAll's Talent Trees tab"></td>
<td>
<h3>Talent Guide</h3>
Glows the talent your next point goes in. Paste in a leveling guide's talent order, or follow a preset from OneForAll.<br><br>
Needs <a href="https://www.curseforge.com/wow/addons/oneforall">OneForAll</a> by Smoergi<br>
<b><a href="https://github.com/lucrynalmasy/ImmersivePack/raw/main/downloads/OneForAll_TalentGuide-1.3.0.zip">Download Talent Guide 1.3.0</a></b>
</td>
</tr>
</table>

ImmersiveNames hides strangers' names on purpose. Your nameplates aren't broken! `/names off` turns it off.

## Something broke?
Open an issue here with a screenshot. For the map, add what `/imap check` says. For names, `/names report`.

## Credits and licenses
- **Immersive Map** is GPL-3.0. Built from ForeverMinimap by TomLabs (GPL-3.0), with OpenMiniMap's art by Edward and the OpenMap contributors (MIT).
- **ImmersiveQuest** is GPL-3.0. Built from StoryQuest by nezroy (Apache 2.0), a fork of GW2 UI's quest window, with a pose list from cmangos classic-db (GPL-3.0). What we changed is in its `CHANGES.md`.
- **ImmersiveLootFeed** uses LibEditMode by p3lim and LibStub.
- **Talent Guide** is an add-on to OneForAll by Smoergi and uses none of its code.
- **ImmersiveNames** has four fonts under the SIL Open Font License.

Each license is in its addon's folder. Not made by or connected to Blizzard Entertainment. World of Warcraft and the game art in the pictures belong to them.
