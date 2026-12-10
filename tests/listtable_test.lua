-- helpers/widgets.lua CreateListTable: in-place cell updates (no hide/reshow flash).
return function(t, env)
    -- Stand-in widget: records text and every hide; any other method is a no-op.
    local function fakeWidget(kind)
        local widget = { kind = kind, text = nil, visible = true, hides = 0 }
        widget.style = setmetatable({}, { __index = function() return function() end end })
        widget.SetText = function(self, text) self.text = text end
        widget.Show = function(self, visible)
            self.visible = visible
            if not visible then
                self.hides = self.hides + 1
            end
        end
        return setmetatable(widget, { __index = function() return function() end end })
    end

    local function load()
        local api = env.reset()
        local created = {}
        api.Interface = {
            CreateWidget = function(_, kind)
                local widget = fakeWidget(kind)
                table.insert(created, widget)
                return widget
            end,
            ApplyButtonSkin = function() end,
        }
        FONT_COLOR = FONT_COLOR or { TITLE = { 0, 0, 0, 1 } }
        ALIGN = ALIGN or { LEFT = 0 }
        BUTTON_BASIC = BUTTON_BASIC or { DEFAULT = 0 }
        local widgets = env.require("helpers/widgets")
        local listTable = widgets.CreateListTable(fakeWidget("window"), 0, 0, { "Name", "Next in" })
        return listTable, created
    end

    local function labelWithText(created, text)
        for _, widget in ipairs(created) do
            if widget.kind == "label" and widget.visible and widget.text == text then
                return widget
            end
        end
        return nil
    end

    t.test("SetCellText changes a cell's labels without hiding anything", function()
        local listTable, created = load()
        listTable.Update({
            { "Farm", "5 secs\n12:00" },
            { "Boss", "1 mins & 3 secs\n12:01" },
        })
        local hidesBefore = 0
        for _, widget in ipairs(created) do
            hidesBefore = hidesBefore + widget.hides
        end
        t.truthy(listTable.SetCellText(1, 2, "4 secs\n12:00"))
        t.truthy(labelWithText(created, "4 secs"), "first line rewritten")
        t.truthy(labelWithText(created, "12:00"))
        t.isnil(labelWithText(created, "5 secs"))
        t.truthy(labelWithText(created, "1 mins & 3 secs"), "other rows untouched")
        local hidesAfter = 0
        for _, widget in ipairs(created) do
            hidesAfter = hidesAfter + widget.hides
        end
        t.eq(hidesAfter, hidesBefore, "nothing hidden, so nothing flashes")
    end)

    t.test("SetCellText refuses a change of shape", function()
        local listTable = load()
        listTable.Update({ { "Farm", "5 secs\n12:00" } })
        t.falsy(listTable.SetCellText(1, 2, "Done"), "line count changed")
        t.falsy(listTable.SetCellText(1, 3, "x"), "no such cell")
        t.truthy(listTable.SetCellText(7, 2, "x"), "row not on this page: nothing to do")
    end)
end
