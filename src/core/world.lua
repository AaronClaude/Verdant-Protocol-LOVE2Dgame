-- world.lua
local B = require("src.core.blocks")

local World = {}
World.__index = World

local TILE    = 32
local WORLD_W = 120
local WORLD_H = 60

function World.new(particles)
    local self = setmetatable({}, World)
    self.TILE        = TILE
    self.WORLD_W     = WORLD_W
    self.WORLD_H     = WORLD_H
    self.BLOCK       = B.ID
    self.tiles       = {}
    self.particles   = particles
    self.breaking    = {}
    self.plantedSeeds= {}  -- tracks planted seeds: key -> {type=seedID, waterCount=0}
    self.growType    = {}
    self.heights     = {}
    self.worldSeed   = os.time()
    self.spawnWX     = 0
    self.spawnWY     = 0
    self.chestTX     = 0
    self.chestTY     = 0
    self.worldrootTX = 0
    self.worldrootTY = 0
    return self
end

-- ── Generation ────────────────────────────────────────────────────────────────

function World:generate()
    math.randomseed(self.worldSeed)

    for y = 1, WORLD_H do
        self.tiles[y] = {}
        for x = 1, WORLD_W do
            self.tiles[y][x] = B.ID.AIR
        end
    end

    -- build raw heights
    local raw = {}
    local h = 34
    for x = 1, WORLD_W do
        h = h + math.random(-2, 2)
        h = math.max(24, math.min(42, h))
        raw[x] = h
    end

    -- smooth heights
    for x = 1, WORLD_W do
        local sum = 0
        local n   = 0
        for dx = -4, 4 do
            local nx = x + dx
            if raw[nx] then
                sum = sum + raw[nx]
                n   = n + 1
            end
        end
        self.heights[x] = math.floor(sum / n)
    end

    -- fill tiles
    for x = 1, WORLD_W do
        local top = self.heights[x]
        self.tiles[top][x] = B.ID.GRASS
        for y = top + 1, top + 4 do
            if y <= WORLD_H then
                self.tiles[y][x] = B.ID.DIRT
            end
        end
        for y = top + 5, WORLD_H do
            self.tiles[y][x] = B.ID.STONE
        end
    end

    -- (no scattered dead trees — the world starts bare and lifeless)

    -- Worldroot at center
    local cx = math.floor(WORLD_W / 2)
    self.worldrootTX = cx
    self.worldrootTY = self.heights[cx]
    self:placeWorldroot(cx, self.heights[cx] - 1)

    -- Resonance Chest 12 tiles right of center
    local chX = cx + 12
    self.chestTX = chX
    self.chestTY = self.heights[chX]
    self.tiles[self.chestTY][chX] = B.ID.CHEST
    if self.chestTY - 1 >= 1 then
        self.tiles[self.chestTY - 1][chX] = B.ID.AIR
    end

    -- spawn reference: 8 tiles to the RIGHT of the worldroot, on the surface
    local spawnTX = cx + 8
    self.spawnWX  = (spawnTX - 1) * TILE
    self.spawnWY  = (self.heights[spawnTX] - 5) * TILE

    -- Workbench: 4 tiles left of spawn, sitting on the surface
    local wbX = spawnTX - 4
    local wbY = self.heights[wbX]
    self.tiles[wbY][wbX] = B.ID.WORKBENCH
    if wbY - 1 >= 1 then self.tiles[wbY-1][wbX] = B.ID.AIR end
end

