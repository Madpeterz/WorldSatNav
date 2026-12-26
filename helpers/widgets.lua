local api = require("api")
local constants = require("WorldSatNav/core/constants")
local settingsModule = require("WorldSatNav/core/settings")
local log = require("WorldSatNav/helpers/log")

local widgets = {}
local defaultClickSoundKey = "auction_put_up"

local CheckBoxs = {}
widgets.CheckBoxs = CheckBoxs

local function resolveCheckboxTextures(isRadio, customTextureChecked, customTextureUnchecked)
    local radioAddon = "checkbox_"
    if isRadio then
        radioAddon = "radio_"
    end

    local useTextureChecked = constants.folderPath.."images/controls/" .. radioAddon .. "checked.dds"
    local useTextureUnchecked = constants.folderPath.."images/controls/" .. radioAddon .. "unchecked.dds"

    if type(customTextureChecked) == "string" and customTextureChecked ~= "" then
        useTextureChecked = constants.folderPath.."images/controls/" .. customTextureChecked
    end
    if type(customTextureUnchecked) == "string" and customTextureUnchecked ~= "" then
        useTextureUnchecked = constants.folderPath.."images/controls/" .. customTextureUnchecked
    end

    return useTextureChecked, useTextureUnchecked
end

function widgets.CreateImageButton(id, parent, texturenormal, offsetX, offsetY, sizeX, sizeY, onClickFunction, hasOnHover, onHoverTexture, onHoverTooltip, clickSoundKey)
    offsetX = offsetX or 0
    offsetY = offsetY or 0
    sizeX = sizeX or 25
    sizeY = sizeY or 25
    offsetX = offsetX * settingsModule.Get("uiDrawScale")
    offsetY = offsetY * settingsModule.Get("uiDrawScale")
    sizeX = sizeX * settingsModule.Get("uiDrawScale")
    sizeY = sizeY * settingsModule.Get("uiDrawScale")

    local texturePathNormal = nil
    local texturePathHover = nil
    if texturenormal ~= nil then
        texturePathNormal = constants.folderPath.."images/" .. texturenormal
    end
    if onHoverTexture ~= nil then
        texturePathHover = constants.folderPath.."images/" .. onHoverTexture
    end


    local button = parent:CreateChildWidget("button", id, 0, true)
    local image = nil
    if texturePathNormal ~= nil then
        image = parent:CreateImageDrawable(id .. "_image", "artwork")
        if image == nil then
            log.DevLog("CreateImageButton: Failed to create image drawable for '"..id.."'.")
            return button
        end
        image:AddAnchor("TOPLEFT", parent, offsetX, offsetY)
        image:SetExtent(sizeX, sizeY)
        image:SetTexture(texturePathNormal)
        image:Show(true)
    else
        log.DevLog("CreateImageButton: No texture provided for '"..id.."'.")
    end
    button:AddAnchor("TOPLEFT", parent, offsetX, offsetY)
    button:SetExtent(sizeX, sizeY)
    button:Show(true)
    button:Enable(true)
    if button.SetSounds ~= nil then
        button:SetSounds(clickSoundKey or defaultClickSoundKey)
    end
    button.parent = parent
    button.imageDrawable = image
    button.normalTexturePath = texturePathNormal -- PlaceImageButton can change it

    if hasOnHover == true then
        function button:HoverStart()
            local mouseX, mouseY = button:GetEffectiveOffset()
            if onHoverTooltip ~= nil then
                api.Interface:SetTooltipOnPos(onHoverTooltip, button, mouseX + button:GetWidth(), mouseY)
            end
            if texturePathHover ~= nil then
                if image ~= nil then
                    image:SetTexture(texturePathHover)
                end
            end
        end

        function button:HoverEnd()
            if onHoverTooltip ~= nil then
                api.Interface:SetTooltipOnPos("", button, 0, 0)
            end
            if texturePathNormal ~= nil then
                if image ~= nil then
                    image:SetTexture(button.normalTexturePath)
                end
            end
        end
        button:SetHandler("OnEnter", button.HoverStart)
        button:SetHandler("OnLeave", button.HoverEnd)
    end

    if onClickFunction ~= nil then
        function button:OnClick()
            onClickFunction()
        end
        button:SetHandler("OnClick", button.OnClick)
    end
    return button
end

function widgets.SetCheckBoxOverride(id, overrideEnabled)
    if CheckBoxs[id] == nil then
        return
    end
    CheckBoxs[id].override = overrideEnabled
end

