// vise-trailer-cash: takes the price of a bought trailer from the player's wallet.
//
// The title keeps cash as the inventory item CURRENCY_CASH in the pathset PATHSET_PLAYER_CURRENCY,
// and no native lowers it from a script. This plugin finds that item with the game's own
// inventory functions and writes the new amount, as vise-menu's "Set Cash" does (the lookup
// below is taken from vise-menu's scarlett_runtime.cpp, MIT licence, (c) 2026 letilav0). The
// game's cash counter at the top right follows the wallet by itself.
//
// The Luau app asks by writing { id, amount } under the key "pay" in its own store,
// scripts/.data/vise_trailer.json. This plugin looks at that file four times a second, charges
// each id once, and only when the store was written in the last 15 s (by its file time). The app checks the wallet itself
// afterwards; the plugin writes nothing back.
//
// Only for title 1.0.2.1 (game_scarlett_master.exe): the addresses are checked against the
// image size and time stamp, on any other build nothing is charged.

#include "cash_table.hpp"
#include "ped_cash.hpp"
#include "request.hpp"

#include <vise.hpp>

#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>

#include <algorithm>
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <limits>
#include <string>

namespace {

constexpr const char* kPluginName = "vise-trailer-cash";
constexpr const char* kPluginVersion = "0.3.6";

// --------------------------------------------------------------------------- the game (1.0.2.1)

constexpr DWORD kImageSize = 0x0B06D000u;
constexpr DWORD kTimestamp = 0x6AF783D4u;
constexpr uintptr_t kRvaLocalPlayerInventory = 0x02EDE700u;
constexpr uintptr_t kRvaItemDefLookup = 0x03338D40u;
constexpr uintptr_t kRvaInventoryForEach = 0x02EB7360u;
constexpr uintptr_t kRvaInventoryFindFirst = 0x02EB7310u;
// the path of _INVENTORY_GET_ITEM_QUANTITY_IN_PATHSET (handler 0x3E8A700 -> 0x3EA7A00): the manager
// global, its lookup by inventory id, and the quantity function (inventory, item, pathset def)
constexpr uintptr_t kRvaInventoryManager = 0x0A922BD8u;
constexpr uintptr_t kRvaInventoryById = 0x00B44D50u;
constexpr uintptr_t kRvaQuantityInPathset = 0x0149E500u;
// how the game itself runs FindFirst (0x140C16551): ForEach over the ITEM's definition (lookup by item
// hash, 0x3339ED0(hash, 0)), with the manager 0x8D04C0 in the function object. 0.1.2 passed the
// pathset's definition: ForEach then hands other entries, and FindFirst faulted.
constexpr uintptr_t kRvaItemDefByHash = 0x03339ED0u;
constexpr uintptr_t kRvaFindFirstManager = 0x008D04C0u;
constexpr uint32_t kCurrencyCash = 0x7C407083u;  // joaat("CURRENCY_CASH")
constexpr uint32_t kPathsetWallet = 0x96F2DE61u; // joaat("PATHSET_PLAYER_CURRENCY")
constexpr int64_t kMaxCash = 999999999LL;

constexpr uintptr_t kMaxUser = 0x00007FFFFFFEFFFFull;
constexpr DWORD kReadMask = PAGE_READONLY | PAGE_READWRITE | PAGE_WRITECOPY | PAGE_EXECUTE_READ |
                            PAGE_EXECUTE_READWRITE | PAGE_EXECUTE_WRITECOPY;
constexpr DWORD kWriteMask = PAGE_READWRITE | PAGE_WRITECOPY | PAGE_EXECUTE_READWRITE | PAGE_EXECUTE_WRITECOPY;
constexpr DWORD kExecMask = PAGE_EXECUTE | PAGE_EXECUTE_READ | PAGE_EXECUTE_READWRITE | PAGE_EXECUTE_WRITECOPY;

bool region_ok(uintptr_t addr, std::size_t bytes, DWORD mask) noexcept
{
    if (addr < 0x10000u || addr > kMaxUser || bytes == 0 || addr + bytes > kMaxUser + 1)
        return false;
    MEMORY_BASIC_INFORMATION mbi{};
    if (!::VirtualQuery(reinterpret_cast<const void*>(addr), &mbi, sizeof(mbi)))
        return false;
    if (mbi.State != MEM_COMMIT || (mbi.Protect & (PAGE_GUARD | PAGE_NOACCESS)) != 0 || (mbi.Protect & mask) == 0)
        return false;
    return addr + bytes <= reinterpret_cast<uintptr_t>(mbi.BaseAddress) + mbi.RegionSize;
}

bool read_bytes(uintptr_t addr, void* dst, std::size_t len) noexcept
{
    if (!region_ok(addr, len, kReadMask))
        return false;
    __try {
        std::memcpy(dst, reinterpret_cast<const void*>(addr), len);
        return true;
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        return false;
    }
}

bool write_bytes(uintptr_t addr, const void* src, std::size_t len) noexcept
{
    if (!region_ok(addr, len, kWriteMask))
        return false;
    __try {
        std::memcpy(reinterpret_cast<void*>(addr), src, len);
        return true;
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        return false;
    }
}

bool is_build(uintptr_t base) noexcept
{
    IMAGE_DOS_HEADER dos{};
    if (!read_bytes(base, &dos, sizeof(dos)) || dos.e_magic != IMAGE_DOS_SIGNATURE || dos.e_lfanew < 0 ||
        dos.e_lfanew > 0x1000)
        return false;
    IMAGE_NT_HEADERS64 nt{};
    if (!read_bytes(base + static_cast<uintptr_t>(dos.e_lfanew), &nt, sizeof(nt)))
        return false;
    return nt.Signature == IMAGE_NT_SIGNATURE && nt.OptionalHeader.Magic == IMAGE_NT_OPTIONAL_HDR64_MAGIC &&
           nt.OptionalHeader.SizeOfImage == kImageSize && nt.FileHeader.TimeDateStamp == kTimestamp;
}

// The game's image: found once by walking the address space (the runner may not load it as
// the process's main module).
uintptr_t game_base() noexcept
{
    static uintptr_t cached = 0;
    if (cached != 0 && is_build(cached))
        return cached;
    cached = 0;
    uintptr_t cursor = 0x10000u;
    MEMORY_BASIC_INFORMATION mbi{};
    while (::VirtualQuery(reinterpret_cast<const void*>(cursor), &mbi, sizeof(mbi)) != 0) {
        const auto base = reinterpret_cast<uintptr_t>(mbi.BaseAddress);
        const auto next = base + mbi.RegionSize;
        if (mbi.State == MEM_COMMIT && mbi.AllocationBase == mbi.BaseAddress &&
            (mbi.Protect & (PAGE_GUARD | PAGE_NOACCESS)) == 0 && mbi.RegionSize >= sizeof(IMAGE_DOS_HEADER) &&
            is_build(base)) {
            cached = base;
            return base;
        }
        if (next <= cursor)
            break;
        cursor = next;
    }
    return 0;
}

bool is_code(uintptr_t base, uintptr_t rva) noexcept
{
    if (rva >= kImageSize)
        return false;
    MEMORY_BASIC_INFORMATION mbi{};
    if (!::VirtualQuery(reinterpret_cast<const void*>(base + rva), &mbi, sizeof(mbi)))
        return false;
    return mbi.State == MEM_COMMIT && (mbi.Protect & (PAGE_GUARD | PAGE_NOACCESS)) == 0 && (mbi.Protect & kExecMask) != 0;
}

// The game's inline function object (as in its own 0x00B1EF00): captured data in a buffer, the
// call at +0x50, manager +0x58, destroy +0x60. InventoryForEach calls [ctx+0x50] with
// rcx = (ctx + 0x0F) & ~0x0F, rdx = the entry, r8d = its key, and goes on while it returns true.
// That rounds ctx UP to 16: for a 16-aligned ctx the data is at ctx + 0x00, as vise-menu has it
// and as the game's own 0x14149E500 does. (0.1.1-0.1.4 put it at +0x10, which made every
// search miss or fault.) Since 0.1.4 the callback is our
// own, doing what the game's own cash callback 0x143EA76E0 does: the item from the entry by the
// game's lookup 0x142EB6CA0(entry+8, word entry+0x10, item hash); it also counts what it saw.
constexpr uintptr_t kRvaItemFromEntry = 0x02EB6CA0u;

// What the callback saw in the game (0.1.7), for the log when nothing is found.
struct Diag {
    uint32_t groups = 0;
    uintptr_t table = 0;
    int game_has = -1;       // the game's own 0x142EB6DD0: a record with this id and key?
    int64_t game_qty = -1;   // the game's own 0x142EB6EB0: its quantity
    int slot = 0;            // the cash item in the table
    uint16_t records = 0;
    uint32_t keys[3] = {};
    int64_t qty[3] = {};
    int id_same[3] = {};
    uint32_t id_head = 0;    // the entry's id, first 4 bytes
    int sole = 0;            // taken as the only fitting record
    // the game's fallback when an inventory has no record (0x142EB6C43): the item's value list
    // from the table at [0x14ABB75A0] (0x140B1ED80), pairs { value, key }
    int def_found = -1;
    uint16_t def_count = 0;
    uint32_t def_keys[4] = {};
    int64_t def_vals[4] = {};
};
Diag g_diag;

constexpr uintptr_t kRvaRecordExists = 0x02EB6DD0u;
constexpr uintptr_t kRvaItemValuesTable = 0x0ABB75A0u;
constexpr uintptr_t kRvaItemValues = 0x00B1ED80u;
constexpr uintptr_t kRvaRecordQuantity = 0x02EB6EB0u;

struct CbData {
    uintptr_t inv;       // the inventory: its item table at +0x178 (groups) / +0x180
    uintptr_t found;     // the cash record, once found
    uintptr_t base;      // the game image
    uint32_t hash;       // the item to find
    uint32_t key_filter; // 0 = any key
    uint32_t entries;    // entries the game handed us
    uint32_t first_key;  // the key of the first one
};
static_assert(sizeof(CbData) <= 0x50); // the call sits at +0x50

bool find_cb(CbData* d, uint8_t* entry, uint32_t key) noexcept
{
    if (d->entries++ == 0)
        d->first_key = key;
    if (d->key_filter != 0 && key != d->key_filter)
        return true;
    // as the cash native's callback 0x142EBE220: the record of the item with the entry's id
    // (entry + 0x20) and key in the inventory's table (0.1.6; 0.1.5 asked 0x142EB6CA0, which
    // answers for another kind of item and found nothing)
    const auto groups = *reinterpret_cast<const uint32_t*>(d->inv + 0x178);
    const auto table = *reinterpret_cast<const uint8_t* const*>(d->inv + 0x180);
    const uint8_t* id = entry + 0x20;
    Diag& g = g_diag;
    g.groups = groups;
    g.table = reinterpret_cast<uintptr_t>(table);
    std::memcpy(&g.id_head, id, 4);
    // the game's own answers with the same values (its code reads the id with aligned moves)
    uint8_t idbuf[32];
    auto* id16 = reinterpret_cast<uint8_t*>((reinterpret_cast<uintptr_t>(idbuf) + 15) & ~uintptr_t{15});
    std::memcpy(id16, id, 16);
    const auto has = reinterpret_cast<bool (*)(uint32_t, const uint8_t*, uint32_t, const void*, uint32_t)>(
        d->base + kRvaRecordExists);
    const auto qty = reinterpret_cast<int64_t (*)(uint32_t, const uint8_t*, uint32_t, const void*, uint32_t)>(
        d->base + kRvaRecordQuantity);
    g.game_has = has(groups, table, d->hash, id16, key) ? 1 : 0;
    g.game_qty = qty(groups, table, d->hash, id16, key);
    const uint8_t* records = nullptr;
    uint16_t n = 0;
    g.slot = vtc::find_slot(table, groups, d->hash, &records, &n) ? 1 : 0;
    g.records = n;
    for (int r = 0; r < 3 && r < n && records; ++r) {
        const uint8_t* rec = records + r * vtc::kRecordSize;
        g.keys[r] = vtc::record_key(rec);
        std::memcpy(&g.qty[r], rec + vtc::kRecordQuantity, 8);
        g.id_same[r] = std::memcmp(rec, id, 16) == 0 ? 1 : 0;
    }
    const uint8_t* item = vtc::find_record(table, groups, d->hash, id, key);
    if (item == nullptr) {
        item = vtc::sole_record(table, groups, d->hash, key);
        g.sole = item ? 1 : 0;
    }
    if (item == nullptr)
        return true;
    d->found = reinterpret_cast<uintptr_t>(item);
    return false; // found: stop
}

std::string describe_diag()
{
    const Diag& g = g_diag;
    char buf[700];
    int n = std::snprintf(buf, sizeof(buf),
                          "table %u groups at 0x%llX, id 0x%08X..., game: record %d, quantity %lld; cash slot %d with %u records",
                          g.groups, static_cast<unsigned long long>(g.table), g.id_head, g.game_has,
                          static_cast<long long>(g.game_qty), g.slot, g.records);
    for (int r = 0; r < 3 && r < g.records && n > 0 && n < static_cast<int>(sizeof(buf)); ++r)
        n += std::snprintf(buf + n, sizeof(buf) - n, " [key 0x%08X, $%lld, same id %d]", g.keys[r],
                           static_cast<long long>(g.qty[r]), g.id_same[r]);
    if (n > 0 && n < static_cast<int>(sizeof(buf)))
        n += std::snprintf(buf + n, sizeof(buf) - n, "; item values %d, %u:", g.def_found, g.def_count);
    for (int i = 0; i < 4 && i < g.def_count && n > 0 && n < static_cast<int>(sizeof(buf)); ++i)
        n += std::snprintf(buf + n, sizeof(buf) - n, " [key 0x%08X = %lld]", g.def_keys[i], static_cast<long long>(g.def_vals[i]));
    return buf;
}

constexpr uintptr_t kQuantityOffset = vtc::kRecordQuantity; // int64 at record + 0x18 (0x142EB6EB0 returns it)

// One search, for the log: step 0 found, 1 no inventory, 2 no pathset, 3 no item among the
// entries, 4 no item definition, 5 found but unreadable; a fault is 9xx with xx where (13 the item values, 10 the game's quantity, 11 the
// item definition, 12 the walk over the entries).
struct Found {
    uintptr_t item = 0;
    int64_t game_qty = -1; // the game's own answer (its quantity native's code), -1 unknown
    int step = 0;
    uint32_t entries = 0;
    uint32_t first_key = 0;
};

// The player's inventory the way the game's quantity native finds it (0.1.2): the inventory
// manager's map by inventory id. 0.1.1 took 0x2EDE700 (vise-menu's route), which found no wallet.
void* inventory_by_id(uintptr_t base, uint32_t inv_id) noexcept
{
    void* mgr = nullptr;
    if (!read_bytes(base + kRvaInventoryManager, &mgr, sizeof(mgr)) || mgr == nullptr)
        return nullptr;
    const auto lookup = reinterpret_cast<void* (*)(void*, uint32_t)>(base + kRvaInventoryById);
    return lookup(mgr, inv_id);
}

// The wallet's CURRENCY_CASH item. SEH-isolated: plain values only.
// def_by_item: walk the entries of the item's definition (as the game's FindFirst use at
// 0x140C16551 does); else those of the pathset's (as the quantity native does).
Found find_wallet_item(uintptr_t base, uint32_t inv_id, uint32_t key_filter, bool def_by_item) noexcept
{
    g_diag = Diag{};
    Found f{};
    int stage = 0;
    uint8_t buf[0xA0] = {};
    // 16-aligned by hand (not left to alignas), and the data where the game looks: (raw+0x0F)&~0x0F
    uint8_t* raw = reinterpret_cast<uint8_t*>((reinterpret_cast<uintptr_t>(buf) + 0x0F) & ~uintptr_t{0x0F});
    CbData* data = reinterpret_cast<CbData*>((reinterpret_cast<uintptr_t>(raw) + 0x0F) & ~uintptr_t{0x0F});
    __try {
        const auto get_inv = reinterpret_cast<void* (*)()>(base + kRvaLocalPlayerInventory);
        const auto get_def = reinterpret_cast<const void* (*)(uint32_t)>(base + kRvaItemDefLookup);
        const auto for_each = reinterpret_cast<void (*)(void*, const void*, void*)>(base + kRvaInventoryForEach);
        const auto quantity = reinterpret_cast<int64_t (*)(void*, uint32_t, const void*)>(base + kRvaQuantityInPathset);
        const auto item_def = reinterpret_cast<const void* (*)(uint32_t, uint32_t)>(base + kRvaItemDefByHash);
        void* inv = inv_id != 0 ? inventory_by_id(base, inv_id) : get_inv();
        if (!inv) {
            f.step = 1;
            return f;
        }
        const void* def = get_def(kPathsetWallet);
        if (!def) {
            f.step = 2;
            return f;
        }
        g_diag.groups = *reinterpret_cast<const uint32_t*>(reinterpret_cast<uintptr_t>(inv) + 0x178);
        g_diag.table = *reinterpret_cast<const uintptr_t*>(reinterpret_cast<uintptr_t>(inv) + 0x180);
        stage = 13;
        void* vt = *reinterpret_cast<void* const*>(base + kRvaItemValuesTable);
        const auto values = reinterpret_cast<const uint8_t* (*)(void*, uint32_t)>(base + kRvaItemValues);
        const uint8_t* iv = vt ? values(vt, kCurrencyCash) : nullptr;
        g_diag.def_found = iv ? 1 : 0;
        if (iv) {
            g_diag.def_count = *reinterpret_cast<const uint16_t*>(iv + 0x48);
            const uint8_t* arr = *reinterpret_cast<const uint8_t* const*>(iv + 0x40);
            for (int i = 0; i < 4 && i < g_diag.def_count && arr; ++i) {
                std::memcpy(&g_diag.def_vals[i], arr + i * 0x10, 8);
                std::memcpy(&g_diag.def_keys[i], arr + i * 0x10 + 8, 4);
            }
        }
        stage = 10;
        f.game_qty = quantity(inv, kCurrencyCash, def);
        const void* walk = def;
        if (def_by_item) {
            stage = 11;
            walk = item_def(kCurrencyCash, 0);
            if (!walk) {
                f.step = 4;
                return f;
            }
        }
        stage = 12;
        data->inv = reinterpret_cast<uintptr_t>(inv);
        data->base = base;
        data->hash = kCurrencyCash;
        data->key_filter = key_filter;
        *reinterpret_cast<void**>(raw + 0x50) = reinterpret_cast<void*>(&find_cb);
        *reinterpret_cast<void**>(raw + 0x58) = reinterpret_cast<void*>(base + kRvaFindFirstManager);
        for_each(inv, walk, raw);
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        f.step = 900 + stage;
        f.entries = data->entries;
        f.first_key = data->first_key;
        return f;
    }
    f.entries = data->entries;
    f.first_key = data->first_key;
    f.item = data->found;
    f.step = f.item ? 0 : 3;
    return f;
}

std::string describe(const Found& f)
{
    char buf[128];
    std::snprintf(buf, sizeof(buf), "step %d, %u entries, first key 0x%08X, game says $%lld", f.step, f.entries,
                  f.first_key, static_cast<long long>(f.game_qty));
    return buf;
}

enum class Charge { Done, NoGame, NoWallet, NotEnough, WriteFailed, Mismatch };

Charge take_cash(int64_t amount, uint32_t inv_id, int64_t& before, int64_t& after, Found& f, std::string& tried)
{
    before = after = 0;
    const uintptr_t base = game_base();
    if (base == 0 || !is_code(base, kRvaLocalPlayerInventory) || !is_code(base, kRvaItemDefLookup) ||
        !is_code(base, kRvaInventoryForEach) || !is_code(base, kRvaRecordExists) || !is_code(base, kRvaRecordQuantity) ||
        !is_code(base, kRvaInventoryById) || !is_code(base, kRvaQuantityInPathset) ||
        !is_code(base, kRvaItemDefByHash) || !is_code(base, kRvaFindFirstManager))
        return Charge::NoGame;
    // several ways, the first that finds the cash item wins (the amount check below still has to
    // match the game's own answer): the entries of the wallet pathset (as the quantity native
    // walks them), then those listed for the item, then 0.1.1's inventory route
    struct Way { uint32_t inv; bool by_item; const char* name; };
    const Way ways[] = { { inv_id, false, "pathset" }, { inv_id, true, "item" }, { 0u, false, "old inventory" } };
    for (const Way& w : ways) {
        if (w.inv == 0 && inv_id == 0 && &w != &ways[2])
            continue;
        f = find_wallet_item(base, w.inv, 0, w.by_item);
        int64_t probe = 0;
        if (f.item != 0 && !read_bytes(f.item + kQuantityOffset, &probe, sizeof(probe))) {
            f.step = 5; // found something unreadable
            f.item = 0;
        }
        tried += std::string(tried.empty() ? "" : " | ") + w.name + ": " + describe(f) + " {" + describe_diag() + "}";
        if (f.item != 0)
            break;
    }
    if (f.item == 0)
        return Charge::NoWallet;
    const uintptr_t qty = f.item + kQuantityOffset;
    if (!read_bytes(qty, &before, sizeof(before)))
        return Charge::NoWallet;
    // the item must hold what the game itself says is in the wallet, else it is not the wallet
    if (f.game_qty >= 0 && before != f.game_qty)
        return Charge::Mismatch;
    before = std::clamp<int64_t>(before, 0, kMaxCash);
    if (before < amount)
        return Charge::NotEnough;
    const int64_t want = before - amount;
    if (!write_bytes(qty, &want, sizeof(want)) || !read_bytes(qty, &after, sizeof(after)) || after != want)
        return Charge::WriteFailed;
    return Charge::Done;
}

// --------------------------------------------------------------------------- paying from the ped (0.2.0)
// The way VICEHUSTLING's drug-inv.asi takes cash, rebuilt: the ped from its script handle, its
// inventory objects, the cash stacks in their item tables (ped_cash.hpp), and the game's own
// call that takes an amount off one stack. 0.1.x wrote the amount and never found the wallet.

constexpr uintptr_t kRvaPedFromHandle = 0x0526E340u;    // (const handle16*) -> ped
constexpr uintptr_t kRvaInventoryOfEntity = 0x050AB0D0u; // (entity id) -> inventory object
constexpr uintptr_t kRvaInventoryOfEntity2 = 0x004DD470u; // (entity id) -> another one (+0x198: a third)
constexpr uintptr_t kRvaTakeFromStack = 0x0114A4C0u;    // (inv, u32* ticket, const id16*, amount, reason)
constexpr uintptr_t kRvaTicketCounter = 0x0AB3CD80u;    // the game's last ticket
constexpr uint32_t kTakeReasons[] = { 0x8F86DE4Fu, 0xBC9403C8u, 0x066532DDu }; // tried in turn
constexpr int kMaxPlaces = 32;

uintptr_t ped_from_handle(uintptr_t base, const uint8_t* handle) noexcept
{
    alignas(16) uint8_t h[16];
    std::memcpy(h, handle, 16);
    __try {
        return reinterpret_cast<uintptr_t (*)(const void*)>(base + kRvaPedFromHandle)(h);
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        return 0;
    }
}

uintptr_t inventory_of(uintptr_t base, uintptr_t rva, uint32_t entity) noexcept
{
    __try {
        return reinterpret_cast<uintptr_t (*)(uint32_t)>(base + rva)(entity);
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        return 0;
    }
}

bool take_from_stack(uintptr_t base, uintptr_t inv, const uint8_t* id, int64_t amount, uint32_t reason,
                     uint32_t& ticket) noexcept
{
    alignas(16) uint8_t key[16];
    std::memcpy(key, id, 16);
    uint32_t t = 0;
    __try {
        reinterpret_cast<void (*)(uintptr_t, uint32_t*, const void*, int64_t, uint32_t)>(base + kRvaTakeFromStack)(
            inv, &t, key, amount, reason);
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        return false;
    }
    ticket = t;
    return true;
}

struct PedPay {
    uintptr_t ped = 0;
    uint32_t entity = 0;
    int invs = 0;
    int places = 0;
    int wallet = 0;
    int64_t total = 0;  // in the wallet's stacks
    int64_t taken = 0;
    std::string how;
};

enum class PedCharge { Done, NoGame, NoPed, NoWallet, NotEnough, Refused, Partial };

// The ped's cash stacks (all its inventories), listed into r.how; -1 when the ped is not found.
int scan_ped(uintptr_t base, const uint8_t* handle, PedPay& r, vtc::CashPlace* places)
{
    r.ped = ped_from_handle(base, handle);
    if (!vtc::plausible(r.ped) || !read_bytes(r.ped + 0x9C, &r.entity, sizeof(r.entity)) || r.entity == 0)
        return -1;
    uintptr_t invs[3] = {};
    const auto add = [&](uintptr_t inv) {
        if (!vtc::plausible(inv) || r.invs >= 3)
            return;
        for (int i = 0; i < r.invs; ++i)
            if (invs[i] == inv)
                return;
        invs[r.invs++] = inv;
    };
    add(inventory_of(base, kRvaInventoryOfEntity, r.entity));
    const uintptr_t second = inventory_of(base, kRvaInventoryOfEntity2, r.entity);
    add(second);
    uintptr_t third = 0;
    if (vtc::plausible(second) && read_bytes(second + 0x198, &third, sizeof(third)))
        add(third);
    const auto reader = [](uintptr_t a, void* d, std::size_t n) { return read_bytes(a, d, n); };
    int n = 0;
    for (int i = 0; i < r.invs; ++i)
        n = vtc::scan_inventory(invs[i], reader, places, n, kMaxPlaces);
    r.places = n;
    char buf[64];
    r.how += ", stacks:";
    for (int i = 0; i < n; ++i) {
        std::snprintf(buf, sizeof(buf), " %08X=$%lld", places[i].key, static_cast<long long>(places[i].qty));
        r.how += buf;
    }
    return n;
}

// 0.3.6, for the trailer storage: every item stack of an entity (the player's ped, a car with a stash bag
// in its trunk, a trailer) as the payment scan finds them, all kinds: item kind (definition +8), place
// key, quantity. Reads only.
std::string dump_entity(uintptr_t base, const uint8_t* handle)
{
    const uintptr_t obj = ped_from_handle(base, handle);
    uint32_t entity = 0;
    if (!vtc::plausible(obj) || !read_bytes(obj + 0x9C, &entity, sizeof(entity)) || entity == 0)
        return "no entity";
    uintptr_t invs[3] = {};
    int ninv = 0;
    const auto add = [&](uintptr_t inv) {
        if (!vtc::plausible(inv) || ninv >= 3)
            return;
        for (int i = 0; i < ninv; ++i)
            if (invs[i] == inv)
                return;
        invs[ninv++] = inv;
    };
    add(inventory_of(base, kRvaInventoryOfEntity, entity));
    const uintptr_t second = inventory_of(base, kRvaInventoryOfEntity2, entity);
    add(second);
    uintptr_t third = 0;
    if (vtc::plausible(second) && read_bytes(second + 0x198, &third, sizeof(third)))
        add(third);
    const auto reader = [](uintptr_t a, void* d, std::size_t n) { return read_bytes(a, d, n); };
    static vtc::CashPlace places[96];
    int n = 0;
    for (int i = 0; i < ninv; ++i)
        n = vtc::scan_inventory(invs[i], reader, places, n, 96, true);
    char buf[96];
    std::snprintf(buf, sizeof(buf), "entity %u, %d inventories, %d stacks:", entity, ninv, n);
    std::string out = buf;
    for (int i = 0; i < n; ++i) {
        int which = 0;
        for (int k = 0; k < ninv; ++k)
            if (invs[k] == places[i].inv)
                which = k;
        std::snprintf(buf, sizeof(buf), " [%d] %08X@%08X x%lld", which, places[i].hash, places[i].key,
                      static_cast<long long>(places[i].qty));
        out += buf;
    }
    return out;
}

// ---------------------------------------------------------------- money back (0.3.0: a trailer sold)
// The game's own call that adds items to an inventory (VICEHUSTLING's drug-inv.asi adds its goods
// with it): (inv, u32* ticket, item hash, count, reason, const options16*), options byte 0 = 1. The
// game chooses the stack the items go to; the log lists the stacks before and 2 s after.
constexpr uintptr_t kRvaAddItems = 0x02EC47E0u;
constexpr uint32_t kAddReasons[] = { 0xBC9403C8u, 0x066532DDu, 0xE5191663u }; // tried in turn

bool add_items(uintptr_t base, uintptr_t inv, uint32_t hash, int64_t count, uint32_t reason, uint32_t& ticket) noexcept
{
    alignas(16) uint8_t opts[16] = { 1 };
    uint32_t t = 0;
    __try {
        reinterpret_cast<void (*)(uintptr_t, uint32_t*, uint32_t, int64_t, uint32_t, const void*)>(base + kRvaAddItems)(
            inv, &t, hash, count, reason, opts);
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        return false;
    }
    ticket = t;
    return true;
}

// Cash through the game's own add call (0.3.0): the game picks the stack, which is the cash in the wallet.
bool credit_as_cash(uintptr_t base, uintptr_t inv, int64_t amount, std::string& how) noexcept
{
    char buf[96];
    for (uint32_t reason : kAddReasons) {
        uint32_t ticket = 0, counter = 0;
        if (!add_items(base, inv, vtc::kCashHash, amount, reason, ticket)) {
            std::snprintf(buf, sizeof(buf), " [cash way %08X: fault]", reason);
            how += buf;
            continue;
        }
        read_bytes(base + kRvaTicketCounter, &counter, sizeof(counter));
        std::snprintf(buf, sizeof(buf), " [cash way %08X: ticket %u/%u]", reason, ticket, counter);
        how += buf;
        if (ticket != 0 && (counter == 0 || ticket != counter))
            return true;
    }
    return false;
}

// ---- onto the account (0.3.2, 0.3.3). 0.3.2 in game: the stack held the money 2 s later, but the
// game's Buckme display did not change, and the user saw nothing: the display follows the game's own
// transactions, not the stack. 0.3.3 writes $1 more and then takes that $1 with the game's own call (the
// one every purchase uses), so a real transaction runs on the stack with its new quantity.
// 0.3.2 notes: 0.3.1 ran the game's add steps onto the account stack: the game took the
// transaction (a ticket) and left the stack as it was, so the money was lost. Now the account stack's
// quantity (item +0x18, the field every purchase reads) is raised in place, as vise-menu's "add cash"
// does, and looked at again 2 s later; only then is the app answered. Has the game put it back by then,
// the money comes as cash instead (answer 4).
enum class PedCredit { Waiting, Done, AsCash, NoGame, NoPed, NoAccount, Refused };

// 0.3.5: back to the 0.3.3 way (the $1 take, display "-$1"): the game ignored 0.3.4's negative take,
// and 0.3.4's check read the account as $0 and paid cash instead. Phase 1 below is no longer started.
// 0.3.4 notes: the game's take with a negative amount, so its display shows "+$X". The game runs takes a
// moment later; the plugin looks after 2 s (and twice more, 1.5 s apart, while nothing has changed).
// Anything other than "the account went up by exactly X" is repaired the 0.3.3 way: the account stack
// is written to its old quantity + X + 1 and the game takes the $1 (display "-$1"), then looked at
// once more. That fails too: written back to its old quantity, the money comes as cash.
struct PendingCredit {
    bool on = false;
    int phase = 0;      // 1: negative take sent, 2: the $1 way done
    int looks = 0;      // checks in phase 1 that found nothing changed yet
    int64_t id = 0;
    int64_t amount = 0;
    int64_t before = 0; // the account's two stacks together, before
    int64_t stack_qty = 0; // the account stack's own quantity, before
    uintptr_t item = 0;
    uintptr_t inv = 0;
    uint8_t stack_id[16] = {};
    uint8_t ped[16] = {};
    double wait = 0.0;
};

// 0.3.3: the stack written to target + 1, the game takes the $1. False: written back to `undo`.
bool one_dollar_way(uintptr_t base, const PendingCredit& p, int64_t target, int64_t undo, std::string& how)
{
    const int64_t want = target + 1;
    int64_t after = -1;
    char buf[160];
    const bool wrote = want > 0 && want <= vtc::kMaxPlaceCash && write_bytes(p.item + vtc::kItemQuantity, &want, sizeof(want)) &&
                       read_bytes(p.item + vtc::kItemQuantity, &after, sizeof(after)) && after == want;
    std::snprintf(buf, sizeof(buf), "; stack written to $%lld%s", static_cast<long long>(want), wrote ? "" : " (failed)");
    how += buf;
    if (!wrote)
        return false;
    if (is_code(base, kRvaTakeFromStack)) {
        for (uint32_t reason : kTakeReasons) {
            uint32_t ticket = 0, counter = 0;
            if (!take_from_stack(base, p.inv, p.stack_id, 1, reason, ticket))
                continue;
            read_bytes(base + kRvaTicketCounter, &counter, sizeof(counter));
            int64_t now = want;
            read_bytes(p.item + vtc::kItemQuantity, &now, sizeof(now));
            const bool taken = now < want || (ticket != 0 && (counter == 0 || counter != ticket));
            std::snprintf(buf, sizeof(buf), "; $1 back through the game (way %08X): %s", reason, taken ? "taken" : "refused");
            how += buf;
            if (taken)
                return true;
        }
    }
    write_bytes(p.item + vtc::kItemQuantity, &undo, sizeof(undo));
    how += "; the game took no $1 back: written back";
    return false;
}

PedCredit cash_instead(uintptr_t base, const PendingCredit& p, PedPay& r)
{
    if (credit_as_cash(base, p.inv, p.amount, r.how)) {
        r.taken = p.amount;
        return PedCredit::AsCash;
    }
    return PedCredit::Refused;
}

PedCredit credit_start(int64_t amount, const uint8_t* handle, PedPay& r, PendingCredit& pend)
{
    const uintptr_t base = game_base();
    if (base == 0 || !is_code(base, kRvaPedFromHandle) || !is_code(base, kRvaInventoryOfEntity) ||
        !is_code(base, kRvaInventoryOfEntity2) || !is_code(base, kRvaAddItems) || !is_code(base, kRvaTakeFromStack))
        return PedCredit::NoGame;
    vtc::CashPlace places[kMaxPlaces];
    const int n = scan_ped(base, handle, r, places);
    if (n < 0)
        return PedCredit::NoPed;
    r.wallet = vtc::pick_keys(places, n, vtc::kAccountKeys, static_cast<int>(std::size(vtc::kAccountKeys)), r.total);
    if (r.wallet == 0)
        return PedCredit::NoAccount;
    const vtc::CashPlace& p = places[0]; // the largest account stack: the one purchases take from first
    pend = PendingCredit{};
    pend.amount = amount;
    pend.before = r.total;
    pend.stack_qty = p.qty;
    pend.item = p.item;
    pend.inv = p.inv;
    std::memcpy(pend.stack_id, p.id, 16);
    std::memcpy(pend.ped, handle, 16);
    char buf[160];
    std::snprintf(buf, sizeof(buf), "; account stack %08X ($%lld)", p.key, static_cast<long long>(p.qty));
    r.how += buf;
    if (one_dollar_way(base, pend, pend.stack_qty + amount, pend.stack_qty, r.how)) {
        pend.on = true;
        pend.phase = 2;
        pend.wait = 2.0;
        return PedCredit::Waiting;
    }
    return cash_instead(base, pend, r);
}

// When the wait is over: Waiting (pend changed, wait again) or how it ended.
PedCredit credit_check(PendingCredit& pend, PedPay& r)
{
    const uintptr_t base = game_base();
    if (base == 0)
        return PedCredit::NoGame;
    vtc::CashPlace places[kMaxPlaces];
    const int n = scan_ped(base, pend.ped, r, places);
    if (n < 0)
        return PedCredit::NoPed;
    r.wallet = vtc::pick_keys(places, n, vtc::kAccountKeys, static_cast<int>(std::size(vtc::kAccountKeys)), r.total);
    // the stack by its id, in case the game made it anew: never write through an item pointer it let go
    uintptr_t item = 0;
    for (int i = 0; i < n && item == 0; ++i)
        if (std::memcmp(places[i].id, pend.stack_id, 16) == 0)
            item = places[i].item;
    pend.item = item;
    int64_t stack_now = -1;
    if (item != 0)
        read_bytes(item + vtc::kItemQuantity, &stack_now, sizeof(stack_now));
    char buf[200];
    std::snprintf(buf, sizeof(buf), "; phase %d: account $%lld before, $%lld now (+$%lld asked), stack $%lld -> $%lld",
                  pend.phase, static_cast<long long>(pend.before), static_cast<long long>(r.total),
                  static_cast<long long>(pend.amount), static_cast<long long>(pend.stack_qty),
                  static_cast<long long>(stack_now));
    r.how += buf;
    const bool right = r.wallet > 0 && stack_now == pend.stack_qty + pend.amount;
    if (item == 0) {
        // the stack is gone (the game took it all?): all it held and the refund, as cash
        r.how += "; the account stack is gone: its old quantity and the refund as cash";
        PendingCredit all = pend;
        all.amount = pend.stack_qty + pend.amount;
        const PedCredit res = cash_instead(base, all, r);
        if (res == PedCredit::AsCash)
            r.taken = pend.amount;
        return res;
    }
    if (pend.phase == 1) {
        if (right) {
            r.taken = pend.amount;
            return PedCredit::Done;
        }
        if (stack_now == pend.stack_qty && pend.looks < 2) {
            ++pend.looks;
            pend.wait = 1.5;
            r.how += "; nothing yet, looking again";
            return PedCredit::Waiting;
        }
        r.how += "; not as asked: repaired the $1 way";
        if (one_dollar_way(base, pend, pend.stack_qty + pend.amount, pend.stack_qty, r.how)) {
            pend.phase = 2;
            pend.wait = 2.0;
            return PedCredit::Waiting;
        }
        return cash_instead(base, pend, r);
    }
    if (r.wallet > 0 && stack_now >= pend.stack_qty + pend.amount) {
        r.taken = pend.amount;
        return PedCredit::Done;
    }
    write_bytes(pend.item + vtc::kItemQuantity, &pend.stack_qty, sizeof(pend.stack_qty));
    r.how += "; the game put the account back: written to its old quantity, as cash instead";
    return cash_instead(base, pend, r);
}

PedCharge pay_from_ped(int64_t amount, const uint8_t* handle, int64_t expect, PedPay& r)
{
    const uintptr_t base = game_base();
    if (base == 0 || !is_code(base, kRvaPedFromHandle) || !is_code(base, kRvaInventoryOfEntity) ||
        !is_code(base, kRvaInventoryOfEntity2) || !is_code(base, kRvaTakeFromStack))
        return PedCharge::NoGame;
    vtc::CashPlace places[kMaxPlaces];
    const int n = scan_ped(base, handle, r, places);
    if (n < 0)
        return PedCharge::NoPed;
    char buf[160];
    // the account's stacks (0.2.2): the app cannot read the balance (the game gives it fixed values)
    (void)expect;
    r.wallet = vtc::pick_keys(places, n, vtc::kAccountKeys, static_cast<int>(std::size(vtc::kAccountKeys)), r.total);
    if (r.wallet == 0)
        return PedCharge::NoWallet;
    if (r.total < amount)
        return PedCharge::NotEnough;
    int64_t left = amount;
    for (int i = 0; i < r.wallet && left > 0; ++i) {
        const vtc::CashPlace& p = places[i];
        const int64_t part = std::min(p.qty, left);
        if (part <= 0)
            continue;
        bool took = false;
        for (uint32_t reason : kTakeReasons) {
            uint32_t ticket = 0;
            if (!take_from_stack(base, p.inv, p.id, part, reason, ticket)) {
                std::snprintf(buf, sizeof(buf), " [stack %d, way %08X: fault]", i, reason);
                r.how += buf;
                continue;
            }
            int64_t now = p.qty;
            uint32_t counter = 0;
            read_bytes(p.item + vtc::kItemQuantity, &now, sizeof(now));
            read_bytes(base + kRvaTicketCounter, &counter, sizeof(counter));
            // the stack went down, or the game took it on as a ticket of its own
            took = now < p.qty || (ticket != 0 && (counter == 0 || counter != ticket));
            std::snprintf(buf, sizeof(buf), " [stack %d, way %08X: $%lld -> $%lld, ticket %u/%u]", i, reason,
                          static_cast<long long>(p.qty), static_cast<long long>(now), ticket, counter);
            r.how += buf;
            if (took)
                break;
        }
        if (!took)
            return r.taken > 0 ? PedCharge::Partial : PedCharge::Refused;
        left -= part;
        r.taken += part;
    }
    return PedCharge::Done;
}

constexpr uintptr_t kRvaSetPedMoney = 0x04BE03F0u; // (ped, int): what PED::SET_PED_MONEY calls

// Tells the app how it went: the answer in the player's ped money (VISE has no way back).
bool answer(uintptr_t ped, int value) noexcept
{
    const uintptr_t base = game_base();
    if (base == 0 || !is_code(base, kRvaSetPedMoney) || !vtc::plausible(ped))
        return false;
    __try {
        reinterpret_cast<void (*)(uintptr_t, int)>(base + kRvaSetPedMoney)(ped, value);
        return true;
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        return false;
    }
}

std::string describe_ped(const PedPay& r)
{
    char buf[200];
    std::snprintf(buf, sizeof(buf), "ped 0x%llX, entity %u, %d inventories, %d cash stacks, %d in the wallet ($%lld)",
                  static_cast<unsigned long long>(r.ped), r.entity, r.invs, r.places, r.wallet,
                  static_cast<long long>(r.total));
    return buf + r.how;
}

// --------------------------------------------------------------------------- the plugin

struct State {
    vise::Host host{nullptr};
    vise_handle_t tick{};
    std::wstring store;       // scripts\.data\vise_trailer.json
    FILETIME seen{};          // last write time of the store when last read
    double since_poll = 0.0;
    int64_t last_id = -1;
    bool warned_missing = false;
    PendingCredit credit; // money written onto the account, looked at again before the app is answered
};
State g;

void log_at(vise_log_level_t level, const std::string& msg)
{
    if (g.host)
        g.host.log(level, std::string(kPluginName) + ": " + msg);
}

std::wstring module_dir()
{
    HMODULE self = nullptr;
    if (!::GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                              reinterpret_cast<LPCWSTR>(&module_dir), &self))
        return L"";
    wchar_t path[MAX_PATH * 2];
    const DWORD n = ::GetModuleFileNameW(self, path, static_cast<DWORD>(std::size(path)));
    if (n == 0 || n >= std::size(path))
        return L"";
    std::wstring p(path, n);
    const auto slash = p.find_last_of(L"\\/");
    return slash == std::wstring::npos ? L"" : p.substr(0, slash + 1);
}

