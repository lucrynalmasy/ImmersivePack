local _, PKG = ...

-- emote IDs used for SetAnimation
local emotes = {
    ["Idle"] = 0,
    ["Walk"] = 4,
    ["IdleHover"] = 193,
    ["IdleDead"] = 6,
    ["IdleFloat"] = 38,
    ["IdleSwim"] = 41,
    ["IdleKneel"] = 114,
    ["IdleDrowned"] = 132,
    ["IdleQuadSit"] = 219,
    ["IdleHang"] = 229,
    ["IdleRead"] = 520,
    ["Talk"] = 60,
    ["FullTalk"] = 1203,
    ["HalfTalk"] = 1521,
    ["Talk2"] = 1492,
    ["FullTalk2"] = 1203,
    ["HalfTalk2"] = 1521,
    ["TalkExclamation"] = 64,
    ["FullTalkExclamation"] = 1201,
    ["HalfTalkExclamation"] = 14256,
    ["TalkQuestion"] = 65,
    ["FullTalkQuestion"] = 29460,
    ["HalfTalkQuestion"] = 3216,
    ["Bow"] = 66,
    ["FullBow"] = 3261,
    ["HalfBow"] = 2413,
    ["Point"] = 84,
    ["FullPoint"] = 4010,
    ["HalfPoint"] = 4010,
    ["Salute"] = 113,
    ["FullSalute"] = 18795,
    ["HalfSalute"] = 13678,
    ["Yes"] = 185,
    ["FullYes"] = 9183,
    ["HalfYes"] = 30606,
    ["No"] = 186,
    ["FullNo"] = 20341,
    ["HalfNo"] = 4772,
    ["Eat"] = 61,
    ["Sheath"] = 89,
    ["Train"] = 195,
}
PKG.EMOTES = emotes

-- NPCs that aren't on their feet (1.6.1). anims: the first one the model has is used.
-- x, z: moved left/up in the scene, since a lying body starts at the feet; f: facing.
-- up, down: the animations that lead out of the pose and back into it (1.6.2).
PKG.POSES = {
    ["sleep"] = { anims = { 100, 6 }, x = -110, z = 120, f = -1.3, up = 101, down = 99 }, -- Sleep, else Dead
    -- hurt or dying: they stay down, talking too
    ["wounded"] = { anims = { 6, 100 }, x = -110, z = 120, f = -1.3, stay = true },
    ["sit"] = { anims = { 97 }, x = 0, z = 50, f = -0.7, up = 98, down = 96 }, -- SitGround
    ["kneel"] = { anims = { 115, 114 }, x = 0, z = 20, f = -0.7, up = 116, down = 114 }, -- KneelLoop
}
-- The game can't tell an addon how an NPC is posed: known ones are in PoseData.lua.

-- board type model IDs related to player choice kits
local B = {
    ["genericplayerchoice"] = 1822634,
    ["alliance"] = 429102,
    ["horde"] = 429104,
    ["marine"] = 2020272,
    --[[
    ["mechagon"] = 1822634,
    ["NightFae"] = 1822634,
    ["Venthyr"] = 1822634,
    ["Kyrian"] = 1822634,
    ["Dragonflight"] = 1822634,
    --]]
    ["thewarwithin"] = {
        [2339] = 223875, -- dornogal, use faerin
        [2255] = 223750, -- azj-kahet, use vinazian
    },
    ["midnight"] = {
        [2393] = 256203, -- silvermoon, use liadrin
    },
    ["neutral"] = {
        [619] = 241748, -- infinite bazaar, use eternus
    },
    --[[
    ["Oribos"] = 1822634,
    ["jailerstower"] = 1822634,
    ["cypherchoice"] = 1822634,
    --]]
}
PKG.BOARD_TYPES = B

-- object name to fileid lookups
local O = {
    ["Danger Sign"] = 319484,
    ["Fel Portal"] = 1268729,
    ["Lever"] = 897186,
    ["Tidestone Core"] = 1134486,
    ["Tears of Elune"] = 1337278,
    ["Candy Bucket"] = 5019424,
    ["Large Jack-o'-Lantern"] = 199901,
    --["Wanted Board"] = 199428,
}
PKG.OBJECT_TYPES = O