function World:placeWorldroot(tx, ty)
    -- ── Above-ground trunk (tall: 14 tiles) ──────────────────────────────────
    local trunkH = 14
    for i = 0, trunkH do
        self:setTile(tx,   ty - i, B.ID.WORLDROOT)
        self:setTile(tx-1, ty - i, B.ID.WORLDROOT)  -- double-wide trunk
        self:setTile(tx+1, ty - i, B.ID.WORLDROOT)
    end

    -- ── Wide upper canopy branches ────────────────────────────────────────────
    local topY = ty - trunkH
    for dx = -7, 7 do
        if math.abs(dx) >= 2 then
            local arm = math.floor(math.abs(dx) * 0.6)
            for i = 0, arm do
                self:setTile(tx + dx, topY + i,     B.ID.WORLDROOT)
                self:setTile(tx + dx, topY + i - 1, B.ID.WORLDROOT)
            end
        end
    end
    -- secondary branch layer
    for dx = -5, 5 do
        if math.abs(dx) >= 2 then
            local midY = ty - 8
            self:setTile(tx + dx, midY, B.ID.WORLDROOT)
            if math.abs(dx) <= 4 then
                self:setTile(tx + dx, midY - 1, B.ID.WORLDROOT)
            end
        end
    end

    -- ── Below-ground root network (ROOTSTONE — solid, unbreakable) ───────────
    -- Tap root going straight down
    for i = 1, 10 do
        self:setTile(tx,   ty + i, B.ID.ROOTSTONE)
        self:setTile(tx-1, ty + i, B.ID.ROOTSTONE)
        self:setTile(tx+1, ty + i, B.ID.ROOTSTONE)
    end

    -- Side roots spreading outward and downward
    local rootDefs = {
        -- {startDX, startDepth, spreadX, spreadY}
        {-2, 2,  -8, 5},
        { 2, 2,   8, 5},
        {-1, 4, -12, 8},
        { 1, 4,  12, 8},
        {-3, 1,  -6, 3},
        { 3, 1,   6, 3},
        {-2, 6, -15, 4},
        { 2, 6,  15, 4},
    }
    for _, r in ipairs(rootDefs) do
        local startX = tx + r[1]
        local startY = ty + r[2]
        local endX   = tx + r[3]
        local endY   = ty + r[4]
        local steps  = math.max(math.abs(endX - startX), math.abs(endY - startY))
        for s = 0, steps do
            local t2 = s / steps
            local rx = math.floor(startX + (endX - startX) * t2 + 0.5)
            local ry = math.floor(startY + (endY - startY) * t2 + 0.5)
            self:setTile(rx,   ry, B.ID.ROOTSTONE)
            self:setTile(rx+1, ry, B.ID.ROOTSTONE)
        end
        -- terminal root fingers
        for dx2 = -1, 1 do
            self:setTile(endX + dx2, endY + 1, B.ID.ROOTSTONE)
            self:setTile(endX + dx2, endY + 2, B.ID.ROOTSTONE)
        end
    end
end

function World:placeTree(tx, ty, seedID)
    -- Place 2-block tall tree (simple and walkthrough-friendly)
    self:setTile(tx, ty, B.ID.WOOD)
    self:setTile(tx, ty - 1, B.ID.LEAF)
end

-- Called when a plant matures. Flips dead terrain → living within radius.
function World:spreadLife(tx, ty, radius)
    for dy = -radius, radius do
        for dx = -radius, radius do
            if dx*dx + dy*dy <= radius*radius then
                local wx = tx + dx
                local wy = ty + dy
                local t  = self:getTile(wx, wy)
                local lv = B.LIVING[t]
                if lv then
                    self:setTile(wx, wy, lv)
                end
            end
        end
    end
end

-- ── Tile access ───────────────────────────────────────────────────────────────

function World:getTile(x, y)
    if x < 1 or x > WORLD_W or y < 1 or y > WORLD_H then
        return B.ID.AIR
    end
    local row = self.tiles[y]
    if row then
        return row[x] or B.ID.AIR
    end
    return B.ID.AIR
end

function World:setTile(x, y, t)
    if x < 1 or x > WORLD_W or y < 1 or y > WORLD_H then return end
    if not self.tiles[y] then self.tiles[y] = {} end
    self.tiles[y][x] = t
end

function World:isSolid(x, y)
    return B.SOLID[self:getTile(x, y)] == true
end

-- ── Breaking ──────────────────────────────────────────────────────────────────

function World:startBreak(tx, ty)
    local t = self:getTile(tx, ty)
    if t == B.ID.AIR then return false end
    if (B.HARD[t] or 0) == 0 then return false end
    local key = tx .. "," .. ty
    if not self.breaking[key] then
        self.breaking[key] = {progress=0, max=B.HARD[t], blockType=t}
    end
    return true
end

