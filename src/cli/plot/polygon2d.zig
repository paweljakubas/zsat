const std = @import("std");
const testing = std.testing;
const z2d = @import("z2d");
const pt2d = @import("pt2d");

const colorNameToRGB = @import("colors").colorNameToRGB;

/// A polygon vertex in input coordinates.
pub const Point = struct {
    x: f32,
    y: f32,
};

/// An opaque RGB color.
pub const Rgb = struct {
    r: u8,
    g: u8,
    b: u8,
};

/// Resolved fill: `opacity == 0` makes the polygon unfilled.
pub const FillStyle = struct {
    rgb: Rgb,
    opacity: u8, // 0-100, matching the style opacity scale
};

/// Resolved vertex marker. `null` means no markers are drawn.
pub const PointStyle = struct {
    shape: pt2d.PointShape,
    size: u16, // diameter (circle) / side length (square) in pixels
    rgb: Rgb,
    opacity: u8, // 0-100
};

/// A polygon2d row ready to draw: one or more closed rings sharing a single
/// fill and an optional vertex marker style.
pub const Polygon2d = struct {
    rings: []const []const Point,
    fill: FillStyle,
    point: ?PointStyle,
};

/// Resolved stroke used to outline the polygon, mirroring `plot.LineStyle`
/// fields. `width == 0` disables the outline.
pub const Stroke = struct {
    width: f64,
    r: u8,
    g: u8,
    b: u8,
    a: u8,
};

fn styleIndexForRow(mappings: anytype, row_idx: usize) ?usize {
    for (mappings) |mapping| {
        if (mapping.from == row_idx) return mapping.to;
    }
    return null;
}

/// Cheap style check used when only the bounds/geometry question is asked:
/// whether the row at `row_idx` resolves to a poly2d style.
pub fn isPoly2dStyle(style_defs: anytype, mappings: anytype, row_idx: usize) bool {
    const idx = styleIndexForRow(mappings, row_idx) orelse return false;
    if (idx >= style_defs.len) return false;
    return style_defs[idx].styleValue.styleType == .poly2d;
}

fn copyRings(allocator: std.mem.Allocator, src: anytype) ![]const []const Point {
    const out = try allocator.alloc([]const Point, src.len);
    for (src, 0..) |ring, i| {
        const pts = try allocator.alloc(Point, ring.len);
        for (ring, 0..) |p, j| {
            pts[j] = .{ .x = p.x, .y = p.y };
        }
        out[i] = pts;
    }
    return out;
}

fn rgbOf(c: anytype) Rgb {
    const v = colorNameToRGB(c);
    return .{ .r = v.r, .g = v.g, .b = v.b };
}

/// Resolves the polygon2d style and input rings for a given row. Returns
/// `null` when the row's style is not a poly2d style or the row carries no
/// polygon element.
///
/// The returned rings are copied into this module's `Point` type using
/// `allocator`, so they belong to the caller (typically a per-row arena).
///
/// Defaults: grey fill at 75 opacity, no vertex markers. Markers are only
/// resolved when the style explicitly enables the point block; their color and
/// opacity fall back to the line color/opacity.
pub fn resolvePolygon2d(allocator: std.mem.Allocator, style_defs: anytype, mappings: anytype, row_idx: usize, input_data: anytype) ?Polygon2d {
    const idx = styleIndexForRow(mappings, row_idx) orelse return null;
    if (idx >= style_defs.len) return null;
    const sv = style_defs[idx].styleValue;
    if (sv.styleType != .poly2d) return null;

    if (row_idx >= input_data.input.len) return null;

    var rings: ?[]const []const Point = null;
    for (input_data.input[row_idx].row) |elem| {
        switch (elem) {
            .polygon => |src| rings = copyRings(allocator, src) catch return null,
            else => {},
        }
    }
    const polys = rings orelse return null;

    var fill = FillStyle{
        .rgb = .{ .r = 128, .g = 128, .b = 128 },
        .opacity = 75,
    };
    var point: ?PointStyle = null;

    if (sv.attributes) |attrs| {
        if (attrs.fillColor) |fc| fill.rgb = rgbOf(fc.value);
        if (attrs.fillOpacity) |fo| fill.opacity = fo.value;

        if (attrs.pointEnabled) |enabled| {
            if (enabled) {
                const shape: pt2d.PointShape = if (attrs.pointShape) |ps| switch (ps.value) {
                    .circle => .circle,
                    .square => .square,
                } else .circle;
                const size: u16 = if (attrs.pointSize) |ps| ps.value else 10;
                const rgb: Rgb = if (attrs.pointColor) |pc|
                    rgbOf(pc.value)
                else if (attrs.lineColor) |lc|
                    rgbOf(lc.value)
                else
                    .{ .r = 0, .g = 0, .b = 0 };
                const opacity: u8 = if (attrs.pointOpacity) |po|
                    po.value
                else if (attrs.lineOpacity) |lo|
                    lo.value
                else
                    100;
                point = .{ .shape = shape, .size = size, .rgb = rgb, .opacity = opacity };
            }
        }
    }

    return .{ .rings = polys, .fill = fill, .point = point };
}

