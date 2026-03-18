-- plants.lua  ·  Verdant Signal
-- Seeds planted ON a dirt/grass tile.
-- Growth = 3 waterings from a Sprout Waterer. No auto-timer.
-- Sprout stands on the tile above the seed (ty-1) to water it.

local B = require("blocks")

local Plants = {}
Plants.__index = Plants

local TILE          = 32
local WATERS_NEEDED = 3

local SEED_DEF = {
    -- Ashcrust Spore: primary Bio-Energy plant, amber/gold, tall lantern pod
    [B.ID.SEED_GRASS] = {
        fruitTime  = 35,
        fruitID    = "lumopod",
        bioEnergy  = 22,
        shardValue = 18,
        seedColor  = {0.90, 0.72, 0.12},
        label      = "Ashcrust Spore",
        variety    = "lumopod",
    },
    -- Veil Spore: balanced crystal plant, teal, moderate bio + shards
    [B.ID.SEED_WOOD] = {
        fruitTime  = 45,
        fruitID    = "veilbloom_crystal",
        bioEnergy  = 12,
        shardValue = 14,
        seedColor  = {0.25, 0.82, 0.88},
        label      = "Veil Spore",
        variety    = "veilbloom",
    },
    -- Crystal Spore: high-value ember plant, deep orange-red, most shards
    [B.ID.SEED_STONE] = {
        fruitTime  = 60,
        fruitID    = "embervine",
        bioEnergy  = 38,
        shardValue = 45,
        seedColor  = {0.95, 0.35, 0.12},
        label      = "Crystal Spore",
        variety    = "embervine",
    },
    -- Ashdust Spore: no fruit, spreads life over a larger radius (utility)
    [B.ID.SEED_DIRT] = {
        fruitTime  = 999,
        fruitID    = nil,
        bioEnergy  = 0,
        shardValue = 0,
        seedColor  = {0.58, 0.48, 0.72},
        label      = "Ashdust Spore",
        variety    = "ashweed",
    },
}

local PLANT_VARIETY = {
    -- Lumopod: tall amber lantern, Bio-Energy specialist
    lumopod = {
        bodyColor  = {0.85, 0.62, 0.10},
        glowColor  = {1.00, 0.88, 0.30},
        fruitColor = {1.00, 0.80, 0.15},
        stemColor  = {0.55, 0.38, 0.08},
        label      = "Lumopod",
    },
    -- Veilbloom: crystalline teal flower, balanced
    veilbloom = {
        bodyColor  = {0.18, 0.78, 0.88},
        glowColor  = {0.55, 0.95, 1.00},
        fruitColor = {0.70, 1.00, 1.00},
        stemColor  = {0.12, 0.48, 0.58},
        label      = "Veilbloom",
    },
    -- Embervine: deep ember-red, high-value
    embervine = {
        bodyColor  = {0.88, 0.28, 0.08},
        glowColor  = {1.00, 0.55, 0.12},
        fruitColor = {1.00, 0.42, 0.08},
        stemColor  = {0.55, 0.15, 0.05},
        label      = "Embervine",
    },
    -- Ashweed: muted grey-violet, utility life-spreader, no fruit
    ashweed = {
        bodyColor  = {0.52, 0.44, 0.68},
        glowColor  = {0.70, 0.60, 0.90},
        fruitColor = {0.60, 0.52, 0.80},
        stemColor  = {0.32, 0.26, 0.44},
        label      = "Ashweed",
    },
    -- Seedling: pre-claim generic sprout
    seedling = {
        bodyColor  = {0.55, 0.52, 0.58},
        glowColor  = {0.70, 0.66, 0.75},
        fruitColor = {0.65, 0.60, 0.70},
        stemColor  = {0.35, 0.32, 0.40},
        label      = "Seedling",
    },
}

local FRUIT_NAME = {
    lumopod          = "Lumopod",
    veilbloom_crystal = "Veil Crystal",
    embervine        = "Embervine",
}

-- ── Constructor ──────────────────────────────────────────────────────────────

function Plants.new(world, particles, gameState)
    local self     = setmetatable({}, Plants)
    self.world     = world
    self.particles = particles
    self.gameState = gameState
    self.list      = {}
    return self
end

