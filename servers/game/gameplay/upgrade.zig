const std = @import("std");

const Player = @import("../store/Player.zig");
const tables = @import("../tables.zig");

//

pub const gold_id = 1;

const max_exp_items = @max(tables.character_progression.exp_item_count, tables.disc_progression.exp_item_count);

// A tier-up uses EXP items and one material set, even across multiple tiers.
pub const max_item_changes = @max(
    tables.character_progression.max_item_changes,
    tables.disc_progression.exp_item_count + tables.disc_progression.max_costs,
);

pub const ItemAmount = struct {
    id: u32,
    quantity: i32,
};

pub const Receipt = struct {
    items: [max_item_changes]ItemAmount = undefined,
    item_count: u8 = 0,
    gold: i32 = 0,
};

pub const ItemList = struct {
    entries: [max_item_changes]ItemAmount = undefined,
    len: u8 = 0,

    pub fn add(list: *ItemList, id: u32, quantity: i32) error{InvalidItems}!void {
        if (id == 0 or quantity <= 0)
            return error.InvalidItems;
        for (list.entries[0..list.len]) |*item| {
            if (item.id != id) continue;
            item.quantity = std.math.add(i32, item.quantity, quantity) catch return error.InvalidItems;
            return;
        }
        if (list.len == list.entries.len) return error.InvalidItems;
        list.entries[list.len] = .{ .id = id, .quantity = quantity };
        list.len += 1;
    }

    pub fn slice(list: *const ItemList) []const ItemAmount {
        return list.entries[0..list.len];
    }
};

pub const Costs = struct {
    items: ItemList = .{},
    gold: i32 = 0,

    pub fn addGold(costs: *Costs, gold: i32) error{InvalidItems}!void {
        if (gold < 0) return error.InvalidItems;
        costs.gold = std.math.add(i32, costs.gold, gold) catch return error.InvalidItems;
    }

    pub fn addExpGold(costs: *Costs, exp: u64, per_thousand: u32) error{InvalidItems}!void {
        const gold = std.math.divCeil(u64, exp * per_thousand, 1000) catch unreachable;
        try costs.addGold(std.math.cast(i32, gold) orelse return error.InvalidItems);
    }

    pub fn validate(costs: *const Costs, player: *const Player) error{InsufficientResources}!void {
        if (player.resourceQuantity(gold_id) < costs.gold) return error.InsufficientResources;
        for (costs.items.slice()) |item| {
            if (player.itemQuantity(item.id) < item.quantity) return error.InsufficientResources;
        }
    }

    pub fn apply(costs: *const Costs, player: *Player, receipt: *Receipt) void {
        for (costs.items.slice(), 0..) |item, index| {
            player.consumeItem(item.id, item.quantity) catch unreachable;
            receipt.items[index] = .{ .id = item.id, .quantity = -item.quantity };
        }
        receipt.item_count = costs.items.len;
        if (costs.gold != 0) player.consumeResource(gold_id, costs.gold) catch unreachable;
        receipt.gold = -costs.gold;
    }
};

/// Quick Tier-Up sends the combined EXP items, without a target tier. Refill
/// each level cap separately so an item's excess cannot fund the next tier.
pub const TierExp = struct {
    const Stack = struct { exp: u32, count: u32 };

    stacks: [max_exp_items]Stack = undefined,
    len: usize = 0,
    used: u64 = 0,

    pub fn init(items: []const ItemAmount, lookup: *const fn (u32) ?u32, costs: *Costs) error{InvalidItems}!TierExp {
        for (items) |item| try costs.items.add(item.id, item.quantity);
        var result: TierExp = .{};
        for (costs.items.slice()) |item| {
            const exp = lookup(item.id) orelse return error.InvalidItems;
            if (result.len == result.stacks.len or exp == 0) return error.InvalidItems;
            var pos = result.len;
            while (pos > 0 and result.stacks[pos - 1].exp < exp) : (pos -= 1)
                result.stacks[pos] = result.stacks[pos - 1];
            result.stacks[pos] = .{ .exp = exp, .count = @intCast(item.quantity) };
            result.len += 1;
        }
        return result;
    }

    pub fn empty(budget: *const TierExp) bool {
        for (budget.stacks[0..budget.len]) |stack| {
            if (stack.count != 0) return false;
        }
        return true;
    }

    pub fn fill(budget: *TierExp, needed: u32) error{InvalidItems}!void {
        if (needed == 0) return;
        if (budget.len == 0) return error.InvalidItems;
        // Round before choosing denominations: a 19,890 EXP gap takes one
        // 20,000 item, leaving the smaller items for the following caps.
        const unit = budget.stacks[budget.len - 1].exp;
        var missing = (std.math.divCeil(u32, needed, unit) catch unreachable) * unit;
        var smallest: ?*Stack = null;
        for (budget.stacks[0..budget.len]) |*stack| {
            const count = @min(stack.count, missing / stack.exp);
            missing -= count * stack.exp;
            stack.count -= count;
            if (stack.count != 0) smallest = stack;
        }
        if (missing != 0) {
            const last = smallest orelse return error.InvalidItems;
            last.count -= 1;
        }
        // Gold is rounded once on the actual EXP used across all tiers.
        budget.used += needed;
    }
};