function widgets.CreateSkinnedCheckbox(id, parent, text, offsetX, offsetY, checked, onClickFunction, buttonSizeX, buttonSizeY, radioGroup, renderlayer, showText, customTextureChecked, customTextureUnchecked, clickSoundKey, OffsetTextX, OffsetTextY)
    buttonSizeX = buttonSizeX or 25
    buttonSizeY = buttonSizeY or 25
    renderlayer = renderlayer or "artwork"
    if OffsetTextX == nil then
        OffsetTextX = true
    end
    if OffsetTextY == nil then
        OffsetTextY = false
    end
    buttonSizeX = buttonSizeX * settingsModule.Get("uiDrawScale")
    buttonSizeY = buttonSizeY * settingsModule.Get("uiDrawScale")
    offsetX = offsetX * settingsModule.Get("uiDrawScale")
    offsetY = offsetY * settingsModule.Get("uiDrawScale")


    if showText == nil then showText = true end
    -- Create image drawable on parent to show the checkbox
    local overlay = parent:CreateImageDrawable(id.."CheckBoxOverlay", renderlayer)
	overlay:AddAnchor("TOPLEFT", parent, offsetX, offsetY)
    local isRadio = false
    if radioGroup ~= nil then
        isRadio = true
    end
	overlay:SetExtent(buttonSizeX, buttonSizeY)
    local useTextureChecked, useTextureUnchecked = resolveCheckboxTextures(isRadio, customTextureChecked, customTextureUnchecked)
    if checked then
        overlay:SetTexture(useTextureChecked)
    else
        overlay:SetTexture(useTextureUnchecked)
    end
    overlay:Show(true)

    -- Create invisible button on top for click handling
    local button = parent:CreateChildWidget("button", id.."CheckBoxButton", 0, true)
	button:AddAnchor("TOPLEFT", parent, offsetX, offsetY)
	button:SetExtent(buttonSizeX, buttonSizeY)
    button:Show(true)
    button:Enable(true)
    if button.SetSounds ~= nil then
        button:SetSounds(clickSoundKey or defaultClickSoundKey)
    end
    button:Raise()

    local labelButton = nil

    local mylabel = nil
    if showText == true then
        mylabel = api.Interface:CreateWidget("label", id.."CheckBoxlabel", parent)
        if mylabel == nil then
            log.DevLog("Failed to create label for checkbox with id: " .. id)
            return
        end
        local textOffsetX = 10 * settingsModule.Get("uiDrawScale")
        if OffsetTextX == true then
            textOffsetX = buttonSizeX * settingsModule.Get("uiDrawScale")
        end
        local textOffsetY = 0
        if OffsetTextY == true then
            textOffsetY = buttonSizeY * settingsModule.Get("uiDrawScale")
        end
        mylabel:SetExtent(200, 30)
        mylabel:AddAnchor("TOPLEFT", button, textOffsetX, textOffsetY)
        mylabel:SetText(text)
        mylabel.style:SetAlign(ALIGN.LEFT)
        mylabel.style:SetFontSize(14)
        mylabel.style:SetColor(0, 0, 0, 1)
        local labelWidth = mylabel.GetTextWidth and (mylabel:GetTextWidth() + 4) or mylabel:GetWidth()
        local labelHeight = mylabel.GetTextHeight and (mylabel:GetTextHeight() + 4) or mylabel:GetHeight()
        if type(labelWidth) == "number" and type(labelHeight) == "number" then
            mylabel:SetExtent(labelWidth, labelHeight)
        end
        mylabel:Raise()
        mylabel:Show(true)

        -- Use a transparent proxy button over the label area so clicking text
        -- goes through the button pipeline and triggers button sounds.
        labelButton = parent:CreateChildWidget("button", id.."CheckBoxLabelButton", 0, true)
        if labelButton == nil then
            log.DevLog("Failed to create label button for checkbox with id: " .. id)
            return
        end
        labelButton:AddAnchor("TOPLEFT", button, textOffsetX, textOffsetY)
        if type(labelWidth) == "number" and type(labelHeight) == "number" then
            labelButton:SetExtent(labelWidth, labelHeight)
        else
            labelButton:SetExtent(200, 30)
        end
        labelButton:Show(true)
        labelButton:Enable(true)
        if labelButton.SetSounds ~= nil then
            labelButton:SetSounds(clickSoundKey or defaultClickSoundKey)
        end
        labelButton:Raise()
    end

    if onClickFunction ~= nil then
        function button:OnClick()
            local currentChecked = CheckBoxs[id] and CheckBoxs[id].checked or false
            local overrideEnabled = CheckBoxs[id] and CheckBoxs[id].override or false
            local newChecked = not currentChecked
            if CheckBoxs[id].isRadio then
                if currentChecked == true and overrideEnabled == false then
                    return -- if it's a radio button and already checked, do nothing on click, unless override is enabled
                end
            end
            if currentChecked == true and overrideEnabled == true then
                currentChecked = false -- pretending its unchecked to allow you to reclick a raido button with override enabled
                newChecked = true
            end
            local useTextureChecked, useTextureUnchecked = resolveCheckboxTextures(CheckBoxs[id].isRadio, CheckBoxs[id].customTextureChecked, CheckBoxs[id].customTextureUnchecked)
            if newChecked then
                overlay:SetTexture(useTextureChecked)
            else
                overlay:SetTexture(useTextureUnchecked)
            end
            for cbId, cbData in pairs(CheckBoxs) do
                if cbData.isRadio and cbData.radioGroup == radioGroup and cbId ~= id then
                     widgets.SetCheckboxState(cbId, false)
                end
            end
            CheckBoxs[id].checked = newChecked
            if newChecked ~= currentChecked then
                local activeOnClick = CheckBoxs[id].onClickFunction
                if activeOnClick ~= nil then
                    activeOnClick(newChecked, id)
                end
                return
            end
        end
        button:SetHandler("OnClick", button.OnClick)
        if labelButton ~= nil then
            labelButton:SetHandler("OnClick", button.OnClick)
        end
    end

    CheckBoxs[id] = {
        button = button,
        checked = checked,
        label = mylabel,
        labelButton = labelButton,
        overlay = overlay,
        isRadio = isRadio,
        radioGroup = radioGroup,
        customTextureChecked = customTextureChecked,
        customTextureUnchecked = customTextureUnchecked,
        onClickFunction = onClickFunction,
    }
end

-- Moves and resizes an existing checkbox. All numbers are unscaled, like
-- CreateSkinnedCheckbox. options:
--   width, height  the clickable area
--   imageSize      square box centered vertically at its left (default: fills the area)
--   labelOffset    { x, y } of the label from the area's top left
--   labelColor     { r, g, b }
function widgets.PlaceCheckbox(id, parent, x, y, options)
    local cb = CheckBoxs[id]
    if cb == nil then
        return
    end
    local scale = settingsModule.Get("uiDrawScale")
    local imageWidth = options.imageSize or options.width
    local imageHeight = options.imageSize or options.height
    cb.button:RemoveAllAnchors()
    cb.button:AddAnchor("TOPLEFT", parent, x * scale, y * scale)
    cb.button:SetExtent(options.width * scale, options.height * scale)
    cb.overlay:RemoveAllAnchors()
    cb.overlay:AddAnchor("TOPLEFT", parent, x * scale, (y + ((options.height - imageHeight) / 2)) * scale)
    cb.overlay:SetExtent(imageWidth * scale, imageHeight * scale)
    if options.labelOffset ~= nil then
        for _, part in ipairs({ cb.label, cb.labelButton }) do
            part:RemoveAllAnchors()
            part:AddAnchor("TOPLEFT", cb.button, options.labelOffset[1] * scale, options.labelOffset[2] * scale)
        end
    end
    if options.labelColor ~= nil and cb.label ~= nil then
        cb.label.style:SetColor(options.labelColor[1], options.labelColor[2], options.labelColor[3], 1)
    end