local function key(tx, ty)  return tx .. "," .. ty  end
local function tileCenter(tx, ty)
    return (tx-1)*TILE + TILE/2, (ty-1)*TILE + TILE/2
end

-- ── Planting ─────────────────────────────────────────────────────────────────

function Plants:plant(tx, ty, seedID)
    local t = self.world:getTile(tx, ty)
    local isValidSoil = (t == B.ID.DIRT or t == B.ID.GRASS
                      or t == B.ID.LIVE_DIRT or t == B.ID.LIVE_GRASS)
    if not isValidSoil then return false end
    if self.world:getTile(tx, ty-1) ~= B.ID.AIR then return false end
    if self.list[key(tx, ty)] then return false end

    local def = SEED_DEF[seedID] or SEED_DEF[B.ID.SEED_WOOD]

    self.list[key(tx, ty)] = {
        tx         = tx,
        ty         = ty,
        seedID     = seedID,
        variety    = def.variety or "seedling",  -- set from seed, never overridden
        waterCount = 0,
        mature     = false,
        tendedBy   = nil,
        fruitTimer = def.fruitTime,
        hasFruit   = false,
        bobTime    = math.random() * math.pi * 2,
        glowTime   = math.random() * math.pi * 2,
        pulseTime  = 0,
        wiggle     = 0,
        waterFlash = 0,
    }

    if self.particles then
        local wx, wy = tileCenter(tx, ty)
        self.particles:spawnPlant(wx, wy)
    end
    return true
end

-- ── Sprout proximity helpers ──────────────────────────────────────────────────
-- The seed lives on tile (p.tx, p.ty) which is a solid dirt/grass tile.
-- A Sprout standing next to the seed will have its tile coords at
-- (p.tx, p.ty-1) — i.e. the air tile directly on top of the seed tile.
-- We use a generous horizontal range (±2) and accept the sprout being
-- 0-2 tiles above the seed tile in Y.

local function nearSeed(p, sproutTX, sproutTY)
    local dx = math.abs(p.tx - sproutTX)
    -- sprout stands on ty-1 (air above seed), so allow ty-2 .. ty
    local dy = p.ty - sproutTY   -- positive = sprout is ABOVE seed tile
    return dx <= 2 and dy >= 0 and dy <= 2
end

-- ── Sprout API ───────────────────────────────────────────────────────────────

function Plants:tryClaim(sproutTX, sproutTY, job)
    local claimed = false
    for _, p in pairs(self.list) do
        if not p.mature and not p.tendedBy then
            if nearSeed(p, sproutTX, sproutTY) then
                p.tendedBy = job
                p.wiggle   = 0.6
                claimed    = true
            end
        end
    end
    return claimed
end

-- Called each action tick when a Waterer is near a seed.
-- Adds 1 water; grows at WATERS_NEEDED.
function Plants:waterNearby(sproutTX, sproutTY)
    for _, p in pairs(self.list) do
        if not p.mature and p.tendedBy == "waterer" then
            if nearSeed(p, sproutTX, sproutTY) then
                if p.waterCount < WATERS_NEEDED then
                    p.waterCount = p.waterCount + 1
                    p.wiggle     = 0.5
                    p.waterFlash = 0.7

                    if self.particles then
                        local wx, wy = tileCenter(p.tx, p.ty)
                        self.particles:spawn(wx, wy, {0.4, 0.8, 1.0}, {
                            count  = 7,  kind   = "circle",
                            minSz  = 2,  maxSz  = 5,
                            minSpd = 30, maxSpd = 90,
                            gravity= 150, upBias = 80,
                        })
                    end

                    if p.waterCount >= WATERS_NEEDED then
                        self:_grow(p)
                    end
                end
            end
        end
    end
end

-- Harvester auto-collect within 4 tiles (Y-generous too)
function Plants:harvestNearby(sproutTX, sproutTY)
    for _, p in pairs(self.list) do
        if p.mature and p.hasFruit then
            local dx = math.abs(p.tx - sproutTX)
            local dy = math.abs(p.ty - sproutTY)
            if dx <= 4 and dy <= 4 then
                self:_collectFruit(p, true)
                return true
            end
        end
    end
    return false
end

-- ── Internal ─────────────────────────────────────────────────────────────────

