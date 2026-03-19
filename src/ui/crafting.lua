-- crafting.lua  ·  Verdant Protocol
-- Workbench crafting system. Opened by right-clicking a WORKBENCH tile.
-- Reads/writes directly to the player's inventory.

local B = require("src.core.blocks")

local Crafting = {}
Crafting.__index = Crafting

-- ── Recipes ───────────────────────────────────────────────────────────────────
-- inputs: list of {id=blockID, n=count}
-- output: {id=blockID, n=count}

local RECIPES = {
    {
        id     = "wall_panel",
        name   = "Wall Panel",
        inputs = { {id=B.ID.STONE, n=4} },
        output = {id=B.ID.WALL, n=2},
        desc   = "Solid defense barrier. Blocks blight creatures.",
        color  = {0.45, 0.42, 0.55},
    },
    {
        id     = "turret_lens",
        name   = "Laser Turret",
        inputs = { {id=B.ID.GLOWLEAF, n=2}, {id=B.ID.STONE, n=5} },
        output = {id=B.ID.TURRET, n=1},
        desc   = "Auto-fires at blight creatures. Needs Energy Cells.",
        color  = {0.25, 0.75, 1.00},
    },
    {
        id     = "energy_cell",
        name   = "Energy Cell",
        inputs = { {id=B.ID.EMBERLEAF, n=1}, {id=B.ID.SEED_STONE, n=1} },
        output = {id=B.ID.ENERGY_CELL, n=3},
        desc   = "Turret fuel. Powers 30 shots per cell.",
        color  = {1.00, 0.60, 0.15},
    },
    {
        id     = "repair_kit",
        name   = "Repair Kit",
        inputs = { {id=B.ID.LIVE_DIRT, n=3}, {id=B.ID.SEED_GRASS, n=1} },
        output = {id=B.ID.REPAIR_KIT, n=1},
        desc   = "Repairs 50% of a wall's health.",
        color  = {0.35, 0.85, 0.45},
    },
}

-- Fonts injected from main.lua
local _fonts = {}
function Crafting.setFonts(t) _fonts = t end

-- ── Constructor ───────────────────────────────────────────────────────────────

function Crafting.new(inventory, gameState)
    local self        = setmetatable({}, Crafting)
    self.inventory    = inventory
    self.gameState    = gameState
    self.open         = false
    self.selection    = 1
    self.hover        = 0
    self.btnRects     = {}
    return self
end

-- ── Logic ─────────────────────────────────────────────────────────────────────

function Crafting:_countItem(id)
    local total = 0
    for _, slot in ipairs(self.inventory.slots) do
        if slot.itemType == id then total = total + slot.count end
    end
    return total
end

function Crafting:_consumeItem(id, n)
    local remaining = n
    for _, slot in ipairs(self.inventory.slots) do
        if slot.itemType == id and remaining > 0 then
            local take = math.min(slot.count, remaining)
            slot.count    = slot.count - take
            remaining     = remaining  - take
            if slot.count == 0 then slot.itemType = 0 end
        end
    end
end

function Crafting:canCraft(recipe)
    for _, inp in ipairs(recipe.inputs) do
        if self:_countItem(inp.id) < inp.n then return false end
    end
    return true
end

function Crafting:craft(recipe)
    if not self:canCraft(recipe) then return false end
    for _, inp in ipairs(recipe.inputs) do
        self:_consumeItem(inp.id, inp.n)
    end
    self.inventory:addItem(recipe.output.id, recipe.output.n)
    if self.gameState then
        self.gameState:addNotice("Crafted: " .. recipe.name)
        if self.gameState.particles then
            self.gameState.particles:spawnShard(400, 300)
        end
    end
    return true
end

-- ── Input ─────────────────────────────────────────────────────────────────────

