-- gamestate.lua
local B = require("blocks")

local GS = {}
GS.__index = GS

local SAVE_FILE = "verdant_save.lua"

local WR_STAGES = {0, 80, 200, 380, 600, 900}
local WR_NAMES  = {
    "Dead",
    "Stirring",
    "Budding",
    "Blooming",
    "Radiant",
    "RESTORED",
}

local SHOP = {
    {name="Veil Spore",    cost=40,  gives=B.ID.SEED_WOOD,  amt=3,
     desc="Crystal plant. Balanced Bio-Energy + Shards.",
     color={0.18, 0.78, 0.88}},
    {name="Crystal Spore", cost=55,  gives=B.ID.SEED_STONE, amt=3,
     desc="Ember plant. Highest Shard yield per harvest.",
     color={0.88, 0.28, 0.08}},
    {name="New Sprout",    cost=80,  gives="sprout",        amt=1,
     desc="Hatch another plant-spirit helper.",
     color={0.45, 0.95, 0.55}},
    {name="Sprout Speed",  cost=60,  gives="sproutspeed",   amt=1,
     desc="All Sprouts act twice as fast.",
     color={0.90, 0.75, 0.20}},
}

-- Fonts injected from main.lua after love.load
local _fonts = { title=nil, menu=nil, sub=nil, normal=nil }
function GS.setFonts(t) _fonts = t end

function GS.new(particles)
    local self = setmetatable({}, GS)
    self.particles         = particles
    self.shards            = 0
    self.bioEnergy         = 0
    self.wrStage           = 1
    self.chestOpen         = false
    self.shopTab           = 1
    self.chestQueue        = {}
    self.notices           = {}
    self.sproutSpeedBought = false
    return self
end

function GS:addNotice(msg)
    table.insert(self.notices, {msg=msg, t=4.0})
end

function GS:addItemToChestQueue(blockID, count)
    table.insert(self.chestQueue, {id=blockID, count=count})
    self:addNotice("Sprout harvested " .. (B.NAME[blockID] or "item") .. "!")
end

-- ── Economy ───────────────────────────────────────────────────────────────────

function GS:sellItem(blockID, count)
    local val = (B.VALUE[blockID] or 0) * count
    if val <= 0 then return 0 end
    self.shards = self.shards + val
    local isRare = (blockID == B.ID.GLOWLEAF or blockID == B.ID.EMBERLEAF
                 or blockID == B.ID.SEED_WOOD or blockID == B.ID.SEED_STONE)
    if isRare then
        local bio = math.floor(val * 0.4)
        self.bioEnergy = self.bioEnergy + bio
        self:checkWRStage()
        self:addNotice("+" .. val .. " Shards  +" .. bio .. " Bio-Energy")
    else
        self:addNotice("+" .. val .. " Shards")
    end
    if self.particles then
        self.particles:spawnShard(400, 300)
    end
    return val
end

function GS:checkWRStage()
    for i = 6, 1, -1 do
        if self.bioEnergy >= WR_STAGES[i] then
            if self.wrStage < i then
                self.wrStage = i
                self:addNotice("Worldroot: " .. WR_NAMES[i] .. "!")
            end
            break
        end
    end
end

function GS:getWRProgress()
    if self.wrStage >= 6 then return 1 end
    local cur = WR_STAGES[self.wrStage]   or 0
    local nxt = WR_STAGES[self.wrStage+1] or 900
    return math.min(1, (self.bioEnergy - cur) / math.max(1, nxt - cur))
end

function GS:getWRStageName()
    return WR_NAMES[self.wrStage] or "?"
end

-- ── Shop ──────────────────────────────────────────────────────────────────────

function GS:buyItem(idx, inventory, sprouts, world)
    local item = SHOP[idx]
    if not item then return false, "Invalid" end
    if self.shards < item.cost then
        return false, "Need " .. item.cost .. " Shards"
    end
    self.shards = self.shards - item.cost
    if item.gives == "sprout" then
        local ok = sprouts:buyNew(world.spawnWX, world.spawnWY - 64)
        if not ok then
            self.shards = self.shards + item.cost
            return false, "Max sprouts reached!"
        end
        self:addNotice("A new Sprout hatched!")
    elseif item.gives == "sproutspeed" then
        if self.sproutSpeedBought then
            self.shards = self.shards + item.cost
            return false, "Already purchased!"
        end
        self.sproutSpeedBought = true
        self:addNotice("Sprouts are faster!")
    else
        inventory:addItem(item.gives, item.amt)
        self:addNotice("Received " .. item.amt .. "x " .. item.name)
    end
    if self.particles then
        self.particles:spawnShard(400, 300)
    end
    return true, "Purchased!"