function Plants:_grow(p)
    p.mature = true
    local def = SEED_DEF[p.seedID] or SEED_DEF[B.ID.SEED_WOOD]
    p.fruitTimer = def.fruitTime
    local wx, wy = tileCenter(p.tx, p.ty)
    if self.particles then
        self.particles:spawnPlant(wx, wy)
        if def.fruitID then self.particles:spawnGlow(wx, wy) end
    end
    -- spread life — radius depends on plant type, max 3
    local spreadRadius
    if p.seedID == B.ID.SEED_DIRT then
        spreadRadius = 3  -- Ashweed: widest spreader, that's its purpose
    elseif p.seedID == B.ID.SEED_GRASS then
        spreadRadius = 2  -- Lumopod: moderate spread
    else
        spreadRadius = 1  -- Veilbloom / Embervine: minimal, focused plant
    end
    if self.world then
        self.world:spreadLife(p.tx, p.ty, spreadRadius)
    end
    self.gameState:addNotice(
        (PLANT_VARIETY[p.variety] or PLANT_VARIETY.seedling).label .. " has grown!")
end

function Plants:interact(tx, ty)
    local p = self.list[key(tx, ty)] or self.list[key(tx, ty+1)]
    if not p then return nil end
    if p.mature and p.hasFruit then
        self:_collectFruit(p, false)
        return "collected"
    elseif p.mature then
        return "notready"
    else
        return "growing"
    end
end

function Plants:_collectFruit(p, fromSprout)
    local def    = SEED_DEF[p.seedID] or SEED_DEF[B.ID.SEED_WOOD]
    p.hasFruit   = false
    p.fruitTimer = def.fruitTime
    p.pulseTime  = 0
    local gs = self.gameState
    if def.shardValue > 0 then
        gs.shards    = gs.shards    + def.shardValue
        gs.bioEnergy = gs.bioEnergy + def.bioEnergy
        gs:checkWRStage()
        local label = FRUIT_NAME[def.fruitID] or "fruit"
        if def.bioEnergy > 0 then
            gs:addNotice("+" .. def.shardValue .. " Shards  +"
                         .. def.bioEnergy .. " Bio-Energy  [" .. label .. "]")
        else
            gs:addNotice("+" .. def.shardValue .. " Shards  [" .. label .. "]")
        end
    end
    if self.particles then
        local wx, wy = tileCenter(p.tx, p.ty)
        self.particles:spawnPlant(wx, wy)
        if def.bioEnergy > 0 then self.particles:spawnGlow(wx, wy) end
    end
end

-- ── Update ────────────────────────────────────────────────────────────────────

function Plants:update(dt)
    for _, p in pairs(self.list) do
        p.bobTime   = p.bobTime   + dt * 2.2
        p.glowTime  = p.glowTime  + dt * 1.6
        p.wiggle    = p.wiggle    * math.max(0, 1 - dt * 9)
        p.waterFlash= math.max(0, p.waterFlash - dt * 2)
        if p.pulseTime > 0 then p.pulseTime = p.pulseTime - dt end

        if p.mature and not p.hasFruit then
            local def = SEED_DEF[p.seedID] or SEED_DEF[B.ID.SEED_WOOD]
            if def.fruitID then
                p.fruitTimer = p.fruitTimer - dt
                if p.fruitTimer <= 0 then
                    p.hasFruit  = true
                    p.pulseTime = 1.0
                    local wx, wy = tileCenter(p.tx, p.ty)
                    if self.particles then self.particles:spawnGlow(wx, wy) end
                end
            end
        end
    end
end

-- ── Draw ─────────────────────────────────────────────────────────────────────

