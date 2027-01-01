-- Runs scripts/vise_trailer.luau against a fake VISE and a fake game world: phone icon, the phone
-- prompt, the app drawn into the phone (fake overlay), buying, delivery, position tracking and
-- saving, taking trailers out and back in, a load screen, a script reload (taking over the trailer
-- still in the world), selling, and the list menu when the overlay is off or draws nothing.
-- What it can't show: that the game's natives behave like these fakes (see the README's list).

local VERBOSE = false
local passed, failed = 0, 0
local W: any
local function check(cond: any, what: string)
    if cond then
        passed += 1
    else
        failed += 1
        print("  FAIL: " .. what)
        if VERBOSE and W then print("    frame: " .. table.concat(W.frame, " | ")) end
    end
end

-- ------------------------------------------------------------------ fake world

local function joaat(s: string): number
    local h = 0
    for i = 1, #s do
        local c = string.byte(string.lower(s), i)
        h = bit32.band(h + c, 0xFFFFFFFF)
        h = bit32.band(h + bit32.lshift(h, 10), 0xFFFFFFFF)
        h = bit32.bxor(h, bit32.rshift(h, 6))
    end
    h = bit32.band(h + bit32.lshift(h, 3), 0xFFFFFFFF)
    h = bit32.bxor(h, bit32.rshift(h, 11))
    h = bit32.band(h + bit32.lshift(h, 15), 0xFFFFFFFF)
    return h
end

local NO_HANDLE = string.rep("\0", 16)
local PLAYER = "PLAYER-PED-00001"

W = {
    ents = {} :: { [string]: any },
    next_ent = 1,
    pending = {} :: { any }, -- vehicles the create queue will add on the next tick
    ped_present = true,
    player_vehicle = nil :: string?,
    phone_open = false,
    down = {} :: { [number]: boolean },
    pad = {} :: { [string]: boolean },
    keys = {} :: { [number]: boolean },
    hints = {} :: { string },
    labels = {} :: { [number]: string },
    menu_open = false,
    menu_rows = {} :: { string },
    itemsets = {} :: { [number]: { string } },
    next_set = 1,
    model_requests = 0,
    unknown = {} :: { string },
    disk = {} :: { [string]: any },
    app_adds = 0,
    overlay = true, -- vise.ui.available()
    frame = {} :: { string }, -- words drawn in the last tick
    held = {} :: { [string]: boolean }, -- pad buttons held down
    prompts = {} :: { [number]: any },
    next_prompt = 7,
    prompt_press = false,
    blocked = 0,
    itemset_broken = false, -- the item-set natives refuse (the closest-vehicle lookup must do)
    blips = {} :: { [number]: string },
    next_blip = 41,
    render_id = 0, -- HUD::SET_TEXT_RENDER_ID now
    rt_on = {} :: { [string]: number }, -- render target on an entity
    rts = {} :: { [number]: boolean }, -- allocated render targets
    next_rt = 5,
    sprites = {} :: { [number]: number }, -- sprites drawn this tick by render id
    frame_no = 100,
    phone_in_hand = true,
    atlas_ok = true,
    entity_blips = false, -- the game makes no blips on entities (so in game); the blip is bound afterwards
    blip_at = {} :: { [number]: { number } }, -- position blips: where they are
    walls = {} :: { { number } }, -- boxes x1,y1,z1,x2,y2,z2 that block lines (houses, roofs)
    cash = 500000, -- the wallet
    fake_cash_plugin = true, -- 0.4.4: the plugin vise-trailer-cash 0.5.0 books what the app sends over the event bus
    cash_plugin = true, -- VISE's event bus is there (VISE 0.5.0)
    listeners = {} :: { [string]: { any } }, -- vise.events listeners by name
    sent = {} :: { any }, -- what the app sent over the bus this tick
    answers = {} :: { any }, -- the plugin's answers, delivered next tick
    charges = 0, -- money taken
    ped_money = 0, -- PED::GET/SET_PED_MONEY of the player: where the plugin answers (0.3.32)
    ped_money_sets = 0,
    ground_z = 10,
    roads = {} :: { { number } }, -- road nodes x,y,z,heading
    line_tests = 0,
    blip_owner_ok = true, -- REMOVE_BLIP works on this tick
    settings = { splash_seconds = 0, delivery_by = "spawn", trace_app_seconds = 0, app_display = "phone", storage_spaces = { trailersmall = 2 } } :: any, -- SETTINGS changed for a test (start screen: 19., pickup: 20.)
    lang_id = 0x64CB58DA, -- the game's language: the hash of its code, here "de"
}

W.ents[PLAYER] = { kind = "ped", x = 100, y = 100, z = 10, heading = 0, model = "0x00000000000000AA" }
local PHONE = "PHONE-0000000001"
local PHONE_MODEL = 0x5150AB01
W.ents[PHONE] = { kind = "phone", x = 100, y = 100, z = 11.4, heading = 0, model = PHONE_MODEL }
W.rt_on[PHONE] = 3 -- the game's own display picture

local function new_handle(): string
    local h = string.format("VEH-%012d", W.next_ent)
    W.next_ent += 1
    return h
end

local function vehicles_of(hash: string): { string }
    local out = {}
    for h, e in W.ents do
        if e.kind == "veh" and e.model == hash then
            table.insert(out, h)
        end
    end
    table.sort(out)
    return out
end

local function deep_copy(v: any): any
    if type(v) ~= "table" then
        return v
    end
    local t = {}
    for k, x in v do
        t[k] = deep_copy(x)
    end
    return t
end

local function buf_text(b: buffer): string
    local n = buffer.len(b)
    local s = buffer.readstring(b, 0, n)
    local z = string.find(s, "\0", 1, true)
    return if z then string.sub(s, 1, z - 1) else s
end

local function ent(h: any): any
    if type(h) ~= "string" then
        return nil
    end
    return W.ents[h]
end

local N: { [string]: (...any) -> ...any } = {}
N["PLAYER::PLAYER_PED_ID"] = function()
    return if W.ped_present then PLAYER else NO_HANDLE
end
N["ENTITY::GET_ENTITY_COORDS"] = function(h)
    local e = ent(h)
    if e == nil then
        return 0, 0, 0
    end
    return e.x, e.y, e.z
end
N["ENTITY::GET_ENTITY_HEADING"] = function(h)
    local e = ent(h)
    return if e then e.heading else 0
end
N["ENTITY::GET_ENTITY_FORWARD_VECTOR"] = function(h)
    local e = ent(h)
    local hd = if e then e.heading else 0
    return -math.sin(hd), math.cos(hd), 0
end
N["ENTITY::DOES_ENTITY_EXIST"] = function(h)
    return ent(h) ~= nil
end
N["ENTITY::GET_ENTITY_MODEL"] = function(h)
    local e = ent(h)
    return if e then e.model else "0x0000000000000000"
end
N["ENTITY::SET_ENTITY_AS_MISSION_ENTITY"] = function(h)
    local e = ent(h)
    if e then
        e.mission = true
    end
end
N["ENTITY::IS_ENTITY_A_MISSION_ENTITY"] = function(h)
    local e = ent(h)
    return e ~= nil and e.mission == true
end
N["ENTITY::DELETE_ENTITY"] = function(b)
    local h = buffer.readstring(b, 0, 16)
    if W.ents[h] and not W.ents[h].keep then
        W.ents[h] = nil
    end
end
N["ENTITY::_DELETE_ENTITY_DEFERRED"] = function(h)
    if W.ents[h] and not W.ents[h].keep then
        W.ents[h] = nil
    end
end
N["PED::GET_VEHICLE_PED_IS_USING"] = function()
    return W.player_vehicle or NO_HANDLE
end
N["VISE::_SHOW_HINT"] = function(title, body)
    table.insert(W.hints, buf_text(title) .. ": " .. buf_text(body))
    if VERBOSE then
        print("    hint: " .. W.hints[#W.hints])
    end
    return #W.hints
end
N["STREAMING::REQUEST_COLLISION_AT_COORD"] = function() end
N["STREAMING::REQUEST_MODEL"] = function()
    W.model_requests += 1
end
N["STREAMING::HAS_MODEL_LOADED"] = function()
    return W.model_requests >= 2
end
N["STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED"] = function()
    W.model_requests = 0
end
N["VISE::_CREATE_VEHICLE"] = function(hash, x, y, z, heading)
    table.insert(W.pending, { kind = "veh", model = hash, x = x, y = y, z = z, heading = heading })
    return 1
end
N["ITEMSETS::CREATE_ITEMSET"] = function()
    if W.itemset_broken then
        error("refused")
    end
    local id = W.next_set
    W.next_set += 1
    W.itemsets[id] = {}
    return id
end
N["ENTITY::_GET_ENTITIES_NEAR_POINT"] = function(x, y, z, r, set, kind)
    assert(kind == 2 or kind == 1, "peds are type 1, vehicles type 2")
    local want = if kind == 1 then "ped" else "veh"
    local list = W.itemsets[set]
    for h, e in W.ents do
        local dx, dy, dz = e.x - x, e.y - y, e.z - z
        if e.kind == want and dx * dx + dy * dy + dz * dz <= r * r then
            table.insert(list, h)
        end
    end
    return #list
end
N["ITEMSETS::GET_ITEMSET_SIZE"] = function(set)
    return #W.itemsets[set]
end
N["ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET"] = function(i, set)
    return set * 1000 + i
end
N["MISC::_GET_VEHICLE_FROM_INDEXED_ITEM"] = function(item)
    local set, i = item // 1000, item % 1000
    return W.itemsets[set][i + 1] or NO_HANDLE
end
N["ITEMSETS::DESTROY_ITEMSET"] = function(set)
    W.itemsets[set] = nil
end
-- the delivery by pickup: peds, hitching, driving
W.male_models = {} :: { [string]: boolean } -- ped models the game makes men of
W.hitch_refused = false
W.jam = false -- driving vehicles do not move (stuck in traffic)
W.let_go = {} :: { [string]: boolean } -- handed back to the game
W.peds_made = {} :: { string }
N["VISE::_CREATE_PED"] = function(hash, x, y, z, heading)
    table.insert(W.pending, { kind = "ped", model = hash, x = x, y = y, z = z, heading = heading,
        male = W.male_models[hash] == true })
    return 1
end
N["MISC::_GET_PED_FROM_INDEXED_ITEM"] = function(item)
    local set, i = item // 1000, item % 1000
    return W.itemsets[set][i + 1] or NO_HANDLE
end
N["PED::IS_PED_MALE"] = function(h)
    local e = ent(h)
    return e ~= nil and e.male == true
end
N["PED::DELETE_PED"] = function(b)
    W.ents[buffer.readstring(b, 0, 16)] = nil
end
N["PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS"] = function() end
N["PED::SET_PED_KEEP_TASK"] = function() end
W.seat_refused = false
W.walk_ins = 0
N["PED::SET_PED_INTO_VEHICLE"] = function(p, v, seat)
    assert(seat == -1, "the driver's seat")
    local e, ve = ent(p), ent(v)
    if e and ve and not W.seat_refused then
        e.in_veh = v
        e.x, e.y, e.z = ve.x, ve.y, ve.z
    end
end
W.enter_refused = false
N["TASK::TASK_ENTER_VEHICLE"] = function(p, v, timeout, seat)
    W.walk_ins += 1
    assert(seat == -1, "the driver's seat")
    local e, ve = ent(p), ent(v)
    if e and ve and not W.enter_refused then
        e.in_veh = v
        e.x, e.y, e.z = ve.x, ve.y, ve.z
    end
end
N["ENTITY::RESET_ENTITY_ALPHA"] = function() end
N["ENTITY::IS_ENTITY_VISIBLE"] = function(h)
    local e = ent(h)
    return e ~= nil and not e.hidden
end
N["ENTITY::GET_ENTITY_ALPHA"] = function()
    return 255
end
N["PED::IS_PED_IN_VEHICLE"] = function(p, v)
    local e = ent(p)
    return e ~= nil and e.in_veh == v
end
W.part_refused = {} :: { [number]: boolean } -- hitch parts the game will not fit
N["VEHICLE::_PRELOAD_MOD_ITEM_ASSET"] = function() end
N["VEHICLE::_ADD_MOD_ITEM_TO_VEHICLE"] = function(v, item)
    local e = ent(v)
    if e and not W.part_refused[item] then
        e.parts = e.parts or {}
        e.parts[item] = true
    end
end
N["VEHICLE::_IS_MOD_INSTALLED_ON_VEHICLE"] = function(v, item)
    local e = ent(v)
    return e ~= nil and e.parts ~= nil and e.parts[item] == true
end
N["VEHICLE::_GET_VEHICLE_MOD_ITEM_SLOT"] = function()
    return 0
end
-- (a pickup pulls a trailer only with a hitch part fitted, as in the game)
N["VEHICLE::ATTACH_VEHICLE_TO_TRAILER"] = function(v, tr)
    local e = ent(v)
    if e and ent(tr) and not W.hitch_refused and e.parts ~= nil and next(e.parts) ~= nil then
        e.trailer = tr
    end
end
N["VEHICLE::IS_VEHICLE_ATTACHED_TO_TRAILER"] = function(v)
    local e = ent(v)
    return not W.hitch_checks_broken and e ~= nil and e.trailer ~= nil
end
N["VEHICLE::_IS_TRAILER_ATTACHED"] = function()
    return false -- (what it answers in the game is not known; here it never helps)
end
N["VEHICLE::GET_VEHICLE_TRAILER_VEHICLE"] = function(v, out)
    local e = ent(v)
    if W.hitch_checks_broken or e == nil or e.trailer == nil then
        return false
    end
    buffer.writestring(out, 0, e.trailer)
    return true
end
W.settled = {} :: { [string]: boolean }
N["VEHICLE::SET_VEHICLE_ON_GROUND_PROPERLY"] = function(h)
    W.settled[h] = true
    return true
end
N["PHYSICS::ACTIVATE_PHYSICS"] = function() end
N["VEHICLE::DETACH_VEHICLE_FROM_TRAILER"] = function(v)
    local e = ent(v)
    if e then
        e.trailer = nil
    end
end
N["TASK::TASK_VEHICLE_DRIVE_TO_COORD"] = function(p, v, x, y, z, speed)
    local e = ent(v)
    assert(ent(p) and ent(p).in_veh == v, "the driver sits in the pickup")
    if e then
        e.drive_to, e.drive_speed = { x, y, z }, speed
    end
end
N["TASK::TASK_VEHICLE_DRIVE_WANDER"] = function(p, v, speed)
    local e = ent(v)
    if e then
        e.drive_to, e.wander, e.drive_speed = nil, true, speed
    end
end
N["VEHICLE::_GET_IS_VEHICLE_PARKED"] = function(h)
    local e = ent(h)
    return e ~= nil and e.parked == true
end
N["ENTITY::GET_ENTITY_SPEED"] = function(h)
    local e = ent(h)
    return if e then e.speed or 0 else 0
end
N["ENTITY::IS_ENTITY_DEAD"] = function(h)
    local e = ent(h)
    return e ~= nil and e.dead == true
end
N["ENTITY::SET_ENTITY_HEADING"] = function(h, hd)
    local e = ent(h)
    if e then
        e.heading = hd
    end
end
N["ENTITY::SET_PED_AS_NO_LONGER_NEEDED"] = function(b)
    W.let_go[buffer.readstring(b, 0, 16)] = true
end
N["ENTITY::SET_VEHICLE_AS_NO_LONGER_NEEDED"] = function(b)
    W.let_go[buffer.readstring(b, 0, 16)] = true
end

-- moves driving vehicles (with the trailer they pull and the driver in them) one tick on
local function drive_world(dt: number)
    for h, e in W.ents do
        if e.kind == "veh" and (e.drive_to or e.wander) then
            local tx, ty
            if e.drive_to then
                tx, ty = e.drive_to[1], e.drive_to[2]
            else
                tx, ty = e.x + 100, e.y
            end
            local dx, dy = tx - e.x, ty - e.y
            local d = math.sqrt(dx * dx + dy * dy)
            local step = (e.drive_speed or 12) * dt
            if W.jam then
                e.speed = 0
            elseif d <= step then
                e.x, e.y, e.speed = tx, ty, 0
                if e.drive_to then
                    e.drive_to = nil
                end
            else
                e.heading = math.atan2(-dx, dy)
                e.x, e.y, e.speed = e.x + dx / d * step, e.y + dy / d * step, e.drive_speed or 12
            end
            local tr = e.trailer and W.ents[e.trailer]
            if tr then
                local back = 3.2 + 3.2 + 0.6
                tr.x, tr.y, tr.heading = e.x + math.sin(e.heading) * back, e.y - math.cos(e.heading) * back, e.heading
            end
            for _, p in W.ents do
                if p.kind == "ped" and p.in_veh == h then
                    p.x, p.y = e.x, e.y
                end
            end
        end
    end
end
-- the game's list menu
N["VISE::_SET_TEXT_LABEL"] = function(label, b)
    W.labels[label] = buf_text(b)
    return true
end
N["VISE::_CLEAR_TEXT_LABEL"] = function(label)
    local had = W.labels[label] ~= nil
    W.labels[label] = nil
    return had
end
N["TASK::_TASK_CLEAR_LIST_MENU_ITEMS"] = function()
    W.menu_rows = {}
end
N["HUD::_CREATE_LOCALIZED_TEXT"] = function(_, label)
    return string.format("0x%016X", label)
end
N["HUD::_INSERT_LIST_MENU_ITEM"] = function(text)
    local label = tonumber(string.sub(text, 3), 16) :: number
    table.insert(W.menu_rows, W.labels[label] or ("label " .. tostring(label)))
end
N["HUD::_SET_ENTITY_LIST_MENU_HIGHLIGHT"] = function(i)
    W.list_highlight = i
end
N["HUD::_OPEN_LIST_MENU_AT_COORDS"] = function()
    W.menu_open = true
end
N["HUD::_CLOSE_LIST_MENU"] = function()
    W.menu_open = false
end
N["HUD::_UPDATE_LIST_MENU_ITEM_STATE"] = function() end
N["PAD::IS_CONTROL_PRESSED"] = function(_, action)
    return W.down[action] == true
end
N["PAD::DISABLE_CONTROL_ACTION"] = function()
    W.blocked += 1
end
-- the game's prompts
N["HUD::_UI_PROMPT_REGISTER_BEGIN"] = function()
    local id = W.next_prompt
    W.next_prompt += 1
    W.prompts[id] = { text = nil, done = false }
    return id
end
N["HUD::UI_PROMPT_SET_TEXT"] = function(id, label)
    W.prompts[id].text = W.labels[label] -- the prompt copies the words now
end
for _, name in { "SET_CONTROL_ACTION", "SET_STANDARD_MODE", "SET_ATTRIBUTE", "SET_TYPE", "SET_VISIBLE", "SET_ENABLED" } do
    N["HUD::_UI_PROMPT_" .. name] = function(id)
        assert(W.prompts[id], "prompt exists")
        return 1
    end
end
N["HUD::_UI_PROMPT_END_REGISTRATION"] = function(id)
    W.prompts[id].done = true
end
N["HUD::_UI_PROMPT_IS_VALID"] = function(id)
    return W.prompts[id] ~= nil
end
N["HUD::_UI_PROMPT_DELETE"] = function(id)
    W.prompts[id] = nil
end
N["HUD::_UI_PROMPT_IS_JUST_PRESSED"] = function(id)
    return W.prompts[id] ~= nil and W.prompt_press
end
-- finding and removing vehicles
N["VEHICLE::GET_CLOSEST_VEHICLE"] = function(x, y, z, r, model, flags)
    local best, best_d = NO_HANDLE, r * r
    for h, e in W.ents do
        if e.kind == "veh" and e.model == model then
            local d = (e.x - x) ^ 2 + (e.y - y) ^ 2 + (e.z - z) ^ 2
            if d <= best_d then
                best, best_d = h, d
            end
        end
    end
    return best
end
N["VEHICLE::DELETE_VEHICLE"] = function(b)
    local h = buffer.readstring(b, 0, 16)
    local e = W.ents[h]
    if e and e.mission and not e.keep then -- the game deletes only what the calling script owns
        W.ents[h] = nil
    end
end
-- map blips
N["MAP::GET_BLIP_FROM_ENTITY"] = function(h)
    for id, on in W.blips do
        if on == h then
            return id
        end
    end
    return 0
end
local blip_style_of: { [number]: number } = {} -- blip id -> style it was made with
N["MAP::BLIP_ADD_FOR_ENTITY"] = function(style, h, kind, p3, x, y, z, p5)
    assert(style == 0xD5287ECC or style == 0x7A11E401, "blip style (the parked vehicle style, or ours: 25)")
    assert(kind == 0xEA2BE367 and p3 == 0 and p5 == true, "entity blip arguments (as the game's scripts pass them)")
    if not W.entity_blips then
        return 0
    end
    local id = W.next_blip
    W.next_blip += 1
    W.blips[id] = h
    blip_style_of[id] = style
    return id
end
N["MAP::SET_BLIP_SPRITE"] = function() end
N["MAP::_BLIP_SET_TEXT_BY_HASH"] = function()
    error("not used: it showed only \"Destination\" (0.3.4)")
end
-- only with a text object made by the game: a plain string crashed the game (0.3.5)
W.blip_names = {} :: { [number]: string }
N["MAP::_BLIP_SET_TEXT"] = function(id, text)
    assert(type(text) == "string" and string.match(text, "^0x%x+$") ~= nil, "a text object, not words")
    local label = tonumber(string.sub(text, 3), 16) :: number
    W.blip_names[id] = W.labels[label] or ("label " .. tostring(label))
end
-- the game's interaction on an entity (the trader, 0.3.28)
W.interactions = {} :: { [number]: any }
W.next_interaction = 500
N["PLAYER::_REGISTER_STANDALONE_INTERACTION"] = function(def, _x, _y, _z, entity)
    assert(def == 0x86466347 - 0x100000000, "a plain press")
    W.next_interaction += 1
    W.interactions[W.next_interaction] = { entity = entity, granted = false, done = false }
    return W.next_interaction
end
N["VISE::_SET_INTERACTION_PROMPT_TEXT"] = function(id, b)
    local i = W.interactions[id]
    if i then
        i.text = buf_text(b)
    end
end
N["PLAYER::_GRANT_INTERACTION"] = function(id)
    local i = W.interactions[id]
    if i then
        i.granted = true
    end
end
N["PLAYER::_GET_HAS_INTERACTION_BEEN_COMPLETED"] = function(id)
    local i = W.interactions[id]
    return i ~= nil and i.done == true
end
N["PLAYER::_UNREGISTER_STANDALONE_INTERACTION"] = function(id)
    W.interactions[id] = nil
end
W.control = true
N["PLAYER::PLAYER_ID"] = function()
    return 0
end
N["PLAYER::SET_PLAYER_CONTROL"] = function(_p, on)
    W.control = on
end
N["PLAYER::IS_PLAYER_CONTROL_ON"] = function(id)
    return W.interactions[id] ~= nil
end
W.blip_mods = {} :: { [number]: { [number]: boolean } }
N["MAP::BLIP_ADD_MODIFIER"] = function(id, m)
    W.blip_mods[id] = W.blip_mods[id] or {}
    W.blip_mods[id][m] = true
    return true
end
N["MAP::BLIP_REMOVE_MODIFIER"] = function(id, m)
    if W.blip_mods[id] then
        W.blip_mods[id][m] = nil
    end
    return true
end
N["HUD::SET_BLIP_SCALE"] = function()
    return true
end
N["MAP::REMOVE_BLIP"] = function(b)
    if not W.blip_owner_ok then
        return -- another game script made it: the game leaves it
    end
    local id = buffer.readi32(b, 0)
    W.blips[id] = nil
    W.blip_at[id] = nil
    buffer.writei32(b, 0, 0)
end
-- the phone in the hand and its display
N["MOBILE::_GET_MOBILE_PHONE_MODEL_FOR_PED"] = function()
    return PHONE_MODEL
end
N["ENTITY::_GET_ENTITY_ATTACHED_TO_PED_RIGHT_HAND"] = function()
    return if W.phone_open and W.phone_in_hand then PHONE else NO_HANDLE
end
N["ENTITY::_GET_ENTITY_ATTACHED_TO_PED_LEFT_HAND"] = function()
    return NO_HANDLE
end
N["ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS"] = function(h, ox, oy, oz)
    local e = W.ents[h]
    return e.x + ox, e.y + oy, e.z + oz
end
N["GRAPHICS::_ALLOCATE_RENDER_TARGET"] = function(w, h, kind, flag)
    assert(w == 690 and h == 1206, "render target size")
    local id = W.next_rt
    W.next_rt += 1
    W.rts[id] = true
    return id
end
N["GRAPHICS::_DEALLOCATE_RENDER_TARGET"] = function(id)
    W.rts[id] = nil
end
N["HUD::_GET_ENTITY_RENDER_TARGET_ID"] = function(h)
    return W.rt_on[h] or 0
end
N["GRAPHICS::_UPDATE_RENDER_TARGET_ON_ENTITY"] = function(h, slot, id)
    W.rt_on[h] = id
    return 1
end
N["MAP::BLIP_ADD_FOR_COORDS"] = function(style, x, y, z)
    local id = W.next_blip
    W.next_blip += 1
    W.blips[id] = "coords"
    W.blip_at[id] = { x, y, z }
    blip_style_of[id] = style
    W.blip_mods[id] = { [0xB9DC88A0] = true } -- the game rings a new blip (BLIP_MODIFIER_FOCUSED)
    return id
end
-- binding a blip to an entity (as the game's scripts do): it then follows the entity
N["MAP::_BLIP_SET_ATTACHED_ENTITY"] = function(id, h, style, p3, p4)
    assert(style == 0x48C76438 and p3 == 0 and p4 == true, "attach arguments (as the game's scripts pass them)")
    if W.attach_refused or W.blips[id] == nil then
        return 0
    end
    W.blips[id] = h
    W.blip_at[id] = nil
    return id
end
N["MAP::DOES_BLIP_EXIST"] = function(id)
    return W.blips[id] ~= nil
end
N["MAP::SET_BLIP_COORDS"] = function(id, x, y, z)
    if W.blip_at[id] then
        W.blip_at[id] = { x, y, z }
    end
    return true
end
-- owned / stolen flags
for _, f in { "SET_VEHICLE_HAS_BEEN_OWNED_BY_PLAYER", "SET_VEHICLE_IS_STOLEN", "SET_VEHICLE_INFLUENCES_WANTED_LEVEL",
    "SET_VEHICLE_IS_WANTED" } do
    N["VEHICLE::" .. f] = function(h, on)
        local e = W.ents[h]
        if e then
            e[f] = on
        end
    end
end
N["VEHICLE::IS_VEHICLE_STOLEN"] = function(h)
    local e = W.ents[h]
    return e ~= nil and e.SET_VEHICLE_IS_STOLEN == true
end
N["LOCALIZATION::GET_CURRENT_LANGUAGE"] = function()
    return W.lang_id
end
N["MAP::_BLIP_OVERRIDE_COLOUR"] = function()
    return true
end
-- the ground, line tests, road nodes, model sizes
local function vehicle_box(e: any): { number }
    return { e.x - 1.3, e.y - 3.5, e.z - 0.5, e.x + 1.3, e.y + 3.5, e.z + 2.0 }
end
local function seg_hits_box(a: { number }, b: { number }, box: { number }): boolean
    local t0, t1 = 0, 1
    for k = 1, 3 do
        local d = b[k] - a[k]
        local lo, hi = box[k], box[k + 3]
        if math.abs(d) < 1e-9 then
            if a[k] < lo or a[k] > hi then
                return false
            end
        else
            local u1, u2 = (lo - a[k]) / d, (hi - a[k]) / d
            if u1 > u2 then
                u1, u2 = u2, u1
            end
            t0, t1 = math.max(t0, u1), math.min(t1, u2)
            if t0 > t1 then
                return false
            end
        end
    end
    return true
end
N["MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD"] = function(x, y, z, bz, bn)
    local g = W.ground_z
    for _, w in W.walls do
        if x >= w[1] and x <= w[4] and y >= w[2] and y <= w[5] and w[6] <= z and w[6] > g then
            g = w[6] -- standing on a roof
        end
    end
    buffer.writef32(bz, 0, g)
    buffer.writef32(bn, 8, 1)
    return true
end
local shape_results: { [number]: any } = {}
local next_shape = 1
N["SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE"] = function(x1, y1, z1, x2, y2, z2, flags, ignore)
    W.line_tests += 1
    local a, b = { x1, y1, z1 }, { x2, y2, z2 }
    local hit, ent = false, NO_HANDLE
    for _, w in W.walls do
        if seg_hits_box(a, b, w) then
            hit = true
        end
    end
    if not hit then
        for h, e in W.ents do
            if e.kind == "veh" and h ~= ignore and seg_hits_box(a, b, vehicle_box(e)) then
                hit, ent = true, h
                break
            end
        end
    end
    local id = next_shape
    next_shape += 1
    shape_results[id] = { hit = hit, ent = ent }
    return id
end
N["SHAPETEST::GET_SHAPE_TEST_RESULT"] = function(id, bhit, bpos, bnrm, bent)
    local r = shape_results[id]
    shape_results[id] = nil
    buffer.writei32(bhit, 0, if r.hit then 1 else 0)
    buffer.writestring(bent, 0, r.ent)
    return 2
end
N["PATH::GET_CLOSEST_VEHICLE_NODE_WITH_HEADING"] = function(x, y, z, bp, bh)
    local best, bd = nil, math.huge
    for _, r in W.roads do
        local d = (r[1] - x) ^ 2 + (r[2] - y) ^ 2
        if d < bd then
            best, bd = r, d
        end
    end
    if best == nil then
        return false
    end
    buffer.writef32(bp, 0, best[1])
    buffer.writef32(bp, 4, best[2])
    buffer.writef32(bp, 8, best[3])
    buffer.writef32(bh, 0, best[4])
    return true
end
-- the wallet: CURRENCY_CASH in PATHSET_PLAYER_CURRENCY of the player's inventory
-- 0.3.41 test: the inventory probe asks these for trailers and the vehicle you are in
N["INVENTORY::_INVENTORY_CAN_VEHICLE_HAVE_INVENTORY"] = function(h)
    W.inv_probes = (W.inv_probes or 0) + 1
    return false
end
N["INVENTORY::_INVENTORY_GET_INVENTORY_ID_FROM_VEHICLE"] = function(h)
    return if W.veh_inv then 9 else -1
end
-- 0.3.45 test, 0.3.49 storage: a small inventory tree. Each inventory's item at index 0 is 0x100 + its id;
-- the player (7) carries a bag holder with one bag of 3 goods; a trailer (9) has a 4-bag trunk.
local function default_items()
    return {
        { g = 0x300, inv = 7, parent = 0x107, slot = 0x5E21B84F, hash = 0xADD53A2D },
        { g = 0x301, inv = 7, parent = 0x300, slot = 0x2A0DE6F6, hash = 0x0F8B3AA4 },
        { g = 0x302, inv = 7, parent = 0x301, slot = 0xE2F17C38, hash = 0x2344AD8C, qty = 3 },
        { g = 0x400, inv = 9, parent = 0x109, slot = 0x23C538BE, hash = 0x53511513 },
    }
end
local function items_in(inv, parent, slot)
    W.items = W.items or default_items()
    local p = buffer.readu32(parent, 0)
    local out = {}
    for _, it in W.items do
        if it.inv == inv and it.parent == p and it.slot == slot then
            table.insert(out, it)
        end
    end
    return out
end
N["INVENTORY::_INVENTORY_FIND_GUID_AT_SLOT"] = function(inv, idx, out)
    if idx ~= 0 then
        return false
    end
    buffer.writeu32(out, 0, 0x100 + inv)
    return true
end
N["INVENTORY::_INVENTORY_GET_CHARACTER_ROOT_GUID"] = function(inv, out)
    return false
end
N["INVENTORY::INVENTORY_GET_CHILDREN_IN_SLOT_COUNT"] = function(inv, parent, slot)
    return #items_in(inv, parent, slot)
end
N["INVENTORY::_INVENTORY_GET_CHILDREN_IN_SLOT_ITEM"] = function(inv, parent, slot, i, rec)
    local it = items_in(inv, parent, slot)[i + 1]
    if it == nil then
        return false
    end
    buffer.writeu32(rec, 0, it.g)
    buffer.writeu32(rec, 0x10, it.hash)
    buffer.writeu32(rec, 0x24, slot)
    return true
end
N["INVENTORY::_INVENTORY_GET_ITEM_QUANTITY_WITH_GUID"] = function(inv, guid, b)
    for _, it in W.items or default_items() do
        if it.g == buffer.readu32(guid, 0) then
            return it.qty or 1
        end
    end
    return 0
end
N["INVENTORY::_INVENTORY_TRANSFER_ITEM"] = function(src, dst, guid, qty, where, slot, out)
    W.transfers = (W.transfers or 0) + 1
    local g = buffer.readu32(guid, 0)
    local moved = false
    for _, it in W.items or default_items() do
        if it.g == g and it.inv == src and qty == 1 and buffer.readu32(where, 0x10) == slot then
            it.inv, it.parent, it.slot = dst, buffer.readu32(where, 0), slot
            moved = true
        end
    end
    -- what it holds goes along
    for _, it in W.items or {} do
        if it.parent == g then
            it.inv = dst
        end
    end
    return moved
end
-- 0.3.50: the trunk at a trailer's back: an interaction group with options (each an interaction W.interactions
-- knows, pressed with .done), the door, and the bag object on the player's back
W.groups = {}
W.next_group = 900
N["PLAYER::_REGISTER_INTERACTION_GROUP"] = function(def, x, y, z, ent, ox, oy, oz, a, b, c, d, e)
    W.next_group += 1
    W.groups[W.next_group] = { ent = ent, oy = oy, granted = false }
    return W.next_group
end
N["PLAYER::_ADD_INTERACTION_OPTION"] = function(g, press)
    W.next_group += 1
    W.interactions[W.next_group] = { group = g, press = press, done = false }
    return W.next_group
end
N["PLAYER::_SET_PLAYER_ACTION_PROMPT_LABEL"] = function(o, label)
    if W.interactions[o] then
        W.interactions[o].label = label
    end
end
N["PLAYER::_GRANT_INTERACTION_GROUP"] = function(g)
    if W.groups[g] then
        W.groups[g].granted = true
    end
end
N["PLAYER::_UNREGISTER_INTERACTION_GROUP"] = function(g)
    W.groups[g] = nil
    for id, i in W.interactions do
        if i.group == g then
            W.interactions[id] = nil
        end
    end
end
N["PLAYER::_IS_INTERACTION_GROUP_VALID"] = function(g)
    return W.groups[g] ~= nil
end
W.doors = {}
N["VEHICLE::SET_VEHICLE_DOOR_OPEN"] = function(h, door)
    W.doors[h] = true
end
N["VEHICLE::SET_VEHICLE_DOOR_SHUT"] = function(h, door)
    W.doors[h] = false
end
N["ENTITY::_GET_ENTITY_ATTACHED_AT_SLOT"] = function(ped, slot)
    return if W.bag_obj and W.bag_on and slot == 0x831E3BE5 then W.bag_obj else NO_HANDLE
end
N["ENTITY::DETACH_ENTITY"] = function(h)
    if h == W.bag_obj then
        W.bag_on = false
    end
end
N["INVENTORY::_SET_ITEM_FOR_ENTITY"] = function(inv, e, guid)
    W.item_for = buffer.readu32(guid, 0)
    W.item_for_obj, W.item_for_inv = e, inv
end
N["INVENTORY::INVENTORY_GET_INVENTORY_ITEM"] = function(inv, guid)
    for _, it in W.items or default_items() do
        if it.inv == inv and it.g == buffer.readu32(guid, 0) then
            return true
        end
    end
    return false
end
-- 0.3.52: the game's trunk animation: take (2) hangs a new bag object on the player; stow (3) takes it off
N["ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME"] = function(h, name)
    return if name == 0xB55E9119 then 7 else -1
end
N["VEHICLE::_GET_VEHICLE_DOORWAY_POSITION"] = function(h)
    local e = W.ents[h]
    return e and e.x or 0, e and e.y or 0, e and e.z or 0
end
N["ENTITY::SET_ENTITY_NO_COLLISION_ENTITY"] = function()
    W.walk_through = (W.walk_through or 0) + 1
end
N["ENTITY::_GET_INFO_FOR_ITEM_ON_ENTITY"] = function(e, ib, gb)
    if e == W.item_for_obj and W.item_for then
        buffer.writei32(ib, 0, W.item_for_inv or -1)
        buffer.writeu32(gb, 0, W.item_for)
    end
end
N["ENTITY::_SET_EXTRA_ITEM_FOR_ENTITY"] = function(h, extra)
    W.extra_item = buffer.readu32(extra, 0x28)
end
N["TASK::_TASK_VEHICLE_STORAGE_INTERACTION"] = function(ped, ia)
    local kind = buffer.readu32(ia, 4)
    W.anim_behind = if buffer.readi32(ia, 0x34) == 3 then buffer.readf32(ia, 0x24) else nil
    W.storage_anims = (W.storage_anims or 0) + 1
    if kind == 2 then
        W.bag_obj = new_handle()
        W.ents[W.bag_obj] = { kind = "obj", model = "bag", x = 0, y = 0, z = 0, heading = 0 }
        W.bag_on = true
    elseif kind == 3 and buffer.readstring(ia, 0x44, 16) == W.bag_obj then
        W.bag_on = false
    end
    return true
end
N["ENTITY::_DELETE_CARRIABLE"] = function(hb)
    local h = buffer.readstring(hb, 0, 16)
    W.ents[h] = nil
    if h == W.bag_obj then
        W.bag_obj, W.bag_on = nil, false
    end
end
N["TASK::TASK_CARRIABLE"] = function(e, config, ped, slot)
    if ped == PLAYER and slot == 0x831E3BE5 then
        W.bag_on = e == W.bag_obj
    end
end
-- 0.3.42 test: the trunk storage action on a trailer
N["PLAYER::_REGISTER_ENTITY_INTERACTION"] = function(ent, act)
    W.storage_regs = (W.storage_regs or 0) + 1
    return 70 + W.storage_regs -- 71..: apart from the fake's own interaction ids
end
do
    local unregister = N["PLAYER::_UNREGISTER_STANDALONE_INTERACTION"]
    N["PLAYER::_UNREGISTER_STANDALONE_INTERACTION"] = function(id)
        if id > 70 and id < 500 then -- the fake world's own ids start at 501
            W.storage_unregs = (W.storage_unregs or 0) + 1
        end
        return unregister(id)
    end
end
N["PLAYER::_GET_STORED_INTERACTION_ENTITY"] = function()
    return string.rep("\0", 16)
end
N["PLAYER::_GET_LOCAL_PLAYER_INTERACTION_ACTIVE"] = function(id)
    return false
end
N["INVENTORY::_INVENTORY_GET_INVENTORY_ID_FROM_PED"] = function(ped)
    return if ped == PLAYER then 7 else -1
end
-- 0.4.0: money through VISE (0.5.0): the account (PATHSET_PLAYER_CURRENCY_BANK) is W.cash; an older
-- VISE has no such native
N["VISE::_ADD_CASH"] = function(bucket, delta)
    if not W.cash_plugin then
        error("no native VISE::_ADD_CASH")
    end
    if bucket ~= 0x545AA73A then
        return -1
    end
    if delta ~= 0 then
        W.vise_bookings = (W.vise_bookings or 0) + 1 -- 0.4.2: the app only reads the balance through VISE
    end
    W.cash = math.clamp(W.cash + delta, 0, 999999999)
    return W.cash
end
-- the game's own words for a label: W.game_words[hash] (0.4.0)
N["VISE::_GET_TEXT_LABEL"] = function(label, out, size)
    local w = (W.game_words or {})[label]
    if w == nil or #w + 1 > size then
        return 0
    end
    buffer.writestring(out, 0, w)
    buffer.writeu8(out, #w, 0)
    W.labels_read = (W.labels_read or 0) + 1
    return #w
end
-- a GPS route in a slot (0.4.0); 0.4.3: no waypoint
N["VISE::_START_GPS_ROUTE"] = function(slot, colour, flags, x, y, z, h)
    W.routes = W.routes or {}
    W.routes[slot] = { colour = colour, x = x, y = y, z = z, h = h }
    W.routes_set = (W.routes_set or 0) + 1
    return 1
end
N["PATH::_STOP_ROUTE_IN_GPS_SLOT"] = function(slot)
    if W.routes then
        W.routes[slot] = nil
    end
end
N["HUD::_SET_NEW_WAYPOINT_AT_COORD"] = function()
    W.waypoints_set = (W.waypoints_set or 0) + 1
end
N["PED::GET_PED_MONEY"] = function(h)
    return if h == PLAYER then W.ped_money else 0
end
N["PED::SET_PED_MONEY"] = function(h, v)
    if h == PLAYER and v >= 0 then
        W.ped_money = v
        W.ped_money_sets += 1
    end
end
N["INVENTORY::_INVENTORY_GET_ITEM_QUANTITY_IN_PATHSET"] = function(inv, item, pathset)
    -- the account the app pays from (PATHSET_PLAYER_BANK); the wallet holds other money
    if inv == 7 and item == 0x7C407083 and pathset == 0x545AA73A then
        return W.cash
    end
    if inv == 7 and item == 0x7C407083 and pathset == 0x96F2DE61 then
        return 20000
    end
    return 0
end
-- the side of the road: W.kerb metres to the right of the nearest node (direction -1 only)
N["PATH::GET_POSITION_BY_SIDE_OF_ROAD"] = function(x, y, z, dir, bp)
    if W.kerb == nil or dir ~= -1 then
        return false
    end
    local best, bd = nil, math.huge
    for _, r in W.roads do
        local d = (r[1] - x) ^ 2 + (r[2] - y) ^ 2
        if d < bd then
            best, bd = r, d
        end
    end
    if best == nil then
        return false
    end
    local h = best[4]
    buffer.writef32(bp, 0, best[1] + math.cos(h) * W.kerb)
    buffer.writef32(bp, 4, best[2] + math.sin(h) * W.kerb)
    buffer.writef32(bp, 8, best[3])
    return true
end
N["MISC::GET_MODEL_DIMENSIONS"] = function(model, bmin, bmax)
    buffer.writef32(bmin, 0, -1.2)
    buffer.writef32(bmin, 4, -3.2)
    buffer.writef32(bmin, 8, -0.4)
    buffer.writef32(bmax, 0, 1.2)
    buffer.writef32(bmax, 4, 3.2)
    buffer.writef32(bmax, 8, 1.8)
end
-- hiding a vehicle the game will not delete
N["ENTITY::SET_ENTITY_VISIBLE"] = function(h, on)
    if W.ents[h] then
        W.ents[h].hidden = not on
    end
end
N["ENTITY::SET_ENTITY_COLLISION"] = function() end
N["ENTITY::FREEZE_ENTITY_POSITION"] = function() end
N["ENTITY::SET_ENTITY_COORDS"] = function(h, x, y, z)
    local e = W.ents[h]
    if e then
        e.x, e.y, e.z = x, y, z
    end
end
N["HUD::GET_DEFAULT_SCRIPT_RENDERTARGET_RENDER_ID"] = function()
    return 0
end
N["HUD::SET_TEXT_RENDER_ID"] = function(id)
    W.render_id = id
end
-- the screen and the game's sprite call (VISE's UI kit draws with it)
N["GRAPHICS::GET_ACTUAL_SCREEN_RESOLUTION"] = function(bw, bh)
    buffer.writei32(bw, 0, 1920)
    buffer.writei32(bh, 0, 1080)
end
N["GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD"] = function(x, y, z, bx, by)
    local p = W.ents[PLAYER]
    buffer.writef32(bx, 0, 0.5 + (x - p.x) / 40)
    buffer.writef32(by, 0, 0.5 - (z - p.z) / 10)
    if W.view then
        return W.view(x, y, z)
    end
    return math.abs(x - p.x) < 40 and math.abs(y - p.y) < 200
end
N["MISC::GET_FRAME_COUNT"] = function()
    return W.frame_no
end
N["GRAPHICS::_IS_TEXTURE_IN_DICT"] = function()
    return true
end
N["GRAPHICS::SET_SCRIPT_GFX_DRAW_ORDER"] = function() end
N["GRAPHICS::_DRAW_SCRIPT_SPRITE_WITH_UV"] = function(key, hash, x, y, w, h)
    assert(type(key) == "string" and w > 0 and h > 0, "sprite arguments")
    W.sprites[W.render_id] = (W.sprites[W.render_id] or 0) + 1
end

-- Natives called by hash: the core's table, and the ones VISE's UI kit calls by hash.
local BY_HASH: { [string]: string } = {
    ["0x9F47B86CD5A28148"] = "GRAPHICS::_DRAW_SCRIPT_SPRITE_WITH_UV",
    ["0x42128CC45D5AE796"] = "GRAPHICS::_IS_TEXTURE_IN_DICT",
    ["0xE374C7EB303387C6"] = "GRAPHICS::SET_SCRIPT_GFX_DRAW_ORDER",
    ["0xB7AE79EB148BBA50"] = "GRAPHICS::GET_ACTUAL_SCREEN_RESOLUTION",
    ["0x3374F13934AF2850"] = "GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD",
    ["0x030EFF3E882056A7"] = "MISC::GET_FRAME_COUNT",
    ["0x6A8DA5B50C5DE432"] = "PAD::IS_CONTROL_PRESSED",
    ["0xF863094301664992"] = "PAD::DISABLE_CONTROL_ACTION",
    ["0x6471F11FF69D8A77"] = "PLAYER::PLAYER_PED_ID",
    ["0x6C660BB25792A0F9"] = "ENTITY::GET_ENTITY_COORDS",
    ["0xA44F6468DBED263F"] = "ENTITY::GET_ENTITY_FORWARD_VECTOR",
}
local CORE = (__load_script("scripts\\lib\\vise_trailer_core.luau", setmetatable({}, { __index = _G })))()
do
    for name, hash in CORE.NATIVE_HASH do
        assert(BY_HASH[hash] == nil or BY_HASH[hash] == name, "one name per hash")
        BY_HASH[hash] = name
    end
end

local function native_call(name: string, sig: string, ...: any): ...any
    assert(type(sig) == "string" and string.find(sig, "->", 1, true), "signature for " .. name)
    name = BY_HASH[name] or name
    local f = N[name]
    if f == nil then
        table.insert(W.unknown, name)
        error("unknown native " .. name)
    end
    return f(...)
end

-- ------------------------------------------------------------------ fake VISE, one per script VM

local function make_vise()
    local v: any = { ticks = {}, unloads = {}, logs = {}, huds = {} }
    v.log = function(msg: string)
        table.insert(v.logs, msg)
        if string.find(msg, "inventory probe: trailer #", 1, true) then
            W.inv_logs = (W.inv_logs or 0) + 1
        end
        if string.find(msg, "item ADD53A2D x1", 1, true) then
            W.list_logs = (W.list_logs or 0) + 1
        end
        if VERBOSE then
            print("    log: " .. msg)
        end
    end
    v.joaat = joaat
    v.test_settings = W.settings
    v.test_text = function(s: string)
        table.insert(W.frame, s)
    end
    v.on_tick = function(f)
        table.insert(v.ticks, f)
    end
    v.on_unload = function(f)
        table.insert(v.unloads, f)
    end
    v.native = {
        available = function()
            return true
        end,
        handle_valid = function(h)
            return type(h) == "string" and #h == 16 and h ~= NO_HANDLE
        end,
        call = native_call,
        resolve = function(name)
            return name
        end,
    }
    v.storage = {
        get = function(k)
            return deep_copy(W.disk[k])
        end,
        set = function(k, val)
            W.disk[k] = deep_copy(val)
            return true
        end,
        remove = function(k)
            W.disk[k] = nil
            return true
        end,
    }
    v.input = {
        is_key_down = function(k)
            return W.keys_down ~= nil and W.keys_down[k] == true
        end,
        pad_axis = function(name)
            return if name == "LEFT_Y" then W.stick_y or 0 else 0
        end,
        pad_just_pressed = function(b)
            return W.pad[b] == true
        end,
        pad_is_down = function(b)
            return W.held[b] == true
        end,
        just_pressed = function(k)
            return W.keys[k] == true
        end,
        pad_connected = function()
            return W.pad_connected ~= false
        end,
    }
    -- 0.4.4: VISE's event bus; what the app sends to the plugin vise-trailer-cash goes to W.sent, the
    -- plugin's answers (W.answers) reach the app's listeners on the next tick
    v.events = {
        on = function(name, f)
            W.listeners[name] = W.listeners[name] or {}
            table.insert(W.listeners[name], f)
            return #W.listeners[name]
        end,
        off = function()
            return true
        end,
        emit = function(name, payload)
            if not W.cash_plugin then
                error("no event bus") -- an older VISE
            end
            table.insert(W.sent, { name = name, payload = deep_copy(payload) })
            return 0
        end,
    }
    v.ui = {
        available = function()
            return W.overlay
        end,
        on_hud = function(f)
            table.insert(v.huds, f)
        end,
        viewport_size = function()
            return 1920, 1080
        end,
        measure_text = function(s)
            return #s * 7, 14
        end,
        draw_rect = function() end,
        push_clip_rect = function() end,
        pop_clip_rect = function() end,
        draw_text = function(_x, _y, s)
            assert(type(s) == "string", "text is a string")
            table.insert(W.frame, s)
        end,
    }
    v.gameui = {
        hud = function(kind, first, second, pic, seconds)
            W.huds8 = W.huds8 or {}
            table.insert(W.huds8, { kind = kind, first = first, second = second, seconds = seconds })
            return 9
        end,
        prompt = function(text)
            W.prompts_made = (W.prompts_made or 0) + 1
            W.prompt_text = text
            W.prompt_live = 77
            return 77
        end,
        prompt_pressed = function(id)
            return id == 77 and W.prompt_live == 77 and W.trader_press == true
        end,
        prompt_hide = function(id)
            if id == W.prompt_live then
                W.prompt_live = nil
            end
            return true
        end,
        picture_load = function(path, name)
            if not W.atlas_ok then
                return nil, "no pictures"
            end
            W.pictures = (W.pictures or 0) + 1
            W.picture_paths = W.picture_paths or {}
            W.picture_paths[path] = true
            return string.format("0x%016X", joaat(name))
        end,
        game_atlas = function()
            W.atlas_asked = (W.atlas_asked or 0) + 1
            return nil, "building"
        end,
        available = function()
            return true
        end,
        status = function()
            return "ok"
        end,
        phone = {
            app_add = function()
                W.app_adds += 1
                return 0x4C415001
            end,
            app_remove = function()
                return true
            end,
            screen_rect = function()
                return 0.775, 0.445, 0.175, 0.485
            end,
            is_open = function()
                return W.phone_open
            end,
        },
    }
    -- VISE 0.5.0 (0.4.0): only in the scenario that turns it on (25); everywhere else as on 0.4.0
    local F = W.five
    if F then
        v.gameui.phone.app_poll = function(id)
            local n = F.launches
            F.launches = 0
            return n
        end
        v.gameui.save_get = function(name)
            if name ~= "vise_trailer" then
                return F.gen, nil, "empty"
            end
            return F.gen, F.payload, if F.payload == nil then "empty" else nil
        end
        v.gameui.save_set = function(name, gen, payload)
            if gen ~= F.gen then
                return false, "stale"
            end
            assert(type(payload) == "string" and #payload <= 4096, "a save is a string of at most 4096 bytes")
            F.payload = payload
            F.sets += 1
            return true
        end
        v.gameui.map = {
            style_add = function(name, look)
                F.look = look
                return 0x7A11E401
            end,
            style_remove = function(h)
                F.removed = h
                return true
            end,
        }
    end
    return v
end

local SCRIPT = "scripts\\vise_trailer.luau"

-- Like vise-luau: each script VM has its own globals, and modules it requires see them too.
local LIB_DIRS = { "scripts\\lib\\", "tests\\lib\\" }

local function load_vm()
    W.listeners, W.sent, W.answers = {}, {}, {} -- a fresh script: the old one's listeners are gone
    -- the test world sees only roughly where you look: the out-of-view spot choice is tried in
    -- its own scenario (20d), everywhere else spots are chosen as before
    if W.settings.delivery_out_of_view == nil then
        W.settings.delivery_out_of_view = false
    end
    -- the far places (0.3.24) are tried in 20e; elsewhere the near spots as before
    if W.settings.delivery_far == nil then
        W.settings.delivery_far = false
    end
    -- the game's hint box, which the older scenarios read; the small box has its own (24)
    if W.settings.toasts == nil then
        W.settings.toasts = false
    end
    -- the drawn money notice (0.4.1) has its own check (21); elsewhere the screen as before
    if W.settings.money_notice == nil then
        W.settings.money_notice = "off"
    end
    -- 0.4.2: bookings through the plugin have their own check (money by the game); elsewhere through VISE
    -- the 0.3.41-0.3.43 probes are off in the script; the tests keep them running
    for _, k in { "inventory_probe", "storage_probe", "inventory_list", "plugin_item_dump" } do
        if W.settings[k] == nil then
            W.settings[k] = true
        end
    end
    -- the trader (0.3.27) has her own scenario (23)
    if W.settings.trader == nil then
        W.settings.trader = { enabled = false }
    end
    local v = make_vise()
    local env = setmetatable({ vise = v }, { __index = _G })
    local modules = {}
    env.require = function(name: string)
        if modules[name] == nil then
            local chunk = nil
            for _, dir in LIB_DIRS do
                local ok, c = pcall(__load_script, dir .. name .. ".luau", env)
                if ok then
                    chunk = c
                    break
                end
            end
            assert(chunk, "module not found: " .. name)
            modules[name] = chunk()
        end
        return modules[name]
    end
    local chunk = __load_script(SCRIPT, env)
    chunk()
    return v
end

local vm = load_vm()

local function tick(n: number?, dt: number?)
    for _ = 1, n or 1 do
        -- the game's create queue: vehicles asked for last tick are there now
        for _, p in W.pending do
            W.ents[new_handle()] = p
        end
        W.pending = {}
        -- the plugin's answers of the last tick reach the app now
        local answers = W.answers
        W.answers = {}
        for _, a in answers do
            for _, f in W.listeners[a.name] or {} do
                f(deep_copy(a.payload))
            end
        end
        -- 0.4.4: a stand-in for the plugin vise-trailer-cash 0.5.0: books what the app sent, answers over the bus
        local sent = W.sent
        W.sent = {}
        for _, m in sent do
            local p = m.payload
            if not W.fake_cash_plugin or type(p) ~= "table" then
                continue
            end
            if m.name == "vise-trailer-cash:ask" then
                table.insert(W.answers, { name = "vise-trailer-cash:account", payload = { balance = W.cash, limit = W.limit or -1 } })
            elseif m.name == "vise-trailer-cash:book" then
                W.last_book = p
                local ok, why = true, ""
                if p.delta < 0 and W.cash < -p.delta then
                    ok, why = false, "no_cash"
                elseif p.delta > 0 and W.limit ~= nil and W.cash + p.delta > W.limit then
                    ok, why = false, "full"
                else
                    W.cash = math.clamp(W.cash + p.delta, 0, 999999999)
                    W.game_booked = (W.game_booked or 0) + 1
                    if p.delta < 0 then
                        W.charges += 1
                        W.pay_amount = -p.delta
                    else
                        W.credits = (W.credits or 0) + 1
                        W.pay_credit = true
                    end
                end
                table.insert(W.answers, { name = "vise-trailer-cash:booked",
                    payload = { n = p.n, ok = ok, why = why, balance = W.cash, limit = W.limit or -1 } })
            end
        end
        drive_world(dt or (1 / 30))
        W.frame = {}
        W.sprites = {}
        W.frame_no += 1
        for _, f in vm.ticks do
            f(dt or (1 / 30))
        end
        W.pad = {}
        W.prompt_press = false
        W.trader_press = false
        W.keys = {}
    end
end

local function seconds(s: number)
    tick(math.ceil(s * 30))
end

local ACCEPT = joaat("INPUT_GAME_MENU_ACCEPT")
local DOWN = joaat("INPUT_GAME_MENU_DOWN")
local CANCEL = joaat("INPUT_GAME_MENU_CANCEL")

-- one press: down for a tick, then up for a few
local function press(action: number)
    W.down[action] = true
    tick()
    W.down[action] = false
    tick(3)
end

local function last_hint(): string
    return W.hints[#W.hints] or ""
end

local function saved(): { any }
    local s = W.disk.save
    return if s then s.trailers else {}
end

local function only_vehicle(hash: string): (string?, any)
    local list = vehicles_of(hash)
    if #list ~= 1 then
        return nil, nil
    end
    return list[1], W.ents[list[1]]
end

local BOAT = "0xC6046E50D9AAB079" -- catalog row 3

-- ------------------------------------------------------------------ the run

-- 1. nothing happens before the phone is out
tick(2)
check(W.app_adds == 0, "no icon before the phone opens")

local function pad(name: string)
    W.pad[name] = true
    tick()
    tick(2)
end

-- the texts of the last frame drawn
local function shown(s: string): boolean
    for _, t in W.frame do
        if t == s then
            return true
        end
    end
    return false
end

local function shown_part(s: string): boolean
    for _, t in W.frame do
        if string.find(t, s, 1, true) then
            return true
        end
    end
    return false
end

local function prompt(): any
    for _, p in W.prompts do
        return p
    end
    return nil
end

local function phone(open: boolean)
    W.phone_open = open
    tick(2)
end

local GREET = joaat("INTERACT_GREET")

local function blip_on(h: string?): boolean
    for _, on in W.blips do
        if on == h then
            return true
        end
    end
    return false
end

local function count(t: { [any]: any }): number
    local n = 0
    for _ in t do
        n += 1
    end
    return n
end

local function our_rt(): number?
    for id in W.rts do
        return id
    end
    return nil
end

local SMALL = "0x7D26ACDBD3BCB481" -- catalog row 1

-- 2. opening the phone: no message, the game's prompt "Trailer" beside the phone's
phone(true)
check(#W.hints == 0, "no hint when the phone opens")
local p = prompt()
check(p ~= nil and p.done and p.text == "Trailer Hoes", "phone prompt 'Trailer Hoes' made")
check(W.labels[GREET] == nil, "the borrowed label is given back")
check(W.app_adds == 1 and W.picture_paths and W.picture_paths["lib/vise_trailer_icon.png"], "phone icon added once, with our picture")
phone(false)
check(prompt() == nil, "the prompt goes with the phone")
phone(true)
phone(false)
check(W.app_adds == 1, "the icon is not added again")

-- 3. RB without the phone does nothing; with the phone it opens the app in the phone's own display
pad("RB")
check(#W.frame == 0 and not W.menu_open, "RB without the phone opens nothing")
phone(true)
W.pad.RB = true
tick()
local rt = our_rt()
check(rt ~= nil and W.rt_on[PHONE] == 3, "drawn into our render target first; the phone keeps its own picture meanwhile")
tick(3)
check(rt ~= nil and W.rt_on[PHONE] == rt, "then our render target is on the phone")
check((W.sprites[rt or -1] or 0) > 20 and (W.sprites[0] or 0) == 0, "the app is drawn into it, nothing on the screen")
check(W.render_id == 0, "the render id is given back after drawing")
check(shown("Trailer Hoes") and shown("Trailer kaufen") and shown("11 Modelle") and shown("Meine Trailer") and shown("0"),
    "the app's main page is drawn")
check(prompt() == nil, "no prompt while the app is open")
check(not W.menu_open, "no list menu")
local blocked = W.blocked
tick()
check(W.blocked > blocked, "the phone's buttons are held while the app is open")

-- 4. buy the boat trailer (third row of the shop) on foot, facing north
pad("A")
check(shown("Trailer kaufen") and shown("Bootsanhänger") and shown("$35.000") and shown_part("0/10"), "shop page drawn")
pad("DPAD_DOWN")
pad("DPAD_DOWN")
local hints_before_buy = #W.hints
pad("A")
check(W.cash == 500000 - 35000 and W.charges == 1 and W.pay_amount == 35000, "0.4.2: the game (the plugin) took the price from the account")
check(#saved() == 1 and saved()[1].hash == BOAT and W.disk.pay == nil, "paid: the purchase is saved, no request for a plugin")
check(shown("Bootsanhänger wird geliefert.") and shown_part("1/10"), "the app says it's on its way")
check(#W.hints == hints_before_buy, "no hint box while the app is open")
phone(false)
check(#W.frame == 0, "putting the phone away closes the app")
check(W.rt_on[PHONE] == 3 and count(W.rts) == 0, "the phone gets its own display back, ours is let go")

seconds(3)
local h1, boat = only_vehicle(BOAT)
check(h1 ~= nil, "one boat trailer in the world")
if boat then
    check(boat.mission == true, "it is a mission entity")
    check(math.abs(boat.x - 106) < 0.01 and math.abs(boat.y - 103) < 0.01 and math.abs(boat.z - 10.5) < 0.01,
        "delivered beside the player")
end
check(string.find(last_hint(), "ist da", 1, true) == nil, "no note on screen about the delivery (off since 0.3.21)")
check(blip_on(h1) and count(W.blips) == 1, "a map blip on it")
check(count(W.blip_at) == 0, "bound to the trailer (as the game binds a parked vehicle's blip), not moved along by us")
tick()
check((W.sprites[0] or 0) == 0, "no drawn marker of ours by default (the game's blip marker is the one)")
do
    local parked = false
    for id in W.blips do
        parked = parked or blip_style_of[id] == 0xD5287ECC
    end
    check(parked, "the blip has the game's parked vehicle style (no focus ring, no Destination)")
    local ringed = false
    for _, mods in W.blip_mods do
        ringed = ringed or mods[0xB9DC88A0] == true
    end
    check(not ringed, "no focus ring on a new blip")
end
local function near_mod(): boolean
    for _, mods in W.blip_mods do
        if mods[0x77E9016B] == true then
            return true
        end
    end
    return false
end
check(not near_mod(), "no range modifier: the parked vehicle style alone shows the marker (about 25 m, as in 0.3.11)")

-- 5. towing it away: the new position is saved
if boat then
    boat.x += 60
    boat.heading = 1.0
end
seconds(13)
check(not near_mod(), "60 m away: still no modifier put on or off by us")
check(math.abs((saved()[1] or {}).x - 166) < 0.01 and math.abs((saved()[1] or {}).heading - 1.0) < 0.01,
    "moved position saved")
tick()

-- 6. far away it leaves the world, the save keeps it
W.ents[PLAYER].x = 3000
seconds(2)
check(#vehicles_of(BOAT) == 0, "taken out when far away")
check(#saved() == 1, "still owned")
check(count(W.blips) == 0, "its blip goes with it")

-- 7. back near it: in the world again at its saved spot
W.ents[PLAYER].x = 150
seconds(3)
local h2, boat2 = only_vehicle(BOAT)
check(h2 ~= nil and h2 ~= h1, "back in the world")
check(boat2 ~= nil and math.abs(boat2.x - 166) < 0.01 and boat2.mission == true, "at its saved spot")
check(blip_on(h2), "blip again")

-- 8. a load screen that clears the world: it comes back once, no copies
W.ped_present = false
for h, e in W.ents do
    if e.kind == "veh" then
        W.ents[h] = nil
    end
end
W.blips = {}
seconds(4)
W.ped_present = true
seconds(3)
check(#vehicles_of(BOAT) == 1, "one trailer after a load screen")

-- 8b. a save load where the game keeps the trailer, as a plain vehicle under a new handle
-- (what happened in game): it is taken over by its spot, not doubled
W.ped_present = false
for h, e in W.ents do
    if e.kind == "veh" then
        W.ents[h] = nil
        e.mission = false
        W.ents[new_handle()] = e
    end
end
W.blips = {}
seconds(4)
W.ped_present = true
seconds(3)
local kept = vehicles_of(BOAT)
check(#kept == 1, "the kept trailer is taken over, no copy")
check(kept[1] ~= nil and W.ents[kept[1]].mission == true and blip_on(kept[1]), "and made ours again, with a blip")

-- 9. a script reload while the trailer is in the world: taken over, not copied
phone(true)
check(prompt() ~= nil, "prompt up before the reload")
for _, f in vm.unloads do
    f("reload")
end
check(prompt() == nil, "a reload removes the prompt")
check(count(W.blips) == 0, "a reload removes the blips")
phone(false)
local hints_before = #W.hints
vm = load_vm()
seconds(3)
check(#vehicles_of(BOAT) == 1, "taken over after a reload, no copy")
check(#W.hints == hints_before, "taking over is silent")
check(count(W.blips) == 1, "one blip after the reload")

-- 10. "Zu mir liefern" (opened with the prompt's own press this time)
W.ents[PLAYER].x, W.ents[PLAYER].y = 500, 500
seconds(1)
phone(true)
W.prompt_press = true
tick()
tick(2)
check(shown("Trailer kaufen"), "the prompt's press opens the app")
pad("DPAD_DOWN")
pad("A")
check(shown("Meine Trailer") and shown("Bootsanhänger #1") and shown("519 m"), "owned page with distance")
pad("A")
check(shown("Bootsanhänger #1") and shown_part("entfernt") and shown("Zu mir liefern"), "trailer page")
pad("A")
check(shown("Bootsanhänger wird geliefert."), "delivery said in the app")
phone(false)
seconds(3)
local _, boat3 = only_vehicle(BOAT)
check(boat3 ~= nil and math.abs(boat3.x - 506) < 0.01 and math.abs(boat3.y - 503) < 0.01, "delivered to the player")
check(math.abs((saved()[1] or {}).x - 506) < 0.01, "new spot saved")
-- 0.4.3: standing next to it, it is not delivered again
phone(true)
pad("RB")
pad("DPAD_DOWN")
pad("A") -- owned
pad("A") -- the trailer
pad("A") -- "Zu mir liefern"
check(shown_part("steht nur") and shown_part("mindestens 100 m"), "0.4.3: too near: the app says how far away you must be")
phone(false)
seconds(3)
local _, boat3b = only_vehicle(BOAT)
check(boat3b ~= nil and math.abs(boat3b.x - 506) < 0.01 and #vehicles_of(BOAT) == 1, "and the trailer stays where it is")

-- 11. sell it: the question defaults to no, B keeps it
phone(true)
pad("RB")
pad("DPAD_DOWN")
pad("A") -- owned
pad("A") -- the trailer
pad("DPAD_DOWN") -- 0.4.0: past "Auf GPS markieren"
pad("DPAD_DOWN")
pad("A") -- "Verkaufen"
check(shown("Verkaufen?") and shown("Nein, behalten"), "sell asks first")
pad("B")
check(shown("Zu mir liefern") and #saved() == 1, "B on the question keeps it")
pad("DPAD_DOWN")
pad("DPAD_DOWN")
pad("A")
pad("DPAD_DOWN")
check(shown("Ja, für $28.000 verkaufen"), "the question says what selling pays back: 80 % of $35.000")
local cash_before_sale = W.cash
pad("A") -- "Ja, für $28.000 verkaufen"
seconds(1)
check(W.cash == cash_before_sale + 28000 and W.pay_credit and W.disk.pay == nil, "0.4.2: the game (the plugin) put $28.000 back onto the account")
check(#vehicles_of(BOAT) == 0, "sold trailer leaves the world")
check(#saved() == 0 and count(W.blips) == 0, "sold trailer leaves the save and the map")
check(shown("Trailer kaufen") and shown("Bootsanhänger verkauft, $28.000 aufs Konto."), "back on the main page after selling")

-- 12. B goes back page by page and closes the app; the phone stays out
pad("A") -- shop
pad("B")
check(shown("Trailer kaufen") and shown("11 Modelle"), "B: back to the main page")
W.held.B = true
pad("B")
check(#W.frame == 0 and W.rt_on[PHONE] == 3, "B on the main page closes the app")
blocked = W.blocked
tick()
check(W.blocked > blocked, "the closing B is kept from the phone while it is held")
W.held.B = nil
tick(2)
check(prompt() ~= nil, "the prompt is back")

-- 13. in a vehicle the delivery goes behind it; a trailer of the same model that isn't ours
-- stands nearby, and the item-set lookup refuses: the new one is still the one found
local car = new_handle()
W.ents[car] = { kind = "veh", x = 0, y = 0, z = 10, heading = 0, model = "0x00000000000000CC" }
local stranger = new_handle()
W.ents[stranger] = { kind = "veh", x = 3.4, y = -14, z = 10.5, heading = 0, model = SMALL }
W.player_vehicle = car
W.ents[PLAYER].x, W.ents[PLAYER].y = 0, 0
W.itemset_broken = true
seconds(1)
pad("RB")
pad("A") -- shop
pad("A") -- first entry
phone(false)
seconds(3)
local small = vehicles_of(SMALL)
local mine = nil
for _, h in small do
    if h ~= stranger then
        mine = h
    end
end
check(#small == 2 and mine ~= nil and math.abs(W.ents[mine].y + 14) < 0.01, "delivered behind the vehicle")
check(mine ~= nil and blip_on(mine) and not blip_on(stranger), "the new one is ours, not the stranger")
W.player_vehicle = nil

-- 14. selling one we hold no handle for (the game kept it unseen): found at its spot
for id, h in W.blips do
    W.blips[id] = nil
end
for _, f in vm.unloads do
    f("reload")
end
W.itemset_broken = false
local saved_small = saved()[1]
W.ents[mine or ""] = nil
local unseen = new_handle()
W.ents[unseen] = { kind = "veh", x = saved_small.x + 1, y = saved_small.y, z = saved_small.z, heading = 0, model = SMALL }
vm = load_vm()
-- sell before the world step takes it over
phone(true)
pad("RB")
pad("DPAD_DOWN")
pad("A") -- owned
pad("A") -- the trailer
pad("DPAD_DOWN") -- 0.4.0: past "Route dorthin"
pad("DPAD_DOWN")
pad("A") -- "Verkaufen"
pad("DPAD_DOWN")
pad("A") -- yes
seconds(1)
tick(2)
check(W.ents[unseen] == nil and W.ents[stranger] ~= nil and #saved() == 0, "the unseen trailer is found and removed")
pad("B")
phone(false)

-- 15. the phone not in the hand: the app is drawn over the phone on the screen
W.phone_in_hand = false
phone(true)
pad("RB")
check(shown("Trailer kaufen") and (W.sprites[0] or 0) > 20 and our_rt() == nil, "drawn on the screen instead")
pad("B")
phone(false)
W.phone_in_hand = true

-- 16. nothing to draw with (no pictures, no overlay): the game's list menu
for _, f in vm.unloads do
    f("reload")
end
W.atlas_ok = false
W.overlay = false
vm = load_vm()
tick(2)
phone(true)
pad("RB")
check(W.menu_open and W.menu_rows[1] == "Trailer kaufen" and W.menu_rows[2] == "Meine Trailer (0)",
    "list menu when nothing can be drawn")
press(ACCEPT)
check(W.menu_open and string.find(W.menu_rows[3] or "", "Bootsanhänger  $35.000", 1, true) ~= nil, "shop as a list")
press(CANCEL)
check(not W.menu_open, "B closes the list")
tick(2)
check(prompt() ~= nil, "the prompt is back after the list")
phone(false)

check((W.inv_probes or 0) > 0 and (W.inv_logs or 0) > 0, "0.3.41: the inventory probe asks the game about the trailers and logs it")
check((W.list_logs or 0) > 0, "0.3.45: the inventory list logs the items it reads")
check((W.storage_regs or 0) > 0 and (W.storage_unregs or 0) > 0,
    "0.3.42: the storage action is handed to a trailer and taken off again when it goes")
check(#W.unknown == 0, "every native the script calls is one the fakes know: " .. table.concat(W.unknown, ", "))
for _, l in vm.logs do
    if string.find(l, "could not", 1, true) or string.find(l, "failed", 1, true) then
        check(false, "no failure in the log: " .. l)
    end
end

-- 17. deliveries look for a free place: not in a wall, not under a roof, on the road if near
for _, f in vm.unloads do
    f("reload")
end
W.atlas_ok = true
W.overlay = true
W.entity_blips = false -- as in game: no blip on the vehicle itself
-- our own drawn marker (off by default); a blip that is not bound to the trailer, moved along
-- by us, and hidden far away with the waypoint modifier
W.settings = { marker = true, blip_attach = false, far_blip = "modifier", splash_seconds = 0, delivery_by = "spawn", app_display = "phone" }
vm = load_vm()
W.ents[PLAYER].x, W.ents[PLAYER].y, W.ents[PLAYER].z, W.ents[PLAYER].heading = 200, 200, 10, 0
W.walls = { { 203, 199, 9, 209, 207, 14 } } -- a house where the first spot (right of you) would be
tick(2)
phone(true)
pad("RB")
tick(3)
pad("A") -- shop
pad("A") -- the small trailer
phone(false)
seconds(3)
local placed = vehicles_of(SMALL)
local p1 = placed[1] and W.ents[placed[1]]
check(#placed == 2 and p1 ~= nil, "delivered once")
for _, h in placed do
    if h ~= stranger then
        p1 = W.ents[h]
    end
end
check(p1 ~= nil and math.abs(p1.x - 194) < 0.01 and math.abs(p1.y - 203) < 0.01, "not in the house: on your left instead")
check(p1 ~= nil and math.abs(p1.z - 10.5) < 0.01, "on the ground")

-- a position blip, moved along with the trailer
local bid, bat = nil, nil
for id, at in W.blip_at do
    bid, bat = id, at
end
check(bat ~= nil and math.abs(bat[1] - 194) < 0.01, "a map blip at the trailer (placed at its position)")
if p1 then
    p1.x += 30
end
tick()
check(bid ~= nil and W.blip_at[bid] ~= nil and math.abs(W.blip_at[bid][1] - 224) < 0.01, "the blip moves with it on the next tick")
check(p1 ~= nil and p1.SET_VEHICLE_HAS_BEEN_OWNED_BY_PLAYER == true and p1.SET_VEHICLE_IS_STOLEN == false
    and p1.SET_VEHICLE_INFLUENCES_WANTED_LEVEL == false, "the trailer counts as yours, not stolen")
if p1 then
    p1.SET_VEHICLE_IS_STOLEN = true -- the game marks it stolen when it is hitched
end
tick(10)
check(p1 ~= nil and p1.SET_VEHICLE_IS_STOLEN == false, "set back to yours within a moment")

-- far away, the world marker is hidden (the map blip stays); near again, it shows
if p1 then
    p1.x += 150
end
tick(10)
local function far_mod(): boolean
    return bid ~= nil and W.blip_mods[bid] ~= nil and W.blip_mods[bid][0x17A664B2] == true
end
check(far_mod() and bid ~= nil and W.blip_at[bid] ~= nil, "far: world marker hidden, map blip kept")
if p1 then
    p1.x -= 150
end
tick(10)
check(not far_mod(), "near again: world marker shown")

-- the marker: shown near, faded out far away
W.ents[PLAYER].x = 224 - 20
tick(2)
check((W.sprites[0] or 0) > 0, "marker shown at 20 m")
W.ents[PLAYER].x, W.ents[PLAYER].y = 224 - 1.5, 203
tick(2)
check((W.sprites[0] or 0) == 0, "no marker right next to it")
W.ents[PLAYER].x, W.ents[PLAYER].y = 224 - 100, 200
tick(2)
check((W.sprites[0] or 0) == 0, "no marker at 100 m")
W.ents[PLAYER].x = 200

-- under a roof everywhere (a garage): no delivery, nothing bought, a message
W.walls = { { 150, 150, 12, 250, 250, 13 } }
local owned_before = #saved()
phone(true)
pad("RB")
tick(3)
pad("A")
pad("A")
check(#saved() == owned_before, "nothing bought without a free place")
check(shown_part("kein freier Platz"), "the app says there is no free place")
pad("B")
pad("B")
phone(false)

-- a road near you: the delivery goes onto it, beside the lane's middle, along the road
W.walls = {}
W.roads = { { 215, 200, 10, 0 } }
phone(true)
pad("RB")
tick(3)
pad("A")
pad("DPAD_DOWN")
pad("A") -- the motorbike trailer
phone(false)
seconds(3)
local bike = vehicles_of("0xDDAEB6DEB3F0CBDA")
local b1 = bike[1] and W.ents[bike[1]]
local b1h = bike[1] -- its handle (0.4.1)
check(#bike == 1 and b1 ~= nil and math.abs(b1.x - 217.5) < 0.01 and math.abs(b1.y - 200) < 0.01, "on the road")
W.roads = {}

-- selling one the game will not delete: hidden and moved away; a blip the game keeps at first
-- goes on a later step
if b1 then
    b1.keep = true
end
W.blip_owner_ok = false
local blips_before = count(W.blips)
-- the game's own blip on it as well (0.4.1: in game one went under the map with the kept trailer)
local extra_blip = W.next_blip
if b1h then
    W.next_blip += 1
    W.blips[extra_blip] = b1h
end
blips_before = count(W.blips)
phone(true)
pad("RB")
tick(3)
pad("DPAD_DOWN")
pad("A") -- owned
local n_owned = #saved()
-- the nearest is first: the bike trailer at 17.5 m
pad("A")
pad("DPAD_DOWN") -- 0.4.0: past "Route dorthin"
pad("DPAD_DOWN")
pad("A") -- "Verkaufen"
pad("DPAD_DOWN")
pad("A") -- yes
seconds(1)
check(#saved() == n_owned - 1, "sold")
check(count(W.blips) == blips_before, "the game keeps the blip at first")
W.blip_owner_ok = true
seconds(1)
check(count(W.blips) == blips_before - 2, "and it goes on a later step (with the other blip on it)")
seconds(6)
check(b1 ~= nil and b1.hidden == true and b1.z < -100, "the kept trailer is hidden and moved under the map")
do
    local still = false
    for _, on in W.blips do
        still = still or (b1h ~= nil and on == b1h)
    end
    check(b1h ~= nil and not still, "0.4.1: no blip goes under the map with the kept trailer")
    check(b1h ~= nil and W.let_go[b1h] == true, "0.4.1: and it is left to the game to clear (no pile of mission vehicles)")
end
pad("B")
phone(false)

-- 18. the app's words follow the game's language, also when it is changed while playing
phone(true)
pad("RB")
tick(3)
check(shown("Trailer kaufen"), "German while the game is German")
W.lang_id = 140877528 -- "en"
seconds(6)
check(shown("Buy a trailer") and shown("My trailers"), "English after the game switched to English")
pad("B")
phone(false)
phone(true)
local pe = prompt()
check(pe ~= nil and pe.text == "Trailer Hoes", "the prompt in English too")
phone(false)
W.lang_id = 0x64CB58DA


-- 19. the start screen: shown first, buttons other than B wait, then the main page
for _, f in vm.unloads do
    f("reload")
end
W.settings = { splash_seconds = 1.5, delivery_by = "spawn", app_display = "phone" }
vm = load_vm()
tick(2)
phone(true)
pad("RB")
tick(3)
check(shown("splash picture") and not shown("Trailer kaufen"), "the app opens on its start screen, the picture (since 0.3.26)")
check(W.picture_paths ~= nil and W.picture_paths["lib/vise_trailer_splash.png"] ~= nil, "the start screen picture is loaded")
pad("A")
tick()
check(shown("splash picture"), "A does nothing on the start screen")
seconds(2)
check(shown("Trailer kaufen") and not shown("splash picture"), "then the main page")
check(W.picture_paths["lib/vise_trailer_bg.png"] ~= nil, "0.3.65: the pages lie on the darkened neon pattern")
pad("B")
phone(false)


-- 19b. the default since 0.3.19: into the phone's display, and the game's font atlas is never asked for
for _, f in vm.unloads do
    f("reload")
end
W.settings = { splash_seconds = 1.5, delivery_by = "spawn" }
vm = load_vm()
local rt_before = W.next_rt
W.atlas_asked = 0
tick(2)
phone(true)
pad("RB")
tick(3)
check(shown("splash picture"), "default display: the start screen is drawn")
seconds(2)
check(shown("Trailer kaufen"), "default display: then the main page")
check(W.next_rt > rt_before, "default display: drawn into a render target on the phone")
check(W.atlas_asked == 0, "the game's font atlas is not asked for (its build crashed the game)")
pad("B")
phone(false)
tick(2)
-- 20. a new trailer with the pickup: the trailer appears at once on the spot, a Bison with its
-- tow hitch and a woman at the wheel appears beside it and drives off slowly (never hitched),
-- and is gone once far away and out of view; no note on screen
local TRUCK = "0x0BC314DB3E5FF14F"
local MAN, WOMAN = "0x00000000000000E1", "0x00000000000000F1"
local HITCH = 0x613FFC10
local function courier(extra: any?): any
    local c = { truck = TRUCK, drivers = { MAN, WOMAN }, wander_flags = 0x00104083,
        hitch_parts = {}, side_gap = 1.2, road_radius = 60, leave_speed = 8, gone_distance = 90,
        leave_seconds = 90 }
    for k, v in extra or {} do
        c[k] = v
    end
    return c
end
local function driver_of(truck_h: string?): any
    for _, e in W.ents do
        if e.kind == "ped" and truck_h and e.in_veh == truck_h then
            return e
        end
    end
    return nil
end
local function any_man(): boolean
    for _, e in W.ents do
        if e.kind == "ped" and e.male then
            return true
        end
    end
    return false
end
local function buy_small()
    phone(true)
    pad("RB")
    tick(3)
    pad("A") -- shop
    pad("A") -- the small trailer
    phone(false)
end
local function new_of(model: string, known: { [string]: boolean }): { string }
    local out = {}
    for _, h in vehicles_of(model) do
        if not known[h] then
            table.insert(out, h)
        end
    end
    return out
end
local function known_of(model: string): { [string]: boolean }
    local k = {}
    for _, h in vehicles_of(model) do
        k[h] = true
    end
    return k
end

for _, f in vm.unloads do
    f("reload")
end
W.male_models[MAN] = true
W.settings = { splash_seconds = 0, delivery_by = "pickup", courier = courier() }
vm = load_vm()
W.ents[PLAYER].x, W.ents[PLAYER].y, W.ents[PLAYER].z, W.ents[PLAYER].heading = 500, 500, 10, 0
W.walls = {}
W.roads = { { 520, 545, 10, 0 } } -- a road 49 m off: too far for the trailer, near enough for the pickup
tick(2)
local smalls0, trucks0 = known_of(SMALL), known_of(TRUCK)
local walk0 = W.walk_ins
local hints_before = #W.hints
buy_small()
seconds(1)
local smalls = new_of(SMALL, smalls0)
local tr = smalls[1] and W.ents[smalls[1]]
check(#smalls == 1 and tr ~= nil and math.abs(tr.x - 506) < 1.5 and math.abs(tr.y - 503) < 1.5,
    "the trailer is there at once, on the spot beside you")
seconds(3)
local trucks = new_of(TRUCK, trucks0)
local th = trucks[1]
local truck = th and W.ents[th]
check(#trucks == 1 and truck ~= nil, "a pickup comes with it")
check(truck ~= nil and math.abs(truck.y - 545) < 1.5,
    "on the road node nearest the trailer, in its right-hand lane")
check(truck ~= nil and truck.trailer == nil, "it never pulls the trailer")
local drv = driver_of(th)
check(drv ~= nil and drv.model == WOMAN and not drv.male, "a woman drives it")
check(drv ~= nil and not drv.hidden, "she can be seen")
check(W.walk_ins == walk0, "she sits in at once, no walking in")
check(not any_man(), "a man the game made for the other model was sent away")
check(truck ~= nil and truck.wander == true and truck.drive_speed == 8, "and it drives off slowly")
check(#W.hints == hints_before, "no note on screen about the delivery")
check(smalls[1] ~= nil and blip_on(smalls[1]), "the trailer has its blip")
check(tr ~= nil and math.abs(tr.x - 506) < 1.5, "the trailer stays where it was put")
seconds(16)
check(W.ents[th or ""] == nil and driver_of(th) == nil, "far away and out of view: pickup and driver are gone")

-- 20b. a tow hitch part set in courier.hitch_parts is fitted; no road near: the pickup goes
-- beside the trailer; the game does not seat her: she walks in
for _, f in vm.unloads do
    f("reload")
end
W.settings = { splash_seconds = 0, delivery_by = "pickup", courier = courier({ drivers = { WOMAN }, hitch_parts = { HITCH } }) }
vm = load_vm()
W.ents[PLAYER].x, W.ents[PLAYER].y = 800, 800
W.roads = {}
W.seat_refused = true
tick(2)
trucks0, smalls0 = known_of(TRUCK), known_of(SMALL)
buy_small()
seconds(7)
local t2 = new_of(TRUCK, trucks0)[1]
local s2 = new_of(SMALL, smalls0)[1]
check(t2 ~= nil and (W.ents[t2].parts or {})[HITCH] == true, "the tow hitch part is fitted")
check(t2 ~= nil and s2 ~= nil and math.abs(W.ents[t2].y - W.ents[s2].y) < 1, "no road near: beside the trailer")
check(t2 ~= nil and driver_of(t2) ~= nil and W.ents[t2].wander == true, "not seated by the game: she walks in, and off she drives")
W.seat_refused = false

-- 20c. "spawn": the trailer alone, no pickup
for _, f in vm.unloads do
    f("reload")
end
W.settings = { splash_seconds = 0, delivery_by = "spawn", courier = courier() }
vm = load_vm()
W.ents[PLAYER].x, W.ents[PLAYER].y = 1100, 1100
tick(2)
trucks0, smalls0 = known_of(TRUCK), known_of(SMALL)
buy_small()
seconds(6)
check(#new_of(SMALL, smalls0) == 1 and #new_of(TRUCK, trucks0) == 0, "delivery_by spawn: the trailer and no pickup")

-- 20d. the spot: out of view when there is one (here: you look north, behind you is south)
for _, f in vm.unloads do
    f("reload")
end
W.settings = { splash_seconds = 0, delivery_by = "spawn", delivery_out_of_view = true }
vm = load_vm()
W.ents[PLAYER].x, W.ents[PLAYER].y = 1400, 1400
W.view = function(x: number, y: number): boolean
    return y > W.ents[PLAYER].y - 1
end
tick(2)
smalls0 = known_of(SMALL)
buy_small()
seconds(3)
local s4 = new_of(SMALL, smalls0)[1]
check(s4 ~= nil and W.ents[s4].y < 1400, "the trailer goes where you are not looking")
W.view = nil

-- 20e. farther off (0.3.24): the side of a road 30 m ahead first, never in its lane; no road:
-- open ground 18-50 m off that you can see; nothing free that far: beside you as before
local function far_load(px: number, py: number)
    for _, f in vm.unloads do
        f("reload")
    end
    W.settings = { splash_seconds = 0, delivery_by = "spawn", delivery_far = true }
    vm = load_vm()
    W.ents[PLAYER].x, W.ents[PLAYER].y, W.ents[PLAYER].heading = px, py, 0
    tick(2)
end
local function far_buy(): any
    local k = known_of(SMALL)
    buy_small()
    seconds(3)
    local h = new_of(SMALL, k)[1]
    return h and W.ents[h]
end
W.walls = {}
W.roads = { { 2000, 2030, 10, 0 } }
W.kerb = 6
far_load(2000, 2000)
local f1 = far_buy()
local d1 = if f1 then math.sqrt((f1.x - 2000) ^ 2 + (f1.y - 2000) ^ 2) else 0
check(f1 ~= nil and d1 >= 18 and d1 <= 50 and not (math.abs(f1.x - 2002.5) < 0.01 and math.abs(f1.y - 2030) < 0.01),
    "far: 18-50 m off, at the side of the road or on open ground, not in the lane")
W.kerb = nil
W.roads = {}
far_load(2400, 2000)
local f2 = far_buy()
local d2 = if f2 then math.sqrt((f2.x - 2400) ^ 2 + (f2.y - 2000) ^ 2) else 0
check(f2 ~= nil and d2 >= 18 and d2 <= 50, "far: no road, open ground 18-50 m off")
-- 20f. a car park (0.3.33): beside a parked car first, its way round; a car only waiting is no marker.
-- 0.3.44: a row of three parked cars side by side (one alone is a driveway, no car park)
local parked_car, waiting_car = new_handle(), new_handle()
W.ents[parked_car] = { kind = "veh", x = 2800, y = 1970, z = 10, heading = 0.5, model = "0x00000000000000CD", parked = true }
for _, side in { 3, -3 } do
    W.ents[new_handle()] = { kind = "veh", x = 2800 + side * math.cos(0.5), y = 1970 + side * math.sin(0.5), z = 10,
        heading = 0.5, model = "0x00000000000000CD", parked = true }
end
W.ents[waiting_car] = { kind = "veh", x = 2780, y = 1985, z = 10, heading = 1.2, model = "0x00000000000000CE",
    parked = false }
far_load(2800, 2000)
local f3 = far_buy()
local dp = 99
if f3 then
    for _, side in { 0, 3, -3 } do
        dp = math.min(dp, math.sqrt((f3.x - 2800 - side * math.cos(0.5)) ^ 2 + (f3.y - 1970 - side * math.sin(0.5)) ^ 2))
    end
end
check(f3 ~= nil and dp >= 2.9 and dp <= 6.6 and math.abs(f3.heading - 0.5) < 0.01,
    "car park: the trailer in a free place beside the parked car, the way it stands")
W.ents[parked_car], W.ents[waiting_car] = nil, nil
W.disk.save = nil -- one more trailer than the later scenarios have room for (MAX_OWNED)
local function roof(px: number, py: number): { any }
    return { { px - 80, py + 12, 14, px + 80, py + 80, 15 }, { px - 80, py - 80, 14, px + 80, py - 12, 15 },
        { px + 12, py - 12, 14, px + 80, py + 12, 15 }, { px - 80, py - 12, 14, px - 12, py + 12, 15 } }
end
W.walls = roof(2800, 2000)
far_load(2800, 2000)
local f3 = far_buy()
check(f3 ~= nil and math.abs(f3.x - 2806) < 0.01 and math.abs(f3.y - 2003) < 0.01, "far: all roofed over, beside you as before")
W.walls = {}

-- 21. paying (0.3.25): too little cash: nothing asked, nothing bought; the plugin missing:
-- nothing bought after the wait, the wallet untouched; charge_money off: free as before
local function pay_load(extra: any?)
    for _, f in vm.unloads do
        f("reload")
    end
    W.settings = { splash_seconds = 0, delivery_by = "spawn", storage_spaces = { trailersmall = 2 } }
    for k, v in extra or {} do
        W.settings[k] = v
    end
    vm = load_vm()
    W.ents[PLAYER].x, W.ents[PLAYER].y, W.ents[PLAYER].heading = 3200, 3200, 0
    tick(2)
end
pay_load()
W.cash, W.charges = 1000, 0
local n0 = #saved()
phone(true)
pad("RB")
tick(3)
pad("A") -- shop
pad("A") -- the small trailer, $15.000
tick(2)
check(shown_part("Nicht genug Geld auf dem Konto") and W.disk.pay == nil, "too little on the account: the app tells the player")
check(#saved() == n0 and W.charges == 0 and W.cash == 1000, "too little on the account: nothing bought, nothing taken")
pad("B")
pad("B")
phone(false)

-- an older VISE (no VISE::_ADD_CASH): nothing bought, and the player is told so
W.cash, W.cash_plugin = 500000, false
phone(true)
pad("RB")
tick(3)
pad("A") -- shop
pad("A") -- the small trailer
tick(2)
check(shown_part("Bezahlung ging nicht durch") and shown_part("VISE 0.5.0"), "and the player is told in the app it needs VISE 0.5.0")
phone(false)
seconds(1)
check(#saved() == n0 and W.cash == 500000 and W.disk.pay == nil, "no VISE money native: nothing bought, nothing taken")
W.cash_plugin = true

buy_small()
seconds(1)
check(#saved() == n0 + 1 and W.cash == 500000 - 15000 and W.charges == 1, "paid, bought")
check(not shown_part("Trailer Hoes") or not shown_part("$15.000 →"), "0.4.2: no money notice of the app's own: the game shows its own")
check((W.vise_bookings or 0) == 0, "and nothing booked through VISE")
W.cash, W.charges = 500000, 0
n0 = #saved()

-- selling pays 80 % of the price back onto the account (0.3.38), at once through VISE (0.4.0); without
-- the native the trailer is kept
local sold_note = ""
local function sell_nearest()
    phone(true)
    pad("RB")
    tick(3)
    pad("DPAD_DOWN")
    pad("A") -- owned
    pad("A") -- the nearest
    pad("DPAD_DOWN")
    pad("DPAD_DOWN")
    pad("A") -- "Verkaufen"
    pad("DPAD_DOWN")
    pad("A") -- "Ja, für ... verkaufen"
    tick(2)
    sold_note = table.concat(W.frame, " | ")
    phone(false)
end
W.cash_plugin = false
sell_nearest()
seconds(1)
check(#saved() == n0 and W.cash == 500000 and W.disk.pay == nil, "no VISE money native: not sold, no money")
check(string.find(sold_note, "Gutschrift ging nicht durch", 1, true) ~= nil, "and the player is told so in the app")
W.cash_plugin = true
sell_nearest()
seconds(1)
local back = W.cash - 500000
local fair = false
for _, e in CORE.CATALOG do
    fair = fair or back == math.floor(e.price * 0.8)
end
check(#saved() == n0 - 1 and back > 0 and fair and W.pay_credit, "sold: 80 % of its price back ($" .. back .. ")")
check(string.find(sold_note, "aufs Konto", 1, true) ~= nil, "the message says how much went to the account")
W.cash, W.charges = 500000, 0
n0 = #saved()

pay_load({ charge_money = false })
buy_small()
seconds(1)
check(#saved() == n0 + 1 and W.cash == 500000 and W.disk.pay == nil, "charge_money off: free, no request")

-- 21b. (0.4.2) money booked by the game: the app asks the plugin vise-trailer-cash under "cash" in its store
-- and waits until the account moved; without the plugin nothing is bought or sold
pay_load()
W.cash, W.charges, W.game_booked = 500000, 0, 0
W.cash_seen = if type(W.disk.cash) == "table" then W.disk.cash.cash_n else nil
n0 = #saved()
buy_small()
tick(3)
check(#saved() == n0 + 1 and W.cash == 485000 and W.game_booked == 1, "0.4.2: the purchase is booked by the game (the plugin)")
local req = W.last_book or {}
check(req.delta == -15000 and type(req.ped) == "string" and #req.ped == 32 and type(req.n) == "number",
    "0.4.4: the app sent the plugin the amount and the player's ped over the event bus")
local before_sale = W.cash
sell_nearest()
tick(3)
check(#saved() == n0 and W.cash > before_sale and W.game_booked == 2, "selling: the refund is booked by the game too")
check((W.vise_bookings or 0) == 0, "nothing booked through VISE")
-- without the plugin
W.fake_cash_plugin = false
W.cash, W.charges = 500000, 0
n0 = #saved()
buy_small()
tick(3)
check(#saved() == n0 and W.cash == 500000, "without the plugin: nothing yet while the app waits for it")
seconds(4.5)
check(#saved() == n0 and W.cash == 500000 and (W.vise_bookings or 0) == 0, "after 4 s: nothing bought, nothing booked another way")
check(string.find(W.hints[#W.hints] or "", "vise-trailer-cash", 1, true) ~= nil, "and the player is told the plugin is needed")
W.fake_cash_plugin = true
W.cash_seen = if type(W.disk.cash) == "table" then W.disk.cash.cash_n else nil
-- 0.4.4: a sale that would take the account past its limit (the game's, read by the plugin) is refused
W.limit = 100000
pay_load()
W.cash, W.charges, W.game_booked = 60000, 0, 0
n0 = #saved()
buy_small() -- $15.000: $45.000 left
tick(3)
check(#saved() == n0 + 1 and W.cash == 45000, "account limit: buying is not limited")
W.cash = 90000
sell_nearest()
tick(3)
check(#saved() == n0 + 1 and W.cash == 90000 and string.find(sold_note .. " " .. table.concat(W.hints, " "), "Konto ist voll", 1, true) ~= nil,
    "account limit: a sale past the limit is refused and the player is told")
W.cash = 50000
sell_nearest()
tick(3)
check(#saved() == n0 and W.cash == 62000, "account limit: within the limit it is sold")
W.limit = nil
W.cash, W.charges = 500000, 0
W.cash, W.charges = 500000, 0
pay_load({ charge_money = false })
n0 = #saved()

-- 21c. (0.4.4) a pad VISE does not see (VODKA reads a DualSense itself): the app went by the game's menu buttons
-- in the list menu only; drawn, it stood frozen on its first page and the phone could not be put away
pay_load()
W.pad_connected = false
phone(true)
pad("RB")
tick(3)
local open_text = table.concat(W.frame, " | ")
check(string.find(open_text, "Trailer kaufen", 1, true) ~= nil, "no pad for VISE: the app is open (" .. open_text:sub(1, 80) .. ")")
press(DOWN)
press(ACCEPT) -- the second row
tick(2)
local second = table.concat(W.frame, " | ")
check(second ~= open_text, "no pad for VISE: the game's menu buttons move and choose in the drawn app")
press(CANCEL)
press(CANCEL)
tick(2)
check(string.find(table.concat(W.frame, " | "), "Trailer kaufen", 1, true) == nil, "and B closes it again")
W.pad_connected = true
phone(false)
-- Escape closes it too
phone(true)
pad("RB")
tick(3)
W.keys[0x1B] = true
tick()
W.keys[0x1B] = nil
tick(3)
check(string.find(table.concat(W.frame, " | "), "Trailer kaufen", 1, true) == nil, "Escape closes the app")
phone(false)
-- 0.4.5: VISE reports a pad (another or a virtual one) and does not see the DualSense in the hand: the game's
-- buttons still work (0.4.4 left them to VISE then, and the app took no button at all)
phone(true)
pad("RB")
tick(3)
press(CANCEL)
tick(2)
check(string.find(table.concat(W.frame, " | "), "Trailer kaufen", 1, true) == nil,
    "0.4.5: a pad VISE reports does not switch the game's buttons off")
phone(false)
-- and a button VISE reads itself is not taken a second time when the game sees it a tick longer
phone(true)
pad("RB")
tick(3)
press(DOWN)
press(ACCEPT)
tick(2)
local sub = table.concat(W.frame, " | ")
check(string.find(sub, "Trailer kaufen", 1, true) == nil, "0.4.5: the game's buttons open a page (" .. sub:sub(1, 60) .. ")")
W.pad.B, W.held.B, W.down[CANCEL] = true, true, true
tick()
W.held.B = nil -- VISE has let go, the game not yet
tick()
W.down[CANCEL] = false
tick(3)
check(string.find(table.concat(W.frame, " | "), "Trailer kaufen", 1, true) ~= nil,
    "0.4.5: one B is one step back, not two (the app is still open)")
phone(false)

-- 22. (0.3.64) "Position merken" is gone from the first page
phone(true)
pad("RB")
tick(3)
check(not shown("Position merken"), "0.3.64: no \"Position merken\" on the first page")
phone(false)

-- 23. The trader (0.3.27): she appears near, the game's prompt opens her shop, a trailer bought
-- there stands near her and no pickup brings it; she goes when you are far.
local TRADER_MODEL = "0x00000000000000AB"
local function dist2d(ax: number, ay: number, bx: number, by: number): number
    return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
end
local function trader_settings(extra: any?): any
    local t = { enabled = true, x = 3300, y = 3200, z = 10, heading = 0, lot = nil, models = { TRADER_MODEL },
        spawn_radius = 120, despawn_radius = 160, talk_radius = 3.0, map_blip = true, blip_name = "Trailer Hoes",
        map_only = true, list_menu = true, list_at_her = true }
    for k, v in extra or {} do
        t[k] = v
    end
    return t
end
local function traders(): { any }
    local out = {}
    for h, e in W.ents do
        if e.kind == "ped" and e.model == TRADER_MODEL then
            e.handle = h
            table.insert(out, e)
        end
    end
    return out
end
local function other_peds(): number
    local n = 0
    for h, e in W.ents do
        if e.kind == "ped" and e.model ~= TRADER_MODEL and h ~= PLAYER then
            n += 1
        end
    end
    return n
end
W.disk.save = nil -- room below the owned limit (10)
pay_load({ delivery_by = "pickup", courier = courier(), trader = trader_settings() })
W.cash = 500000
W.ents[PLAYER].x, W.ents[PLAYER].y = 3200, 3200 -- 100 m off
seconds(2)
local tr = traders()
check(#tr == 1 and math.abs(tr[1].x - 3300) < 0.5 and math.abs(tr[1].y - 3200) < 0.5, "the trader stands at her place")
local function her_interaction(): (number?, any)
    for id, i in W.interactions do
        if i.granted then
            return id, i
        end
    end
    return nil, nil
end
check(her_interaction() == nil, "no interaction while you are not beside her")
local tblip: number? = nil
for id, name in W.blip_names do
    if name == "Trailer Hoes" then
        tblip = id
    end
end
check(tblip ~= nil, "her map blip is named \"Trailer Hoes\"")
check(tblip ~= nil and W.blip_mods[tblip :: number] ~= nil and W.blip_mods[tblip :: number][0x9048DBB1] == true,
    "and is on the map only (no marker in the world)")
W.ents[PLAYER].x = 3000 -- 300 m off
seconds(1)
check(#traders() == 0, "far away: she is gone")
W.ents[PLAYER].x, W.ents[PLAYER].y = 3298.5, 3200
seconds(2)
check(#traders() == 1, "back near: she is there again")
local iid, inter = her_interaction()
check(inter ~= nil and inter.text == "Trailer kaufen" and inter.entity == traders()[1].handle,
    "beside her: the game's interaction \"Trailer kaufen\" on her")
check(not W.phone_open, "(the phone is not out)")
local peds0, n1 = other_peds(), #saved()
inter.done = true
tick(2)
check(W.interactions[iid :: number] == nil, "the interaction goes while her shop is open")
check(W.menu_open and string.find(W.menu_rows[1] or "", "$", 1, true) ~= nil,
    "her shop opens as the game's list menu, with prices")
-- the third row: one D-pad press, then the left stick down once (0.3.35: the list module counts
-- only the buttons; the stick's moves are counted on top, the game's highlight kept there)
local row2 = W.menu_rows[3] or ""
local price2 = tonumber((string.gsub(string.match(row2, "%$([%d%.,]+)") or "0", "[%.,]", ""))) or 0
press(DOWN)
tick(1)
check(W.list_highlight == 1, "the game's highlight is kept on the row the list will take")
W.stick_y = -1
tick(1)
W.stick_y = 0
tick(3)
check(W.list_highlight == 2, "the stick down moves it one row on, the game's highlight put there once it is still")
press(ACCEPT)
check(W.pay_amount == price2 and price2 > 0, "the price asked for is the picked trailer's")
seconds(1)
check(#saved() == n1 + 1 and W.cash < 500000, "bought and paid at the trader")
seconds(8)
local bought = saved()[#saved()]
check(bought ~= nil and dist2d(bought.x, bought.y, 3300, 3200) < 20, "the trailer stands near her")
check(other_peds() == peds0, "no pickup brings it")
check(her_interaction() ~= nil, "her interaction is back after the list")
-- open again, then walk away
local _, inter2 = her_interaction()
inter2.done = true
tick(2)
check(W.menu_open, "her shop again")
-- the stick held: the rows run on, and once it is still the game's highlight is on the row
-- the script follows (0.3.37)
W.stick_y = -1
seconds(1)
W.stick_y = 0
tick(3)
local held_row = W.list_highlight
check(type(held_row) == "number" and held_row >= 3, "holding the stick runs on several rows (on row " .. tostring(held_row) .. ")")
-- a press the game reports twice (down, up for a tick, down again) counts once
W.down[DOWN] = true
tick(1)
W.down[DOWN] = false
tick(1)
W.down[DOWN] = true
tick(1)
W.down[DOWN] = false
tick(3)
check(W.list_highlight == ((held_row :: number) + 1) % #W.menu_rows, "a press reported twice moves one row")
-- A right after a move: taken once the buttons are still, the row then highlighted
local want = W.menu_rows[(W.list_highlight :: number) + 2] or ""
W.down[DOWN] = true
tick(1)
W.down[DOWN] = false
W.down[ACCEPT] = true
tick(1)
W.down[ACCEPT] = false
W.pay_amount = nil
tick(4)
local want_price = tonumber((string.gsub(string.match(want, "%$([%d%.,]+)") or "0", "[%.,]", "")))
check(want_price ~= nil and want_price > 0 and W.pay_amount == want_price,
    "A right after a move buys the row moved to (" .. want .. ")")
seconds(9)
local _, inter2b = her_interaction()
if inter2b then
    inter2b.done = true
end
tick(2)
check(W.menu_open, "her shop once more")
W.ents[PLAYER].x = 3290 -- 10 m off
seconds(1)
check(not W.menu_open, "walking away closes her shop")
seconds(6)
check(W.labels[joaat("INTERACT_DRINK")] == "Trailer Hoes", "after a list the blip's label has its words again")

-- a lot of her own: the trailer stands there
W.disk.save = nil
pay_load({ delivery_by = "pickup", courier = courier(),
    trader = trader_settings({ lot = { x = 3310, y = 3215, heading = 1.0 } }) })
W.ents[PLAYER].x, W.ents[PLAYER].y = 3298.5, 3200
seconds(2)
local _, inter3 = her_interaction()
check(inter3 ~= nil, "(her interaction after a reload)")
if inter3 then
    inter3.done = true
end
tick(2)
press(ACCEPT)
seconds(9)
bought = saved()[#saved()]
check(bought ~= nil and dist2d(bought.x, bought.y, 3310, 3215) < 1, "with a lot set: the trailer stands on it")
-- 23b. her shop as the app's own page (0.3.36, the default): the stick moves the row, A buys
-- exactly that one, you stand still while it is open
W.ents[PLAYER].x = 3000
seconds(1)
W.disk.save = nil
pay_load({ delivery_by = "pickup", courier = courier(), trader = trader_settings({ list_menu = false }) })
W.ents[PLAYER].x, W.ents[PLAYER].y = 3298.5, 3200
seconds(2)
local _, inter4 = her_interaction()
check(inter4 ~= nil, "(her interaction, own page)")
if inter4 then
    inter4.done = true
end
tick(2)
check(not W.menu_open and shown_part("Trailer kaufen") and shown_part("Kofferauflieger"), "her shop is the app's own page, not the game's list")
check(W.control == false, "you stand still while it is open")
for _ = 1, 2 do
    W.stick_y = -1
    tick(1)
    W.stick_y = 0
    tick(1)
end
W.pay_amount = nil
pad("A")
seconds(1)
local third = CORE.CATALOG[3]
check(third ~= nil and W.pay_amount == third.price, "the stick down twice, A: the third trailer is bought, at its price")
check(W.control == true, "you can move again when it closes")
seconds(8)
W.ents[PLAYER].x = 3000
seconds(1)

-- 24. messages (0.3.34): a small box of our own at the top left, not the game's hint box, which
-- holds you still; gone after toast_seconds
W.disk.save = nil
W.cash_plugin = false
pay_load({ toasts = true, toast_seconds = 6, app_display = "list" })
local hints0 = #W.hints
-- in the list menu (the app not drawn) a message has to show elsewhere
phone(true)
pad("RB")
tick(3)
press(ACCEPT) -- shop
press(ACCEPT) -- the small trailer; no VISE money native: "Bezahlung ging nicht durch"
tick(2)
check(shown_part("Bezahlung ging nicht durch") and #W.hints == hints0,
    "a message shows as our own small box, the game's hint box stays shut")
seconds(7)
check(not shown_part("Bezahlung ging nicht durch"), "and goes after a few seconds")
W.cash_plugin = true
W.ents[PLAYER].x = 3000
seconds(1)
-- 25. the trailer's trunk (0.3.50): at its back "Open Trunk" (Y); open: "Close" (Y) and "Storage" (X); the
-- storage list stores the bag you carry (its object comes off your back) and gives it back (hung on again)
W.disk.save = nil
W.items = nil
W.veh_inv = true
pay_load({})
W.cash, W.charges = 100000, 0
local small_known = known_of(SMALL)
buy_small()
seconds(10)
local sh = new_of(SMALL, small_known)[1]
local small = if sh then W.ents[sh] else nil
check(sh ~= nil, "trunk: a trailer stands there")
local function listed(s: string): boolean
    for _, r in W.menu_rows or {} do
        if string.find(r, s, 1, true) then
            return true
        end
    end
    return false
end
local function trunk_option(label: number): number?
    for id, i in W.interactions do
        if i.label == label and i.group and W.groups[i.group] and W.groups[i.group].granted then
            return id
        end
    end
    return nil
end
local function press_option(label: number)
    local id = trunk_option(label)
    if id then
        W.interactions[id].done = true
        tick(2)
        if W.interactions[id] then
            W.interactions[id].done = false
        end
        tick(2)
    end
end
seconds(1)
local LX, LB = joaat("INTERACT_INSULT"), joaat("INTERACT_COMPLIMENT")
check(trunk_option(LX) == nil, "trunk: no prompt while you stand away from it")
W.bag_obj = new_handle()
W.bag_on = true
W.ents[W.bag_obj] = { kind = "obj", model = "bag", x = 0, y = 0, z = 0, heading = 0 }
if small then
    W.ents[PLAYER].x, W.ents[PLAYER].y = small.x, small.y - 4
end
seconds(1)
check(trunk_option(LX) ~= nil and W.labels[LX] == "~BLIP_CASH_BAG|COLOR_PERSONAL~Tasche lagern"
    and W.groups[W.interactions[trunk_option(LX) :: number].group].ent == PLAYER
    and (function()
        local presses = {}
        for _, i in W.interactions do
            if i.label == LX then
                presses[i.press] = true
            end
        end
        return presses[0xCE0D4072] and not presses[0x0CEBE815]
    end)(),
    "0.3.60: with a bag on you and none in the trailer: X Tasche lagern (on you; the X action only)")
press_option(LX)
seconds(1)
local bag = (W.items or {})[2]
check(W.transfers == 1 and bag and bag.inv == 9 and bag.parent == 0x400 and bag.slot == 0x334BDC73,
    "storage: X stows it at once into the trailer's first bag slot")
check((W.items or {})[3] and W.items[3].inv == 9, "storage: its goods went along")
check(W.storage_anims == 1 and W.bag_obj == nil and not W.menu_open,
    "storage: the game's stow animation plays, then the object is gone; no list")
seconds(1)
check(W.labels[LX] == "~BLIP_CASH_BAG|COLOR_PERSONAL~Lager 1/2" and sh ~= nil and W.doors[sh] == false, "0.3.63: then X Lager 1/2 (a small trailer holds 2); its door shut again")
press_option(LX)
check(W.menu_open and listed("~BLIP_CASH_BAG|COLOR_PERSONAL~Tasche nehmen ($450)") and not listed("Tasche lagern") and not listed("Schließen")
    and sh ~= nil and W.doors[sh] == true,
    "0.3.59: X opens the list: the bag with its worth, no close row; its door opens")
check(trunk_option(LB) ~= nil and W.labels[LB] == "Zurück", "0.3.59: while the list is open: B Zurück")
press(ACCEPT) -- "Tasche nehmen ($450)"
seconds(2)
check(W.transfers == 2 and bag and bag.inv == 7 and bag.parent == 0x300 and bag.slot == 0x2A0DE6F6,
    "storage: taken back into your first bag slot")
check(W.storage_anims == 2 and W.extra_item == 0x8BCE06CA and (W.anim_behind or 0) < -1 and (W.walk_through or 0) > 0 and W.bag_on and W.item_for == 0x301,
    "storage: the game's take animation hangs a bag on you, tied to the item")
W.item_for = 0xDEAD -- tied to an id your inventory has not (as 0.3.52 to 0.3.57 did)
seconds(1)
check(W.item_for == 0x301 and W.item_for_inv == 7, "0.3.58: the bag on you is tied again to its item in your inventory")
check(not W.menu_open, "0.3.60: after taking a bag the list stays closed: you walk off")
seconds(1)
check(sh ~= nil and W.doors[sh] == false and trunk_option(LX) ~= nil and W.labels[LX] == "~BLIP_CASH_BAG|COLOR_PERSONAL~Tasche lagern",
    "0.3.60: then its door shuts; X Tasche lagern again")
W.ents[PLAYER].x = small and small.x + 40 or 3000
seconds(1)
check(trunk_option(LX) == nil, "trunk: its prompt goes when you walk off")
W.settings.storage_spaces.trailersmall = 0 -- 0.3.63: a trailer set to hold no bags
W.ents[PLAYER].x, W.ents[PLAYER].y = small and small.x or 0, small and small.y - 4 or 0
seconds(2)
check(trunk_option(LX) == nil, "0.3.63: a trailer set to hold no bags offers no storage")
W.settings.storage_spaces.trailersmall = 2
W.ents[PLAYER].x = small and small.x + 40 or 3000
seconds(1)
phone(true)
pad("RB")
tick(3)
pad("DPAD_DOWN")
pad("A")
pad("A")
check(not shown("Lager"), "trunk: the phone does not offer the storage")
phone(false)
W.veh_inv = false
W.items = nil
W.bag_obj = nil

-- 25. VISE 0.5.0 (0.4.0): the phone icon opens the app, the trailers live in the story save, a GPS
-- route, the trailers' own blip look and the game's own names
for _, f in vm.unloads do
    f("reload")
end
local boat_model = ""
for _, e in CORE.CATALOG do
    if e.hash == BOAT then
        boat_model = e.model
    end
end
local blips0 = count(W.blips) -- left by the scenarios before (blips the game kept)
W.five = { gen = 1, payload = nil, launches = 0, sets = 0 }
W.game_words = { [joaat(boat_model)] = "Boat Trailer" }
-- 0.4.4: a name the game gives several trailers (German: "Anhänger") is not used; those keep the app's own names
for i = 1, 2 do
    W.game_words[joaat(CORE.CATALOG[i].model)] = "Anhänger"
end
W.disk = { save = { next_id = 5, trailers = { { id = 4, hash = BOAT, name = "Bootsanhänger", x = 3300, y = 3200, z = 0, heading = 0 } } } }
W.settings = { splash_seconds = 0, delivery_by = "spawn" }
W.ents[PLAYER].x, W.ents[PLAYER].y, W.ents[PLAYER].heading = 3200, 3200, 0
local adds25 = W.app_adds
W.phone_open = false
vm = load_vm()
tick(2)
check(W.disk.moved == true and W.disk.save == nil, "0.4.0: the trailers from scripts/.data move into the story save, once")
seconds(11)
check(W.five.sets > 0 and string.find(W.five.payload or "", "T1;5;4,", 1, true) == 1, "and are written into it")
seconds(2)
check(count(W.blips) == blips0 + 1, "the moved trailer is in the world, with its blip")
check(W.five.look and W.five.look.sprite_color == 0xEC189E and W.five.look.frame_color == 0x2C063E
    and W.five.look.parent == 0xD5287ECC, "0.4.0: our own blip look: pink on dark violet, on the parked vehicle style")
local own_look = false
for id in W.blips do
    own_look = own_look or blip_style_of[id] == 0x7A11E401
end
check(own_look, "the trailer's blip has it")

check(W.app_adds > adds25, "0.4.1: on VISE 0.5.0 the icon goes in before the phone comes out")
-- the icon alone opens the app: no RB prompt
local prompts0 = W.prompts_made or 0
phone(true)
check(#W.frame == 0, "the phone out: the app not open by itself")
W.five.launches = 1
tick(3)
check(shown("Trailer kaufen") and (W.prompts_made or 0) == prompts0, "0.4.0: choosing the icon opens the app, no prompt")
pad("A")
check(shown("Boat Trailer"), "0.4.0: the shop shows the game's own name")
check(not shown("Anhänger") and shown_part("Kleiner Anhänger") and shown_part("Motorradanhänger"),
    "0.4.4: a name the game gives several trailers is left out, the app's own names instead")
pad("B")

-- 0.4.3: "Auf GPS markieren" on a trailer's page sets a GPS route to it, one press, nothing to switch off
pad("DPAD_DOWN")
pad("A") -- owned
pad("A") -- the trailer
pad("DPAD_DOWN")
check(shown("Auf GPS markieren") and not shown_part("Route"), "0.4.3: the trailer page offers \"Auf GPS markieren\"")
W.routes, W.routes_set = {}, 0
pad("A")
local r = W.routes[2]
check(r ~= nil and r.colour == 0x0490DEB3 and math.abs(r.x - 3300) < 0.01, "a GPS route to the trailer, in slot 2")
check((W.waypoints_set or 0) == 0, "and no waypoint")
check(shown("Auf GPS markieren") and shown_part("auf dem GPS markiert"), "the row stays the same, the app says it is marked")
pad("A")
check(W.routes_set == 2 and W.routes[2] ~= nil, "a second press sets it again (no switching off)")
W.held.B = true
pad("B")
pad("B")
pad("B")
W.held.B = false
phone(false)
W.ents[PLAYER].x = 3290
seconds(1)
check(W.routes[2] == nil, "arrived: the route goes by itself")

-- another story save loads: its own trailers (none here), then the first one again
W.five.gen, W.five.payload = 2, nil
seconds(2)
check(count(W.blips) == blips0 and W.disk.save == nil, "0.4.0: a save without trailers: none, and nothing taken over again")
check(W.five.payload == "T1;1",
    "0.4.5: a save without trailers gets its empty list at once, so nothing is deleted when the game saves (" .. tostring(W.five.payload) .. ")")
W.five.gen, W.five.payload = 3, "T1;5;4," .. BOAT .. ",3300.00,3200.00,0.00,0.000"
seconds(2)
check(count(W.blips) == blips0 + 1, "the save with the trailer: it is back")

for _, f in vm.unloads do
    f("reload")
end
check(W.five.removed == 0x7A11E401, "unloading takes our blip look away")
W.five = nil

check(#W.unknown == 0, "every native the script calls is one the fakes know: " .. table.concat(W.unknown, ", "))
print(string.format("flow: %d passed, %d failed", passed, failed))
if failed > 0 then
    error("flow tests failed")
end