function Crafting:keypressed(key)
    if not self.open then return end
    if key == "escape" or key == "e" then
        self.open = false
    elseif key == "up" or key == "w" then
        self.selection = math.max(1, self.selection - 1)
    elseif key == "down" or key == "s" then
        self.selection = math.min(#RECIPES, self.selection + 1)
    elseif key == "return" or key == "kpenter" then
        self:craft(RECIPES[self.selection])
    end
end

function Crafting:mousepressed(mx, my)
    if not self.open then return false end

    local W, H   = 800, 600
    local pw, ph = 520, 400
    local px, py = (W-pw)/2, (H-ph)/2

    -- click outside closes
    if mx < px or mx > px+pw or my < py or my > py+ph then
        self.open = false
        return true
    end

    -- recipe rows
    for i, r in ipairs(self.btnRects) do
        if mx >= r.x and mx <= r.x+r.w and my >= r.y and my <= r.y+r.h then
            self.selection = i
            self:craft(RECIPES[i])
            return true
        end
    end

    return true
end

function Crafting:update(mx, my)
    if not self.open then return end
    self.hover = 0
    for i, r in ipairs(self.btnRects) do
        if mx >= r.x and mx <= r.x+r.w and my >= r.y and my <= r.y+r.h then
            self.hover     = i
            self.selection = i
        end
    end
end

-- ── Draw ──────────────────────────────────────────────────────────────────────

function Crafting:draw()
    if not self.open then return end

    local W, H   = 800, 600
    local pw, ph = 520, 400
    local px, py = (W-pw)/2, (H-ph)/2
    local R      = 10

    -- backdrop
    love.graphics.setColor(0, 0, 0, 0.68)
    love.graphics.rectangle("fill", 0, 0, W, H)

    -- panel
    love.graphics.setColor(0.06, 0.04, 0.13, 0.98)
    love.graphics.rectangle("fill", px, py, pw, ph, R)
    love.graphics.setColor(1, 1, 1, 0.04)
    love.graphics.rectangle("fill", px+3, py+3, pw-6, 18, R-2)
    love.graphics.setColor(0.48, 0.32, 0.78, 0.85)
    love.graphics.setLineWidth(1.5)
    love.graphics.rectangle("line", px, py, pw, ph, R)
    love.graphics.setLineWidth(1)
    love.graphics.setColor(0.55, 0.35, 0.90, 0.70)
    love.graphics.rectangle("fill", px+R, py, pw-R*2, 3, 2)

    -- header
    if _fonts.menu then love.graphics.setFont(_fonts.menu) end
    love.graphics.setColor(0.80, 0.60, 1.0)
    love.graphics.printf("WORKBENCH", px, py+14, pw, "center")
    if _fonts.sub then love.graphics.setFont(_fonts.sub) end
    love.graphics.setColor(0.42, 0.30, 0.62, 0.80)
    love.graphics.printf("Craft components and defenses", px, py+35, pw, "center")

    love.graphics.setColor(0.35, 0.24, 0.55, 0.45)
    love.graphics.rectangle("fill", px+20, py+52, pw-40, 1)

    -- recipes
    local iy   = py + 60
    local rowH = 72
    self.btnRects = {}

    for i, recipe in ipairs(RECIPES) do
        local canCraft = self:canCraft(recipe)
        local sel      = (i == self.selection)
        local hov      = (i == self.hover)

        table.insert(self.btnRects, {x=px+18, y=iy, w=pw-36, h=rowH-6})

        -- row shadow
        love.graphics.setColor(0, 0, 0, 0.22)
        love.graphics.rectangle("fill", px+20, iy+3, pw-36, rowH-6, 7)

        -- row body
        if sel or hov then
            love.graphics.setColor(0.14, 0.09, 0.26, 0.95)
        else
            love.graphics.setColor(0.09, 0.06, 0.16, 0.88)
        end
        love.graphics.rectangle("fill", px+18, iy, pw-36, rowH-6, 7)

        -- gloss
        love.graphics.setColor(1, 1, 1, canCraft and 0.06 or 0.02)
        love.graphics.rectangle("fill", px+20, iy+2, pw-40, (rowH-6)/2, 5)

        -- border
        if sel then
            love.graphics.setColor(0.68, 0.48, 1.0, 0.95)
            love.graphics.setLineWidth(1.5)
        elseif canCraft then
            love.graphics.setColor(0.42, 0.28, 0.68, 0.65)
            love.graphics.setLineWidth(1)
        else
            love.graphics.setColor(0.22, 0.16, 0.36, 0.40)
            love.graphics.setLineWidth(1)
        end
        love.graphics.rectangle("line", px+18, iy, pw-36, rowH-6, 7)
        love.graphics.setLineWidth(1)

        -- output colour dot
        local dc = recipe.color or {0.5,0.5,0.5}
        love.graphics.setColor(dc[1], dc[2], dc[3], canCraft and 0.90 or 0.35)
        love.graphics.circle("fill", px+40, iy+(rowH-6)/2, 10)
        love.graphics.setColor(1,1,1, canCraft and 0.28 or 0.08)
        love.graphics.circle("fill", px+37, iy+(rowH-6)/2-4, 4)

        -- name
        if _fonts.menu then love.graphics.setFont(_fonts.menu) end
        love.graphics.setColor(canCraft and 0.90 or 0.42,
                               canCraft and 0.72 or 0.36,
                               canCraft and 1.00 or 0.58)
        love.graphics.print(recipe.name, px+58, iy+6)

        -- description
        if _fonts.sub then love.graphics.setFont(_fonts.sub) end
        love.graphics.setColor(0.52, 0.42, 0.68, canCraft and 0.85 or 0.50)
        love.graphics.print(recipe.desc, px+58, iy+24)

        -- inputs list
        local ix = px+58
        for _, inp in ipairs(recipe.inputs) do
            local have = self:_countItem(inp.id)
            local nm   = B.NAME[inp.id] or "?"
            local ok   = have >= inp.n
            love.graphics.setColor(ok and 0.45 or 0.72,
                                   ok and 0.88 or 0.32,
                                   ok and 0.52 or 0.28, 0.90)
            love.graphics.print(nm .. " x" .. inp.n .. " (" .. have .. ")", ix, iy+42)
            ix = ix + #(nm .. " x" .. inp.n .. " (" .. have .. ")") * 6 + 14
        end

        -- output label
        local onm = B.NAME[recipe.output.id] or "?"
        love.graphics.setColor(0.65, 0.48, 0.90, 0.70)
        love.graphics.print("=> " .. onm .. " x" .. recipe.output.n, px+pw-170, iy+24)

        -- CRAFT button
        local bx2 = px + pw - 110
        local by2 = iy + (rowH-6)/2 - 15
        love.graphics.setColor(0, 0, 0, 0.25)
        love.graphics.rectangle("fill", bx2+2, by2+3, 88, 30, 6)
        if canCraft then
            love.graphics.setColor(0.22, 0.14, 0.40, 0.96)
        else
            love.graphics.setColor(0.10, 0.08, 0.16, 0.85)
        end
        love.graphics.rectangle("fill", bx2, by2, 88, 30, 6)
        love.graphics.setColor(1,1,1, canCraft and 0.10 or 0.03)
        love.graphics.rectangle("fill", bx2+2, by2+2, 84, 15, 4)
        if canCraft then
            love.graphics.setColor(0.68, 0.48, 1.0, 0.95)
            love.graphics.setLineWidth(1.5)
        else
            love.graphics.setColor(0.28, 0.20, 0.44, 0.45)
            love.graphics.setLineWidth(1)
        end
        love.graphics.rectangle("line", bx2, by2, 88, 30, 6)
        love.graphics.setLineWidth(1)
        if _fonts.sub then love.graphics.setFont(_fonts.sub) end
        love.graphics.setColor(canCraft and 0.88 or 0.38,
                               canCraft and 0.68 or 0.30,
                               canCraft and 1.00 or 0.52)
        love.graphics.printf("CRAFT", bx2, by2+9, 88, "center")

        iy = iy + rowH
    end

    -- footer
    love.graphics.setColor(0.35, 0.24, 0.55, 0.45)
    love.graphics.rectangle("fill", px+20, py+ph-26, pw-40, 1)
    if _fonts.sub then love.graphics.setFont(_fonts.sub) end
    love.graphics.setColor(0.38, 0.28, 0.58, 0.65)
    love.graphics.printf("E or click outside to close", px, py+ph-20, pw, "center")

    if _fonts.normal then love.graphics.setFont(_fonts.normal) end
    love.graphics.setColor(1, 1, 1)
end

return Crafting