-- Offline tests for scripts/lib/vise_trailer_core.luau.
local Core = require("vise_trailer_core")
Core.set_language("de") -- the page texts below are checked in German

local passed, failed = 0, 0
local function check(cond: any, what: string)
    if cond then
        passed += 1
    else
        failed += 1
        print("  FAIL: " .. what)
    end
end
local function near(a: number, b: number, eps: number?): boolean
    return math.abs(a - b) <= (eps or 1e-4)
end

-- catalog
do
    local seen = {}
    for i, e in Core.CATALOG do
        check(Core.normalize_hash(e.hash) == e.hash, "catalog hash normalized: " .. e.model)
        check(not seen[e.hash], "catalog hash unique: " .. e.model)
        seen[e.hash] = true
        check(#e.name > 0 and #e.name <= Core.MAX_NAME_BYTES, "catalog name length: " .. e.model)
        check(e.price > 0, "catalog price: " .. e.model)
    end
    check(#Core.CATALOG <= Core.MAX_ROWS - 1, "catalog fits one list menu with a back row")
    check(Core.catalog_entry("0xc6046e50d9aab079") ~= nil, "catalog lookup is case-insensitive")
    check(Core.catalog_entry("0x1") == nil, "unknown hash")
end

-- hashes and text
do
    check(Core.normalize_hash("0xabc") == "0x0000000000000ABC", "hash padded")
    check(Core.normalize_hash("0x0") == nil, "zero hash refused")
    check(Core.normalize_hash("abc") == nil, "hash without 0x refused")
    check(Core.normalize_hash("0x" .. string.rep("F", 17)) == nil, "hash too long refused")
    check(Core.normalize_hash(12) == nil, "number refused")
    check(Core.format_price(0) == "$0", "price 0")
    check(Core.format_price(999) == "$999", "price 999")
    check(Core.format_price(1500) == "$1.500", "price 1500")
    check(Core.format_price(1234567) == "$1.234.567", "price millions")
    check(Core.format_distance(86.6) == "87 m", "distance m")
    check(Core.format_distance(1530) == "1,5 km", "distance km")
    check(Core.format_distance(0 / 0) == "?", "distance nan")
    check(Core.utf8_cut("Anhänger", 4) == "Anh", "utf8 cut inside a two-byte char")
    check(Core.utf8_cut("Anhänger", 5) == "Anhä", "utf8 cut right after a two-byte char")
    check(Core.clean_text("  a\nb  ", 10) == "a b", "clean text")
    check(Core.clean_text("   ", 10) == nil, "blank text refused")
end

-- save: load, check, round trip
do
    local empty = Core.load_save(nil)
    check(#empty.trailers == 0 and empty.next_id == 1, "no save")

    local raw = {
        next_id = 3,
        trailers = {
            { id = 1, hash = "0xc6046e50d9aab079", x = 10, y = 20, z = 3, heading = 1.5 },
            { id = 2, hash = "0x8AB3B730A31FA764", name = "Mein Koffer", x = 1, y = 2, z = 3 },
            { id = 2, hash = "0x8AB3B730A31FA764", x = 1, y = 2, z = 3 }, -- duplicate id
            { id = 4, hash = "nope", x = 1, y = 2, z = 3 }, -- bad hash
            { id = 5, hash = "0x8AB3B730A31FA764", x = 0 / 0, y = 2, z = 3 }, -- nan
            { id = 0, hash = "0x8AB3B730A31FA764", x = 1, y = 2, z = 3 }, -- id 0
            "junk",
        },
    }
    local s = Core.load_save(raw)
    check(#s.trailers == 2, "two good trailers kept")
    check(s.dropped == 5, "five bad entries dropped")
    check(s.trailers[1].name == "Bootsanhänger", "name from catalog")
    check(s.trailers[1].hash == "0xC6046E50D9AAB079", "hash normalized on load")
    check(s.trailers[2].name == "Mein Koffer", "own name kept")
    check(s.trailers[2].heading == 0, "missing heading is 0")
    check(s.next_id == 3, "next id kept")

    local s2 = Core.load_save({ next_id = 1, trailers = { { id = 7, hash = "0x1", x = 1, y = 1, z = 1 } } })
    check(s2.next_id == 8, "next id above the highest id")

    local many = {}
    for i = 1, Core.MAX_OWNED + 3 do
        table.insert(many, { id = i, hash = "0x1", x = 1, y = 1, z = 1 })
    end
    check(#Core.load_save({ trailers = many }).trailers == Core.MAX_OWNED, "never more than MAX_OWNED")

    local out = Core.make_save(s.trailers, s.next_id)
    check(out.version == Core.SAVE_VERSION, "save version")
    local back = Core.load_save(out)
    check(#back.trailers == 2 and back.next_id == 3 and back.dropped == 0, "round trip")
    check(back.trailers[1].x == 10 and back.trailers[1].heading == 1.5, "round trip values")

    local fine = Core.make_save({ { id = 1, hash = "0x1", name = "x", x = 1.23456, y = -2.0049, z = 3, heading = 0.12345 } }, 2)
    check(near(fine.trailers[1].x, 1.23) and near(fine.trailers[1].y, -2.0) and near(fine.trailers[1].heading, 0.123),
        "positions rounded")
end

-- add, remove, update
do
    local list = {}
    local entry = Core.CATALOG[1]
    local t, nid = Core.add_trailer(list, 5, entry, 1, 2, 3, 0.5)
    check(t ~= nil and t.id == 5 and nid == 6 and #list == 1, "add")
    for i = 2, Core.MAX_OWNED do
        Core.add_trailer(list, 5 + i, entry, 0, 0, 0, 0)
    end
    local none, why = Core.add_trailer(list, 99, entry, 0, 0, 0, 0)
    check(none == nil and why == "full", "add refused when full")
    check(Core.remove_trailer(list, 5) and #list == Core.MAX_OWNED - 1, "remove")
    check(not Core.remove_trailer(list, 5), "remove twice")

    local tr = { id = 1, hash = "0x1", name = "x", x = 0, y = 0, z = 0, heading = 0 }
    check(not Core.update_position(tr, 0.5, 0, 0, 0, 1.0), "small move ignored")
    check(Core.update_position(tr, 5, 0, 1, 0, 1.0) and tr.x == 5, "move stored")
    check(Core.update_position(tr, 5, 0, 1, 1.0, 1.0) and tr.heading == 1.0, "turn stored")
    check(not Core.update_position(tr, 0, 0, 0, 0, 1.0), "origin ignored (gone entity)")
    check(not Core.update_position(tr, 0 / 0, 1, 1, 0, 1.0), "nan ignored")
end

-- deliveries
do
    local S = { side = 6, ahead = 3, behind = 14, lift = 0.5 }
    -- facing north (+y): right is +x
    local x, y, z, h = Core.delivery_spot(100, 200, 10, 0, 1, false, S)
    check(near(x, 106) and near(y, 203) and near(z, 10.5) and near(h, 0), "on foot, facing north")
    -- facing east (+x): heading -pi/2 in the game's convention, behind is -x
    x, y, z, h = Core.delivery_spot(100, 200, 10, 1, 0, true, S)
    check(near(x, 86) and near(y, 200) and near(h, -math.pi / 2), "in vehicle, facing east")
    -- unnormalized forward vector is normalized
    x, y = Core.delivery_spot(0, 0, 0, 0, 10, true, S)
    check(near(x, 0) and near(y, -14), "forward normalized")
    -- zero forward falls back to north
    x, y = Core.delivery_spot(0, 0, 0, 0, 0, false, S)
    check(near(x, 6) and near(y, 3), "zero forward")
    check(near(Core.heading_from_forward(-1, 0), math.pi / 2), "heading west")
end

-- world planning
do
    local list = {
        { id = 1, hash = "0x1", name = "a", x = 0, y = 100, z = 0, heading = 0 },
        { id = 2, hash = "0x1", name = "b", x = 0, y = 50, z = 0, heading = 0 },
        { id = 3, hash = "0x1", name = "c", x = 0, y = 1000, z = 0, heading = 0 },
        { id = 4, hash = "0x1", name = "d", x = 0, y = 400, z = 0, heading = 0 },
    }
    local spawn, unload = Core.plan_world(list, {}, 0, 0, 200, 350)
    check(spawn ~= nil and spawn.id == 2, "nearest first")
    check(#unload == 0, "nothing to unload")
    spawn, unload = Core.plan_world(list, { [2] = true, [4] = true }, 0, 0, 200, 350)
    check(spawn ~= nil and spawn.id == 1, "next nearest")
    check(#unload == 1 and unload[1].id == 4, "far live one unloaded")
    spawn = Core.plan_world(list, {}, 0, 5000, 200, 350)
    check(spawn == nil, "nothing near")
    -- hysteresis: between load and unload radius nothing happens either way
    spawn, unload = Core.plan_world({ list[4] }, { [4] = true }, 0, 100, 200, 350)
    check(spawn == nil and #unload == 0, "between the radii it stays")
end

-- finding the new vehicle
do
    local cands = {
        { handle = "A", hash = "0x1", x = 0, y = 0, z = 0 }, -- was there before
        { handle = "B", hash = "0x2", x = 1, y = 0, z = 0 }, -- other model
        { handle = "C", hash = "0x1", x = 3, y = 0, z = 0 },
        { handle = "D", hash = "0x1", x = 1, y = 0, z = 0 }, -- ours already
        { handle = "E", hash = "0x1", x = 30, y = 0, z = 0 }, -- too far
    }
    check(Core.pick_new_vehicle(cands, "0x1", { A = true }, { D = true }, 0, 0, 0, 12) == "C", "new vehicle picked")
    check(Core.pick_new_vehicle(cands, "0x3", {}, {}, 0, 0, 0, 12) == nil, "no vehicle of the model")
    check(Core.pick_new_vehicle(cands, "0X0000000000000001", { A = true, C = true }, { D = true }, 0, 0, 0, 12) == nil,
        "nothing new near")
end

-- menus
do
    local m = Core.main_rows(3)
    check(#m == 3 and m[1].action == "shop" and m[2].text == "Meine Trailer" and m[2].detail == "3" and m[3].action == "close", "main rows")
    check(Core.row_texts(m)[2] == "Meine Trailer (3)", "main row count in the list menu")
    local s = Core.shop_rows(Core.CATALOG, true)
    check(#s == #Core.CATALOG + 1 and s[#s].action == "main", "shop rows end with back")
    check(s[1].text == Core.CATALOG[1].name and s[1].detail == Core.format_price(Core.CATALOG[1].price), "shop row with price")
    check(Core.row_texts(s)[1] == Core.CATALOG[1].name .. "  " .. Core.format_price(Core.CATALOG[1].price), "shop price in the list menu")
    check(s[3].action == "buy" and s[3].arg == 3, "shop row action")
    local np = Core.shop_rows(Core.CATALOG, false)[1]
    check(np.text == Core.CATALOG[1].name and np.detail == nil and Core.row_texts({ np })[1] == np.text, "shop row without price")
    local big = table.clone(Core.CATALOG)
    for i = 1, 5 do
        table.insert(big, Core.CATALOG[1])
    end
    check(#Core.shop_rows(big, true) == Core.MAX_ROWS, "shop rows capped")

    local list = {
        { id = 1, hash = "0x1", name = "Fern", x = 0, y = 900, z = 0, heading = 0 },
        { id = 2, hash = "0x1", name = "Nah", x = 0, y = 10, z = 0, heading = 0 },
    }
    local o = Core.owned_rows(list, 0, 0)
    check(#o == 3 and o[1].text == "Nah #2" and o[1].arg == 2 and o[2].text == "Fern #1", "owned rows nearest first")
    check(o[1].detail == "10 m" and o[2].detail == "900 m" and Core.row_texts(o)[1] == "Nah #2", "owned rows: distance in the app, not in the list menu")
    check(list[1].id == 1, "owned rows leave the list's order alone")
    local tr = Core.trailer_rows(list[1])
    check(tr[1].action == "deliver" and tr[2].action == "route" and tr[2].text == "Auf GPS markieren" and tr[3].action == "sell_ask"
        and tr[4].action == "owned", "trailer rows (0.4.3: \"Auf GPS markieren\", one press)")
    local trn = Core.trailer_rows(list[1], true)
    check(#trn == 5 and trn[4].action == "storage" and trn[4].arg == 1 and trn[4].text == "Lager" and trn[5].action == "owned",
        "0.3.49: at the trailer its storage comes after Verkaufen")
    local st = Core.storage_rows(1, { 90, 0 }, 4, 1)
    check(#st == 4 and st[1].text == "Tasche nehmen (" .. Core.format_price(90) .. ")" and st[1].action == "bag_take"
        and st[1].arg == 1 and st[2].arg == 2 and st[3].action == "bag_put" and st[3].text == "Tasche lagern"
        and st[4].action == "pick" and st[4].arg == 1,
        "storage rows: each bag with its worth, then stow yours, then back to the trailer")
    check(#Core.storage_rows(1, {}, 4, 0) == 1, "storage rows: nothing carried, nothing stored: only back")
    local fr = Core.storage_rows(1, { 90 }, 4, 1, true)
    check(fr[1].list == Core.BAG_ICON .. "Tasche nehmen ($90)" and fr[2].list == Core.BAG_ICON .. "Tasche lagern",
        "0.3.62: the bag icon in front of the take and stow rows")
    check(#fr == 2 and fr[1].action == "bag_take" and fr[2].action == "bag_put",
        "0.3.59: at the trailer no back or close row (B closes it)")
    local fe = Core.storage_rows(1, {}, 4, 0, true)
    check(#fe == 1 and fe[1].text == "Das Lager ist leer" and fe[1].action == "close", "0.3.59: an empty list there says so")
    check(#Core.storage_rows(1, { 1, 1 }, 2, 2) == 3, "storage rows: full: no row to store")
    check(Core.GOODS_PRICE[0x2344AD8C] == 150, "0.3.61: goods prices from the game (shop 0x79DA8F4D)")
    local sp = Core.storage_page(list[1], { 5 }, 4, 0)
    check(sp.subtitle == "1 von 4 Taschenplätzen belegt" and sp.back and sp.back.action == "pick", "storage page")
    local sr = Core.sell_rows(list[1])
    check(sr[1].action == "pick" and sr[2].action == "sell" and sr[2].arg == 1, "sell asks first, no is the default")
    local texts = Core.row_texts(m)
    check(#texts == 3 and texts[1] == "Trailer kaufen", "row texts")

    -- pages
    local mp = Core.main_page(2)
    check(mp.title == "Trailer Hoes" and mp.back == nil and #mp.rows == 3, "main page closes on B")
    local sp = Core.shop_page(Core.CATALOG, true, 4)
    check(sp.back and sp.back.action == "main" and string.find(sp.subtitle, "4/10", 1, true) ~= nil, "shop page")
    local op = Core.owned_page(list, 0, 0)
    check(op.back and op.back.action == "main" and op.rows[1].arg == 2, "owned page")
    local tp = Core.trailer_page(list[1], 0, 0)
    check(tp.title == "Fern #1" and tp.subtitle == "900 m entfernt" and tp.back and tp.back.action == "owned", "trailer page")
    local sl = Core.sell_page(list[1])
    check(sl.back and sl.back.action == "pick" and sl.back.arg == 1 and sl.rows[1].action == "pick", "B on the sell page keeps it")

    -- selection and scrolling
    check(Core.move_selection(3, 1, -1) == 3 and Core.move_selection(3, 3, 1) == 1 and Core.move_selection(3, 2, 1) == 3, "selection wraps")
    check(Core.move_selection(0, 1, 1) == 1, "selection in an empty list")
    check(Core.scroll_for(1, 0, 5, 12) == 0 and Core.scroll_for(7, 0, 5, 12) == 2 and Core.scroll_for(3, 4, 5, 12) == 2, "scroll keeps the row in view")
    check(Core.scroll_for(12, 0, 5, 12) == 7 and Core.scroll_for(2, 9, 20, 3) == 0, "scroll stays in range")
    for _, r in s do
        check(#r.text <= 255 and not string.find(r.text, "%c"), "row words are valid label words")
    end
end

-- finding a new vehicle when the old one of the same model has a new handle
do
    local M = "0x7D26ACDBD3BCB481"
    local old = { handle = "OLD", hash = M, x = 0, y = 0, z = 0 }
    local old_again = { handle = "OLD2", hash = M, x = 0.2, y = 0, z = 0 }
    local new = { handle = "NEW", hash = M, x = 2, y = 0, z = 0 }
    check(Core.pick_new_vehicle({ old_again, new }, M, { OLD = true }, {}, 0, 0, 0, 4, { old }) == "NEW",
        "a same-model vehicle where an old one stood is not the new one")
    check(Core.pick_new_vehicle({ old_again }, M, { OLD = true }, {}, 0, 0, 0, 4, { old }) == nil,
        "only the old one there: nothing new")
    check(Core.pick_new_vehicle({ new }, M, {}, {}, 0, 0, 0, 1, nil) == nil, "farther than allowed: nothing")
    local n = Core.nearest_of_model({ new, old_again, { handle = "X", hash = "0x1", x = 0, y = 0, z = 0 } }, M,
        {}, 0, 0, 0, 5)
    check(n ~= nil and n.handle == "OLD2", "nearest of the model")
    check(Core.nearest_of_model({ new }, M, { NEW = true }, 0, 0, 0, 5) == nil, "a taken one is not offered")
    check(Core.nearest_of_model({ new }, M, {}, 0, 0, 0, 1) == nil, "outside the radius: none")
    local m = Core.merge_candidates({ { old, new }, { new, old_again } })
    check(#m == 2, "merged without doubles (OLD2 stands within 0.3 m of OLD: the same vehicle)")
end

-- the phone display's corners
do
    local q = { 10, 20, 110, 25, 105, 225, 5, 220 }
    local x, y, w, h = Core.quad_box(q)
    check(x == 5 and y == 20 and w == 105 and h == 205, "box around the corners")
    local px, py = Core.quad_point(q, 0, 0)
    check(px == 10 and py == 20, "corner point")
    px, py = Core.quad_point(q, 1, 1)
    check(px == 105 and py == 225, "opposite corner")
end

-- places to try for a delivery
do
    local S = { side = 6, ahead = 3, behind = 14, lift = 0.5 }
    local foot = Core.delivery_candidates(0, 0, 0, 1, false, S)
    check(#foot == 2 + 32 and math.abs(foot[1].x - 6) < 1e-6 and math.abs(foot[1].y - 3) < 1e-6, "on foot: right of you first")
    check(math.abs(foot[2].x + 6) < 1e-6, "then left of you")
    local car = Core.delivery_candidates(0, 0, 0, 1, true, S)
    check(math.abs(car[1].x) < 1e-6 and math.abs(car[1].y + 14) < 1e-6, "in a vehicle: behind it first")
    local roads = { { x = 0, y = 30, heading = 0, kind = "road" }, { x = 6, y = 30, heading = 0, kind = "kerb" },
        { x = 3, y = 4, heading = 0, kind = "kerb" } }
    local far = Core.far_candidates(0, 0, 0, 1, roads, { 18, 50 }, function()
        return 0.5
    end)
    local kerb_at, open_at = 0, 0
    for i, s in far do
        if s.kind == "kerb" then kerb_at = i elseif s.kind == "open" and open_at == 0 then open_at = i end
    end
    check(open_at == 1 and kerb_at > 1 and kerb_at < #far and far[#far].kind == "road", "far: the side of a road and open ground mixed, a lane last")
    local inside = true
    for _, s in far do
        local d = math.sqrt(s.x * s.x + s.y * s.y)
        inside = inside and d >= 18 and d <= 50
    end
    check(inside and #far == 2 + 24, "far: all 18-50 m off, the near kerb left out, 24 open places")
    -- car parks (0.3.33): a row of three cars side by side, 3 m apart, 30 m north, facing north
    local cars = { { x = -3, y = 30, heading = 0 }, { x = 0, y = 30, heading = 0 }, { x = 3, y = 30, heading = 0 } }
    local park = Core.parking_candidates(cars, 0, 0, 6, 50)
    local on_car, beside, all_north = false, 0, true
    for _, s in park do
        for _, c in cars do
            on_car = on_car or (s.x - c.x) ^ 2 + (s.y - c.y) ^ 2 < 2.4 * 2.4
        end
        if math.abs(s.y - 30) < 1e-6 and (math.abs(s.x - 6) < 1e-6 or math.abs(s.x + 6) < 1e-6) then
            beside += 1
        end
        all_north = all_north and s.heading == 0 and s.kind == "park"
    end
    check(#park > 0 and not on_car and beside == 2 and all_north, "car park: the free stalls at both ends of the row, none on a car")
    local uniq = true
    for i = 1, #park do
        for j = i + 1, #park do
            uniq = uniq and (park[i].x - park[j].x) ^ 2 + (park[i].y - park[j].y) ^ 2 >= 1.5 * 1.5
        end
    end
    check(uniq, "car park: each place once")
    check(#Core.parking_candidates(cars, 0, 0, 40, 50) == 0, "car park: none out of range")
    check(#Core.parking_candidates({}, 0, 0, 6, 50) == 0, "car park: no cars, no places")
    -- 0.3.44: no car park in a driveway
    check(#Core.parking_candidates({ { x = 0, y = 30, heading = 0 } }, 0, 0, 6, 50) == 0,
        "car park: one parked car (a driveway) gives no places")
    check(#Core.parking_candidates({ { x = 0, y = 30, heading = 0 }, { x = 3, y = 30, heading = 0 } }, 0, 0, 6, 50) == 0,
        "car park: two cars side by side (a double driveway) give no places")
    local kerb = { { x = 0, y = 20, heading = 0, near_road = true }, { x = 0, y = 26, heading = 0, near_road = true } }
    local kp = Core.parking_candidates(kerb, 0, 0, 6, 50)
    local along_only = #kp > 0
    for _, s in kp do
        along_only = along_only and math.abs(s.x) < 1e-6
    end
    check(along_only, "car park: two cars along a road give places before and behind them only")
    kerb[1].near_road, kerb[2].near_road = false, false
    check(#Core.parking_candidates(kerb, 0, 0, 6, 50) == 0, "car park: two cars one behind the other, no road beside (a long driveway): none")
    local turned = { { x = -3, y = 30, heading = math.pi }, { x = 0, y = 30, heading = 0 }, { x = 3, y = 30, heading = 0 } }
    check(#Core.parking_candidates(turned, 0, 0, 6, 50) > 0, "car park: a row counts with cars parked either way round")
    local q = Core.footprint(0, 0, 0, 3, 1)
    check(math.abs(q[1] - 1) < 1e-6 and math.abs(q[2] - 3) < 1e-6 and math.abs(q[5] + 1) < 1e-6 and math.abs(q[6] + 3) < 1e-6,
        "footprint corners facing north")
    check(Core.marker_alpha(2, 3, 7, 40, 60) == 0 and Core.marker_alpha(20, 3, 7, 40, 60) == 1
        and math.abs(Core.marker_alpha(50, 3, 7, 40, 60) - 0.5) < 1e-6 and Core.marker_alpha(61, 3, 7, 40, 60) == 0,
        "marker fades in near, out far")
end

-- languages
do
    check(Core.language_from_game(0) == "en" and Core.language_from_game(2) == "de" and Core.language_from_game(6) == "pl"
        and Core.language_from_game(7) == "en" and Core.language_from_game(nil) == "en", "game language numbers")
    check(Core.joaat("BLIP_TRAILER") == 0xFAC2CFFA and Core.joaat("en") == 140877528, "joaat as the game's")
    check(Core.language_from_game(140877528) == "en" and Core.language_from_game(0x64CB58DA) == "de"
        and Core.language_from_game(0x2FCD635A - 4294967296) == "de", "language codes as hashes (also as negative i32)")
    check(Core.set_language("xx") == "en", "unknown language: English")
    local p = Core.main_page(2)
    check(p.title == "Trailer Hoes" and p.rows[1].text == "Buy a trailer" and p.rows[2].list == "My trailers (2)"
        and p.rows[1].detail == "11 models", "main page in English")
    check(Core.format_price(3500) == "$3,500" and Core.format_distance(1530) == "1.5 km", "English numbers")
    local shop = Core.shop_page(Core.CATALOG, true, 0)
    check(shop.rows[3].text == "Boat Trailer" and shop.rows[#shop.rows].text == "Back", "catalog names in English")
    local t = { id = 4, hash = "0xC6046E50D9AAB079", name = "Bootsanhänger", x = 0, y = 0, z = 0, heading = 0 }
    check(Core.sell_page(t).subtitle == "Boat Trailer #4 will be gone.", "a saved German name shows in English")
    Core.set_language("fr")
    check(Core.format_price(12000) == "$12 000" and Core.format_distance(1530) == "1,5 km"
        and Core.trailer_page(t, 0, 0).rows[1].text == "Me la livrer", "French")
    for code, l in Core.LANGS do
        for key in Core.LANGS.en.s do
            check(l.s[key] ~= nil, code .. " has " .. key)
        end
        check(#Core.CATALOG == 11 and l.names[Core.CATALOG[11].model] ~= nil, code .. " names every model")
    end
    Core.set_language("de")
end


-- the delivery by pickup: where it stops, which way a road node faces
do
    local x, y = Core.pull_point(10, 20, 0, 3, 2)
    check(math.abs(x - 10) < 1e-6 and math.abs(y - 25.6) < 1e-6, "pull point ahead along heading 0 (north)")
    x, y = Core.pull_point(10, 20, math.pi / 2, 3, 2)
    check(math.abs(x - 4.4) < 1e-6 and math.abs(y - 20) < 1e-6, "pull point ahead along heading pi/2 (west)")
    check(Core.facing(0, 0, 0, 0, 50) == 0, "a node facing the point keeps its heading")
    check(math.abs(Core.facing(0, 0, 0, 0, -50) - math.pi) < 1e-6, "a node facing away is turned round")
    check(math.abs(Core.facing(2.5, 0, 0, math.sin(2.5) * 50, -math.cos(2.5) * 50) - (2.5 - math.pi)) < 1e-6,
        "turned round stays within -pi..pi")
end
-- selling pays back 80 % (0.3.38)
do
    local small = { id = 1, hash = Core.CATALOG[1].hash, name = "x", x = 0, y = 0, z = 0, heading = 0 }
    check(Core.sell_price(small) == math.floor(Core.CATALOG[1].price * 0.8), "sell price: 80 % of the catalog price")
    check(Core.sell_price({ id = 2, hash = "0x1", name = "x", x = 0, y = 0, z = 0, heading = 0 }) == 0, "sell price: unknown model pays nothing")
    Core.set_language("de")
    local rows = Core.sell_rows(small, 1200)
    check(rows[2].text == "Ja, für $1.200 verkaufen" and rows[2].action == "sell", "the yes row says what selling pays back")
    check(string.find(Core.sell_rows(small, 0)[2].text, "verkaufen", 1, true) ~= nil, "nothing back: the old yes row")
end

-- 0.4.0: the trailers in the player's story save, as one line
do
    local list = {
        { id = 3, hash = Core.CATALOG[1].hash, name = "x", x = -447.541, y = 1217.456, z = 2.66, heading = 2.897 },
        { id = 7, hash = Core.CATALOG[2].hash, name = "y", x = 10, y = -20.5, z = 0, heading = 0 },
    }
    local s = Core.encode_save(list, 9)
    check(string.sub(s, 1, 5) == "T1;9;" and #s < 200, "story save: one short line (" .. #s .. " bytes)")
    local back = Core.load_save(Core.decode_save(s))
    check(#back.trailers == 2 and back.next_id == 9 and back.trailers[1].id == 3 and back.trailers[2].id == 7,
        "story save: the list comes back")
    check(math.abs(back.trailers[1].x - -447.54) < 0.001 and back.trailers[1].hash == Core.CATALOG[1].hash
        and back.trailers[1].name == Core.CATALOG[1].name, "story save: positions to the centimetre, names from the catalog")
    local ten = {}
    for i = 1, Core.MAX_OWNED do
        table.insert(ten, { id = 1000 + i, hash = Core.CATALOG[11].hash, name = "z", x = -12345.67, y = -12345.67, z = -123.45, heading = -3.141 })
    end
    check(#Core.encode_save(ten, 99999) < 4096, "story save: a full list fits into 4096 bytes")
    check(Core.decode_save("nonsense") == nil and Core.decode_save(nil) == nil and #Core.load_save(Core.decode_save("T1;5;")).trailers == 0,
        "story save: anything else is no list")
    check(Core.load_save(Core.decode_save("T1;5;1,0x1,a,b,c,d")).dropped == 1, "story save: a broken entry is dropped")
    Core.GAME_NAMES.trailersmall = "Utility Trailer"
    check(Core.model_name("trailersmall") == "Utility Trailer", "the game's own name comes first")
    Core.GAME_NAMES.trailersmall = nil
end

print(string.format("core: %d passed, %d failed", passed, failed))
if failed > 0 then
    error("core tests failed")
end