// plugins\ and scripts\ sit side by side in the runner's folder.
std::wstring store_path()
{
    std::wstring dir = module_dir(); // the plugins folder, with a slash at the end
    if (!dir.empty())
        dir.pop_back();
    const auto slash = dir.find_last_of(L"\\/");
    const std::wstring root = slash == std::wstring::npos ? L"" : dir.substr(0, slash + 1);
    return root + L"scripts\\.data\\vise_trailer.json";
}

bool read_file(const std::wstring& path, std::string& out)
{
    HANDLE f = ::CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                             nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (f == INVALID_HANDLE_VALUE)
        return false;
    LARGE_INTEGER size{};
    bool ok = ::GetFileSizeEx(f, &size) && size.QuadPart >= 0 && size.QuadPart < (1 << 20);
    if (ok) {
        out.resize(static_cast<std::size_t>(size.QuadPart));
        DWORD got = 0;
        ok = out.empty() || (::ReadFile(f, out.data(), static_cast<DWORD>(out.size()), &got, nullptr) && got == out.size());
    }
    ::CloseHandle(f);
    return ok;
}

void finish_credit(PedCredit res, int64_t id, const std::string& back, const PedPay& c)
{
    vtc::Reply reply = vtc::Reply::Failed;
    switch (res) {
    case PedCredit::Done:
        reply = vtc::Reply::Paid;
        log_at(VISE_LOG_INFO, "credited " + back + " onto the account: " + describe_ped(c));
        break;
    case PedCredit::AsCash:
        reply = vtc::Reply::AsCash;
        log_at(VISE_LOG_WARN, "credited " + back + " as cash, the account would not keep it: " + describe_ped(c));
        break;
    case PedCredit::NoAccount:
        log_at(VISE_LOG_WARN, "the account's stacks were not found for " + back + ": " + describe_ped(c) + ", nothing credited");
        break;
    case PedCredit::Refused:
        log_at(VISE_LOG_WARN, "the game did not take " + back + ": " + describe_ped(c));
        break;
    case PedCredit::NoGame:
        log_at(VISE_LOG_WARN, "the game's calls were not found for " + back + ": nothing credited");
        break;
    case PedCredit::Waiting:
    case PedCredit::NoPed:
        log_at(VISE_LOG_WARN, "the player's ped was not found for " + back + ": no answer possible");
        return;
    }
    if (!answer(c.ped, vtc::reply_value(id, reply)))
        log_at(VISE_LOG_WARN, "the answer for request " + std::to_string(id) + " could not be given to the app");
}