/// Rebuilds the ring layout from a flattened output op list: `processPointRowAnchors`
/// emits one explicit-point anchor per polygon vertex, in ring order, so the
/// ring boundaries must be recovered from the template.
///
/// Returns `null` when the number of explicit-point anchors does not match the
/// template's total vertex count (e.g. no transformation was applied), letting
/// the caller fall back to the raw rings.
pub fn rebuildRings(allocator: std.mem.Allocator, ops: anytype, template: []const []const Point) ?[]const []const Point {
    var total: usize = 0;
    for (template) |ring| total += ring.len;
    if (total == 0) return null;

    var anchors: usize = 0;
    for (ops) |op| {
        if (op == .anchor and op.anchor.point == .point) anchors += 1;
    }
    if (anchors != total) return null;

    const out = allocator.alloc([]const Point, template.len) catch return null;
    var next: usize = 0;
    for (template, 0..) |ring, i| {
        const pts = allocator.alloc(Point, ring.len) catch return null;
        for (0..ring.len) |j| {
            while (next < ops.len and !(ops[next] == .anchor and ops[next].anchor.point == .point)) {
                next += 1;
            }
            if (next >= ops.len) return null;
            const p = ops[next].anchor.point.point;
            pts[j] = .{ .x = p.x, .y = p.y };
            next += 1;
        }
        out[i] = pts;
    }
    return out;
}

fn premultiply(rgb: Rgb, opacity: u8) [4]u8 {
    const alpha: u16 = @as(u16, opacity) * 255 / 100;
    const a: u8 = @intCast(alpha);
    const r: u8 = @intCast(@as(u16, rgb.r) * alpha / 255);
    const g: u8 = @intCast(@as(u16, rgb.g) * alpha / 255);
    const b: u8 = @intCast(@as(u16, rgb.b) * alpha / 255);
    return .{ r, g, b, a };
}

fn buildRingPath(context: *z2d.Context, ring: []const Point, origin_x: f64, origin_y: f64, x_scale: f64, y_scale: f64, min_y: f64, max_y: f64, coordinate_type: anytype) !void {
    context.resetPath();
    for (ring, 0..) |p, i| {
        const pos = pt2d.markerPosition(p, origin_x, origin_y, x_scale, y_scale, min_y, max_y, coordinate_type);
        if (i == 0) {
            try context.moveTo(pos.x, pos.y);
        } else {
            try context.lineTo(pos.x, pos.y);
        }
    }
    try context.closePath();
}