end

-- ── Save / Load ───────────────────────────────────────────────────────────────

-- plants arg is new optional parameter
function GS:save(world, player, inventory, sprouts, plants)
    local tileRows = {}
    for y = 1, world.WORLD_H do
        tileRows[y] = {}
        for x = 1, world.WORLD_W do
            tileRows[y][x] = (world.tiles[y] and world.tiles[y][x]) or 0
        end
    end
    local ps = {}
    for k, v in pairs(world.plantedSeeds) do
        ps[k] = {type=v.type, waterCount=v.waterCount}
    end
    local data = {
        shards             = self.shards,
        bioEnergy          = self.bioEnergy,
        wrStage            = self.wrStage,
        sproutSpeedBought  = self.sproutSpeedBought,
        player             = {x=player.x, y=player.y},
        inventory          = inventory:saveData(),
        sprouts            = sprouts:saveData(),
        tiles              = tileRows,
        plantedSeeds       = ps,
        plants             = plants and plants:saveData() or nil,  -- ← NEW
    }
    local ok, err = pcall(function()
        love.filesystem.write(SAVE_FILE, self:_ser(data))
    end)
    if ok then
        self:addNotice("World saved.")
    else
        self:addNotice("Save failed: " .. tostring(err))
    end
end

-- plants arg is new optional parameter
function GS:load(world, player, inventory, sprouts, plants)
    if not love.filesystem.getInfo(SAVE_FILE) then
        return false, "No save found."
    end
    local str = love.filesystem.read(SAVE_FILE)
    if not str then return false, "Could not read save." end
    local ok, data = pcall(function()
        local fn = load("return " .. str)
        return fn()
    end)
    if not ok or type(data) ~= "table" then
        return false, "Save corrupted."
    end
    self.shards            = data.shards           or 0
    self.bioEnergy         = data.bioEnergy        or 0
    self.wrStage           = data.wrStage          or 1
    self.sproutSpeedBought = data.sproutSpeedBought or false
    if data.tiles then
        for y = 1, world.WORLD_H do
            world.tiles[y] = {}
            for x = 1, world.WORLD_W do
                world.tiles[y][x] = (data.tiles[y] and data.tiles[y][x]) or 0
            end
        end
    end
    if data.plantedSeeds then
        world.plantedSeeds = data.plantedSeeds
    end
    if data.player then
        player.x  = data.player.x
        player.rx = data.player.x
        player.y  = data.player.y
        player.ry = data.player.y
    end
    if data.inventory then inventory:loadData(data.inventory) end
    if data.sprouts   then sprouts:loadData(data.sprouts)     end
    if plants and data.plants then plants:loadData(data.plants) end  -- ← NEW
    self:addNotice("World loaded.")
    return true
end

-- minimal serialiser (no external deps)
function GS:_ser(v, ind)
    ind = ind or ""
    local t = type(v)
    if t == "number"  then return tostring(v) end
    if t == "boolean" then return tostring(v) end
    if t == "string"  then return string.format("%q", v) end
    if t == "table"   then
        local parts = {}
        local ni    = ind .. "  "
        if #v > 0 then
            for _, val in ipairs(v) do
                table.insert(parts, ni .. self:_ser(val, ni))
            end
        else
            for k, val in pairs(v) do
                local ks
                if type(k) == "string" then
                    ks = "[" .. string.format("%q", k) .. "]"
                else
                    ks = "[" .. tostring(k) .. "]"
                end
                table.insert(parts, ni .. ks .. "=" .. self:_ser(val, ni))
            end
        end
        return "{\n" .. table.concat(parts, ",\n") .. "\n" .. ind .. "}"
    end
    return "nil"
end

-- ── Update ────────────────────────────────────────────────────────────────────

function GS:update(dt)
    for i = #self.notices, 1, -1 do
        self.notices[i].t = self.notices[i].t - dt
        if self.notices[i].t <= 0 then
            table.remove(self.notices, i)
        end
    end