function World:tickBreak(tx, ty, dt)
    local key = tx .. "," .. ty
    local b   = self.breaking[key]
    if not b then return nil end
    b.progress = b.progress + dt
    if b.progress >= b.max then
        local dropped = b.blockType
        if self.particles then
            local c  = B.COLOR[dropped] or {0.5, 0.5, 0.5}
            local wx = (tx-1)*TILE + TILE/2
            local wy = (ty-1)*TILE + TILE/2
            self.particles:spawnBreak(wx, wy, c)
            
            -- determine what seed to drop based on block type
            local seedChance = 0.4  -- 40% chance for seed drop
            local seedType = nil
            
            if math.random() < seedChance then
                -- map block types to seed types
                if dropped == B.ID.GRASS or dropped == B.ID.LIVE_GRASS then
                    seedType = B.ID.SEED_GRASS
                elseif dropped == B.ID.DIRT or dropped == B.ID.LIVE_DIRT then
                    seedType = B.ID.SEED_DIRT
                elseif dropped == B.ID.WOOD or dropped == B.ID.LEAF then
                    seedType = B.ID.SEED_WOOD
                elseif dropped == B.ID.STONE then
                    seedType = B.ID.SEED_STONE
                end
            end
            
            if seedType then
                local dropColor = B.COLOR[seedType] or c
                self.particles:spawnItemDrop(wx, wy, seedType, dropColor)
            else
                -- drop the block itself
                self.particles:spawnItemDrop(wx, wy, dropped, c)
            end
        end
        self:setTile(tx, ty, B.ID.AIR)
        self.breaking[key] = nil
        return nil
    end
    return nil
end

function World:cancelBreak(tx, ty)
    self.breaking[tx .. "," .. ty] = nil
end

function World:getBreakProgress(tx, ty)
    local b = self.breaking[tx .. "," .. ty]
    if b then
        return b.progress / b.max
    end
    return 0
end

-- ── Planting ──────────────────────────────────────────────────────────────────

function World:getWaterNeeded(seedID)
    if seedID == B.ID.SEED_GRASS then return 5 end
    if seedID == B.ID.SEED_WOOD  then return 7 end
    if seedID == B.ID.SEED_STONE then return 6 end
    if seedID == B.ID.SEED_DIRT  then return 4 end
    return 5
end

function World:plantSeed(tx, ty, seedID, isFirstSeed)
    if self:getTile(tx, ty) ~= B.ID.AIR then return false end
    if self:getTile(tx, ty + 1) == B.ID.AIR then return false end

    if isFirstSeed then
        if self.particles then
            self.particles:spawnPlant((tx-1)*TILE + TILE/2, (ty-1)*TILE + TILE/2)
        end
        return "sprout"
    end

    local key = tx .. "," .. ty
    self.plantedSeeds[key] = {type=seedID, waterCount=0}
    self.growType[key] = seedID
    self:setTile(tx, ty, seedID)

    if self.particles then
        self.particles:spawnPlant((tx-1)*TILE + TILE/2, (ty-1)*TILE + TILE/2)
    end
    return true
end

-- ── Update ────────────────────────────────────────────────────────────────────

function World:update(dt)
    local toGrow = {}
    for k, seed in pairs(self.plantedSeeds) do
        local waterNeeded = self:getWaterNeeded(seed.type)
        if seed.waterCount >= waterNeeded then
            table.insert(toGrow, k)
        end
    end
    for _, k in ipairs(toGrow) do
        local tx, ty = k:match("(-?%d+),(-?%d+)")
        tx = tonumber(tx)
        ty = tonumber(ty)
        if tx and ty then
            local sID = self.plantedSeeds[k].type or B.ID.SEED_GRASS
            self.plantedSeeds[k] = nil
            self.growType[k] = nil
            self:setTile(tx, ty, B.ID.AIR)
            self:placeTree(tx, ty - 1, sID)
        end
    end
end

-- ── Helpers ───────────────────────────────────────────────────────────────────

function World:worldToTile(wx, wy)
    return math.floor(wx / TILE) + 1, math.floor(wy / TILE) + 1
end

-- ── Draw ──────────────────────────────────────────────────────────────────────