void look()
{
    WIN32_FILE_ATTRIBUTE_DATA attr{};
    if (!::GetFileAttributesExW(g.store.c_str(), GetFileExInfoStandard, &attr))
        return; // no store yet: nothing bought
    if (::CompareFileTime(&attr.ftLastWriteTime, &g.seen) == 0)
        return;
    std::string text;
    if (!read_file(g.store, text))
        return; // being replaced right now: next time
    g.seen = attr.ftLastWriteTime;
    const auto req = vtc::parse_request(text);
    if (!req)
        return;
    FILETIME now_ft{};
    ::GetSystemTimeAsFileTime(&now_ft);
    const auto ticks = [](const FILETIME& f) {
        return static_cast<int64_t>((static_cast<uint64_t>(f.dwHighDateTime) << 32) | f.dwLowDateTime);
    };
    const double age = static_cast<double>(ticks(now_ft) - ticks(attr.ftLastWriteTime)) / 1e7;
    const auto verdict = vtc::judge(*req, g.last_id, age);
    if (verdict == vtc::Verdict::AlreadyDone)
        return;
    g.last_id = req->id;
    if (verdict == vtc::Verdict::TooOld) {
        log_at(VISE_LOG_INFO, "request " + std::to_string(req->id) + " is " + std::to_string(static_cast<int>(age)) + " s old: not charged");
        return;
    }
    if (verdict == vtc::Verdict::BadAmount) {
        log_at(VISE_LOG_WARN, "request " + std::to_string(req->id) + " for $" + std::to_string(req->amount) +
                                  ": not a price, not charged");
        return;
    }
    // 0.2.2: only from the ped's account stacks, with the game's own call; the app gets the answer
    // in the player's ped money. (0.1.x wrote the amount into a place it never found: gone.)
    const std::string what = "$" + std::to_string(req->amount) + " (request " + std::to_string(req->id) + ")";
    if (!req->has_ped) {
        log_at(VISE_LOG_WARN, "no player ped in " + what + " (app older than 0.3.30?): nothing charged");
        return;
    }
    if (req->dump) {
        const uintptr_t base = game_base();
        if (base == 0 || !is_code(base, kRvaPedFromHandle) || !is_code(base, kRvaInventoryOfEntity) ||
            !is_code(base, kRvaInventoryOfEntity2))
            return;
        log_at(VISE_LOG_INFO, "items of the player (request " + std::to_string(req->id) + "): " + dump_entity(base, req->ped));
        if (req->has_veh)
            log_at(VISE_LOG_INFO, "items of the vehicle (request " + std::to_string(req->id) + "): " + dump_entity(base, req->veh));
        return;
    }
    if (req->credit) {
        const std::string back = "$" + std::to_string(req->amount) + " back (request " + std::to_string(req->id) + ")";
        if (g.credit.on) {
            log_at(VISE_LOG_WARN, back + ": the last one is still being looked at, nothing credited");
            return;
        }
        PedPay c;
        PendingCredit pend;
        const auto res = credit_start(req->amount, req->ped, c, pend);
        if (res == PedCredit::Waiting) {
            pend.id = req->id;
            g.credit = pend;
            log_at(VISE_LOG_INFO, "putting " + back + " onto the account: " + describe_ped(c) + ", looking again in 2 s");
            return;
        }
        finish_credit(res, req->id, back, c);
        return;
    }
    PedPay r;
    const auto res = pay_from_ped(req->amount, req->ped, req->expect, r);
    vtc::Reply reply = vtc::Reply::Failed;
    switch (res) {
    case PedCharge::Done:
        reply = vtc::Reply::Paid;
        log_at(VISE_LOG_INFO, "charged " + what + " from the account: " + describe_ped(r));
        break;
    case PedCharge::NotEnough:
        reply = vtc::Reply::NotEnough;
        log_at(VISE_LOG_INFO, "not enough on the account for " + what + ": " + describe_ped(r) + ", nothing charged");
        break;
    case PedCharge::NoWallet:
        log_at(VISE_LOG_WARN, "the account's stacks were not found for " + what + ": " + describe_ped(r) +
                                  ", nothing charged");
        break;
    case PedCharge::Refused:
        log_at(VISE_LOG_WARN, "the game did not take " + what + ": " + describe_ped(r) + ", nothing charged");
        break;
    case PedCharge::Partial:
        log_at(VISE_LOG_WARN, "only $" + std::to_string(r.taken) + " of " + what + " taken: " + describe_ped(r));
        break;
    case PedCharge::NoGame:
        log_at(VISE_LOG_WARN, "the game's calls were not found for " + what + ": nothing charged");
        break;
    case PedCharge::NoPed:
        log_at(VISE_LOG_WARN, "the player's ped was not found for " + what + ": nothing charged, no answer possible");
        return;
    }
    if (!answer(r.ped, vtc::reply_value(req->id, reply)))
        log_at(VISE_LOG_WARN, "the answer for request " + std::to_string(req->id) + " could not be given to the app");
}