end

-- ── HUD ───────────────────────────────────────────────────────────────────────

function GS:drawHUD()
    local W = 800
    local R = 7   -- corner radius used throughout

    -- ── top-right stat panel ──────────────────────────────────────────────────
    local PW, PH = 172, 46
    local PX, PY = W - PW - 8, 8

    love.graphics.setColor(0.06, 0.04, 0.12, 0.88)
    love.graphics.rectangle("fill", PX, PY, PW, PH, R)
    love.graphics.setColor(0.40, 0.28, 0.65, 0.70)
    love.graphics.setLineWidth(1.5)
    love.graphics.rectangle("line", PX, PY, PW, PH, R)
    love.graphics.setLineWidth(1)

    -- shards: small filled circle icon + text
    love.graphics.setColor(0.65, 0.45, 1.0)
    love.graphics.circle("fill", PX+14, PY+14, 5)
    love.graphics.setColor(0.85, 0.70, 1.0)
    love.graphics.print(self.shards .. " Shards", PX+24, PY+7)

    -- bio-energy: small filled circle icon + text (different colour)
    love.graphics.setColor(0.25, 0.88, 0.50)
    love.graphics.circle("fill", PX+14, PY+32, 5)
    love.graphics.setColor(0.45, 1.0, 0.65)
    love.graphics.print(self.bioEnergy .. " Bio-Energy", PX+24, PY+25)

    -- ── worldroot progress bar ────────────────────────────────────────────────
    local BX = W - PW - 8
    local BY = PY + PH + 5
    local BW = PW
    local BH = 16

    -- track
    love.graphics.setColor(0.06, 0.04, 0.12, 0.88)
    love.graphics.rectangle("fill", BX, BY, BW, BH, R)
    love.graphics.setColor(0.25, 0.18, 0.42, 0.60)
    love.graphics.setLineWidth(1.5)
    love.graphics.rectangle("line", BX, BY, BW, BH, R)
    love.graphics.setLineWidth(1)

    -- fill
    local prog  = self:getWRProgress()
    local fillW = math.max(0, (BW - 6) * prog)
    if fillW > 0 then
        local gr = 0.20 + prog * 0.12
        local gg = 0.55 + prog * 0.38
        love.graphics.setColor(gr, gg, 0.20)
        love.graphics.rectangle("fill", BX+3, BY+3, fillW, BH-6, R-2)
        -- subtle top sheen
        love.graphics.setColor(1, 1, 1, 0.15)
        love.graphics.rectangle("fill", BX+3, BY+3, fillW, (BH-6)/2, R-2)
    end

    -- stage name centred on bar
    local stageName = self:getWRStageName()
    love.graphics.setColor(0, 0, 0, 0.50)
    love.graphics.printf(stageName, BX, BY+2, BW, "center")
    love.graphics.setColor(1, 1, 0.80)
    love.graphics.printf(stageName, BX, BY+1, BW, "center")

    -- ── notice toasts ─────────────────────────────────────────────────────────
    local ny    = 544
    local shown = 0
    for i = #self.notices, 1, -1 do
        if shown >= 4 then break end
        local n   = self.notices[i]
        local alp = math.min(1, n.t)
        local tw2 = #n.msg * 6 + 20

        love.graphics.setColor(0.06, 0.04, 0.12, 0.85 * alp)
        love.graphics.rectangle("fill", 8, ny, tw2, 17, 5)
        love.graphics.setColor(0.35, 0.85, 0.48, 0.70 * alp)
        love.graphics.setLineWidth(1)
        love.graphics.rectangle("line", 8, ny, tw2, 17, 5)
        love.graphics.setColor(0.88, 1.0, 0.72, alp)
        love.graphics.print(n.msg, 14, ny+2)

        ny    = ny - 20
        shown = shown + 1
    end

    love.graphics.setColor(1, 1, 1)
end

-- ── Chest UI ─────────────────────────────────────────────────────────────────