end

-- Moves and resizes a button made by CreateImageButton to a square, with a new
-- texture (path under images/). Numbers are unscaled.
function widgets.PlaceImageButton(button, x, y, size, texture)
    local scale = settingsModule.Get("uiDrawScale")
    button:RemoveAllAnchors()
    button:AddAnchor("TOPLEFT", button.parent, x * scale, y * scale)
    button:SetExtent(size * scale, size * scale)
    if button.imageDrawable ~= nil then
        button.normalTexturePath = constants.folderPath.."images/" .. texture
        button.imageDrawable:RemoveAllAnchors()
        button.imageDrawable:AddAnchor("TOPLEFT", button.parent, x * scale, y * scale)
        button.imageDrawable:SetExtent(size * scale, size * scale)
        button.imageDrawable:SetTexture(button.normalTexturePath)
    end
end

-- Places a settings/form checkbox in the look of the window's layout: small boxes
-- matching the side panel when wide, the big ones it was created with otherwise.
function widgets.PlaceStyledCheckbox(id, parent, x, y, wide)
    local cb = CheckBoxs[id]
    if cb == nil then
        return
    end
    if wide then
        widgets.PlaceCheckbox(id, parent, x, y, {
            width = 20,
            height = 25,
            imageSize = 16,
            labelOffset = { 22, 0.5 },
            labelColor = { 0.30, 0.19, 0.07 },
        })
        widgets.SetCheckboxTextures(id, cb.isRadio and "radio_on.dds" or "check_on2.dds", cb.isRadio and "radio_off.dds" or "check_off2.dds")
    else
        widgets.PlaceCheckbox(id, parent, x, y, {
            width = 25,
            height = 25,
            -- CreateSkinnedCheckbox applies the scale twice to its label offset.
            labelOffset = { 25 * settingsModule.Get("uiDrawScale"), 0 },
            labelColor = { 0, 0, 0 },
        })
        widgets.SetCheckboxTextures(id, nil, nil)
    end
end

-- Re-places a form's labels, inputs and buttons (made by the create functions here)
-- for the window's layout: their created position plus window.formOffset, if any.
function widgets.PlaceFormWidgets(formWidgets, window)
    local offset = type(window.formOffset) == "table" and window.formOffset or { 0, 0 }
    local scale = settingsModule.Get("uiDrawScale")
    for _, widget in ipairs(formWidgets) do
        if type(widget.createdX) == "number" then
            widget:RemoveAllAnchors()
            widget:AddAnchor("TOPLEFT", window, widget.createdX + (offset[1] * scale), widget.createdY + (offset[2] * scale))
        end
    end
end

-- Anchors a feature's main window button: the bottom corner on its side normally, or
-- the side panel slot when the window's layout has one. side: "left" or "right".
function widgets.PlaceActionButton(button, window, side)
    local slots = window.actionButtonPositions
    button:RemoveAllAnchors()
    if type(slots) == "table" then
        local scale = settingsModule.Get("uiDrawScale")
        button:AddAnchor("TOPLEFT", window, slots[side][1] * scale, slots[side][2] * scale)
    elseif side == "left" then
        button:AddAnchor("BOTTOMLEFT", window, 10, -10)
    else
        button:AddAnchor("BOTTOMRIGHT", window, -10, -10)
    end
end

-- Rebinds an existing checkbox's click callback without recreating the widget.
function widgets.SetCheckboxOnClick(id, onClickFunction)
    if CheckBoxs[id] == nil then
        return
    end
    CheckBoxs[id].onClickFunction = onClickFunction
end

-- Updates an existing checkbox's label text in place.
function widgets.SetCheckboxText(id, text)
    local cb = CheckBoxs[id]
    if cb == nil or cb.label == nil then
        return
    end
    cb.label:SetText(text)
end

-- Swaps an existing checkbox/radio's checked/unchecked textures in place and
-- refreshes the currently displayed one to match.
function widgets.SetCheckboxTextures(id, customTextureChecked, customTextureUnchecked)
    local cb = CheckBoxs[id]
    if cb == nil then
        return
    end
    cb.customTextureChecked = customTextureChecked
    cb.customTextureUnchecked = customTextureUnchecked
    local useTextureChecked, useTextureUnchecked = resolveCheckboxTextures(cb.isRadio, customTextureChecked, customTextureUnchecked)
    cb.overlay:SetTexture(cb.checked and useTextureChecked or useTextureUnchecked)
end

function widgets.ToggleCheckboxVisable(id, visable)
    local cb = CheckBoxs[id]
    if cb == nil then
        return
    end
    cb.button:Show(visable)
    cb.button:Enable(visable)
    if(cb.label ~= nil) then
        cb.label:Show(visable)
    end
    if(cb.labelButton ~= nil) then
        cb.labelButton:Show(visable)
        cb.labelButton:Enable(visable)
    end
    cb.overlay:Show(visable)
end

-- Set a checkbox's visual state and internal checked value without firing its callback.
function widgets.SetCheckboxState(id, checked)
    local cb = CheckBoxs[id]
    if cb == nil then return end
    cb.checked = checked
    local useTextureChecked, useTextureUnchecked = resolveCheckboxTextures(cb.isRadio, cb.customTextureChecked, cb.customTextureUnchecked)

    if checked then
        cb.overlay:SetTexture(useTextureChecked)
    else
        cb.overlay:SetTexture(useTextureUnchecked)
    end
end

