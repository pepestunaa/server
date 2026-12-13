const std = @import("std");

const missions = @import("missions.zig");
const Mutation = @import("mutation.zig");
const Player = @import("../store/Player.zig");
const progression = @import("upgrade.zig");
const tables = @import("../tables.zig");

//

pub const Error = error{
    InvalidDisc,
    InvalidItems,
    LevelCapReached,
    LevelNotReached,
    MaximumPhaseReached,
    MaximumStarReached,
    PlayerLevelNotMet,
    InsufficientResources,
};

pub const ItemAmount = progression.ItemAmount;
pub const ItemList = progression.ItemList;
pub const Receipt = progression.Receipt;

pub fn strengthen(
    mutation: *Mutation,
    disc_id: u32,
    items: []const ItemAmount,
    receipt: *Receipt,
) Error!void {
    receipt.* = .{};
    if (items.len == 0 or items.len > tables.disc_progression.exp_item_count)
        return error.InvalidItems;

    const player = mutation.read();
    const definition = tables.disc.definition(disc_id) orelse
        return error.InvalidDisc;
    const disc = ownedDiscConst(player, disc_id) orelse
        return error.InvalidDisc;
    const old_level = @intFromEnum(disc.level);
    const cap = tables.disc_progression.phaseCap(definition.rarity, @intFromEnum(disc.phase)) orelse
        return error.InvalidDisc;
    if (@intFromEnum(disc.level) >= cap.level)
        return error.LevelCapReached;

    var costs: progression.Costs = .{};
    var total_exp: u64 = 0;
    for (items) |item| {
        try costs.items.add(item.id, item.quantity);
        const item_exp = tables.disc_progression.expItem(item.id) orelse
            return error.InvalidItems;
        total_exp = std.math.add(
            u64,
            total_exp,
            std.math.mul(u64, item_exp, @as(u64, @intCast(item.quantity))) catch
                return error.InvalidItems,
        ) catch
            return error.InvalidItems;
    }
    var level: u16 = @intFromEnum(disc.level);
    var exp: u32 = @intFromEnum(disc.exp);
    var remaining_exp = total_exp;
    while (level < cap.level and remaining_exp != 0) {
        const needed = tables.disc_progression.strengthenCost(definition.strengthen_group, level + 1) orelse
            return error.InvalidDisc;
        const missing = needed - exp;
        if (remaining_exp < missing) {
            exp += @intCast(remaining_exp);
            remaining_exp = 0;
        } else {
            remaining_exp -= missing;
            level += 1;
            exp = 0;
        }
    }

    const gold_factor = tables.disc_progression.strengthenGoldPer1000Exp(definition.rarity) orelse
        return error.InvalidDisc;
    try costs.addExpGold(total_exp - remaining_exp, gold_factor);
    try costs.validate(player);

    const writable = mutation.modify(.{
        .discs = true,
    });
    const writable_disc = ownedDisc(writable, disc_id) orelse unreachable;
    costs.apply(writable, receipt);
    writable_disc.level = @enumFromInt(level);
    writable_disc.exp = @enumFromInt(exp);

    const gained_levels = @as(u32, level) - old_level;
    if (gained_levels != 0)
        missions.trigger(mutation, .disc_strengthen, gained_levels, 0);
}

pub fn promote(mutation: *Mutation, disc_id: u32, receipt: *Receipt) Error!void {
    return promoteAuto(mutation, disc_id, &.{}, receipt);
}

pub fn promoteAuto(
    mutation: *Mutation,
    disc_id: u32,
    items: []const ItemAmount,
    receipt: *Receipt,
) Error!void {
    receipt.* = .{};
    const player = mutation.read();
    const definition = tables.disc.definition(disc_id) orelse
        return error.InvalidDisc;
    const disc = ownedDiscConst(player, disc_id) orelse
        return error.InvalidDisc;
    const old_level = @intFromEnum(disc.level);
    var level = old_level;
    var exp = @intFromEnum(disc.exp);
    var phase = @intFromEnum(disc.phase);
    var cap = tables.disc_progression.phaseCap(definition.rarity, phase) orelse
        return error.InvalidDisc;
    var costs: progression.Costs = .{};
    var budget = try progression.TierExp.init(items, tables.disc_progression.expItem, &costs);
    while (true) {
        if (level < cap.level and budget.empty()) return error.LevelNotReached;
        var needed: u32 = 0;
        while (level < cap.level) {
            level += 1;
            const step = tables.disc_progression.strengthenCost(definition.strengthen_group, level) orelse
                return error.InvalidDisc;
            needed += step - exp;
            exp = 0;
        }
        try budget.fill(needed);

        phase += 1;
        cap = tables.disc_progression.phaseCap(definition.rarity, phase) orelse
            return error.MaximumPhaseReached;
        if (@intFromEnum(player.basic.level) < cap.player_level) return error.PlayerLevelNotMet;
        const cost = tables.disc_progression.promotion(definition.promote_group, phase) orelse
            return error.MaximumPhaseReached;
        try costs.addGold(cost.gold);
        for (cost.costs[0..cost.cost_count]) |item| try costs.items.add(item.item_id, item.quantity);
        if (budget.empty()) break;
    }
    const gold_factor = tables.disc_progression.strengthenGoldPer1000Exp(definition.rarity) orelse
        return error.InvalidDisc;
    try costs.addExpGold(budget.used, gold_factor);
    try costs.validate(player);

    const writable = mutation.modify(.{
        .discs = true,
    });
    costs.apply(writable, receipt);
    const writable_disc = ownedDisc(writable, disc_id).?;
    writable_disc.level = @enumFromInt(level);
    writable_disc.exp = @enumFromInt(exp);
    writable_disc.phase = @enumFromInt(phase);
    missions.trigger(mutation, .disc_strengthen, level - old_level, 0);
}

pub fn limitBreak(mutation: *Mutation, disc_id: u32, quantity: u32, receipt: *Receipt) Error!void {
    receipt.* = .{};
    const player = mutation.read();
    const definition = tables.disc.definition(disc_id) orelse
        return error.InvalidDisc;
    const disc = ownedDiscConst(player, disc_id) orelse
        return error.InvalidDisc;
    const current_star: u8 = @intFromEnum(disc.star);
    const target_star = std.math.add(u32, current_star, quantity) catch
        return error.MaximumStarReached;
    if (quantity == 0 or target_star > tables.disc_progression.max_star)
        return error.MaximumStarReached;
    const cost = std.math.cast(i32, quantity) orelse
        return error.MaximumStarReached;
    if (player.itemQuantity(definition.transform_item_id) < cost)
        return error.InsufficientResources;

    const writable = mutation.modify(.{
        .discs = true,
    });
    writable.consumeItem(definition.transform_item_id, cost) catch unreachable;
    receipt.items[0] = .{ .id = definition.transform_item_id, .quantity = -cost };
    receipt.item_count = 1;
    ownedDisc(writable, disc_id).?.star = @enumFromInt(target_star);
}

fn ownedDisc(player: *Player, id: u32) ?*Player.Disc {
    for (player.discs.entries[0..player.discs.len]) |*disc| {
        if (disc.id == id)
            return disc;
    }

    return null;
}

fn ownedDiscConst(player: *const Player, id: u32) ?*const Player.Disc {
    for (player.discs.slice()) |*disc| {
        if (disc.id == id)
            return disc;
    }

    return null;
}
