const std = @import("std");
const change_info = @import("../view/change_info.zig");
const Player = @import("../store/Player.zig");
const progression = @import("../gameplay/disc_progression.zig");
const proto = @import("proto");
const Scope = @import("../Scope.zig");

//

pub fn disc_strengthen_req(scope: *Scope) !void {
    const request = try scope.source.read(proto.pb.DiscStrengthenReq);
    var items: progression.ItemList = .{};
    var requested_items = request.Items;
    while (try requested_items.next()) |item| {
        const quantity = std.math.cast(i32, item.Qty) orelse
            return scope.reject(.invalid_req);
        items.add(item.Tid, quantity) catch return scope.reject(.invalid_req);
    }

    var receipt: progression.Receipt = .{};
    progression.strengthen(scope.mutation(), request.Id, items.slice(), &receipt) catch |err| switch (err) {
        error.LevelCapReached => return scope.reject(.disc_strengthen_max),
        error.InsufficientResources => return scope.reject(.cond_check),
        error.InvalidDisc => return scope.reject(.disc_no_data),
        error.InvalidItems => return scope.reject(.invalid_req),
        else => |other| return other,
    };

    const disc = discById(scope.player, request.Id) orelse unreachable;
    var change: change_info.Progression = .{};
    try scope.respond(proto.pb.DiscStrengthenResp{
        .Level = @intFromEnum(disc.level),
        .Exp = @intFromEnum(disc.exp),
        .Change = try change.build(&receipt, scope.arena),
    });
}

pub fn disc_promote_req(scope: *Scope) !void {
    const request = try scope.source.read(proto.pb.DiscPromoteReq);
    var receipt: progression.Receipt = .{};
    progression.promote(scope.mutation(), request.Id, &receipt) catch |err|
        return rejectPromote(scope, err);

    const disc = discById(scope.player, request.Id) orelse unreachable;
    var change: change_info.Progression = .{};
    try scope.respond(proto.pb.DiscPromoteResp{
        .Phase = @intFromEnum(disc.phase),
        .Change = try change.build(&receipt, scope.arena),
    });
}

pub fn disc_promote_auto_req(scope: *Scope) !void {
    const request = try scope.source.read(proto.pb.DiscPromoteAutoReq);
    var items: progression.ItemList = .{};
    var requested_items = request.Items;
    while (try requested_items.next()) |item|
        items.add(item.Tid, item.Qty) catch return scope.reject(.invalid_req);

    var receipt: progression.Receipt = .{};
    progression.promoteAuto(scope.mutation(), request.DiscId, items.slice(), &receipt) catch |err|
        return rejectPromote(scope, err);

    const disc = discById(scope.player, request.DiscId) orelse unreachable;
    var change: change_info.Progression = .{};
    try scope.respond(proto.pb.DiscPromoteAutoResp{
        .Phase = @intFromEnum(disc.phase),
        .Level = @intFromEnum(disc.level),
        .Exp = @intFromEnum(disc.exp),
        .Change = try change.build(&receipt, scope.arena),
    });
}

fn rejectPromote(scope: *Scope, err: progression.Error) !void {
    return switch (err) {
        error.LevelNotReached => scope.reject(.disc_level_not_reached),
        error.MaximumPhaseReached => scope.reject(.disc_phase_max),
        error.PlayerLevelNotMet, error.InsufficientResources => scope.reject(.cond_check),
        error.InvalidDisc => scope.reject(.disc_no_data),
        error.InvalidItems => scope.reject(.invalid_req),
        else => err,
    };
}

pub fn disc_limit_break_req(scope: *Scope) !void {
    const request = try scope.source.read(proto.pb.DiscLimitBreakReq);
    var receipt: progression.Receipt = .{};
    progression.limitBreak(scope.mutation(), request.Id, request.Qty, &receipt) catch |err| switch (err) {
        error.MaximumStarReached => return scope.reject(.disc_star_max),
        error.InsufficientResources => return scope.reject(.cond_check),
        error.InvalidDisc => return scope.reject(.disc_no_data),
        else => |other| return other,
    };

    const disc = discById(scope.player, request.Id) orelse unreachable;
    var change: change_info.Progression = .{};
    try scope.respond(proto.pb.DiscLimitBreakResp{
        .Star = @intFromEnum(disc.star),
        .Change = try change.build(&receipt, scope.arena),
    });
}

fn discById(player: *const Player, id: u32) ?*const Player.Disc {
    for (player.discs.slice()) |*disc| {
        if (disc.id == id)
            return disc;
    }

    return null;
}