function Plants:draw()
    local T   = TILE
    local now = love.timer.getTime()

    for _, p in pairs(self.list) do
        local vd  = PLANT_VARIETY[p.variety] or PLANT_VARIETY.seedling
        local def = SEED_DEF[p.seedID]       or SEED_DEF[B.ID.SEED_WOOD]

        local gpx  = (p.tx-1)*T
        local gpy  = (p.ty-1)*T
        local gcx  = gpx + T/2
        local topY = gpy

        local bob  = math.sin(p.bobTime)  * 2.5
        local glow = math.sin(p.glowTime) * 0.5 + 0.5
        local wig  = math.sin(now * 14)   * p.wiggle * 4

        -- ── SEED / SEEDLING ───────────────────────────────────────────────────
        if not p.mature then
            local sc = def.seedColor

            -- Soil depression
            love.graphics.setColor(0.15, 0.09, 0.04, 0.72)
            love.graphics.ellipse("fill", gcx, gpy + 8, 9, 5)

            -- Seed body
            love.graphics.setColor(sc[1]*0.60, sc[2]*0.60, sc[3]*0.60)
            love.graphics.ellipse("fill", gcx, gpy + 7, 6, 4)
            love.graphics.setColor(sc[1], sc[2], sc[3])
            love.graphics.ellipse("fill", gcx, gpy + 6, 4, 3)
            love.graphics.setColor(1, 1, 1, 0.55)
            love.graphics.ellipse("fill", gcx-1, gpy+5, 1.5, 1)

            -- Blue flash when watered
            if p.waterFlash > 0 then
                love.graphics.setColor(0.4, 0.85, 1.0, p.waterFlash * 0.6)
                love.graphics.ellipse("fill", gcx, gpy+7, 8, 6)
            end

            -- Sprout emerging (grows with each watering)
            if p.waterCount > 0 then
                local sproutPct = p.waterCount / WATERS_NEEDED
                local sproutH   = math.min(T - 4, sproutPct * (T - 4))
                local sc2       = vd.stemColor or {0.30, 0.25, 0.15}
                love.graphics.setColor(sc2[1], sc2[2], sc2[3])
                love.graphics.rectangle("fill", gcx-1+wig, topY-sproutH, 2, sproutH, 1)
                if sproutH > 4 then
                    love.graphics.setColor(vd.bodyColor[1], vd.bodyColor[2], vd.bodyColor[3])
                    love.graphics.ellipse("fill", gcx+wig, topY-sproutH-3, 5, 3)
                end
                if p.waterCount >= 2 then
                    love.graphics.setColor(vd.bodyColor[1]*0.85, vd.bodyColor[2]*0.85, vd.bodyColor[3]*0.85)
                    love.graphics.ellipse("fill", gcx-5+wig, topY - sproutH*0.55, 4, 2.5)
                    love.graphics.ellipse("fill", gcx+5+wig, topY - sproutH*0.55, 4, 2.5)
                end
            end

            -- Water-drop counter (3 drops)
            local dropY  = topY - 22
            local startX = gcx - 10   -- centers 3 drops spaced 10px apart
            for i = 1, WATERS_NEEDED do
                local dx2    = startX + (i-1) * 10
                local filled = (i <= p.waterCount)
                love.graphics.setColor(0, 0, 0, 0.45)
                love.graphics.circle("fill", dx2+1, dropY+1, 4)
                if filled then
                    love.graphics.setColor(0.55, 0.90, 1.0)
                    love.graphics.circle("fill", dx2, dropY, 4)
                    love.graphics.setColor(1, 1, 1, 0.60)
                    love.graphics.circle("fill", dx2-1.2, dropY-1.5, 1.4)
                else
                    love.graphics.setColor(0.30, 0.50, 0.70, 0.45)
                    love.graphics.circle("fill", dx2, dropY, 4)
                    love.graphics.setColor(0.40, 0.65, 0.90, 0.55)
                    love.graphics.circle("line", dx2, dropY, 4)
                end
            end

        -- ── MATURE PLANT ──────────────────────────────────────────────────────
        else
            local bc    = vd.bodyColor
            local gc2   = vd.glowColor
            local sc2   = vd.stemColor or {0.30, 0.25, 0.15}
            local cx    = gcx + wig
            local baseY = topY

            if p.variety == "lumopod" then
                -- Tall amber lantern: thick stem, bulging pod body, crown glow
                love.graphics.setColor(sc2[1], sc2[2], sc2[3])
                love.graphics.rectangle("fill", cx-3, baseY-T+6+bob, 6, T-6, 3)
                -- outer glow halo
                love.graphics.setColor(bc[1], bc[2], bc[3], 0.08+glow*0.12)
                love.graphics.circle("fill", cx, baseY-T*0.6+bob, 26+glow*4)
                -- lantern pod body
                love.graphics.setColor(bc[1], bc[2], bc[3])
                love.graphics.ellipse("fill", cx, baseY-T*0.55+bob, 11, 15)
                -- pod ribs (dark lines)
                love.graphics.setColor(sc2[1]*0.6, sc2[2]*0.6, sc2[3]*0.6, 0.55)
                for i = -1, 1 do
                    love.graphics.rectangle("fill", cx+i*4-0.5, baseY-T-8+bob, 1, 22, 1)
                end
                -- crown tip glow
                love.graphics.setColor(gc2[1], gc2[2], gc2[3], 0.80+glow*0.20)
                love.graphics.ellipse("fill", cx, baseY-T-12+bob, 5, 5)
                love.graphics.setColor(1, 1, 1, 0.55)
                love.graphics.circle("fill", cx, baseY-T-12+bob, 2)

            elseif p.variety == "veilbloom" then
                -- Crystalline teal: thin angular stem, flat crystal head, orbiting shards
                love.graphics.setColor(sc2[1], sc2[2], sc2[3])
                love.graphics.rectangle("fill", cx-2, baseY-T+4+bob, 4, T-4, 2)
                -- outer glow
                love.graphics.setColor(bc[1], bc[2], bc[3], 0.07+glow*0.10)
                love.graphics.circle("fill", cx, baseY-T*0.58+bob, 20+glow*3)
                -- crystal head (diamond shape via ellipse)
                love.graphics.setColor(bc[1], bc[2], bc[3])
                love.graphics.ellipse("fill", cx, baseY-T+bob, 12, 9)
                love.graphics.setColor(math.min(1,gc2[1]*1.2), math.min(1,gc2[2]*1.2), math.min(1,gc2[3]*1.2), 0.65)
                love.graphics.ellipse("fill", cx, baseY-T-5+bob, 6, 4)
                -- 3 orbiting crystal shards
                for i = 0, 2 do
                    local ang = (i/3)*math.pi*2 + now*0.5
                    love.graphics.setColor(gc2[1], gc2[2], gc2[3], 0.85)
                    love.graphics.ellipse("fill",
                        cx + math.cos(ang)*13,
                        baseY-T + math.sin(ang)*7+bob, 4, 3)
                end
                love.graphics.setColor(1, 1, 1, 0.45+glow*0.35)
                love.graphics.circle("fill", cx, baseY-T+bob, 3)

            elseif p.variety == "embervine" then
                -- Deep ember-red: wide thorny stem, flared cap, ember drips
                love.graphics.setColor(sc2[1], sc2[2], sc2[3])
                love.graphics.rectangle("fill", cx-4, baseY-T+4+bob, 8, T-4, 3)
                -- thorn stubs on stem
                love.graphics.setColor(sc2[1]*1.3, sc2[2]*1.3, sc2[3]*1.3, 0.70)
                love.graphics.rectangle("fill", cx-9, baseY-T*0.45+bob, 5, 3, 1)
                love.graphics.rectangle("fill", cx+4,  baseY-T*0.55+bob, 5, 3, 1)
                -- outer ember glow
                love.graphics.setColor(bc[1], bc[2], bc[3], 0.10+glow*0.14)
                love.graphics.circle("fill", cx, baseY-T*0.5+bob, 24+glow*5)
                -- flared cap
                love.graphics.setColor(bc[1], bc[2], bc[3])
                love.graphics.ellipse("fill", cx, baseY-T+bob, 14, 10)
                love.graphics.setColor(math.min(1,gc2[1]*1.1), math.min(1,gc2[2]*1.1), gc2[3], 0.75)
                love.graphics.ellipse("fill", cx, baseY-T-6+bob, 8, 6)
                -- ember sparks (small circles at varying angles)
                for i = 0, 3 do
                    local ang  = (i/4)*math.pi*2 + now*0.7
                    local dist = 10 + math.sin(now*2+i)*3
                    love.graphics.setColor(gc2[1], gc2[2], gc2[3], 0.65)
                    love.graphics.circle("fill",
                        cx + math.cos(ang)*dist,
                        baseY-T + math.sin(ang)*6+bob, 2.5)
                end
                love.graphics.setColor(1, 0.9, 0.5, 0.5+glow*0.3)
                love.graphics.circle("fill", cx, baseY-T+bob, 3)

            elseif p.variety == "ashweed" then
                -- Grey-violet utility: spreading stalks, no fruit, wide presence
                love.graphics.setColor(bc[1], bc[2], bc[3], 0.80)
                for i = -2, 2 do
                    local bx2 = gcx + i*5 + wig
                    local h   = 16 + math.sin(now*1.1+i*0.8)*4
                    love.graphics.rectangle("fill", bx2-1, baseY-h+bob, 3, h, 1)
                end
                -- small bulb tips on each stalk
                love.graphics.setColor(gc2[1], gc2[2], gc2[3], 0.60+glow*0.25)
                for i = -2, 2 do
                    local bx2 = gcx + i*5 + 1 + wig
                    local h   = 16 + math.sin(now*1.1+i*0.8)*4
                    love.graphics.circle("fill", bx2, baseY-h-2+bob, 3)
                end
                -- faint root glow at base
                love.graphics.setColor(bc[1], bc[2], bc[3], 0.10+glow*0.08)
                love.graphics.ellipse("fill", gcx, baseY+2, 18, 6)

            else
                -- seedling fallback
                love.graphics.setColor(bc[1], bc[2], bc[3], 0.70)
                love.graphics.rectangle("fill", cx-1, baseY-12+bob, 3, 12, 1)
                love.graphics.setColor(gc2[1], gc2[2], gc2[3])
                love.graphics.ellipse("fill", cx, baseY-14+bob, 5, 4)
            end

            -- Ripe fruit orb
            if p.hasFruit and p.variety ~= "ashweed" then
                local fc    = vd.fruitColor
                local pulse = math.sin(now*3.5)*0.5 + 0.5
                local orbR  = 5 + pulse*2
                local orbX  = cx + math.cos(now*0.8)*10
                local orbY  = baseY-T-14 + math.sin(now*1.1)*3 + bob
                love.graphics.setColor(fc[1], fc[2], fc[3], 0.22+pulse*0.18)
                love.graphics.circle("fill", orbX, orbY, orbR+5)
                love.graphics.setColor(fc[1], fc[2], fc[3], 0.90)
                love.graphics.circle("fill", orbX, orbY, orbR)
                love.graphics.setColor(1, 1, 1, 0.65)
                love.graphics.circle("fill", orbX-orbR*0.3, orbY-orbR*0.3, orbR*0.28)
            elseif p.mature and p.variety ~= "ashweed" and def.fruitID then
                local prog2 = math.max(0, 1 - p.fruitTimer / def.fruitTime)
                if prog2 > 0.05 then
                    love.graphics.setColor(gc2[1], gc2[2], gc2[3], 0.38)
                    love.graphics.setLineWidth(2)
                    love.graphics.arc("line", "open", cx, baseY-T-8+bob, 8,
                        -math.pi/2, -math.pi/2 + prog2*math.pi*2, 24)
                    love.graphics.setLineWidth(1)
                end
            end
        end
    end

    love.graphics.setColor(1, 1, 1)
