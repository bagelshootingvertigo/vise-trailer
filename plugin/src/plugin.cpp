// vise-trailer-cash 0.4.1: books the app's purchases and sales on the player's Buckme account the way the
// game itself does, so the game shows its own money notice ("$1.500 -> Buckme", "+ $1.200") with its sound.
// GTA VI 1.0.2.1 (game_scarlett_master.exe) only; on any other build it does nothing and the app books
// through VISE::_ADD_CASH instead.
//
// The account is cash (item CURRENCY_CASH) on stacks with the place keys 0x81CC2559 and 0x006854CF in the
// player's inventory; the wallet's stacks have 0xF8248DC6. Taking money: the game's take call (0x114A4C0) on
// an account stack. Adding money: the game's add call (0x2EC47E0) step by step with its own functions; its
// placement always picks the wallet, so before the step is booked its target is turned to the account stack:
// the stack's id, its place key, and its holder (the inventory item whose link at +0x68 names the stack).
// Found and checked in game with vise-trailer-cashtest 0.1 to 0.2.6 (2026-12-13).
//
// The app asks by writing { cash_n, cash_delta, cash_ped } under "cash" in its store
// (scripts/.data/vise_trailer.json). This plugin looks at that file four times a second and books each
// cash_n once, only when the file was written in the last 3 s: the app waits 4 s for the balance to move and
// then books through VISE itself, so a request is never booked twice. Nothing is written back.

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
constexpr const char* kPluginVersion = "0.4.1";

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

