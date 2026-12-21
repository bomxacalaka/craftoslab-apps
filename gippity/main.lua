local screen = term.current()
local originalBackground, originalForeground = screen.getBackgroundColor(), screen.getTextColor()
local color = screen.isColor()
local accent = color and colors.purple or colors.gray
local mint = color and colors.lime or colors.white
local muted = colors.lightGray
local canvas = colors.black
local panel = colors.gray
local palette = {}
for index = 0, 15 do
    local r, g, b = screen.getPaletteColor(2 ^ index)
    palette[index + 1] = {r * 255, g * 255, b * 255, ("%x"):format(index)}
end

local transcript, history = {}, {}
local input, cursor, scroll = "", 0, 0
local pending, lastSprite
local receive
local status = "Chat or try /draw red potion"
-- First use downloads the chat models (a few MB); nil = not checked yet,
-- true = ready, string = the failure message to show.
local assetsReady

local function ensureAssets()
    if assetsReady == true then return true end
    if type(assetsReady) == "string" then return false, assetsReady end
    local label = "Preparing Gippity…"
    while true do
        local data, err = ccAppStore.request("status", {}, label)
        if not data then return false, err or "Could not reach the CC: App client." end
        if type(data.error) == "string" then
            assetsReady = data.error
            return false, assetsReady
        end
        if data.phase == "ready" then
            assetsReady = true
            return true
        end
        if data.phase == "failed" then
            assetsReady = "Gippity models could not be downloaded. Check the internet connection and try again."
            return false, assetsReady
        end
        local total, done = tonumber(data.totalBytes), tonumber(data.doneBytes)
        if total and total > 0 and done then
            label = ("Downloading Gippity… %d%%"):format(math.floor(done * 100 / total))
        end
        status = label
        os.sleep(1)
    end
end

