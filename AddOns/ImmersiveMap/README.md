# Immersive Map (`/imap`)

LUCRYN's wide, gold-framed minimap for WoW Forever.

- The game's own nodes, quests and dots, drawn by the game itself, in the middle of the map. They cover what the regular minimap covers.
- More land at the sides, with the quests, pins and group members that lie there.
- Goes anywhere on the screen, down to the bottom edge, at any UI scale and on ultrawides. The place is kept in screen pixels.
- Zooms far out. The game's nodes stay on their spots for the first steps out.
- Works with Blizzard's quests, Questie or Polestar, and needs none of them.

Turn ForeverMinimap and OpenMiniMap off: only one addon can run the minimap.

`/imap` opens the settings. `/imap check` says whether everything sits where it should.

## Credits

Vibecoded by LUCRYN.

Built from ForeverMinimap by TomLabs (GPL-3.0), with OpenMiniMap's frame art by Edward and the OpenMap contributors (MIT). See NOTICE.md.

## New in 1.2.4
- The round buttons and the Christmas lights stay on the frame the whole time while the map grows or shrinks under the mouse. They used to trail behind it for a moment.
- Growing under the mouse starts only near the middle of the map, so reaching for a button on the frame leaves its size alone. "Grow area" on the Size and opacity page sets how near, from 20 % to the whole map (50 % at first).
- Once grown, the map stays big while the mouse is anywhere on it, on a round button or a badge of its frame, or just beside the frame. Reaching for a button no longer shrinks the map and moves the button away.

## New in 1.2.3
The group finder's eye, the one that shows while you look for a group, sits in the map's bottom left corner. The game hangs it near the middle of its own small map, which on this wide one was on the land. It stays on top of the land on the far zoom too, where it used to be covered, and it makes room for the day and night dial if that is in the same corner. Its clicks, menu and tooltip are the game's. "Group finder in the corner" on the Map page turns it off; moved in Edit Mode, it stays where you put it.

## New in 1.2.2
Your party's and raid's dots follow the map's size: small on a small map, bigger on a big one, also while it grows under the mouse. "Party dot size" on the "Size and opacity" page makes them smaller or bigger on top of that, from 40 % to 150 %. The other icons keep their size.

## New in 1.2.1
With Polestar on, its pin and its route use the whole map. Polestar only knows the game's own square in the middle, so a target past it used to be parked there with an arrow, and the route's dots stopped. Now the pin stands on its real spot, or on the map's edge pointing the way when it is farther off, and the dots run on to it, on the far zoom too. Its look, size, tooltip and clicks stay Polestar's, and so do its settings. Not needed for anything else: without Polestar nothing changes.

## New in 1.2.0
Highlight your party: each member gets a big dot in their class colour with a gold ring and a soft glow, over the game's own small dots too. A member standing on you is only a ring, so your arrow stays in sight. In a raid only your own group is lit. A round button with two people shows on the frame while you are in a group and turns it on and off; it is also in the pin's menu and on the "On the far map" page. In dungeons the game does not tell addons where others are, so its own dots are all there is.

## New in 1.1.4
Far lighter on the CPU, with nothing taken away:
- With Questie or TomTom on, it no longer goes through all of their pins on every step you take, nor measures each of them twice a second.
- The land is drawn again only once you moved far enough to see it. Dragging, zooming and growing still run on every frame.
- Quest areas are drawn when they change, not while you walk, and quests are read only for the zones on the map.
- `/imap perf` now also tells its share of the time.

## New in 1.1.3
- Zoom in indoors (Map page): the map zooms in when you walk into a building or a cave, and eases slowly back out to the zoom you had when you leave. Indoor zoom on the Size and opacity page sets how close.
- Seasonal surprises (the Christmas lights round the frame) can be ticked again: the Sun and moon choice lay on top of it.

## New in 1.1.2
Zephras Isle, the Skyborne's zone, now has its land: the map fills the whole frame there and zooms out like everywhere else. Before, it showed only the game's own square with empty sides. Where there is no land to draw at all, the sides are black right from login.

## New in 1.1.0
A new day and night dial (Map page): a gold sun by day and a moon by night, on the same round button as the others. It starts in the map's top right corner and can be dragged anywhere inside the frame. Two looks: Solid gold or Gold outline. It replaces the game's dial, which hung outside the map.

## New in 1.0.1
Listed under the Immersive header in the AddOns list, with LUCRYN's other addons.

## New in 1.0.0
First version. Built from ForeverMinimap 0.5.15 by TomLabs (GPL-3.0) with OpenMiniMap's frame art (MIT). See NOTICE.md.
Licensed under GPL-3.0 (LICENSE.md): the source stays open to anyone who gets a copy.
