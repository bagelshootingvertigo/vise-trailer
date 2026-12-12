// Offline tests of the payment request rules (request.hpp).
#include "cash_table.hpp"
#include "ped_cash.hpp"
#include "request.hpp"

#include <cstddef>
#include <cstdio>
#include <cstring>
#include <vector>

static int passed = 0, failed = 0;
static void check(bool ok, const char* what)
{
    if (ok)
        ++passed;
    else {
        ++failed;
        std::printf("  FAIL: %s\n", what);
    }
}

int main()
{
    using namespace vtc;
    // the store as VISE writes it: keys sorted, the save next to the request
    const char* store =
        R"({"pay":{"amount":3500,"id":7},"pay_seq":7,"save":{"next_id":8,"trailers":[{"hash":"0x7D26ACDBD3BCB481","id":4,"name":"Kleiner Anhänger"}],"version":1}})";
    auto r = parse_request(store);
    check(r && r->id == 7 && r->amount == 3500, "the request is read");
    check(r && r->inv == 0, "no inventory id: 0");
    auto ri = parse_request(R"({"pay":{"amount":2500,"id":3,"inv":104}})");
    check(ri && ri->inv == 104 && ri->id == 3, "the inventory id is read");
    check(!parse_request(R"({"pay_seq":7,"save":{"next_id":8}})"), "no request: nothing");
    check(!parse_request(R"({"pay":{"amount":3500}})"), "no id: nothing");
    auto f = parse_request(R"({"pay":{"amount":1500.0,"id":2.0}})");
    check(f && f->amount == 1500 && f->id == 2, "whole numbers written as 1500.0");
    check(reply_value(5, Reply::AsCash) == 44005, "answer 4: credited as cash");
    const auto du = parse_request(
        R"({"pay":{"amount":1,"dump":true,"id":12,"ped":"0102030405060708090a0b0c0d0e0f10","veh":"a0a1a2a3a4a5a6a7a8a9aaabacadaeaf"}})");
    check(du && du->dump && du->has_ped && du->has_veh && du->veh[0] == 0xA0 && du->veh[15] == 0xAF && du->ped[0] == 1 && !du->credit,
          "0.3.6: a list request with the player's ped and a vehicle");
    const auto nd = parse_request(R"({"pay":{"amount":1,"id":13,"ped":"0102030405060708090a0b0c0d0e0f10"}})");
    check(nd && !nd->dump && !nd->has_veh, "no dump field: a payment, no vehicle");
    const auto cr = parse_request(R"({"pay":{"amount":6400,"credit":true,"id":9}})");
    check(cr && cr->credit && cr->amount == 6400, "money back: credit true");
    const auto cf = parse_request(R"({"pay":{"amount":6400,"credit":false,"id":9}})");
    check(cf && !cf->credit, "credit false: a payment");
    check(f && !f->credit, "no credit field: a payment");
    const auto cn = parse_request(R"({"pay":{"amount":6400,"credited":true,"id":9}})");
    check(cn && !cn->credit, "another key ending in credit is not it");
    check(!parse_request(R"({"pay":{"amount":1500.5,"id":2}})"), "no half dollars");
    check(!parse_request(R"({"pay":"x","save":{"amount":1,"id":1}})"), "the object must follow the key");
    check(!parse_request(R"({"pay":{"amountx":5,"id":1}})"), "a longer key is not the amount");

    const Request ok{7, 3500};
    check(judge(ok, -1, 0.3) == Verdict::Take, "fresh: taken");
    check(judge(ok, 7, 0.3) == Verdict::AlreadyDone, "once per id");
    check(judge(ok, -1, 16.0) == Verdict::TooOld, "written more than 15 s ago: not taken");
    check(judge(ok, -1, -10.0) == Verdict::TooOld, "a file time far ahead: not taken");
    check(judge(Request{8, 0}, -1, 0.0) == Verdict::BadAmount, "nothing to take");
    check(judge(Request{8, -5}, -1, 0.0) == Verdict::BadAmount, "never adds money");
    check(judge(Request{8, 100001}, -1, 0.0) == Verdict::BadAmount, "not more than any trailer costs");


    // the inventory's item table (cash_table.hpp): built by hand as the game lays it out
    {
        constexpr uint32_t kCash = 0x7C407083u;
        constexpr uint32_t kKey = 0xF8248DC6u;
        const uint32_t groups = 4;
        std::vector<uint8_t> table(groups * kGroupSize, 0x80); // all empty
        uint8_t id[16];
        for (int i = 0; i < 16; ++i)
            id[i] = static_cast<uint8_t>(0x30 + i);
        // two records: another id first, then the wallet's
        alignas(16) uint8_t records[2 * kRecordSize] = {};
        std::memcpy(records, id, 16);
        records[0] ^= 1;
        std::memcpy(records + 0x10, &kKey, 4);
        std::memcpy(records + kRecordSize, id, 16);
        std::memcpy(records + kRecordSize + 0x10, &kKey, 4);
        const int64_t cash = 20000;
        std::memcpy(records + kRecordSize + kRecordQuantity, &cash, 8);
        // the home group of the cash hash is full of others: probing goes on to the next
        const uint32_t home = (kCash >> 7) & (groups - 1);
        uint8_t* hg = table.data() + home * kGroupSize;
        for (int i = 0; i < 16; ++i) {
            hg[i] = static_cast<uint8_t>(kCash & 0x7F); // same control byte, other hashes
            const uint32_t other = kCash + 0x1000u * (i + 1);
            std::memcpy(hg + 0x10 + i * kSlotSize, &other, 4);
        }
        uint8_t* ng = table.data() + ((home + 1) & (groups - 1)) * kGroupSize;
        ng[5] = static_cast<uint8_t>(kCash & 0x7F);
        uint8_t* slot = ng + 0x10 + 5 * kSlotSize;
        std::memcpy(slot, &kCash, 4);
        const uint8_t* rp = records;
        std::memcpy(slot + 8, &rp, sizeof(rp));
        const uint16_t n = 2;
        std::memcpy(slot + 0x10, &n, 2);

        const uint8_t* rec = find_record(table.data(), groups, kCash, id, kKey);
        int64_t got = 0;
        if (rec)
            std::memcpy(&got, rec + kRecordQuantity, 8);
        check(rec == records + kRecordSize && got == 20000, "the wallet's record, past a full group, by id and key");
        check(find_record(table.data(), groups, kCash, id, kKey + 1) == nullptr, "another key: none");
        uint8_t other_id[16];
        std::memcpy(other_id, id, 16);
        other_id[15] ^= 0xFF;
        check(find_record(table.data(), groups, kCash, other_id, kKey) == nullptr, "another id: none");
        check(find_record(table.data(), groups, 0x12345678u, id, kKey) == nullptr, "an item not there: none");
        check(find_record(table.data(), 3, kCash, id, kKey) == nullptr, "a group count not a power of two: none");
        check(find_record(nullptr, groups, kCash, id, kKey) == nullptr, "no table: none");
        check(sole_record(table.data(), groups, kCash, kKey + 1) == nullptr, "no record with the key: none");
        uint32_t other_key = kKey + 7;
        std::memcpy(records + 0x10, &other_key, 4);
        check(sole_record(table.data(), groups, kCash, kKey) == records + kRecordSize, "two records, one with the key: that one");
        std::memcpy(records + 0x10, &kKey, 4);
        check(sole_record(table.data(), groups, kCash, kKey) == nullptr, "two records with the key: not sure, none");
    }


    // the ped handle in the request (0.2.0)
    {
        auto rp = parse_request(
            R"({"pay":{"amount":2500,"id":4,"inv":7,"ped":"504c415945522d5045442d3030303031"}})");
        check(rp && rp->has_ped && std::memcmp(rp->ped, "PLAYER-PED-00001", 16) == 0 && rp->inv == 7,
              "the ped's 16 bytes from hex");
        auto rn = parse_request(R"({"pay":{"amount":2500,"id":4}})");
        check(rn && !rn->has_ped, "no ped: none");
        auto rs = parse_request(R"({"pay":{"amount":2500,"id":4,"ped":"504c4159"}})");
        check(rs && !rs->has_ped, "a short ped: none");
        auto rz = parse_request(R"({"pay":{"amount":2500,"id":4,"ped":"00000000000000000000000000000000"}})");
        check(rz && !rz->has_ped, "a ped of zeros: none");
    }

    // the cash stacks of a ped's inventory (ped_cash.hpp), on tables built by hand
    {
        const auto reader = [](uintptr_t a, void* d, std::size_t n) {
            std::memcpy(d, reinterpret_cast<const void*>(a), n);
            return true;
        };
        struct Def { uint64_t pad; uint32_t hash; } cash_def{ 0, kCashHash }, other_def{ 0, 0x11111111u };
        struct Item { uint8_t pad[0x18]; int64_t qty; uint8_t pad2[0x18]; const void* def; uint32_t key; };
        static_assert(offsetof(Item, qty) == 0x18 && offsetof(Item, def) == 0x38 && offsetof(Item, key) == 0x40);
        Item wallet{ {}, 15000, {}, &cash_def, kWalletKey };
        Item wallet2{ {}, 5000, {}, &cash_def, kWalletKey };
        Item stash{ {}, 900, {}, &cash_def, 0x12345678u };
        Item gun{ {}, 1, {}, &other_def, kWalletKey };
        std::vector<uint8_t> table(2 * kItemGroupSize, 0x80);
        const auto put = [&](int g, int i, const Item* it, uint8_t idbyte) {
            uint8_t* grp = table.data() + g * kItemGroupSize;
            grp[i] = 0x11;
            uint8_t* slot = grp + 0x10 + i * kItemSlotSize;
            std::memset(slot, idbyte, 16);
            std::memcpy(slot + 0x10, &it, sizeof(it));
        };
        put(0, 3, &stash, 0xA1);
        put(0, 9, &gun, 0xA2);
        put(1, 0, &wallet, 0xA3);
        put(1, 15, &wallet2, 0xA4);
        // an inventory with its table in its inner object
        struct Inner { uint8_t pad[0x60]; uint32_t groups; uint32_t pad2; const uint8_t* table; } inner{ {}, 2, 0, table.data() };
        static_assert(offsetof(Inner, groups) == 0x60 && offsetof(Inner, table) == 0x68);
        struct Inv { uint8_t pad[0x10]; const Inner* inner; const uint8_t* none; } inv{ {}, &inner, nullptr };
        CashPlace places[8];
        int n = scan_inventory(reinterpret_cast<uintptr_t>(&inv), reader, places, 0, 8);
        check(n == 3, "three cash stacks, the gun not");
        int64_t total = 0;
        const int w = wallet_first(places, n, total);
        check(w == 2 && total == 20000, "two of them in the wallet, $20000");
        check(places[0].qty == 15000 && places[0].id[0] == 0xA3 && places[0].inv == reinterpret_cast<uintptr_t>(&inv),
              "the first wallet stack with its id and inventory");
        check(places[2].key == 0x12345678u && places[2].qty == 900, "the other stack after the wallet's");
        n = scan_inventory(reinterpret_cast<uintptr_t>(&inv), reader, places, n, 8);
        check(n == 3, "a stack seen twice counts once");
        check(scan_cash(0, reinterpret_cast<uintptr_t>(table.data()), 0, reader, places, 0, 8) == 0 &&
                  scan_cash(0, reinterpret_cast<uintptr_t>(table.data()), kMaxGroups + 1, reader, places, 0, 8) == 0,
              "no groups or too many: nothing");
        check(scan_cash(0, reinterpret_cast<uintptr_t>(table.data()), 2, reader, places, 0, 2) == 2, "stops at max");
        // the account: only the stack holding exactly what the app read (0.2.1)
        n = scan_inventory(reinterpret_cast<uintptr_t>(&inv), reader, places, 0, 8);
        check(pick_account(places, n, 900) == 0 && places[0].qty == 900 && places[0].key == 0x12345678u,
              "the stack with the account's balance, put first");
        check(pick_account(places, n, 5000) == 2 && places[0].qty == 5000 && places[2].qty == 900, "a later stack swapped to the front");
        check(pick_account(places, n, 1234) == -1, "no stack with the balance: none");
        check(pick_account(places, n, -1) == -1, "no balance from the app: none");
        wallet2.qty = 15000;
        n = scan_inventory(reinterpret_cast<uintptr_t>(&inv), reader, places, 0, 8);
        check(pick_account(places, n, 15000) == -1, "two stacks with the balance: not sure, none");
        auto rb = parse_request(R"({"pay":{"amount":2500,"bank":12187,"id":4}})");
        check(rb && rb->expect == 12187, "the account balance from the request");
        check(parse_request(R"({"pay":{"amount":2500,"id":4}})")->expect == -1, "no balance: -1");
    }


    // the Buckme account: the two stacks seen in game, largest first (0.2.2)
    {
        CashPlace ps[6];
        const uint32_t keys[6] = { 0x937A1270u, 0x006854CFu, 0x81CC2559u, 0x788D0627u, 0xCE548CF5u, 0xF8248DC6u };
        const int64_t qty[6] = { 5000, 13176, 80780, 95000, 19305, 7687 };
        for (int i = 0; i < 6; ++i) {
            ps[i].key = keys[i];
            ps[i].qty = qty[i];
        }
        int64_t total = 0;
        const int k = pick_keys(ps, 6, kAccountKeys, 2, total);
        check(k == 2 && total == 93956, "the account: two stacks, $93,956 as the game showed");
        check(ps[0].qty == 80780 && ps[1].qty == 13176, "the larger stack first");
        check(ps[2].qty == 5000 && ps[5].qty == 7687, "the others after, in their order");
        check(pick_keys(ps + 2, 4, kAccountKeys, 2, total) == 0 && total == 0, "no account stack: none, $0");
    }

    // the answer in the ped money (0.2.2)
    {
        check(reply_value(12, Reply::Paid) == 41012, "paid, request 12");
        check(reply_value(1007, Reply::NotEnough) == 42007, "not enough, request 1007");
        check(reply_value(999, Reply::Failed) == 43999 && reply_value(999, Reply::Failed) <= 65535,
              "failed, request 999: fits the game's 16 bits");
    }

    std::printf("plugin: %d passed, %d failed\n", passed, failed);
    return failed == 0 ? 0 : 1;
}
