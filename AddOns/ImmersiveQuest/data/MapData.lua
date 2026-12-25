local _, PKG = ...

-- background textures by mapID
local M = {
    [14]   = "EK/arathi_highlands",
    [2372] = "EK/arathi_highlands",
    [2451] = "EK/arathi_highlands",
    [15]   = "EK/badlands",
    [17]   = "EK/blasted_lands",
    [18]   = "EK/tirisfal_glades_cata",
    [1420] = "EK/tirisfal_glades", -- pre-cata
    [21]   = "EK/silverpine_forest",
    [22]   = "EK/western_plaguelands",
    [23]   = "EK/eastern_plaguelands",
    [26]   = "EK/hinterlands",
    [27]   = "EK/dun_morogh",
    [1426] = "EK/dun_morogh", -- pre-cata
    [30]   = "EK/new_tinkertown",
    [469]  = "EK/new_tinkertown",
    [32]   = "EK/searing_gorge",
    [36]   = "EK/burning_steppes",
    [37]   = "EK/elwynn_forest",
    [1429] = "EK/elwynn_forest", -- pre-cata
    [42]   = "EK/deadwind_pass",
    [46]   = "EK/karazhan_catacombs",
    [47]   = "EK/duskwood",
    [1431] = "EK/duskwood", -- pre-cata
    [48]   = "EK/loch_modan",
    [1432] = "EK/loch_modan_og", -- pre-cata
    [49]   = "EK/redridge_mountains",
    [1433] = "EK/redridge_mountains", --pre-cata
    [50]   = "EK/northern_stranglethorn",
    [51]   = "EK/swamp_of_sorrows",
    [52]   = "EK/westfall",
    [1436] = "EK/westfall", -- pre-cata
    [56]   = "EK/wetlands",
    [84]   = "EK/stormwind",
    [1453] = "EK/stormwind", -- pre-cata
    [87]   = "EK/ironforge",
    [1455] = "EK/ironforge", -- pre-cata
    [179]  = "EK/gilneas",
    [202]  = "EK/gilneas_city",
    [217]  = "EK/ruins_of_gilneas",
    [425]  = "EK/northshire_abbey",
    [427]  = "EK/coldridge_valley",
    [465]  = "EK/deathknell",
    [467]  = "EK/sunstrider_isle",
    [998]  = "EK/undercity",
    [1458]  = "EK/undercity", -- pre-cata
    [243]  = "EK/blackrock_depths",
    [1186] = "EK/blackrock_depths", -- dark iron starter version
    [2352] = "EK/founders_point",
    [1]    = "Kalimdor/durotar",
    [1411] = "Kalimdor/durotar", -- pre-cata
    [7]    = "Kalimdor/mulgore",
    [1412] = "Kalimdor/mulgore", -- pre-cata
    [10]   = "Kalimdor/barrens", -- northern barrens
    [1413] = "Kalimdor/barrens",
    [57]   = "Kalimdor/teldrassil",
    [1438] = "Kalimdor/teldrassil", -- pre-cata
    [62]   = "Kalimdor/darkshore_cata",
    [1439] = "Kalimdor/darkshore", -- pre-cata
    [63]   = "Kalimdor/ashenvale",
    [65]   = "Kalimdor/stonetalon_mountains",
    [66]   = "Kalimdor/desolace",
    [69]   = "Kalimdor/feralas",
    [70]   = "Kalimdor/dustwallow_marsh",
    [71]   = "Kalimdor/tanaris",
    [77]   = "Kalimdor/felwood",
    [78]   = "Kalimdor/ungoro_crater",
    [80]   = "Kalimdor/moonglade",
    [81]   = "Kalimdor/silithus_pre_wound",
    [83]   = "Kalimdor/winterspring",
    [85]   = "Kalimdor/orgrimmar",
    [1454] = "Kalimdor/orgrimmar_classic", -- pre-cata
    [88]   = "Kalimdor/thunderbluff",
    [1456] = "Kalimdor/thunderbluff", -- pre-cata
    [89]   = "Kalimdor/darnassus",
    [97]   = "Kalimdor/azuremyst_isle",
    [103]  = "Kalimdor/exodar",
    [463]  = "Kalimdor/darkspear_isle",
    [468]  = "Kalimdor/ammen_vale",
    [2351] = "Kalimdor/razorwind_shores",
    [194]  = "Misc/kezan",
    [407]  = "Misc/darkmoon_faire",
    [1409] = "Misc/starter_isle",
    [971]  = "Misc/telogus_rift",
    [1726] = "Misc/north_sea", -- alliance version
    [1727] = "Misc/north_sea", -- horde version
    
    
    
    
    
    
    
    
    
    
    
    
    
    
    
    
    
    
     -- all vashjir
    --
    
    
    
    
    
     -- visions of nzoth assault
    
    
    
    
    
    
    
    
    
    
    
    
    
    
    
    
    
    
    
    
    
    
    
    
    
    
    
    
    
    
    
    
      
    
    
    
    
    
    
    
    
    
    
    
    
    
    
    
    
    
    
     
    
    
    
    
    
    
    
    
    
    
    
    
    
    
    [2521] = "Forever/zephras_isle",

    -- 1.6.3: the rest of the classic (pre-cata) zones. They were missing, so those zones
    -- showed the default picture. "stand-in": no picture of its own, a look-alike instead.
    [1416] = "EK/hinterlands", -- Alterac Mountains (stand-in)
    [1417] = "EK/arathi_highlands", -- Arathi Highlands
    [1418] = "EK/badlands", -- Badlands
    [1419] = "EK/blasted_lands", -- Blasted Lands
    [1421] = "EK/silverpine_forest", -- Silverpine Forest
    [1422] = "EK/western_plaguelands", -- Western Plaguelands
    [1423] = "EK/eastern_plaguelands", -- Eastern Plaguelands
    [1424] = "EK/arathi_highlands", -- Hillsbrad Foothills (stand-in)
    [1425] = "EK/hinterlands", -- The Hinterlands
    [1427] = "EK/searing_gorge", -- Searing Gorge
    [1428] = "EK/burning_steppes", -- Burning Steppes
    [1430] = "EK/deadwind_pass", -- Deadwind Pass
    [1434] = "EK/northern_stranglethorn", -- Stranglethorn Vale
    [1435] = "EK/swamp_of_sorrows", -- Swamp of Sorrows
    [1437] = "EK/wetlands", -- Wetlands
    [1440] = "Kalimdor/ashenvale", -- Ashenvale
    [1441] = "EK/badlands", -- Thousand Needles (stand-in)
    [1442] = "Kalimdor/stonetalon_mountains", -- Stonetalon Mountains
    [1443] = "Kalimdor/desolace", -- Desolace
    [1444] = "Kalimdor/feralas", -- Feralas
    [1445] = "Kalimdor/dustwallow_marsh", -- Dustwallow Marsh
    [1446] = "Kalimdor/tanaris", -- Tanaris
    [1447] = "Kalimdor/stonetalon_mountains", -- Azshara (stand-in)
    [1448] = "Kalimdor/felwood", -- Felwood
    [1449] = "Kalimdor/ungoro_crater", -- Un'Goro Crater
    [1450] = "Kalimdor/moonglade", -- Moonglade
    [1451] = "Kalimdor/silithus_pre_wound", -- Silithus
    [1452] = "Kalimdor/winterspring", -- Winterspring
    [1457] = "Kalimdor/darnassus", -- Darnassus
}
PKG.MAP_BGS = M

