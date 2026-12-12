// vise-trailer-cash: the payment request the Luau app leaves in its own store
// (scripts/.data/vise_trailer.json, key "pay"), and the rules for taking it.
// Pure code without Windows or game calls, so the tests can run it.
#pragma once

#include <cstdint>
#include <optional>
#include <string>
#include <string_view>

namespace vtc {

struct Request {
    int64_t id = 0;     // counts up in the app; one charge per id
    int64_t amount = 0; // dollars to take from the wallet
    int64_t inv = 0;    // the player's inventory id (0.1.2; 0 when the app sent none)
    bool has_ped = false; // the player's ped handle came along (0.2.0)
    uint8_t ped[16] = {}; // its 16 bytes, as VISE hands it to scripts
    int64_t expect = -1;  // the account balance the app read (0.2.1): only a stack holding exactly this is charged
    bool credit = false;  // money back onto the account (0.3.0: a trailer sold), not taken from it
    bool dump = false;    // only list every item stack of the ped (and vehicle) in the log (0.3.6), no money
    bool has_veh = false; // a vehicle handle came along with a dump (0.3.6)
    uint8_t veh[16] = {};
};

// Whether "key": true stands inside obj.
inline bool true_field(std::string_view obj, std::string_view key)
{
    std::size_t at = 0;
    while ((at = obj.find(key, at)) != std::string_view::npos) {
        if (at > 0 && obj[at - 1] == '"' && at + key.size() < obj.size() && obj[at + key.size()] == '"') {
            std::size_t i = at + key.size() + 1;
            while (i < obj.size() && (obj[i] == ' ' || obj[i] == ':'))
                ++i;
            return obj.substr(i, 4) == "true";
        }
        at += key.size();
    }
    return false;
}

// The 16 bytes of a field ("ped", "veh") of 32 hex digits inside obj.
inline bool hex16_field(std::string_view obj, std::string_view key, uint8_t (&out)[16])
{
    std::string quoted = "\"" + std::string(key) + "\"";
    const auto at = obj.find(quoted);
    if (at == std::string_view::npos)
        return false;
    const auto after = at + quoted.size();
    auto q = obj.find('"', after);
    if (q == std::string_view::npos)
        return false;
    for (auto i = after; i < q; ++i)
        if (obj[i] != ':' && obj[i] != ' ')
            return false;
    const auto hex = obj.substr(q + 1);
    const auto nib = [](char c) -> int {
        if (c >= '0' && c <= '9') return c - '0';
        if (c >= 'a' && c <= 'f') return c - 'a' + 10;
        if (c >= 'A' && c <= 'F') return c - 'A' + 10;
        return -1;
    };
    if (hex.size() < 33 || hex[32] != '"')
        return false;
    bool any = false;
    for (int i = 0; i < 16; ++i) {
        const int hi = nib(hex[2 * i]), lo = nib(hex[2 * i + 1]);
        if (hi < 0 || lo < 0)
            return false;
        out[i] = static_cast<uint8_t>(hi * 16 + lo);
        any = any || out[i] != 0;
    }
    return any;
}

inline bool ped_field(std::string_view obj, uint8_t (&out)[16])
{
    return hex16_field(obj, "ped", out);
}

// The number after "key": inside obj, or nothing.
inline std::optional<int64_t> number_field(std::string_view obj, std::string_view key)
{
    std::size_t at = 0;
    while (true) {
        at = obj.find(key, at);
        if (at == std::string_view::npos)
            return std::nullopt;
        // the key in quotes, then a colon
        if (at > 0 && obj[at - 1] == '"' && at + key.size() < obj.size() && obj[at + key.size()] == '"')
            break;
        at += key.size();
    }
    std::size_t i = at + key.size() + 1;
    while (i < obj.size() && (obj[i] == ' ' || obj[i] == ':'))
        ++i;
    bool neg = false;
    if (i < obj.size() && obj[i] == '-') {
        neg = true;
        ++i;
    }
    if (i >= obj.size() || obj[i] < '0' || obj[i] > '9')
        return std::nullopt;
    int64_t v = 0;
    while (i < obj.size() && obj[i] >= '0' && obj[i] <= '9') {
        if (v > (INT64_MAX - 9) / 10)
            return std::nullopt;
        v = v * 10 + (obj[i] - '0');
        ++i;
    }
    // "3500.0" is fine, "3500.5" is not a whole amount
    if (i < obj.size() && obj[i] == '.') {
        ++i;
        while (i < obj.size() && obj[i] == '0')
            ++i;
        if (i < obj.size() && obj[i] >= '1' && obj[i] <= '9')
            return std::nullopt;
    }
    return neg ? -v : v;
}

// The "pay" object of the store, if there is one with an id and an amount.
inline std::optional<Request> parse_request(std::string_view json)
{
    const auto at = json.find("\"pay\"");
    if (at == std::string_view::npos)
        return std::nullopt;
    const auto open = json.find('{', at);
    if (open == std::string_view::npos)
        return std::nullopt;
    // only ':' and spaces between the key and its object
    for (auto i = at + 5; i < open; ++i)
        if (json[i] != ':' && json[i] != ' ')
            return std::nullopt;
    const auto close = json.find('}', open);
    if (close == std::string_view::npos)
        return std::nullopt;
    const auto obj = json.substr(open, close - open + 1);
    const auto id = number_field(obj, "id");
    const auto amount = number_field(obj, "amount");
    if (!id || !amount)
        return std::nullopt;
    const auto inv = number_field(obj, "inv");
    Request r{*id, *amount, inv ? *inv : 0};
    r.has_ped = ped_field(obj, r.ped);
    const auto bank = number_field(obj, "bank");
    r.expect = bank ? *bank : -1;
    r.credit = true_field(obj, "credit");
    r.dump = true_field(obj, "dump");
    r.has_veh = hex16_field(obj, "veh", r.veh);
    return r;
}

enum class Verdict { Take, AlreadyDone, TooOld, BadAmount };

constexpr int64_t kMaxAmount = 100000; // more than any trailer costs
constexpr double kMaxAgeSeconds = 15.0; // the app gives up after a few seconds

// Whether a request is charged now. last_id: the last one charged (or refused) in this run;
// age: seconds since the store was written (VISE's Luau has no clock of its own to send).
inline Verdict judge(const Request& r, int64_t last_id, double age)
{
    if (r.id == last_id)
        return Verdict::AlreadyDone;
    if (r.amount <= 0 || r.amount > kMaxAmount)
        return Verdict::BadAmount;
    if (age < -5.0 || age > kMaxAgeSeconds)
        return Verdict::TooOld;
    return Verdict::Take;
}

} // namespace vtc

namespace vtc {

// The plugin's answer to the app (0.2.2), written into the player's ped money (16 bits):
// 40000 + code * 1000 + id % 1000. Codes: 1 paid (or credited), 2 not enough on the account, 3 failed,
// 4 credited, but as cash: the account would not take it (0.3.1).
enum class Reply : int { Paid = 1, NotEnough = 2, Failed = 3, AsCash = 4 };

inline int reply_value(int64_t id, Reply code)
{
    const int64_t low = ((id % 1000) + 1000) % 1000;
    return 40000 + static_cast<int>(code) * 1000 + static_cast<int>(low);
}

} // namespace vtc
