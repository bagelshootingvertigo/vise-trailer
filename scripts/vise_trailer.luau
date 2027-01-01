-- vise_trailer.luau: buy trailers from the phone, get them delivered, keep them like your own vehicles.
--
-- * The phone gets a "Trailer Hoes" icon (vise.gameui.phone.app_add); choosing it opens the app
--   (vise.gameui.phone.app_poll, VISE 0.5.0). On an older VISE, which does not report the icon, the
--   game's prompt "RB Trailer" beside the phone's prompts, RB or Page Up opens it instead.
-- * The app is drawn INTO the phone's own display: a render target of ours is put on the phone
--   in your hand (as the game's apps do) and the page is drawn into it with the game's own
--   sprite call and font (VISE's UI kit drawing, ui_kit_draw.luau). D-pad / arrows choose,
--   A / Enter takes, B / Backspace goes back. Where that can't be, it is drawn over the phone on
--   the screen, and last of all it opens as the game's list menu.
-- * A bought trailer is delivered 18-50 m off where there is room (the side of a road first,
--   then open ground, a lane last); only where nothing is free that far, next to you.
-- * Owned trailers are saved in the player's story save (vise.gameui.save_set, 0.4.0), so every
--   save has its own; without that (older VISE) in scripts/.data/vise_trailer.json. Near
--   you they are in the world as mission entities with a map blip and a marker above them; far
--   away they are taken out and come back when you return, also after loading a save.
-- * Money is taken and paid back by the game itself through the plugin vise-trailer-cash (0.4.2: the game's
--   own notice and sound); without the plugin nothing is bought or sold.
--
-- Needs VISE 0.5.0 (vise-luau, the phone surface, VISE::_CREATE_VEHICLE, vise.events), the plugin
-- vise-trailer-cash 0.5.0 (plugins\vise-trailer-cash.asi, for money) and scripts/lib from it
-- (list_menu_helpers.luau, ui_kit_draw.luau, ui_kit_font.luau, ui_kit_atlas.png) plus
-- scripts/lib/vise_trailer_core.luau from this mod.

local Core = require("vise_trailer_core")
local ListMenu = require("list_menu_helpers")
local Draw = require("ui_kit_draw")

-- ------------------------------------------------------------------ settings

local SETTINGS = {
    -- only on a VISE before 0.5.0, which does not report the icon being chosen:
    open_pad = "RB", -- pad button that opens the app while the phone is out ("" = none)
    open_key = 0x21, -- keyboard key for the same (virtual key code; 0x21 = Page Up, 0 = none)
    game_prompt = true, -- show the game's prompt "RB Trailer" while the phone is out
    prompt_text = "", -- its words ("" = the app's name in the game's language)
    language = "auto", -- "auto" = the game's language; or "de", "en", "fr", "es", "it", "pt", "pl"
    -- where the app is drawn: "phone" into the phone's own display, "screen" over the phone on
    -- the screen, "list" the game's list menu in the middle of the screen
    app_display = "phone",
    -- text in the game's own font: VISE builds it from the game's files the first time the draw kit
    -- asks (vise.gameui.game_atlas). Every crash on opening the app (0.3.11 to 0.3.18) came
    -- before that build was done, the one run without a crash finished it; off, the kit draws
    -- with its own font (Roboto)
    game_font = false,
    splash_seconds = 1.5, -- the app's start screen, drawn; 0 = none
    splash_picture = true, -- the start screen as the picture scripts\lib\vise_trailer_splash.png (512 x 1024; on again since 0.3.26)
    block_controls = true, -- while the app is open, the phone underneath ignores the buttons
    phone_icon = true, -- put a "Trailer" icon in the phone's home grid
    show_prices = true, -- prices in the shop list
    map_blip = true, -- a blip on the map on each trailer of yours in the world
    -- the blip's picture: a sprite name (the game hashes it) or hash; 0 = the game's plain pin.
    -- No trailer picture is known for the title; BLIP_CAR (a car) was the one of 28 names tried that shows.
    blip_sprite = "BLIP_CAR",
    -- its colour (a colour hash: white 0x41DD2EAF, yellow 0x96085F9C, red 0x333FC632);
    -- 0 = the style's own (blue for a parked vehicle)
    blip_color = 0,
    -- 0.4.0: an own blip style (vise.gameui.map.style_add): the sprite above on the style below, in
    -- these colours (0xRRGGBB: the app's pink on its dark violet); false: the game's style as it is
    blip_custom = true,
    blip_sprite_color = 0xEC189E,
    blip_frame_color = 0x2C063E,
    -- The blip style. BLIP_STYLE_PERSONAL_VEHICLE (0xD5287ECC) is the game's "Parked Vehicle":
    -- no focus ring, no auto focus, and the game itself shows its marker in the world only
    -- between about 3 and 25 m. BLIP_STYLE_WAYPOINT (0x85C4987B, up to 0.3.10) is the
    -- "Destination" pin: focus ring, auto focus and a marker seen from far away.
    blip_style_hash = 0xD5287ECC,
    -- true: the blip is put on the trailer itself, called as the game's own scripts do
    -- (BLIP_ADD_FOR_ENTITY, else a blip bound with _BLIP_SET_ATTACHED_ENTITY like a parked
    -- vehicle's); the info box on hovering a vehicle's blip likely needs that. When the game
    -- refuses both, the blip stays at the trailer's position and is moved along.
    blip_attach = true,
    -- the blip's marker in the world is shown up to this many metres (farther: hidden, see
    -- far_blip)
    world_marker_range = 25.0,
    -- how: "range" (the blip gets near_modifier while you are within world_marker_range + 10 m;
    -- that modifier makes the game show the marker up to its own distance and fade it out
    -- there; farther the modifier is taken off and the parked vehicle style alone hides it
    -- beyond about 25 m), "keep" (the style alone: about 25 m), "modifier" (the modifier the
    -- game puts on its own waypoint blip while no waypoint is set; worked on the waypoint
    -- style), "remove" (the blip goes, map included, and comes back nearer)
    far_blip = "keep", -- as in 0.3.11 (the user: 25 m, "perfekt"); "range" (0.3.12/13) made the markers come and go
    -- 0x77E9016B (a game modifier without a name): the world marker shown up to 45-50 m in
    -- every state, then faded out. (blip_modifier_medium_range, in 0.3.12, hides it instead:
    -- its normal state is "none".) It also limits radar and compass to 50 m, which does not
    -- matter while it is only on within world_marker_range + 10 m.
    near_modifier = 0x77E9016B,
    -- false: the game's own marker in the world is always hidden (the map blip stays)
    game_marker = true,
    -- modifiers put on each trailer blip (hashes from the game's style table), e.g.
    -- BLIP_MODIFIER_UNSELECTABLE 0xC48CE84F (in 0.3.8-0.3.10; it did not stop the ring), or
    -- blip_modifier_vehicle_jason 0x3081450D / blip_modifier_vehicle_lucia 0x90300B6B (the
    -- J/L badge of the game's own vehicles)
    blip_modifiers = {},
    -- modifiers taken off each trailer blip while it lives: the game put a focus ring round
    -- a new waypoint blip. BLIP_MODIFIER_FOCUSED, BLIP_MODIFIER_ATTENTION
    blip_unmodifiers = { 0xB9DC88A0, 0x0240DE18 },
    -- true: on loading, a row of test blips in different blip styles (all with the car picture)
    -- goes east of you, 40 m apart; vise.log lists which style is where. Then false again.
    blip_probe = false,
    -- 0.3.41 test: does the game give our trailers an inventory (as car trunks have)? Logs, per trailer
    -- and per vehicle you sit in, what the game's trunk scripts ask first. Changes nothing.
    inventory_probe = false, -- 0.3.44: off, answered in 0.3.41 (trailers have an inventory)
    -- 0.3.42 test: hands the game's trunk "Storage" action (0xE7298C29) to your nearest trailer, as a
    -- game script does for its own things (PLAYER::_REGISTER_ENTITY_INTERACTION), and logs what happens
    storage_probe = false, -- 0.3.44: off, the game showed no prompt for it (0.3.42, 0.3.43)
    -- 0.3.45 test (reads only): what lies in your inventory, the vehicle you are in and your trailers
    -- within 12 m, in vise.log every 15 s when it changed; for the trailer storage
    trailer_storage = true, -- 0.3.50: the storage at your trailer's back (X)
    -- 0.3.63: how many stash bags each trailer holds (0 = no storage). The game gives every trailer 4; more than 4
    -- is untested (the game may refuse the 5th). A model missing here keeps the game's number.
    storage_spaces = {
        trailersmall = 2, -- Kleiner Anhänger
        trailermotorbike = 0, -- Motorradanhänger
        trailerboats1 = 0, -- Bootsanhänger
        trailersmoker = 2, -- Grillanhänger
        trailerfood = 4, -- Imbissanhänger
        trailerlivestock = 4, -- Viehanhänger
        trailerbox = 4, -- Kofferauflieger
        trailergooseneck = 2, -- Schwanenhalsanhänger
        trailertip = 0, -- Kippauflieger
        trailerfuel = 0, -- Tankauflieger
        trailercar = 0, -- Autotransporter
    } :: { [string]: number },
    trunk_out = 0.3, -- the trunk prompt this far behind the trailer's back, at a point in the world (0.3.52)
    -- 0.3.54: press actions tried for "Lager" on you (each its own input), until one shows as X
    -- 0.3.59: press actions offered as X behind the trailer (each its own input; the log says which you pressed)
    trunk_x = { 0xCE0D4072 }, -- 0.3.60: shows as X (0x0CEBE815 showed as B, 0.3.59)
    -- 0.3.55: bones the trunk animation may walk you to (boot ones of the game, boot, bumper_r, taillight_l, misc_r)
    trunk_bones = { 0xC0434F88, 0x6BDEFB0C, 0xB55E9119, 0x8D48FD33, 0xB356FC4D, 0x13D7B246 },
    trunk_wait = 45, -- seconds to wait for the bag to come out (walking there can take long; 9 s missed it in 0.3.54)
    trunk_stand = 0.7, -- 0.3.56: the trunk animation this far behind the trailer's back
    trunk_flags = 0x2, -- 0.3.57: flags of the trunk animation (0x2: at once)
    trunk_walk_through = true, -- 0.3.57: you walk through the trailer while its animation plays
    inventory_list = false, -- 0.3.45 test; off since 0.3.50
    plugin_item_dump = false, -- 0.3.47 test: the plugin listed all item stacks; off since 0.3.48, gone in 0.4.0
    -- a second marker drawn by the mod over each trailer (off: the game's marker is the one)
    marker = false,
    marker_distance = 25.0, -- metres: farther than this no marker
    marker_fade_from = 12.0, -- metres: from here on the marker fades out
    load_radius = 200.0, -- metres: owned trailers nearer than this are put into the world
    unload_radius = 350.0, -- metres: farther than this they are taken out (position kept)
    track_seconds = 2.0, -- how often positions of trailers in the world are read
    save_seconds = 10.0, -- a changed position is saved at most this often
    min_move = 1.0, -- metres a trailer must move before its new position is saved
    delivery = { side = 6.0, ahead = 3.0, behind = 14.0, lift = 0.5 },
    -- where a new trailer (bought, or "Zu mir liefern") goes: out of view when there is such
    -- a spot near you (behind you, around a corner), else where you can see it
    delivery_out_of_view = true,
    -- since 0.3.24: farther off, where there is room (the side of a road around the corner, a
    -- car park, open ground), between these many metres from you; the side of a road first, a
    -- lane last. Only where nothing is free that far does it come near you (beside or behind).
    delivery_far = true,
    -- 0.3.33: a free place beside parked cars (a car park, a kerb) comes before all others
    delivery_parking = true,
    -- messages as a small box at the top left that does not stop you (0.3.34); false: the
    -- game's hint box
    toasts = true,
    toast_seconds = 6.0,
    -- the left stick in the game's list menu: 1 when up on the stick reads positive (XInput)
    stick_up = 1,
    -- a trailer costs its price (0.3.25), selling pays 80 % back (0.3.38); booked by the game through the
    -- plugin vise-trailer-cash (0.4.2). false: free.
    charge_money = true,
    -- purchases and sales are booked by the game itself through the plugin vise-trailer-cash (0.4.2), with the
    -- game's own money notice and sound, on your whole account (0.4.4); without the plugin nothing is bought or
    -- sold (no other way, no notice of the app's own)
    -- "Mark on GPS" on a trailer's page (0.4.3: one press; 0.4.0 switched it on and off): a GPS route in this
    -- slot (1 to 255) and colour (a HUD colour hash; 0x0490DEB3 a mission's pink); it ends within route_done metres
    route_slot = 2,
    route_color = 0x0490DEB3,
    route_done = 15.0,
    -- 0.4.3: "Deliver to me" only when the trailer is not already standing this near you (metres)
    redeliver_distance = 100.0,
    -- 0.4.0: trailer names as the game words them in its language (VISE::_GET_TEXT_LABEL), where it has one
    game_names = true,
    -- since 0.3.27: a trader on site. She stands at x, y, z (ground) facing heading (radians, as
    -- the game's GET_ENTITY_HEADING gives it), appears when you come within spawn_radius and
    -- goes beyond despawn_radius. Near her (talk_radius) the game's prompt "Trailer kaufen"
    -- opens the shop; a trailer bought there stands at lot (x, y, heading) when set, else on a
    -- free place near her, with no pickup bringing it.
    trader = {
        enabled = true,
        x = -608.83, y = 1680.31, z = 2.18, heading = 5.8, -- "Position merken" no. 1
        lot = nil :: any, -- { x =, y =, heading = }
        models = {
            "0x64F175AFDB0E25AD", -- a_f_x_aa_partyredneck_mixed_mixed_mid_00
            "0xBD1DF3B1DC9F99DF", -- a_f_x_aa_urbanredneck_mixed_mixed_mid_00
            "0x730BC1ACDBE180FD", -- a_f_x_kl_genshopkeeper_00
        },
        spawn_radius = 120.0,
        despawn_radius = 160.0,
        talk_radius = 3.0, -- her interaction is there while you are this near on foot
        map_blip = true,
        blip_name = "Trailer Hoes", -- its name on the map ("" = the style's own)
        map_only = true, -- the blip on the map only, no marker in the world
        hide_modifier = 0x9048DBB1, -- blip_modifier_medium_range: hides the world marker
        blip_style = nil :: number?, -- nil: blip_style_hash
        -- her shop as the game's list menu (as at shops and petrol stations), shown at her
        -- (list_at_her) or in the middle of the screen; the row is followed by this script (0.3.37).
        -- false: the app's own page in the middle of the screen (0.3.36), you stand still meanwhile
        list_menu = true,
        list_at_her = true,
    },
    delivery_range = { 18.0, 50.0 },
    -- a note on screen when a delivered trailer is there (off since 0.3.21)
    arrival_hint = false,
    -- "pickup": with a new trailer, a Bison (tow hitch fitted) with a woman at the wheel
    -- appears beside it and drives off, as if it had just brought it; "spawn": the trailer
    -- alone. The trailer itself always appears at once; the pickup never pulls it.
    delivery_by = "pickup",
    courier = {
        -- the delivery vehicle (64-bit model hash, from VISE's 1.0.2.1 vehicle catalog)
        truck = "0x0BC314DB3E5FF14F", -- Vapid Sandking XT (sandkingxt); the Bison is 0x81BDC927EE9C8D03
        -- its tow hitch is a part to fit, not there from the factory. Tried in this order, the
        -- first the game fits is kept (vise.log says which: "tow hitch 0x… fitted"). From the
        -- game's vehicle data (packs.rpf vehicle_metadata): the towing setup of each pickup
        -- (the recipe vehicletowinginfo names) puts one part into an unnamed slot (0x8D608FF1);
        -- that part is the hitch. Sandking XT: 0x8F46A9D1 (the other part there 0xC6D498EC);
        -- Bison: 0xC6A350F0 (other 0x307CA4B1). Change both lines together with the model.
        hitch_parts = { 0x8F46A9D1, 0xC6D498EC },
        road_radius = 40.0, -- the pickup appears on the road node nearest the trailer, this near
        -- women only (ambient models from VISE's ped catalog); one is picked at random, and a
        -- driver the game reports as male is sent away and another model tried
        drivers = {
            "0x9A3A5AAAEE35D3E4", -- a_f_y_aa_genpop_casual
            "0x1004A37EAECC10A3", -- a_f_y_kl_genpop_casual
            "0xDA38B803052ADE88", -- a_f_y_aa_streetwear_casual
            "0x0FFFDD3E009C810B", -- a_f_y_aa_skatewear_casual
            "0x09BA59DF13C72376", -- a_f_y_aa_hiphop_casual
            "0x1048F469DBFDC103", -- a_f_y_aa_sugarbaby_casual
            "0x462CA4008CE9CB29", -- a_f_y_aa_nightlife_casual
        },
        side_gap = 1.2, -- metres between trailer and pickup, side by side
        wander_flags = 0x00104083, -- the game scripts' TASK_VEHICLE_DRIVE_WANDER flags
        leave_speed = 8.0, -- m/s when driving off (slowly)
        -- pickup and driver are removed once this far from you and out of view (or out of view
        -- after leave_seconds)
        gone_distance = 90.0,
        leave_seconds = 90.0,
    },
    log_world = true, -- spawning, finding and removing trailers in vise.log (for the first tests)
    log_debug = false,
    -- for finding the crash on opening the app: every native call and drawing step goes into
    -- vise.log for this many seconds after the app opens (0 = off; 20 s flooded the log so that
    -- other lines went missing)
    trace_app_seconds = 5,
}
-- Offline tests change settings through this (nil in game).
for k, v in (vise :: any).test_settings or {} do
    (SETTINGS :: any)[k] = v
end


local APP_NAME = "vise_trailer"
local STORE_KEY = "save"
local WORLD_STEP = 0.5 -- seconds between two world updates
local OUT_OF_WORLD_RESET = 3.0 -- seconds without a player ped that count as a load screen
local ADOPT_RADIUS = 5.0 -- metres around a saved spot a trailer of the model counts as ours
local FIND_RADIUS = 4.0 -- metres around the spawn spot the new trailer must be

-- ------------------------------------------------------------------ state

local save = Core.load_save(vise.storage.get(STORE_KEY))
local trailers: { Core.Trailer } = save.trailers
local next_id = save.next_id
local live: { [number]: string } = {} -- trailer id -> entity handle (16-byte string)
local blips: { [number]: number } = {} -- trailer id -> blip id
local retry_at: { [number]: number } = {} -- trailer id -> clock time a failed spawn may retry
local queue: { { id: number, fresh: boolean, on_site: boolean? } } = {} -- deliveries asked for in the menu
local job: any = nil -- the one spawn running
local doomed: { any } = {} -- deletes to check
-- 0.4.0, VISE 0.5.0: the story save, money, the icon, the route, the map look, the game's names
local Five = {
    SAVE_NAME = "vise_trailer", -- our name in the player's story saves
    slot = nil :: string?, -- "save": story saves; "storage": scripts/.data (older VISE, not Windows)
    gen = nil :: number?, -- the story save load whose trailers we hold
    gps = nil :: number?, -- the trailer the route leads to
    style = nil :: number?, -- our map blip style
    style_tried = false,
    polls = false, -- the phone reports our icon being chosen
    names_lang = "",
    names_wait = 0.0,
    names_tries = 0,
} :: any

local clock = 0.0
local trace_until = -1.0 -- clock time until which native calls are logged (trace_app_seconds)
local world_timer = 0.0
local track_timer = 0.0
local save_timer = 0.0
local dirty = false
local no_ped_for = 0.0

local app_id: number? = nil
local app_tried = false
local said: { [string]: boolean } = {}
local app_is_drawn = false -- the drawn app is open: messages go into it, not into a hint box
local note_text, note_until = "", 0.0
-- a small message box at the top left (0.3.34), in place of the game's hint box, which holds
-- you still while it shows
local toast_title, toast_text, toast_until = "", "", 0.0
-- the stick's rows on top of the list module's (0.3.35)
local list_stick = { offset = 0, dir = 0, next = 0.0 }
-- the game's list menu followed here (0.3.37; set further down)
local list_reset: (at: number) -> ()

local function log(msg: string)
    vise.log("vise_trailer: " .. msg)
end

local function log_once(key: string, msg: string)
    if not said[key] then
        said[key] = true
        log(msg)
    end
end

local function debug(msg: string)
    if SETTINGS.log_debug then
        log(msg)
    end
end

-- Spawning, finding and removing trailers: in the log while those are being tried in game.
local function wlog(msg: string)
    if SETTINGS.log_world or SETTINGS.log_debug then
        log(msg)
    end
end

if save.dropped > 0 then
    log(save.dropped .. " unusable entries in the save were dropped")
end
log(Core.VERSION .. " loaded, " .. #trailers .. " trailers owned")

-- ------------------------------------------------------------------ natives

-- The draw kit asks VISE for the game's font atlas (see SETTINGS.game_font); answered here
-- instead, so VISE never builds it for this script.
if not SETTINGS.game_font then
    (Draw :: any).hooks.game_atlas = function()
        return nil, "off in vise_trailer (game_font)"
    end
end

-- pcall around vise.native.call (by hash where the core knows it): ok, results...
local function call(name: string, sig: string, ...: any): (boolean, ...any)
    if clock < trace_until and name ~= "PAD::DISABLE_CONTROL_ACTION" then
        vise.log("vise_trailer trace: " .. name)
    end
    return pcall(vise.native.call, Core.NATIVE_HASH[name] or name, sig, ...)
end

local function text_buffer(s: string): buffer
    local b = buffer.create(#s + 1) -- zero-filled, so the last byte is the NUL
    buffer.writestring(b, 0, s)
    return b
end

local function valid(h: any): boolean
    return type(h) == "string" and vise.native.handle_valid(h)
end

local function player_ped(): string?
    local ok, h = call("PLAYER::PLAYER_PED_ID", "->h")
    if ok and valid(h) then
        return h
    end
    return nil
end

local function coords(h: string): (number?, number?, number?)
    local ok, x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, true)
    if ok and Core.is_finite(x) and Core.is_finite(y) and Core.is_finite(z) then
        return x, y, z
    end
    return nil, nil, nil
end

local function heading(h: string): number?
    local ok, r = call("ENTITY::GET_ENTITY_HEADING", "h->f32", h)
    if ok and Core.is_finite(r) then
        return r
    end
    return nil
end

local function exists(h: string): boolean
    local ok, r = call("ENTITY::DOES_ENTITY_EXIST", "h->b", h)
    return ok and r == true
end

local function model_of(h: string): string?
    local ok, r = call("ENTITY::GET_ENTITY_MODEL", "h->u64", h)
    if ok then
        return Core.normalize_hash(r)
    end
    return nil
end

local function handle_buffer(h: string): buffer
    local b = buffer.create(16)
    buffer.writestring(b, 0, h)
    return b
end

-- One go at taking a vehicle out of the world: it is grabbed for this script first (VISE's
-- ticks run under more than one game script, and the game deletes only what the calling
-- script owns), then the vehicle delete, then the entity delete, then the deferred one.
local function delete_once(h: string): string
    call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", h, true, true)
    local how = "none"
    local ok = call("VEHICLE::DELETE_VEHICLE", "buf->", handle_buffer(h))
    if ok and not exists(h) then
        return "DELETE_VEHICLE"
    end
    ok = call("ENTITY::DELETE_ENTITY", "buf->", handle_buffer(h))
    if ok and not exists(h) then
        return "DELETE_ENTITY"
    end
    ok = call("ENTITY::_DELETE_ENTITY_DEFERRED", "h->", h)
    if ok then
        how = "deferred"
    end
    return how
end

-- Takes a vehicle out of the world and checks on the next world steps that it is gone.
local function remove_vehicle(h: string, what: string)
    if not exists(h) then
        return
    end
    local model = model_of(h)
    local ox, oy, oz = coords(h)
    Five.blips_off_entity(h, what)
    local how = delete_once(h)
    if how == "DELETE_VEHICLE" or how == "DELETE_ENTITY" then
        wlog(what .. " removed (" .. how .. ")")
    else
        wlog(what .. " still there after the deletes (" .. how .. "); trying again")
        table.insert(doomed, { handle = h, tries = 0, what = what, model = model, x = ox, y = oy, z = oz })
    end
end

local function check_doomed()
    for i = #doomed, 1, -1 do
        local d = doomed[i]
        local x, y, z = coords(d.handle)
        local same = exists(d.handle) and model_of(d.handle) == d.model and x ~= nil and d.x ~= nil
            and (x - d.x) ^ 2 + ((y :: number) - d.y) ^ 2 + ((z :: number) - d.z) ^ 2 < 9
        if not same then
            wlog(d.what .. " is gone now")
            table.remove(doomed, i)
        else
            d.tries += 1
            if d.tries > 8 then
                -- the game keeps it: out of sight and out of the way instead
                call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", d.handle, false)
                call("ENTITY::SET_ENTITY_COLLISION", "h,b,b,b->", d.handle, false, false, false)
                call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", d.handle, true)
                if x then
                    call("ENTITY::SET_ENTITY_COORDS", "h,v3,b,b,b,b,f32->", d.handle, x, y, -150, false, false, false, false, 0)
                end
                call("ENTITY::_DELETE_ENTITY_DEFERRED", "h->", d.handle)
                Five.blips_off_entity(d.handle, d.what) -- 0.4.1: its blip went under the map with it
                -- 0.4.1: no longer ours: the game clears it like any parked car it does not need (a mission
                -- vehicle it never would, and every sale the game refused would pile up under the map)
                call("ENTITY::SET_VEHICLE_AS_NO_LONGER_NEEDED", "buf->", handle_buffer(d.handle))
                log(d.what .. " could not be removed (the game keeps it): hidden and moved under the map, left to the game to clear")
                table.remove(doomed, i)
            else
                delete_once(d.handle)
            end
        end
    end
end

-- A message: inside the app while it is drawn, else a small box of our own at the top left
-- (0.3.34; toasts = false: the game's hint box, which stops you moving); the log when VISE can't
-- show the hint box.
local function hint(title: string, body: string)
    if app_is_drawn then
        note_text, note_until = body, clock + 5
        return
    end
    if SETTINGS.toasts then
        toast_title, toast_text, toast_until = title, body, clock + SETTINGS.toast_seconds
        return
    end
    local ok, id = call("VISE::_SHOW_HINT", "buf,buf,f32,u32,u32,u32,u32->i32",
        text_buffer(title), text_buffer(body), 6.0, 0, 0, 0, 0)
    if not ok or id == 0 then
        log(title .. ": " .. body)
    end
end

-- Vehicles near a point, read through an item set. Nil and a reason when the natives refuse.
local function vehicles_near(x: number, y: number, z: number, radius: number): ({ Core.Candidate }?, string?)
    local ok, set = call("ITEMSETS::CREATE_ITEMSET", "b->i32", true)
    if not ok or type(set) ~= "number" or set == 0 or set == -1 then
        return nil, "CREATE_ITEMSET: " .. tostring(set)
    end
    local out: { Core.Candidate } = {}
    local why: string? = nil
    local filled, err = call("ENTITY::_GET_ENTITIES_NEAR_POINT", "v3,f32,i32,i32->i32", x, y, z, radius, set, 2)
    if not filled then
        why = "_GET_ENTITIES_NEAR_POINT: " .. tostring(err)
    else
        local size_ok, n = call("ITEMSETS::GET_ITEMSET_SIZE", "i32->i32", set)
        if not size_ok or type(n) ~= "number" then
            why = "GET_ITEMSET_SIZE: " .. tostring(n)
        else
            for i = 0, math.min(n, 64) - 1 do
                local item_ok, item = call("ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET", "i32,i32->i32", i, set)
                if item_ok then
                    local veh_ok, veh = call("MISC::_GET_VEHICLE_FROM_INDEXED_ITEM", "i32->h", item)
                    if veh_ok and valid(veh) then
                        local vx, vy, vz = coords(veh)
                        local m = model_of(veh)
                        if vx and m then
                            table.insert(out, { handle = veh, hash = m, x = vx, y = vy :: number, z = vz :: number })
                        end
                    end
                end
            end
        end
    end
    call("ITEMSETS::DESTROY_ITEMSET", "i32->", set)
    if why then
        return nil, why
    end
    return out, nil
end

-- ------------------------------------------------------------------ saving

local function write_save(): boolean
    if Five.slot == "save" then
        if Five.gen == nil then
            return false
        end
        local ok, set, why = pcall(vise.gameui.save_set, Five.SAVE_NAME, Five.gen, Core.encode_save(trailers, next_id))
        if ok and set == true then
            dirty = false
            save_timer = 0
            return true
        end
        log_once("saveblob", "could not put the trailers into the story save (" .. tostring(if ok then why else set) .. "); will retry")
        return false
    end
    local ok, stored = pcall(vise.storage.set, STORE_KEY, Core.make_save(trailers, next_id))
    if ok and stored ~= false then
        dirty = false
        save_timer = 0
        return true
    end
    log_once("save", "could not save (" .. tostring(stored) .. "); will retry")
    return false
end

-- ------------------------------------------------------------------ finding vehicles

local function candidate(h: any): Core.Candidate?
    if not valid(h) then
        return nil
    end
    local x, y, z = coords(h)
    local m = model_of(h)
    if x == nil or m == nil then
        return nil
    end
    return { handle = h, hash = m, x = x, y = y :: number, z = z :: number }
end

-- Vehicles of a model near a point, from two lookups: the item set (vehicles_near) and the
-- game's closest-vehicle call, asked with a few of its filter flags (which vehicles each flag
-- lets through is not known for this game). Either may come back empty; both are merged.
local CLOSEST_FLAGS = { 0, 70, 127 }
local function vehicles_at(hash: string, x: number, y: number, z: number, radius: number): { Core.Candidate }
    local lists: { { Core.Candidate } } = {}
    local near, why = vehicles_near(x, y, z, radius)
    if near then
        table.insert(lists, near)
    else
        log_once("itemset", "the item-set lookup failed (" .. tostring(why) .. "); using the closest-vehicle lookup only")
    end
    local closest: { Core.Candidate } = {}
    for _, flags in CLOSEST_FLAGS do
        local ok, h = call("VEHICLE::GET_CLOSEST_VEHICLE", "v3,f32,u64,i32->h", x, y, z, radius, hash, flags)
        if ok then
            local c = candidate(h)
            if c then
                table.insert(closest, c)
            end
        end
    end
    table.insert(lists, closest)
    return Core.merge_candidates(lists)
end

-- ------------------------------------------------------------------ blips

local blip_kind: { [number]: string } = {} -- trailer id -> "entity" (follows it) or "coords" (moved by us)
local blips_to_remove: { { id: number, tries: number } } = {}

-- A sprite setting as the game's 32-bit hash: names are hashed like the game's (joaat).
local function sprite_hash(v: any): number
    if type(v) == "string" and v ~= "" then
        return vise.joaat(v)
    end
    return if type(v) == "number" then v else 0
end

-- 0.4.0: the trailers' own blip style: the sprite in our colours on the game's parked vehicle style
Five.blip_style = function(): number
    if not SETTINGS.blip_custom then
        return SETTINGS.blip_style_hash
    end
    if not Five.style_tried then
        Five.style_tried = true
        local map = if type(vise.gameui) == "table" then vise.gameui.map else nil
        if type(map) == "table" and type(map.style_add) == "function" then
            local ok, st, why = pcall(map.style_add, "trailer", { parent = SETTINGS.blip_style_hash,
                sprite = sprite_hash(SETTINGS.blip_sprite), sprite_color = SETTINGS.blip_sprite_color,
                frame_color = SETTINGS.blip_frame_color })
            if ok and type(st) == "number" and st ~= 0 then
                Five.style = st
                log(string.format("own blip style 0x%08X", st))
            else
                log("own blip style not made (" .. tostring(if ok then why else st) .. "): the game's style")
            end
        end
    end
    return Five.style or SETTINGS.blip_style_hash
end

local function blip_style(id: number)
    local sprite = sprite_hash(SETTINGS.blip_sprite)
    if sprite ~= 0 and Five.style == nil then -- our own style brings the sprite and its colours (0.4.0)
        call("MAP::SET_BLIP_SPRITE", "i32,u32,b->", id, sprite, true)
    end
    for _, m in SETTINGS.blip_modifiers do
        local ok, r = call("MAP::BLIP_ADD_MODIFIER", "i32,u32->b", id, m)
        log_once("mod" .. m, string.format("blip modifier 0x%08X: %s, %s", m, tostring(ok), tostring(r)))
    end
    for _, m in SETTINGS.blip_unmodifiers do
        call("MAP::BLIP_REMOVE_MODIFIER", "i32,u32->b", id, m)
    end
    if SETTINGS.blip_color ~= 0 then
        call("MAP::_BLIP_OVERRIDE_COLOUR", "i32,b,u32->b", id, true, SETTINGS.blip_color)
    end
    call("HUD::SET_BLIP_SCALE", "i32,f32->b", id, 0.9)
end

local WAYPOINT_HIDDEN = 0x17A664B2 -- the modifier the game puts on its waypoint blip while none is set
local blip_far: { [number]: boolean } = {} -- blip id -> the far modifier is on it
local blip_near: { [number]: boolean } = {} -- blip id -> near_modifier is on it (far_blip "range")

local function hide_game_marker(b: number)
    if not blip_far[b] then
        local ok, r = call("MAP::BLIP_ADD_MODIFIER", "i32,u32->b", b, WAYPOINT_HIDDEN)
        blip_far[b] = true
        log_once("farmod", "world marker hidden with the waypoint modifier (" .. tostring(ok) .. ", " .. tostring(r) .. ")")
    end
end

local blip_remove: (number) -> () -- defined below (blip_add can drop a replaced blip)
-- hashes the game's scripts pass when they put a blip on an entity (BLIP_ADD_FOR_ENTITY, 73
-- calls) and when they bind a parked vehicle's blip to the vehicle (_BLIP_SET_ATTACHED_ENTITY)
local ENTITY_BLIP = 0xEA2BE367
local ATTACH_BLIP = 0x48C76438

-- A map blip for a trailer: one that follows the vehicle where the game makes one, otherwise a
-- blip at its position, bound to the trailer (blip_attach) or moved along by follow_step.
local function blip_add(t: Core.Trailer, h: string)
    if not SETTINGS.map_blip or blips[t.id] then
        return
    end
    local ok, id = false, nil
    if SETTINGS.blip_attach then
        -- (style, entity, 0xEA2BE367, 0, zero offset, true): how the game's scripts call it
        -- (up to 0.3.10 the mod passed 0 and false, and the game made no blip)
        ok, id = call("MAP::BLIP_ADD_FOR_ENTITY", "u32,h,u32,i32,v3,b->i32", Five.blip_style(), h,
            ENTITY_BLIP, 0, 0, 0, 0, true)
        log_once("entityblip", "blip on the trailer itself: " .. tostring(ok) .. ", " .. tostring(id))
    end
    if ok and type(id) == "number" and id ~= 0 then
        blip_kind[t.id] = "entity"
    else
        local x, y, z = coords(h)
        if x == nil then
            x, y, z = t.x, t.y, t.z
        end
        ok, id = call("MAP::BLIP_ADD_FOR_COORDS", "u32,v3->i32", Five.blip_style(), x, y, z)
        if not ok or type(id) ~= "number" or id == 0 then
            log_once("blip", "the game made no map blip for a trailer (" .. tostring(id) .. ")")
            return
        end
        blip_kind[t.id] = "coords"
        if SETTINGS.blip_attach then
            -- (blip, entity, 0x48C76438, 0, true) as the game's scripts bind a parked vehicle's
            -- blip to it; it may hand back a new handle for the blip
            local aok, nid = call("MAP::_BLIP_SET_ATTACHED_ENTITY", "i32,h,u32,i32,b->i32", id, h, ATTACH_BLIP, 0, true)
            log_once("attach", "blip bound to the trailer: " .. tostring(aok) .. ", " .. tostring(nid) .. " (blip was " .. tostring(id) .. ")")
            if aok and type(nid) == "number" and nid ~= 0 then
                if nid ~= id then
                    local eok, ex = call("MAP::DOES_BLIP_EXIST", "i32->b", id)
                    if eok and ex == true then
                        blip_remove(id)
                    end
                    id = nid
                end
                blip_kind[t.id] = "entity"
            end
        end
        if blip_kind[t.id] == "coords" then
            log_once("blipkind", "trailer blips are placed at their position and moved along")
        end
    end
    blip_style(id)
    blips[t.id] = id
    if not SETTINGS.game_marker then
        hide_game_marker(id)
    end
end

local function remove_blip_once(id: number): boolean
    local b = buffer.create(4)
    buffer.writei32(b, 0, id)
    local ok = call("MAP::REMOVE_BLIP", "buf->", b)
    return ok and buffer.readi32(b, 0) == 0
end

-- REMOVE_BLIP works only under the game script that made the blip, and VISE's ticks can run
-- under another one: a blip that stays is tried again on the next world steps.
function blip_remove(id: number)
    if not remove_blip_once(id) then
        table.insert(blips_to_remove, { id = id, tries = 0 })
    end
end

-- Every blip still on a vehicle that goes (0.4.1): a sold trailer the game kept took its blip under the map.
Five.blips_off_entity = function(h: string, what: string)
    local last, n = 0, 0
    for _ = 1, 4 do
        local ok, id = call("MAP::GET_BLIP_FROM_ENTITY", "h->i32", h)
        if not ok or type(id) ~= "number" or id == 0 or id == last then
            break
        end
        last, n = id, n + 1
        blip_remove(id)
    end
    if n > 0 then
        wlog(string.format("%s: %d blip(s) still on it, taken off", what, n))
    end
end

local function blip_drop(tid: number)
    local b = blips[tid]
    if b then
        blip_remove(b)
        blips[tid] = nil
        blip_kind[tid] = nil
    end
end

local function retry_blips()
    for i = #blips_to_remove, 1, -1 do
        local r = blips_to_remove[i]
        r.tries += 1
        if remove_blip_once(r.id) or r.tries > 40 then
            if r.tries > 40 then
                log(string.format("blip %d would not go (40 tries)", r.id))
            end
            table.remove(blips_to_remove, i)
        end
    end
end

-- ------------------------------------------------------------------ spawning

local function taken_handles(): { [string]: boolean }
    local t: { [string]: boolean } = {}
    for _, h in live do
        t[h] = true
    end
    return t
end

local function release_model(hash: string)
    call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", hash)
end

local function where(c: { x: number, y: number, z: number }): string
    return string.format("%.1f, %.1f, %.1f", c.x, c.y, c.z)
end

-- Makes a trailer count as the player's own: not stolen, so hitching it is no crime. The game
-- can set the stolen flag again when the trailer is hitched, so own_step repeats this near you.
local function make_ours(h: string)
    call("VEHICLE::SET_VEHICLE_HAS_BEEN_OWNED_BY_PLAYER", "h,b->", h, true)
    call("VEHICLE::SET_VEHICLE_IS_STOLEN", "h,b->", h, false)
    call("VEHICLE::SET_VEHICLE_INFLUENCES_WANTED_LEVEL", "h,b->", h, false)
    call("VEHICLE::SET_VEHICLE_IS_WANTED", "h,b->", h, false)
end

-- The pickup beside a new trailer (defined with the delivery spots, further down).
local escort_start: (Core.Trailer, string) -> ()
local escort_step: (number) -> ()

local function finish_job(handle: string?, why: string?)
    local j = job
    job = nil
    if j == nil then
        return
    end
    release_model(j.trailer.hash)
    if handle then
        call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", handle, true, true)
        live[j.trailer.id] = handle
        make_ours(handle)
        retry_at[j.trailer.id] = nil
        blip_add(j.trailer, handle)
        if j.announce then
            if SETTINGS.arrival_hint then
                hint(Core.tr("app"), Core.tr("arrived", Core.trailer_name(j.trailer)))
            end
            if not j.on_site then
                escort_start(j.trailer, handle)
            end
        end
    else
        retry_at[j.trailer.id] = clock + 30
        log(j.trailer.name .. " #" .. j.trailer.id .. " could not be put in the world: " .. tostring(why))
        if j.announce then
            hint(Core.tr("app"), Core.tr("failed"))
        end
    end
end

-- fresh: a new delivery (bought, or "Zu mir liefern"); otherwise an owned trailer coming back
-- near its saved spot, which first looks for it still in the world (after a save load or a
-- script reload the game may still have it) and takes that one over.
-- on_site: bought at the trader, who stands right there: no pickup brings it.
local function start_job(t: Core.Trailer, fresh: boolean, on_site: boolean?)
    job = { trailer = t, phase = if fresh then "load" else "adopt", time = 0.0, poll = 0.0,
        before = {}, before_list = {}, announce = fresh, on_site = on_site == true }
end

local leaving_step: () -> ()
local courier_unload: () -> ()
local courier_forget: () -> ()

local function step_job(dt: number)
    local j = job
    if j == nil then
        return
    end
    j.time += dt
    j.poll -= dt
    local t: Core.Trailer = j.trailer
    local tag = t.name .. " #" .. t.id

    if j.phase == "adopt" then
        local c = Core.nearest_of_model(vehicles_at(t.hash, t.x, t.y, t.z, ADOPT_RADIUS), t.hash, taken_handles(),
            t.x, t.y, t.z, ADOPT_RADIUS)
        if c then
            wlog(tag .. " was still in the world at " .. where(c) .. "; taken over")
            j.announce = false
            finish_job(c.handle, nil)
            return
        end
        wlog(tag .. " not in the world near " .. where(t) .. "; putting it there")
        j.phase = "load"
        j.time = 0
        return
    end

    if j.phase == "load" then
        if j.poll > 0 then
            return
        end
        j.poll = 0.25
        call("STREAMING::REQUEST_COLLISION_AT_COORD", "v3->", t.x, t.y, t.z)
        call("STREAMING::REQUEST_MODEL", "u64->", t.hash)
        local ok, loaded = call("STREAMING::HAS_MODEL_LOADED", "u64->b", t.hash)
        if ok and loaded == true then
            j.phase = "submit"
            j.time = 0
        elseif j.time > 15 then
            finish_job(nil, "model did not load")
        end
        return
    end

    if j.phase == "submit" then
        if not j.scanned then
            j.scanned = true
            j.before_list = vehicles_at(t.hash, t.x, t.y, t.z, 15.0)
            for _, c in j.before_list do
                j.before[c.handle] = true
            end
        end
        local ok, r = call("VISE::_CREATE_VEHICLE", "u64,v3,f32->i32", t.hash, t.x, t.y, t.z, t.heading)
        if not ok then
            finish_job(nil, "VISE::_CREATE_VEHICLE: " .. tostring(r))
        elseif r == 1 then
            wlog(tag .. ": the game took the request at " .. where(t) .. " (" .. #j.before_list
                .. " vehicles of the model there before)")
            j.phase = "find"
            j.time = 0
            j.poll = 0.2
        elseif r == 0 then
            if j.time > 5 then
                finish_job(nil, "the game's vehicle queue stayed busy")
            end
        else
            finish_job(nil, "the game refused the vehicle (" .. tostring(r) .. ")")
        end
        return
    end

    if j.phase == "find" then
        if j.poll > 0 then
            return
        end
        j.poll = 0.2
        local cands = vehicles_at(t.hash, t.x, t.y, t.z, FIND_RADIUS + 2)
        local h = Core.pick_new_vehicle(cands, t.hash, j.before, taken_handles(), t.x, t.y, t.z, FIND_RADIUS,
            j.before_list)
        if h then
            local c = candidate(h)
            wlog(tag .. " found in the world" .. (if c then " at " .. where(c) else ""))
            finish_job(h, nil)
        elseif j.time > 6 then
            finish_job(nil, "no new trailer of the model within " .. FIND_RADIUS .. " m of its spot ("
                .. #cands .. " of the model near it)")
        end
    end
end

-- ------------------------------------------------------------------ world

-- Takes a trailer of ours out of the world. search: also when we hold no handle for it, look
-- at its saved spot for a vehicle of its model (selling or fetching one the game kept without
-- us knowing it, for example after a failed take-over).
local function take_out(t: Core.Trailer, search: boolean?)
    blip_drop(t.id)
    local h = live[t.id]
    live[t.id] = nil
    local tag = t.name .. " #" .. t.id
    if h and exists(h) then
        remove_vehicle(h, tag)
        return
    end
    if search then
        local c = Core.nearest_of_model(vehicles_at(t.hash, t.x, t.y, t.z, ADOPT_RADIUS), t.hash, taken_handles(),
            t.x, t.y, t.z, ADOPT_RADIUS)
        if c then
            remove_vehicle(c.handle, tag .. " (found at its saved spot)")
        else
            wlog(tag .. ": nothing of the model at its saved spot to remove")
        end
    end
end

-- Reads positions of trailers in the world; forgets ones the game no longer has.
local function track()
    for id, h in live do
        local t = Core.find_trailer(trailers, id)
        if t == nil or not exists(h) or model_of(h) ~= t.hash then
            live[id] = nil
            blip_drop(id)
            wlog("trailer #" .. id .. " left the world (the game took it out)")
        else
            local x, y, z = coords(h)
            local hd = heading(h)
            if x and Core.update_position(t, x, y :: number, z :: number, hd or t.heading, SETTINGS.min_move) then
                dirty = true
            end
        end
    end
end

-- Every tick: the map blip (and with it the game's marker in the world) moves with its trailer.
-- Four times a second: trailers near you are kept as yours, and the world marker of trailers
-- farther than world_marker_range is hidden (far_blip says how).
local own_timer = 0.0
local blip_last: { [number]: { number } } = {}
local stolen_said = false

-- The first seconds of a blip: the focus ring the game gives a new one is taken off (several
-- times, in case the game puts it on a moment after the blip is made).
local blip_fresh: { [number]: number } = {} -- blip id -> times left
local function unfocus_step(b: number)
    -- taken off four times a second for as long as the blip lives; logged when the game put it
    -- back after the first seconds (then it is not the blip being new that puts it on)
    local n = (blip_fresh[b] or 0) + 1
    blip_fresh[b] = n
    for _, m in SETTINGS.blip_unmodifiers do
        local ok, r = call("MAP::BLIP_REMOVE_MODIFIER", "i32,u32->b", b, m)
        if ok and r == true then
            if n <= 12 then
                log_once("unmod" .. m, string.format("blip modifier 0x%08X was on a new blip: taken off", m))
            else
                log_once("remod" .. m, string.format("blip modifier 0x%08X came back after %d s: taken off again", m, n // 4))
            end
        end
    end
end

local function far_step(t: Core.Trailer, h: string, d: number)
    local mode = SETTINGS.far_blip
    local far = d > SETTINGS.world_marker_range
    local b = blips[t.id]
    if not SETTINGS.game_marker then
        far, mode = true, "modifier"
    end
    if mode == "keep" or not SETTINGS.map_blip then
        return
    end
    if mode == "remove" then
        if far and b then
            blip_drop(t.id)
        elseif not far and b == nil then
            blip_add(t, h)
        end
        return
    end
    if b == nil then
        return
    end
    if mode == "range" then
        -- switched a little beyond the range (the modifier's own fade does the edge), with 5 m
        -- between on and off so moving about there does not switch it back and forth
        if not blip_near[b] and d < SETTINGS.world_marker_range + 10 then
            local ok, r = call("MAP::BLIP_ADD_MODIFIER", "i32,u32->b", b, SETTINGS.near_modifier)
            blip_near[b] = true
            log_once("nearmod", "world marker range raised while near (" .. tostring(ok) .. ", " .. tostring(r) .. ")")
        elseif blip_near[b] and d > SETTINGS.world_marker_range + 15 then
            call("MAP::BLIP_REMOVE_MODIFIER", "i32,u32->b", b, SETTINGS.near_modifier)
            blip_near[b] = nil
        end
        return
    end
    if far then
        hide_game_marker(b)
    elseif not far and blip_far[b] then
        call("MAP::BLIP_REMOVE_MODIFIER", "i32,u32->b", b, WAYPOINT_HIDDEN)
        blip_far[b] = nil
    end
end

local function follow_step(dt: number)
    own_timer += dt
    local slow = own_timer >= 0.25
    if slow then
        own_timer = 0
    end
    local px, py, pz
    if slow then
        local ped = player_ped()
        if ped then
            px, py, pz = coords(ped)
        end
    end
    for id, h in live do
        local b = blips[id]
        local follow = b ~= nil and blip_kind[id] == "coords"
        if follow or (slow and px) then
            local x, y, z = coords(h)
            if x then
                if follow then
                    local l = blip_last[b]
                    if l == nil or (x - l[1]) ^ 2 + ((y :: number) - l[2]) ^ 2 + ((z :: number) - l[3]) ^ 2 > 0.0025 then
                        call("MAP::SET_BLIP_COORDS", "i32,v3->b", b, x, y, z)
                        blip_last[b] = { x, y :: number, z :: number }
                    end
                end
                if slow and px then
                    local d = math.sqrt((x - px) ^ 2 + ((y :: number) - (py :: number)) ^ 2
                        + ((z :: number) - (pz :: number)) ^ 2)
                    local t = Core.find_trailer(trailers, id)
                    if t then
                        far_step(t, h, d)
                        local b = blips[id]
                        if b then
                            unfocus_step(b)
                        end
                    end
                    if d < 50 then
                        if not stolen_said then
                            local ok, st = call("VEHICLE::IS_VEHICLE_STOLEN", "h->b", h)
                            if ok and st == true then
                                stolen_said = true
                                wlog("a trailer of yours was marked as stolen by the game; set back to yours")
                            end
                        end
                        make_ours(h)
                    end
                end
            end
        end
    end
end

-- ------------------------------------------------------------------ finding a blip picture

-- Likely names of a trailer (or vehicle) blip picture. The game keeps only their hashes, so
-- which exist can be seen only on its map.
-- Blip styles to compare (names found in the game's style table), each with the car picture.
-- Of 28 picture names tried, only BLIP_CAR and BLIP_GARAGE drew one.
local PROBE_NAMES = { "BLIP_STYLE_WAYPOINT", "BLIP_STYLE_PERSONAL_VEHICLE", "BLIP_STYLE_CAR", "BLIP_STYLE_LOCATION",
    "BLIP_STYLE_OBJECTIVE_MINOR", "BLIP_STYLE_PROPERTY", "BLIP_STYLE_GARAGE", "BLIP_STYLE_TRACKING" }
local probe_blips: { number } = {}
local probe_done = false
local function probe_step()
    if probe_done or not SETTINGS.blip_probe then
        return
    end
    local ped = player_ped()
    if ped == nil then
        return
    end
    local x, y, z = coords(ped)
    if x == nil then
        return
    end
    probe_done = true
    log("blip probe: " .. #PROBE_NAMES .. " test blips east of you, 40 m apart (1 is the nearest)")
    for i, name in PROBE_NAMES do
        local ok, id = call("MAP::BLIP_ADD_FOR_COORDS", "u32,v3->i32", vise.joaat(name), x + 40 * i, y, z)
        if ok and type(id) == "number" and id ~= 0 then
            call("MAP::SET_BLIP_SPRITE", "i32,u32,b->", id, vise.joaat("BLIP_CAR"), true)
            table.insert(probe_blips, id)
            log(string.format("blip probe %d (%d m east): %s", i, 40 * i, name))
        end
        if not ok or type(id) ~= "number" or id == 0 then
            log(string.format("blip probe %d: %s made no blip (%s)", i, name, tostring(id)))
        end
    end
end

-- 0.3.41 test: the two questions the game's trunk scripts ask (shared: func_726ADD), once per handle
-- one local only: the main chunk is near Luau's 200-local limit
local InvProbe = { seen = {} :: { [string]: boolean } }
function InvProbe.one(h: string, what: string)
    if not SETTINGS.inventory_probe or InvProbe.seen[h] then
        return
    end
    InvProbe.seen[h] = true
    local cok, can = call("INVENTORY::_INVENTORY_CAN_VEHICLE_HAVE_INVENTORY", "h->b", h)
    local iok, id = call("INVENTORY::_INVENTORY_GET_INVENTORY_ID_FROM_VEHICLE", "h->i32", h)
    local mok, model = call("ENTITY::GET_ENTITY_MODEL", "h->u64", h)
    log(string.format("inventory probe: %s (model %s): can have an inventory %s, inventory id %s",
        what, if mok then string.format("%08X", tonumber(model) or 0) else "?",
        if cok then tostring(can) else "error " .. tostring(can),
        if iok then tostring(id) else "error " .. tostring(id)))
end

-- 0.3.42 test: the trunk storage action on a trailer. Two layouts from the game's scripts: 1 = the one
-- that registers 0xE7298C29 (0xE47A9882: entity at +0x10, kind 1), 2 = the common one (entity at +0x00, kind 2).
InvProbe.reg = {} :: { [number]: { id: number, h: string } }
InvProbe.last = ""
InvProbe.since = 0
function InvProbe.register(tid: number, h: string)
    if not SETTINGS.storage_probe or InvProbe.reg[tid] or next(InvProbe.reg) ~= nil then
        return -- one trailer at a time
    end
    for layout = 1, 2 do
        local ent = buffer.create(0x30)
        buffer.writestring(ent, if layout == 1 then 0x10 else 0x00, h)
        buffer.writei32(ent, 0x24, layout)
        local act = buffer.create(0x70)
        buffer.writeu32(act, 0x04, 0xC9384E7F)
        buffer.writeu32(act, 0x60, 0xE7298C29)
        local ok, id = call("PLAYER::_REGISTER_ENTITY_INTERACTION", "buf,buf->i32", ent, act)
        log(string.format("storage probe: trailer #%d, layout %d: %s", tid, layout,
            if ok then "interaction " .. tostring(id) else "error " .. tostring(id)))
        if ok and type(id) == "number" and id ~= 0 and id ~= -1 then
            -- 0.3.43: words and the grant, as the trader's prompt has them (0.3.42 showed nothing)
            local tok, terr = call("VISE::_SET_INTERACTION_PROMPT_TEXT", "i32,buf->", id, text_buffer("Lagern (Test)"))
            local gok, gerr = call("PLAYER::_GRANT_INTERACTION", "i32->", id)
            log(string.format("storage probe: words %s, grant %s", if tok then "set" else tostring(terr),
                if gok then "given" else tostring(gerr)))
            InvProbe.reg[tid] = { id = id, h = h }
            return
        end
    end
    InvProbe.reg[tid] = { id = 0, h = h } -- tried: not again
end
function InvProbe.unregister(tid: number)
    local r = InvProbe.reg[tid]
    if r and r.id ~= 0 then
        call("PLAYER::_UNREGISTER_STANDALONE_INTERACTION", "i32->", r.id)
        log(string.format("storage probe: trailer #%d, interaction %d taken off", tid, r.id))
    end
    InvProbe.reg[tid] = nil
end
function InvProbe.watch(dt: number)
    InvProbe.since += dt
    if not SETTINGS.storage_probe or next(InvProbe.reg) == nil or InvProbe.since < 0.5 then
        return
    end
    InvProbe.since = 0
    local _, ent = call("PLAYER::_GET_STORED_INTERACTION_ENTITY", "->h")
    local _, active = call("PLAYER::_GET_LOCAL_PLAYER_INTERACTION_ACTIVE", "u32->b", 0xE7298C29)
    local which = "none"
    if type(ent) == "string" and exists(ent) then
        which = "another entity"
        for tid, r in InvProbe.reg do
            if r.h == ent then
                which = "trailer #" .. tid
            end
        end
    end
    local done = "?"
    for _, r in InvProbe.reg do
        if r.id ~= 0 then
            local dok, d = call("PLAYER::_GET_HAS_INTERACTION_BEEN_COMPLETED", "i32->b", r.id)
            done = if dok then tostring(d) else "error"
        end
    end
    local now = string.format("stored interaction entity: %s, storage action active: %s, pressed: %s", which,
        tostring(active), done)
    if now ~= InvProbe.last then
        InvProbe.last = now
        log("storage probe: " .. now)
    end
end

-- 0.3.45 test, reads only: an inventory's items as the game's trunk scripts read them (shared 292612,
-- 693300): a container (the guid at slot 1 or the character root), its children in a slot, each child's
-- 64-byte record (+0 guid, +0x10 item hash, +0x24 its slot) and quantity, one level deeper too.
InvProbe.SLOTS = { 0x23C538BE, 0x5E21B84F, 0x2A0DE6F6, 0x42ED18B0, 0x334BDC73, 0x4161789E, 0x487186BE, 0x56FC23D3,
    0x69D54985, 0x7A26EA28, 0x0082F6E2, 0xF2B8DB4E, 0xA4F5BFC9, 0xB566E0AB, 0xE2F17C38, 0x018917F9 }
InvProbe.listed = {} :: { [string]: string }
InvProbe.list_since = 0
InvProbe.beat = 0
InvProbe.last_veh = nil :: string?
InvProbe.send_dump = nil :: ((string, string?) -> ())?
function InvProbe.children(inv: number, parent: buffer, slot: number, depth: number, out: { string })
    local ok, n = call("INVENTORY::INVENTORY_GET_CHILDREN_IN_SLOT_COUNT", "i32,buf,u32->i32", inv, parent, slot)
    if not ok or type(n) ~= "number" or n <= 0 then
        return
    end
    table.insert(out, string.format("%s[%08X: %d]", string.rep(" ", depth * 2), slot, n))
    for i = 0, math.min(n, 30) - 1 do
        local rec = buffer.create(64)
        local iok, got = call("INVENTORY::_INVENTORY_GET_CHILDREN_IN_SLOT_ITEM", "i32,buf,u32,i32,buf->b", inv, parent, slot, i, rec)
        if iok and got == true then
            local guid = buffer.create(16)
            buffer.copy(guid, 0, rec, 0, 16)
            local qok, q = call("INVENTORY::_INVENTORY_GET_ITEM_QUANTITY_WITH_GUID", "i32,buf,b->i32", inv, guid, false)
            table.insert(out, string.format("%s  item %08X x%s (slot %08X)", string.rep(" ", depth * 2),
                buffer.readu32(rec, 0x10), if qok then tostring(q) else "?", buffer.readu32(rec, 0x24)))
            if depth < 3 then
                for _, sl in InvProbe.SLOTS do
                    InvProbe.children(inv, guid, sl, depth + 1, out)
                end
            end
        else
            table.insert(out, string.format("%s  item %d: no record (%s)", string.rep(" ", depth * 2), i, tostring(got)))
        end
    end
end
function InvProbe.list(inv: number, what: string)
    local out: { string } = {}
    local seen_guid: { [string]: boolean } = {}
    for at = 0, 3 do
        local g = buffer.create(16)
        local ok1, got = call("INVENTORY::_INVENTORY_FIND_GUID_AT_SLOT", "i32,i32,buf->b", inv, at, g)
        local key = buffer.tostring(g)
        if ok1 and got == true and not seen_guid[key] then
            seen_guid[key] = true
            local n0 = #out
            table.insert(out, string.format("under the item at index %d:", at))
            for _, sl in InvProbe.SLOTS do
                InvProbe.children(inv, g, sl, 0, out)
            end
            if #out == n0 + 1 then
                out[#out] = string.format("item at index %d: none of the slots", at)
            end
        end
    end
    local root = buffer.create(16)
    local okr, isr = call("INVENTORY::_INVENTORY_GET_CHARACTER_ROOT_GUID", "i32,buf->b", inv, root)
    if okr and isr == true then
        table.insert(out, "under the character root:")
        for _, sl in InvProbe.SLOTS do
            InvProbe.children(inv, root, sl, 0, out)
        end
    end
    local text = table.concat(out, "|")
    if InvProbe.listed[what] ~= text then
        InvProbe.listed[what] = text
        log(string.format("inventory list: %s (inventory %d):", what, inv))
        for _, line in out do
            log("inventory list:   " .. line)
        end
    end
end
function InvProbe.list_step(ped: string, dt: number)
    InvProbe.list_since += dt
    if not SETTINGS.inventory_list or InvProbe.list_since < 10 then
        return
    end
    InvProbe.list_since = 0
    local pok, pinv = call("INVENTORY::_INVENTORY_GET_INVENTORY_ID_FROM_PED", "h->i32", ped)
    if pok and type(pinv) == "number" and pinv ~= -1 then
        InvProbe.list(pinv, "you")
    end
    local seen = {}
    for id, h in live do
        do
            call("INVENTORY::_INVENTORY_CAN_VEHICLE_HAVE_INVENTORY", "h->b", h)
            local ok, vinv = call("INVENTORY::_INVENTORY_GET_INVENTORY_ID_FROM_VEHICLE", "h->i32", h)
            if ok and type(vinv) == "number" and vinv ~= -1 then
                InvProbe.list(vinv, "trailer #" .. id)
            end
            table.insert(seen, "trailer #" .. id .. " inventory " .. tostring(vinv))
        end
    end
    local vok, now_veh = call("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
    if vok and type(now_veh) == "string" and exists(now_veh) then
        InvProbe.last_veh = now_veh
    end
    local veh = InvProbe.last_veh
    InvProbe.beat += 1
    if InvProbe.beat % 4 == 1 then
        log(string.format("inventory list: pass %d, you: inventory %s, %s, last vehicle: %s", InvProbe.beat, tostring(pinv),
            if #seen > 0 then table.concat(seen, ", ") else "no trailer loaded", if veh then "kept" else "none yet"))
    end
    if SETTINGS.plugin_item_dump and InvProbe.send_dump and InvProbe.beat % 4 == 2 then
        local other: string? = nil
        if InvProbe.beat % 8 == 2 then
            other = if veh and exists(veh) then veh else nil
        else
            for _, h in live do
                other = h
                break
            end
        end
        InvProbe.send_dump(ped, other)
    end
    if veh and exists(veh) then
        local ok, vinv = call("INVENTORY::_INVENTORY_GET_INVENTORY_ID_FROM_VEHICLE", "h->i32", veh)
        if ok and type(vinv) == "number" and vinv ~= -1 then
            InvProbe.list(vinv, "your last vehicle")
        end
    end
end

-- 0.3.49: the trailer's storage. The game gives a trailer a trunk like a car's (its inventory: the item at index 0,
-- in slot 23C538BE a trunk container whose kind says how many bags fit, one bag per bag slot), but no prompt for
-- it. You carry bags in a holder (slot 5E21B84F of your inventory's item at index 0; two bag slots). A bag's goods
-- are its children in E2F17C38 and move with it. Moving a bag between your inventory and the trailer's is
-- the game's own transfer (as its scripts do, shared 965334). From the game's item database (catalog_sp).
local Storage = {
    TRUNK = 0x23C538BE,
    TRUNK_SLOTS = { 0x334BDC73, 0x4161789E, 0x487186BE, 0x56FC23D3, 0x69D54985, 0x7A26EA28, 0x0082F6E2, 0xF2B8DB4E,
        0xA4F5BFC9, 0xB566E0AB },
    SPACES = { [0x95BFFB5E] = 0, [0x37055C7C] = 2, [0x53511513] = 4, [0xB23CEF66] = 4, [0xD9F82267] = 6,
        [0x151E18AE] = 8, [0xC6986959] = 10 },
    HOLDER = 0x5E21B84F,
    HOLDER_SLOTS = { 0x2A0DE6F6, 0x42ED18B0 },
    GOODS = 0xE2F17C38,
    NEAR = 6.0,
}
-- The children of parent in slot: their guid (16 bytes), item kind and quantity.
function Storage.kids(inv: number, parent: buffer, slot: number): { { guid: buffer, hash: number, qty: number } }
    local out = {}
    local ok, n = call("INVENTORY::INVENTORY_GET_CHILDREN_IN_SLOT_COUNT", "i32,buf,u32->i32", inv, parent, slot)
    if not ok or type(n) ~= "number" or n <= 0 then
        return out
    end
    for i = 0, math.min(n, 30) - 1 do
        local rec = buffer.create(64)
        local iok, got = call("INVENTORY::_INVENTORY_GET_CHILDREN_IN_SLOT_ITEM", "i32,buf,u32,i32,buf->b", inv, parent, slot, i, rec)
        if iok and got == true then
            local guid = buffer.create(16)
            buffer.copy(guid, 0, rec, 0, 16)
            local qok, q = call("INVENTORY::_INVENTORY_GET_ITEM_QUANTITY_WITH_GUID", "i32,buf,b->i32", inv, guid, false)
            table.insert(out, { guid = guid, hash = buffer.readu32(rec, 0x10), qty = if qok and type(q) == "number" then q else 1 })
        end
    end
    return out
end
-- The first child in slot of one of the inventory's top items (index 0 to 3).
function Storage.top_child(inv: number, slot: number): { guid: buffer, hash: number, qty: number }?
    for at = 0, 3 do
        local g = buffer.create(16)
        local ok, got = call("INVENTORY::_INVENTORY_FIND_GUID_AT_SLOT", "i32,i32,buf->b", inv, at, g)
        if ok and got == true then
            local k = Storage.kids(inv, g, slot)
            if k[1] then
                return k[1]
            end
        end
    end
    return nil
end
-- The bags under parent, one per slot: { slot, guid, goods (their quantities added up) }.
function Storage.bags(inv: number, parent: buffer, slots: { number }, max: number)
    local out = {}
    for i, sl in slots do
        if i > max then
            break
        end
        local b = Storage.kids(inv, parent, sl)[1]
        if b then
            local goods, value = 0, 0
            for _, g in Storage.kids(inv, b.guid, Storage.GOODS) do
                goods += g.qty
                value += g.qty * (Core.GOODS_PRICE[g.hash] or 0)
            end
            table.insert(out, { slot = sl, guid = b.guid, goods = goods, value = value })
        end
    end
    return out
end
function Storage.near(t: Core.Trailer): boolean
    local h = live[t.id]
    local ped = player_ped()
    if h == nil or ped == nil or not exists(h) then
        return false
    end
    local px, py = coords(ped)
    local x, y = coords(h)
    return px ~= nil and x ~= nil and Core.dist2d(px, py :: number, x, y :: number) <= Storage.NEAR
end
-- What is where now, or nil and the text key that says why not.
function Storage.state(t: Core.Trailer): (any, string?)
    local h = live[t.id]
    local ped = player_ped()
    if h == nil or ped == nil or not Storage.near(t) then
        return nil, "storage_far"
    end
    local pok, pinv = call("INVENTORY::_INVENTORY_GET_INVENTORY_ID_FROM_PED", "h->i32", ped)
    call("INVENTORY::_INVENTORY_CAN_VEHICLE_HAVE_INVENTORY", "h->b", h)
    local tok, tinv = call("INVENTORY::_INVENTORY_GET_INVENTORY_ID_FROM_VEHICLE", "h->i32", h)
    if not pok or not tok or type(pinv) ~= "number" or type(tinv) ~= "number" or pinv == -1 or tinv == -1 then
        return nil, "storage_none"
    end
    local trunk = Storage.top_child(tinv, Storage.TRUNK)
    local spaces = if trunk then Storage.SPACES[trunk.hash] or 2 else 0
    local entry = Core.catalog_entry(t.hash)
    local want = if entry then SETTINGS.storage_spaces[entry.model] else nil
    if type(want) == "number" then
        spaces = math.clamp(math.floor(want), 0, #Storage.TRUNK_SLOTS) -- 0.3.63: as set for its model
    end
    if trunk == nil or spaces <= 0 then
        return nil, "storage_none"
    end
    local holder = Storage.top_child(pinv, Storage.HOLDER)
    return {
        pinv = pinv, tinv = tinv, trunk = trunk.guid, spaces = spaces,
        stored = Storage.bags(tinv, trunk.guid, Storage.TRUNK_SLOTS, #Storage.TRUNK_SLOTS),
        holder = if holder then holder.guid else nil,
        carried = if holder then Storage.bags(pinv, holder.guid, Storage.HOLDER_SLOTS, 2) else {},
    }, nil
end
-- The first of slots under parent that holds no bag, or nil.
function Storage.free_slot(inv: number, parent: buffer, slots: { number }, max: number): number?
    for i, sl in slots do
        if i > max then
            break
        end
        if #Storage.kids(inv, parent, sl) == 0 then
            return sl
        end
    end
    return nil
end
-- The game's transfer of one item (and what it holds) from one inventory into a slot of another.
function Storage.move(src: number, dst: number, guid: buffer, parent: buffer, slot: number): boolean
    local where = buffer.create(32)
    buffer.copy(where, 0, parent, 0, 16)
    buffer.writeu32(where, 0x10, slot)
    local out = buffer.create(32)
    local ok, done = call("INVENTORY::_INVENTORY_TRANSFER_ITEM", "i32,i32,buf,u64,buf,u32,buf->b", src, dst, guid, 1,
        where, slot, out)
    log(string.format("storage: transfer %d -> %d into slot %08X: %s %s", src, dst, slot, tostring(ok), tostring(done)))
    return ok and done == true
end
-- 0.3.52: the bag you see, as at a car's trunk. The game's own trunk route (gamemodes 238820 take, 296890 stow):
-- the vehicle is given the bag to hand out (_SET_EXTRA_ITEM_FOR_ENTITY), then the player's storage task plays
-- the animation; the game makes the bag object itself and hangs it on you. Its scripts then move the item, but
-- only for a vehicle of yours; for the trailer this app moves it and ties the object to it. Making an object
-- ourselves crashed the game (0.3.50); keeping it hidden lost it on a reload (0.3.51).
Storage.CARRY = { [0x2A0DE6F6] = 0x831E3BE5, [0x42ED18B0] = 0xC9843C43 } -- holder slot -> where it hangs
Storage.BAG_MODEL = 0xCC8B2EC5037E818D
Storage.anim = nil :: any -- { kind = "take" | "put", t, bag guid, slot, obj, since, seen }
Storage.ZERO16 = buffer.create(16)
function Storage.task(h: string, kind: number, obj: string?): boolean
    local ped = player_ped()
    if ped == nil then
        return false
    end
    local ia = buffer.create(0x60)
    buffer.writeu32(ia, 0, SETTINGS.trunk_flags) -- 0.3.57: 0x2 = the task at once (engine 0x1444D60B0)
    buffer.writeu32(ia, 4, kind)
    buffer.writestring(ia, 0x10, h)
    -- 0.3.56: where to go, the game's target {+0 entity, +0x10 vector, +0x20 int, +0x24 kind}: 2 = the vehicle
    -- and 5 = a bone of it both walked you to the trailer's middle (0.3.54, 0.3.55); 3 = the vehicle with an
    -- offset, here behind its back
    local d = Storage.trunk.back[tonumber(model_of(h) or "0") or 0] or 2.5
    buffer.writef32(ia, 0x20, 0)
    buffer.writef32(ia, 0x24, -(d + SETTINGS.trunk_stand))
    buffer.writef32(ia, 0x28, 0)
    buffer.writei32(ia, 0x34, 3)
    buffer.writef32(ia, 0x54, 1.0) -- walk speed (smashandgrab sets it)
    local dok, dx, dy, dz = call("VEHICLE::_GET_VEHICLE_DOORWAY_POSITION", "h,i32->v3", h, 1)
    local bx, by = Storage.trunk.back_of(h)
    local tx, ty = coords(h)
    local far_mid, far_back = -1, -1
    if dok and Core.is_finite(dx) and bx and tx then
        far_mid = Core.dist2d(dx, dy, tx, ty :: number)
        far_back = Core.dist2d(dx, dy, bx, by :: number)
    end
    log(string.format("storage: the trailer's rear doorway: %.1f m from its middle, %.1f m from its back (z %s); "
        .. "the animation goes %.1f m behind its middle", far_mid, far_back, tostring(dz), d + SETTINGS.trunk_stand))
    if obj then
        buffer.writestring(ia, 0x44, obj)
    end
    local ok, r = call("TASK::_TASK_VEHICLE_STORAGE_INTERACTION", "h,buf->b", ped, ia)
    log(string.format("storage: the game's trunk animation (%s): %s %s", if kind == 2 then "take" else "stow",
        tostring(ok), tostring(r)))
    return ok and r == true
end
-- 0.3.55: a bone at the trailer's back for the animation to walk you to (the game's boot bones, then others)
function Storage.back_bone(h: string): number?
    for _, name in SETTINGS.trunk_bones do
        local ok, i = call("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "h,u32->i32", h, name)
        if ok and type(i) == "number" and i >= 0 then
            log(string.format("storage: the animation goes to bone %08X (%d)", name, i))
            return i
        end
    end
    log("storage: the trailer has none of the back bones; the animation goes to its middle")
    return nil
end
function Storage.on_back(slot: number): string?
    local ped = player_ped()
    if ped == nil then
        return nil
    end
    local ok, e = call("ENTITY::_GET_ENTITY_ATTACHED_AT_SLOT", "h,u32->h", ped, Storage.CARRY[slot] or 0x831E3BE5)
    return if ok and valid(e) then e else nil
end
function Storage.delete_bag(e: string)
    call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", e, true, true)
    call("ENTITY::DETACH_ENTITY", "h,b,b->", e, false, true)
    call("ENTITY::_DELETE_CARRIABLE", "buf->", handle_buffer(e))
end
-- Starts taking bag b out of the trailer h into your holder slot sl; false: the game would not play it.
function Storage.start_take(t: Core.Trailer, h: string, b: any, sl: number): boolean
    local ped = player_ped()
    if ped == nil then
        return false
    end
    local extra = buffer.create(0x30)
    buffer.writeu32(extra, 0, 0x037E818D) -- the bag's model, 64 bits
    buffer.writeu32(extra, 4, 0xCC8B2EC5)
    buffer.writeu32(extra, 8, 0xF381087C)
    buffer.writei32(extra, 0x10, -1)
    buffer.writei32(extra, 0x14, -1)
    buffer.writeu32(extra, 0x28, 0x8BCE06CA)
    call("ENTITY::_SET_EXTRA_ITEM_FOR_ENTITY", "h,buf,i32,i32->", h, extra, 1, 0)
    call("INVENTORY::_SET_ITEM_FOR_ENTITY", "i32,h,buf->", -1, ped, Storage.ZERO16)
    if not Storage.task(h, 2, nil) then
        return false
    end
    Storage.anim = { kind = "take", t = t.id, guid = b.guid, slot = sl, since = clock }
    return true
end
-- Starts stowing the bag object e (bag b) into the trailer h at its bag slot sl.
function Storage.start_put(t: Core.Trailer, h: string, b: any, sl: number, e: string): boolean
    if not Storage.task(h, 3, e) then
        return false
    end
    Storage.anim = { kind = "put", t = t.id, guid = b.guid, from = b.slot, slot = sl, obj = e, since = clock }
    return true
end
-- 0.3.58: keeps the bag object on you tied to its item in your inventory, as the game's own take does (its car
-- stow looks the bag up by that tie). Fixes a bag tied to an id your inventory does not have (taken with 0.3.52 to
-- 0.3.57), and ties a bag just taken from the trailer once the game has moved it.
Storage.relink = nil :: { obj: string, until_: number }?
Storage.relink_next = 0
function Storage.relink_step()
    if clock < Storage.relink_next then
        return
    end
    Storage.relink_next = clock + 0.5
    local r = Storage.relink
    if r and clock > r.until_ then
        log("storage: the bag on you could not be tied to its item")
        Storage.relink, r = nil, nil
    end
    local ped = player_ped()
    if ped == nil then
        return
    end
    for slot, at in Storage.CARRY do
        local e = Storage.on_back(slot)
        if e and (r == nil or r.obj == e) then
            local pok, pinv = call("INVENTORY::_INVENTORY_GET_INVENTORY_ID_FROM_PED", "h->i32", ped)
            if not pok or type(pinv) ~= "number" then
                return
            end
            local ib, gb = buffer.create(8), buffer.create(16)
            call("ENTITY::_GET_INFO_FOR_ITEM_ON_ENTITY", "h,buf,buf->", e, ib, gb)
            local empty = buffer.tostring(gb) == buffer.tostring(Storage.ZERO16)
            local has = false
            if not empty then
                local iok, got = call("INVENTORY::INVENTORY_GET_INVENTORY_ITEM", "i32,buf,buf,b->b", pinv, gb, buffer.create(64), false)
                has = iok and got == true and buffer.readi32(ib, 0) == pinv
            end
            if has then
                if r and r.obj == e then
                    Storage.relink = nil
                    log("storage: the bag on you is tied to its item")
                end
            elseif r ~= nil or not empty then
                local holder = Storage.top_child(pinv, Storage.HOLDER)
                local kid = if holder then Storage.kids(pinv, holder.guid, slot)[1] else nil
                if kid then
                    call("INVENTORY::_SET_ITEM_FOR_ENTITY", "i32,h,buf->", pinv, e, kid.guid)
                    log(string.format("storage: tied the bag on you to its item (it was %s)", if empty then "untied" else "tied to an old id"))
                    if r and r.obj == e then
                        Storage.relink = nil
                    end
                end
            end
        end
    end
end
-- Every tick while an animation plays: when it is done, moves the item; returns the trailer id and the text key.
function Storage.anim_step(): (number?, string?)
    local a = Storage.anim
    if a == nil then
        return nil, nil
    end
    -- 0.3.57: the game walks you to the trailer's middle for it (its "rear door" is there); you may walk
    -- through the trailer meanwhile, so you get there
    local ped, th = player_ped(), live[a.t]
    if SETTINGS.trunk_walk_through and ped and th then
        call("ENTITY::SET_ENTITY_NO_COLLISION_ENTITY", "h,h,b->", ped, th, true)
    end
    local t = Core.find_trailer(trailers, a.t)
    local st = if t then Storage.state(t) else nil
    if t == nil or st == nil then
        if clock - a.since > 12 then
            Storage.anim = nil
            log("storage: the animation ended away from the trailer")
            return a.t, "bag_failed"
        end
        return nil, nil
    end
    if a.kind == "take" then
        local e = Storage.on_back(a.slot) or Storage.on_back(0x2A0DE6F6)
        if e and a.seen == nil then
            a.seen = clock
            log("storage: the game hung a bag on you")
        end
        if e and clock - (a.seen :: number) >= 1.0 then
            Storage.anim = nil
            local holder = st.holder
            if holder == nil then
                return a.t, "bag_failed"
            end
            if not Storage.move(st.tinv, st.pinv, a.guid, holder, a.slot) then
                Storage.delete_bag(e)
                return a.t, "bag_failed"
            end
            -- 0.3.58: the move gives the bag a new item id in your inventory, known only when the move is done
            -- (0.3.57 tied the object to the trailer's old id: a car's trunk then took nothing and it vanished)
            Storage.relink = { obj = e, until_ = clock + 6 }
            return a.t, "bag_taken"
        end
        if clock - a.since > SETTINGS.trunk_wait then
            Storage.anim = nil
            log("storage: no bag came out of the animation")
            return a.t, "bag_failed"
        end
        return nil, nil
    end
    -- stow: done when the bag is off your back (or after 6 s)
    local still = Storage.on_back(a.from)
    if still == a.obj and clock - a.since < 6 then
        return nil, nil
    end
    Storage.anim = nil
    if not Storage.move(st.pinv, st.tinv, a.guid, st.trunk, a.slot) then
        local iok, mine = call("INVENTORY::INVENTORY_GET_INVENTORY_ITEM", "i32,buf,buf,b->b", st.pinv, a.guid, buffer.create(64), false)
        if iok and mine == true then
            return a.t, "bag_failed"
        end
        log("storage: the game moved the bag itself")
    end
    if valid(a.obj) and exists(a.obj) then
        Storage.delete_bag(a.obj)
    end
    return a.t, "bag_stored"
end
-- Takes bag i out of the trailer (put = false) or puts your first bag in (put = true); the text key to show.
function Storage.act(t: Core.Trailer, put: boolean, i: number?): string
    if Storage.anim then
        return "busy"
    end
    local st, why = Storage.state(t)
    if st == nil then
        return why :: string
    end
    if put then
        local b = st.carried[1]
        if b == nil then
            -- 0.3.55: a bag object on you with no item (the animation was done after the app gave up, 0.3.54)
            local ghost = Storage.on_back(0x2A0DE6F6)
            if ghost then
                Storage.delete_bag(ghost)
                log("storage: took off a bag object that had no item")
            end
            return "no_bag"
        end
        local sl = Storage.free_slot(st.tinv, st.trunk, Storage.TRUNK_SLOTS, st.spaces)
        if sl == nil then
            return "storage_full"
        end
        local e = Storage.on_back(b.slot)
        local h = live[t.id]
        if e and h and Storage.start_put(t, h, b, sl, e) then
            return "busy"
        end
        if not Storage.move(st.pinv, st.tinv, b.guid, st.trunk, sl) then
            return "bag_failed"
        end
        if e then
            Storage.delete_bag(e)
        end
        return "bag_stored"
    end
    local b = st.stored[i or 1]
    if b == nil then
        return "bag_failed"
    end
    if st.holder == nil then
        return "bag_failed"
    end
    local sl = Storage.free_slot(st.pinv, st.holder, Storage.HOLDER_SLOTS, 2)
    if sl == nil then
        return "hands_full"
    end
    local h = live[t.id]
    if Storage.anim == nil and h and Storage.start_take(t, h, b, sl) then
        return "busy"
    end
    log("storage: the game played no animation; the bag is not taken")
    return "bag_failed"
end

function InvProbe.step(ped: string)
    if not SETTINGS.inventory_probe then
        return
    end
    for tid in InvProbe.reg do
        if live[tid] == nil then
            InvProbe.unregister(tid)
        end
    end
    for id, h in live do
        local t = Core.find_trailer(trailers, id)
        InvProbe.one(h, "trailer #" .. id .. " " .. (if t then Core.trailer_name(t) else "?"))
        InvProbe.register(id, h)
    end
    local vok, veh = call("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
    if vok and type(veh) == "string" and exists(veh) then
        InvProbe.one(veh, "the vehicle you are in")
    end
end

local function world_step(dt: number)
    local ped = player_ped()
    if ped == nil then
        no_ped_for += dt
        if no_ped_for >= OUT_OF_WORLD_RESET and (next(live) ~= nil or job ~= nil) then
            -- a load screen: the game's entities are gone or about to be; handles are stale
            live = {}
            blips = {}
            blip_kind = {}
            doomed = {}
            if job then
                release_model(job.trailer.hash)
                job = nil
            end
            courier_forget()
            debug("out of the world: trailer handles forgotten")
        end
        return
    end
    no_ped_for = 0
    check_doomed()
    InvProbe.step(ped)
    InvProbe.list_step(ped, dt)
    leaving_step()
    retry_blips()

    track_timer += dt
    if track_timer >= SETTINGS.track_seconds then
        track_timer = 0
        track()
    end

    local px, py = coords(ped)
    if px == nil then
        return
    end

    local spawn, unload = Core.plan_world(trailers, (function()
        local ids: { [number]: boolean } = {}
        for id in live do
            ids[id] = true
        end
        return ids
    end)(), px, py :: number, SETTINGS.load_radius, SETTINGS.unload_radius)
    for _, t in unload do
        take_out(t)
        debug(t.name .. " #" .. t.id .. " taken out (far away)")
    end

    if job == nil then
        while #queue > 0 and job == nil do
            local q = table.remove(queue, 1) :: { id: number, fresh: boolean, on_site: boolean? }
            local t = Core.find_trailer(trailers, q.id)
            if t then
                start_job(t, q.fresh, q.on_site)
            end
        end
        if job == nil and spawn and (retry_at[spawn.id] == nil or clock >= retry_at[spawn.id]) then
            start_job(spawn, false)
        end
    end

    save_timer += dt
    if dirty and save_timer >= SETTINGS.save_seconds then
        write_save()
    end
end

-- ------------------------------------------------------------------ deliveries

-- ------------------------------------------------------------------ where a delivery may go

-- Half length and half width of a model (from the game, or a plain trailer's size).
local dims_cache: { [string]: { number } } = {}
local function half_size(hash: string): (number, number, number)
    local d = dims_cache[hash]
    if d == nil then
        local bmin, bmax = buffer.create(16), buffer.create(16)
        local ok = call("MISC::GET_MODEL_DIMENSIONS", "u64,buf,buf->", hash, bmin, bmax)
        local function f(b: buffer, o: number): number
            return buffer.readf32(b, o)
        end
        local w, l, hgt = 0, 0, 0
        if ok then
            w = math.max(math.abs(f(bmin, 0)), math.abs(f(bmax, 0)))
            l = math.max(math.abs(f(bmin, 4)), math.abs(f(bmax, 4)))
            hgt = f(bmax, 8)
        end
        if not (Core.is_finite(w) and Core.is_finite(l) and Core.is_finite(hgt)) or w < 0.3 or w > 3 or l < 0.5
            or l > 12 or hgt < 0.3 or hgt > 6 then
            w, l, hgt = 1.3, 3.5, 2.2
        end
        d = { l, w, hgt }
        dims_cache[hash] = d
    end
    return d[1], d[2], d[3]
end

-- The ground under a point (probed from just above it): height and how flat (normal's z).
local function ground_at(x: number, y: number, from_z: number): (number?, number)
    local bz, bn = buffer.create(4), buffer.create(16)
    local ok, found = call("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD", "v3,buf,buf->b", x, y, from_z, bz, bn)
    if not ok or found ~= true then
        return nil, 0
    end
    local z, nz = buffer.readf32(bz, 0), buffer.readf32(bn, 8)
    if not Core.is_finite(z) then
        return nil, 0
    end
    return z, if Core.is_finite(nz) then nz else 0
end

-- A line through the world: true when something (a wall, a car, a roof) is on it. ignore and
-- also: entities the line may touch. nil when the game won't answer.
local function blocked(x1: number, y1: number, z1: number, x2: number, y2: number, z2: number, ignore: string?,
    also: string?): boolean?
    local ok, id = call("SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE", "v3,v3,i32,h,i32->i32",
        x1, y1, z1, x2, y2, z2, -1, ignore or string.rep("\0", 16), 4)
    if not ok or type(id) ~= "number" or id == 0 then
        return nil
    end
    local hit, pos, nrm, ent = buffer.create(4), buffer.create(16), buffer.create(16), buffer.create(16)
    local ok2, status = call("SHAPETEST::GET_SHAPE_TEST_RESULT", "i32,buf,buf,buf,buf,b->i32", id, hit, pos, nrm, ent,
        false)
    if not ok2 or status ~= 2 then
        return nil
    end
    if buffer.readi32(hit, 0) == 0 then
        return false
    end
    local e = buffer.readstring(ent, 0, 16)
    if also and e == also then
        return false
    end
    return true
end

-- Checks one place: ground there near your height and flat, nothing over it, room for the
-- trailer all round, a clear line from you to it. Height to put it at, or nil and why.
-- deliveries at the trader (0.3.34): no need to see the place from where she stands
local skip_sight = false
local function check_spot(s: Core.Spot, pz: number, hl: number, hw: number, ax: number, ay: number, az: number,
    ignore: string?, also: string?): (number?, string?)
    local gz, nz = ground_at(s.x, s.y, pz + 2.5)
    if gz == nil then
        return nil, "no ground"
    end
    if gz < pz - 4 or gz > pz + 2.2 then
        return nil, "ground at another height"
    end
    if nz < 0.92 then
        return nil, "too steep"
    end
    -- nothing above: no roof, no inside of a house
    local over = blocked(s.x, s.y, gz + 0.7, s.x, s.y, gz + 6, ignore, also)
    if over == nil then
        return nil, "no line tests"
    elseif over then
        return nil, "something above"
    end
    -- room for it: the edges and diagonals of its ground rectangle (with a margin), low and high
    local q = Core.footprint(s.x, s.y, s.heading, hl + 0.7, hw + 0.6)
    local lines = { { 1, 2 }, { 2, 3 }, { 3, 4 }, { 4, 1 }, { 1, 3 }, { 2, 4 } }
    for _, hz in { 0.45, 1.5 } do
        for _, l in lines do
            local i, j = l[1] * 2 - 1, l[2] * 2 - 1
            if blocked(q[i], q[i + 1], gz + hz, q[j], q[j + 1], gz + hz, ignore, also) then
                return nil, "no room"
            end
        end
    end
    -- you can see it: not behind a wall or in the next room (a far spot by a road may be
    -- around the corner: the road leads there)
    if not skip_sight and s.kind ~= "kerb" and s.kind ~= "road" and s.kind ~= "park" and blocked(ax, ay, az + 1.0, s.x, s.y, gz + 1.0, ignore, also) then
        return nil, "not in sight"
    end
    return gz, nil
end

-- Whether a point (at car height) is on the screen right now: what you could see, so
-- nothing appears or vanishes there.
local function in_view(x: number, y: number, z: number): boolean
    local bx, by = buffer.create(8), buffer.create(8)
    for _, dz in { 0.5, 2.0 } do
        local ok, on = call("GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD", "v3,buf,buf->b", x, y, z + dz, bx, by)
        if ok and on == true then
            local fx, fy = buffer.readf32(bx, 0), buffer.readf32(by, 0)
            if fx > -0.05 and fx < 1.05 and fy > -0.05 and fy < 1.05 then
                return true
            end
        end
    end
    return false
end

-- Road nodes near you, as places to try (a delivery on the road is easy to hitch).
local function road_spots(px: number, py: number, pz: number): { Core.Spot }
    local out: { Core.Spot } = {}
    for _, o in { { 0, 0 }, { 15, 0 }, { -15, 0 }, { 0, 15 }, { 0, -15 } } do
        local bp, bh = buffer.create(16), buffer.create(4)
        local ok, found = call("PATH::GET_CLOSEST_VEHICLE_NODE_WITH_HEADING", "v3,buf,buf,i32->b",
            px + o[1], py + o[2], pz, bp, bh, 1)
        if ok and found == true then
            local x, y, h = buffer.readf32(bp, 0), buffer.readf32(bp, 4), buffer.readf32(bh, 0)
            if Core.is_finite(x) and Core.is_finite(h) and Core.dist2d(px, py, x, y) < 45 then
                -- to the right-hand side of the lane, facing along the road
                local fx, fy = -math.sin(h), math.cos(h)
                table.insert(out, { x = x + fy * 2.5, y = y - fx * 2.5, heading = h, road = true })
            end
        end
    end
    return out
end

-- The game's place at the side of the road near a point (where its own scripts park cars), or
-- nil. Which direction value the game takes is tried once and kept.
local side_dir: number? = nil
local function side_of_road(x: number, y: number, z: number): (number?, number?)
    for _, dir in if side_dir then { side_dir } else { -1, 0, 1 } do
        local bp = buffer.create(16)
        local ok, found = call("PATH::GET_POSITION_BY_SIDE_OF_ROAD", "v3,i32,buf->b", x, y, z, dir, bp)
        if ok and found == true then
            local sx, sy = buffer.readf32(bp, 0), buffer.readf32(bp, 4)
            if Core.is_finite(sx) and Core.is_finite(sy) then
                if side_dir == nil then
                    side_dir = dir
                    wlog(string.format("the side of the road: the game answers direction %d", dir))
                end
                return sx, sy
            end
        end
    end
    return nil, nil
end

-- Road places farther off (0.3.24): the road nodes in rings around you, each as the side of
-- the road beside it ("kerb") when the game gives one, else in its right-hand lane ("road").
local function far_road_spots(px: number, py: number, pz: number, lo: number, hi: number): { Core.Spot }
    local out: { Core.Spot } = {}
    local nodes: { { number } } = {}
    local probes = { { 0, 0 } }
    for _, r in { lo, (lo + hi) / 2, hi } do
        for i = 0, 7 do
            local a = i * math.pi / 4
            table.insert(probes, { math.cos(a) * r, math.sin(a) * r })
        end
    end
    for _, o in probes do
        local bp, bh = buffer.create(16), buffer.create(4)
        local ok, found = call("PATH::GET_CLOSEST_VEHICLE_NODE_WITH_HEADING", "v3,buf,buf,i32->b",
            px + o[1], py + o[2], pz, bp, bh, 1)
        if ok and found == true then
            local x, y, z, h = buffer.readf32(bp, 0), buffer.readf32(bp, 4), buffer.readf32(bp, 8), buffer.readf32(bh, 0)
            local dup = false
            for _, n in nodes do
                if Core.dist2d(n[1], n[2], x, y) < 6 then
                    dup = true
                    break
                end
            end
            if not dup and Core.is_finite(x) and Core.is_finite(y) and Core.is_finite(h)
                and Core.dist2d(px, py, x, y) < hi + 8 then
                table.insert(nodes, { x, y, if Core.is_finite(z) then z else pz, h })
            end
        end
    end
    local kerbs = 0
    for _, n in nodes do
        local x, y, z, h = n[1], n[2], n[3], n[4]
        local sx, sy = side_of_road(x, y, z)
        local d = if sx then Core.dist2d(x, y, sx, sy :: number) else 0
        if sx and d >= 1.5 and d <= 14 then
            kerbs += 1
            table.insert(out, { x = sx, y = sy :: number, heading = h, road = true, kind = "kerb" })
        end
        local fx, fy = -math.sin(h), math.cos(h)
        table.insert(out, { x = x + fy * 2.5, y = y - fx * 2.5, heading = h, road = true, kind = "road" })
    end
    wlog(string.format("far delivery: %d road nodes, %d with a side of the road", #nodes, kerbs))
    return out
end

-- Parking places near you (0.3.33): beside the cars the game has parked (car parks, kerbs). Our
-- own trailers and anything moving are no markers. Empty when the game will not say what is parked.
local function parking_spots(ax: number, ay: number, az: number, lo: number, hi: number): { Core.Spot }
    local near = vehicles_near(ax, ay, az, hi + 8)
    if near == nil then
        return {}
    end
    local cars: { { x: number, y: number, heading: number, near_road: boolean } } = {}
    for _, v in near do
        if Core.catalog_entry(v.hash) == nil then
            local pok, parked = call("VEHICLE::_GET_IS_VEHICLE_PARKED", "h->b", v.handle)
            if not pok then
                log_once("parked", "the game does not say which cars are parked: no car-park deliveries")
                return {}
            end
            local sok, speed = call("ENTITY::GET_ENTITY_SPEED", "h->f32", v.handle)
            local hd = heading(v.handle)
            if parked == true and sok and type(speed) == "number" and speed < 0.2 and hd then
                -- 0.3.44: a road beside it, for places before and behind it (a car along a kerb)
                local bp, bh = buffer.create(16), buffer.create(4)
                local nok, found = call("PATH::GET_CLOSEST_VEHICLE_NODE_WITH_HEADING", "v3,buf,buf,i32->b", v.x, v.y, v.z,
                    bp, bh, 1)
                local near_road = nok and found == true
                    and Core.dist2d(v.x, v.y, buffer.readf32(bp, 0), buffer.readf32(bp, 4)) < 7
                table.insert(cars, { x = v.x, y = v.y, heading = hd, near_road = near_road })
            end
        end
    end
    local out = Core.parking_candidates(cars, ax, ay, lo, hi)
    wlog(string.format("car parks: %d parked cars, %d places beside them", #cars, #out))
    return out
end

-- Where a delivery goes now: x, y, z, heading; or nil and a message for the player.
-- at: the trader (0.3.27): her lot when one is set, else a free place near her; never far.
local function delivery_spot(hash: string, at: any?): (number?, number, number, number, string?)
    local ped = player_ped()
    if ped == nil then
        return nil, 0, 0, 0, Core.tr("not_now")
    end
    local px, py, pz = coords(ped)
    if px == nil then
        return nil, 0, 0, 0, Core.tr("not_now")
    end
    local vok, veh = call("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
    local in_vehicle = vok and valid(veh)
    local anchor = if in_vehicle then veh else ped
    local ax, ay, az = coords(anchor)
    if ax == nil then
        ax, ay, az = px, py, pz
    end
    local fok, fx, fy = call("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", anchor)
    if not fok or not Core.is_finite(fx) or not Core.is_finite(fy) then
        fx, fy = 0, 1
    end
    if at then
        in_vehicle = false
        ax, ay, az = at.x, at.y, at.z
        fx, fy = -math.sin(at.heading), math.cos(at.heading)
    end
    local hl, hw = half_size(hash)
    local spots = Core.delivery_candidates(ax :: number, ay :: number, fx, fy, in_vehicle, SETTINGS.delivery)
    if at and at.lot then
        spots = { { x = at.lot.x, y = at.lot.y, heading = at.lot.heading } }
    end
    if not in_vehicle then
        -- on foot the road comes first when it is near
        local road = road_spots(ax :: number, ay :: number, az :: number)
        for i = #road, 1, -1 do
            table.insert(spots, 1, road[i])
        end
    else
        for _, r in road_spots(ax :: number, ay :: number, az :: number) do
            table.insert(spots, r)
        end
    end
    -- what is tried, in order: a free place in a car park (0.3.33), then farther off (0.3.24: the
    -- side of a road, open ground, a lane), each first out of view and then in view; near you last
    local first_pass = if SETTINGS.delivery_out_of_view then 1 else 2
    local runs: { { list: { Core.Spot }, pass: number, far: boolean } } = {}
    if SETTINGS.delivery_far and at == nil then
        local range = SETTINGS.delivery_range
        local roads = far_road_spots(ax :: number, ay :: number, az :: number, range[1], range[2])
        local far = Core.far_candidates(ax :: number, ay :: number, fx, fy, roads, range, math.random)
        local park = if SETTINGS.delivery_parking
            then parking_spots(ax :: number, ay :: number, az :: number, 6, range[2])
            else {}
        for pass = first_pass, 2 do
            table.insert(runs, { list = park, pass = pass, far = true })
            table.insert(runs, { list = far, pass = pass, far = true })
        end
    end
    for pass = first_pass, 2 do
        table.insert(runs, { list = spots, pass = pass, far = false })
    end
    -- at the trader (0.3.34): a car park near her first, then the places beside her, then farther off
    if at and not at.lot then
        local park = if SETTINGS.delivery_parking
            then parking_spots(ax :: number, ay :: number, az :: number, 6, 45)
            else {}
        local roads = far_road_spots(ax :: number, ay :: number, az :: number, 12, 45)
        local far = Core.far_candidates(ax :: number, ay :: number, fx, fy, roads, { 12, 45 }, math.random)
        local first: { { list: { Core.Spot }, pass: number, far: boolean } } = {}
        for pass = first_pass, 2 do
            table.insert(first, { list = park, pass = pass, far = true })
        end
        for _, r in runs do
            table.insert(first, r)
        end
        for pass = first_pass, 2 do
            table.insert(first, { list = far, pass = pass, far = true })
        end
        runs = first
    end
    skip_sight = at ~= nil
    local why_count: { [string]: number } = {}
    -- first only spots out of view (the trailer and the pickup beside it to its left), then any
    local function seen(s: Core.Spot): boolean
        local h = s.heading
        return in_view(s.x, s.y, az :: number)
            or in_view(s.x - math.cos(h) * 3.5, s.y - math.sin(h) * 3.5, az :: number)
    end
    local failed: { [Core.Spot]: boolean } = {} -- checked once: not tried again in pass 2
    for _, run in runs do
        local list, pass = run.list, run.pass
        do
            for i, s in list do
                local d = Core.dist2d(ax :: number, ay :: number, s.x, s.y)
                if d >= 4 and not failed[s] and (pass == 2 or not seen(s)) then
                    local gz, why = check_spot(s, az :: number, hl, hw, ax :: number, ay :: number, az :: number, ped,
                        if in_vehicle then veh else nil)
                    if gz then
                        wlog(string.format("delivery spot %d of %d%s%s%s at %.1f, %.1f, %.1f (%.0f m)", i, #list,
                            if run.far then " far" else "", if s.kind then " (" .. s.kind .. ")" elseif s.road then " (road)" else "",
                            if pass == 1 then " (out of view)" else " (in view)", s.x, s.y, gz, d))
                        return s.x, s.y, gz + SETTINGS.delivery.lift, s.heading, nil
                    end
                    failed[s] = true
                    local w = why :: string
                    why_count[w] = (why_count[w] or 0) + 1
                    if w == "no line tests" then
                        -- the game answers no line tests: only the ground is checked
                        log_once("nolines", "the game answers no line tests: deliveries check only the ground")
                        local gz2 = ground_at(s.x, s.y, (az :: number) + 2.5)
                        if gz2 and gz2 > (az :: number) - 4 and gz2 < (az :: number) + 2.2 then
                            return s.x, s.y, gz2 + SETTINGS.delivery.lift, s.heading, nil
                        end
                    end
                end
            end
        end
    end
    local parts = {}
    for w, n in why_count do
        table.insert(parts, w .. " " .. n)
    end
    table.sort(parts)
    log("no free delivery spot near you (" .. table.concat(parts, ", ") .. ")")
    return nil, 0, 0, 0, Core.tr("no_space")
end

local function player_xy(): (number, number)
    local ped = player_ped()
    if ped then
        local x, y = coords(ped)
        if x then
            return x, y :: number
        end
    end
    return 0, 0
end

local function enqueue(id: number, fresh: boolean, on_site: boolean?)
    for i = #queue, 1, -1 do
        if queue[i].id == id then
            table.remove(queue, i)
        end
    end
    table.insert(queue, { id = id, fresh = fresh, on_site = on_site })
end

-- ------------------------------------------------------------------ the delivery by pickup

-- Since 0.3.21 a new trailer appears on its spot at once (out of view where possible), and a
-- Bison with its tow hitch and a woman at the wheel appears beside it and drives off slowly, as
-- if it had just brought it (escort_start, further down). The pickup never pulls the trailer;
-- it is removed once far away and out of view (leaving_step).

local leaving: { { truck: string, ped: string, since: number } } = {} -- pickups driving off

-- Peds near a point, read through an item set (entity type 1 are peds, 2 vehicles).
local function peds_near(x: number, y: number, z: number, radius: number): { { handle: string, hash: string } }
    local out = {}
    local ok, set = call("ITEMSETS::CREATE_ITEMSET", "b->i32", true)
    if not ok or type(set) ~= "number" or set == 0 or set == -1 then
        return out
    end
    local filled = call("ENTITY::_GET_ENTITIES_NEAR_POINT", "v3,f32,i32,i32->i32", x, y, z, radius, set, 1)
    if filled then
        local size_ok, n = call("ITEMSETS::GET_ITEMSET_SIZE", "i32->i32", set)
        if size_ok and type(n) == "number" then
            for i = 0, math.min(n, 64) - 1 do
                local item_ok, item = call("ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET", "i32,i32->i32", i, set)
                if item_ok then
                    local ped_ok, p = call("MISC::_GET_PED_FROM_INDEXED_ITEM", "i32->h", item)
                    if ped_ok and valid(p) then
                        local m = model_of(p)
                        if m then
                            table.insert(out, { handle = p, hash = m })
                        end
                    end
                end
            end
        end
    end
    call("ITEMSETS::DESTROY_ITEMSET", "i32->", set)
    return out
end

local function delete_ped(h: string)
    if not exists(h) then
        return
    end
    call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", h, true, true)
    call("PED::DELETE_PED", "buf->", handle_buffer(h))
    if exists(h) then
        call("ENTITY::DELETE_ENTITY", "buf->", handle_buffer(h))
    end
end

-- Pickup and driver go back to the game, which removes them when nobody sees them.
local function let_go(truck: string?, ped: string?)
    if ped and exists(ped) then
        call("ENTITY::SET_PED_AS_NO_LONGER_NEEDED", "buf->", handle_buffer(ped))
    end
    if truck and exists(truck) then
        call("ENTITY::SET_VEHICLE_AS_NO_LONGER_NEEDED", "buf->", handle_buffer(truck))
    end
end

local function go(c: any, stage: string)
    c.stage = stage
    c.time = 0
    c.poll = 0
end

-- A vehicle of a model asked for at x, y, z: the new one there, or nil.
local function new_vehicle_at(c: any, model: string, x: number, y: number, z: number): string?
    local cands = vehicles_at(model, x, y, z, FIND_RADIUS + 2)
    return Core.pick_new_vehicle(cands, model, c.before, taken_handles(), x, y, z, FIND_RADIUS, c.before_list)
end

local function scan_before(c: any, model: string, x: number, y: number, z: number)
    c.before_list = vehicles_at(model, x, y, z, 15.0)
    c.before = {}
    for _, v in c.before_list do
        c.before[v.handle] = true
    end
end

-- The pickup that comes with a new trailer: a Bison with its tow hitch and a woman at the
-- wheel appears beside the trailer just delivered (out of view like the trailer) and drives
-- off slowly. It never pulls the trailer. Whatever the game refuses on the way, the pickup is
-- left out; the trailer is already there.
-- A ped of ours made sure to be seen (vise-menu does the same for spawned entities).
local function show_ped(h: string)
    call("ENTITY::RESET_ENTITY_ALPHA", "h->", h)
    call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", h, true)
end

local escort: any = nil

local function escort_drop(why: string)
    local c = escort
    escort = nil
    if c == nil then
        return
    end
    log("delivery pickup left out (" .. why .. ")")
    if c.ped then
        delete_ped(c.ped)
    end
    if c.truck then
        remove_vehicle(c.truck, "the delivery pickup")
    end
    if c.truck_model then
        release_model(c.truck_model)
    end
    if c.ped_model then
        release_model(c.ped_model)
    end
end

escort_start = function(t: Core.Trailer, trailer: string)
    if SETTINGS.delivery_by ~= "pickup" then
        return
    end
    if escort ~= nil then
        escort_drop("a new delivery came first")
    end
    local cs = SETTINGS.courier
    local model = Core.normalize_hash(cs.truck)
    if model == nil or #cs.drivers == 0 then
        return
    end
    local x, y, z = coords(trailer)
    if x == nil then
        x, y, z = t.x, t.y, t.z
    end
    local h = heading(trailer) or t.heading
    -- on the road node nearest the trailer (in its right-hand lane, along the road), out of view
    -- where one of the near nodes is; beside the trailer when there is no road near
    local hl_trailer = half_size(t.hash)
    local hl_truck = half_size(model)
    local px, py, pz, ph = nil, 0, 0, 0
    local nodes = {}
    for _, o in { { 0, 0 }, { 12, 0 }, { -12, 0 }, { 0, 12 }, { 0, -12 } } do
        local bp, bh = buffer.create(16), buffer.create(4)
        local ok, found = call("PATH::GET_CLOSEST_VEHICLE_NODE_WITH_HEADING", "v3,buf,buf,i32->b",
            (x :: number) + o[1], (y :: number) + o[2], z :: number, bp, bh, 1)
        if ok and found == true then
            local nx, ny, nz, nh = buffer.readf32(bp, 0), buffer.readf32(bp, 4), buffer.readf32(bp, 8),
                buffer.readf32(bh, 0)
            if Core.is_finite(nx) and Core.is_finite(ny) and Core.is_finite(nz) and Core.is_finite(nh) then
                local fx, fy = -math.sin(nh), math.cos(nh)
                local lx, ly = nx + fy * 2.0, ny - fx * 2.0
                local d = Core.dist2d(x :: number, y :: number, lx, ly)
                if d < hl_trailer + hl_truck + 1.5 then
                    -- the trailer stands on this lane: the pickup goes just ahead of it
                    lx, ly = lx + fx * (hl_trailer + hl_truck + 2.0), ly + fy * (hl_trailer + hl_truck + 2.0)
                    d = Core.dist2d(x :: number, y :: number, lx, ly)
                end
                if d <= (cs.road_radius or 40) then
                    table.insert(nodes, { x = lx, y = ly, z = nz, h = nh, d = d })
                end
            end
        end
    end
    table.sort(nodes, function(a, b)
        return a.d < b.d
    end)
    for pass = 1, 2 do
        for _, nd in nodes do
            if px == nil and (pass == 2 or not in_view(nd.x, nd.y, nd.z)) then
                px, py, pz, ph = nd.x, nd.y, nd.z, nd.h
            end
        end
    end
    if px == nil then
        local _, w_trailer = half_size(t.hash)
        local _, w_truck = half_size(model)
        local side = w_trailer + w_truck + (cs.side_gap or 1.2)
        px, py, pz, ph = (x :: number) - math.cos(h) * side, (y :: number) - math.sin(h) * side, z :: number, h
    end
    escort = { stage = "load", time = 0, poll = 0, total = 0, driver_try = 0, part_try = 0,
        driver_first = math.random(1, math.max(1, #cs.drivers)), truck_model = model, h = ph,
        x = px, y = py, z = pz, tag = t.name .. " #" .. t.id }
    wlog(string.format("%s: the delivery pickup goes to %.1f, %.1f (%s)", escort.tag, escort.x, escort.y,
        if #nodes > 0 then "road" else "beside the trailer, no road near"))
end

escort_step = function(dt: number)
    local c = escort
    if c == nil then
        return
    end
    local cs = SETTINGS.courier
    c.time += dt
    c.total += dt
    c.poll -= dt
    if c.time > 20 or c.total > 60 then
        escort_drop("step '" .. c.stage .. "' took too long")
        return
    end
    if c.poll > 0 then
        return
    end
    c.poll = 0.2

    if c.stage == "load" then
        call("STREAMING::REQUEST_COLLISION_AT_COORD", "v3->", c.x, c.y, c.z)
        call("STREAMING::REQUEST_MODEL", "u64->", c.truck_model)
        local ok, loaded = call("STREAMING::HAS_MODEL_LOADED", "u64->b", c.truck_model)
        if ok and loaded == true then
            go(c, "truck")
        end
    elseif c.stage == "truck" then
        scan_before(c, c.truck_model, c.x, c.y, c.z)
        local ok, r = call("VISE::_CREATE_VEHICLE", "u64,v3,f32->i32", c.truck_model, c.x, c.y, c.z + 0.5, c.h)
        if not ok or (r ~= 1 and r ~= 0) then
            escort_drop("the game refused the pickup (" .. tostring(r) .. ")")
        elseif r == 1 then
            go(c, "find_truck")
        end
    elseif c.stage == "find_truck" then
        local h = new_vehicle_at(c, c.truck_model, c.x, c.y, c.z)
        if h then
            c.truck = h
            call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", h, true, true)
            wlog(c.tag .. ": the delivery pickup is there")
            go(c, "part")
        elseif c.time > 6 then
            escort_drop("the pickup did not appear")
        end
    elseif c.stage == "part" then
        -- the tow hitch: a part fitted to the pickup (see SETTINGS.courier.hitch_parts); the
        -- first the game fits is kept, and without one she drives off all the same
        local item = (cs.hitch_parts or {})[c.part_try + 1]
        if item == nil then
            log("no tow hitch part fitted to the delivery pickup (none of courier.hitch_parts took)")
            go(c, "driver")
            return
        end
        if c.part_asked == nil then
            call("VEHICLE::_PRELOAD_MOD_ITEM_ASSET", "u32->", item)
            call("VEHICLE::_ADD_MOD_ITEM_TO_VEHICLE", "h,u32,b->", c.truck, item, false)
            c.part_asked = c.time
            return
        end
        local ok, fitted = call("VEHICLE::_IS_MOD_INSTALLED_ON_VEHICLE", "h,u32->b", c.truck, item)
        if ok and fitted == true then
            log(string.format("tow hitch 0x%08X fitted to the delivery pickup", item))
            go(c, "driver")
        elseif c.time - c.part_asked > 2 then
            local sok, slot = call("VEHICLE::_GET_VEHICLE_MOD_ITEM_SLOT", "u32->u32", item)
            log(string.format("tow hitch 0x%08X not fitted (installed: %s, its slot: %s)", item, tostring(fitted),
                if sok then string.format("0x%08X", slot or 0) else "error"))
            c.part_try += 1
            c.part_asked = nil
        end
    elseif c.stage == "driver" then
        local i = ((c.driver_first - 1 + c.driver_try) % #cs.drivers) + 1
        c.ped_model = Core.normalize_hash(cs.drivers[i])
        call("STREAMING::REQUEST_MODEL", "u64->", c.ped_model)
        local ok, loaded = call("STREAMING::HAS_MODEL_LOADED", "u64->b", c.ped_model)
        if ok and loaded == true then
            -- beside the driver's door (to the left of the pickup)
            c.sx, c.sy = c.x - math.cos(c.h) * 2.2, c.y - math.sin(c.h) * 2.2
            c.peds_before = {}
            for _, p in peds_near(c.sx, c.sy, c.z, 6) do
                c.peds_before[p.handle] = true
            end
            local cok, r = call("VISE::_CREATE_PED", "u64,v3,f32->i32", c.ped_model, c.sx, c.sy, c.z + 0.3, c.h)
            if not cok or (r ~= 1 and r ~= 0) then
                escort_drop("the game refused the driver (" .. tostring(r) .. ")")
            elseif r == 1 then
                go(c, "find_driver")
            end
        end
    elseif c.stage == "find_driver" then
        local me = player_ped()
        local found: string? = nil
        for _, p in peds_near(c.sx, c.sy, c.z, 5) do
            if p.hash == c.ped_model and not c.peds_before[p.handle] and p.handle ~= me then
                found = p.handle
                break
            end
        end
        if found then
            local mok, male = call("PED::IS_PED_MALE", "h->b", found)
            if mok and male == true then
                -- the driver is always a woman: this one goes, the next model is tried
                wlog(c.tag .. ": the driver model gave a man; trying another")
                delete_ped(found)
                release_model(c.ped_model)
                c.ped_model = nil
                c.driver_try += 1
                if c.driver_try >= 3 then
                    escort_drop("no woman driver")
                else
                    go(c, "driver")
                end
                return
            end
            c.ped = found
            call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", found, true, true)
            call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", found, true)
            -- straight into the driver's seat, then made sure to be seen (0.3.21 put her in
            -- without that and she stayed unseen; 0.3.22 had her walk in, which works too)
            call("PED::SET_PED_INTO_VEHICLE", "h,h,i32->", found, c.truck, -1)
            show_ped(found)
            go(c, "seat")
        elseif c.time > 6 then
            escort_drop("the driver did not appear")
        end
    elseif c.stage == "seat" then
        local ok, inside = call("PED::IS_PED_IN_VEHICLE", "h,h,b,b,b->b", c.ped, c.truck, false, false, false)
        if ok and inside == true then
            show_ped(c.ped)
            local vok, vis = call("ENTITY::IS_ENTITY_VISIBLE", "h->b", c.ped)
            local aok, alpha = call("ENTITY::GET_ENTITY_ALPHA", "h->i32", c.ped)
            log(string.format("delivery driver in the pickup after %.1f s (visible: %s, alpha: %s)", c.time,
                if vok then tostring(vis) else "error", if aok then tostring(alpha) else "error"))
            call("TASK::TASK_VEHICLE_DRIVE_WANDER", "h,h,f32,u32,b->", c.ped, c.truck, cs.leave_speed or 8.0,
                cs.wander_flags, false)
            call("PED::SET_PED_KEEP_TASK", "h,b->", c.ped, true)
            table.insert(leaving, { truck = c.truck, ped = c.ped, since = clock })
            release_model(c.truck_model)
            release_model(c.ped_model)
            wlog(c.tag .. ": the delivery pickup drives off")
            escort = nil
        elseif c.time > 2 and not c.reseated then
            -- the game did not seat her: she walks in herself
            c.reseated = true
            log("delivery driver not in the seat; she gets in herself")
            show_ped(c.ped)
            call("TASK::TASK_ENTER_VEHICLE", "h,h,i32,i32,f32,i32->", c.ped, c.truck, 10000, -1, 1.0, 1)
        elseif c.time > 14 then
            escort_drop("the driver did not get in")
        end
    end
end

-- Pickups that delivered and drive off slowly: removed (pickup and driver) once far enough
-- away and out of view, or out of view after leave_seconds; never where you can see it.
leaving_step = function()
    if #leaving == 0 then
        return
    end
    local cs = SETTINGS.courier
    local px, py = player_xy()
    for i = #leaving, 1, -1 do
        local l = leaving[i]
        local x, y, z = coords(l.truck)
        local gone = not exists(l.truck) or x == nil
        if not gone then
            local far = Core.dist2d(px, py, x :: number, y :: number) > (cs.gone_distance or 90)
            local long = clock - l.since > (cs.leave_seconds or 90)
            if (far or long) and not in_view(x :: number, y :: number, z :: number) then
                gone = true
            elseif clock - l.since > 600 then
                -- ten minutes and still in view (or stuck near you): left to the game
                let_go(l.truck, l.ped)
                table.remove(leaving, i)
                continue
            end
        end
        if gone then
            if l.ped then
                delete_ped(l.ped)
            end
            if exists(l.truck) then
                remove_vehicle(l.truck, "the delivery pickup")
            end
            wlog("the delivery pickup drove off and is gone")
            table.remove(leaving, i)
        end
    end
end

-- A script reload or the game closing: our pickup, driver and an unfinished trailer go.
courier_unload = function()
    if escort ~= nil then
        escort_drop("the script stops")
    end
    for _, l in leaving do
        let_go(l.truck, l.ped)
    end
    leaving = {}
end

-- A load screen: the game's entities are gone, handles are stale.
courier_forget = function()
    leaving = {}
    escort = nil
end

-- ------------------------------------------------------------------ the phone

local function phone_api(): any
    local g = vise.gameui
    if type(g) ~= "table" or type(g.phone) ~= "table" then
        return nil
    end
    local ok, avail = pcall(g.available)
    if not ok or avail ~= true then
        return nil
    end
    return g.phone
end

-- Is the game's phone out? VISE's phone surface when it is there; else the game's own answer.
local function phone_is_open(): boolean
    local phone = phone_api()
    if phone then
        local ok, open = pcall(phone.is_open)
        return ok and open == true
    end
    local ped = player_ped()
    if ped == nil then
        return false
    end
    local ok1, task = call("PED::IS_PED_RUNNING_MOBILE_PHONE_TASK", "h,b->b", ped, false)
    local ok2, state = call("MOBILE::_GET_MOBILE_PHONE_STATE_FOR_PED", "h->i32", ped)
    return ok1 and ok2 and task == true and type(state) == "number" and state >= 0
end

-- The game's own prompt "RB Trailer", beside the phone's prompts while the phone is out and the
-- app is closed. A prompt takes only a text the game knows: a label of the game's is given our
-- words while the prompt is made (it copies them), then given back.
local PROMPT_LABEL = vise.joaat("INTERACT_GREET")
local prompt_id: number? = nil
local prompt_fails = 0
local prompt_wait = 0.0
local prompt_check = 0.0

local function prompt_delete()
    if prompt_id then
        call("HUD::_UI_PROMPT_DELETE", "i32->", prompt_id)
        prompt_id = nil
    end
end

local function prompt_step(want: boolean, dt: number)
    if not want or not SETTINGS.game_prompt then
        prompt_delete()
        return
    end
    if prompt_id then
        prompt_check -= dt
        if prompt_check > 0 then
            return
        end
        prompt_check = 1.0
        local ok, ok_valid = call("HUD::_UI_PROMPT_IS_VALID", "i32->b", prompt_id)
        if ok and ok_valid == true then
            return
        end
        prompt_id = nil -- the game dropped it (for example with a load screen)
    end
    if prompt_fails >= 3 then
        return
    end
    prompt_wait -= dt
    if prompt_wait > 0 then
        return
    end
    local set_ok, set = call("VISE::_SET_TEXT_LABEL", "u32,buf->b", PROMPT_LABEL, text_buffer(if SETTINGS.prompt_text ~= "" then SETTINGS.prompt_text else Core.tr("app")))
    if not set_ok or set ~= true then
        prompt_fails = 3
        log("no prompt: the game took no words for it (" .. tostring(set) .. "); Y still opens the app")
        return
    end
    local ok, id = call("HUD::_UI_PROMPT_REGISTER_BEGIN", "->i32")
    if ok and type(id) == "number" and id ~= 0 then
        call("HUD::_UI_PROMPT_SET_CONTROL_ACTION", "i32,u32->i32", id, vise.joaat("input_frontend_rb"))
        call("HUD::UI_PROMPT_SET_TEXT", "i32,u32->", id, PROMPT_LABEL)
        call("HUD::_UI_PROMPT_SET_STANDARD_MODE", "i32,i32->", id, 1)
        for _, attr in { 14, 17, 18 } do
            call("HUD::_UI_PROMPT_SET_ATTRIBUTE", "i32,i32,b->", id, attr, true)
        end
        call("HUD::_UI_PROMPT_SET_TYPE", "i32,i32->", id, 18) -- the kind shown while the phone is up
        call("HUD::_UI_PROMPT_SET_VISIBLE", "i32,b->", id, true)
        call("HUD::_UI_PROMPT_SET_ENABLED", "i32,b->", id, true)
        call("HUD::_UI_PROMPT_END_REGISTRATION", "i32->", id)
        prompt_id = id
        prompt_fails = 0
        prompt_check = 1.0
        log_once("prompt", "phone prompt made")
    else
        prompt_fails += 1
        prompt_wait = 1.0 -- try again in a second
        if prompt_fails >= 3 then
            log("the game made no phone prompt; Y still opens the app")
        end
    end
    call("VISE::_CLEAR_TEXT_LABEL", "u32->b", PROMPT_LABEL)
end

local function prompt_pressed(): boolean
    if prompt_id == nil then
        return false
    end
    local ok, p = call("HUD::_UI_PROMPT_IS_JUST_PRESSED", "i32->b", prompt_id)
    return ok and p == true
end

-- ------------------------------------------------------------------ the app

-- The game's menu controls (three families each: game menu, script pad, frontend) for
-- up, down, left, right, accept, back and Y, plus the phone button: switched off each tick
-- while the app is open, so the phone underneath does not move along. The app reads the pad
-- and keyboard itself (vise.input), which this does not touch.
local BLOCK = {
    0x911CB09E, 0x0DC15ADD, 0x6319DB71, 0x4403F97F, 0xB1DA5574, 0x05CA7C52,
    0xAD7FCC5B, 0x1AF81D9E, 0xA65EBAB4, 0x65F9EC5B, 0x82A9B758, 0xDEB34313,
    0x43DBF61F, 0x37933367, 0xC7B5340A, 0x308588E6, 0x22A3B800, 0x156F7119,
    0xD596CFB0, 0x771D6E13, 0x7C0162C0, 0x4CF871D0,
}

local app = {
    open = false,
    -- "phone": drawn into the phone's own display; "screen": drawn over the phone on the
    -- screen; "list": the game's list menu
    mode = "phone",
    page = nil :: Core.Page?,
    sel = 1,
    scroll = 0,
    release = false, -- the button that closed the app is still down: don't let it reach the phone
    trader = false, -- opened at the trader (0.3.27): her shop, no phone needed
    splash_until = 0.0, -- the start screen shows until this clock time
    storage_id = nil :: number?, -- the trailer whose storage page is open (0.3.49)
}

-- ------------------------------------------------------------------ the phone in the hand

-- The phone's display, in metres from the phone model's middle: left, right, bottom, top,
-- depth (as VICEHUSTLING measured it in game), and the render target the game's apps use
-- (size and kind as VICEHUSTLING allocates it).
local FACE = { -0.0426, 0.0358, -0.0572, 0.0802, 0 }
local RT_W, RT_H = 690, 1206
local phone = {
    ent = nil :: string?, -- the phone model in the player's hand
    rt = -1, -- our render target
    on = nil :: string?, -- the phone our render target is on
    was = -1, -- the game's own render target on that phone, given back on close
    fails = 0,
    warm = 0, -- frames drawn into our render target before it goes on the phone
    quad = nil :: { number }?, -- its display's corners on the screen (pixels), clockwise from top left
}

local function phone_entity(): string?
    local ped = player_ped()
    if ped == nil then
        return nil
    end
    local okm, model = call("MOBILE::_GET_MOBILE_PHONE_MODEL_FOR_PED", "h->u32", ped)
    for _, name in { "ENTITY::_GET_ENTITY_ATTACHED_TO_PED_RIGHT_HAND", "ENTITY::_GET_ENTITY_ATTACHED_TO_PED_LEFT_HAND" } do
        local ok, e = call(name, "h->h", ped)
        if ok and valid(e) then
            local ok2, m = call("ENTITY::GET_ENTITY_MODEL", "h->u32", e)
            if ok2 and okm and type(m) == "number" and m ~= 0 and m == model then
                return e
            end
        end
    end
    return nil
end

-- Puts our render target on the phone in the hand. False when that can't be done now.
local function phone_attach(): boolean
    if phone.rt >= 0 and phone.on ~= nil and vise.native.handle_valid(phone.on) and exists(phone.on) then
        return true
    end
    if phone.fails >= 3 then
        return false
    end
    local e = phone_entity()
    if e == nil then
        log_once("nophoneent", "the phone in the hand was not found: the app is drawn over it instead")
        return false
    end
    if phone.rt < 0 then
        local ok, id = call("GRAPHICS::_ALLOCATE_RENDER_TARGET", "i32,i32,i32,b->i32", RT_W, RT_H, 28, false)
        if not ok or type(id) ~= "number" or id < 0 then
            phone.fails += 1
            log("no render target for the phone's display (" .. tostring(id) .. "): the app is drawn over it instead")
            return false
        end
        phone.rt = id
    end
    if phone.on ~= e and phone.warm < 3 then
        -- not on the phone yet: a few frames are drawn into it first, so the phone never shows
        -- an empty display (its lock screen) in between
        phone.ent = e
        return true
    end
    if phone.on ~= e then
        local ok, was = call("HUD::_GET_ENTITY_RENDER_TARGET_ID", "h,i32->i32", e, 0)
        phone.was = if ok and type(was) == "number" and was ~= phone.rt then was else -1
        call("GRAPHICS::_UPDATE_RENDER_TARGET_ON_ENTITY", "h,i32,i32->i32", e, 0, phone.rt)
        phone.on = e
        log_once("rt", "the app is on the phone's display (render target " .. phone.rt .. ", the game's was "
            .. phone.was .. ")")
    end
    phone.ent = e
    return true
end

-- Gives the phone its own display back and lets our render target go.
local function phone_detach()
    if phone.on and phone.was > 0 and vise.native.handle_valid(phone.on) then
        call("GRAPHICS::_UPDATE_RENDER_TARGET_ON_ENTITY", "h,i32,i32->i32", phone.on, 0, phone.was)
    end
    if phone.rt >= 0 then
        call("GRAPHICS::_DEALLOCATE_RENDER_TARGET", "i32->", phone.rt)
    end
    phone.rt, phone.on, phone.was, phone.warm = -1, nil, -1, 0
end

-- A world point to screen pixels, or nil off screen.
local function to_screen(x: number, y: number, z: number, sw: number, sh: number): (number?, number?)
    local bx, by = buffer.create(8), buffer.create(8)
    local ok, on = call("GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD", "v3,buf,buf->b", x, y, z, bx, by)
    if not ok or on ~= true then
        return nil, nil
    end
    local fx, fy = buffer.readf32(bx, 0), buffer.readf32(by, 0)
    if not (fx > -0.5 and fx < 1.5 and fy > -0.5 and fy < 1.5) then
        return nil, nil
    end
    return fx * sw, fy * sh
end

-- Where the phone's display is on the screen now: its corners, or nil.
local function phone_quad(sw: number, sh: number): { number }?
    local e = phone.ent
    if e == nil or not vise.native.handle_valid(e) then
        e = phone_entity()
        phone.ent = e
    end
    if e == nil then
        return nil
    end
    local q = {}
    for i = 0, 3 do
        local ox = if i == 0 or i == 3 then FACE[1] else FACE[2]
        local oz = if i < 2 then FACE[4] else FACE[3]
        local ok, x, y, z = call("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", e, ox, FACE[5], oz)
        if not ok or not Core.is_finite(x) then
            return nil
        end
        local px, py = to_screen(x, y :: number, z :: number, sw, sh)
        if px == nil then
            return nil
        end
        q[i * 2 + 1], q[i * 2 + 2] = px, py
    end
    local _, _, w, h = Core.quad_box(q)
    if w < sw * 0.03 or h < sh * 0.08 then
        return nil
    end
    return q
end

local function screen_size(): (number, number)
    local bw, bh = buffer.create(8), buffer.create(8)
    local ok = call("GRAPHICS::GET_ACTUAL_SCREEN_RESOLUTION", "buf,buf->", bw, bh)
    if ok then
        local w, h = buffer.readi32(bw, 0), buffer.readi32(bh, 0)
        if w >= 320 and h >= 200 and w <= 16384 and h <= 16384 then
            return w, h
        end
    end
    return 1920, 1080
end

local function block_controls()
    if not SETTINGS.block_controls then
        return
    end
    for _, h in BLOCK do
        call("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, h, false)
    end
end

-- While her shop is drawn on screen (0.3.36) the stick would walk you away: the game's player
-- control is off until it closes. The app reads the pad itself (vise.input), which this leaves alone.
local control_held = false
local function hold_player(on: boolean)
    if on == control_held then
        return
    end
    local pok, pid = call("PLAYER::PLAYER_ID", "->i32")
    if not pok or type(pid) ~= "number" then
        log_once("control", "the player's id is out of reach: you can still walk while her shop is open")
        return
    end
    local ok = call("PLAYER::SET_PLAYER_CONTROL", "i32,b,i32->", pid, not on, 0)
    if ok then
        control_held = on
    elseif on then
        log_once("control", "the game did not hold you still while her shop is open")
    end
end

local function close_app()
    if app.open and app.mode == "list" then
        ListMenu.close()
    end
    if app.mode == "phone" then
        phone_detach()
    end
    app.open = false
    app.page = nil
    app.trader = false
    app.release = true
    app_is_drawn = false
    hold_player(false)
end

local function show(p: Core.Page)
    app_is_drawn = app.mode ~= "list"
    if app.mode == "list" then
        app.page = p
        app.open = true
        local T = SETTINGS.trader
        local opts = if app.trader and T and T.list_at_her then { x = T.x, y = T.y, z = T.z + 1.0 } else nil
        local ok, err = ListMenu.open(Core.row_texts(p.rows), opts)
        if ok then
            list_reset(1)
        end
        if not ok then
            log("the list menu did not open: " .. tostring(err))
            hint(Core.tr("app"), Core.tr("menu_failed"))
            app.open = false
        end
        return
    end
    local same = app.page ~= nil and app.page.title == p.title
    app.page = p
    app.open = true
    if not same then
        app.sel = 1
        app.scroll = 0
    end
    app.sel = math.clamp(app.sel, 1, math.max(1, #p.rows))
end

local function drawing_works(): boolean
    local b = (Draw :: any).state.backend
    return b == "game" or b == "overlay"
end

local function open_app()
    -- 0.4.5: which controller VISE reads, once per opening: a report of buttons that do nothing then says whether
    -- VISE sees the pad in the hand at all (a DualSense the runner reads itself, it does not)
    do
        local inp: any = vise.input
        local function ask(f: string): string
            local ok, v = pcall(function() return inp[f]() end)
            return if ok and v ~= nil then tostring(v) else "?"
        end
        log("controller: VISE " .. (if ask("pad_connected") == "true" then "reads a pad: " .. ask("pad_type") .. " '"
            .. ask("pad_name") .. "' through " .. ask("pad_backend") else "reads no pad (only keys)"))
    end
    Five.ask() -- 0.4.4: the account as the plugin sees it, for the shop
    if SETTINGS.trace_app_seconds > 0 then
        trace_until = clock + SETTINGS.trace_app_seconds
        log("trace: the app opens; native calls are logged for " .. SETTINGS.trace_app_seconds .. " s")
    end
    local want = SETTINGS.app_display
    if want ~= "list" and not drawing_works() then
        log_once("listmode", "no way to draw (" .. tostring((Draw :: any).state.why)
            .. "): the app opens as the game's list menu")
        want = "list"
    end
    if want == "phone" and not phone_attach() then
        want = "screen"
    end
    app.mode = want
    app.page = nil
    -- like the game's own apps: a start screen first (not in the list menu)
    app.splash_until = if want ~= "list" then clock + SETTINGS.splash_seconds else 0
    show(Core.main_page(#trailers))
end

-- ------------------------------------------------------------------ paying

-- 0.4.4: the plugin vise-trailer-cash (0.5.0) books and answers over VISE's event bus (vise.events, VISE 0.5.0):
-- "vise-trailer-cash:book" { n, delta, ped } -> "vise-trailer-cash:booked" { n, ok, why, balance }, and
-- "vise-trailer-cash:ask" { ped } -> "vise-trailer-cash:account" { balance }: the whole account. Up to 0.4.3 the
-- app read the balance through VISE::_ADD_CASH, which sees only one of the account's two stacks: with $98,000 on
-- the account it said "not enough" for $15,000.
local paying: any = nil
Five.cash_n = 0
Five.account = nil :: number? -- the account as the plugin last said (nil: not known)
-- the most the account may hold, read from the game by the plugin (it grows with the story; nil: not known)
Five.limit = nil :: number?

local function handle_hex(h: string): string
    local parts = table.create(16)
    for i = 1, 16 do
        parts[i] = string.format("%02x", string.byte(h, i) or 0)
    end
    return table.concat(parts)
end

local function events(): any
    local ev: any = vise.events
    return if type(ev) == "table" and type(ev.emit) == "function" and type(ev.on) == "function" then ev else nil
end

local function emit(name: string, payload: any): boolean
    local ev = events()
    return ev ~= nil and pcall(ev.emit, name, payload)
end

-- Asks the plugin what is on the account; the answer comes as "vise-trailer-cash:account".
Five.ask = function()
    Five.account = nil -- until the plugin answers: a stale amount would refuse what the account now holds
    Five.limit = nil
    local ped = player_ped()
    if ped then
        emit("vise-trailer-cash:ask", { ped = handle_hex(ped) })
    end
end

-- Books `delta` on the account; done(ok, balance after, why) once the plugin answers, or after 4 s without an
-- answer (why "none"). While it waits `paying` is set.
Five.book = function(delta: number, done: (boolean, number?, string?) -> ())
    local ped = player_ped()
    if ped == nil or events() == nil then
        done(false, nil, if ped == nil then "ped" else "events")
        return
    end
    if Five.cash_n == 0 then
        local ok, old = pcall(vise.storage.get, "cash")
        Five.cash_n = if ok and type(old) == "table" and type(old.cash_n) == "number" then old.cash_n else 0
    end
    Five.cash_n += 1
    pcall(vise.storage.set, "cash", { cash_n = Five.cash_n })
    paying = { n = Five.cash_n, delta = delta, ["until"] = clock + 4.0, done = done }
    if not emit("vise-trailer-cash:book", { n = Five.cash_n, delta = delta, ped = handle_hex(ped) }) then
        paying = nil
        done(false, nil, "events")
    end
end

Five.on_booked = function(p: any)
    if type(p) ~= "table" then
        return
    end
    if type(p.balance) == "number" and p.balance >= 0 then
        Five.account = p.balance
    end
    if type(p.limit) == "number" then
        Five.limit = if p.limit > 0 then p.limit else nil
    end
    local w = paying
    if w == nil or p.n ~= w.n then
        return
    end
    paying = nil
    w.done(p.ok == true, if type(p.balance) == "number" and p.balance >= 0 then p.balance else nil,
        if type(p.why) == "string" then p.why else nil)
end

Five.on_account = function(p: any)
    if type(p) == "table" and type(p.balance) == "number" then
        Five.account = if p.balance >= 0 then p.balance else nil
        Five.limit = if type(p.limit) == "number" and p.limit > 0 then p.limit else nil
    end
end

do
    local ev = events()
    if ev then
        pcall(ev.on, "vise-trailer-cash:booked", function(p: any)
            Five.on_booked(p)
        end)
        pcall(ev.on, "vise-trailer-cash:account", function(p: any)
            Five.on_account(p)
        end)
    end
end

-- Each tick while a booking waits: no answer after 4 s, nothing was booked.
Five.paying_step = function()
    local p = paying
    if p == nil or clock < p["until"] then
        return
    end
    paying = nil
    log(string.format("vise-trailer-cash did not answer the booking of $%d within 4 s (not installed, an older "
        .. "VISE, or another game build): nothing booked", p.delta))
    p.done(false, nil, "none")
end

-- The purchase itself (paid, or free with charge_money off): saved, and on its way.
local function finish_buy(entry: Core.CatalogEntry, x: number, y: number, z: number, h: number, on_site: boolean)
    local t, nid = Core.add_trailer(trailers, next_id, entry, x, y, z, h)
    if t == nil then
        return
    end
    next_id = nid :: number
    write_save()
    enqueue(t.id, true, on_site)
    log("bought " .. entry.model .. " as #" .. t.id .. (if on_site then " at the trader" else ""))
    -- at the trader her shop closes after a purchase, so you can move again (0.3.36); the
    -- message then shows in the small box
    if app.open and app.trader then
        close_app()
        hint(Core.tr("app"), Core.tr("coming", Core.model_name(entry.model) or entry.name))
        return
    end
    -- in the app only: with the app put away the game's cash counter shows the purchase
    if app.open then
        hint(Core.tr("app"), Core.tr("coming", Core.model_name(entry.model) or entry.name))
    end
    if app.open and app.mode ~= "list" then
        show(Core.shop_page(Core.CATALOG, SETTINGS.show_prices, #trailers))
    end
end

-- What selling `t` pays back (0.3.38): 80 % of its price onto the account.
local function refund_for(t: Core.Trailer): number
    return if SETTINGS.charge_money then Core.sell_price(t) else 0
end

-- The sale itself (paid back, or nothing to pay back): the trailer goes.
local function finish_sell(t: Core.Trailer, refund: number, as_cash: boolean?)
    if job and job.trailer.id == t.id then
        release_model(t.hash)
        job = nil
    end
    take_out(t, true)
    Core.remove_trailer(trailers, t.id)
    retry_at[t.id] = nil
    write_save()
    log("sold #" .. t.id .. (if refund > 0 then string.format(" for $%d back", refund) else ""))
    if refund > 0 then
        hint(Core.tr("app"), Core.tr(if as_cash then "sold_cash" else "sold_paid", Core.trailer_name(t), Core.format_price(refund)))
    else
        hint(Core.tr("app"), Core.tr("sold", Core.trailer_name(t)))
    end
    if app.open and app.mode ~= "list" then
        if #trailers > 0 then
            local px, py = player_xy()
            show(Core.owned_page(trailers, px, py))
        else
            show(Core.main_page(0))
        end
    end
end

-- Does what a row says: shows the next page, starts a delivery, sells, closes.
local function act(r: Core.Row)
    local a = r.action
    if a == "close" then
        close_app()
        return
    elseif a == "main" then
        if app.trader then
            close_app() -- the trader's shop has no first page
            return
        end
        show(Core.main_page(#trailers))
    elseif a == "shop" then
        show(Core.shop_page(Core.CATALOG, SETTINGS.show_prices, #trailers))
    elseif a == "owned" then
        if #trailers == 0 then
            hint(Core.tr("app"), Core.tr("none_owned"))
            show(Core.main_page(0))
        else
            local px, py = player_xy()
            show(Core.owned_page(trailers, px, py))
        end
    elseif a == "buy" then
        local entry = Core.CATALOG[r.arg :: number]
        if entry == nil then
            return
        end
        if #trailers >= Core.MAX_OWNED then
            hint(Core.tr("app"), Core.tr("full", Core.MAX_OWNED))
            return
        end
        if paying then
            hint(Core.tr("app"), Core.tr("paying"))
            return
        end
        local on_site = app.trader
        local at = if on_site then SETTINGS.trader else nil
        local x, y, z, h, why = delivery_spot(entry.hash, at)
        if x == nil then
            hint(Core.tr("app"), why :: string)
            return
        end
        if SETTINGS.charge_money then
            local known = Five.account
            if known ~= nil and known < entry.price then
                log(string.format("not enough on the account for $%d ($%d): nothing bought", entry.price, known))
                hint(Core.tr("app"), Core.tr("no_cash"))
                return
            end
            Five.book(-entry.price, function(ok: boolean, left: number?, why: string?)
                if not ok then
                    log(string.format("$%d could not be taken (%s): nothing bought", entry.price, tostring(why)))
                    hint(Core.tr("app"), Core.tr(if why == "no_cash" then "no_cash" else "pay_failed"))
                    return
                end
                log(string.format("paid $%d from the account ($%s left)", entry.price, tostring(left)))
                finish_buy(entry, x :: number, y :: number, z :: number, h :: number, on_site)
            end)
            return
        end
        finish_buy(entry, x, y :: number, z :: number, h :: number, on_site)
    elseif a == "pick" then
        local t = Core.find_trailer(trailers, r.arg :: number)
        if t then
            local px, py = player_xy()
            if app.mode == "list" then
                hint(Core.trailer_name(t) .. " #" .. t.id, Core.tr("away", Core.format_distance(Core.dist2d(px, py, t.x, t.y))))
            end
            show(Core.trailer_page(t, px, py))
        end
    elseif a == "storage" or a == "bag_put" or a == "bag_take" then
        local id = if a == "bag_take" then app.storage_id else r.arg :: number
        local t = Core.find_trailer(trailers, id or -1)
        if t == nil then
            return
        end
        if a ~= "storage" then
            local said = Storage.act(t, a == "bag_put", if a == "bag_take" then r.arg :: number else nil)
            log("storage: " .. Core.tr(said))
            if said == "busy" then
                -- 0.3.60: after taking a bag you walk off at once; after stowing one the list shows it
                local st0 = if a == "bag_put" then Storage.state(t) else nil
                if st0 then
                    Storage.trunk.reopen = { id = t.id, stored = #st0.stored, until_ = clock + 15 }
                end
                close_app()
                return
            end
        end
        local st, why = Storage.state(t)
        if st == nil then
            log("storage: " .. Core.tr(why :: string))
            local px, py = player_xy()
            show(Core.trailer_page(t, px, py, false))
            return
        end
        app.storage_id = t.id
        local goods = {}
        for _, b in st.stored do
            table.insert(goods, b.value) -- 0.3.59: what each bag is worth
        end
        show(Core.storage_page(t, goods, st.spaces, #st.carried, app.mode == "list"))
    elseif a == "route" then
        local t = Core.find_trailer(trailers, r.arg :: number)
        if t then
            if Five.mark_on_gps(t) then
                hint(Core.tr("app"), Core.tr("gps_marked", Core.trailer_name(t)))
            end
        end
    elseif a == "deliver" then
        local t = Core.find_trailer(trailers, r.arg :: number)
        if t == nil then
            return
        end
        -- 0.4.3: not again while it already stands near you
        local near_m = Five.out_and_near(t)
        if near_m then
            hint(Core.tr("app"), Core.tr("too_near", Core.trailer_name(t), Core.format_distance(near_m),
                Core.format_distance(SETTINGS.redeliver_distance)))
            return
        end
        -- out of the way first, so the old one does not stand on the new spot
        if job and job.trailer.id == t.id then
            release_model(t.hash)
            job = nil
        end
        take_out(t, true)
        local x, y, z, h, why = delivery_spot(t.hash)
        if x == nil then
            hint(Core.tr("app"), why :: string)
            return
        end
        t.x, t.y, t.z, t.heading = x, y, z, h
        retry_at[t.id] = nil
        write_save()
        enqueue(t.id, true)
        hint(Core.tr("app"), Core.tr("coming", Core.trailer_name(t)))
        if app.mode ~= "list" then
            local px, py = player_xy()
            show(Core.trailer_page(t, px, py))
        end
    elseif a == "sell_ask" then
        local t = Core.find_trailer(trailers, r.arg :: number)
        if t then
            show(Core.sell_page(t, refund_for(t)))
        end
    elseif a == "sell" then
        local t = Core.find_trailer(trailers, r.arg :: number)
        if t == nil then
            return
        end
        local refund = refund_for(t)
        if refund <= 0 then
            finish_sell(t, 0)
            return
        end
        if paying then
            hint(Core.tr("app"), Core.tr("paying"))
            return
        end
        -- the account's limit (the game's, grows with the story): a sale past it is refused
        local limit = Five.limit
        local known = Five.account
        if limit ~= nil and known ~= nil and known + refund > limit then
            log(string.format("$%d would take the account ($%d) past its limit $%d: #%d not sold", refund, known, limit, t.id))
            hint(Core.tr("app"), Core.tr("account_full", Core.format_price(limit), Core.trailer_name(t)))
            return
        end
        Five.book(refund, function(ok: boolean, _left: number?, why: string?)
            if not ok then
                log(string.format("$%d could not be put back (%s): #%d not sold", refund, tostring(why), t.id))
                if why == "full" then
                    hint(Core.tr("app"), Core.tr("account_full", Core.format_price(Five.limit or 0), Core.trailer_name(t)))
                    return
                end
                hint(Core.tr("app"), Core.tr("refund_failed", Core.trailer_name(t)))
                return
            end
            if Core.find_trailer(trailers, t.id) == nil then
                return -- gone meanwhile
            end
            log(string.format("$%d back onto the account for #%d", refund, t.id))
            finish_sell(t, refund)
        end)
    end
end

-- The list menu's row with the stick (0.3.35): list_menu_helpers counts only the menu buttons
-- (D-pad, arrow keys); the game moves its highlight by the left stick too, so A bought the row the
-- module was on, not the one you saw. The stick's moves are counted here on top of the module's
-- row, the game's highlight is kept on that row, and A takes it.
local function stick_y(): number
    local ok, v = pcall(vise.input.pad_axis, "LEFT_Y")
    return if ok and type(v) == "number" then v else 0
end

-- The game's list menu, read here (0.3.37). list_menu_helpers follows the row by counting
-- IS_CONTROL_PRESSED edges of the menu buttons and puts the game's highlight back on its count:
-- the left stick (and a held button the game repeats) moved the game's highlight past that count,
-- so A bought another row than the one shown. VICEHUSTLING's lists showed the way: leave the
-- module's update out, follow the row here from every source (the game's menu controls, the pad's
-- d-pad and stick, the arrow keys), put the game's highlight on it only when the buttons have been
-- still for a moment (2, 7 and 15 ticks), and take A only once they have been still for 3.
-- 0.4.5: each of up, down, A and B in all three of the game's families (game menu, script pad, frontend),
-- as VISE's own UI kit reads them: which family the game keeps mapped outside its own menus differs, and a pad
-- only the game reads (a DualSense) comes only through these.
local MENU = {
    { 0x911CB09E, 0x0DC15ADD, 0x6319DB71 }, { 0x4403F97F, 0xB1DA5574, 0x05CA7C52 },
    { 0x43DBF61F, 0x37933367, 0xC7B5340A }, { 0x308588E6, 0x22A3B800, 0x156F7119 },
}
local FAMILY = { "game menu", "script pad", "frontend" }
local said_family: { [number]: boolean } = {}
local LT = { at = 1, held = { false, false, false, false }, off = { 9, 9, 9, 9 }, rep = 0.0, idle = 0, pend = false }

local function control_down(list: { number }): boolean
    for i, h in list do
        local ok, v = call("PAD::IS_CONTROL_PRESSED", "i32,u32->b", 0, h)
        if ok and v == true then
            if not said_family[i] then
                said_family[i] = true
                log("the game's " .. FAMILY[i] .. " buttons reach the app")
            end
            return true
        end
    end
    return false
end

local function key_down(vk: number): boolean
    local ok, v = pcall(vise.input.is_key_down, vk)
    return ok and v == true
end

local function pad_held(name: string): boolean
    local ok, p = pcall(vise.input.pad_is_down, name)
    return ok and p == true
end

-- up, down, A, B: down now from any source
local function list_signals(): { boolean }
    local y = stick_y() * SETTINGS.stick_up
    return {
        control_down(MENU[1]) or pad_held("DPAD_UP") or key_down(0x26) or y > 0.5,
        control_down(MENU[2]) or pad_held("DPAD_DOWN") or key_down(0x28) or y < -0.5,
        control_down(MENU[3]) or pad_held("A") or key_down(0x0D),
        control_down(MENU[4]) or pad_held("B") or key_down(0x08) or key_down(0x1B),
    }
end

-- A list just opened on row `at`: what is held now (the button that opened it) is no press.
list_reset = function(at: number)
    LT.at, LT.idle, LT.pend = at, 0, false
    LT.held = list_signals()
    LT.off = { 9, 9, 9, 9 }
end

-- Every tick while the list is open: "pick" and the row, "back", or nil.
local function list_track(n: number): (string?, number?)
    n = math.max(1, n)
    local s = list_signals()
    local press = {}
    for i = 1, 4 do
        -- a press: down now, up for 2 ticks before (the game now and then says "down" once more
        -- just after a press)
        press[i] = s[i] and not LT.held[i] and LT.off[i] >= 2
        LT.off[i] = if s[i] then 0 else LT.off[i] + 1
        if s[i] and not LT.held[i] and not press[i] then
            s[i] = false -- that bounce is no hold either
        end
    end
    local moved = false
    for i = 1, 2 do
        local dir = if i == 1 then -1 else 1
        if press[i] then
            LT.at, LT.rep, moved = (LT.at - 1 + dir) % n + 1, clock + 0.45, true
        elseif s[i] and LT.held[i] and clock >= LT.rep then
            LT.at, LT.rep, moved = (LT.at - 1 + dir) % n + 1, clock + 0.15, true -- held: repeats
        end
    end
    LT.held = s
    LT.idle = if moved or s[1] or s[2] then 0 else LT.idle + 1
    if LT.idle == 2 or LT.idle == 7 or LT.idle == 15 then
        call("HUD::_SET_ENTITY_LIST_MENU_HIGHLIGHT", "i32->", LT.at - 1)
    end
    if press[4] then
        return "back", nil
    end
    LT.pend = LT.pend or press[3]
    if LT.pend and LT.idle >= 3 then
        LT.pend = false
        return "pick", LT.at
    end
    return nil, nil
end

local function pad(name: string): boolean
    local ok, p = pcall(vise.input.pad_just_pressed, name)
    return ok and p == true
end

local function key(vk: number): boolean
    if vk == 0 then
        return false
    end
    local ok, p = pcall(vise.input.just_pressed, vk)
    return ok and p == true
end

local function pad_down(name: string): boolean
    local ok, p = pcall(vise.input.pad_is_down, name)
    return ok and p == true
end

-- The left stick as up/down in the app's own page (0.3.36): -1 up, 1 down, 0 none; a held stick
-- repeats after 0.45 s, then every 0.15 s.
local function stick_move(): number
    local v = stick_y() * SETTINGS.stick_up
    local dir = if v > 0.5 then -1 elseif v < -0.5 then 1 else 0
    if dir == 0 then
        list_stick.dir = 0
        return 0
    end
    if dir ~= list_stick.dir then
        list_stick.dir, list_stick.next = dir, clock + 0.45
        return dir
    elseif clock >= list_stick.next then
        list_stick.next = clock + 0.15
        return dir
    end
    return 0
end

-- 0.4.4: the game's own menu buttons for the drawn app, read before they are switched off for the phone. VISE
-- reads the pad through XInput or SDL3; a DualSense the runner reads itself (VODKA: "reading the DualSense
-- directly") is not there for VISE, and the app stood frozen on its first page with no way to close it. These
-- count only while nothing VISE reads itself is down, so a press is never taken twice.
-- 0.4.5: no longer "only while VISE has no pad": VISE can report a pad (another controller, a virtual one) and
-- still not see the DualSense in the hand; the app then took no button at all. Now the game's buttons count
-- whenever no key, pad button or stick VISE reads is held (the game's menu takes those too).
local game_menu = { held = { false, false, false, false }, press = { false, false, false, false } }
local function game_menu_step()
    local use = not (key_down(0x26) or key_down(0x28) or key_down(0x0D) or key_down(0x08) or key_down(0x1B))
        and not (pad_held("DPAD_UP") or pad_held("DPAD_DOWN") or pad_held("A") or pad_held("B"))
        and math.abs(stick_y()) < 0.3
    for i = 1, 4 do
        -- held is kept even while not used: a game button that is still down when VISE's copy of it is let go
        -- (the game may see it a frame later) is no second press
        local down = control_down(MENU[i])
        game_menu.press[i] = use and down and not game_menu.held[i]
        game_menu.held[i] = down
    end
end

-- The drawn app's buttons, once per tick while it is open.
local function app_input()
    local p = app.page
    if p == nil then
        close_app()
        return
    end
    if clock < app.splash_until then
        -- the start screen: only B (closing) counts
        if pad("B") or key(0x08) or key(0x1B) or game_menu.press[4] then
            close_app()
        end
        return
    end
    local n = #p.rows
    local s = stick_move()
    local gm = game_menu.press
    if pad("DPAD_UP") or key(0x26) or s < 0 or gm[1] then
        app.sel = Core.move_selection(n, app.sel, -1)
    elseif pad("DPAD_DOWN") or key(0x28) or s > 0 or gm[2] then
        app.sel = Core.move_selection(n, app.sel, 1)
    elseif pad("A") or key(0x0D) or gm[3] then
        local r = p.rows[app.sel]
        if r then
            act(r)
        end
    elseif pad("B") or key(0x08) or key(0x1B) or gm[4] then
        if p.back then
            act(p.back)
        else
            close_app()
        end
    end
end

local function app_step(dt: number)
    local ph = phone_api()
    -- The icon goes in once (VISE keeps it by name; asking again would only answer the same id). VISE
    -- lands it while the phone fills its home screen: on VISE 0.5.0 (app_poll) at once, so it is there
    -- the first time the phone comes out (0.4.1; added with the phone open it came only the second time);
    -- before 0.5.0 with the phone open, as up to 0.3.65.
    if ph and SETTINGS.phone_icon and not app_tried and (type(ph.app_poll) == "function" or phone_is_open()) then
        app_tried = true
        local icon: any = nil
        local okp, key_or_nil, why = pcall(vise.gameui.picture_load, "lib/vise_trailer_icon.png", "vise_trailer_icon")
        if okp and type(key_or_nil) == "string" then
            icon = key_or_nil
        else
            log_once("icon", "own icon not loaded (" .. tostring(if okp then why else key_or_nil)
                .. "): the phone shows a stock icon")
        end
        local ok, id, err = pcall(ph.app_add, APP_NAME, Core.tr("app"), icon)
        if ok and type(id) == "number" then
            app_id = id
            log("phone icon added")
        else
            log("phone icon not added: " .. tostring(if ok then err else id))
        end
    end

    -- 0.4.0 (VISE 0.5.0): the phone reports our icon being chosen; then it alone opens the app
    local launched = false
    if ph and app_id and type(ph.app_poll) == "function" then
        local okp, n = pcall(ph.app_poll, app_id)
        if okp and type(n) == "number" then
            if not Five.polls then
                Five.polls = true
                log("the phone reports the icon: it opens the app (no RB prompt)")
            end
            launched = n > 0 and not app.open
        end
    end

    local open = phone_is_open()

    if app.open then
        if app.mode == "list" then
            local n = if app.page then #app.page.rows else 1
            local event, row = nil, nil
            if ListMenu.is_open() then
                event, row = list_track(n) -- the row followed here, not by the module (0.3.37)
                if event ~= nil then
                    ListMenu.close()
                end
            end
            if event == "pick" and row and app.page and app.page.rows[row] then
                log(string.format("trader: row %d of %d picked: %s", row, n, app.page.rows[row].text))
                local before = app.page
                act(app.page.rows[row])
                if app.page == before and app.open then
                    app.open = ListMenu.is_open()
                end
            elseif not ListMenu.is_open() then
                app.open = false
                app.page = nil
            end
            if not app.open then
                app.trader = false
            end
        else
            game_menu_step() -- before the game's menu buttons are switched off for this tick
            block_controls()
            if not open and not app.trader then
                close_app()
            else
                hold_player(app.trader)
                app_input()
            end
        end
        prompt_step(false, dt)
        return
    end

    hold_player(false) -- never left held once her shop is shut
    if app.release then
        -- keep the phone from taking the button that closed the app
        if pad_down("B") or pad_down("A") then
            block_controls()
        else
            app.release = false
        end
    end

    prompt_step(open and not Five.polls, dt)
    if launched or (open and not Five.polls) then
        local pressed = launched or prompt_pressed()
            or (SETTINGS.open_pad ~= "" and pad(SETTINGS.open_pad))
            or key(SETTINGS.open_key)
        if pressed then
            prompt_step(false, dt)
            open_app()
        end
    end
end

-- ------------------------------------------------------------------ the trader (0.3.27)

-- A woman at a fixed place who sells the trailers on site: she is put in the world when you
-- come near and taken out when you are far; near her the game's interaction prompt opens the
-- app's shop as a panel on the screen (no phone). See SETTINGS.trader.
local trader = {
    ped = nil :: string?,
    stage = "away", -- away, load, find, here
    time = 0.0,
    poll = 0.0,
    try = 0,
    model = nil :: string?,
    before = {} :: { [string]: boolean },
    retry_at = 0.0,
    blip = nil :: number?,
    prompt = nil :: number?,
    prompt_fails = 0,
    pressed_before = false,
    reword = 0.0,
}

-- The name on the map (0.3.28): a label of the game's given our words by VISE, made a text
-- object by the game, given to the blip. (0.3.5 passed a plain string to _BLIP_SET_TEXT and the
-- game crashed: the native takes a text object, as the game's list menu rows are made.) VISE
-- words only a label the game has (an own name answered false in 0.3.28). INTERACT_DRINK, the
-- list menu pool's last label: a list lends it only for a twelfth row (her shop has twelve) and
-- gives it back empty, so trader_step words it again while no list is open.
local TRADER_LABEL = vise.joaat("INTERACT_DRINK")
local trader_named = false
local function trader_label_words(): boolean
    local name = SETTINGS.trader.blip_name
    if type(name) ~= "string" or name == "" then
        return false
    end
    local ok, set = call("VISE::_SET_TEXT_LABEL", "u32,buf->b", TRADER_LABEL, text_buffer(name))
    return ok and set == true
end
local function trader_blip_name(id: number)
    local name = SETTINGS.trader.blip_name
    if type(name) ~= "string" or name == "" then
        return
    end
    if not trader_label_words() then
        log_once("tradername", "the trader's blip keeps the style's name: the game took no words for its label")
        return
    end
    local tok, text = call("HUD::_CREATE_LOCALIZED_TEXT", "i32,u32,u64->u64", 0, TRADER_LABEL, 0)
    if not tok or type(text) ~= "string" or text == "0x" .. string.rep("0", 16) then
        log_once("tradername", "the trader's blip keeps the style's name: no text object (" .. tostring(text) .. ")")
        return
    end
    local ok, err = call("MAP::_BLIP_SET_TEXT", "i32,u64->", id, text)
    trader_named = ok
    log_once("tradername", "the trader's blip is named \"" .. name .. "\": " .. tostring(ok) .. (if ok then "" else ", " .. tostring(err)))
end

local function trader_blip(on: boolean)
    local T = SETTINGS.trader
    if on and T.map_blip and trader.blip == nil then
        local ok, id = call("MAP::BLIP_ADD_FOR_COORDS", "u32,v3->i32", T.blip_style or SETTINGS.blip_style_hash, T.x, T.y, T.z)
        if ok and type(id) == "number" and id ~= 0 then
            trader.blip = id
            blip_style(id) -- the car picture, no focus ring
            if T.map_only then
                -- on the map only: blip_modifier_medium_range sets the style's world marker to
                -- "none" (seen on the trailers in 0.3.12); the waypoint modifier (0.3.28) does
                -- that only on the waypoint style
                local mok, mr = call("MAP::BLIP_ADD_MODIFIER", "i32,u32->b", id, T.hide_modifier or 0x9048DBB1)
                log_once("traderhide", "the trader's world marker hidden: " .. tostring(mok) .. ", " .. tostring(mr))
            end
            trader_blip_name(id)
        else
            log_once("traderblip", "the game made no map blip for the trader (" .. tostring(id) .. ")")
        end
    elseif not on and trader.blip then
        blip_remove(trader.blip)
        trader.blip = nil
    end
end

-- The game's own interaction on her (0.3.28; the "Y  BUY ..." kind shops have): registered as
-- VISE's prompt_helpers do it. vise.gameui.prompt (0.3.27) answered "unavailable" in game.
local INTERACTION = 0x86466347 -- a plain press, in game 1.0.2.1
local function trader_prompt(on: boolean)
    if on and trader.prompt == nil and trader.prompt_fails < 3 and trader.ped then
        local ok, id = call("PLAYER::_REGISTER_STANDALONE_INTERACTION", "i32,v3,h,v3,b,b,i32,b->i32",
            INTERACTION - 0x100000000, 0, 0, 0, trader.ped, 0, 0, 0, false, false, 0, false)
        if ok and type(id) == "number" and id ~= 0 then
            local tok, terr = call("VISE::_SET_INTERACTION_PROMPT_TEXT", "i32,buf->", id, text_buffer(Core.tr("trader_prompt")))
            local gok, gerr = call("PLAYER::_GRANT_INTERACTION", "i32->", id)
            if gok then
                trader.prompt = id
                trader.pressed_before = false
                log_once("traderprompt", "the trader's interaction is there" .. (if tok then "" else " (no words: " .. tostring(terr) .. ")"))
                return
            end
            call("PLAYER::_UNREGISTER_STANDALONE_INTERACTION", "i32->", id)
            id = gerr
        end
        trader.prompt_fails += 1
        if trader.prompt_fails >= 3 then
            log("the game made no interaction at the trader (" .. tostring(id) .. ")")
        end
    elseif on and trader.prompt then
        -- a save load or the end of its game script takes it away: made again
        local ok, valid = call("PLAYER::IS_PLAYER_CONTROL_ON", "i32->b", trader.prompt)
        if ok and valid ~= true then
            trader.prompt = nil
        end
    elseif not on and trader.prompt then
        call("PLAYER::_UNREGISTER_STANDALONE_INTERACTION", "i32->", trader.prompt)
        trader.prompt = nil
    end
end

-- true once per press of her interaction
local function trader_pressed(): boolean
    if trader.prompt == nil then
        return false
    end
    local ok, done = call("PLAYER::_GET_HAS_INTERACTION_BEEN_COMPLETED", "i32->b", trader.prompt)
    local now = ok and done == true
    local was = trader.pressed_before
    trader.pressed_before = now
    return now and not was
end

local function trader_remove(why: string)
    trader_prompt(false)
    if trader.ped then
        delete_ped(trader.ped)
        wlog("trader taken out of the world (" .. why .. ")")
    end
    if trader.model then
        release_model(trader.model)
    end
    trader.ped, trader.model, trader.stage = nil, nil, "away"
end

-- Her shop: the game's list menu (the one shops and petrol stations open), at her when
-- list_at_her, else in the middle of the screen; list_menu = false draws the app's own page.
local function open_trader_shop()
    local T = SETTINGS.trader
    app.mode = if T.list_menu ~= false then "list" else "screen"
    app.trader = true
    app.splash_until = 0
    app.page = nil
    show(Core.shop_page(Core.CATALOG, SETTINGS.show_prices, #trailers))
    log("trader: the shop opens (" .. app.mode .. ")")
end

local function trader_step(dt: number)
    local T = SETTINGS.trader
    if not T or not T.enabled then
        return
    end
    trader.time += dt
    trader.poll -= dt
    local ped = player_ped()
    local px, py, pz
    if ped then
        px, py, pz = coords(ped)
    end
    if px == nil then
        trader_prompt(false)
        return
    end
    local d = Core.dist2d(px, py :: number, T.x, T.y)
    trader_blip(true)
    trader.reword -= dt
    if trader_named and trader.reword <= 0 and not ListMenu.is_open() then
        trader.reword = 5
        trader_label_words() -- a list menu may have lent the label and given it back empty
    end

    -- the prompt and the shop: on foot, near her, nothing else open
    local near = trader.stage == "here" and d <= T.talk_radius
    if near then
        local vok, veh = call("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
        near = not (vok and valid(veh))
    end
    if app.open then
        if app.trader and d > T.talk_radius + 3 then
            close_app() -- walked away
        end
        trader_prompt(false)
    else
        trader_prompt(near)
        if near and trader_pressed() then
            trader_prompt(false)
            open_trader_shop()
        end
    end

    if trader.poll > 0 then
        return
    end
    trader.poll = 0.25
    if trader.blip then
        unfocus_step(trader.blip) -- the game puts the focus ring back on, as on the trailers
    end
    if trader.stage == "away" then
        if d <= T.spawn_radius and clock >= trader.retry_at and #T.models > 0 then
            trader.model = Core.normalize_hash(T.models[(trader.try % #T.models) + 1])
            trader.stage, trader.time = "load", 0
        end
    elseif d > T.despawn_radius then
        trader_remove("you are far")
    elseif trader.stage == "load" then
        local m = trader.model :: string
        call("STREAMING::REQUEST_MODEL", "u64->", m)
        local ok, loaded = call("STREAMING::HAS_MODEL_LOADED", "u64->b", m)
        if ok and loaded == true then
            trader.before = {}
            for _, p in peds_near(T.x, T.y, T.z, 6) do
                trader.before[p.handle] = true
            end
            local cok, r = call("VISE::_CREATE_PED", "u64,v3,f32->i32", m, T.x, T.y, T.z + 0.3, T.heading)
            if cok and r == 1 then
                trader.stage, trader.time = "find", 0
            elseif not cok or r ~= 0 then
                log("the game refused the trader (" .. tostring(r) .. ")")
                trader.try += 1
                trader.retry_at = clock + 10
                trader_remove("refused")
            end
        elseif trader.time > 10 then
            trader.try += 1
            trader.retry_at = clock + 10
            trader_remove("her model did not load")
        end
    elseif trader.stage == "find" then
        local me = player_ped()
        for _, p in peds_near(T.x, T.y, T.z, 4) do
            if p.hash == trader.model and not trader.before[p.handle] and p.handle ~= me then
                trader.ped = p.handle
                break
            end
        end
        local h = trader.ped
        if h then
            call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", h, true, true)
            call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", h, true)
            call("ENTITY::SET_ENTITY_COORDS", "h,v3,b,b,b,b->", h, T.x, T.y, T.z, false, false, false, false)
            call("ENTITY::SET_ENTITY_HEADING", "h,f32->", h, T.heading)
            call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", h, true)
            show_ped(h)
            trader.stage = "here"
            log(string.format("trader in the world at %.1f, %.1f (%s)", T.x, T.y, trader.model :: string))
        elseif trader.time > 6 then
            trader.try += 1
            trader.retry_at = clock + 10
            trader_remove("she did not appear")
        end
    elseif trader.stage == "here" then
        local h = trader.ped :: string
        local dok, dead = call("ENTITY::IS_ENTITY_DEAD", "h->b", h)
        if not exists(h) or (dok and dead == true) then
            -- gone or killed: back after a while
            if app.trader then
                close_app()
            end
            trader.retry_at = clock + 60
            trader_remove(if exists(h) then "she died" else "the game removed her")
        end
    end
end

-- ------------------------------------------------------------------ drawing

-- Colours ({ r, g, b } 0..255, alpha 0..1). 0.3.64: the app's pages in the start screen's colours (dark violet,
-- hot pink, a pale pink white) instead of the game's grey phone apps; teal stays for the markers over trailers.
local C = {
    bg = { 44, 6, 62, 1 }, -- the start picture's violet, darker
    row = { 74, 16, 96, 0.94 },
    pink = { 236, 24, 158, 1 }, -- the "Hoes" pink
    pale = { 255, 214, 236, 1 },
    white = { 255, 246, 250, 1 },
    muted = { 206, 166, 222, 1 },
    teal = { 70, 200, 165, 1 },
    red = { 230, 85, 95, 1 },
    note = { 96, 14, 78, 1 },
    shadow = { 0, 0, 0, 0.45 },
}

-- Offline tests read the drawn words through this (nil in game).
local test_text: any = (vise :: any).test_text

-- 0.4.4: letters VISE's UI kit font (Roboto, cut to a few Latin-1 letters) does not have, drawn as "?" until
-- now: "ß" as "ss", "Ä" as "Ae", accents and Polish letters as their base letter. The font has ä ö ü é è à ç ñ.
local PLAIN: { [string]: string } = {
    ["ß"] = "ss", ["Ä"] = "Ae", ["Ö"] = "Oe", ["Ü"] = "Ue",
    ["á"] = "a", ["â"] = "a", ["ã"] = "a", ["Á"] = "A", ["À"] = "A", ["Â"] = "A", ["Ã"] = "A",
    ["ê"] = "e", ["ë"] = "e", ["É"] = "E", ["È"] = "E", ["Ê"] = "E",
    ["í"] = "i", ["ì"] = "i", ["î"] = "i", ["ï"] = "i", ["Í"] = "I", ["Ì"] = "I",
    ["ó"] = "o", ["ò"] = "o", ["ô"] = "o", ["õ"] = "o", ["Ó"] = "O", ["Ò"] = "O", ["Ô"] = "O", ["Õ"] = "O",
    ["ú"] = "u", ["ù"] = "u", ["û"] = "u", ["Ú"] = "U", ["Ù"] = "U",
    ["Ç"] = "C", ["Ñ"] = "N", ["¿"] = "", ["¡"] = "", ["«"] = "\"", ["»"] = "\"",
    ["ą"] = "a", ["ć"] = "c", ["ę"] = "e", ["ł"] = "l", ["ń"] = "n", ["ś"] = "s", ["ź"] = "z", ["ż"] = "z",
    ["Ą"] = "A", ["Ć"] = "C", ["Ę"] = "E", ["Ł"] = "L", ["Ń"] = "N", ["Ś"] = "S", ["Ź"] = "Z", ["Ż"] = "Z",
}
local function plain(s: string): string
    return (string.gsub(s, "[\xC2-\xC5][\x80-\xBF]", PLAIN))
end

local function T(s: string, x: number, y: number, o: any): (number, number)
    if test_text then
        test_text(s)
    end
    return Draw.text(plain(s), x, y, o)
end

local NAV = { shop = true, owned = true, pick = true, sell_ask = true }

-- The start screen. Drawn from shapes and text (what the app's pages use too): a teal trailer
-- outline, "TRAILER" in white and "Hoes" in pink on a dark violet ground. splash_picture draws
-- scripts\lib\vise_trailer_splash.png (512 x 1024) instead: off from 0.3.14 to 0.3.25 for a crash in
-- 0.3.13, which later turned out to be VISE's font atlas (fixed in 0.3.19); the drawn screen stays
-- as the fallback when the picture does not load.
local PINK = { 255, 79, 163, 1 }
local SPLASH_BG = { 26, 14, 36, 1 }
local function draw_splash(X: number, Y: number, W: number, H: number, s: number)
    if clock < trace_until then
        vise.log("vise_trailer trace: start screen")
    end
    if SETTINGS.splash_picture then
        local pic = Draw.picture("lib/vise_trailer_splash.png", "vise_trailer_splash")
        if pic then
            Draw.image(pic, X, Y, W, H)
            if test_text then
                test_text("splash picture")
            end
            return
        end
    end
    if test_text then
        test_text("splash drawn")
    end
    Draw.rect(X, Y, W, H, SPLASH_BG)
    -- the trailer: box, drawbar with its coupling, two wheels
    local cx, ty = X + W / 2, Y + H * 0.24
    local bw, bh, th = 300 * s, 130 * s, 7 * s
    local bx = cx - bw / 2 + 30 * s
    Draw.frame(bx, ty, bw, bh, th, C.teal)
    Draw.rect(bx + 30 * s, ty + 38 * s, bw - 60 * s, th, C.teal)
    Draw.rect(bx - 70 * s, ty + bh - 26 * s, 70 * s, th, C.teal)
    Draw.shape("circle", bx - 86 * s, ty + bh - 32 * s, 18 * s, 18 * s, C.teal)
    for _, wx in { bx + bw - 150 * s, bx + bw - 86 * s } do
        Draw.shape("circle", wx, ty + bh - 22 * s, 56 * s, 56 * s, C.teal)
        Draw.shape("circle", wx + th, ty + bh - 22 * s + th, 56 * s - 2 * th, 56 * s - 2 * th, SPLASH_BG)
    end
    T("TRAILER", cx, Y + H * 0.47, { size = 84 * s, face = "bold", color = C.white, align = "center" })
    T("Hoes", cx, Y + H * 0.47 + 92 * s, { size = 120 * s, face = "bold", color = PINK, align = "center" })
    local ly = Y + H * 0.74
    Draw.rect(X + 110 * s, ly, W - 220 * s, 2 * s, C.muted)
    T("HAUL IT HOME", cx, ly + 22 * s, { size = 26 * s, face = "bold", color = C.white, align = "center" })
    Draw.rect(X + 110 * s, ly + 74 * s, W - 220 * s, 2 * s, C.muted)
end

-- One page of the app in the box X, Y, W, H (UI units: the box's height is the screen's 1080
-- in the phone's own display). Laid out for a display 618 units wide and scaled from that.
local function draw_page(X: number, Y: number, W: number, H: number)
    local p = app.page
    if p == nil then
        return
    end
    local s = W / 618
    if clock < app.splash_until then
        draw_splash(X, Y, W, H, s)
        return
    end
    -- 0.3.65: the neon violet pattern (palms, trailers, crowns), darkened in the picture itself
    local pic = if SETTINGS.splash_picture then Draw.picture("lib/vise_trailer_bg.png", "vise_trailer_bg") else nil
    if pic then
        Draw.image(pic, X, Y, W, H)
    else
        Draw.rect(X, Y, W, H, C.bg)
    end

    -- header: the title (centred with a back arrow on pages B goes back from), a line under it
    local top = Y + 40 * s
    if p.back then
        Draw.shape("chevron_left", X + 22 * s, top + 2 * s, 32 * s, 32 * s, C.white)
        T(p.title, X + W / 2, top, { size = 30 * s, face = "bold", color = C.white, align = "center", max_width = W - 130 * s })
        T(p.subtitle, X + W / 2, top + 44 * s, { size = 22 * s, color = C.muted, align = "center", max_width = W - 60 * s })
    else
        T(p.title, X + 30 * s, top, { size = 34 * s, face = "bold", color = C.white, max_width = W - 60 * s })
        T(p.subtitle, X + 30 * s, top + 46 * s, { size = 22 * s, color = C.muted, max_width = W - 60 * s })
    end
    Draw.round_rect(if p.back then X + W / 2 - 40 * s else X + 30 * s, top + 84 * s, 80 * s, 5 * s, 3 * s, C.pink)

    -- a message at the bottom for a few seconds
    local bottom = Y + H - 30 * s
    if note_text ~= "" and clock < note_until then
        local nh = 78 * s
        bottom -= nh + 14 * s
        Draw.round_rect(X + 24 * s, bottom + 14 * s, W - 48 * s, nh, 16 * s, C.note)
        T(note_text, X + 48 * s, bottom + 14 * s + nh / 2 - 13 * s,
            { size = 24 * s, face = "bold", color = C.pale, max_width = W - 96 * s })
    end

    -- the rows: cards, the chosen one framed in white
    local row_h, gap = 96 * s, 16 * s
    local cx, cw = X + 24 * s, W - 48 * s
    local first_y = top + 104 * s
    local fit = math.max(1, math.floor((bottom - first_y + gap) / (row_h + gap)))
    app.scroll = Core.scroll_for(app.sel, app.scroll, fit, #p.rows)
    local y = first_y
    for i = app.scroll + 1, math.min(#p.rows, app.scroll + fit) do
        local r = p.rows[i]
        if i == app.sel then
            Draw.round_rect(cx - 4 * s, y - 4 * s, cw + 8 * s, row_h + 8 * s, 20 * s, C.pink)
        end
        Draw.round_rect(cx, y, cw, row_h, 16 * s, C.row)
        local mid = y + row_h / 2
        local danger = r.action == "sell"
        local right = 0
        if r.detail and r.detail ~= "" then
            local dw = T(r.detail, cx + cw - 26 * s, mid - 13 * s, { size = 24 * s, face = "bold", color = C.pink, align = "right" })
            right = (dw or 0) + 20 * s
        elseif NAV[r.action] then
            Draw.shape("chevron_right", cx + cw - 54 * s, mid - 15 * s, 30 * s, 30 * s, C.muted)
            right = 50 * s
        elseif r.action == "deliver" then
            Draw.shape("circle", cx + cw - 66 * s, mid - 22 * s, 44 * s, 44 * s, C.pink)
            Draw.shape("tri_down", cx + cw - 56 * s, mid - 12 * s, 24 * s, 24 * s, C.white)
            right = 70 * s
        end
        T(r.text, cx + 28 * s, mid - 16 * s, { size = 28 * s, face = "bold", color = if danger then C.red else C.white,
            max_width = cw - 56 * s - right })
        y += row_h + gap
    end
    if app.scroll + fit < #p.rows then
        Draw.shape("tri_down", X + W / 2 - 14 * s, bottom - 6 * s, 28 * s, 28 * s, C.muted)
    end
end

-- A marker above each trailer of ours, like the one over your own cars: a teal disc with an
-- arrow pointing down, right above its roof. Like the game's, it shows only in a range of
-- distances: it fades in a few metres away and fades out towards marker_distance.
local function with_alpha(c: { number }, a: number): { number }
    return { c[1], c[2], c[3], c[4] * a }
end

local function draw_markers(sw: number, sh: number)
    local ped = player_ped()
    if ped == nil then
        return
    end
    local px, py, pz = coords(ped)
    if px == nil then
        return
    end
    local k = 1080 / sh
    for id, h in live do
        local t = Core.find_trailer(trailers, id)
        local x, y, z = coords(h)
        if t and x then
            local d = math.sqrt((x - px) ^ 2 + (y - (py :: number)) ^ 2 + ((z :: number) - (pz :: number)) ^ 2)
            local a = Core.marker_alpha(d, 3, 7, SETTINGS.marker_fade_from, SETTINGS.marker_distance)
            if a > 0.02 then
                local _, _, top = half_size(t.hash)
                local sx, sy = to_screen(x, y :: number, (z :: number) + top + 0.35, sw, sh)
                if sx then
                    local u, v = sx * k, (sy :: number) * k
                    local size = math.clamp(30 * 12 / d, 14, 30)
                    local cy = v - size * 1.05 -- the disc's top; the arrow's tip ends at v
                    Draw.shape("circle", u - size / 2 - 2, cy - 2, size + 4, size + 4, with_alpha(C.shadow, a))
                    Draw.shape("circle", u - size / 2, cy, size, size, with_alpha(C.teal, a))
                    Draw.shape("tri_down", u - size * 0.28, cy + size * 0.3, size * 0.56, size * 0.5, with_alpha(C.white, a))
                    Draw.shape("tri_down", u - size * 0.22, v - size * 0.12, size * 0.44, size * 0.16, with_alpha(C.teal, a))
                end
            end
        end
    end
end

local render_id_default: number? = nil

local function draw_toast()
    local x, y, w = 40, 40, 560
    local inner = w - 56
    local lines = math.max(1, math.ceil(Draw.measure(plain(toast_text), 24) / inner + 0.15))
    local h = 66 + lines * 31 + 18
    Draw.round_rect(x + 4, y + 6, w, h, 16, C.shadow)
    Draw.round_rect(x, y, w, h, 16, C.bg)
    Draw.rect(x, y + 14, 6, h - 28, C.pink)
    T(toast_title, x + 28, y + 20, { size = 22, face = "bold", color = C.pink, max_width = inner })
    T(toast_text, x + 28, y + 58, { size = 24, color = C.white, wrap = inner })
end

local function draw_step(dt: number)
    local want_app = app.open and app.mode ~= "list"
    local want_markers = SETTINGS.marker and next(live) ~= nil
    local want_toast = toast_text ~= "" and clock < toast_until
    local backend = (Draw :: any).state.backend
    if backend ~= nil and not want_app and not want_markers and not want_toast then
        return
    end
    local tracing = clock < trace_until
    if tracing then
        vise.log("vise_trailer trace: drawing begins")
    end
    Draw.begin_frame(dt)
    local sw, sh = screen_size()
    Draw.set_screen(sw, sh)
    if want_markers then
        draw_markers(sw, sh)
    end
    if want_app and app.mode == "phone" then
        if not phone_attach() then
            log("the phone's display is out of reach now: the app is drawn over the phone")
            app.mode = "screen"
        else
            if render_id_default == nil then
                local ok, id = call("HUD::GET_DEFAULT_SCRIPT_RENDERTARGET_RENDER_ID", "->i32")
                render_id_default = if ok and type(id) == "number" then id else 0
            end
            Draw.set_screen(RT_W, RT_H)
            call("HUD::SET_TEXT_RENDER_ID", "i32->", phone.rt)
            local ok, err = pcall(draw_page, 0, 0, Draw.width(), 1080)
            call("HUD::SET_TEXT_RENDER_ID", "i32->", render_id_default)
            if ok and phone.on == nil then
                phone.warm += 1
            end
            Draw.set_screen(sw, sh)
            if not ok then
                log_once("draw", "drawing the app failed: " .. tostring(err))
            end
        end
    end
    if want_app and app.mode == "screen" then
        local q = if app.trader then nil else phone_quad(sw, sh)
        local x, y, w, h
        if q then
            x, y, w, h = Core.quad_box(q)
        elseif app.trader then
            -- the trader's shop: a panel in the middle of the screen, the size of the app
            x, y, w, h = sw * 0.4, sh * 0.13, sw * 0.205, sh * 0.70
        else
            -- where the display is with the phone held up on foot (measured on a 16:9 screen)
            x, y, w, h = sw * 0.505, sh * 0.115, sw * 0.205, sh * 0.70
        end
        local k = 1080 / sh
        local ok, err = pcall(draw_page, x * k, y * k, w * k, h * k)
        if not ok then
            log_once("draw", "drawing the app failed: " .. tostring(err))
        end
    end
    if want_toast then
        local ok, err = pcall(draw_toast)
        if not ok then
            log_once("toast", "drawing a message failed: " .. tostring(err))
        end
    end
    Draw.end_frame()
    if tracing then
        vise.log("vise_trailer trace: drawing done (" .. tostring(Draw.count()) .. " pieces)")
    end
end

-- ------------------------------------------------------------------ language

-- The words follow the game's language (read again every few seconds, so a change in the
-- game's settings shows on the next page).
local lang_timer = -1.0
local lang_raw: any = "unset"
local function language_step(dt: number)
    lang_timer -= dt
    if lang_timer > 0 then
        return
    end
    lang_timer = 5
    local code
    if SETTINGS.language ~= "auto" then
        code = SETTINGS.language
    else
        local ok, n = call("LOCALIZATION::GET_CURRENT_LANGUAGE", "->i32")
        if not ok then
            log_once("lang", "the game's language can't be read (" .. tostring(n) .. "): English")
            n = nil
        end
        if n == lang_raw then
            return
        end
        lang_raw = n
        code = Core.language_from_game(n)
        if ok then
            log("game language " .. tostring(n) .. ": the app's words are '" .. code .. "'")
        end
    end
    if code ~= Core.language then
        Core.set_language(code)
        if app.open and app.mode ~= "list" and app.page then
            show(Core.main_page(#trailers))
        end
    end
end

-- 0.3.50: the trailer's trunk, as a car's: at its back the game's prompt "Kofferraum öffnen" (Y); once open,
-- "Schließen" (Y) and "Lager" (X), in the game's own words (its text labels). "Lager" opens the storage as a
-- list like the trader's. A group of interaction options as the game's scripts make them (0x0206057F 21520);
-- X is the input the game's trunk storage uses (ACTION_VEH_ACCESS_TRUNK_STORAGE).
Storage.trunk = {
    at = nil :: { x: number, y: number, z: number }?, -- where its prompt is
    GROUP = 0xAF7C55A7,
    PRESS_X = 0x9810824C,
    PRESS_B = 0x5B38252B, -- shows as B on you (0.3.54)
    st = nil :: any, -- the storage of the trailer you stand at (0.3.59)
    next_look = 0,
    reopen = nil :: any, -- { id, stored, until_ }: open its list again when the move shows (0.3.59)
    CLOSE_LABEL = 0x075B1736, -- "Close"
    STORAGE_LABEL = 0x24CEC9D5, -- "Storage"
    REACH = 2.5, -- this near to its back
    id = nil :: number?, -- the trailer whose trunk is offered
    open = false,
    group = nil :: number?,
    opts = {} :: { [string]: number },
    was = {} :: { [string]: boolean },
    fails = 0,
    back = {} :: { [number]: number }, -- trailer model -> how far its back is behind its middle
}
function Storage.trunk.back_of(h: string): (number?, number?, number?)
    local m = model_of(h)
    if m == nil then
        return nil, nil, nil
    end
    local key = tonumber(m) or 0
    local d = Storage.trunk.back[key]
    if d == nil then
        local lo, hi = buffer.create(16), buffer.create(16)
        local ok = call("MISC::GET_MODEL_DIMENSIONS", "u64,buf,buf->", m, lo, hi)
        d = if ok then math.clamp(-buffer.readf32(lo, 4), 1.0, 8.0) else 2.5
        Storage.trunk.back[key] = d
    end
    local ok, x, y, z = call("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,f32,f32,f32->v3", h, 0, -(d :: number), 0)
    if ok and Core.is_finite(x) then
        return x, y, z
    end
    return nil, nil, nil
end
function Storage.trunk.drop()
    if Storage.trunk.group then
        call("PLAYER::_UNREGISTER_INTERACTION_GROUP", "i32->", Storage.trunk.group)
    end
    Storage.trunk.group, Storage.trunk.opts, Storage.trunk.was = nil, {}, {}
end
-- The prompts for the trunk's state: closed: open; open: close and storage.
-- 0.3.59: the prompt behind the trailer, by what you can do there:
--   "stow": you carry a bag and the trailer holds none: X stows it at once
--   "storage": otherwise: X opens the list, its label with the count ("Lager 1/4")
--   "back": while its list is open: B ("Zurück") closes it (the list's own B does it; this shows it)
-- The words are this app's own (VISE::_SET_TEXT_LABEL on labels of its own); the game's if that fails.
Storage.trunk.mode = nil :: string?
Storage.trunk.sig = ""
-- 0.3.60: the words need a label the game has (names of its own showed the game's "Stow Stash Bags", 0.3.59);
-- these are the lock-on prompt's rarely seen ones, not in the list menu's pool nor used elsewhere by this app
Storage.trunk.LABEL_NAMES = { "INTERACT_INSULT", "INTERACT_COMPLIMENT", "INTERACT_TAUNT", "INTERACT_FLIRT",
    "INTERACT_APOLOGIZE", "INTERACT_CALM", "INTERACT_FOLLOW", "INTERACT_TALK", "INTERACT_HUG", "INTERACT_HOLDUP" }
Storage.trunk.LABEL_X = nil :: number?
Storage.trunk.LABEL_B = nil :: number?
Storage.trunk.labels_tried = false
-- Finds two labels the game has for the prompt's words (once).
function Storage.trunk.find_labels()
    if Storage.trunk.labels_tried then
        return
    end
    Storage.trunk.labels_tried = true
    local found = {}
    for _, name in Storage.trunk.LABEL_NAMES do
        local h = vise.joaat(name)
        local ok, set = call("VISE::_SET_TEXT_LABEL", "u32,buf->b", h, text_buffer(" "))
        if ok and set == true then
            table.insert(found, h)
            log("trunk: its words go on the game's label " .. name)
            if #found == 2 then
                break
            end
        end
    end
    Storage.trunk.LABEL_X, Storage.trunk.LABEL_B = found[1], found[2]
end
Storage.trunk.STOW_LABEL = 0x9B1F0613 -- the game's "Stow Stash Bags"
-- 0.3.61: the bag icon in front, as the game's own "Stow Stash Bags" has it (its text starts with this)
Storage.trunk.ICON = Core.BAG_ICON
function Storage.trunk.label(own: number?, text: string, game: number): number
    Storage.trunk.find_labels()
    if own == nil then
        return game
    end
    local ok, set = call("VISE::_SET_TEXT_LABEL", "u32,buf->b", own, text_buffer(text))
    return if ok and set == true then own else game
end
function Storage.trunk.make(h: string)
    Storage.trunk.drop()
    local d = Storage.trunk.back[tonumber(model_of(h) or "0") or 0] or 2.5
    -- 0.3.53: on you, as the game's scripts make prompts on the player (shared: group 0xAF7C55A7 on
    -- PLAYER_PED_ID); this app offers it only while you stand at the trailer's back. On the trailer the game
    -- offered it only from the side (0.3.50, 0.3.51); at a bare point in the world not at all (0.3.52).
    local pok, x, y, z = call("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,f32,f32,f32->v3", h, 0,
        -d - SETTINGS.trunk_out, 0)
    if not pok or not Core.is_finite(x) then
        return
    end
    Storage.trunk.at = { x = x, y = y, z = z }
    Storage.trunk.find_labels()
    local ped = player_ped()
    local mode = Storage.trunk.mode
    if ped == nil or mode == nil then
        return
    end
    local ok, g = call("PLAYER::_REGISTER_INTERACTION_GROUP", "u32,v3,h,v3,i32,i32,i32,i32,i32->i32", Storage.trunk.GROUP,
        0, 0, 0, ped, 0, 0, 0, 1, 0, 0, 0, 0)
    if not ok or type(g) ~= "number" or g == 0 then
        Storage.trunk.fails += 1
        log("trunk: the game made no prompt group (" .. tostring(g) .. ")")
        return
    end
    Storage.trunk.group = g
    local function option(name: string, press: number, label: number)
        local ook, o = call("PLAYER::_ADD_INTERACTION_OPTION", "i32,u32->i32", g, press)
        if ook and type(o) == "number" and o ~= 0 then
            call("PLAYER::_SET_PLAYER_ACTION_PROMPT_LABEL", "i32,u32->", o, label)
            Storage.trunk.opts[name] = o
        end
    end
    if mode == "back" then
        option("back", Storage.trunk.PRESS_B, Storage.trunk.label(Storage.trunk.LABEL_B, Core.tr("back"), Storage.trunk.CLOSE_LABEL))
    else
        local st = Storage.trunk.st
        local label = if mode == "stow"
            then Storage.trunk.label(Storage.trunk.LABEL_X, Storage.trunk.ICON .. Core.tr("bag_put"), Storage.trunk.STOW_LABEL)
            else Storage.trunk.label(Storage.trunk.LABEL_X, Storage.trunk.ICON .. string.format("%s %d/%d", Core.tr("storage"),
                if st then #st.stored else 0, if st then st.spaces else 0), Storage.trunk.STORAGE_LABEL)
        -- which press action shows as X here is not known yet (the trunk's own one does not show on you,
        -- 0.3.53); the candidates each get it, and the log says which was pressed
        for i, act_hash in SETTINGS.trunk_x do
            option("x" .. i, act_hash, label)
        end
    end
    local gok = call("PLAYER::_GRANT_INTERACTION_GROUP", "i32->", g)
    log_once("trunkprompt" .. mode, string.format("trunk: prompts made (%s, granted %s)", mode, tostring(gok)))
end
-- true once per press of an option
function Storage.trunk.pressed(name: string): boolean
    local o = Storage.trunk.opts[name]
    if o == nil then
        return false
    end
    local ok, done = call("PLAYER::_GET_HAS_INTERACTION_BEEN_COMPLETED", "i32->b", o)
    local now = ok and done == true
    local was = Storage.trunk.was[name]
    Storage.trunk.was[name] = now
    return now and not was
end
-- 0.3.59: X pressed (any of the candidates; logged by its action, to keep the one shown as X)
function Storage.trunk.x_pressed(): boolean
    for i, act_hash in SETTINGS.trunk_x do
        if Storage.trunk.pressed("x" .. i) then
            log_once("trunkx" .. i, string.format("trunk: X pressed with the action %08X", act_hash))
            return true
        end
    end
    return false
end
function Storage.trunk.open_storage(t: Core.Trailer)
    app.mode = "list"
    app.trader = false
    app.splash_until = 0
    app.page = nil
    act({ text = "", action = "storage", arg = t.id } :: any)
    log("trunk: the storage list opens")
end
function Storage.trunk.step()
    Storage.relink_step()
    local done_id, said = Storage.anim_step()
    if done_id and said then
        log("storage: " .. Core.tr(said)) -- 0.3.59: no corner notice
        Storage.trunk.next_look = 0
    end
    local ped = player_ped()
    local px, py
    if ped then
        px, py = coords(ped)
    end
    -- the nearest of your trailers whose back you stand at, on foot
    local best, best_h, best_d = nil, nil, Storage.trunk.REACH
    if px and SETTINGS.trailer_storage ~= false and Storage.trunk.fails < 3 then
        local vok, veh = call("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
        if not (vok and valid(veh)) then
            for id, h in live do
                local x, y = Storage.trunk.back_of(h)
                local d = if x then Core.dist2d(px, py :: number, x, y :: number) else math.huge
                if d < best_d then
                    best, best_h, best_d = id, h, d
                end
            end
        end
    end
    if best ~= Storage.trunk.id then
        if Storage.trunk.id and Storage.trunk.open and live[Storage.trunk.id] then
            call("VEHICLE::SET_VEHICLE_DOOR_SHUT", "h,i32,b->", live[Storage.trunk.id], 5, false)
        end
        if app.open and app.storage_id == Storage.trunk.id and app.mode == "list" then
            close_app() -- walked away from the storage
        end
        Storage.trunk.drop()
        Storage.trunk.id, Storage.trunk.open, Storage.trunk.st, Storage.trunk.sig = best, false, nil, ""
        for _, l in { Storage.trunk.LABEL_X, Storage.trunk.LABEL_B } do
            call("VISE::_CLEAR_TEXT_LABEL", "u32->b", l) -- the game's words again on them
        end
        Storage.trunk.reopen = nil
        Storage.trunk.next_look = 0
        return
    end
    if best_h == nil then
        return
    end
    local t = Core.find_trailer(trailers, best)
    if t == nil then
        return
    end
    -- what you can do here, looked at twice a second (the inventory moves take a moment to show)
    if clock >= Storage.trunk.next_look then
        Storage.trunk.next_look = clock + 0.5
        Storage.trunk.st = Storage.state(t)
    end
    local st = Storage.trunk.st
    local list_open = app.open and app.mode == "list" and app.storage_id == best
    local mode = if st == nil then nil
        elseif list_open then "back"
        elseif st and #st.carried > 0 and #st.stored == 0 and st.spaces > 0 then "stow"
        else "storage"
    if app.open and not list_open then
        mode = nil -- another page of the app: no prompt
    end
    if Storage.anim then
        mode = nil -- while the animation plays
    end
    local sig = tostring(mode) .. ":" .. (if st then #st.stored .. "/" .. st.spaces .. ":" .. #st.carried else "-")
    local bx, by = Storage.trunk.back_of(best_h)
    local at = Storage.trunk.at
    local moved = at ~= nil and bx ~= nil and Core.dist2d(bx, by :: number, at.x, at.y) > SETTINGS.trunk_out + 0.6
    local gone = false
    if Storage.trunk.group then
        local ok, ok_valid = call("PLAYER::_IS_INTERACTION_GROUP_VALID", "i32->b", Storage.trunk.group)
        gone = ok and ok_valid ~= true
    end
    if sig ~= Storage.trunk.sig or moved or gone or (mode and Storage.trunk.group == nil and clock % 2 < 0.05) then
        Storage.trunk.sig, Storage.trunk.mode = sig, mode
        if mode then
            Storage.trunk.make(best_h)
        else
            Storage.trunk.drop()
        end
    end
    -- the list again after a move made from it, once the move shows in the inventory (or after 3 s)
    local ro = Storage.trunk.reopen
    if ro and not app.open and Storage.anim == nil then
        if ro.id ~= best then
            Storage.trunk.reopen = nil
        elseif (st and #st.stored ~= ro.stored) or clock > ro.until_ then
            Storage.trunk.reopen = nil
            Storage.trunk.open_storage(t)
            return
        end
    end
    if not app.open and Storage.trunk.open and Storage.anim == nil and Storage.trunk.reopen == nil then
        Storage.trunk.open = false -- the list closed: the door shuts
        call("VEHICLE::SET_VEHICLE_DOOR_SHUT", "h,i32,b->", best_h, 5, false)
    end
    if app.open or mode == nil then
        return
    end
    if Storage.trunk.x_pressed() then
        Storage.trunk.open = true
        call("VEHICLE::SET_VEHICLE_DOOR_OPEN", "h,i32,b,b->", best_h, 5, false, false)
        if mode == "stow" then
            log("storage: " .. Core.tr(Storage.act(t, true)))
            Storage.trunk.next_look = 0
        else
            Storage.trunk.open_storage(t)
        end
    end
end

-- ------------------------------------------------------------------ VISE 0.5.0 (0.4.0)

-- 0.4.3: "Mark on GPS": a GPS route to the trailer in its own slot (VISE::_START_GPS_ROUTE, VISE 0.5.0), following
-- it while it is in the world; a second press sets it again. It ends by itself when you are there.
Five.mark_on_gps = function(t: Core.Trailer): boolean
    local h = live[t.id]
    local ok, r = call("VISE::_START_GPS_ROUTE", "i32,u32,u32,v3,h->i32", SETTINGS.route_slot, SETTINGS.route_color, 0,
        t.x, t.y, t.z, if h and exists(h) then h else Storage.ZERO16)
    if ok and r == 1 then
        Five.gps = t.id
        log("route to #" .. t.id)
        return true
    end
    log("no route to #" .. t.id .. " (" .. tostring(r) .. "; it needs VISE 0.5.0)")
    return false
end

Five.gps_stop = function()
    if Five.gps == nil then
        return
    end
    Five.gps = nil
    call("PATH::_STOP_ROUTE_IN_GPS_SLOT", "i32->", SETTINGS.route_slot)
end

-- Ends the route once you are there (or the trailer is gone).
Five.gps_step = function()
    if Five.gps == nil then
        return
    end
    local t = Core.find_trailer(trailers, Five.gps)
    local px, py = player_xy()
    if t == nil or (px ~= nil and Core.dist2d(px, py :: number, t.x, t.y) < SETTINGS.route_done) then
        Five.gps_stop()
    end
end

-- 0.4.3: how far the trailer stands from you when it is out in the world and nearer than redeliver_distance;
-- nil when it is not out or far enough.
Five.out_and_near = function(t: Core.Trailer): number?
    local h = live[t.id]
    if h == nil or not exists(h) then
        return nil
    end
    local px, py = player_xy()
    local hx, hy = coords(h)
    if px == nil or hx == nil then
        return nil
    end
    local d = Core.dist2d(px, py :: number, hx, hy :: number)
    return if d < SETTINGS.redeliver_distance then d else nil
end

-- The story save's trailers (vise.gameui.save_get): each load of a save brings its own list; the first
-- look after 0.4.0 takes over trailers kept in scripts/.data from before, once.
Five.slot_step = function()
    local gu: any = vise.gameui
    local get = if type(gu) == "table" then gu.save_get else nil
    if type(get) ~= "function" then
        Five.slot = Five.slot or "storage"
        return
    end
    local ok, gen, payload, why = pcall(get, Five.SAVE_NAME)
    if not ok or type(gen) ~= "number" then
        if Five.slot == nil then
            Five.slot = "storage"
            log("story saves not available (" .. tostring(if ok then payload else gen) .. "): trailers kept in scripts/.data")
        end
        return
    end
    if gen == Five.gen then
        return
    end
    Five.slot, Five.gen = "save", gen
    local data
    if payload ~= nil then
        data = Core.load_save(Core.decode_save(payload))
    elseif why == "not_read" then
        log("the story save could not be read: trailers left as they are, not saved until the next load")
        return
    else
        data = Core.load_save(nil)
        local okm, moved = pcall(vise.storage.get, "moved")
        local oko, raw = pcall(vise.storage.get, STORE_KEY)
        local old = Core.load_save(if oko then raw else nil)
        if not (okm and moved == true) and #old.trailers > 0 then
            data = old
            pcall(vise.storage.set, "moved", true)
            pcall(vise.storage.remove, STORE_KEY)
            dirty = true
            log(#old.trailers .. " trailers from scripts/.data moved into this story save")
        end
    end
    if job then
        release_model(job.trailer.hash)
        job = nil
    end
    table.clear(queue)
    for _, t in trailers do
        take_out(t)
    end
    table.clear(retry_at)
    table.clear(trailers)
    for _, t in data.trailers do
        table.insert(trailers, t)
    end
    next_id = data.next_id
    if app.open then
        close_app()
    end
    if payload == nil then
        -- 0.4.5: a save without a trailer part gets one at once, also an empty one: VISE deletes a part that was
        -- asked for and never set when the game saves, and a runner without that call (XGameSave slot 26) ends
        -- the game there, at the first autosave.
        dirty = true
        write_save()
    end
    log(string.format("story save load %d: %d trailers", gen, #trailers))
end

-- The game's own trailer names in its language: tried once per language, again a few times while it has
-- none loaded.
Five.names_step = function(dt: number)
    if not SETTINGS.game_names then
        return
    end
    if Five.names_lang ~= Core.language then
        Five.names_lang, Five.names_tries, Five.names_wait = Core.language, 0, 0
    end
    Five.names_wait -= dt
    if Five.names_tries >= 6 or Five.names_wait > 0 then
        return
    end
    Five.names_tries += 1
    Five.names_wait = 10
    local out = buffer.create(256)
    local found = 0
    for _, e in Core.CATALOG do
        local ok, n = call("VISE::_GET_TEXT_LABEL", "u32,buf,i32->i32", vise.joaat(e.model), out, 256)
        if ok and type(n) == "number" and n > 0 then
            Core.GAME_NAMES[e.model] = buffer.readstring(out, 0, n)
            found += 1
        else
            Core.GAME_NAMES[e.model] = nil
        end
    end
    -- 0.4.4: a name the game gives several trailers says nothing (in German many are just "Anhänger"): those
    -- keep the app's own names
    local seen: { [string]: number } = {}
    for _, name in Core.GAME_NAMES do
        seen[name] = (seen[name] or 0) + 1
    end
    for model, name in Core.GAME_NAMES do
        if seen[name] > 1 then
            Core.GAME_NAMES[model] = nil
            found -= 1
        end
    end
    if found > 0 or next(seen) ~= nil then
        Five.names_tries = 6
    end
    log_once("names" .. Core.language .. found, string.format("the game's own names: %d of %d trailers (%s)", found,
        #Core.CATALOG, Core.language))
end

-- ------------------------------------------------------------------ tick

vise.on_tick(function(dt: number)
    if not Core.is_finite(dt) or dt < 0 then
        return
    end
    clock += dt
    if not vise.native.available() then
        log_once("nonative", "natives are not available; the mod does nothing")
        return
    end

    Five.slot_step()
    Five.paying_step()
    Five.gps_step()
    language_step(dt)
    app_step(dt)
    trader_step(dt)
    Storage.trunk.step()
    Five.names_step(dt)
    step_job(dt)
    escort_step(dt)
    follow_step(dt)
    probe_step()
    InvProbe.watch(dt)
    draw_step(dt)

    world_timer += dt
    if world_timer >= WORLD_STEP then
        world_step(world_timer)
        world_timer = 0
    end
end)

vise.on_unload(function(reason: string)
    if reason ~= "shutdown" then
        for tid in InvProbe.reg do
            InvProbe.unregister(tid)
        end
        courier_unload()
        hold_player(false)
        if app.open and app.mode == "list" then
            ListMenu.close()
        end
        phone_detach()
        prompt_delete()
        for _, b in blips do
            blip_remove(b)
        end
        for _, b in probe_blips do
            blip_remove(b)
        end
        Five.gps_stop()
        if Five.style then
            pcall(vise.gameui.map.style_remove, Five.style)
        end
        if app_id then
            pcall(vise.gameui.phone.app_remove, app_id)
        end
    end
    if dirty then
        write_save()
    end
end)
