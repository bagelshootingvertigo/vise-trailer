// vise-trailer-cash 0.5.0: books the app's purchases and sales on the player's Buckme account the way the
// game itself does, so the game shows its own money notice ("$1.500 -> Buckme", "+ $1.200") with its sound.
// GTA VI 1.0.2.1 (game_scarlett_master.exe) only; on any other build nothing is booked.
//
// The account is cash (item CURRENCY_CASH) on stacks with the place keys 0x81CC2559 and 0x006854CF in the
// player's inventory; the wallet's stacks have 0xF8248DC6. Taking money: the game's take call (0x114A4C0) on
// an account stack. Adding money: the game's add call (0x2EC47E0) step by step with its own functions; its
// placement always picks the wallet, so before the step is booked its target is turned to the account stack:
// the stack's id, its place key, and its holder (the inventory item whose link at +0x68 names the stack).
// Found and checked in game with vise-trailer-cashtest 0.1 to 0.2.6 (2026-12-13).
//
// 0.5.0: the app and this plugin talk over VISE's host event bus (VISE 0.5.0): the app sends
// "vise-trailer-cash:book" { n, delta, ped } and gets "vise-trailer-cash:booked" { n, ok, why, balance, limit } back;
// "vise-trailer-cash:ask" { ped } answers "vise-trailer-cash:account" { balance, limit }, the whole account (every
// account stack). Up to 0.4.1 the app wrote its request into its store file and checked the balance through
// VISE::_ADD_CASH, which reads only one of the account's stacks.

#include "ped_cash.hpp"

#include <vise.hpp>

#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>

#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <iterator>
#include <string>