function widgets.createSkinnedButton(id, parent, text, texture, offsetX, offsetY, buttonSizeX, buttonSizeY, renderlayer, onClickFunction, clickSound, OffsetTextX, OffsetTextY)
    buttonSizeX = buttonSizeX or 25
    buttonSizeY = buttonSizeY or 25
    renderlayer = renderlayer or "artwork"
    if OffsetTextX == nil then
        OffsetTextX = true
    end
    if OffsetTextY == nil then
        OffsetTextY = false
    end
    buttonSizeX = buttonSizeX * settingsModule.Get("uiDrawScale")
    buttonSizeY = buttonSizeY * settingsModule.Get("uiDrawScale")
    offsetX = offsetX * settingsModule.Get("uiDrawScale")
    offsetY = offsetY * settingsModule.Get("uiDrawScale")
    clickSound = clickSound or defaultClickSoundKey

    -- Create image drawable on parent to show the checkbox
    local overlay = parent:CreateImageDrawable(id.."buttonImage", renderlayer)
	overlay:AddAnchor("TOPLEFT", parent, offsetX, offsetY)
    overlay:SetExtent(buttonSizeX, buttonSizeY)
    overlay:SetTexture(constants.folderPath.."images/"..texture)
    overlay:Show(true)
    -- Create invisible button on top for click handling
    local button = parent:CreateChildWidget("button", id.."ButtonClickable", 0, true)
    button:AddAnchor("TOPLEFT", overlay, 0, 0)
    button:SetExtent(buttonSizeX, buttonSizeY)
    button:Show(true)
    button:Enable(true)
    if button.SetSounds ~= nil then
        button:SetSounds(clickSound)
    end
    button.parent = parent
    overlay:Show(true)
    overlay.Button = button
    if onClickFunction ~= nil then
        function button:OnClick()
            onClickFunction()
        end
        button:SetHandler("OnClick", button.OnClick)
    end
    -- create Label on button
    local mylabel = nil
    if text ~= nil and text ~= "" then
        mylabel = api.Interface:CreateWidget("label", id.."CheckBoxlabel", parent)
        if mylabel == nil then
            log.DevLog("Failed to create label for checkbox with id: " .. id)
            return
        end
        local textOffsetX = 10 * settingsModule.Get("uiDrawScale")
        if OffsetTextX == true then
            textOffsetX = buttonSizeX * settingsModule.Get("uiDrawScale")
        end
        local textOffsetY = 0
        if OffsetTextY == true then
            textOffsetY = buttonSizeY * settingsModule.Get("uiDrawScale")
        end
        mylabel:SetExtent(200, 30)
        mylabel:AddAnchor("TOPLEFT", button, textOffsetX, textOffsetY)
        mylabel:SetText(text)
        mylabel.style:SetAlign(ALIGN.LEFT)
        mylabel.style:SetFontSize(14)
        mylabel.style:SetColor(0, 0, 0, 1)
        mylabel:Raise()
        mylabel:Show(true)
    end
    return button
end

function widgets.createButton(id, parent, text, x, y)
    local button = api.Interface:CreateWidget('button', id, parent)
    button:SetExtent(55, 26)
    button:AddAnchor("TOPLEFT", parent, x, y)
    button.createdX, button.createdY = x, y -- for PlaceFormWidgets
    button:SetText(text)
    api.Interface:ApplyButtonSkin(button, BUTTON_BASIC.DEFAULT)
    button:Enable(true)
    return button
end

local function applyWidgetFontColor(widget, fontcolor)
    if widget == nil or fontcolor == nil then
        return
    end
    ApplyTextColor(widget, fontcolor)
    if widget.style ~= nil and widget.style.SetColor ~= nil then
        local alpha = fontcolor[4] or 1
        widget.style:SetColor(fontcolor[1], fontcolor[2], fontcolor[3], alpha)
    end
end

local function applyComboBoxFontColor(comboBox, fontcolor)
    if comboBox == nil or fontcolor == nil then
        return
    end

    applyWidgetFontColor(comboBox, fontcolor)
    applyWidgetFontColor(comboBox.textButton, fontcolor)
    applyWidgetFontColor(comboBox.label, fontcolor)
    applyWidgetFontColor(comboBox.selectedText, fontcolor)
    applyWidgetFontColor(comboBox.editbox, fontcolor)
    applyWidgetFontColor(comboBox.editBox, fontcolor)
    applyWidgetFontColor(comboBox.text, fontcolor)
end

function widgets.getComboBoxValue(comboBox, defaultValue)
    if comboBox == nil or comboBox.dropdownItem == nil then
        return defaultValue
    end
    local selectedIndex = comboBox:GetSelectedIndex()
    if selectedIndex == nil or selectedIndex < 1 or selectedIndex > #comboBox.dropdownItem then
        return defaultValue
    end
    return comboBox.dropdownItem[selectedIndex]
end

function widgets.SelectComboBoxByText(comboBox, targetText, defaultifNotFound)
  if comboBox == nil or comboBox.dropdownItem == nil or targetText == nil then
    return false
  end

  for index = 1, #comboBox.dropdownItem do
    local itemText = tostring(comboBox.dropdownItem[index])
    if itemText == tostring(targetText) then
      comboBox:Select(index)
      return true
    end
  end

  if defaultifNotFound ~= nil then
    return widgets.SelectComboBoxByText(comboBox, defaultifNotFound)
  end
  return false
end

function widgets.CreateComboBox(parent, items, x, y, width, height, transparent, fontcolor, currentitem, labelText, id)
    labelText = labelText or nil
	local cb = api.Interface:CreateComboBox(parent)
    fontcolor = fontcolor or FONT_COLOR.WHITE
    transparent = transparent or false
    currentitem = currentitem or nil
    if transparent == true then
        if cb.bg ~= nil then
            cb.bg:SetColor(1, 1, 1, 0)
        end
        if cb.SetInset ~= nil then
            cb:SetInset(0, 0, 0, 0)
        end
    end
    local labelWidget = nil
    if labelText then
        local labelId = (id or "comboBox") .. "_label"
        labelWidget = widgets.createLabel(labelId, parent, labelText, x, y, 14, transparent, fontcolor)
        -- Keep the combo box below the label to avoid overlap.
    end
    cb.limitItemCount = 10
    cb.unselectedText = currentitem or (items and items[1]) or ""
    applyComboBoxFontColor(cb, fontcolor)

	if width and height then
		cb:SetExtent(width, height)
	end
	if x and y then
        if labelWidget then
            -- Anchor to the label if it exists, otherwise anchor to the parent.
            cb:AddAnchor("TOPLEFT", labelWidget, 0, 30)
        else
		    cb:AddAnchor("TOPLEFT", parent, x, y)
        end
	end
	if items then
		cb.dropdownItem = items
	end
    if cb.Select ~= nil then
        local originalSelect = cb.Select
        function cb:Select(index)
            originalSelect(self, index)
            applyComboBoxFontColor(self, fontcolor)
        end
    end
    if currentitem then
        widgets.SelectComboBoxByText(cb, currentitem)
    end
    applyComboBoxFontColor(cb, fontcolor)
    cb:Show(true)
    cb.label= labelWidget
	return cb
