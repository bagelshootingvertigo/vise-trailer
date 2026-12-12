// vise-trailer-cash 0.2.0: where the cash a ped carries lies, as GTA VI 1.0.2.1 keeps it.
// (Learned from how VICEHUSTLING's drug-inv.asi pays, then checked against the game's code.)
//
// A ped's inventory object has an item table: groups of 0x190 bytes, 16 control bytes (a byte
// with its top bit set is an empty slot) and 16 slots of 0x18 bytes: +0x00 the 16-byte id of
// the stack, +0x10 a pointer to the item. The item: +0x18 its quantity (int64), +0x38 its
// definition (whose +0x08 is the item's hash, 0x7C407083 for cash), +0x40 its place key
// (0xF8248DC6 for the wallet). The table sits either in the inventory's inner object
// ([inv+0x10]: groups at +0x60, table at +0x68) or in the inventory itself (+0x10 / +0x18).
//
// Pure code: memory is read through `read`, so the tests can run it on tables built by hand.
#pragma once

#include <algorithm>
#include <cstddef>
#include <cstdint>
#include <cstring>

namespace vtc {

constexpr uint32_t kCashHash = 0x7C407083u;   // joaat("CURRENCY_CASH")
constexpr uint32_t kWalletKey = 0xF8248DC6u;  // the wallet's place
constexpr uint32_t kMaxGroups = 0x1000;
constexpr int64_t kMaxPlaceCash = 4000000000LL;
constexpr std::size_t kItemGroupSize = 0x190;
constexpr std::size_t kItemSlotSize = 0x18;
constexpr std::size_t kItemQuantity = 0x18;
constexpr std::size_t kItemDef = 0x38;
constexpr std::size_t kItemKey = 0x40;

struct CashPlace {
    uintptr_t inv = 0;  // the inventory object it is in
    uintptr_t item = 0; // the item (quantity at +0x18)
    uint8_t id[16] = {};
    int64_t qty = 0;
    uint32_t key = 0;
    uint32_t hash = 0;  // the item's kind (its definition +8); cash is kCashHash
};

inline bool plausible(uintptr_t p)
{
    return p > 0x10000u && p < 0x00007FFFFFFF0000ull;
}

// Adds the cash stacks of one table to out (n of max used; an item already there is skipped).
// read(addr, dst, len) -> bool.
template <class Read>
int scan_cash(uintptr_t inv, uintptr_t table, uint32_t groups, Read&& read, CashPlace* out, int n, int max,
              bool any = false) // any (0.3.6): every item kind, for listing
{
    if (!plausible(table) || groups == 0 || groups > kMaxGroups)
        return n;
    uint8_t group[kItemGroupSize];
    for (uint32_t gi = 0; gi < groups && n < max; ++gi) {
        if (!read(table + static_cast<uintptr_t>(gi) * kItemGroupSize, group, sizeof(group)))
            continue;
        for (int i = 0; i < 16 && n < max; ++i) {
            if ((group[i] & 0x80) != 0)
                continue; // empty
            const uint8_t* slot = group + 0x10 + static_cast<std::size_t>(i) * kItemSlotSize;
            bool zero = true;
            for (int b = 0; b < 16; ++b)
                zero = zero && slot[b] == 0;
            uintptr_t item = 0;
            std::memcpy(&item, slot + 0x10, sizeof(item));
            if (zero || !plausible(item))
                continue;
            uintptr_t def = 0;
            uint32_t hash = 0;
            if (!read(item + kItemDef, &def, sizeof(def)) || !plausible(def) || !read(def + 8, &hash, sizeof(hash)) ||
                (!any && hash != kCashHash))
                continue;
            CashPlace p;
            p.inv = inv;
            p.item = item;
            p.hash = hash;
            std::memcpy(p.id, slot, 16);
            if (!read(item + kItemQuantity, &p.qty, sizeof(p.qty)) || p.qty < 0 || (!any && p.qty > kMaxPlaceCash))
                continue;
            if (!read(item + kItemKey, &p.key, sizeof(p.key)))
                continue;
            bool seen = false;
            for (int k = 0; k < n; ++k)
                seen = seen || out[k].item == item;
            if (!seen)
                out[n++] = p;
        }
    }
    return n;
}

// Both places a table can sit in one inventory object.
template <class Read>
int scan_inventory(uintptr_t inv, Read&& read, CashPlace* out, int n, int max, bool any = false)
{
    if (!plausible(inv))
        return n;
    uintptr_t inner = 0;
    if (read(inv + 0x10, &inner, sizeof(inner)) && plausible(inner)) {
        uint32_t groups = 0;
        uintptr_t table = 0;
        if (read(inner + 0x60, &groups, sizeof(groups)) && read(inner + 0x68, &table, sizeof(table)))
            n = scan_cash(inv, table, groups, read, out, n, max, any);
    }
    uint32_t groups = 0;
    uintptr_t table = 0;
    if (read(inv + 0x10, &groups, sizeof(groups)) && read(inv + 0x18, &table, sizeof(table)))
        n = scan_cash(inv, table, groups, read, out, n, max, any);
    return n;
}

// Puts the wallet's stacks first and returns how many there are; total: what they hold.
inline int wallet_first(CashPlace* places, int n, int64_t& total)
{
    std::stable_partition(places, places + n, [](const CashPlace& p) { return p.key == kWalletKey; });
    int w = 0;
    total = 0;
    while (w < n && places[w].key == kWalletKey)
        total += places[w++].qty;
    return w;
}

} // namespace vtc

namespace vtc {

// The one stack holding exactly `expect` (the balance the app read for the account), put first;
// -1 when none or several do: then nothing is charged (0.2.1: 0.2.0 took from the wrong money).
inline int pick_account(CashPlace* places, int n, int64_t expect)
{
    if (expect < 0)
        return -1;
    int at = -1;
    for (int i = 0; i < n; ++i) {
        if (places[i].qty != expect)
            continue;
        if (at >= 0)
            return -1;
        at = i;
    }
    if (at > 0)
        std::swap(places[0], places[at]);
    return at;
}

} // namespace vtc

namespace vtc {

// The Buckme account (0.2.2): two stacks together held the $93,956 the game showed (80780 + 13176).
constexpr uint32_t kAccountKeys[] = { 0x81CC2559u, 0x006854CFu };

// Puts the stacks with one of `keys` first, the largest first; returns how many, total: their sum.
inline int pick_keys(CashPlace* places, int n, const uint32_t* keys, int nkeys, int64_t& total)
{
    const auto mine = [&](const CashPlace& p) {
        for (int k = 0; k < nkeys; ++k)
            if (p.key == keys[k])
                return true;
        return false;
    };
    CashPlace* end = std::stable_partition(places, places + n, mine);
    std::stable_sort(places, end, [](const CashPlace& a, const CashPlace& b) { return a.qty > b.qty; });
    total = 0;
    for (CashPlace* p = places; p != end; ++p)
        total += p->qty;
    return static_cast<int>(end - places);
}

} // namespace vtc
