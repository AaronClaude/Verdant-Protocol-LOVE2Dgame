-- blocks.lua
local B = {}

B.ID = {
    AIR        = 0,
    DIRT       = 1,   -- Ashdust: dead pale grey-beige soil
    GRASS      = 2,   -- Ashcrust: dead cracked surface layer
    STONE      = 3,   -- Veilstone: dark teal-grey crystal rock
    WOOD       = 4,
    LEAF       = 5,
    SEED_GRASS = 6,
    SEED_WOOD  = 7,
    SEED_STONE = 8,
    WORLDROOT  = 9,
    CHEST      = 10,
    GLOWLEAF   = 11,
    EMBERLEAF  = 12,
    SEED_DIRT  = 13,
    ROOTSTONE  = 14,
    LIVE_DIRT  = 15,  -- Loam: warm living soil, spread by growing plants
    LIVE_GRASS = 16,  -- Bloomcrust: living surface, alien spore cap
    BLIGHT_DIRT  = 17, -- Corrupted loam — blight terrain
    BLIGHT_GRASS = 18, -- Corrupted bloomcrust — blight terrain
    WALL         = 19, -- Defense wall — solid, has health
    TURRET       = 20, -- Laser turret — not solid, auto-fires
    ENERGY_CELL  = 21, -- Inventory item: turret fuel
    REPAIR_KIT   = 22, -- Inventory item: repairs walls
    WORKBENCH    = 23, -- Crafting station block
}

B.COLOR = {
    [1]  = {0.62, 0.58, 0.52},  -- Ashdust: pale grey-beige, chalky dead soil
    [2]  = {0.54, 0.52, 0.50},  -- Ashcrust: slightly lighter dead surface
    [3]  = {0.28, 0.32, 0.38},  -- Veilstone: dark teal-grey alien crystal rock
    [4]  = {0.60, 0.40, 0.20},
    [5]  = {0.18, 0.60, 0.18},
    [6]  = {0.80, 0.74, 0.10},
    [7]  = {0.30, 0.90, 0.80},
    [8]  = {0.95, 0.45, 0.20},
    [9]  = {0.28, 0.20, 0.12},
    [10] = {0.55, 0.40, 0.80},
    [11] = {0.15, 0.85, 0.75},
    [12] = {0.90, 0.40, 0.15},
    [13] = {0.70, 0.50, 0.30},
    [14] = {0.20, 0.13, 0.07},
    [15] = {0.36, 0.28, 0.22},  -- Loam
    [16] = {0.30, 0.24, 0.20},  -- Bloomcrust
    [17] = {0.28, 0.14, 0.32},  -- Blight Dirt: sickly purple-grey
    [18] = {0.24, 0.10, 0.28},  -- Blight Grass: withered dark purple
    [19] = {0.35, 0.32, 0.45},  -- Wall: dark metallic purple-grey
    [20] = {0.18, 0.52, 0.72},  -- Turret: teal-blue
    [21] = {0.95, 0.58, 0.12},  -- Energy Cell: amber-orange
    [22] = {0.32, 0.78, 0.42},  -- Repair Kit: green
    [23] = {0.42, 0.32, 0.55},  -- Workbench: medium purple
}

B.SHADE = {
    [1]  = {0.44, 0.40, 0.36},  -- Ashdust shade
    [2]  = {0.38, 0.36, 0.34},  -- Ashcrust shade
    [3]  = {0.16, 0.20, 0.26},  -- Veilstone shade (deep teal-black)
    [4]  = {0.42, 0.26, 0.10},
    [5]  = {0.10, 0.42, 0.10},
    [6]  = {0.56, 0.50, 0.06},
    [7]  = {0.18, 0.65, 0.58},
    [8]  = {0.68, 0.28, 0.10},
    [9]  = {0.18, 0.12, 0.06},
    [10] = {0.38, 0.26, 0.60},
    [11] = {0.08, 0.62, 0.54},
    [12] = {0.65, 0.24, 0.08},
    [13] = {0.50, 0.40, 0.20},
    [14] = {0.12, 0.08, 0.04},
    [15] = {0.22, 0.16, 0.12},
    [16] = {0.18, 0.14, 0.10},
    [17] = {0.18, 0.08, 0.22},  -- Blight Dirt shade
    [18] = {0.14, 0.06, 0.18},  -- Blight Grass shade
    [19] = {0.22, 0.20, 0.30},  -- Wall shade
    [23] = {0.28, 0.20, 0.38},  -- Workbench shade
}

-- 0 = unbreakable
B.HARD = {
    [1]=0.85, [2]=0.65, [3]=2.20, [4]=0.70, [5]=0.30,
    [6]=0.20, [7]=0.20, [8]=0.20, [13]=0.20,
    [9]=0,    [10]=0,
    [11]=0.30,[12]=0.30,
    [14]=0,
    [15]=0.85, [16]=0.65,
    [17]=0.85, [18]=0.65,  -- blight tiles: same hardness as their originals
    [19]=0,                -- Wall: indestructible by player (damaged by blight only)
    [20]=0,                -- Turret: unbreakable (pick up by right-click)
    [23]=0,                -- Workbench: unbreakable
}

B.NAME = {
    [1]="Ashdust",  [2]="Ashcrust", [3]="Veilstone",   [4]="Wood",
    [5]="Leaf",     [6]="Ashcrust Spore", [7]="Veil Spore",
    [8]="Crystal Spore", [9]="Worldroot", [10]="Resonance Chest",
    [11]="Glow Leaf",  [12]="Ember Leaf", [13]="Ashdust Spore",
    [14]="Root Stone",
    [15]="Loam",    [16]="Bloomcrust",
    [17]="Blighted Loam",  [18]="Blighted Crust",
    [19]="Wall Panel",     [20]="Laser Turret",
    [21]="Energy Cell",    [22]="Repair Kit",
    [23]="Workbench",
}

B.VALUE = {
    [1]=1, [2]=2, [3]=3, [4]=4, [5]=3,
    [6]=5, [7]=18,[8]=22, [13]=5,
    [11]=25,[12]=30,
    [15]=2, [16]=3,
}

B.SOLID = {
    [1]=true, [2]=true,  [3]=true,
    [10]=true,[11]=true, [12]=true,
    [14]=true,
    [15]=true,[16]=true,
    [17]=true,[18]=true, -- blight tiles are solid (walkable terrain)
    [19]=true,           -- Wall is solid
    [23]=true,           -- Workbench is solid
    -- [20] Turret is NOT solid — player and creatures walk through
}

-- Maps dead terrain → living (used by spreadLife)
B.LIVING = {
    [1] = 15,  -- Ashdust  → Loam
    [2] = 16,  -- Ashcrust → Bloomcrust
}

-- Maps live terrain → blighted (used by blight spread)
B.BLIGHT = {
    [15] = 17,  -- Loam        → Blighted Loam
    [16] = 18,  -- Bloomcrust  → Blighted Crust
}

-- Which tiles can be blighted
B.BLIGHTABLE = {
    [15] = true,
    [16] = true,
}

-- Whether a tile IS blight
B.IS_BLIGHT = {
    [17] = true,
    [18] = true,
}

-- Maps blight → cleansed living tile (used by Ashweed / Defender)
B.CLEANSED = {
    [17] = 15,  -- Blighted Loam  → Loam
    [18] = 16,  -- Blighted Crust → Bloomcrust
}

return B