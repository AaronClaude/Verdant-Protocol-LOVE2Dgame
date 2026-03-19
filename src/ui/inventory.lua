-- inventory.lua  ·  Verdant Protocol
-- Hotbar (8 slots, always visible) + Bag (12 slots, draggable panel)
-- Tab or the arrow button toggles the bag open/closed.
-- Drag the handle to reposition; camera offsets opposite direction.

local B = require("src.core.blocks")

local Inventory = {}
Inventory.__index = Inventory

-- ── Layout constants ──────────────────────────────────────────────────────────
local HOTBAR_SLOTS = 8
local BAG_SLOTS    = 12
local TOTAL_SLOTS  = HOTBAR_SLOTS + BAG_SLOTS

local SZ  = 44   -- slot size
local PAD = 5    -- slot padding

-- Hotbar sits at the bottom centre (fixed)
local HB_Y = 600 - SZ - 10
local HB_X = (800 - (HOTBAR_SLOTS * (SZ+PAD) - PAD)) / 2

-- Bag panel: 4 columns × 3 rows
local BAG_COLS   = 4
local BAG_ROWS   = 3
local BAG_W      = BAG_COLS * (SZ+PAD) - PAD + 20
local BAG_X      = (800 - BAG_W) / 2

-- How far the bag panel can travel above the hotbar (max upward slide in px)
local BAG_MAX_UP = 220

-- ── Constructor ───────────────────────────────────────────────────────────────

function Inventory.new(particles, playerRef)
    local self = setmetatable({}, Inventory)

    self.slots      = {}
    self.popTimer   = {}
    self.clickTimer = {}
    for i = 1, TOTAL_SLOTS do
        self.slots[i]      = {itemType=0, count=0}
        self.popTimer[i]   = 0
        self.clickTimer[i] = 0
    end

    self.selected  = 1
    self.hoverSlot = 0
    self.slotRects = {}   -- all slot hit-rects, rebuilt each draw

    -- bag panel state
    self.bagOpen    = false
    self.bagOffsetY = 0       -- 0 = just above hotbar; increases upward
    self.bagTargetY = 0       -- smooth slide target

    -- drag state
    self.dragging    = false
    self.dragStartMY = 0
    self.dragStartOY = 0

    -- action button rects (rebuilt in draw)
    self.dropBtnRect  = nil
    self.trashBtnRect = nil
    self.toggleRect   = nil   -- arrow toggle button on hotbar

    -- particles / player refs
    self.particles = particles
    self.playerRef = playerRef

    return self
end

function Inventory:setPlayer(p) self.playerRef = p end

-- ── Camera offset ─────────────────────────────────────────────────────────────
-- Returns how many pixels the game camera's playerScreenY should shift down
-- when the bag is open and dragged up. Range 0..~80.
function Inventory:getCameraOffset()
    if not self.bagOpen then return 0 end
    -- map bagOffsetY (0..BAG_MAX_UP) to camera offset (0..80)
    return math.floor(self.bagOffsetY * 0.36)
end

-- ── Item management ───────────────────────────────────────────────────────────

function Inventory:addItem(itemType, count)
    count = count or 1
    if not itemType or itemType == 0 then return end
    -- stack into existing slot
    for i = 1, TOTAL_SLOTS do
        if self.slots[i].itemType == itemType then
            self.slots[i].count = self.slots[i].count + count
            self.popTimer[i]    = 0.30
            return
        end
    end
    -- new slot
    for i = 1, TOTAL_SLOTS do
        if self.slots[i].count == 0 then
            self.slots[i]      = {itemType=itemType, count=count}
            self.popTimer[i]   = 0.30
            self.clickTimer[i] = 0.18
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
        if s.count <= 0 then s.itemType=0; s.count=0 end
    end
end

function Inventory:removeFromSlot(i, n)
    n = n or 1
    local s = self.slots[i]
    if s and s.count > 0 then
        s.count = s.count - n
        if s.count <= 0 then s.itemType=0; s.count=0 end
    end
end

-- ── Drop / Trash ──────────────────────────────────────────────────────────────