void VISE_CALL on_tick(void*, double dt)
{
    g.since_poll += dt;
    if (g.credit.on) {
        g.credit.wait -= dt;
        if (g.credit.wait <= 0.0) {
            PendingCredit pend = g.credit;
            g.credit = PendingCredit{};
            PedPay c;
            const auto res = credit_check(pend, c);
            if (res == PedCredit::Waiting) {
                g.credit = pend;
                log_at(VISE_LOG_INFO, "$" + std::to_string(pend.amount) + " back (request " + std::to_string(pend.id) + ")" + c.how);
                return;
            }
            finish_credit(res, pend.id,
                          "$" + std::to_string(pend.amount) + " back (request " + std::to_string(pend.id) + ")", c);
        }
    }
    if (g.since_poll < 0.25)
        return;
    g.since_poll = 0.0;
    look();
}

} // namespace

VISE_PLUGIN_ENTRY(const vise_host_api_v1* host, vise_plugin_info_v1* info)
{
    const vise::Host api(host);
    if (const auto status = api.check(); status != VISE_OK)
        return status;
    if (g.host)
        return VISE_ERR_ALREADY_REGISTERED;
    if (!api.has_capability("script_tick"))
        return VISE_ERR_NOT_SUPPORTED;
    if (const auto status = vise::fill_info(info, kPluginName, kPluginVersion, "vise-trailer"); status != VISE_OK)
        return status;
    g = State{};
    g.host = api;
    g.store = store_path();
    // a request already in the store from before this start is not charged again
    WIN32_FILE_ATTRIBUTE_DATA attr{};
    std::string text;
    if (::GetFileAttributesExW(g.store.c_str(), GetFileExInfoStandard, &attr) && read_file(g.store, text)) {
        g.seen = attr.ftLastWriteTime;
        if (const auto req = vtc::parse_request(text))
            g.last_id = req->id;
    }
    vise_handle_t handle{};
    if (const auto status = api.register_tick(&on_tick, nullptr, &handle); status != VISE_OK) {
        g = State{};
        return status;
    }
    g.tick = handle;
    log_at(VISE_LOG_INFO, std::string("loaded ") + kPluginVersion + (game_base() != 0 ? ", title 1.0.2.1 found"
                                                                                       : ", game build not recognised yet"));
    return VISE_OK;
}

VISE_PLUGIN_SHUTDOWN(const vise_host_api_v1* host)
{
    if (!g.host || g.host.get() != host)
        return;
    if (vise_handle_valid(g.tick))
        (void)g.host.unregister_tick(g.tick);
    g = State{};
}
