const change_info = @import("../view/change_info.zig");
const Player = @import("../store/Player.zig");
const progression = @import("../gameplay/character_progression.zig");
const proto = @import("proto");
const Scope = @import("../Scope.zig");

//

pub fn char_upgrade_req(scope: *Scope) !void {
    const request = try scope.source.read(proto.pb.CharUpgradeReq);

    var items: progression.ItemList = .{};
    var requested_items = request.Items;
    while (try requested_items.next()) |item|
        items.add(item.Tid, item.Qty) catch return scope.reject(.invalid_req);

    var receipt: progression.Receipt = .{};
    progression.upgrade(scope.mutation(), request.CharId, items.slice(), &receipt) catch |err| switch (err) {
        error.LevelCapReached, error.MaximumReached => return scope.reject(.char_max_level),
        error.InsufficientResources => return scope.reject(.cond_check),
        error.InvalidCharacter, error.InvalidItems => return scope.reject(.invalid_req),
        else => |other| return other,
    };

    const character = scope.player.characters.get(request.CharId) orelse unreachable;

    var change: change_info.Progression = .{};
    try scope.respond(proto.pb.CharUpgradeResp{
        .Level = character.level(),
        .Exp = character.exp(),
        .Change = try change.build(&receipt.progression, scope.arena),
    });
}

pub fn char_advance_req(scope: *Scope) !void {
    const request = try scope.source.read(proto.pb.UI32);

    var receipt: progression.Receipt = .{};
    progression.advance(scope.mutation(), scope.gpa, request.Value, &receipt) catch |err|
        return rejectAdvance(scope, err);

    var change: change_info.Progression = .{};
    try scope.respond(try change.build(&receipt.progression, scope.arena));
}

pub fn char_advance_auto_req(scope: *Scope) !void {
    const request = try scope.source.read(proto.pb.CharAdvanceAutoReq);
    var items: progression.ItemList = .{};
    var requested_items = request.Items;
    while (try requested_items.next()) |item|
        items.add(item.Tid, item.Qty) catch return scope.reject(.invalid_req);

    var receipt: progression.Receipt = .{};
    progression.advanceAuto(scope.mutation(), scope.gpa, request.CharId, items.slice(), &receipt) catch |err|
        return rejectAdvance(scope, err);

    const character = scope.player.characters.get(request.CharId) orelse unreachable;
    var change: change_info.Progression = .{};
    try scope.respond(proto.pb.CharAdvanceAutoResp{
        .Level = character.level(),
        .Exp = character.exp(),
        .Advance = character.advance(),
        .Change = try change.build(&receipt.progression, scope.arena),
    });
}

fn rejectAdvance(scope: *Scope, err: progression.Error) !void {
    return switch (err) {
        error.ConditionsNotMet => scope.reject(.char_cond_max_advance),
        error.PlayerLevelNotMet => scope.reject(.char_world_class_cond_not_met),
        error.MaximumReached => scope.reject(.char_max_advance),
        error.InsufficientResources => scope.reject(.cond_check),
        error.InvalidCharacter, error.InvalidItems => scope.reject(.invalid_req),
        else => err,
    };
}

pub fn char_skill_upgrade_req(scope: *Scope) !void {
    const request = try scope.source.read(proto.pb.CharSkillUpgradeReq);

    const skill = Player.Character.Skill.fromWire(request.Index) orelse
        return scope.reject(.invalid_req);
    var receipt: progression.Receipt = .{};
    progression.upgradeSkill(scope.mutation(), request.CharId, skill, &receipt) catch |err| switch (err) {
        error.MaximumReached => return scope.reject(.char_skill_max_level),
        error.ConditionsNotMet => return scope.reject(.char_skill_cond_not_met),
        error.InsufficientResources => return scope.reject(.cond_check),
        error.InvalidCharacter => return scope.reject(.invalid_req),
        else => |other| return other,
    };

    var change: change_info.Progression = .{};
    try scope.respond(try change.build(&receipt.progression, scope.arena));
}

pub fn char_skin_set_req(scope: *Scope) !void {
    const request = try scope.source.read(proto.pb.CharSkinSetReq);
    progression.setSkin(
        scope.mutation(),
        request.CharId,
        request.SkinId,
    ) catch |err| switch (err) {
        error.ConditionsNotMet => return scope.reject(.cond_check),
        error.InvalidCharacter => return scope.reject(.invalid_req),
        else => |other| return other,
    };
    try scope.respond(proto.pb.Nil{});
}

pub fn talent_group_unlock_req(scope: *Scope) !void {
    const request = try scope.source.read(proto.pb.UI32);

    var receipt: progression.TalentReceipt = .{};
    progression.unlockTalentGroup(
        scope.mutation(),
        request.Value,
        &receipt,
    ) catch |err| switch (err) {
        error.TalentGroupLocked => return scope.reject(.talent_group_not_yet_open),
        error.TalentGroupComplete => return scope.reject(.talent_activation_limit),
        error.InsufficientResources => return scope.reject(.talent_ordinary_nodes_insufficient_quantity),
        error.InvalidCharacter, error.InvalidTalent => return scope.reject(.invalid_req),
        else => |other| return other,
    };

    var change: change_info.Talent = .{};
    try scope.respond(proto.pb.TalentGroupUnlockResp{
        .Change = try change.build(&receipt, scope.arena),
        .Nodes = .fromOwnedSlice(receipt.slice()),
    });
}

pub fn talent_unlock_req(scope: *Scope) !void {
    const request = try scope.source.read(proto.pb.UI32);

    var receipt: progression.TalentReceipt = .{};
    progression.unlockTalent(scope.mutation(), request.Value, &receipt) catch |err| switch (err) {
        error.TalentAlreadyUnlocked => return scope.reject(.talent_alreay_activeated),
        error.TalentGroupLocked => return scope.reject(.talent_group_not_yet_open),
        error.TalentGroupComplete => return scope.reject(.talent_activation_limit),
        error.InsufficientResources => return scope.reject(.talent_ordinary_nodes_insufficient_quantity),
        error.InvalidCharacter, error.InvalidTalent => return scope.reject(.invalid_req),
        else => |other| return other,
    };

    var change: change_info.Talent = .{};
    try scope.respond(proto.pb.TalentUnlockResp{
        .Change = try change.build(&receipt, scope.arena),
        .TalentId = receipt.key_talent_id,
    });
}

pub fn talent_background_set_req(scope: *Scope) !void {
    const request = try scope.source.read(proto.pb.TalentBackgroundSetReq);

    progression.setTalentBackground(scope.mutation(), request.CharId, request.GroupId) catch |err| switch (err) {
        error.TalentGroupLocked => return scope.reject(.talent_group_not_yet_open),
        error.InvalidCharacter, error.InvalidTalent => return scope.reject(.invalid_req),
        else => |other| return other,
    };
    try scope.respond(proto.pb.Nil{});
}