function Inventory:dropSlot(i)
    local slot = self.slots[i]
    if not slot or slot.count == 0 then return end
    if self.particles and self.playerRef then
        local p   = self.playerRef
        local wx  = p.x + p.w/2
        local wy  = p.y + p.h/2
        local col = B.COLOR[slot.itemType] or {0.6,0.6,0.6}
        self.particles:spawn(wx, wy, col, {
            count=10, kind="square",
            minSpd=60, maxSpd=200,
            minSz=2,   maxSz=6,
            gravity=300, upBias=130,
        })
        self.particles:spawnItemDrop(wx, wy, slot.itemType, col)
    end
    slot.itemType=0; slot.count=0
    self.clickTimer[i] = 0.22
end

function Inventory:trashSlot(i)
    local slot = self.slots[i]
    if not slot or slot.count == 0 then return end
    if self.particles and self.playerRef then
        local p = self.playerRef
        self.particles:spawn(p.x+p.w/2, p.y+p.h/2, {0.45,0.42,0.48}, {
            count=7, kind="circle",
            minSpd=20, maxSpd=65,
            minSz=2,   maxSz=4,
            gravity=55, upBias=85,
        })
    end
    slot.itemType=0; slot.count=0
    self.clickTimer[i] = 0.18
end

-- ── Input ─────────────────────────────────────────────────────────────────────

function Inventory:keypressed(key)
    if key == "tab" then
        self:toggleBag()
        return
    end
    local n = tonumber(key)
    if n and n >= 1 and n <= HOTBAR_SLOTS then
        self.clickTimer[n] = 0.22
        self.selected = n
    end
end

function Inventory:toggleBag()
    self.bagOpen = not self.bagOpen
    if self.bagOpen then
        self.bagTargetY = 170   -- default open position
    else
        self.bagTargetY = 0
    end
end

-- Returns true if click consumed
function Inventory:mousepressed(mx, my, button)
    if button == 1 then
        -- toggle button
        if self.toggleRect then
            local r = self.toggleRect
            if mx >= r.x and mx <= r.x+r.w and my >= r.y and my <= r.y+r.h then
                self:toggleBag()
                return true
            end
        end

        -- drag handle (top strip of bag panel)
        if self.bagOpen and self.dragHandleRect then
            local r = self.dragHandleRect
            if mx >= r.x and mx <= r.x+r.w and my >= r.y and my <= r.y+r.h then
                self.dragging    = true
                self.dragStartMY = my
                self.dragStartOY = self.bagOffsetY
                return true
            end
        end

        -- drop button
        if self.dropBtnRect and self.bagOpen then
            local r = self.dropBtnRect
            if mx >= r.x and mx <= r.x+r.w and my >= r.y and my <= r.y+r.h then
                self:dropSlot(self.selected)
                return true
            end
        end

        -- trash button
        if self.trashBtnRect and self.bagOpen then
            local r = self.trashBtnRect
            if mx >= r.x and mx <= r.x+r.w and my >= r.y and my <= r.y+r.h then
                self:trashSlot(self.selected)
                return true
            end
        end

        -- slot clicks
        for i, r in ipairs(self.slotRects) do
            if mx >= r.x and mx <= r.x+r.w and my >= r.y and my <= r.y+r.h then
                self.selected      = i
                self.clickTimer[i] = 0.26
                return true
            end
        end

    elseif button == 2 then
        -- right-click on slot: drop
        for i, r in ipairs(self.slotRects) do
            if mx >= r.x and mx <= r.x+r.w and my >= r.y and my <= r.y+r.h then
                if self.slots[i].count > 0 then
                    self:dropSlot(i)
                end
                return true
            end
        end
    end

    return false
end

function Inventory:mousereleased(mx, my, button)
    if button == 1 then self.dragging = false end
end

function Inventory:mousemoved(mx, my)
    if self.dragging then
        local dy = self.dragStartMY - my   -- drag up = positive
        self.bagTargetY = math.max(60, math.min(BAG_MAX_UP, self.dragStartOY + dy))
    end
end

function Inventory:updateHover(mx, my)
    self.hoverSlot = 0
    for i, r in ipairs(self.slotRects) do
        if mx >= r.x and mx <= r.x+r.w and my >= r.y and my <= r.y+r.h then
            self.hoverSlot = i
            break
        end
    end
end

-- ── Update ────────────────────────────────────────────────────────────────────