function World:draw(cx, cy, wrStage, mouseWX, mouseWY, zoom)
    zoom = zoom or 1.0
    local T  = TILE
    local viewW = 800 / zoom
    local viewH = 600 / zoom
    local x1 = math.max(1,      math.floor((cx - viewW/2) / T))
    local x2 = math.min(WORLD_W, math.ceil((cx + viewW/2) / T) + 2)
    local y1 = math.max(1,      math.floor((cy - viewH/2) / T))
    local y2 = math.min(WORLD_H, math.ceil((cy + viewH/2) / T) + 2)
    
    -- calculate hovered tile
    local hoveredTX, hoveredTY = nil, nil
    if mouseWX and mouseWY then
        hoveredTX = math.floor(mouseWX / T) + 1
        hoveredTY = math.floor(mouseWY / T) + 1
    end

    for y = y1, y2 do
        for x = x1, x2 do
            local t = self:getTile(x, y)
            if t ~= B.ID.AIR then
                local c = B.COLOR[t]
                if c then
                    local px = (x-1) * T
                    local py = (y-1) * T

                    love.graphics.setColor(c[1], c[2], c[3])
                    love.graphics.rectangle("fill", px, py, T, T)

                    -- top highlight on exposed surface
                    if self:getTile(x, y-1) == B.ID.AIR then
                        love.graphics.setColor(
                            math.min(1, c[1]*1.3),
                            math.min(1, c[2]*1.3),
                            math.min(1, c[3]*1.3))
                        love.graphics.rectangle("fill", px, py, T, 5)
                    end

                    -- bottom/right shade
                    local sd = B.SHADE[t]
                    if sd then
                        love.graphics.setColor(sd[1], sd[2], sd[3])
                        love.graphics.rectangle("fill", px,       py+T-5, T, 5)
                        love.graphics.rectangle("fill", px+T-4,   py,     4, T)
                    end

                    -- ── surface caps ─────────────────────────────────────────
                    local exposed = self:getTile(x, y-1) == B.ID.AIR

                    -- dead Ashcrust: cracked alien crust cap
                    if t == B.ID.GRASS and exposed then
                        love.graphics.setColor(0.68, 0.65, 0.62)
                        love.graphics.rectangle("fill", px, py, T, 7)
                        local ch = (x * 17 + y * 5) % 4
                        love.graphics.setColor(0.30, 0.28, 0.27, 0.70)
                        if ch == 0 then
                            love.graphics.rectangle("fill", px+5,  py+2, 1, 5)
                            love.graphics.rectangle("fill", px+18, py+1, 1, 4)
                        elseif ch == 1 then
                            love.graphics.rectangle("fill", px+10, py+1, 1, 5)
                            love.graphics.rectangle("fill", px+24, py+2, 1, 4)
                        elseif ch == 2 then
                            love.graphics.rectangle("fill", px+7,  py+2, 1, 4)
                            love.graphics.rectangle("fill", px+20, py+1, 1, 5)
                            love.graphics.rectangle("fill", px+28, py+2, 1, 3)
                        else
                            love.graphics.rectangle("fill", px+3,  py+1, 1, 5)
                            love.graphics.rectangle("fill", px+15, py+2, 1, 4)
                            love.graphics.rectangle("fill", px+26, py+1, 1, 5)
                        end
                        love.graphics.setColor(0.80, 0.78, 0.75, 0.55)
                        love.graphics.rectangle("fill", px, py, T, 2)
                    end

                    -- living Bloomcrust: alien spore-stalk cap, NOT earth grass
                    if t == B.ID.LIVE_GRASS and exposed then
                        local now2  = love.timer.getTime()
                        -- amber-rust surface band
                        love.graphics.setColor(0.48, 0.32, 0.18)
                        love.graphics.rectangle("fill", px, py, T, 7)
                        -- faint glow seam along top
                        love.graphics.setColor(0.55, 0.88, 0.72, 0.35)
                        love.graphics.rectangle("fill", px, py, T, 2)

                        -- alien spore stalks: thin stems with glowing bulb tips
                        -- 3-4 stalks per tile, deterministic positions
                        local sh = (x * 9 + y * 3) % 4
                        local stalks
                        if sh == 0 then
                            stalks = {4, 13, 24}
                        elseif sh == 1 then
                            stalks = {7, 18, 27}
                        elseif sh == 2 then
                            stalks = {3, 11, 20, 28}
                        else
                            stalks = {6, 16, 25}
                        end

                        for _, sx2 in ipairs(stalks) do
                            local stalkH = 4 + (sx2 * 3 + x) % 4  -- 4-7px tall
                            local baseX  = px + sx2
                            local baseY  = py - 1

                            -- stem: thin dark amber line
                            love.graphics.setColor(0.38, 0.26, 0.16)
                            love.graphics.rectangle("fill", baseX, baseY - stalkH, 2, stalkH)

                            -- bulb tip: small glowing circle, colour varies by position
                            local hue = (sx2 * 7 + x * 3) % 3
                            local tr, tg, tb
                            if hue == 0 then
                                tr, tg, tb = 0.30, 0.92, 0.78  -- teal
                            elseif hue == 1 then
                                tr, tg, tb = 0.78, 0.95, 0.30  -- yellow-green
                            else
                                tr, tg, tb = 0.55, 0.85, 1.00  -- pale blue
                            end
                            -- outer glow
                            love.graphics.setColor(tr, tg, tb, 0.28)
                            love.graphics.circle("fill", baseX + 1, baseY - stalkH - 1, 4)
                            -- bulb core
                            love.graphics.setColor(tr, tg, tb, 0.90)
                            love.graphics.circle("fill", baseX + 1, baseY - stalkH - 1, 2)
                            -- specular dot
                            love.graphics.setColor(1, 1, 1, 0.60)
                            love.graphics.circle("fill", baseX, baseY - stalkH - 2, 0.8)
                        end
                    end

                    -- Loam: warm amber-rust living soil with faint vein pattern
                    if t == B.ID.LIVE_DIRT then
                        local vh = (x * 7 + y * 11) % 4
                        love.graphics.setColor(0.50, 0.34, 0.20, 0.30)
                        if vh == 0 then
                            love.graphics.rectangle("fill", px+5,  py+8,  1, T-12)
                            love.graphics.rectangle("fill", px+19, py+4,  1, T-10)
                        elseif vh == 1 then
                            love.graphics.rectangle("fill", px+12, py+6,  1, T-10)
                        elseif vh == 2 then
                            love.graphics.rectangle("fill", px+7,  py+5,  T-14, 1)
                            love.graphics.rectangle("fill", px+4,  py+18, T-10, 1)
                        else
                            love.graphics.rectangle("fill", px+22, py+7,  1, T-12)
                            love.graphics.rectangle("fill", px+9,  py+20, 1, T-14)
                        end
                        -- subtle warm highlight speck
                        love.graphics.setColor(0.65, 0.45, 0.25, 0.18)
                        love.graphics.rectangle("fill", px+2, py+2, 4, 3)
                    end

                    -- Veilstone: dark teal crystal vein details
                    if t == B.ID.STONE then
                        local vh = (x * 11 + y * 7) % 5
                        love.graphics.setColor(0.42, 0.55, 0.62, 0.45)
                        if vh == 0 then
                            love.graphics.rectangle("fill", px+6,  py+4,  2, T-8)
                            love.graphics.rectangle("fill", px+20, py+8,  2, T-14)
                        elseif vh == 1 then
                            love.graphics.rectangle("fill", px+14, py+2,  2, T-6)
                        elseif vh == 2 then
                            love.graphics.rectangle("fill", px+8,  py+6,  2, T-10)
                            love.graphics.rectangle("fill", px+24, py+4,  2, T-10)
                        elseif vh == 3 then
                            for i = 0, 5 do
                                love.graphics.rectangle("fill", px+4+i*4, py+3+i*4, 3, 3)
                            end
                        else
                            love.graphics.rectangle("fill", px+18, py+5,  2, T-12)
                        end
                        love.graphics.setColor(0.50, 0.72, 0.78, 0.20)
                        love.graphics.rectangle("fill", px+2, py+2, 5, 3)
                    end

                    -- seed water countdown
                    if t == B.ID.SEED_GRASS or t == B.ID.SEED_WOOD or t == B.ID.SEED_STONE or t == B.ID.SEED_DIRT then
                        local key = x .. "," .. y
                        local seed = self.plantedSeeds[key]
                        if seed then
                            local waterNeeded = self:getWaterNeeded(seed.type)
                            local wattersLeft = waterNeeded - seed.waterCount
                            if wattersLeft > 0 then
                                love.graphics.setColor(1, 1, 1, 0.9)
                                love.graphics.printf(tostring(wattersLeft), px + T/2 - 4, py + T/2 - 4, 8, "center")
                            end
                        end
                    end

                    -- glow leaf shimmer
                    if t == B.ID.GLOWLEAF then
                        local pulse = 0.25 + math.sin(love.timer.getTime() * 2) * 0.10
                        love.graphics.setColor(0.2, 1.0, 0.9, pulse)
                        love.graphics.rectangle("fill", px, py, T, T)
                    end

                    -- ember leaf shimmer
                    if t == B.ID.EMBERLEAF then
                        local pulse = 0.18 + math.sin(love.timer.getTime() * 3) * 0.08
                        love.graphics.setColor(1.0, 0.5, 0.1, pulse)
                        love.graphics.rectangle("fill", px, py, T, T)
                    end

                    -- chest glow
                    if t == B.ID.CHEST then
                        local pulse = (math.sin(love.timer.getTime() * 2) * 0.5 + 0.5) * 0.25 + 0.10
                        love.graphics.setColor(0.6, 0.4, 1.0, pulse)
                        love.graphics.rectangle("fill", px-4, py-4, T+8, T+8, 6)
                        love.graphics.setColor(0.8, 0.6, 1.0)
                        love.graphics.print("\xE2\x9C\xA6", px + 10, py + 8)
                    end

                    -- workbench detail
                    if t == B.ID.WORKBENCH then
                        local now2 = love.timer.getTime()
                        -- bench top surface (lighter strip)
                        love.graphics.setColor(0.55, 0.44, 0.68)
                        love.graphics.rectangle("fill", px+2, py+2, T-4, 8)
                        -- tool slots (dark recesses)
                        love.graphics.setColor(0.20, 0.14, 0.30)
                        love.graphics.rectangle("fill", px+4,    py+13, 8, 6, 2)
                        love.graphics.rectangle("fill", px+14,   py+13, 8, 6, 2)
                        love.graphics.rectangle("fill", px+T-12, py+13, 8, 6, 2)
                        -- glowing rune on front face
                        local pulse = math.sin(now2 * 2.2) * 0.35 + 0.65
                        love.graphics.setColor(0.68, 0.48, 1.0, pulse * 0.80)
                        love.graphics.rectangle("fill", px+T/2-5, py+22, 10, 6, 2)
                        love.graphics.setColor(1, 1, 1, pulse * 0.45)
                        love.graphics.rectangle("fill", px+T/2-3, py+23, 6, 2)
                        -- outer pulse glow
                        love.graphics.setColor(0.55, 0.35, 0.90, 0.08 + pulse * 0.06)
                        love.graphics.rectangle("fill", px-3, py-3, T+6, T+6, 5)
                    end

                    -- worldroot: rich illustrated draw
                    if t == B.ID.WORLDROOT then
                        local stage = wrStage or 1
                        local now2  = love.timer.getTime()

                        -- base bark colour, darkens with depth
                        local depthBelow = (y - (self.worldrootTY or y))
                        local isUnderground = depthBelow > 0
                        local br, bg, bb
                        if isUnderground then
                            -- roots: earthy dark brown
                            br, bg, bb = 0.22, 0.13, 0.06
                        else
                            -- trunk/branches: richer dark wood
                            br, bg, bb = 0.28, 0.20, 0.12
                        end

                        -- stage tint: gradually greener and brighter
                        if stage >= 2 then
                            local gt = math.min(1, (stage - 1) / 4)
                            br = br + gt * 0.05
                            bg = bg + gt * 0.18
                            bb = bb + gt * 0.04
                        end

                        love.graphics.setColor(br, bg, bb)
                        love.graphics.rectangle("fill", px, py, T, T)

                        -- bark grain lines (vertical streaks)
                        love.graphics.setColor(br*0.60, bg*0.60, bb*0.55, 0.55)
                        for bx2 = 0, T-1, 5 do
                            love.graphics.rectangle("fill", px+bx2, py, 2, T)
                        end

                        -- bark highlight (left-side light catch)
                        love.graphics.setColor(br*1.5+0.05, bg*1.4+0.05, bb*1.2+0.02, 0.40)
                        love.graphics.rectangle("fill", px, py, 5, T)

                        -- bark shadow (right-side)
                        love.graphics.setColor(0, 0, 0, 0.28)
                        love.graphics.rectangle("fill", px+T-5, py, 5, T)
                        love.graphics.rectangle("fill", px, py+T-4, T, 4)

                        -- knot / ring detail (every few tiles, based on tile position)
                        local knotHash = (x * 7 + y * 13) % 5
                        if knotHash == 0 then
                            love.graphics.setColor(br*0.50, bg*0.45, bb*0.40, 0.5)
                            love.graphics.ellipse("fill", px + T/2, py + T/2, 6, 4)
                            love.graphics.setColor(br*0.35, bg*0.30, bb*0.25, 0.6)
                            love.graphics.ellipse("line", px + T/2, py + T/2, 6, 4)
                        end

                        -- glowing life vein running down center
                        local veinA
                        if stage >= 2 then
                            local pulse = math.sin(now2 * 1.8 + y * 0.3) * 0.4 + 0.6
                            veinA = math.min(1, (stage - 1) / 4) * 0.55 * pulse
                            love.graphics.setColor(0.25, 0.85, 0.35, veinA)
                            love.graphics.rectangle("fill", px + T/2 - 2, py, 4, T)
                            love.graphics.setColor(0.60, 1.0, 0.65, veinA * 0.5)
                            love.graphics.rectangle("fill", px + T/2 - 1, py, 2, T)
                        end

                        -- roots: add soil crack lines for underground tiles
                        if isUnderground then
                            love.graphics.setColor(0.10, 0.06, 0.03, 0.45)
                            love.graphics.rectangle("fill", px+8,  py+6,  1, T-10)
                            love.graphics.rectangle("fill", px+20, py+3,  1, T-8)
                            love.graphics.rectangle("fill", px+4,  py+T/2, T-8, 1)
                        end

                        -- stage 5: full bloom shimmer overlay
                        if stage >= 5 then
                            local bloom = (math.sin(now2 * 1.5 + x * 0.5 + y * 0.5) * 0.5 + 0.5) * 0.30
                            love.graphics.setColor(0.30, 0.95, 0.40, bloom)
                            love.graphics.rectangle("fill", px, py, T, T)
                        end
                    end

                    -- rootstone: solid underground root-rock draw
                    if t == B.ID.ROOTSTONE then
                        local now2 = love.timer.getTime()
                        local stage = wrStage or 1

                        -- base: very dark stone with warm brown tint
                        love.graphics.setColor(0.20, 0.13, 0.07)
                        love.graphics.rectangle("fill", px, py, T, T)

                        -- stone texture: subtle grey patches
                        local h1 = (x * 3 + y * 7) % 4
                        love.graphics.setColor(0.16, 0.11, 0.06, 0.6)
                        if h1 == 0 then
                            love.graphics.rectangle("fill", px+2,    py+2,    12, 10)
                        elseif h1 == 1 then
                            love.graphics.rectangle("fill", px+T-14, py+4,    12, 10)
                        elseif h1 == 2 then
                            love.graphics.rectangle("fill", px+6,    py+T-14, 14, 10)
                        else
                            love.graphics.rectangle("fill", px+2,    py+T-12, 10, 9)
                        end

                        -- root vein crossing through the stone (diagonal organic lines)
                        local veinHash = (x * 11 + y * 5) % 3
                        love.graphics.setColor(0.32, 0.20, 0.10, 0.75)
                        if veinHash == 0 then
                            -- diagonal vein top-left to bottom-right
                            love.graphics.rectangle("fill", px,      py,      6,  T)
                            love.graphics.rectangle("fill", px,      py,      T,  5)
                        elseif veinHash == 1 then
                            -- diagonal vein top-right to bottom-left
                            love.graphics.rectangle("fill", px+T-6,  py,      6,  T)
                            love.graphics.rectangle("fill", px,      py+T-5, T,   5)
                        else
                            -- horizontal band
                            love.graphics.rectangle("fill", px,      py+T/2-3, T, 6)
                        end

                        -- bright root-wood highlight on the vein
                        love.graphics.setColor(0.42, 0.28, 0.14, 0.50)
                        if veinHash == 0 then
                            love.graphics.rectangle("fill", px+1, py+1, 3, T-2)
                        elseif veinHash == 1 then
                            love.graphics.rectangle("fill", px+T-4, py+1, 3, T-2)
                        else
                            love.graphics.rectangle("fill", px+1, py+T/2-1, T-2, 3)
                        end

                        -- left edge highlight, bottom shadow
                        love.graphics.setColor(0.30, 0.20, 0.11, 0.35)
                        love.graphics.rectangle("fill", px, py, 3, T)
                        love.graphics.setColor(0, 0, 0, 0.35)
                        love.graphics.rectangle("fill", px, py+T-4, T, 4)
                        love.graphics.rectangle("fill", px+T-4, py, 4, T)

                        -- stage 2+: faint life-glow seeping through the rock
                        if stage >= 2 then
                            local gt    = math.min(1, (stage - 1) / 4)
                            local pulse = math.sin(now2 * 1.4 + x * 0.4 + y * 0.6) * 0.3 + 0.5
                            love.graphics.setColor(0.15, 0.55, 0.20, gt * 0.22 * pulse)
                            love.graphics.rectangle("fill", px, py, T, T)
                        end
                    end
                    local prog = self:getBreakProgress(x, y)
                    if prog > 0 then
                        love.graphics.setColor(0, 0, 0, 0.4 * prog)
                        love.graphics.rectangle("fill", px, py, T, T)
                        
                        -- draw cracks based on break progress
                        love.graphics.setColor(1, 1, 1, 0.6 * prog)
                        local crackSeed = (x * 73856093 + y * 19349663) % 1000000
                        math.randomseed(crackSeed)
                        
                        -- stage 1-2: center crack
                        if prog > 0.1 then
                            love.graphics.setLineWidth(1)
                            love.graphics.line(px + T/2, py + 2, px + T/2 + math.sin(crackSeed) * 8, py + T - 2)
                        end
                        
                        -- stage 3-4: left-right cracks
                        if prog > 0.3 then
                            love.graphics.line(px + 3, py + T/2, px + T/2 - math.cos(crackSeed) * 6, py + T/2)
                            love.graphics.line(px + T/2 + math.cos(crackSeed) * 6, py + T/2, px + T - 3, py + T/2)
                        end
                        
                        -- stage 5-6: diagonal cracks
                        if prog > 0.5 then
                            love.graphics.line(px + 2, py + 2, px + T/2 + math.sin(crackSeed*2) * 5, py + T/2)
                            love.graphics.line(px + T - 2, py + 2, px + T/2 - math.sin(crackSeed*2) * 5, py + T/2)
                        end
                        
                        -- stage 7-8: more branching cracks
                        if prog > 0.7 then
                            love.graphics.line(px + T/2, py + T/2, px + T - 4, py + T - 4)
                            love.graphics.line(px + T/2, py + T/2, px + 4, py + T - 4)
                            love.graphics.line(px + 8, py + T/2, px + 4, py + 4)
                            love.graphics.line(px + T - 8, py + T/2, px + T - 4, py + 4)
                        end
                        
                        -- stage 9+: extreme damage
                        if prog > 0.9 then
                            for i = 1, 6 do
                                local angle = (i / 6) * math.pi * 2 + crackSeed * 0.01
                                local len = T/3
                                local sx = px + T/2 + math.cos(angle) * len/2
                                local sy = py + T/2 + math.sin(angle) * len/2
                                love.graphics.line(sx, sy, 
                                    sx + math.cos(angle) * len, 
                                    sy + math.sin(angle) * len)
                            end
                        end
                    end
                    
                    -- selection highlight
                    if hoveredTX == x and hoveredTY == y then
                        local lw = love.graphics.getLineWidth()
                        love.graphics.setLineWidth(2.5)
                        love.graphics.setColor(1, 1, 1, 0.35)
                        love.graphics.rectangle("line", px, py, T, T)
                        love.graphics.setLineWidth(lw)
                    end
                end
            end
        end
    end

    -- worldroot living leaf overlay (stages 2+)
    local stage = wrStage or 1
    if stage >= 2 then
        local tx2   = self.worldrootTX
        local ty2   = self.worldrootTY
        local leafA = math.min(1, (stage - 1) / 4)
        local pulse = math.sin(love.timer.getTime() * 1.2) * 0.5 + 0.5
        local spread = stage * 3
        for dy = -spread, 0 do
            for dx = -(spread-1), (spread-1) do
                local lx = tx2 + dx
                local ly = ty2 - 14 + dy   -- offset to top of tall trunk
                if self:getTile(lx, ly) == B.ID.AIR then
                    local lpx = (lx-1) * T
                    local lpy = (ly-1) * T
                    local gr  = 0.15 + pulse * 0.10
                    love.graphics.setColor(0.1 + gr, 0.50 + gr, 0.1, leafA * 0.75)
                    love.graphics.rectangle("fill", lpx+2, lpy+2, T-4, T-4, 4)
                end
            end
        end
    end

    -- draw hover highlight for tiles with no visual representation (air and boundaries)
    if hoveredTX and hoveredTY and hoveredTX >= x1 and hoveredTX <= x2 and hoveredTY >= y1 and hoveredTY <= y2 then
        if self:getTile(hoveredTX, hoveredTY) == B.ID.AIR then
            local px = (hoveredTX-1) * T
            local py = (hoveredTY-1) * T
            local lw = love.graphics.getLineWidth()
            love.graphics.setLineWidth(2.5)
            love.graphics.setColor(1, 1, 1, 0.2)
            love.graphics.rectangle("line", px, py, T, T)
            love.graphics.setLineWidth(lw)
        end
    end
    
    love.graphics.setColor(1, 1, 1)
end

return World