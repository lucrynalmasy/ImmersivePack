-- Quest NPCs that aren't on their feet, by NPC ID.
-- Taken from the cmangos classic database (github.com/cmangos/classic-db), GNU GPL
-- version 3: see LICENSE-GPL-3.0.txt. Picked out and reshaped for ImmersiveQuest by
-- LUCRYN, December 2026 (quest givers and turn-ins only; Thrall left out, since he sits on
-- a throne and not on the floor). Alvarion was added by hand.
local _, PKG = ...

PKG.NPC_POSES = {
    [252448] = "sleep", -- Alvarion Windfield, in bed in Valanaar (Zephras Isle)
    [11218] = "sleep", -- Kerlonian Evershade
    [2097] = "wounded", -- Harlo Barnaby
    [2107] = "wounded", -- Gaerolas Talvethren
    [2486] = "wounded", -- Fin Fizracket
    [3287] = "wounded", -- Hana'zua
    [3891] = "wounded", -- Teronis' Corpse
    [3920] = "wounded", -- Anilia
    [3981] = "wounded", -- Vorrel Sengutz
    [4444] = "wounded", -- Deathstalker Vincent
    [4510] = "wounded", -- Heralath Fallowbrook
    [4787] = "wounded", -- Argent Guard Thaelrid
    [5908] = "wounded", -- Grunt Dogran
    [6912] = "wounded", -- Remains of a Paladin
    [7643] = "wounded", -- Bengor
    [7850] = "wounded", -- Kernobee
    [8417] = "wounded", -- Dying Archaeologist
    [10739] = "wounded", -- Mulgris Deepriver
    [10740] = "wounded", -- Awbee
    [11020] = "wounded", -- Remains of Trey Lightforge
    [11834] = "wounded", -- Maur Grimtotem
    [14757] = "wounded", -- Elder Torntusk
    [15190] = "wounded", -- Noggle Ficklespragg
    [2909] = "kneel", -- Hammertoe Grez
    [3639] = "kneel", -- Sentinel Tysha Moonblade
    [3644] = "kneel", -- Cerellean Whiteclaw
    [3650] = "kneel", -- Asterion
    [4880] = "kneel", -- "Stinky" Ignatz
    [7024] = "kneel", -- Agent Kearnen
    [7956] = "kneel", -- Kindal Moonweaver
    [9080] = "kneel", -- Lexlort
    [11610] = "kneel", -- Kirsta Deepshadow
    [11864] = "kneel", -- Tammra Windfield
    [12866] = "kneel", -- Myriam Moonsinger
    [2769] = "sit", -- Captain Steelgut
    [3465] = "sit", -- Gilthares Firebough
    [3692] = "sit", -- Volcor
    [3846] = "sit", -- Talen
    [4451] = "sit", -- Auld Stonespire
    [5887] = "sit", -- Canaga Earthcaller
    [5906] = "sit", -- Xanis Flameweaver
    [5909] = "sit", -- Cazul
    [7007] = "sit", -- Tiev Mordune
    [8403] = "sit", -- Jeremiah Payson
    [8439] = "sit", -- Nilith Lokrav
    [8584] = "sit", -- Iverron
    [9620] = "sit", -- Dreka'Sur
    [14355] = "sit", -- Azj'Tordin
    [14731] = "sit", -- Lard
    [15171] = "sit", -- Frankal Stonebridge
}