end

-- ── Accessors ────────────────────────────────────────────────────────────────

function Plants:getAt(tx, ty)
    return self.list[key(tx, ty)]
end

-- ── Save / Load ───────────────────────────────────────────────────────────────

function Plants:saveData()
    local out = {}
    for k, p in pairs(self.list) do
        out[k] = {
            tx         = p.tx,  ty         = p.ty,
            seedID     = p.seedID,          variety    = p.variety,
            waterCount = p.waterCount,      mature     = p.mature,
            tendedBy   = p.tendedBy,        fruitTimer = p.fruitTimer,
            hasFruit   = p.hasFruit,
        }
    end
    return out
end

function Plants:loadData(data)
    if not data then return end
    self.list = {}
    for k, d in pairs(data) do
        self.list[k] = {
            tx         = d.tx,              ty         = d.ty,
            seedID     = d.seedID   or B.ID.SEED_WOOD,
            variety    = d.variety  or "seedling",
            waterCount = d.waterCount or 0, mature     = d.mature or false,
            tendedBy   = d.tendedBy,        fruitTimer = d.fruitTimer or 45,
            hasFruit   = d.hasFruit or false,
            bobTime    = math.random() * math.pi * 2,
            glowTime   = math.random() * math.pi * 2,
            pulseTime  = 0,  wiggle = 0,  waterFlash = 0,
        }
    end
end

return Plants