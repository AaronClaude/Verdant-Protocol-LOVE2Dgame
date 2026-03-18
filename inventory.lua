-- inventory.lua
local B = require("blocks")

local Inventory = {}
Inventory.__index = Inventory

local SLOTS = 8
local SZ    = 50
local PAD   = 5
local HUD_Y = 600 - SZ - 10
local HUD_X = (800 - (SLOTS*(SZ+PAD) - PAD)) / 2

function Inventory.new()
    local self = setmetatable({}, Inventory)
    self.slots    = {}
    self.popTimer = {}
    for i = 1, SLOTS do
        self.slots[i]    = {itemType=0, count=0}
        self.popTimer[i] = 0
    end
    self.selected = 1
    return self
end

function Inventory:addItem(itemType, count)
    count = count or 1
    if not itemType or itemType == 0 then return end
    for i = 1, SLOTS do
        if self.slots[i].itemType == itemType then
            self.slots[i].count = self.slots[i].count + count
            self.popTimer[i]    = 0.35
            return
        end
    end
    for i = 1, SLOTS do
        if self.slots[i].count == 0 then
            self.slots[i] = {itemType=itemType, count=count}
            self.popTimer[i] = 0.35
            return
        end
    end
end

function Inventory:getSelected()
    local s = self.slots[self.selected]
    if s and s.count > 0 then return s.itemType end
    return nil
end

function Inventory:removeSelected(n)
    n = n or 1
    local s = self.slots[self.selected]
    if s and s.count > 0 then
        s.count = s.count - n
        if s.count <= 0 then
            s.itemType = 0
            s.count    = 0
        end
    end
end

function Inventory:keypressed(key)
    local n = tonumber(key)
    if n and n >= 1 and n <= SLOTS then
        self.selected = n
    end
end

function Inventory:saveData()
    local t = {}
    for i = 1, SLOTS do
        t[i] = {itemType=self.slots[i].itemType, count=self.slots[i].count}
    end
    return {slots=t, selected=self.selected}
end

function Inventory:loadData(data)
    if not data then return end
    if data.slots then
        for i = 1, SLOTS do
            if data.slots[i] then
                self.slots[i] = {
                    itemType = data.slots[i].itemType or 0,
                    count    = data.slots[i].count    or 0,
                }
            end
        end
    end
    self.selected = data.selected or 1
end

function Inventory:update(dt)
    for i = 1, SLOTS do
        if self.popTimer[i] > 0 then
            self.popTimer[i] = math.max(0, self.popTimer[i] - dt)
        end
    end
end

