const std = @import("std");
const Allocator = std.mem.Allocator;

const achievement = @import("achievement.zig");
const lineup_tutorial = @import("lineup_tutorial.zig");
const missions = @import("missions.zig");
const Mutation = @import("mutation.zig");
const research_project = @import("research_project.zig");

//

pub const Changes = struct {
    achievements: achievement.ChangeSet = .{},
    lineup_tutorial: lineup_tutorial.Changes = .{},
    missions: missions.Changes = .{},
    research_project: research_project.ChangeSet = .{},
};

/// Reconciles every derived system affected by this request. Protocol
/// notifications are built separately from the returned change sets.
pub fn finalize(
    mutation: *Mutation,
    allocator: Allocator,
    now: i64,
    changes: *Changes,
) Allocator.Error!void {
    changes.* = .{};

    if (mutation.invalidates(.acquisitions))
        try achievement.refreshCollection(
            mutation,
            allocator,
            now,
            &changes.achievements,
        );
    if (mutation.invalidates(.characters) or mutation.invalidates(.discs))
        try achievement.refreshProgression(
            mutation,
            allocator,
            now,
            &changes.achievements,
        );
    if (mutation.invalidates(.client_reports))
        try achievement.applyClientReports(
            mutation,
            allocator,
            now,
            &changes.achievements,
        );

    if (mutation.invalidates(.acquisitions) or
        mutation.invalidates(.characters) or
        mutation.invalidates(.discs) or
        mutation.invalidates(.tutorials))
    {
        lineup_tutorial.refresh(mutation.player, &changes.lineup_tutorial);
    }

    if (mutation.invalidates(.research_project) or
        mutation.invalidates(.tower_growth))
        try research_project.reconcile(
            mutation,
            allocator,
            &changes.research_project,
        );

    missions.collectMissionChanges(mutation, &changes.missions);
    mutation.finish();
}

//

test "finalization ignores progression families unrelated to the mutation" {
    const testing = std.testing;
    const Player = @import("../store/Player.zig");

    var player = Player.init(1);
    defer player.deinit(testing.allocator);
    try research_project.initialize(&player, testing.allocator);

    var mutation: Mutation = .init(&player);
    mutation.modify(.{}).basic.head_icon = 999;
    var changes: Changes = .{};
    try finalize(&mutation, testing.allocator, 1, &changes);

    try testing.expect(mutation.isFinalized());
    try testing.expectEqual(@as(usize, 0), changes.achievements.len);
    try testing.expectEqual(@as(usize, 0), changes.lineup_tutorial.len);
    try testing.expectEqual(@as(usize, 0), changes.missions.len);
    try testing.expectEqual(@as(usize, 0), changes.research_project.len);
}

test "card acquisition carries all derived progression through finalization" {
    const testing = std.testing;
    const Player = @import("../store/Player.zig");
    const reward = @import("reward.zig");
    const tables = @import("../tables.zig");

    var player = Player.init(1);
    defer player.deinit(testing.allocator);
    const card_id = tables.gacha.newbieGachaPool(.b_trekker)[0].goods_id;
    const cards = [_]tables.gacha.Card{.{
        .id = card_id,
        .class = tables.gacha.classifyCard(card_id),
    }};
    try testing.expectEqual(tables.gacha.CardKind.character, cards[0].class.kind);

    var mutation: Mutation = .init(&player);
    var receipt: reward.GachaReceipt = .{};
    try reward.grantCards(
        &mutation,
        testing.allocator,
        &cards,
        100,
        &receipt,
    );

    try testing.expect(mutation.invalidates(.acquisitions));
    try testing.expect(mutation.invalidates(.characters));
    try testing.expect(player.characters.get(card_id) != null);
    try testing.expectEqual(@as(usize, 1), player.acquisitions.len);
    try testing.expectEqual(@as(u32, 1), player.acquisitions.slice()[0].count);

    const handbook_id = tables.handbook.defaultSkin(card_id).?.id;
    var has_handbook_entry = false;
    for (player.handbook.slice()) |entry|
        has_handbook_entry = has_handbook_entry or entry.handbook_id == handbook_id;
    try testing.expect(has_handbook_entry);

    var changes: Changes = .{};
    try finalize(&mutation, testing.allocator, 100, &changes);
    try testing.expect(mutation.isFinalized());
    try testing.expect(changes.achievements.dirty);

    var new_characters = mutation.newCharacterIterator();
    const character_index = tables.character.Index.fromId(card_id).?;
    try testing.expectEqual(
        @as(?usize, @intFromEnum(character_index)),
        new_characters.next(),
    );
    try testing.expectEqual(@as(?usize, null), new_characters.next());

    var handbook_types = mutation.handbookTypeIterator();
    try testing.expectEqual(
        @as(?usize, tables.handbook.skin_type),
        handbook_types.next(),
    );
    try testing.expectEqual(@as(?usize, null), handbook_types.next());
}