-- The same by zone name (English), for a map ID we don't know.
PKG.MAP_NAME_BGS = {
    ["Alterac Mountains"] = "EK/hinterlands",
    ["Arathi Highlands"] = "EK/arathi_highlands",
    ["Ashenvale"] = "Kalimdor/ashenvale",
    ["Azshara"] = "Kalimdor/stonetalon_mountains",
    ["Badlands"] = "EK/badlands",
    ["Blasted Lands"] = "EK/blasted_lands",
    ["Burning Steppes"] = "EK/burning_steppes",
    ["Darkshore"] = "Kalimdor/darkshore",
    ["Darnassus"] = "Kalimdor/darnassus",
    ["Deadwind Pass"] = "EK/deadwind_pass",
    ["Desolace"] = "Kalimdor/desolace",
    ["Dun Morogh"] = "EK/dun_morogh",
    ["Durotar"] = "Kalimdor/durotar",
    ["Duskwood"] = "EK/duskwood",
    ["Dustwallow Marsh"] = "Kalimdor/dustwallow_marsh",
    ["Eastern Plaguelands"] = "EK/eastern_plaguelands",
    ["Elwynn Forest"] = "EK/elwynn_forest",
    ["Felwood"] = "Kalimdor/felwood",
    ["Feralas"] = "Kalimdor/feralas",
    ["Hillsbrad Foothills"] = "EK/arathi_highlands",
    ["Ironforge"] = "EK/ironforge",
    ["Loch Modan"] = "EK/loch_modan_og",
    ["Moonglade"] = "Kalimdor/moonglade",
    ["Mulgore"] = "Kalimdor/mulgore",
    ["Orgrimmar"] = "Kalimdor/orgrimmar_classic",
    ["Redridge Mountains"] = "EK/redridge_mountains",
    ["Searing Gorge"] = "EK/searing_gorge",
    ["Silithus"] = "Kalimdor/silithus_pre_wound",
    ["Silverpine Forest"] = "EK/silverpine_forest",
    ["Stonetalon Mountains"] = "Kalimdor/stonetalon_mountains",
    ["Stormwind City"] = "EK/stormwind",
    ["Stranglethorn Vale"] = "EK/northern_stranglethorn",
    ["Swamp of Sorrows"] = "EK/swamp_of_sorrows",
    ["Tanaris"] = "Kalimdor/tanaris",
    ["Teldrassil"] = "Kalimdor/teldrassil",
    ["The Barrens"] = "Kalimdor/barrens",
    ["The Hinterlands"] = "EK/hinterlands",
    ["Thousand Needles"] = "EK/badlands",
    ["Thunder Bluff"] = "Kalimdor/thunderbluff",
    ["Tirisfal Glades"] = "EK/tirisfal_glades",
    ["Un'Goro Crater"] = "Kalimdor/ungoro_crater",
    ["Undercity"] = "EK/undercity",
    ["Western Plaguelands"] = "EK/western_plaguelands",
    ["Westfall"] = "EK/westfall",
    ["Wetlands"] = "EK/wetlands",
    ["Winterspring"] = "Kalimdor/winterspring",
    ["Zephras Isle"] = "Forever/zephras_isle",
}

-- background textures by instanceID (mainly for dungeons)
local I = {
    [1007] = "EK/scholomance",
    
    
    
    
    
    
    
    
    
    
    
}
PKG.INSTANCE_BGS = I
