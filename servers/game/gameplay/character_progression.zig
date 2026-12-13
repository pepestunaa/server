const std = @import("std");
const Allocator = std.mem.Allocator;

const Player = @import("../store/Player.zig");
const TalentIndex = Player.Character.TalentNodes.Index;

const missions = @import("missions.zig");
const Mutation = @import("mutation.zig");
const progression = @import("upgrade.zig");
const tables = @import("../tables.zig");

//

// `CharacterAdvance` currently provides advancement requirements and costs
// only, the table has no reward fields (at least yet).

pub const max_talent_changes = tables.character_progression.max_talent_changes;

pub const Error = error{
    InvalidCharacter,
    InvalidItems,
    InvalidTalent,
    LevelCapReached,
    MaximumReached,
    ConditionsNotMet,
    PlayerLevelNotMet,
    InsufficientResources,
    TalentAlreadyUnlocked,
    TalentGroupLocked,
    TalentGroupComplete,
} || Allocator.Error;

pub const ItemAmount = progression.ItemAmount;
pub const ItemList = progression.ItemList;

pub const Receipt = struct {
    progression: progression.Receipt = .{},
    unlocked_advance_skin: bool = false,
};

pub const TalentReceipt = struct {
    cost: ItemAmount = .{ .id = 0, .quantity = 0 },
    nodes: [max_talent_changes]u32 = undefined,
    node_count: u8 = 0,
    key_talent_id: u32 = 0,

    pub fn slice(receipt: *TalentReceipt) []u32 {
        return receipt.nodes[0..receipt.node_count];
    }
};