namespace {

constexpr const char* kPluginName = "vise-trailer-cash";
constexpr const char* kPluginVersion = "0.5.1";

// ------------------------------------------------------------------------- the game (1.0.2.1)

constexpr DWORD kImageSize = 0x0B06D000u;
constexpr DWORD kTimestamp = 0x6AF783D4u;
constexpr uintptr_t kRvaPedFromHandle = 0x0526E340u;
constexpr uintptr_t kRvaInventoryOfEntity = 0x050AB0D0u;
constexpr uintptr_t kRvaInventoryOfEntity2 = 0x004DD470u;
constexpr uintptr_t kRvaTakeFromStack = 0x0114A4C0u; // (inv, u32* ticket, const id16*, amount, reason)
constexpr uintptr_t kRvaTicketCounter = 0x0AB3CD80u;
// the steps of the add call 0x2EC47E0
constexpr uintptr_t kRvaTxnBegin = 0x02EC2410u;  // (inv, reason, opts, 0) -> transaction
constexpr uintptr_t kRvaPlacement = 0x008F8C70u; // (inv, item hash, count, list*, def, place) -> ok
constexpr uintptr_t kRvaPlaceMake = 0x04FA9690u; // (place*, inv, const key*, 0)
constexpr uintptr_t kRvaPlaceDrop = 0x04FA9760u;
constexpr uintptr_t kRvaOpMake = 0x02EBA520u;    // (op*, hash, count, entry*, key, 0, reason, k16*, 0, 1)
constexpr uintptr_t kRvaOpAdd = 0x015A4F20u;     // (transaction, op*, opts)
constexpr uintptr_t kRvaOpDrop = 0x00BFE920u;
constexpr uintptr_t kRvaTxnCommit = 0x00DAABA0u; // (inv, u32* ticket, transaction*)
constexpr uintptr_t kRvaFree = 0x04D9C130u;
constexpr uintptr_t kRvaOpConst = 0x0ABB6900u;   // 16 bytes the add hands to 0x2EBA520
constexpr uint32_t kTakeReason = 0x8F86DE4Fu;    // checked in game: the take shows the game's notice
constexpr uint32_t kAddReason = 0xBC9403C8u;     // checked in game: the add shows the game's notice
constexpr uint32_t kMainKey = 0x81CC2559u;       // the account's main stack: money back goes here
constexpr uint32_t kBankKey = 0x006854CFu;       // the account stack VISE::_ADD_CASH counts as the bank
constexpr std::size_t kLink = 0x68;              // item: the id of what it holds
constexpr int kMaxPlaces = 32;
constexpr int kMaxItems = 1024;
constexpr int64_t kMaxBooking = 100000000;       // $100 million: anything larger is not the app's

bool read_bytes(uintptr_t addr, void* dst, std::size_t len) noexcept
{
    __try {
        std::memcpy(dst, reinterpret_cast<const void*>(addr), len);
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
    return nt.Signature == IMAGE_NT_SIGNATURE && nt.OptionalHeader.SizeOfImage == kImageSize &&
           nt.FileHeader.TimeDateStamp == kTimestamp;
}

uintptr_t game_base() noexcept
{
    static uintptr_t cached = 0;
    if (cached != 0)
        return cached;
    uintptr_t cursor = 0x10000u;
    MEMORY_BASIC_INFORMATION mbi{};
    while (::VirtualQuery(reinterpret_cast<const void*>(cursor), &mbi, sizeof(mbi)) != 0) {
        const auto base = reinterpret_cast<uintptr_t>(mbi.BaseAddress);
        const auto next = base + mbi.RegionSize;
        if (mbi.State == MEM_COMMIT && mbi.AllocationBase == mbi.BaseAddress &&
            (mbi.Protect & (PAGE_GUARD | PAGE_NOACCESS)) == 0 && is_build(base)) {
            cached = base;
            return base;
        }
        if (next <= cursor)
            break;
        cursor = next;
    }
    return 0;
}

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

// ------------------------------------------------------------------------- the player's money

struct Money {
    uintptr_t invs[3] = {};
    int ninv = 0;
    vtc::CashPlace places[kMaxPlaces]; // the account's stacks first, the largest first
    int n = 0;
    int accounts = 0;
    int64_t total = 0; // on the account
};

bool find_money(uintptr_t base, const uint8_t* handle, Money& m)
{
    const uintptr_t ped = ped_from_handle(base, handle);
    uint32_t entity = 0;
    if (!vtc::plausible(ped) || !read_bytes(ped + 0x9C, &entity, sizeof(entity)) || entity == 0)
        return false;
    const auto add = [&](uintptr_t inv) {
        if (!vtc::plausible(inv) || m.ninv >= 3)
            return;
        for (int i = 0; i < m.ninv; ++i)
            if (m.invs[i] == inv)
                return;
        m.invs[m.ninv++] = inv;
    };
    add(inventory_of(base, kRvaInventoryOfEntity, entity));
    const uintptr_t second = inventory_of(base, kRvaInventoryOfEntity2, entity);
    add(second);
    uintptr_t third = 0;
    if (vtc::plausible(second) && read_bytes(second + 0x198, &third, sizeof(third)))
        add(third);
    const auto reader = [](uintptr_t a, void* d, std::size_t len) { return read_bytes(a, d, len); };
    for (int i = 0; i < m.ninv; ++i)
        m.n = vtc::scan_inventory(m.invs[i], reader, m.places, m.n, kMaxPlaces);
    m.accounts = vtc::pick_keys(m.places, m.n, vtc::kAccountKeys, static_cast<int>(std::size(vtc::kAccountKeys)), m.total);
    return true;
}

// The id of the one inventory item whose link names `stack_id` (its holder); false when none or several.
bool holder_of(const Money& m, const uint8_t* stack_id, uint8_t* out) noexcept
{
    static vtc::CashPlace all[kMaxItems];
    const auto reader = [](uintptr_t a, void* d, std::size_t len) { return read_bytes(a, d, len); };
    int n = 0;
    for (int i = 0; i < m.ninv; ++i)
        n = vtc::scan_inventory(m.invs[i], reader, all, n, kMaxItems, true);
    int found = 0;
    for (int i = 0; i < n; ++i) {
        uint8_t link[16] = {};
        if (read_bytes(all[i].item + kLink, link, sizeof(link)) && std::memcmp(link, stack_id, 16) == 0 && found++ == 0)
            std::memcpy(out, all[i].id, 16);
    }
    return found == 1;
}

// 0.5.3: whether `id` is the id of an item in the player's inventory.
bool item_exists(const Money& m, const uint8_t* id) noexcept
{
    static vtc::CashPlace all[kMaxItems];
    const auto reader = [](uintptr_t a, void* d, std::size_t len) { return read_bytes(a, d, len); };
    int n = 0;
    for (int i = 0; i < m.ninv; ++i)
        n = vtc::scan_inventory(m.invs[i], reader, all, n, kMaxItems, true);
    for (int i = 0; i < n; ++i)
        if (std::memcmp(all[i].id, id, 16) == 0)
            return true;
    return false;
}

bool all_zero(const uint8_t* p) noexcept
{
    for (int i = 0; i < 16; ++i)
        if (p[i] != 0)
            return false;
    return true;
}

bool take(uintptr_t base, const vtc::CashPlace& p, int64_t amount) noexcept
{
    alignas(16) uint8_t id[16];
    std::memcpy(id, p.id, 16);
    uint32_t ticket = 0;
    __try {
        reinterpret_cast<void (*)(uintptr_t, uint32_t*, const void*, int64_t, uint32_t)>(base + kRvaTakeFromStack)(
            p.inv, &ticket, id, amount, kTakeReason);
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        return false;
    }
    return true;
}

struct alignas(16) PlaceList {
    uint32_t cap = 4;
    uint32_t count = 0;
    uint8_t* data = nullptr;
    uint8_t inline_items[4 * 0x38] = {};
};

// `amount` onto the stack `to` (an account stack). Booked only when the game plans exactly one step and the
// holder rule finds the holder the game itself put into that step; otherwise the transaction is dropped.
enum AddResult { kAdded = 0, kNoTxn, kRefused, kSteps, kAmount, kRule, kEmpty, kFault };

// 0.5.2: what the game planned for an add, for the log when it is not booked.
std::string g_plan;

std::string hex_id(const uint8_t* id)
{
    char buf[40];
    for (int i = 0; i < 16; ++i)
        std::snprintf(buf + 2 * i, 3, "%02x", id[i]);
    return std::string(buf, 32);
}

std::string stack_name(const Money& m, const uint8_t* id)
{
    for (int i = 0; i < m.n; ++i)
        if (std::memcmp(m.places[i].id, id, 16) == 0) {
            char buf[64];
            std::snprintf(buf, sizeof(buf), "stack %08X $%lld", m.places[i].key, static_cast<long long>(m.places[i].qty));
            return buf;
        }
    return "a stack not in the inventory (new?) " + hex_id(id);
}

void describe_plan(const Money& m, int64_t want, bool placed, const PlaceList& list)
{
    g_plan = "want $" + std::to_string(want) + ", placed " + (placed ? "yes" : "no") + ", " + std::to_string(list.count) + " step(s)";
    for (uint32_t i = 0; i < list.count && i < 8; ++i) {
        const uint8_t* e = list.data + i * 0x38;
        int64_t n = 0;
        uint32_t key = 0;
        std::memcpy(&n, e + 0x20, 8);
        std::memcpy(&key, e + 0x30, 4);
        uint8_t holder[16] = {};
        const bool found = holder_of(m, e + 0x10, holder);
        char head[64];
        std::snprintf(head, sizeof(head), "; step %u: $%lld key %08X onto ", i + 1, static_cast<long long>(n), key);
        g_plan += head + stack_name(m, e + 0x10) + ", holder " + hex_id(e) +
                  (found ? (std::memcmp(holder, e, 16) == 0 ? " (rule matches)" : " (rule finds " + hex_id(holder) + ")")
                         : " (no item links that stack)");
    }
}

AddResult add_steps(uintptr_t base, const Money& m, const vtc::CashPlace& to, int64_t amount, const uint8_t* holder,
                    uint32_t& steps, int& stage, int64_t& planned) noexcept
{
    using TxnBegin = uintptr_t (*)(uintptr_t, uint32_t, uint8_t, uint64_t);
    using Placement = bool (*)(uintptr_t, uint32_t, int64_t, void*, void*, void*);
    using PlaceMake = void* (*)(void*, uintptr_t, const uint32_t*, void*);
    using PlaceDrop = void (*)(void*);
    using OpMake = void (*)(void*, uint32_t, int64_t, void*, uint32_t, uint8_t, uint32_t, const void*, uint64_t, uint8_t);
    using OpAdd = void (*)(uintptr_t, void*, uint8_t);
    using OpDrop = void (*)(void*);
    using TxnCommit = void (*)(uintptr_t, uint32_t*, uintptr_t*);
    using Free = void (*)(void*);
    using TxnDelete = void (*)(uintptr_t, int);

    const uint8_t opts = 1;
    const uint32_t key = to.key;
    alignas(16) uint8_t place[0x80] = {};
    alignas(16) uint8_t op[0x400] = {};
    alignas(16) uint8_t k16[16] = {};
    PlaceList list;
    list.data = list.inline_items;
    bool booked = false;
    AddResult result = kAdded;
    stage = 0;
    __try {
        std::memcpy(k16, reinterpret_cast<const void*>(base + kRvaOpConst), 16);
        stage = 1;
        uintptr_t txn = reinterpret_cast<TxnBegin>(base + kRvaTxnBegin)(to.inv, kAddReason, opts, 0);
        if (txn == 0)
            return kNoTxn;
        stage = 2;
        reinterpret_cast<PlaceMake>(base + kRvaPlaceMake)(place, to.inv, &key, nullptr);
        const bool placed = reinterpret_cast<Placement>(base + kRvaPlacement)(to.inv, vtc::kCashHash, amount, &list, nullptr, place);
        reinterpret_cast<PlaceDrop>(base + kRvaPlaceDrop)(place);
        stage = 3;
        steps = list.count;
        describe_plan(m, amount, placed, list);
        if (!placed || list.count != 1) {
            result = placed ? kSteps : kRefused;
        } else {
            uint8_t* e = list.data;
            int64_t n = 0;
            std::memcpy(&n, e + 0x20, 8);
            planned = n;
            uint8_t game_holder[16] = {};
            if (n != amount) {
                result = kAmount;
            } else if (all_zero(e + 0x10) ? !item_exists(m, e)
                                           : (!holder_of(m, e + 0x10, game_holder) || std::memcmp(game_holder, e, 16) != 0)) {
                // a step onto an existing wallet stack: its holder must be the item linking that stack; a step
                // onto a new wallet stack (no cash on you, seen in game 0.5.2: stack id all zero): its holder
                // must be an item of yours. Either way the step is turned to the account stack below.
                result = kRule;
            } else {
                std::memcpy(e, holder, 16);
                std::memcpy(e + 0x10, to.id, 16);
                std::memcpy(e + 0x30, &key, 4);
                stage = 4;
                reinterpret_cast<OpMake>(base + kRvaOpMake)(op, vtc::kCashHash, amount, e, key, 0, kAddReason, k16, 0, 1);
                reinterpret_cast<OpAdd>(base + kRvaOpAdd)(txn, op, opts);
                reinterpret_cast<OpDrop>(base + kRvaOpDrop)(op);
                booked = true;
            }
        }
        stage = 5;
        uint32_t live = 0, ticket = 0;
        read_bytes(txn + 0x16C, &live, sizeof(live));
        if (booked && live != 0) {
            reinterpret_cast<TxnCommit>(base + kRvaTxnCommit)(to.inv, &ticket, &txn);
        } else {
            const uintptr_t vtbl = *reinterpret_cast<uintptr_t*>(txn);
            reinterpret_cast<TxnDelete>(*reinterpret_cast<uintptr_t*>(vtbl + 0x18))(txn, 1);
            if (booked)
                result = kEmpty;
            booked = false;
        }
        stage = 6;
        if (list.data != list.inline_items && list.data != nullptr)
            reinterpret_cast<Free>(base + kRvaFree)(list.data);
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        return kFault;
    }
    return booked ? kAdded : result;
}

// 0.5.1: the game plans an add of more than its step limit (seen in game: $28,000) as a smaller step; the
// amount then goes on in pieces of the size the game plans, each its own booking with the game's notice.
// `done` is what went onto the account, also when a later piece fails.
void add_why(AddResult r, uint32_t steps, int stage, std::string& why);

bool add(uintptr_t base, const Money& m, const vtc::CashPlace& to, int64_t amount, std::string& why, int64_t& done)
{
    done = 0;
    uint8_t holder[16] = {};
    if (!holder_of(m, to.id, holder)) {
        why = "no holder found for the account stack";
        return false;
    }
    for (int piece = 0; piece < 50 && done < amount; ++piece) {
        const int64_t want = amount - done;
        int64_t planned = 0;
        uint32_t steps = 0;
        int stage = 0;
        AddResult r = add_steps(base, m, to, want, holder, steps, stage, planned);
        if (r == kAmount && planned > 0 && planned < want) {
            r = add_steps(base, m, to, planned, holder, steps, stage, planned);
            if (r == kAdded) {
                done += planned;
                continue;
            }
        } else if (r == kAdded) {
            done += want;
            continue;
        }
        if (r == kAmount)
            why = "the game's step is for $" + std::to_string(planned) + ", not $" + std::to_string(want);
        else
            add_why(r, steps, stage, why);
        if (done > 0)
            why += " ($" + std::to_string(done) + " of it added)";
        std::string stacks;
        for (int i = 0; i < m.n; ++i) {
            char buf[48];
            std::snprintf(buf, sizeof(buf), "%s%08X $%lld", i ? ", " : "", m.places[i].key, static_cast<long long>(m.places[i].qty));
            stacks += buf;
        }
        why += "; the game planned: " + g_plan + "; cash stacks: " + stacks;
        return false;
    }
    if (done < amount) {
        why = "still $" + std::to_string(amount - done) + " left after 50 pieces";
        return false;
    }
    return true;
}

void add_why(AddResult r, uint32_t steps, int stage, std::string& why)
{
    switch (r) {
    case kAdded:
        why.clear();
        return;
    case kNoTxn:
        why = "the game opened no transaction";
        break;
    case kRefused:
        why = "the game refused the placement";
        break;
    case kSteps:
        why = "the game planned " + std::to_string(steps) + " steps, not 1";
        break;
    case kAmount:
        why = "the game's step is for another amount";
        break;
    case kRule:
        why = "the holder rule does not match the game's own step";
        break;
    case kEmpty:
        why = "the game kept nothing to book";
        break;
    case kFault:
        why = "fault at step " + std::to_string(stage);
        break;
    }
}

// ------------------------------------------------------------------------- the app's requests

// The host event bus (VISE ABI 1.3; VISE 0.5.0 has 1.5): appended to the host table after the ABI 1.1 part
// this SDK copy declares.
using event_fn = void(VISE_CALL*)(void* user, vise_str_view_t name, vise_str_view_t payload_json);
struct HostEvents {
    vise_status_t(VISE_CALL* is_menu_open)(void*, int32_t*);
    vise_status_t(VISE_CALL* target_image)(void*, void*);
    vise_status_t(VISE_CALL* subscribe_event)(void*, vise_str_view_t, event_fn, void*, vise_handle_t*);
    vise_status_t(VISE_CALL* unsubscribe_event)(void*, vise_handle_t);
    vise_status_t(VISE_CALL* emit_event)(void*, vise_str_view_t, vise_str_view_t, uint32_t);
};
constexpr uint32_t kEmitDeferred = 1u;

const char* const kEvBook = "vise-trailer-cash:book";       // app -> plugin { n, delta, ped }
const char* const kEvBooked = "vise-trailer-cash:booked";   // plugin -> app { n, ok, why, balance }
const char* const kEvAsk = "vise-trailer-cash:ask";         // app -> plugin { ped }
const char* const kEvAccount = "vise-trailer-cash:account"; // plugin -> app { balance } (-1: not found)

struct State {
    vise::Host host{nullptr};
    const HostEvents* ev = nullptr;
    vise_handle_t subs[2]{};
    int64_t last_n = 0;
};
State g;

void log_info(const std::string& msg)
{
    if (g.host)
        g.host.log(VISE_LOG_INFO, std::string(kPluginName) + ": " + msg);
}

const HostEvents* events_of(const vise_host_api_v1* host)
{
    if (host == nullptr || host->abi_minor < 3 || host->size < sizeof(vise_host_api_v1) + sizeof(HostEvents))
        return nullptr;
    const auto* ev = reinterpret_cast<const HostEvents*>(reinterpret_cast<const char*>(host) + sizeof(vise_host_api_v1));
    return (ev->subscribe_event && ev->unsubscribe_event && ev->emit_event) ? ev : nullptr;
}

void emit(const char* name, const std::string& json)
{
    if (g.ev == nullptr)
        return;
    const vise_str_view_t n{ name, std::strlen(name) };
    const vise_str_view_t p{ json.data(), json.size() };
    g.ev->emit_event(g.host.get()->ctx, n, p, kEmitDeferred);
}

// "name": value  ->  the text of the value (a number, or a string without its quotes).
bool field(const std::string& text, const char* name, std::string& out)
{
    const std::string key = std::string("\"") + name + "\"";
    auto at = text.find(key);
    if (at == std::string::npos)
        return false;
    at = text.find(':', at + key.size());
    if (at == std::string::npos)
        return false;
    ++at;
    while (at < text.size() && (text[at] == ' ' || text[at] == '"'))
        ++at;
    auto end = at;
    while (end < text.size() && text[end] != '"' && text[end] != ',' && text[end] != '}' && text[end] != ' ')
        ++end;
    out = text.substr(at, end - at);
    return !out.empty();
}

bool hex16(const std::string& s, uint8_t* out)
{
    if (s.size() != 32)
        return false;
    for (int i = 0; i < 16; ++i) {
        char two[3] = { s[2 * i], s[2 * i + 1], 0 };
        char* end = nullptr;
        const long v = std::strtol(two, &end, 16);
        if (end != two + 2)
            return false;
        out[i] = static_cast<uint8_t>(v);
    }
    return true;
}

// The account limit (the most the Buckme account may hold): the game keeps it in the cash item's definition
// (item +0x38), in the object at +0x40. Found with probes 0.5.4 (2026-12-13, a player at $100,000 in the story):
//   +0x60 i32 100000   <- used: the account limit
//   +0xA0 i32 20000    the cash (wallet) limit, $20,000 at every point of the story
//   +0xF0 i32 100000   the same number again: the limit's ceiling or the next story stage? When a player has a
//                      higher limit, check which of +0x60 / +0xF0 moved (log the object's words, 0x180 bytes)
//                      and switch kLimitAt if it is +0xF0.
// -1 when it can't be read.
constexpr std::size_t kLimitObj = 0x40;
constexpr std::size_t kLimitAt = 0x60;

int64_t account_limit(const Money& m) noexcept
{
    if (m.accounts == 0)
        return -1;
    uintptr_t def = 0, obj = 0;
    int32_t limit = 0;
    if (!read_bytes(m.places[0].item + vtc::kItemDef, &def, 8) || !vtc::plausible(def) ||
        !read_bytes(def + kLimitObj, &obj, 8) || !vtc::plausible(obj) || !read_bytes(obj + kLimitAt, &limit, 4))
        return -1;
    return (limit >= 1000 && limit <= 2000000000) ? limit : -1;
}

struct Booked {
    bool ok = false;
    std::string why; // "no_cash", "no_account", "fault", "build"
    int64_t balance = -1;
    int64_t limit = -1;
};

// 0.5.0: the whole account counts (every account stack, 0x81CC2559 and 0x006854CF): 0.4.1 took only from
// 0x006854CF, the one stack VISE::_ADD_CASH reads, and with $98,000 on the account refused $15,000 when that
// stack held less. A charge comes off one stack when one holds enough (the bank stack first, then the
// largest), else off the largest ones in turn; money back goes onto the bank stack (else the largest).
Booked book(int64_t n, int64_t delta, const uint8_t* ped)
{
    Booked r;
    const std::string what = "booking " + std::to_string(n) + " (" + (delta > 0 ? "+$" : "-$") +
                             std::to_string(delta > 0 ? delta : -delta) + ")";
    const uintptr_t base = game_base();
    if (base == 0) {
        r.why = "build";
        log_info(what + ": not GTA VI 1.0.2.1, nothing booked");
        return r;
    }
    Money m;
    if (!find_money(base, ped, m) || m.accounts == 0) {
        r.why = "no_account";
        log_info(what + ": the player's account was not found, nothing booked");
        return r;
    }
    r.balance = m.total;
    const vtc::CashPlace* bank = nullptr;
    for (int i = 0; i < m.accounts; ++i)
        if (m.places[i].key == kBankKey && (bank == nullptr || m.places[i].qty > bank->qty))
            bank = &m.places[i];
    r.limit = account_limit(m);
    if (delta > 0 && r.limit < 0)
        log_info(what + ": the account limit could not be read, booked without it");
    if (delta > 0 && r.limit > 0 && m.total + delta > r.limit) {
        r.why = "full";
        log_info(what + ": the account ($" + std::to_string(m.total) + ") would go past its limit $" + std::to_string(r.limit) +
                 ", nothing booked");
        return r;
    }
    if (delta > 0) {
        // money back goes onto the main account stack 0x81CC2559 (checked in game with cashtest 0.2.6). 0.5.0 put it
        // onto the bank stack 0x006854CF, which holds at most $20,000 (seen in game: +$28,000 gave $20,607, a
        // further +$12,000 nothing, while the plugin thought both were booked).
        const vtc::CashPlace* to = &m.places[0];
        for (int i = 0; i < m.accounts; ++i)
            if (m.places[i].key == kMainKey) {
                to = &m.places[i];
                break;
            }
        std::string why;
        int64_t done = 0;
        r.ok = add(base, m, *to, delta, why, done);
        r.balance = m.total + done;
        if (!r.ok)
            r.why = "fault";
        log_info(what + (r.ok ? ": added onto the account" : ": nothing booked (" + why + ")"));
        return r;
    }
    const int64_t amount = -delta;
    if (m.total < amount) {
        r.why = "no_cash";
        log_info(what + ": $" + std::to_string(m.total) + " on the account, nothing booked");
        return r;
    }
    const vtc::CashPlace* one = (bank && bank->qty >= amount) ? bank : (m.places[0].qty >= amount ? &m.places[0] : nullptr);
    if (one) {
        if (!take(base, *one, amount)) {
            r.why = "fault";
            log_info(what + ": fault while taking, nothing booked");
            return r;
        }
    } else {
        int64_t left = amount;
        for (int i = 0; i < m.accounts && left > 0; ++i) {
            const int64_t part = m.places[i].qty < left ? m.places[i].qty : left;
            if (part <= 0)
                continue;
            if (!take(base, m.places[i], part)) {
                r.why = "fault";
                r.balance = m.total - (amount - left);
                log_info(what + ": fault while taking, $" + std::to_string(amount - left) + " of it taken");
                return r;
            }
            left -= part;
        }
    }
    r.ok = true;
    r.balance = m.total - amount;
    log_info(what + ": taken off the account ($" + std::to_string(r.balance) + " left)");
    return r;
}

void VISE_CALL on_book(void*, vise_str_view_t, vise_str_view_t payload)
{
    const std::string text(payload.data ? payload.data : "", payload.len);
    std::string sn, sd, sp;
    if (!field(text, "n", sn) || !field(text, "delta", sd) || !field(text, "ped", sp))
        return;
    const int64_t n = std::strtoll(sn.c_str(), nullptr, 10);
    const int64_t delta = static_cast<int64_t>(std::strtod(sd.c_str(), nullptr));
    uint8_t ped[16];
    Booked r;
    if (n == g.last_n) {
        log_info("booking " + sn + " came twice: booked once");
        return;
    }
    g.last_n = n;
    if (delta == 0 || delta > kMaxBooking || delta < -kMaxBooking || !hex16(sp, ped)) {
        log_info("booking " + sn + ": not a booking the app makes, ignored");
        r.why = "bad";
    } else {
        r = book(n, delta, ped);
    }
    emit(kEvBooked, "{\"n\":" + std::to_string(n) + ",\"ok\":" + (r.ok ? "true" : "false") + ",\"why\":\"" + r.why +
                        "\",\"balance\":" + std::to_string(r.balance) +
                        ",\"limit\":" + std::to_string(r.limit) + "}");
}


void VISE_CALL on_ask(void*, vise_str_view_t, vise_str_view_t payload)
{
    const std::string text(payload.data ? payload.data : "", payload.len);
    std::string sp;
    uint8_t ped[16];
    int64_t balance = -1, limit = -1;
    const uintptr_t base = game_base();
    Money m;
    if (base != 0 && field(text, "ped", sp) && hex16(sp, ped) && find_money(base, ped, m) && m.accounts > 0) {
        balance = m.total;
        limit = account_limit(m);
    }
    emit(kEvAccount, "{\"balance\":" + std::to_string(balance) + ",\"limit\":" + std::to_string(limit) + "}");
}

} // namespace

VISE_PLUGIN_ENTRY(const vise_host_api_v1* host, vise_plugin_info_v1* info)
{
    const vise::Host api(host);
    if (const auto status = api.check(); status != VISE_OK)
        return status;
    if (g.host)
        return VISE_ERR_ALREADY_REGISTERED;
    if (const auto status = vise::fill_info(info, kPluginName, kPluginVersion, "vise-trailer"); status != VISE_OK)
        return status;
    g = State{};
    g.host = api;
    g.ev = events_of(host);
    if (g.ev == nullptr) {
        log_info(std::string("loaded ") + kPluginVersion + ", but this VISE has no event bus (needs VISE 0.5.0): nothing is booked");
        return VISE_OK;
    }
    const vise_str_view_t book_name{ kEvBook, std::strlen(kEvBook) };
    const vise_str_view_t ask_name{ kEvAsk, std::strlen(kEvAsk) };
    if (g.ev->subscribe_event(host->ctx, book_name, &on_book, nullptr, &g.subs[0]) != VISE_OK ||
        g.ev->subscribe_event(host->ctx, ask_name, &on_ask, nullptr, &g.subs[1]) != VISE_OK) {
        log_info(std::string("loaded ") + kPluginVersion + ", but could not listen to the app: nothing is booked");
        return VISE_OK;
    }
    log_info(std::string("loaded ") + kPluginVersion +
             (game_base() != 0 ? ", GTA VI 1.0.2.1 found: purchases and sales go through the game"
                               : ", game build not recognised: nothing is booked"));
    return VISE_OK;
}

VISE_PLUGIN_SHUTDOWN(const vise_host_api_v1* host)
{
    if (!g.host || g.host.get() != host)
        return;
    for (auto& s : g.subs)
        if (g.ev && vise_handle_valid(s))
            (void)g.ev->unsubscribe_event(host->ctx, s);
    g = State{};
}