test "Quick Tier-Up charges Kaede's preview once and unlocks the advancement skin" {
    const testing = std.testing;
    const Player = @import("../store/Player.zig");
    const characters = @import("character_progression.zig");
    const tables = @import("../tables.zig");
    const allocator = testing.allocator;

    var player = Player.init(1);
    defer player.deinit(allocator);
    try missions.initialize(&player, allocator, 100);
    try player.characters.append(121, .{ .bits = .{ .level = @enumFromInt(10), .advance = @enumFromInt(1) } });

    // The 2.0.0.154 preview for tiers 2–8 includes seven separate EXP fills.
    const items = [_]characters.ItemAmount{
        .{ .id = 30004, .quantity = 163 },
        .{ .id = 30003, .quantity = 5 },
        .{ .id = 30002, .quantity = 3 },
        .{ .id = 30001, .quantity = 10 },
    };
    for (items) |item| try player.addItem(allocator, item.id, item.quantity);
    try player.addItem(allocator, 20071, 80);
    try player.addItem(allocator, 20072, 315);
    try player.addItem(allocator, 20073, 99);
    try player.addResource(allocator, 1, 2_749_923);

    var mutation: Mutation = .init(&player);
    var receipt: characters.Receipt = .{};
    player.basic.level = @enumFromInt(25);
    try testing.expectError(error.PlayerLevelNotMet, characters.advanceAuto(&mutation, allocator, 121, &items, &receipt));
    player.basic.level = .max;
    try testing.expectError(error.InsufficientResources, characters.advanceAuto(&mutation, allocator, 121, &items, &receipt));
    try testing.expect(!mutation.isDirty());
    try testing.expectEqual(10, player.characters.get(121).?.level());
    try testing.expectEqual(2_749_923, player.resourceQuantity(1));
    const skin = tables.handbook.advanceSkin(121).?.id;
    try testing.expect(!player.hasHandbook(skin));

    try player.addItem(allocator, 20073, 1);
    try characters.advanceAuto(&mutation, allocator, 121, &items, &receipt);
    const character = player.characters.get(121).?;
    try testing.expectEqual(80, character.level());
    try testing.expectEqual(8, character.advance());
    try testing.expectEqual(0, character.exp());
    try testing.expectEqual(0, player.items.len);
    try testing.expectEqual(0, player.resourceQuantity(1));
    try testing.expectEqual(-2_749_923, receipt.progression.gold);
    try testing.expectEqual(7, receipt.progression.item_count);
    try testing.expect(receipt.unlocked_advance_skin and player.hasHandbook(skin));
    try testing.expect(mutation.invalidates(.characters));
    var changes: Changes = .{};
    try finalize(&mutation, allocator, 100, &changes);
    var handbook = mutation.handbookTypeIterator();
    try testing.expectEqual(@as(?usize, tables.handbook.skin_type), handbook.next());
    try testing.expectEqual(@as(?usize, null), handbook.next());
    try testing.expectEqual(1, changes.missions.len);
    try testing.expectEqual(1007, changes.missions.entries[0].id);
}

test "Disc Quick Tier-Up validates the whole request including saved EXP and gold" {
    const testing = std.testing;
    const Player = @import("../store/Player.zig");
    const discs = @import("disc_progression.zig");
    const allocator = testing.allocator;

    var player = Player.init(1);
    defer player.deinit(allocator);
    player.basic.level = .max;
    try missions.initialize(&player, allocator, 100);
    try player.discs.append(allocator, .{
        .id = 214070,
        .level = @enumFromInt(15),
        .exp = @enumFromInt(60),
        .phase = @enumFromInt(1),
        .star = @enumFromInt(1),
    });
    const items = [_]discs.ItemAmount{
        .{ .id = 50004, .quantity = 143 },
        .{ .id = 50003, .quantity = 3 },
        .{ .id = 50001, .quantity = 14 },
        .{ .id = 50002, .quantity = 3 },
    };
    for (items) |item| try player.addItem(allocator, item.id, item.quantity);
    try player.addItem(allocator, 21091, 105);
    try player.addItem(allocator, 21092, 418);
    try player.addItem(allocator, 21093, 132);
    try player.addResource(allocator, 1, 3_766_634);

    var mutation: Mutation = .init(&player);
    var receipt: discs.Receipt = .{};
    try testing.expectError(error.InvalidItems, discs.promoteAuto(&mutation, 214070, items[0..2], &receipt));
    try testing.expectError(error.InsufficientResources, discs.promoteAuto(&mutation, 214070, &items, &receipt));
    try testing.expect(!mutation.isDirty());
    try testing.expectEqual(60, @intFromEnum(player.discs.slice()[0].exp));
    try testing.expectEqual(143, player.itemQuantity(50004));

    try player.addResource(allocator, 1, 1);
    try discs.promoteAuto(&mutation, 214070, &items, &receipt);
    const disc = player.discs.slice()[0];
    try testing.expectEqual(80, @intFromEnum(disc.level));
    try testing.expectEqual(8, @intFromEnum(disc.phase));
    try testing.expectEqual(0, @intFromEnum(disc.exp));
    try testing.expectEqual(1, @intFromEnum(disc.star));
    try testing.expectEqual(0, player.items.len);
    try testing.expectEqual(0, player.resourceQuantity(1));
    try testing.expectEqual(-3_766_635, receipt.gold);
    try testing.expectEqual(7, receipt.item_count);
    try testing.expect(mutation.invalidates(.discs));
    var changes: Changes = .{};
    try finalize(&mutation, allocator, 100, &changes);
    try testing.expectEqual(1, changes.missions.len);
    try testing.expectEqual(1006, changes.missions.entries[0].id);
}