function Inventory:update(dt)
    for i = 1, TOTAL_SLOTS do
        if self.popTimer[i]   > 0 then self.popTimer[i]   = math.max(0, self.popTimer[i]   - dt) end
        if self.clickTimer[i] > 0 then self.clickTimer[i] = math.max(0, self.clickTimer[i] - dt) end
    end
    -- smooth bag slide
    local diff = self.bagTargetY - self.bagOffsetY
    if math.abs(diff) > 0.5 then
        self.bagOffsetY = self.bagOffsetY + diff * math.min(1, dt * 14)
    else
        self.bagOffsetY = self.bagTargetY
    end
end

-- ── Save / Load ───────────────────────────────────────────────────────────────

function Inventory:saveData()
    local t = {}
    for i = 1, TOTAL_SLOTS do
        t[i] = {itemType=self.slots[i].itemType, count=self.slots[i].count}
    end
    return {slots=t, selected=self.selected}
end

function Inventory:loadData(data)
    if not data then return end
    if data.slots then
        for i = 1, TOTAL_SLOTS do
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

-- ── Draw helpers ──────────────────────────────────────────────────────────────

local function drawSlot(sx, sy, isSel, isHov, now, R)
    love.graphics.setColor(0, 0, 0, 0.28)
    love.graphics.rectangle("fill", sx+2, sy+3, SZ, SZ, R)

    if isSel then
        love.graphics.setColor(0.22, 0.15, 0.38, 0.98)
    elseif isHov then
        love.graphics.setColor(0.14, 0.10, 0.25, 0.95)
    else
        love.graphics.setColor(0.09, 0.07, 0.16, 0.90)
    end
    love.graphics.rectangle("fill", sx, sy, SZ, SZ, R)

    love.graphics.setColor(1, 1, 1, isSel and 0.12 or (isHov and 0.08 or 0.05))
    love.graphics.rectangle("fill", sx+2, sy+2, SZ-4, SZ/2-2, R-1)

    if isSel then
        love.graphics.setColor(0.68, 0.48, 1.0, 1.0)
        love.graphics.setLineWidth(2)
    elseif isHov then
        love.graphics.setColor(0.50, 0.36, 0.80, 0.85)
        love.graphics.setLineWidth(1.5)
    else
        love.graphics.setColor(0.30, 0.24, 0.48, 0.65)
        love.graphics.setLineWidth(1)
    end
    love.graphics.rectangle("line", sx, sy, SZ, SZ, R)
    love.graphics.setLineWidth(1)

    if isSel then
        local pulse = math.sin(now * 3.5) * 0.25 + 0.75
        love.graphics.setColor(0.55, 0.35, 0.95, 0.14 * pulse)
        love.graphics.rectangle("fill", sx-4, sy-4, SZ+8, SZ+8, R+3)
    end
end

local function drawItemIcon(sx, sy, slot)
    if slot.count == 0 then return end
    local c  = B.COLOR[slot.itemType] or {0.5,0.5,0.5}
    local bx = sx + 7
    local by = sy + 7
    local bs = SZ - 14

    love.graphics.setColor(0, 0, 0, 0.28)
    love.graphics.rectangle("fill", bx+2, by+2, bs, bs, 4)
    love.graphics.setColor(c[1], c[2], c[3])
    love.graphics.rectangle("fill", bx, by, bs, bs, 4)
    love.graphics.setColor(1, 1, 1, 0.20)
    love.graphics.rectangle("fill", bx+1, by+1, bs-2, bs/2-1, 3)

    local isSeed = (slot.itemType == B.ID.SEED_GRASS or slot.itemType == B.ID.SEED_WOOD
                 or slot.itemType == B.ID.SEED_STONE  or slot.itemType == B.ID.SEED_DIRT)
    if isSeed then
        love.graphics.setColor(0.20, 0.75, 0.15)
        love.graphics.circle("fill", bx+bs/2, by+5, 3)
        love.graphics.setColor(0.50, 1.0, 0.35, 0.55)
        love.graphics.circle("fill", bx+bs/2-1, by+4, 1.5)
    end

    if slot.count > 1 then
        local cnt = tostring(slot.count)
        local bw2 = #cnt * 6 + 5
        love.graphics.setColor(0, 0, 0, 0.72)
        love.graphics.rectangle("fill", sx+SZ-bw2-2, sy+SZ-13, bw2+2, 12, 3)
        love.graphics.setColor(1, 1, 0.78)
        love.graphics.print(cnt, sx+SZ-bw2-1, sy+SZ-13)
    end
end

-- ── Draw ──────────────────────────────────────────────────────────────────────