pub fn upgrade(
    mutation: *Mutation,
    character_id: u32,
    items: []const ItemAmount,
    receipt: *Receipt,
) Error!void {
    receipt.* = .{};
    if (items.len == 0 or items.len > tables.character_progression.exp_item_count)
        return error.InvalidItems;

    const player = mutation.read();
    const character = player.characters.get(character_id) orelse
        return error.InvalidCharacter;
    const old_level = character.level();
    const cap = tables.character_progression.levelCap(@intCast(character.advance())) orelse
        return error.InvalidCharacter;
    if (character.level() >= cap)
        return error.LevelCapReached;

    var costs: progression.Costs = .{};
    var total_exp: u64 = 0;
    for (items) |item| {
        try costs.items.add(item.id, item.quantity);
        const item_exp = tables.character_progression.expItem(item.id) orelse
            return error.InvalidItems;
        total_exp = std.math.add(
            u64,
            total_exp,
            std.math.mul(u64, item_exp, @intCast(item.quantity)) catch
                return error.InvalidItems,
        ) catch
            return error.InvalidItems;
    }
    var level: u8 = @intCast(character.level());
    var exp: u32 = character.exp();
    var remaining_exp = total_exp;
    while (level < cap and remaining_exp != 0) {
        const needed = tables.character_progression.levelCost(level + 1) orelse
            return error.InvalidCharacter;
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

    try costs.addExpGold(total_exp - remaining_exp, tables.character_progression.level_gold_per_1000_exp);
    try costs.validate(player);

    const writable = mutation.modify(.{
        .characters = true,
    });
    const writable_character = writable.characters.getMut(character_id) orelse unreachable;
    costs.apply(writable, &receipt.progression);
    writable_character.bits.level = @enumFromInt(level);
    writable_character.bits.exp = @enumFromInt(exp);

    const gained_levels = @as(u32, level) - old_level;
    if (gained_levels != 0)
        missions.trigger(mutation, .character_upgrade, gained_levels, 0);
}

pub fn advance(
    mutation: *Mutation,
    allocator: Allocator,
    character_id: u32,
    receipt: *Receipt,
) Error!void {
    return advanceAuto(mutation, allocator, character_id, &.{}, receipt);
}

pub fn advanceAuto(
    mutation: *Mutation,
    allocator: Allocator,
    character_id: u32,
    items: []const ItemAmount,
    receipt: *Receipt,
) Error!void {
    receipt.* = .{};
    const definition = tables.character_progression.character(character_id) orelse
        return error.InvalidCharacter;
    const player = mutation.read();
    const character = player.characters.get(character_id) orelse
        return error.InvalidCharacter;
    const old_level = character.level();
    var level: u8 = @intCast(old_level);
    var exp = character.exp();
    var tier: u8 = @intCast(character.advance());
    var costs: progression.Costs = .{};
    var budget = try progression.TierExp.init(items, tables.character_progression.expItem, &costs);
    while (true) {
        const cap = tables.character_progression.levelCap(tier) orelse return error.InvalidCharacter;
        if (level < cap and budget.empty()) return error.ConditionsNotMet;
        var needed: u32 = 0;
        while (level < cap) {
            level += 1;
            const step = tables.character_progression.levelCost(level) orelse return error.InvalidCharacter;
            needed += step - exp;
            exp = 0;
        }
        try budget.fill(needed);

        tier += 1;
        const required = tables.character_progression.advanceRequiredPlayerLevel(tier) orelse
            return error.MaximumReached;
        if (@intFromEnum(player.basic.level) < required) return error.PlayerLevelNotMet;
        const cost = tables.character_progression.advance(definition.advance_materials, tier) orelse
            return error.MaximumReached;
        try costs.addGold(cost.gold);
        for (cost.costs[0..cost.cost_count]) |item| try costs.items.add(item.item_id, item.quantity);
        if (budget.empty()) break;
    }
    try costs.addExpGold(budget.used, tables.character_progression.level_gold_per_1000_exp);
    try costs.validate(player);

    const writable = mutation.modify(.{
        .characters = true,
    });
    const writable_character = writable.characters.getMut(character_id) orelse unreachable;
    if (tier >= definition.advance_skin_unlock_level) {
        receipt.unlocked_advance_skin = try writable.unlockAdvanceSkin(allocator, character_id);
        if (receipt.unlocked_advance_skin)
            mutation.recordHandbookType(tables.handbook.skin_type);
    }

    costs.apply(writable, &receipt.progression);
    writable_character.bits.level = @enumFromInt(level);
    writable_character.bits.exp = @enumFromInt(exp);
    writable_character.bits.advance = @enumFromInt(tier);
    missions.trigger(mutation, .character_upgrade, level - old_level, 0);
}

pub fn upgradeSkill(
    mutation: *Mutation,
    character_id: u32,
    skill: Player.Character.Skill,
    receipt: *Receipt,
) Error!void {
    receipt.* = .{};
    const definition = tables.character_progression.character(character_id) orelse
        return error.InvalidCharacter;
    const player = mutation.read();
    const character = player.characters.get(character_id) orelse
        return error.InvalidCharacter;
    const current_level = character.skillLevel(skill);
    const target_level = std.math.add(u8, current_level, 1) catch
        return error.MaximumReached;
    const cost = tables.character_progression.skillUpgrade(definition.skill_materials, target_level) orelse
        return error.MaximumReached;
    if (character.advance() < cost.required_advance)
        return error.ConditionsNotMet;
    var costs: progression.Costs = .{};
    try costs.addGold(cost.gold);
    for (cost.costs[0..cost.cost_count]) |item| try costs.items.add(item.item_id, item.quantity);
    try costs.validate(player);

    const writable = mutation.modify(.{
        .characters = true,
    });
    costs.apply(writable, &receipt.progression);
    writable.characters.getMut(character_id).?.setSkillLevel(skill, target_level);
}

pub fn unlockTalentGroup(mutation: *Mutation, group_id: u32, receipt: *TalentReceipt) Error!void {
    receipt.* = .{};
    const group = tables.character_progression.talentGroup(group_id) orelse
        return error.InvalidTalent;
    const definition = tables.character_progression.character(group.character_id) orelse
        return error.InvalidCharacter;
    const player = mutation.read();
    const character = player.characters.get(group.character_id) orelse
        return error.InvalidCharacter;
    try validateTalentGroup(character, &group);

    const group_talents = tables.character_progression.talents(&group);
    var unlocked_count: u8 = 0;
    for (group_talents) |talent| {
        if (talent.kind == 2 and character.hasTalent(TalentIndex.fromInt(talent.index)))
            unlocked_count += 1;
    }
    if (unlocked_count >= group.node_limit) {
        const key = tables.character_progression.talent(group.key_talent_id) orelse
            return error.InvalidTalent;
        if (character.hasTalent(TalentIndex.fromInt(key.index)))
            return error.TalentGroupComplete;
        const writable = mutation.modify(.{ .characters = true });
        std.debug.assert(activateCore(
            writable.characters.getMut(group.character_id).?,
            &group,
            receipt,
        ));

        return;
    }

    const fragments_per_node = tables.character_progression.fragmentsPerTalentNode(definition.grade) orelse
        return error.InvalidCharacter;
    const available = player.itemQuantity(definition.fragments_id);
    if (available < fragments_per_node)
        return error.InsufficientResources;
    const unlock_count: u8 = @intCast(@min(
        @divFloor(available, fragments_per_node),
        group.node_limit - unlocked_count,
    ));
    if (unlock_count == 0)
        return error.InsufficientResources;

    const writable = mutation.modify(.{
        .characters = true,
    });
    const writable_character = writable.characters.getMut(group.character_id) orelse unreachable;
    for (group_talents) |talent| {
        if (receipt.node_count == unlock_count or talent.kind != 2 or writable_character.hasTalent(TalentIndex.fromInt(talent.index)))
            continue;
        if (!writable_character.setTalent(TalentIndex.fromInt(talent.index))) unreachable;
        receipt.nodes[receipt.node_count] = talent.id;
        receipt.node_count += 1;
    }
    const consumed = fragments_per_node * unlock_count;
    writable.consumeItem(definition.fragments_id, consumed) catch unreachable;
    receipt.cost = .{ .id = definition.fragments_id, .quantity = -consumed };
    _ = activateCore(writable_character, &group, receipt);
    writable_character.talent_background = group.background;
}

pub fn unlockTalent(mutation: *Mutation, talent_id: u32, receipt: *TalentReceipt) Error!void {
    receipt.* = .{};
    const talent = tables.character_progression.talent(talent_id) orelse
        return error.InvalidTalent;
    if (talent.kind != 2)
        return error.InvalidTalent;
    const group = tables.character_progression.talentGroup(talent.group_id) orelse
        return error.InvalidTalent;
    const definition = tables.character_progression.character(group.character_id) orelse
        return error.InvalidCharacter;
    const player = mutation.read();
    const character = player.characters.get(group.character_id) orelse
        return error.InvalidCharacter;
    try validateTalentGroup(character, &group);
    if (character.hasTalent(TalentIndex.fromInt(talent.index)))
        return error.TalentAlreadyUnlocked;

    var unlocked_count: u8 = 0;
    for (tables.character_progression.talents(&group)) |entry| {
        if (entry.kind == 2 and character.hasTalent(TalentIndex.fromInt(entry.index)))
            unlocked_count += 1;
    }
    if (unlocked_count >= group.node_limit)
        return error.TalentGroupComplete;

    const fragments = tables.character_progression.fragmentsPerTalentNode(definition.grade) orelse
        return error.InvalidCharacter;
    if (player.itemQuantity(definition.fragments_id) < fragments)
        return error.InsufficientResources;

    const writable = mutation.modify(.{
        .characters = true,
    });
    const writable_character = writable.characters.getMut(group.character_id) orelse unreachable;
    writable.consumeItem(definition.fragments_id, fragments) catch unreachable;
    if (!writable_character.setTalent(TalentIndex.fromInt(talent.index))) unreachable;
    receipt.cost = .{ .id = definition.fragments_id, .quantity = -fragments };
    receipt.nodes[0] = talent.id;
    receipt.node_count = 1;
    _ = activateCore(writable_character, &group, receipt);
}

pub fn setSkin(mutation: *Mutation, character_id: u32, skin_id: u32) Error!void {
    const definition = tables.character_progression.character(character_id) orelse
        return error.InvalidCharacter;
    const player = mutation.read();
    const character = player.characters.get(character_id) orelse
        return error.InvalidCharacter;

    if (skin_id == definition.default_skin_id) {
        // The base skin comes with the Trekker itself.
    } else if (skin_id == definition.advance_skin_id) {
        if (character.advance() < definition.advance_skin_unlock_level)
            return error.ConditionsNotMet;
    } else {
        // Every further skin is unlocked through its type-1 Gallery entry,
        // which is also the ownership the client equips skins against.
        const entry = tables.handbook.skin(skin_id) orelse
            return error.ConditionsNotMet;
        if (entry.character_id != character_id or !player.hasHandbook(entry.id))
            return error.ConditionsNotMet;
    }
    if (character.skin == skin_id)
        return;
    mutation.modify(.{ .characters = true }).characters.getMut(character_id).?.skin = skin_id;
}

pub fn setTalentBackground(mutation: *Mutation, character_id: u32, group_id: u32) Error!void {
    if (group_id == 0) {
        const character = mutation.read().characters.get(character_id) orelse
            return error.InvalidCharacter;
        if (character.talent_background != 0)
            mutation.modify(.{ .characters = true }).characters.getMut(character_id).?.talent_background = 0;

        return;
    }

    const group = tables.character_progression.talentGroup(group_id) orelse
        return error.InvalidTalent;
    const character = mutation.read().characters.get(group.character_id) orelse
        return error.InvalidCharacter;
    const key = tables.character_progression.talent(group.key_talent_id) orelse
        return error.InvalidTalent;
    if (!character.hasTalent(TalentIndex.fromInt(key.index)))
        return error.TalentGroupLocked;
    if (character.talent_background != group.background)
        mutation.modify(.{ .characters = true }).characters.getMut(group.character_id).?.talent_background = group.background;
}

fn validateTalentGroup(character: *const Player.Character, group: *const tables.character_progression.TalentGroup) Error!void {
    if (group.previous_group == 0)
        return;
    const previous = tables.character_progression.talentGroup(group.previous_group) orelse
        return error.InvalidTalent;
    const key = tables.character_progression.talent(previous.key_talent_id) orelse
        return error.InvalidTalent;
    if (!character.hasTalent(TalentIndex.fromInt(key.index)))
        return error.TalentGroupLocked;
}

fn activateCore(
    character: *Player.Character,
    group: *const tables.character_progression.TalentGroup,
    receipt: *TalentReceipt,
) bool {
    var ordinary_count: u8 = 0;
    for (tables.character_progression.talents(group)) |talent| {
        if (talent.kind == 2 and character.hasTalent(TalentIndex.fromInt(talent.index)))
            ordinary_count += 1;
    }
    if (ordinary_count < group.node_limit)
        return false;

    const key = tables.character_progression.talent(group.key_talent_id) orelse unreachable;
    if (!character.setTalent(TalentIndex.fromInt(key.index)))
        return false;
    receipt.nodes[receipt.node_count] = key.id;
    receipt.node_count += 1;
    receipt.key_talent_id = key.id;
    character.talent_background = group.background;

    return true;
}