local function append(label, text, ink, sprite)
    transcript[#transcript + 1] = {label = label, text = text, ink = ink, sprite = sprite}
    if #transcript > 80 then table.remove(transcript, 1) end
    scroll = 0
end

local function terminalText(text)
    text = text:gsub("’", "'"):gsub("‘", "'"):gsub("“", '"'):gsub("”", '"')
        :gsub("–", "-"):gsub("—", "-"):gsub("…", "...")
    return (text:gsub("[\194-\244][\128-\191]*", "?"):gsub("[%z\1-\8\11-\31\127-\255]", " "))
end

local function wrap(text, width, lines, ink)
    for paragraph in (terminalText(text) .. "\n"):gmatch("(.-)\n") do
        repeat
            local cut = math.min(width, #paragraph)
            if #paragraph > width then
                local space = paragraph:sub(1, width + 1):match("^.*() ")
                if space and space > 1 then cut = space - 1 end
            end
            lines[#lines + 1] = {text = paragraph:sub(1, cut), ink = ink}
            paragraph = paragraph:sub(cut + 1):gsub("^ +", "")
        until paragraph == ""
    end
end

local digits = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local decoding = {}
for i = 1, #digits do decoding[digits:sub(i, i)] = i - 1 end

local function decodeBase64(text)
    if type(text) ~= "string" or #text == 0 or #text % 4 ~= 0
        or text:find("[^A-Za-z0-9+/=]") or not text:match("^[^=]+=?=?$") then return nil end
    local bytes = {}
    local register, bits = 0, 0
    for i = 1, #text do
        local digit = decoding[text:sub(i, i)]
        if not digit then break end
        register, bits = register * 64 + digit, bits + 6
        if bits >= 8 then
            bits = bits - 8
            local divisor = 2 ^ bits
            bytes[#bytes + 1] = string.char(math.floor(register / divisor))
            register = register % divisor
        end
    end
    return table.concat(bytes)
end

local function spriteRows(rgba)
    local rows = {}
    for row = 0, 15 do
        local pixels = {}
        for column = 0, 15 do
            local offset = (row * 16 + column) * 4 + 1
            local r, g, b, alpha = rgba:byte(offset, offset + 3)
            local best, distance = "f", math.huge
            if alpha > 0 then
                for _, swatch in ipairs(palette) do
                    local err = (r - swatch[1]) ^ 2 + (g - swatch[2]) ^ 2 + (b - swatch[3]) ^ 2
                    if err < distance then
                        best, distance = swatch[4], err
                    end
                end
            end
            if not color and alpha > 0 then
                local luma = 0.21 * r + 0.72 * g + 0.07 * b
                best = luma > 170 and "0" or luma > 85 and "8" or "7"
            end
            pixels[#pixels + 1] = best
        end
        rows[#rows + 1] = table.concat(pixels)
    end
    return rows
end

local function line(y, x, text, ink, paper)
    screen.setCursorPos(x, y)
    screen.setTextColor(ink)
    screen.setBackgroundColor(paper)
    screen.write(text)
end

local function render()
    local width, height = screen.getSize()
    local gutter = width >= 23 and 2 or 1
    local bodyWidth = math.max(1, width - (gutter - 1) * 2)
    screen.setCursorBlink(false)
    screen.setBackgroundColor(canvas)
    screen.clear()
    line(1, 1, string.rep(" ", width), colors.white, accent)
    line(1, gutter, ("GIPPITY"):sub(1, bodyWidth), colors.white, accent)
    local mode = pending and (pending.mode == "draw" and "DRAWING" or "THINKING") or "LOCAL AI"
    if width >= 24 then line(1, width - #mode, mode, colors.white, accent) end
    if height < 4 then return end

    local lines = {}
    for _, item in ipairs(transcript) do
        wrap(item.label .. item.text, bodyWidth, lines, item.ink)
        for _, pixels in ipairs(item.sprite and item.sprite.rows or {}) do
            lines[#lines + 1] = {pixels = pixels}
        end
    end
    local available = height - 3
    scroll = math.max(0, math.min(scroll, #lines - available))
    local first = math.max(1, #lines - available - scroll + 1)
    local last = math.min(#lines, first + available - 1)
    for i = first, last do
        local row, y = lines[i], i - first + 2
        if row.pixels then
            local pixels = row.pixels:sub(1, bodyWidth)
            screen.setCursorPos(gutter, y)
            screen.blit(string.rep(" ", #pixels), string.rep("0", #pixels), pixels)
        else
            line(y, gutter, row.text, row.ink, canvas)
        end
    end

    local hint = scroll > 0 and "PgDn / scroll down" or status
    line(height - 1, gutter, terminalText(hint):sub(1, bodyWidth), muted, canvas)
    line(height, 1, string.rep(" ", width), colors.white, panel)
    line(height, 1, "> ", mint, panel)
    local offset = math.max(0, cursor - math.max(0, width - 3))
    line(height, math.min(3, width), input:sub(offset + 1, offset + math.max(0, width - 2)), colors.white, panel)
    screen.setCursorPos(math.min(width, 3 + cursor - offset), height)
    screen.setCursorBlink(not pending)
end

local function saveSprite()
    if not lastSprite then status = "Draw a sprite first." return end
    local path = "/gippity/sprites/" .. os.epoch("utc") .. ".png"
    local success, err = pcall(function()
        fs.makeDir("/gippity/sprites")
        local file = assert(fs.open(path, "wb"))
        local wrote, writeError = pcall(file.write, lastSprite.png)
        file.close()
        if not wrote then error(writeError, 0) end
    end)
    if success then
        append("Saved  ", path, mint)
        status = "PNG saved on this computer"
    else
        append("Error  ", tostring(err), muted)
        status = "Could not save PNG"
    end
end

local drawPatterns = {
    "^/draw%s+()", "^draw%s+me%s+()", "^draw%s+()", "^generate%s+an%s+image%s+of%s+()",
    "^generate%s+a%s+sprite%s+of%s+()", "^make%s+a%s+sprite%s+of%s+()",
    "^can%s+you%s+draw%s+()", "^please%s+draw%s+()",
}
local shades = {
    red = true, orange = true, yellow = true, green = true, blue = true, purple = true,
    pink = true, brown = true, black = true, white = true, gray = true, grey = true,
    cyan = true, teal = true, lime = true,
}

local function route(message)
    local lower = message:lower()
    for _, pattern in ipairs(drawPatterns) do
        local start = lower:match(pattern)
        if start then
            local prompt = message:sub(start):gsub("^[Aa][Nn]?%s+", "")
            return "draw", prompt
        end
    end
    local shade = lower:match("^now%s+(%a+)[.!]?$")
    if lastSprite and shades[shade] then
        local leading = lastSprite.prompt:match("^(%a+)%s+")
        local subject = leading and shades[leading:lower()] and lastSprite.prompt:sub(#leading + 2)
            or lastSprite.prompt
        return "draw", shade .. " " .. subject, lastSprite.seed
    end
    return "chat", message
end

local function submit()
    if pending then return end
    local message = input:match("^%s*(.-)%s*$")
    if message == "" then return end
    input, cursor = "", 0
    if message == "/quit" then return true end
    if message == "/clear" then
        transcript, history, lastSprite, scroll = {}, {}, nil, 0
        status = "Chat cleared"
        return
    end
    if message == "/save" then saveSprite() return end
    if message == "/help" then
        append("", "/draw <sprite>  /save  /clear  /quit\nPgUp/PgDn or mouse wheel to scroll.", mint)
        return
    end
    if message == "/draw" then status = "Usage: /draw <sprite>" return end
    local mode, prompt, seed = route(message)
    if prompt == "" then status = "Describe a sprite to draw." return end
    append("You  ", message, mint)
    if not ccAppStore or not ccAppStore.request then
        append("Error  ", "Open Gippity from the CC: App launcher.", muted)
        return
    end
    local ready, reason = ensureAssets()
    if not ready then
        append("Error  ", reason, muted)
        status = "Gippity not ready"
        return
    end
    local request = {mode = mode, prompt = prompt, seed = seed}
    if mode == "chat" and #history > 0 then request.history = history end
    pending = request
    local label = mode == "draw" and "Drawing sprite..." or "Thinking..."
    local data, err = ccAppStore.request("infer", request, label)
    receive(data, err)
end

receive = function(data, failure)
    local request = pending
    pending = nil
    if not data or type(data.reply) ~= "string" then
        append("Error  ", data and type(data.error) == "string" and data.error
            or failure or "Invalid response from Gippity.", muted)
        status = "Gippity request failed"
        return
    end
    if request.mode == "draw" then
        local rgba, png = decodeBase64(data.rgba), decodeBase64(data.png)
        if not rgba or #rgba ~= 1024 or not png or png:sub(1, 8) ~= "\137PNG\r\n\26\n"
            or type(data.seed) ~= "number" then
            append("Error  ", "Invalid sprite from Gippity.", muted)
            status = "Drawing failed"
            return
        end
        lastSprite = {rows = spriteRows(rgba), png = png, seed = data.seed, prompt = request.prompt}
        append("", data.reply, colors.white, lastSprite)
        status = "/save PNG  |  now blue"
    else
        history[#history + 1] = {user = request.prompt, assistant = data.reply}
        if #history > 8 then table.remove(history, 1) end
        append("Gippity  ", data.reply, colors.white)
        status = "/draw sprite  |  /help"
    end
end

local function edit(value)
    value = value:gsub("[^ -~]", " "):sub(1, 512 - #input)
    input = input:sub(1, cursor) .. value .. input:sub(cursor + 1)
    cursor = cursor + #value
end

local function run()
    while true do
        render()
        local event, a = os.pullEvent()
        if event == "mouse_scroll" then
            scroll = math.max(0, scroll - a * 3)
        elseif event == "key" and (a == keys.pageUp or a == keys.pageDown) then
            local _, height = screen.getSize()
            local direction = a == keys.pageUp and 1 or -1
            scroll = math.max(0, scroll + direction * math.max(1, height - 4))
        elseif not pending then
            if event == "char" or event == "paste" then
                edit(a)
            elseif event == "key" then
                if a == keys.enter and submit() then return end
                if a == keys.left then cursor = math.max(0, cursor - 1) end
                if a == keys.right then cursor = math.min(#input, cursor + 1) end
                if a == keys.home then cursor = 0 end
                if a == keys["end"] then cursor = #input end
                if a == keys.backspace and cursor > 0 then
                    input = input:sub(1, cursor - 1) .. input:sub(cursor + 1)
                    cursor = cursor - 1
                end
                if a == keys.delete then input = input:sub(1, cursor) .. input:sub(cursor + 2) end
            end
        end
    end
end

local ok, err = pcall(run)
screen.setCursorBlink(false)
screen.setBackgroundColor(originalBackground)
screen.setTextColor(originalForeground)
screen.clear()
screen.setCursorPos(1, 1)
if not ok then error(err, 0) end
