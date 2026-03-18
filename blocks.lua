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
    LIVE_GRASS = 16,  -- Bloomcrust: living surface, green-capped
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
    [15] = {0.36, 0.28, 0.22},  -- Loam: dark amber-rust living soil
    [16] = {0.30, 0.24, 0.20},  -- Bloomcrust: dark base, alien cap drawn separately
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
    [15] = {0.22, 0.16, 0.12},  -- Loam shade
    [16] = {0.18, 0.14, 0.10},  -- Bloomcrust shade
}

-- 0 = unbreakable
B.HARD = {
    [1]=0.85, [2]=0.65, [3]=2.20, [4]=0.70, [5]=0.30,
    [6]=0.20, [7]=0.20, [8]=0.20, [13]=0.20,
    [9]=0,    [10]=0,
    [11]=0.30,[12]=0.30,
    [14]=0,
    [15]=0.85, -- Loam: same as ashdust
    [16]=0.65, -- Bloomcrust: same as ashcrust
}

B.NAME = {
    [1]="Ashdust",  [2]="Ashcrust", [3]="Veilstone",   [4]="Wood",
    [5]="Leaf",     [6]="Ashcrust Spore", [7]="Veil Spore",
    [8]="Crystal Spore", [9]="Worldroot", [10]="Resonance Chest",
    [11]="Glow Leaf",  [12]="Ember Leaf", [13]="Ashdust Spore",
    [14]="Root Stone",
    [15]="Loam",    [16]="Bloomcrust",
}

B.VALUE = {
    [1]=1, [2]=2, [3]=3, [4]=4, [5]=3,
    [6]=5, [7]=18,[8]=22, [13]=5,
    [11]=25,[12]=30,
    [15]=2, [16]=3,  -- living blocks worth a bit more
}

B.SOLID = {
    [1]=true, [2]=true,  [3]=true,
    [10]=true,[11]=true, [12]=true,
    [14]=true,
    [15]=true,[16]=true, -- living variants are solid just like their dead counterparts
}

-- Maps dead terrain to its living equivalent (used by spreadLife)
B.LIVING = {
    [1] = 15,  -- Ashdust  → Loam
    [2] = 16,  -- Ashcrust → Bloomcrust
}

return B