/// Draws the polygon: filled interior, then a stroked outline (when the width
/// is non-zero), then optional vertex markers. Ring vertices are projected with
/// the same transform as pt2d markers (polar-aware, Y clamped to the viewport).
///
/// `pixel_scale` converts the marker's pixel size into output pixels.
pub fn drawPolygon2d(context: *z2d.Context, rings: []const []const Point, origin_x: f64, origin_y: f64, x_scale: f64, y_scale: f64, min_y: f64, max_y: f64, coordinate_type: anytype, stroke: Stroke, fill: FillStyle, point: ?PointStyle, pixel_scale: f64) !void {
    if (fill.opacity > 0) {
        const c = premultiply(fill.rgb, fill.opacity);
        context.setSourceToPixel(.{ .rgba = .{ .r = c[0], .g = c[1], .b = c[2], .a = c[3] } });
        for (rings) |ring| {
            if (ring.len == 0) continue;
            try buildRingPath(context, ring, origin_x, origin_y, x_scale, y_scale, min_y, max_y, coordinate_type);
            try context.fill();
        }
    }

    if (stroke.width > 0) {
        context.setSourceToPixel(.{ .rgba = .{ .r = stroke.r, .g = stroke.g, .b = stroke.b, .a = stroke.a } });
        for (rings) |ring| {
            if (ring.len == 0) continue;
            try buildRingPath(context, ring, origin_x, origin_y, x_scale, y_scale, min_y, max_y, coordinate_type);
            try context.stroke();
        }
    }

    if (point) |ps| {
        if (ps.opacity > 0) {
            const c = premultiply(ps.rgb, ps.opacity);
            context.setSourceToPixel(.{ .rgba = .{ .r = c[0], .g = c[1], .b = c[2], .a = c[3] } });
            const half: f64 = @as(f64, @floatFromInt(ps.size)) * pixel_scale / 2.0;
            for (rings) |ring| {
                for (ring) |p| {
                    try pt2d.drawMarkerAt(context, p, origin_x, origin_y, x_scale, y_scale, min_y, max_y, coordinate_type, ps.shape, half);
                }
            }
        }
    }
}

// Test-only color enum: `colorNameToRGB` switches structurally (by tag name)
// over every CSS color, so the tests need a type carrying the full name set.
// Production callers pass the real style color enum unchanged.
const TestColor = enum {
    aliceblue,
    antiquewhite,
    aqua,
    aquamarine,
    azure,
    beige,
    bisque,
    black,
    blanchedalmond,
    blue,
    blueviolet,
    brown,
    burlywood,
    cadetblue,
    chartreuse,
    chocolate,
    coral,
    cornflowerblue,
    cornsilk,
    crimson,
    cyan,
    darkblue,
    darkcyan,
    darkgoldenrod,
    darkgray,
    darkgreen,
    darkgrey,
    darkkhaki,
    darkmagenta,
    darkolivegreen,
    darkorange,
    darkorchid,
    darkred,
    darksalmon,
    darkseagreen,
    darkslateblue,
    darkslategray,
    darkslategrey,
    darkturquoise,
    darkviolet,
    deeppink,
    deepskyblue,
    dimgray,
    dimgrey,
    dodgerblue,
    firebrick,
    floralwhite,
    forestgreen,
    fuchsia,
    gainsboro,
    ghostwhite,
    gold,
    goldenrod,
    gray,
    green,
    greenyellow,
    grey,
    honeydew,
    hotpink,
    indianred,
    indigo,
    ivory,
    khaki,
    lavender,
    lavenderblush,
    lawngreen,
    lemonchiffon,
    lightblue,
    lightcoral,
    lightcyan,
    lightgoldenrodyellow,
    lightgray,
    lightgreen,
    lightgrey,
    lightpink,
    lightsalmon,
    lightseagreen,
    lightskyblue,
    lightslategray,
    lightslategrey,
    lightsteelblue,
    lightyellow,
    lime,
    limegreen,
    linen,
    magenta,
    maroon,
    mediumaquamarine,
    mediumblue,
    mediumorchid,
    mediumpurple,
    mediumseagreen,
    mediumslateblue,
    mediumspringgreen,
    mediumturquoise,
    mediumvioletred,
    midnightblue,
    mintcream,
    mistyrose,
    moccasin,
    navajowhite,
    navy,
    oldlace,
    olive,
    olivedrab,
    orange,
    orangered,
    orchid,
    palegoldenrod,
    palegreen,
    paleturquoise,
    palevioletred,
    papayawhip,
    peachpuff,
    peru,
    pink,
    plum,
    powderblue,
    purple,
    rebeccapurple,
    red,
    rosybrown,
    royalblue,
    saddlebrown,
    salmon,
    sandybrown,
    seagreen,
    seashell,
    sienna,
    silver,
    skyblue,
    slateblue,
    slategray,
    slategrey,
    snow,
    springgreen,
    steelblue,
    tan,
    teal,
    thistle,
    tomato,
    turquoise,
    violet,
    wheat,
    white,
    whitesmoke,
    yellow,
    yellowgreen,
};