function GS:drawChestUI(inventory)
    if not self.chestOpen then return end

    local W, H   = 800, 600
    local pw, ph = 560, 420
    local px, py = (W-pw)/2, (H-ph)/2
    local R      = 10

    -- ── backdrop ──────────────────────────────────────────────────────────────
    love.graphics.setColor(0, 0, 0, 0.70)
    love.graphics.rectangle("fill", 0, 0, W, H)

    -- panel body
    love.graphics.setColor(0.06, 0.04, 0.13, 0.98)
    love.graphics.rectangle("fill", px, py, pw, ph, R)

    -- top gloss
    love.graphics.setColor(1, 1, 1, 0.04)
    love.graphics.rectangle("fill", px+3, py+3, pw-6, 18, R-2)

    -- border
    love.graphics.setColor(0.48, 0.32, 0.78, 0.85)
    love.graphics.setLineWidth(1.5)
    love.graphics.rectangle("line", px, py, pw, ph, R)
    love.graphics.setLineWidth(1)

    -- accent bar along top edge
    love.graphics.setColor(0.55, 0.35, 0.90, 0.70)
    love.graphics.rectangle("fill", px+R, py, pw-R*2, 3, 2)

    -- ── header ────────────────────────────────────────────────────────────────
    -- pulsing glow orb
    local now = love.timer.getTime()
    local pulse = math.sin(now * 2.2) * 0.5 + 0.5
    love.graphics.setColor(0.55, 0.35, 0.90, 0.15 + pulse * 0.12)
    love.graphics.circle("fill", px + pw/2, py + 28, 48 + pulse*6)

    if _fonts.menu then love.graphics.setFont(_fonts.menu) end
    love.graphics.setColor(0.80, 0.60, 1.0)
    love.graphics.printf("RESONANCE CHEST", px, py+14, pw, "center")

    if _fonts.sub then love.graphics.setFont(_fonts.sub) end
    love.graphics.setColor(0.42, 0.30, 0.62, 0.80)
    love.graphics.printf("Galactic Network Interface", px, py+35, pw, "center")

    -- divider
    love.graphics.setColor(0.35, 0.24, 0.55, 0.45)
    love.graphics.rectangle("fill", px+20, py+52, pw-40, 1)

    -- ── tabs ──────────────────────────────────────────────────────────────────
    local tabW   = 130
    local tabH   = 28
    local tabY   = py + 58
    local tabGap = 10
    local tabsX  = px + (pw - (2*tabW + tabGap)) / 2

    local tabDefs = {"SELL", "SHOP"}
    for i = 1, 2 do
        local tx  = tabsX + (i-1)*(tabW+tabGap)
        local sel = (self.shopTab == i)

        -- shadow
        love.graphics.setColor(0, 0, 0, 0.30)
        love.graphics.rectangle("fill", tx+2, tabY+3, tabW, tabH, 6)

        -- body
        if sel then
            love.graphics.setColor(0.22, 0.14, 0.40, 0.98)
        else
            love.graphics.setColor(0.10, 0.07, 0.18, 0.88)
        end
        love.graphics.rectangle("fill", tx, tabY, tabW, tabH, 6)

        -- gloss
        love.graphics.setColor(1, 1, 1, sel and 0.10 or 0.04)
        love.graphics.rectangle("fill", tx+2, tabY+2, tabW-4, tabH/2, 4)

        -- border
        if sel then
            love.graphics.setColor(0.68, 0.48, 1.0, 1.0)
            love.graphics.setLineWidth(1.5)
        else
            love.graphics.setColor(0.32, 0.22, 0.52, 0.60)
            love.graphics.setLineWidth(1)
        end
        love.graphics.rectangle("line", tx, tabY, tabW, tabH, 6)
        love.graphics.setLineWidth(1)

        if _fonts.sub then love.graphics.setFont(_fonts.sub) end
        if sel then
            love.graphics.setColor(0.88, 0.68, 1.0)
        else
            love.graphics.setColor(0.48, 0.36, 0.70)
        end
        love.graphics.printf(tabDefs[i], tx, tabY + tabH/2 - 6, tabW, "center")
    end

    -- ── content area ──────────────────────────────────────────────────────────
    local contentY = tabY + tabH + 10

    if self.shopTab == 1 then
        -- ── SELL TAB ──────────────────────────────────────────────────────────
        if _fonts.sub then love.graphics.setFont(_fonts.sub) end
        love.graphics.setColor(0.50, 0.40, 0.70, 0.75)
        love.graphics.printf("Click a slot to sell all of that item", px, contentY, pw, "center")

        local cols = 8
        local sz   = 48
        local pad  = 7
        local ox   = px + (pw - (cols*(sz+pad) - pad)) / 2
        local oy   = contentY + 18

        local mx2, my2 = love.mouse.getPosition()
        local hoverSlot = nil

        for i = 1, #inventory.slots do
            local slot = inventory.slots[i]
            local col  = (i-1) % cols
            local row  = math.floor((i-1) / cols)
            local sx   = ox + col*(sz+pad)
            local sy   = oy + row*(sz+pad)
            local isHover = (mx2 >= sx and mx2 <= sx+sz and my2 >= sy and my2 <= sy+sz)
            if isHover then hoverSlot = i end

            -- shadow
            love.graphics.setColor(0, 0, 0, 0.30)
            love.graphics.rectangle("fill", sx+2, sy+3, sz, sz, 7)

            -- slot body
            if isHover and slot.count > 0 then
                love.graphics.setColor(0.20, 0.14, 0.36, 0.98)
            else
                love.graphics.setColor(0.09, 0.06, 0.16, 0.90)
            end
            love.graphics.rectangle("fill", sx, sy, sz, sz, 7)

            -- gloss
            love.graphics.setColor(1, 1, 1, 0.05)
            love.graphics.rectangle("fill", sx+2, sy+2, sz-4, sz/2-2, 5)

            -- border
            if isHover and slot.count > 0 then
                love.graphics.setColor(0.68, 0.48, 1.0, 0.90)
                love.graphics.setLineWidth(1.5)
            else
                love.graphics.setColor(0.30, 0.22, 0.48, 0.55)
                love.graphics.setLineWidth(1)
            end
            love.graphics.rectangle("line", sx, sy, sz, sz, 7)
            love.graphics.setLineWidth(1)

            if slot.count > 0 then
                local c  = B.COLOR[slot.itemType] or {0.5,0.5,0.5}
                local bx = sx+10
                local by = sy+10
                local bs = sz-20

                -- icon shadow
                love.graphics.setColor(0, 0, 0, 0.30)
                love.graphics.rectangle("fill", bx+2, by+2, bs, bs, 4)

                -- icon face
                love.graphics.setColor(c[1], c[2], c[3])
                love.graphics.rectangle("fill", bx, by, bs, bs, 4)

                -- icon gloss
                love.graphics.setColor(1, 1, 1, 0.22)
                love.graphics.rectangle("fill", bx+1, by+1, bs-2, bs/2-1, 3)

                -- count badge
                if slot.count > 1 then
                    local cnt = tostring(slot.count)
                    local bw2 = #cnt * 6 + 5
                    love.graphics.setColor(0, 0, 0, 0.78)
                    love.graphics.rectangle("fill", sx+sz-bw2-2, sy+sz-14, bw2+2, 13, 3)
                    if _fonts.sub then love.graphics.setFont(_fonts.sub) end
                    love.graphics.setColor(1, 1, 0.78)
                    love.graphics.print(cnt, sx+sz-bw2-1, sy+sz-14)
                end

                -- value label bottom-left
                local val = (B.VALUE[slot.itemType] or 0) * slot.count
                if val > 0 then
                    if _fonts.sub then love.graphics.setFont(_fonts.sub) end
                    love.graphics.setColor(0.68, 0.48, 1.0, 0.90)
                    love.graphics.print(val, sx+3, sy+sz-14)
                end
            end
        end

        -- hover tooltip
        if hoverSlot then
            local slot = inventory.slots[hoverSlot]
            if slot.count > 0 then
                local nm  = B.NAME[slot.itemType] or "?"
                local val = (B.VALUE[slot.itemType] or 0) * slot.count
                local tip = nm .. "  +" .. val .. " shards"
                local tw2 = #tip * 6 + 16
                love.graphics.setColor(0.06, 0.04, 0.13, 0.95)
                love.graphics.rectangle("fill", mx2+8, my2-24, tw2, 18, 5)
                love.graphics.setColor(0.48, 0.32, 0.78, 0.80)
                love.graphics.setLineWidth(1)
                love.graphics.rectangle("line", mx2+8, my2-24, tw2, 18, 5)
                if _fonts.sub then love.graphics.setFont(_fonts.sub) end
                love.graphics.setColor(1, 1, 0.82)
                love.graphics.print(tip, mx2+12, my2-22)
            end
        end

        -- SELL ALL button
        local bx2 = px + pw/2 - 80
        local by2 = py + ph - 52
        local bw2 = 160
        local bh2 = 34

        love.graphics.setColor(0, 0, 0, 0.30)
        love.graphics.rectangle("fill", bx2+2, by2+3, bw2, bh2, 7)
        love.graphics.setColor(0.22, 0.52, 0.28, 0.95)
        love.graphics.rectangle("fill", bx2, by2, bw2, bh2, 7)
        love.graphics.setColor(1, 1, 1, 0.12)
        love.graphics.rectangle("fill", bx2+2, by2+2, bw2-4, bh2/2, 5)
        love.graphics.setColor(0.32, 0.72, 0.38, 0.90)
        love.graphics.setLineWidth(1.5)
        love.graphics.rectangle("line", bx2, by2, bw2, bh2, 7)
        love.graphics.setLineWidth(1)
        if _fonts.sub then love.graphics.setFont(_fonts.sub) end
        love.graphics.setColor(0.85, 1.0, 0.88)
        love.graphics.printf("SELL ALL", bx2, by2 + bh2/2 - 6, bw2, "center")

    else
        -- ── SHOP TAB ──────────────────────────────────────────────────────────
        local iy = contentY + 4

        for idx, item in ipairs(SHOP) do
            local canAfford = self.shards >= item.cost
            local rowH = 62

            -- row shadow
            love.graphics.setColor(0, 0, 0, 0.22)
            love.graphics.rectangle("fill", px+18+2, iy+3, pw-36, rowH, 7)

            -- row body
            if canAfford then
                love.graphics.setColor(0.12, 0.08, 0.22, 0.92)
            else
                love.graphics.setColor(0.08, 0.06, 0.14, 0.88)
            end
            love.graphics.rectangle("fill", px+18, iy, pw-36, rowH, 7)

            -- top gloss
            love.graphics.setColor(1, 1, 1, canAfford and 0.06 or 0.02)
            love.graphics.rectangle("fill", px+20, iy+2, pw-40, rowH/2, 5)

            -- border
            if canAfford then
                love.graphics.setColor(0.45, 0.30, 0.72, 0.70)
            else
                love.graphics.setColor(0.22, 0.16, 0.36, 0.45)
            end
            love.graphics.setLineWidth(1)
            love.graphics.rectangle("line", px+18, iy, pw-36, rowH, 7)
            love.graphics.setLineWidth(1)

            -- colour dot (seed preview)
            local dotC = item.color or {0.5, 0.5, 0.5}
            love.graphics.setColor(dotC[1], dotC[2], dotC[3], canAfford and 0.90 or 0.40)
            love.graphics.circle("fill", px+42, iy + rowH/2, 10)
            love.graphics.setColor(1, 1, 1, canAfford and 0.30 or 0.10)
            love.graphics.circle("fill", px+39, iy + rowH/2 - 4, 4)

            -- item name
            if _fonts.menu then love.graphics.setFont(_fonts.menu) end
            if canAfford then
                love.graphics.setColor(0.90, 0.72, 1.0)
            else
                love.graphics.setColor(0.44, 0.36, 0.60)
            end
            love.graphics.print(item.name, px+60, iy+8)

            -- description
            if _fonts.sub then love.graphics.setFont(_fonts.sub) end
            love.graphics.setColor(canAfford and 0.58 or 0.36, 0.48, canAfford and 0.72 or 0.52, 0.85)
            love.graphics.print(item.desc, px+60, iy+28)

            -- cost
            love.graphics.setColor(canAfford and 0.72 or 0.40, canAfford and 0.50 or 0.36,
                                   canAfford and 1.0  or 0.58, 0.90)
            love.graphics.print(item.cost .. " Shards", px+60, iy+44)

            -- BUY button
            local bx2 = px + pw - 126
            local by2 = iy + rowH/2 - 15
            local bbw  = 96
            local bbh  = 30

            love.graphics.setColor(0, 0, 0, 0.25)
            love.graphics.rectangle("fill", bx2+2, by2+3, bbw, bbh, 6)

            if canAfford then
                love.graphics.setColor(0.22, 0.14, 0.40, 0.96)
            else
                love.graphics.setColor(0.10, 0.08, 0.16, 0.85)
            end
            love.graphics.rectangle("fill", bx2, by2, bbw, bbh, 6)

            love.graphics.setColor(1, 1, 1, canAfford and 0.10 or 0.03)
            love.graphics.rectangle("fill", bx2+2, by2+2, bbw-4, bbh/2, 4)

            if canAfford then
                love.graphics.setColor(0.68, 0.48, 1.0, 0.95)
                love.graphics.setLineWidth(1.5)
            else
                love.graphics.setColor(0.28, 0.20, 0.44, 0.45)
                love.graphics.setLineWidth(1)
            end
            love.graphics.rectangle("line", bx2, by2, bbw, bbh, 6)
            love.graphics.setLineWidth(1)

            if _fonts.sub then love.graphics.setFont(_fonts.sub) end
            if canAfford then
                love.graphics.setColor(0.88, 0.68, 1.0)
            else
                love.graphics.setColor(0.38, 0.30, 0.52, 0.60)
            end
            love.graphics.printf("BUY", bx2, by2 + bbh/2 - 6, bbw, "center")

            iy = iy + rowH + 8
        end
    end

    -- ── footer hint ───────────────────────────────────────────────────────────
    love.graphics.setColor(0.35, 0.24, 0.55, 0.45)
    love.graphics.rectangle("fill", px+20, py+ph-26, pw-40, 1)
    if _fonts.sub then love.graphics.setFont(_fonts.sub) end
    love.graphics.setColor(0.38, 0.28, 0.58, 0.65)
    love.graphics.printf("E or click outside to close", px, py+ph-20, pw, "center")

    if _fonts.normal then love.graphics.setFont(_fonts.normal) end
    love.graphics.setColor(1, 1, 1)