end


-- Creates a single-line text input field with an optional label and placeholder.
-- Parameters:
--   id             : unique widget id
--   parent         : parent widget
--   offsetX/Y      : position relative to parent
--   width          : width of the input box (default 200)
--   height         : height of the input box (default 26)
--   placeholder    : guide/placeholder text shown when empty (optional)
--   maxLength      : max characters allowed (default 100)
--   labelText      : label shown above the input (optional, nil = no label)
--   onTextChanged  : callback(text) fired when text changes (optional)
-- Returns the editBox widget (editBox.label is set if a label was created)
-- Every edit box createTextInput made, for ClearAllInputFocus.
local allTextInputs = {}

-- Wraps a window's Show once so hiding it first drops focus from all edit boxes.
local function guardParentShow(parent)
    if parent == nil or parent.__inputFocusGuard or type(parent.Show) ~= "function" then
        return
    end
    parent.__inputFocusGuard = true
    local originalShow = parent.Show
    function parent:Show(visible)
        if not visible then
            widgets.ClearAllInputFocus()
        end
        return originalShow(self, visible)
    end
end

function widgets.createTextInput(id, parent, offsetX, offsetY, width, height, placeholder, maxLength, labelText, onTextChanged, transparent, fontcolor)
    width     = width     or 200
    height    = height    or 26
    maxLength = maxLength or 100
    offsetX   = offsetX   or 0
    offsetY   = offsetY   or 0
    transparent = transparent or false
    fontcolor = fontcolor or FONT_COLOR.BLUE

    local labelWidget = nil
    local inputOffsetY = offsetY
    if labelText then
        labelWidget = widgets.createLabel(id .. "_label", parent, labelText, offsetX, offsetY, 14, transparent, fontcolor)
        inputOffsetY = offsetY + 20
    end

    local uiScale = settingsModule.Get("uiDrawScale") or 1
    local scaledWidth = width * uiScale
    local scaledHeight = height * uiScale
    local scaledOffsetX = offsetX * uiScale
    local scaledInputOffsetY = inputOffsetY * uiScale
    local textLeftInset = math.floor(6 * uiScale)

    local editBox = W_CTRL.CreateEdit(id .. "_edit", parent)
    if editBox == nil then
        log.DevLog("Failed to create edit box with id: " .. tostring(id))
        return nil
    end
    ApplyTextColor(editBox, fontcolor)
    editBox:SetExtent(scaledWidth, scaledHeight)
    editBox:RemoveAllAnchors()
    editBox:AddAnchor("TOPLEFT", parent, scaledOffsetX, scaledInputOffsetY)
    editBox.createdX, editBox.createdY = scaledOffsetX, scaledInputOffsetY -- for PlaceFormWidgets
    editBox:SetMaxTextLength(maxLength)
    editBox:SetCursorColor(0, 0, 0, 1)
    if editBox.SetInset ~= nil then
        editBox:SetInset(textLeftInset, 0, 0, 0)
    end
    editBox:UseSelectAllWhenFocused(false)
    editBox:Show(true)

    if transparent then
        editBox:SetExtent(scaledWidth, scaledHeight)
        if editBox.bg ~= nil then
            editBox.bg:SetColor(1, 1, 1, 0)
        end
        if editBox.SetInset ~= nil then
            editBox:SetInset(textLeftInset, 0, 0, 0)
        end
    end

    if placeholder then
        placeholder = "  "..placeholder -- add some padding to the placeholder text
        editBox:CreateGuideText(placeholder, ALIGN_LEFT)
    end

    if onTextChanged then
        function editBox:OnTextChanged()
            onTextChanged(self:GetText())
        end
        editBox:SetHandler("OnTextChanged", editBox.OnTextChanged)
    end

    -- Hiding an edit box that still has keyboard focus can hang the client (seen when
    -- the demo form hid the time box the player had just typed in), so always drop
    -- focus first. Hiding a window that holds the box hides it too without going
    -- through this, so the box is also registered for ClearAllInputFocus and its
    -- direct parent's Show is guarded the same way.
    local originalShow = editBox.Show
    function editBox:Show(visible)
        if not visible then
            widgets.ClearInputFocus(self)
        end
        return originalShow(self, visible)
    end
    table.insert(allTextInputs, editBox)
    guardParentShow(parent)

    editBox.label = labelWidget
    return editBox
end

-- Drops keyboard focus from an edit box (nil is ignored).
function widgets.ClearInputFocus(box)
    if box ~= nil and box.ClearFocus ~= nil then
        pcall(box.ClearFocus, box)
    end
end

-- Drops keyboard focus from every edit box made by createTextInput. Call it before
-- hiding any window that may hold one (directly or further down).
function widgets.ClearAllInputFocus()
    for _, box in ipairs(allTextInputs) do
        widgets.ClearInputFocus(box)
    end
end