const TestColorType = struct { value: TestColor };
const TestAttrs = struct {
    fillColor: ?TestColorType = null,
    fillOpacity: ?struct { value: u8 } = null,
    pointColor: ?TestColorType = null,
    pointOpacity: ?struct { value: u8 } = null,
    pointEnabled: ?bool = null,
    pointShape: ?struct { value: enum { circle, square } } = null,
    pointSize: ?struct { value: u16 } = null,
    lineColor: ?TestColorType = null,
    lineOpacity: ?struct { value: u8 } = null,
};
const TestStyleValue = struct { styleType: enum { vec2d, pt2d, poly2d }, attributes: ?TestAttrs };
const TestStyle = struct { styleNumber: u8, styleValue: TestStyleValue };

test "resolvePolygon2d defaults" {
    const TestMapping = struct { from: usize, to: usize };
    const TestPoint = struct { x: f32, y: f32 };
    const TestElem = union(enum) { polygon: []const []const TestPoint, other: void };
    const TestRow = struct { row: []const TestElem };
    const TestInputs = struct { input: []const TestRow };

    const style_defs = [_]TestStyle{
        .{ .styleNumber = 0, .styleValue = .{ .styleType = .poly2d, .attributes = null } },
    };
    const mappings = [_]TestMapping{.{ .from = 0, .to = 0 }};

    const ring = [_]TestPoint{ .{ .x = 0, .y = 0 }, .{ .x = 1, .y = 0 }, .{ .x = 1, .y = 1 } };
    const rings = [_][]const TestPoint{&ring};
    const input_data = TestInputs{ .input = &[1]TestRow{.{ .row = &[1]TestElem{.{ .polygon = &rings }} }} };

    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();

    const pg = resolvePolygon2d(arena.allocator(), &style_defs, &mappings, 0, &input_data).?;
    try testing.expectEqual(@as(usize, 1), pg.rings.len);
    try testing.expectEqual(@as(usize, 3), pg.rings[0].len);
    try testing.expectEqual(@as(f32, 1), pg.rings[0][2].x);
    try testing.expectEqual(@as(u8, 128), pg.fill.rgb.r);
    try testing.expectEqual(@as(u8, 128), pg.fill.rgb.g);
    try testing.expectEqual(@as(u8, 75), pg.fill.opacity);
    try testing.expect(pg.point == null);
}