AddResult add_steps(uintptr_t base, const Money& m, const vtc::CashPlace& to, int64_t amount, const uint8_t* holder,
                    uint32_t& steps, int& stage) noexcept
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
        if (!placed || list.count != 1) {
            result = placed ? kSteps : kRefused;
        } else {
            uint8_t* e = list.data;
            int64_t n = 0;
            std::memcpy(&n, e + 0x20, 8);
            uint8_t game_holder[16] = {};
            if (n != amount) {
                result = kAmount;
            } else if (!holder_of(m, e + 0x10, game_holder) || std::memcmp(game_holder, e, 16) != 0) {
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

bool add(uintptr_t base, const Money& m, const vtc::CashPlace& to, int64_t amount, std::string& why)
{
    uint8_t holder[16] = {};
    if (!holder_of(m, to.id, holder)) {
        why = "no holder found for the account stack";
        return false;
    }
    uint32_t steps = 0;
    int stage = 0;
    switch (add_steps(base, m, to, amount, holder, steps, stage)) {
    case kAdded:
        return true;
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
    return false;
}

// ------------------------------------------------------------------------- the app's requests

struct State {
    vise::Host host{nullptr};
    vise_handle_t tick{};
    std::wstring store;
    FILETIME seen{};
    double since_poll = 0.0;
    int64_t last_n = -1;
};
State g;

void log_info(const std::string& msg)
{
    if (g.host)
        g.host.log(VISE_LOG_INFO, std::string(kPluginName) + ": " + msg);
}

std::wstring store_path()
{
    HMODULE self = nullptr;
    if (!::GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                              reinterpret_cast<LPCWSTR>(&store_path), &self))
        return L"";
    wchar_t path[MAX_PATH * 2];
    const DWORD n = ::GetModuleFileNameW(self, path, static_cast<DWORD>(std::size(path)));
    if (n == 0 || n >= std::size(path))
        return L"";
    std::wstring p(path, n);
    for (int i = 0; i < 2; ++i) { // drop the file name, then the plugins folder
        const auto slash = p.find_last_of(L"\\/");
        if (slash == std::wstring::npos)
            return L"";
        p.resize(slash);
    }
    return p + L"\\scripts\\.data\\vise_trailer.json";
}

bool read_file(const std::wstring& path, std::string& out)
{
    HANDLE f = ::CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                             nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (f == INVALID_HANDLE_VALUE)
        return false;
    out.clear();
    char buf[8192];
    DWORD got = 0;
    bool ok = true;
    while ((ok = ::ReadFile(f, buf, sizeof(buf), &got, nullptr) != 0) && got > 0 && out.size() < (4u << 20))
        out.append(buf, got);
    ::CloseHandle(f);
    return ok;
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

void book(int64_t n, int64_t delta, const uint8_t* ped)
{
    const std::string what = "booking " + std::to_string(n) + " (" + (delta > 0 ? "+$" : "-$") +
                             std::to_string(delta > 0 ? delta : -delta) + ")";
    const uintptr_t base = game_base();
    if (base == 0) {
        log_info(what + ": not GTA VI 1.0.2.1, nothing booked");
        return;
    }
    Money m;
    if (!find_money(base, ped, m) || m.accounts == 0) {
        log_info(what + ": the player's account was not found, nothing booked");
        return;
    }
    // 0.4.1: only the stack VISE::_ADD_CASH reads as the bank (0x545AA73A): the app checks the balance there
    // to see the booking went through. 0.4.0 took from the largest account stack (0x81CC2559),
    // the app saw no change and booked a second time.
    const vtc::CashPlace* bank = nullptr;
    for (int i = 0; i < m.accounts; ++i)
        if (m.places[i].key == kBankKey && (bank == nullptr || m.places[i].qty > bank->qty))
            bank = &m.places[i];
    if (bank == nullptr) {
        log_info(what + ": no bank stack (place key 006854CF), nothing booked");
        return;
    }
    if (delta > 0) {
        std::string why;
        const bool ok = add(base, m, *bank, delta, why);
        log_info(what + (ok ? ": added onto the account" : ": nothing booked (" + why + ")"));
        return;
    }
    const int64_t amount = -delta;
    if (bank->qty < amount) {
        log_info(what + ": $" + std::to_string(bank->qty) + " on the bank stack, nothing booked");
        return;
    }
    if (!take(base, *bank, amount)) {
        log_info(what + ": fault while taking, nothing booked");
        return;
    }
    log_info(what + ": taken off the account");
}

void look()
{
    WIN32_FILE_ATTRIBUTE_DATA attr{};
    if (!::GetFileAttributesExW(g.store.c_str(), GetFileExInfoStandard, &attr))
        return;
    if (::CompareFileTime(&attr.ftLastWriteTime, &g.seen) == 0)
        return;
    std::string text;
    if (!read_file(g.store, text))
        return;
    g.seen = attr.ftLastWriteTime;
    std::string sn, sd, sp;
    if (!field(text, "cash_n", sn) || !field(text, "cash_delta", sd) || !field(text, "cash_ped", sp))
        return;
    const int64_t n = std::strtoll(sn.c_str(), nullptr, 10);
    if (n == g.last_n)
        return;
    g.last_n = n;
    FILETIME now{};
    ::GetSystemTimeAsFileTime(&now);
    const auto ticks = [](const FILETIME& f) {
        return static_cast<int64_t>((static_cast<uint64_t>(f.dwHighDateTime) << 32) | f.dwLowDateTime);
    };
    if ((ticks(now) - ticks(attr.ftLastWriteTime)) > 3 * 10000000LL) {
        log_info("booking " + sn + " is older than 3 s: left to the app");
        return;
    }
    const int64_t delta = static_cast<int64_t>(std::strtod(sd.c_str(), nullptr));
    uint8_t ped[16];
    if (delta == 0 || delta > kMaxBooking || delta < -kMaxBooking || !hex16(sp, ped)) {
        log_info("booking " + sn + ": not a booking the app makes, ignored");
        return;
    }
    book(n, delta, ped);
}

void VISE_CALL on_tick(void*, double dt)
{
    g.since_poll += dt;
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
    WIN32_FILE_ATTRIBUTE_DATA attr{};
    std::string text, sn;
    if (::GetFileAttributesExW(g.store.c_str(), GetFileExInfoStandard, &attr) && read_file(g.store, text)) {
        g.seen = attr.ftLastWriteTime; // a request from an earlier start is not booked again
        if (field(text, "cash_n", sn))
            g.last_n = std::strtoll(sn.c_str(), nullptr, 10);
    }
    vise_handle_t handle{};
    if (const auto status = api.register_tick(&on_tick, nullptr, &handle); status != VISE_OK) {
        g = State{};
        return status;
    }
    g.tick = handle;
    log_info(std::string("loaded ") + kPluginVersion +
             (game_base() != 0 ? ", GTA VI 1.0.2.1 found: purchases and sales go through the game"
                               : ", game build not recognised: the app books through VISE"));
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