function widgets.createLabel(id, parent, text, offsetX, offsetY, fontSize, transparent, fontcolor, width, height)
    local label = api.Interface:CreateWidget('label', id, parent)
    if label == nil then
        log.DevLog("Failed to create label with id: " .. id)
        return nil
    end
    offsetX = offsetX or 0
    offsetY = offsetY or 0
    offsetX = offsetX * settingsModule.Get("uiDrawScale")
    offsetY = offsetY * settingsModule.Get("uiDrawScale")
    label:AddAnchor("TOPLEFT", offsetX, offsetY)
    label.createdX, label.createdY = offsetX, offsetY -- for PlaceFormWidgets
    label:SetExtent(width or 255, height or 30)
    label:SetText(text)
    label.style:SetColor(FONT_COLOR.TITLE[1], FONT_COLOR.TITLE[2],
                         FONT_COLOR.TITLE[3], 1)
    label.style:SetAlign(ALIGN.LEFT)
    label.style:SetFontSize(fontSize or 18)
    if transparent then
        if label.bg ~= nil then
            label.bg:SetColor(1, 1, 1, 0)
        end
        if label.SetInset ~= nil then
            label:SetInset(0, 0, 0, 0)
        end
    end
    if fontcolor then
        label.style:SetColor(fontcolor[1], fontcolor[2], fontcolor[3], fontcolor[4] or 1)
    end
    label:Show(true)
    return label
end

-- Widgets of the main window that are shown and hidden together, like a small window
-- of their own. (A real window would sit beside the main one, not in it: clicking the
-- main window raises it over the other, which then looks like it vanished.)
function widgets.CreateWidgetGroup()
    local group = { visible = false, members = {} }
    -- shown: false keeps the widget hidden even while the group is visible.
    function group:SetShown(widget, shown)
        self.members[widget] = shown
        widget:Show(self.visible and shown)
    end
    function group:Show(visible)
        self.visible = visible
        for widget, shown in pairs(self.members) do
            widget:Show(visible and shown)
        end
    end
    function group:IsVisible()
        return self.visible
    end
    return group
end