function Inventory:draw()
    local R = 7   -- corner radius

    -- ── outer backing bar ────────────────────────────────────────────────────
    local barW = SLOTS * (SZ + PAD) - PAD + 16
    local barX = HUD_X - 8
    local barY = HUD_Y - 8
    local barH = SZ + 16

    love.graphics.setColor(0.06, 0.04, 0.12, 0.88)
    love.graphics.rectangle("fill", barX, barY, barW, barH, R+2)
    love.graphics.setColor(0.35, 0.25, 0.55, 0.65)
    love.graphics.setLineWidth(1.5)
    love.graphics.rectangle("line", barX, barY, barW, barH, R+2)
    love.graphics.setLineWidth(1)

    -- ── slots ─────────────────────────────────────────────────────────────────
    for i = 1, SLOTS do
        local sx  = HUD_X + (i-1)*(SZ+PAD)
        local pop = math.sin(self.popTimer[i] / 0.35 * math.pi) * 6
        local sy  = HUD_Y - pop

        -- drop shadow
        love.graphics.setColor(0, 0, 0, 0.30)
        love.graphics.rectangle("fill", sx+2, sy+3, SZ, SZ, R)

        -- slot body
        if i == self.selected then
            love.graphics.setColor(0.20, 0.14, 0.36, 0.96)
        else
            love.graphics.setColor(0.09, 0.07, 0.16, 0.90)
        end
        love.graphics.rectangle("fill", sx, sy, SZ, SZ, R)

        -- subtle top gloss
        love.graphics.setColor(1, 1, 1, i == self.selected and 0.10 or 0.05)
        love.graphics.rectangle("fill", sx+2, sy+2, SZ-4, SZ/2 - 2, R-1)

        -- border
        if i == self.selected then
            love.graphics.setColor(0.68, 0.48, 1.0, 1.0)
            love.graphics.setLineWidth(2)
        else
            love.graphics.setColor(0.30, 0.24, 0.48, 0.65)
            love.graphics.setLineWidth(1)
        end
        love.graphics.rectangle("line", sx, sy, SZ, SZ, R)
        love.graphics.setLineWidth(1)

        -- slot number
        love.graphics.setColor(0.42, 0.36, 0.58, 0.75)
        love.graphics.print(i, sx+4, sy+3)

        -- ── item icon ─────────────────────────────────────────────────────────
        local slot = self.slots[i]
        if slot.count > 0 then
            local c  = B.COLOR[slot.itemType] or {0.5, 0.5, 0.5}
            local bx = sx + 9
            local by = sy + 9
            local bs = SZ - 18

            -- icon shadow
            love.graphics.setColor(0, 0, 0, 0.30)
            love.graphics.rectangle("fill", bx+2, by+2, bs, bs, 4)

            -- icon face
            love.graphics.setColor(c[1], c[2], c[3])
            love.graphics.rectangle("fill", bx, by, bs, bs, 4)

            -- top gloss
            love.graphics.setColor(1, 1, 1, 0.22)
            love.graphics.rectangle("fill", bx+1, by+1, bs-2, bs/2 - 1, 3)

            -- seed marker: small green circle on top
            local isSeed = (slot.itemType == B.ID.SEED_GRASS
                         or slot.itemType == B.ID.SEED_WOOD
                         or slot.itemType == B.ID.SEED_STONE
                         or slot.itemType == B.ID.SEED_DIRT)
            if isSeed then
                love.graphics.setColor(0.20, 0.75, 0.15)
                love.graphics.circle("fill", bx + bs/2, by + 5, 4)
                love.graphics.setColor(0.50, 1.0, 0.35, 0.60)
                love.graphics.circle("fill", bx + bs/2 - 1, by + 4, 2)
            end

            -- count badge
            if slot.count > 1 then
                local cnt = tostring(slot.count)
                local bw2 = #cnt * 6 + 6
                love.graphics.setColor(0, 0, 0, 0.75)
                love.graphics.rectangle("fill", sx+SZ-bw2-2, sy+SZ-14, bw2+2, 13, 3)
                love.graphics.setColor(1, 1, 0.78)
                love.graphics.print(cnt, sx+SZ-bw2-1, sy+SZ-14)
            end
        end
    end

    -- ── selected item tooltip ─────────────────────────────────────────────────
    local s = self.slots[self.selected]
    if s and s.count > 0 then
        local nm    = B.NAME[s.itemType] or "?"
        local val   = B.VALUE[s.itemType] or 0
        local label = val > 0 and (nm .. "  +" .. val) or nm
        local tw    = #label * 6 + 20
        local tx2   = 400 - tw/2
        local ty2   = HUD_Y - 24

        love.graphics.setColor(0.06, 0.04, 0.12, 0.90)
        love.graphics.rectangle("fill", tx2, ty2, tw, 18, 5)
        love.graphics.setColor(0.45, 0.34, 0.70, 0.75)
        love.graphics.setLineWidth(1)
        love.graphics.rectangle("line", tx2, ty2, tw, 18, 5)
        love.graphics.setColor(1, 1, 0.82)
        love.graphics.printf(label, tx2, ty2+3, tw, "center")
    end

    love.graphics.setColor(1, 1, 1)
end

return Inventory