test "resolvePolygon2d point fallbacks" {
    const TestMapping = struct { from: usize, to: usize };
    const TestPoint = struct { x: f32, y: f32 };
    const TestElem = union(enum) { polygon: []const []const TestPoint, other: void };
    const TestRow = struct { row: []const TestElem };
    const TestInputs = struct { input: []const TestRow };

    const style_defs = [_]TestStyle{.{
        .styleNumber = 0,
        .styleValue = .{
            .styleType = .poly2d,
            .attributes = .{
                .fillColor = .{ .value = .red },
                .fillOpacity = .{ .value = 50 },
                .pointEnabled = true,
                .lineColor = .{ .value = .blue },
                .lineOpacity = .{ .value = 80 },
            },
        },
    }};
    const mappings = [_]TestMapping{.{ .from = 0, .to = 0 }};

    const ring = [_]TestPoint{ .{ .x = 0, .y = 0 }, .{ .x = 2, .y = 0 }, .{ .x = 2, .y = 2 } };
    const rings = [_][]const TestPoint{&ring};
    const input_data = TestInputs{ .input = &[1]TestRow{.{ .row = &[1]TestElem{.{ .polygon = &rings }} }} };

    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();

    const pg = resolvePolygon2d(arena.allocator(), &style_defs, &mappings, 0, &input_data).?;
    // fill color/opacity come from the fill block
    try testing.expectEqual(@as(u8, 255), pg.fill.rgb.r);
    try testing.expectEqual(@as(u8, 50), pg.fill.opacity);
    // markers enabled; shape/size default, color/opacity fall back to the line block
    try testing.expect(pg.point != null);
    try testing.expectEqual(pt2d.PointShape.circle, pg.point.?.shape);
    try testing.expectEqual(@as(u16, 10), pg.point.?.size);
    try testing.expectEqual(@as(u8, 0), pg.point.?.rgb.r);
    try testing.expectEqual(@as(u8, 255), pg.point.?.rgb.b);
    try testing.expectEqual(@as(u8, 80), pg.point.?.opacity);
}

test "resolvePolygon2d skips non-poly2d and empty rows" {
    const TestMapping = struct { from: usize, to: usize };
    const TestPoint = struct { x: f32, y: f32 };
    const TestElem = union(enum) { polygon: []const []const TestPoint, other: void };
    const TestRow = struct { row: []const TestElem };
    const TestInputs = struct { input: []const TestRow };

    const style_defs = [_]TestStyle{.{
        .styleNumber = 0,
        .styleValue = .{ .styleType = .pt2d, .attributes = null },
    }};
    const mappings = [_]TestMapping{.{ .from = 0, .to = 0 }};

    const ring = [_]TestPoint{ .{ .x = 0, .y = 0 }, .{ .x = 1, .y = 0 } };
    const rings = [_][]const TestPoint{&ring};
    const input_data = TestInputs{ .input = &[1]TestRow{.{ .row = &[1]TestElem{.{ .polygon = &rings }} }} };

    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();

    try testing.expect(resolvePolygon2d(arena.allocator(), &style_defs, &mappings, 0, &input_data) == null);
    try testing.expect(resolvePolygon2d(arena.allocator(), &style_defs, &mappings, 9, &input_data) == null);
}

test "rebuildRings" {
    const TestPoint = struct { x: f32, y: f32 };
    const AnchorPoint = union(enum) { point: TestPoint, other: void };
    const Anchor = struct { point: AnchorPoint };
    const Op = union(enum) { anchor: Anchor, none: void };

    const ring = [_]Point{ .{ .x = 0, .y = 0 }, .{ .x = 1, .y = 0 } };
    const template = [_][]const Point{&ring};

    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();

    // No explicit-point anchors -> count mismatch -> null
    try testing.expect(rebuildRings(arena.allocator(), &[0]Op{}, &template) == null);

    // One anchor per vertex -> rebuilt from the op coordinates
    const ops = [_]Op{
        .{ .anchor = .{ .point = .{ .point = .{ .x = 5, .y = 6 } } } },
        .{ .anchor = .{ .point = .{ .point = .{ .x = 7, .y = 8 } } } },
    };
    const rebuilt = rebuildRings(arena.allocator(), &ops, &template).?;
    try testing.expectEqual(@as(usize, 1), rebuilt.len);
    try testing.expectEqual(@as(usize, 2), rebuilt[0].len);
    try testing.expectEqual(@as(f32, 5), rebuilt[0][0].x);
    try testing.expectEqual(@as(f32, 6), rebuilt[0][0].y);
    try testing.expectEqual(@as(f32, 7), rebuilt[0][1].x);
    try testing.expectEqual(@as(f32, 8), rebuilt[0][1].y);
}