function widgets.CreateListTable(parent, offsetX, offsetY, Headers)
    local listTable = {}
    listTable.parent = parent
    listTable.LabelsPool = {}
    listTable.ButtonsPool = {}
    listTable.colConfigs = {}
    listTable.colSizes = {}
    listTable.LabelsInUse = {}
    listTable.ButtonsInUse = {}
    -- [row][column] -> the labels showing that cell on the current page (one per line),
    -- so SetCellText can change a cell without rebuilding the table.
    listTable.CellLabels = {}
    listTable._LabelCounter = 0
    listTable._ButtonCounter = 0
    listTable._IsVisible = true
    listTable._OffsetX = offsetX or 0
    listTable._OffsetY = offsetY or 0
    listTable._Headers = Headers or {}
    listTable._PageNumber = 0
    listTable._ItemsPerPage = 0
    listTable.IsVisible = function() return listTable._IsVisible end
    listTable.setColSize = function(col, size)
        listTable.colSizes[col] = size
    end
    -- Position, row height and column widths: as configured, or stretched over the
    -- window's listArea (wide layout) with the extra width going to the text columns.
    listTable._RowHeight = 63
    listTable._RightEdge = nil
    listTable._ExtraColumnWidth = 0
    listTable.UpdateGeometry = function()
        local area = listTable.parent.listArea
        listTable._OffsetX, listTable._OffsetY = offsetX or 0, offsetY or 0
        listTable._RowHeight = 63
        listTable._RightEdge = nil
        listTable._ExtraColumnWidth = 0
        if type(area) ~= "table" then
            return
        end
        local scale = settingsModule.Get("uiDrawScale")
        listTable._OffsetX, listTable._OffsetY = area.x * scale, area.y * scale
        listTable._RowHeight = area.rowHeight
        listTable._RightEdge = (area.x + area.width) * scale
        local used, textColumns = 0, 0
        for col = 1, #listTable._Headers do
            used = used + (listTable.colSizes[col] or 150)
            if not (listTable.colConfigs[col] and listTable.colConfigs[col].isButton) then
                textColumns = textColumns + 1
            end
        end
        if textColumns > 0 then
            listTable._ExtraColumnWidth = math.max(0, math.floor(((area.width * scale) - used) / textColumns))
        end
    end
    listTable.ColumnWidth = function(col)
        local width = listTable.colSizes[col] or 150
        if listTable.colConfigs[col] and listTable.colConfigs[col].isButton then
            return width
        end
        return width + listTable._ExtraColumnWidth
    end
    listTable.SetPageControl = function(PageNumber, ItemsPerPage)
        listTable._PageNumber = PageNumber or 0
        listTable._ItemsPerPage = ItemsPerPage or 0
    end
    listTable.ConfigCol = function(col, isButtonA, OnClickCallback)
        OnClickCallback = OnClickCallback or nil
        isButtonA = isButtonA or false
        local colConfig = {
            isButton = isButtonA,
            OnClickCallback = OnClickCallback,
        }
        listTable.colConfigs[col] = colConfig
    end
    -- Labels default to 255px wide, which would spill over the next columns and sit
    -- on top of their buttons (swallowing clicks). Keep each one inside its column.
    listTable.FitLabelToColumn = function(label, col)
        label:SetExtent(math.max(10, listTable.ColumnWidth(col) - 5), 30)
    end
    -- Pooled labels keep the last color they were given; set it on every use.
    -- color: {r, g, b[, a]} or nil for the normal title color.
    listTable.SetLabelColor = function(label, color)
        color = color or FONT_COLOR.TITLE
        label.style:SetColor(color[1], color[2], color[3], color[4] or 1)
    end
    listTable.GetLabelFromPool = function()
        local label = nil
        if #listTable.LabelsPool > 0 then
            label = table.remove(listTable.LabelsPool, 1)
        end
        if label == nil then
            listTable._LabelCounter = listTable._LabelCounter + 1
            label = widgets.createLabel("listTableLabel"..tostring(listTable._LabelCounter), listTable.parent, "", 0, 0, 14)
        end
        return label
    end
    listTable.GetButtonFromPool = function()
        local button = nil
        if #listTable.ButtonsPool > 0 then
            button = table.remove(listTable.ButtonsPool, 1)
        end
        if button == nil then
            listTable._ButtonCounter = listTable._ButtonCounter + 1
            button = widgets.createButton("listTableButton"..tostring(listTable._ButtonCounter), listTable.parent, "", 0, 0)
        end
        -- Pooled buttons may have been disabled as page nav buttons; reset before reuse.
        button:Enable(true)
        return button
    end
    listTable.Show = function(status)
        status = status or false
        log.DevLog("setting "..#listTable.LabelsInUse.." labels and "..#listTable.ButtonsInUse.." buttons to visible="..tostring(status))
        for _, lbl in pairs(listTable.LabelsInUse) do
            lbl:Show(status)
        end
        for _, btn in pairs(listTable.ButtonsInUse) do
            btn:Show(status)
        end
        listTable._IsVisible = status
    end
    listTable.Update = function(data)
        listTable.ClearPage()
        listTable.UpdateGeometry()
        local currentX = listTable._OffsetX
        local currentY = listTable._OffsetY
        for index, header in pairs(listTable._Headers) do
            log.DevLog("Creating header label for column " .. tostring(index) .. ": " .. tostring(header))
            local label = listTable.GetLabelFromPool()
            if label == nil then
                log.DevLog("Failed to get label from pool for header: " .. tostring(header))
                return
            end
            label:SetText(header)
            listTable.FitLabelToColumn(label, index)
            listTable.SetLabelColor(label, nil)
            label:RemoveAllAnchors()
            label:AddAnchor("TOPLEFT", listTable.parent, currentX, currentY)
            table.insert(listTable.LabelsInUse, label)
            currentX = currentX + listTable.ColumnWidth(index)
            log.DevLog("done with header " .. tostring(index))
        end
        currentY = currentY + 30
        local entrysAdded = 0
        local skipToIndex = listTable._PageNumber * listTable._ItemsPerPage
        local totalPages = 0
        if listTable._ItemsPerPage > 0 then
            totalPages = math.ceil(#data / listTable._ItemsPerPage)
        end

        for rowindex, entry in pairs(data) do
            if rowindex > skipToIndex then
                currentX = listTable._OffsetX
                local rowLabels = {}
                listTable.CellLabels[rowindex] = rowLabels
                for columnIndex, cell in pairs(entry) do
                    local localcolConfig = listTable.colConfigs[columnIndex]
                    -- A cell is plain text, or { text = ..., color = {r, g, b[, a]} }.
                    -- { text = ..., onClick = fn } makes just that cell a button, even in a
                    -- text column; fn is called like a column callback (row, column).
                    local cellColor = nil
                    local cellOnClick = nil
                    if type(cell) == "table" then
                        cellColor = cell.color
                        cellOnClick = cell.onClick
                        cell = cell.text
                    end
                    if cellOnClick ~= nil then
                        localcolConfig = { isButton = true, OnClickCallback = cellOnClick }
                    end
                    if localcolConfig ~= nil and localcolConfig.isButton == true then
                        local button = listTable.GetButtonFromPool()
                        if button == nil then
                            log.DevLog("Failed to get button from pool for cell: " .. tostring(cell))
                            return
                        end
                        button:SetExtent(listTable.ColumnWidth(columnIndex) - 10, 30)
                        button:SetText(tostring(cell))
                        button:RemoveAllAnchors()
                        button:AddAnchor("TOPLEFT", listTable.parent, currentX, currentY+10)
                        if localcolConfig.OnClickCallback ~= nil then
                            function button:OnClick()
                                -- Click handlers are not protected like event-bus watchers;
                                -- keep a bad row from erroring out of the UI callback.
                                local ok, err = pcall(localcolConfig.OnClickCallback, rowindex, columnIndex)
                                if not ok then
                                    log.DevLog("List row click failed: " .. tostring(err))
                                end
                            end
                            button:SetHandler("OnClick", button.OnClick)
                        end
                        table.insert(listTable.ButtonsInUse, button)
                    else
                        local cellText = tostring(cell)
                        if string.find(cellText, "\n", 1, true) then
                            local lineOffsetY = 0
                            local cellLabels = {}
                            rowLabels[columnIndex] = cellLabels
                            for line in string.gmatch(cellText, "[^\r\n]+") do
                                local label = listTable.GetLabelFromPool()
                                if label == nil then
                                    log.DevLog("Failed to get label from pool for cell line: " .. tostring(line))
                                    return
                                end
                                label:SetText(tostring(line))
                                listTable.FitLabelToColumn(label, columnIndex)
                                listTable.SetLabelColor(label, cellColor)
                                label:RemoveAllAnchors()
                                label:AddAnchor("TOPLEFT", listTable.parent, currentX, currentY + lineOffsetY)
                                table.insert(listTable.LabelsInUse, label)
                                table.insert(cellLabels, label)
                                lineOffsetY = lineOffsetY + 20
                            end
                        else
                            local label = listTable.GetLabelFromPool()
                            if label == nil then
                                log.DevLog("Failed to get label from pool for cell: " .. tostring(cellText))
                                return
                            end
                            label:SetText(cellText)
                            listTable.FitLabelToColumn(label, columnIndex)
                            listTable.SetLabelColor(label, cellColor)
                            label:RemoveAllAnchors()
                            label:AddAnchor("TOPLEFT", listTable.parent, currentX, currentY)
                            table.insert(listTable.LabelsInUse, label)
                            rowLabels[columnIndex] = { label }
                        end
                    end
                    currentX = currentX + listTable.ColumnWidth(columnIndex)
                end
                currentY = currentY + listTable._RowHeight
                entrysAdded = entrysAdded + 1
                if listTable._ItemsPerPage > 0 and entrysAdded >= listTable._ItemsPerPage then
                    break
                end
            end
        end
        if totalPages > 0 then
            local centering = 50
            local BackButton = listTable.GetButtonFromPool()
            if BackButton == nil then
                log.DevLog("Failed to get button from pool for back button")
                return
            end
            BackButton:SetExtent(100, 30)
            BackButton:SetText("Back a page")
            BackButton:RemoveAllAnchors()
            BackButton:AddAnchor("TOPLEFT", listTable.parent, listTable._RightEdge and listTable._OffsetX or 20, currentY+10)
            function BackButton:OnClick()
                if listTable._PageNumber > 0 then
                    listTable.SetPageControl(listTable._PageNumber - 1, listTable._ItemsPerPage)
                    listTable.Update(data)
                end
            end
            BackButton:SetHandler("OnClick", BackButton.OnClick)
            BackButton:Enable(listTable._PageNumber > 0)
            table.insert(listTable.ButtonsInUse, BackButton)
            local PageIndicator = listTable.GetLabelFromPool()
            if PageIndicator == nil then
                log.DevLog("Failed to get label from pool for page indicator")
                return
            end
            PageIndicator:SetText("Page "..tostring(listTable._PageNumber + 1).." of "..tostring(totalPages))
            PageIndicator:SetExtent(150, 30)
            listTable.SetLabelColor(PageIndicator, nil)
            PageIndicator:RemoveAllAnchors()
            PageIndicator:AddAnchor("TOPLEFT", listTable.parent, listTable._OffsetX + 160 + centering, currentY + 10)
            table.insert(listTable.LabelsInUse, PageIndicator)
            local NextButton = listTable.GetButtonFromPool()
            if NextButton == nil then
                log.DevLog("Failed to get button from pool for next button")
                return
            end
            NextButton:SetExtent(100, 30)
            NextButton:SetText("Next page")
            NextButton:RemoveAllAnchors()
            local rightInset = 20
            if listTable._RightEdge ~= nil then
                rightInset = listTable.parent:GetWidth() - listTable._RightEdge
            end
            NextButton:AddAnchor("TOPRIGHT", listTable.parent, -rightInset, currentY+10)
            function NextButton:OnClick()
                if listTable._PageNumber < totalPages - 1 then
                    listTable.SetPageControl(listTable._PageNumber + 1, listTable._ItemsPerPage)
                    listTable.Update(data)
                end
            end
            NextButton:SetHandler("OnClick", NextButton.OnClick)
            NextButton:Enable(listTable._PageNumber < totalPages - 1)
            table.insert(listTable.ButtonsInUse, NextButton)
        end
        -- Pooled labels and buttons keep their original stacking order, so a label
        -- reused after a button could still cover it; put every button back on top.
        for _, btn in pairs(listTable.ButtonsInUse) do
            if btn.Raise ~= nil then
                btn:Raise()
            end
        end
        listTable.Show(true)
    end
    listTable.ClearPage = function()
        for _, lbl in pairs(listTable.LabelsInUse) do
            lbl:Show(false)
            table.insert(listTable.LabelsPool, lbl)
        end
        listTable.LabelsInUse = {}
        for _, btn in pairs(listTable.ButtonsInUse) do
            btn:Show(false)
            table.insert(listTable.ButtonsPool, btn)
        end
        listTable.ButtonsInUse = {}
        listTable.CellLabels = {}
    end
    -- Changes a text cell in place, without the hide/reshow flash of Update.
    -- Returns true when done or when the row is not on the current page (nothing to
    -- change), false when the cell can't be changed in place (a button cell, or the
    -- new text has a different number of lines): call Update instead.
    listTable.SetCellText = function(row, col, text)
        local rowLabels = listTable.CellLabels[row]
        if rowLabels == nil then
            return true
        end
        local cellLabels = rowLabels[col]
        if cellLabels == nil then
            return false
        end
        local lines = {}
        for line in string.gmatch(tostring(text), "[^\r\n]+") do
            table.insert(lines, line)
        end
        if #lines ~= #cellLabels then
            return false
        end
        for index, label in ipairs(cellLabels) do
            label:SetText(lines[index])
        end
        return true
    end
    return listTable

end

-- CanMoveFreely: optional function; while it returns true the window moves without Shift.
function widgets.makeWindowDraggable(dragTarget, OnStartCallback, OnEndCallback, MoveEnableWithShift, SavePosition, SavePositionXKey, SavePositionYKey, DisableParentBinding, DisableBlockDragIfNotShift, CanMoveFreely)
    DisableParentBinding = DisableParentBinding or false
    DisableBlockDragIfNotShift = DisableBlockDragIfNotShift or false

    if dragTarget.RegisterForDrag == nil and dragTarget.EnableDrag == nil then
        log.DevLog("makeWindowDraggable: Drag target does not support dragging")
		return
    end

    local moveTarget = dragTarget
    if dragTarget.parent ~= nil and DisableParentBinding == false then
        moveTarget = dragTarget.parent
    end

    if moveTarget.StartMoving == nil or moveTarget.StopMovingOrSizing == nil then
        log.DevLog("makeWindowDraggable: Drag target does not support movement")
        return
    end

	function dragTarget:OnDragStart()
        local moveEnabled = true
        if MoveEnableWithShift then
            moveEnabled = api.Input:IsShiftKeyDown() or (CanMoveFreely ~= nil and CanMoveFreely() == true)
        end
		if moveEnabled == false and DisableBlockDragIfNotShift == false then
           	return
		end
        if moveEnabled == true then
            moveTarget:StartMoving()
            api.Cursor:ClearCursor()
            api.Cursor:SetCursorImage(CURSOR_PATH.MOVE, 0, 0)
        end
		if OnStartCallback ~= nil then
			OnStartCallback()
		end
    end

    function dragTarget:OnDragStop()
		moveTarget:StopMovingOrSizing()
        api.Cursor:ClearCursor()
        if SavePosition then
			local x, y = moveTarget:GetEffectiveOffset()
            if SavePositionXKey then
                settingsModule.Update(SavePositionXKey, x)
            end
            if SavePositionYKey then
                settingsModule.Update(SavePositionYKey, y)
            end
        end
		if OnEndCallback ~= nil then
			local x, y = moveTarget:GetEffectiveOffset()
			OnEndCallback(x, y)
		end
    end

    dragTarget:SetHandler("OnDragStart", dragTarget.OnDragStart)
    dragTarget:SetHandler("OnDragStop", dragTarget.OnDragStop)
    if dragTarget.RegisterForDrag ~= nil then
        dragTarget:RegisterForDrag("LeftButton")
    end
    if dragTarget.EnableDrag ~= nil then
        dragTarget:EnableDrag(true)
    end
end

return widgets