end

function GS:chestClick(mx, my, inventory, sprouts, world)
    if not self.chestOpen then return false end

    local W, H   = 800, 600
    local pw, ph = 560, 420
    local px, py = (W-pw)/2, (H-ph)/2

    -- click outside closes
    if mx < px or mx > px+pw or my < py or my > py+ph then
        self.chestOpen = false
        return true
    end

    -- tabs
    local tabW   = 130
    local tabH   = 28
    local tabY   = py + 58
    local tabGap = 10
    local tabsX  = px + (pw - (2*tabW + tabGap)) / 2
    for i = 1, 2 do
        local tx = tabsX + (i-1)*(tabW+tabGap)
        if mx >= tx and mx <= tx+tabW and my >= tabY and my <= tabY+tabH then
            self.shopTab = i
            return true
        end
    end

    local contentY = tabY + tabH + 10

    if self.shopTab == 1 then
        -- sell slots
        local cols = 8
        local sz   = 48
        local pad  = 7
        local ox   = px + (pw - (cols*(sz+pad) - pad)) / 2
        local oy   = contentY + 18
        for i = 1, #inventory.slots do
            local slot = inventory.slots[i]
            local col  = (i-1) % cols
            local row  = math.floor((i-1) / cols)
            local sx   = ox + col*(sz+pad)
            local sy   = oy + row*(sz+pad)
            if mx >= sx and mx <= sx+sz and my >= sy and my <= sy+sz then
                if slot.count > 0 then
                    self:sellItem(slot.itemType, slot.count)
                    slot.itemType = 0
                    slot.count    = 0
                end
                return true
            end
        end
        -- sell all button
        local bx2 = px + pw/2 - 80
        local by2 = py + ph - 52
        if mx >= bx2 and mx <= bx2+160 and my >= by2 and my <= by2+34 then
            for _, slot in ipairs(inventory.slots) do
                if slot.count > 0 and (B.VALUE[slot.itemType] or 0) > 0 then
                    self:sellItem(slot.itemType, slot.count)
                    slot.itemType = 0
                    slot.count    = 0
                end
            end
            return true
        end
    else
        -- shop buy buttons
        local iy = contentY + 4
        for i = 1, #SHOP do
            local rowH = 62
            local bx2  = px + pw - 126
            local by2  = iy + rowH/2 - 15
            if mx >= bx2 and mx <= bx2+96 and my >= by2 and my <= by2+30 then
                local ok, msg = self:buyItem(i, inventory, sprouts, world)
                if not ok then self:addNotice(msg) end
                return true
            end
            iy = iy + rowH + 8
        end
    end

    return true
end

return GS