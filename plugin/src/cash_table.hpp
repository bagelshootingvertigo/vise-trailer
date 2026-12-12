// vise-trailer-cash: the inventory's item table, read the way the game reads a quantity
// (0x142EB6DD0 / 0x142EB6EB0 in GTA VI 1.0.2.1, called by the cash native's callback 0x142EBE220).
// Pure code over memory the caller hands in, so the tests can build a table by hand.
//
// The table (at inventory + 0x180, its group count at inventory + 0x178) is a swiss table:
// groups of 0x190 bytes, 16 control bytes then 16 slots of 0x18 bytes. A slot: +0x00 the item
// hash, +0x08 a pointer to its records, +0x10 the number of records (u16). The control byte of
// a slot is the hash & 0x7F; probing starts at group (hash >> 7) & (groups - 1) and goes on
// group by group until one has an empty control byte (sign bit set).
// A record (0x20 bytes): +0x00 a 16-byte id, +0x10 a key, +0x18 the quantity (int64).
#pragma once
#include <cstdint>
#include <cstring>

namespace vtc {

constexpr std::size_t kGroupSize = 0x190;
constexpr std::size_t kSlotSize = 0x18;
constexpr std::size_t kRecordSize = 0x20;
constexpr std::size_t kRecordQuantity = 0x18;

// The slot of `hash`: its records and their number, or nullptr. Reads only inside the groups;
// `groups` must be the table's group count (a power of two).
inline const uint8_t* find_slot(const uint8_t* table, uint32_t groups, uint32_t hash, const uint8_t** records_out,
                                uint16_t* count_out)
{
    *records_out = nullptr;
    *count_out = 0;
    if (table == nullptr || groups == 0 || (groups & (groups - 1)) != 0)
        return nullptr;
    const uint32_t mask = groups - 1;
    const uint8_t ctrl = static_cast<uint8_t>(hash & 0x7F);
    uint32_t g = (hash >> 7) & mask;
    for (uint32_t probes = 0; probes < groups; ++probes, g = (g + 1) & mask) {
        const uint8_t* group = table + static_cast<std::size_t>(g) * kGroupSize;
        bool has_empty = false;
        for (int i = 0; i < 16; ++i) {
            if (group[i] & 0x80) {
                has_empty = true;
                continue;
            }
            if (group[i] != ctrl)
                continue;
            const uint8_t* slot = group + 0x10 + static_cast<std::size_t>(i) * kSlotSize;
            uint32_t slot_hash = 0;
            std::memcpy(&slot_hash, slot, 4);
            if (slot_hash != hash)
                continue;
            std::memcpy(records_out, slot + 8, sizeof(*records_out));
            std::memcpy(count_out, slot + 0x10, 2);
            return slot;
        }
        if (has_empty)
            return nullptr;
    }
    return nullptr;
}

} // namespace vtc

namespace vtc {

inline uint32_t record_key(const uint8_t* rec)
{
    uint32_t k = 0;
    std::memcpy(&k, rec + 0x10, 4);
    return k;
}

// The record of `hash` with this id and key (as the game's 0x142EB6EB0), or nullptr.
inline const uint8_t* find_record(const uint8_t* table, uint32_t groups, uint32_t hash, const uint8_t* id,
                                  uint32_t key)
{
    const uint8_t* records = nullptr;
    uint16_t n = 0;
    if (!find_slot(table, groups, hash, &records, &n) || records == nullptr)
        return nullptr;
    for (uint16_t r = 0; r < n; ++r) {
        const uint8_t* rec = records + static_cast<std::size_t>(r) * kRecordSize;
        if (std::memcmp(rec, id, 16) == 0 && record_key(rec) == key)
            return rec;
    }
    return nullptr; // the item is there, this id and key are not
}

// When no record has the id and key: the only record of `hash`, else the only one with the key
// (the caller still checks its quantity against the game's own answer), or nullptr.
inline const uint8_t* sole_record(const uint8_t* table, uint32_t groups, uint32_t hash, uint32_t key)
{
    const uint8_t* records = nullptr;
    uint16_t n = 0;
    if (!find_slot(table, groups, hash, &records, &n) || records == nullptr || n == 0)
        return nullptr;
    if (n == 1)
        return records;
    const uint8_t* only = nullptr;
    for (uint16_t r = 0; r < n; ++r) {
        const uint8_t* rec = records + static_cast<std::size_t>(r) * kRecordSize;
        if (record_key(rec) == key) {
            if (only)
                return nullptr; // two: not sure which
            only = rec;
        }
    }
    return only;
}

} // namespace vtc