function Inventory:draw()
    local R   = 7
    local now = love.timer.getTime()
    self.slotRects = {}

    -- ── compute bag panel position ────────────────────────────────────────────
    local bagPanelH = BAG_ROWS*(SZ+PAD) - PAD + 70   -- slots + header + buttons
    local bagY      = HB_Y - self.bagOffsetY - bagPanelH - 6

    -- ── BAG PANEL (drawn first, behind hotbar) ────────────────────────────────
    if self.bagOpen or self.bagOffsetY > 1 then
        local alpha = math.min(1, self.bagOffsetY / 40)

        -- panel backing
        love.graphics.setColor(0.06, 0.04, 0.13, 0.94 * alpha)
        love.graphics.rectangle("fill", BAG_X-2, bagY, BAG_W+4, bagPanelH, R+2)
        love.graphics.setColor(0.40, 0.28, 0.65, 0.70 * alpha)
        love.graphics.setLineWidth(1.5)
        love.graphics.rectangle("line", BAG_X-2, bagY, BAG_W+4, bagPanelH, R+2)
        love.graphics.setLineWidth(1)

        -- ── drag handle ───────────────────────────────────────────────────────
        local handleH = 20
        local handleY = bagY + bagPanelH - handleH   -- bottom of panel, above hotbar
        -- actually put it at the top of the panel for natural drag
        handleY = bagY

        self.dragHandleRect = {x=BAG_X-2, y=handleY, w=BAG_W+4, h=handleH}

        love.graphics.setColor(0.35, 0.24, 0.55, 0.55 * alpha)
        love.graphics.rectangle("fill", BAG_X-2, handleY, BAG_W+4, handleH, R+2)

        -- drag grip dots
        love.graphics.setColor(0.60, 0.45, 0.85, 0.70 * alpha)
        for di = 0, 4 do
            love.graphics.circle("fill", BAG_X + BAG_W/2 - 20 + di*10, handleY+10, 2)
        end

        -- panel title
        love.graphics.setColor(0.70, 0.52, 0.95, 0.85 * alpha)
        love.graphics.printf("INVENTORY", BAG_X-2, handleY+4, BAG_W+4, "center")

        -- ── action buttons (DROP + TRASH) ────────────────────────────────────
        local btnY  = bagY + handleH + 6
        local btnH  = 22
        local btnW  = (BAG_W - 10) / 2

        self.dropBtnRect  = {x=BAG_X,         y=btnY, w=btnW, h=btnH}
        self.trashBtnRect = {x=BAG_X+btnW+10,  y=btnY, w=btnW, h=btnH}

        local selHasItem = self.slots[self.selected].count > 0
        local lmx, lmy  = love.mouse.getPosition()

        local function drawActionBtn(r, label, col)
            local hov = (lmx >= r.x and lmx <= r.x+r.w and lmy >= r.y and lmy <= r.y+r.h)
            love.graphics.setColor(0, 0, 0, 0.25 * alpha)
            love.graphics.rectangle("fill", r.x+2, r.y+3, r.w, r.h, 5)
            if hov and selHasItem then
                love.graphics.setColor(col[1]*0.28, col[2]*0.28, col[3]*0.28, alpha)
            else
                love.graphics.setColor(0.10, 0.07, 0.18, 0.90 * alpha)
            end
            love.graphics.rectangle("fill", r.x, r.y, r.w, r.h, 5)
            love.graphics.setColor(1,1,1, 0.06 * alpha)
            love.graphics.rectangle("fill", r.x+2, r.y+2, r.w-4, r.h/2, 4)
            if hov and selHasItem then
                love.graphics.setColor(col[1], col[2], col[3], alpha)
                love.graphics.setLineWidth(1.5)
            else
                love.graphics.setColor(col[1]*0.50, col[2]*0.50, col[3]*0.50, (selHasItem and 0.60 or 0.30) * alpha)
                love.graphics.setLineWidth(1)
            end
            love.graphics.rectangle("line", r.x, r.y, r.w, r.h, 5)
            love.graphics.setLineWidth(1)
            love.graphics.setColor(
                hov and selHasItem and col[1] or col[1]*0.70,
                hov and selHasItem and col[2] or col[2]*0.70,
                hov and selHasItem and col[3] or col[3]*0.70,
                (selHasItem and 1.0 or 0.35) * alpha)
            love.graphics.printf(label, r.x, r.y + btnH/2 - 7, r.w, "center")
        end

        drawActionBtn(self.dropBtnRect,  "DROP",  {0.35, 0.90, 0.48})
        drawActionBtn(self.trashBtnRect, "TRASH", {0.90, 0.32, 0.32})

        -- ── bag slots ─────────────────────────────────────────────────────────
        local slotsStartY = btnY + btnH + 8

        for bi = 1, BAG_SLOTS do
            local col2 = (bi-1) % BAG_COLS
            local row  = math.floor((bi-1) / BAG_COLS)
            local sx   = BAG_X + 10 + col2 * (SZ+PAD)
            local sy   = slotsStartY + row * (SZ+PAD)

            local slotIdx = HOTBAR_SLOTS + bi
            local isSel   = (slotIdx == self.selected)
            local isHov   = (slotIdx == self.hoverSlot)

            -- animate
            local pop   = math.sin(self.popTimer[slotIdx]   / 0.30 * math.pi) * 4
            local click = math.sin(self.clickTimer[slotIdx] / 0.26 * math.pi) * 6
            local asy   = sy - pop - click

            -- store rect at stable Y
            self.slotRects[slotIdx] = {x=sx, y=sy-2, w=SZ, h=SZ+4}

            love.graphics.push()
            love.graphics.setColor(1,1,1, alpha)
            love.graphics.pop()

            -- draw with alpha
            love.graphics.setColor(0, 0, 0, 0.28 * alpha)
            love.graphics.rectangle("fill", sx+2, asy+3, SZ, SZ, R)

            if isSel then
                love.graphics.setColor(0.22, 0.15, 0.38, 0.98 * alpha)
            elseif isHov then
                love.graphics.setColor(0.14, 0.10, 0.25, 0.95 * alpha)
            else
                love.graphics.setColor(0.09, 0.07, 0.16, 0.90 * alpha)
            end
            love.graphics.rectangle("fill", sx, asy, SZ, SZ, R)

            love.graphics.setColor(1, 1, 1, (isSel and 0.12 or isHov and 0.08 or 0.05) * alpha)
            love.graphics.rectangle("fill", sx+2, asy+2, SZ-4, SZ/2-2, R-1)

            if isSel then
                love.graphics.setColor(0.68, 0.48, 1.0, alpha)
                love.graphics.setLineWidth(2)
            elseif isHov then
                love.graphics.setColor(0.50, 0.36, 0.80, 0.85 * alpha)
                love.graphics.setLineWidth(1.5)
            else
                love.graphics.setColor(0.30, 0.24, 0.48, 0.65 * alpha)
                love.graphics.setLineWidth(1)
            end
            love.graphics.rectangle("line", sx, asy, SZ, SZ, R)
            love.graphics.setLineWidth(1)

            if isSel then
                local pulse = math.sin(now * 3.5) * 0.25 + 0.75
                love.graphics.setColor(0.55, 0.35, 0.95, 0.14 * pulse * alpha)
                love.graphics.rectangle("fill", sx-4, asy-4, SZ+8, SZ+8, R+3)
            end

            -- slot label (B1..B12)
            love.graphics.setColor(0.40, 0.34, 0.56, 0.65 * alpha)
            love.graphics.print("B"..bi, sx+3, asy+2)

            -- item
            local slot = self.slots[slotIdx]
            if slot.count > 0 then
                local c  = B.COLOR[slot.itemType] or {0.5,0.5,0.5}
                local bx = sx + 7
                local by = asy + 7
                local bs = SZ - 14

                love.graphics.setColor(0, 0, 0, 0.28 * alpha)
                love.graphics.rectangle("fill", bx+2, by+2, bs, bs, 4)
                love.graphics.setColor(c[1], c[2], c[3], alpha)
                love.graphics.rectangle("fill", bx, by, bs, bs, 4)
                love.graphics.setColor(1, 1, 1, 0.20 * alpha)
                love.graphics.rectangle("fill", bx+1, by+1, bs-2, bs/2-1, 3)

                if slot.count > 1 then
                    local cnt = tostring(slot.count)
                    local bw2 = #cnt * 6 + 5
                    love.graphics.setColor(0, 0, 0, 0.72 * alpha)
                    love.graphics.rectangle("fill", sx+SZ-bw2-2, asy+SZ-13, bw2+2, 12, 3)
                    love.graphics.setColor(1, 1, 0.78, alpha)
                    love.graphics.print(cnt, sx+SZ-bw2-1, asy+SZ-13)
                end
            end
        end

        -- hint
        love.graphics.setColor(0.38, 0.28, 0.58, 0.55 * alpha)
        love.graphics.printf("TAB to close  |  Right-click slot to drop", BAG_X-2, bagY + bagPanelH - 14, BAG_W+4, "center")
    end

    -- ── HOTBAR backing ────────────────────────────────────────────────────────
    local barW = HOTBAR_SLOTS * (SZ+PAD) - PAD + 16
    local barX = HB_X - 8
    local barY = HB_Y - 8
    local barH = SZ + 16

    love.graphics.setColor(0.06, 0.04, 0.12, 0.90)
    love.graphics.rectangle("fill", barX, barY, barW, barH, R+2)
    love.graphics.setColor(0.35, 0.25, 0.55, 0.70)
    love.graphics.setLineWidth(1.5)
    love.graphics.rectangle("line", barX, barY, barW, barH, R+2)
    love.graphics.setLineWidth(1)

    -- ── toggle arrow button ───────────────────────────────────────────────────
    local tBtnW = 26
    local tBtnH = 18
    local tBtnX = barX + barW + 5
    local tBtnY = barY + barH/2 - tBtnH/2

    self.toggleRect = {x=tBtnX, y=tBtnY, w=tBtnW, h=tBtnH}

    local lmx2, lmy2 = love.mouse.getPosition()
    local tHov = (lmx2 >= tBtnX and lmx2 <= tBtnX+tBtnW and lmy2 >= tBtnY and lmy2 <= tBtnY+tBtnH)

    love.graphics.setColor(0, 0, 0, 0.25)
    love.graphics.rectangle("fill", tBtnX+1, tBtnY+2, tBtnW, tBtnH, 5)
    love.graphics.setColor(tHov and 0.28 or 0.12, tHov and 0.18 or 0.08, tHov and 0.48 or 0.22, 0.95)
    love.graphics.rectangle("fill", tBtnX, tBtnY, tBtnW, tBtnH, 5)
    love.graphics.setColor(0.55, 0.38, 0.88, tHov and 1.0 or 0.70)
    love.graphics.setLineWidth(1)
    love.graphics.rectangle("line", tBtnX, tBtnY, tBtnW, tBtnH, 5)
    -- arrow symbol
    love.graphics.setColor(0.80, 0.62, 1.0)
    local arrowY = tBtnY + tBtnH/2 - 3
    if self.bagOpen then
        -- down arrow
        love.graphics.polygon("fill",
            tBtnX+7,  arrowY,
            tBtnX+19, arrowY,
            tBtnX+13, arrowY+8)
    else
        -- up arrow
        love.graphics.polygon("fill",
            tBtnX+7,  arrowY+8,
            tBtnX+19, arrowY+8,
            tBtnX+13, arrowY)
    end

    -- ── hotbar slots ──────────────────────────────────────────────────────────
    for i = 1, HOTBAR_SLOTS do
        local sx  = HB_X + (i-1)*(SZ+PAD)
        local pop   = math.sin(self.popTimer[i]   / 0.30 * math.pi) * 5
        local click = math.sin(self.clickTimer[i] / 0.26 * math.pi) * 8
        local sy    = HB_Y - pop - click

        self.slotRects[i] = {x=sx, y=HB_Y-2, w=SZ, h=SZ+4}

        local isSel = (i == self.selected)
        local isHov = (i == self.hoverSlot)

        drawSlot(sx, sy, isSel, isHov, now, R)

        love.graphics.setColor(isSel and 0.65 or 0.42,
                               isSel and 0.50 or 0.36,
                               isSel and 0.90 or 0.58, 0.80)
        love.graphics.print(i, sx+4, sy+3)

        drawItemIcon(sx, sy, self.slots[i])
    end

    -- ── selected item tooltip ─────────────────────────────────────────────────
    local s = self.slots[self.selected]
    if s and s.count > 0 then
        local nm    = B.NAME[s.itemType] or "?"
        local val   = B.VALUE[s.itemType] or 0
        local label = val > 0 and (nm .. "  +" .. val) or nm
        local tw    = #label * 6 + 20
        local tx2   = 400 - tw/2
        local ty2   = HB_Y - 26

        love.graphics.setColor(0.06, 0.04, 0.12, 0.92)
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