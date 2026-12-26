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
pub fn resolvePolygon2d(allocator: std.mem.Allocator, style_defs: anytype, mappings: anytype, row_idx: usize, input_data: anytype) !?Polygon2d {
    const idx = styleIndexForRow(mappings, row_idx) orelse return null;
    if (idx >= style_defs.len) return null;
    const sv = style_defs[idx].styleValue;
    if (sv.styleType != .poly2d) return null;

    if (row_idx >= input_data.input.len) return null;

    var ring_count: usize = 0;
    for (input_data.input[row_idx].row) |elem| {
        switch (elem) {
            .polygon => |src| ring_count += src.len,
            else => {},
        }
    }
    if (ring_count == 0) return null;

    const polys = try allocator.alloc([]const Point, ring_count);
    var next: usize = 0;
    for (input_data.input[row_idx].row) |elem| {
        switch (elem) {
            .polygon => |src| {
                const copied = try copyRings(allocator, src);
                for (copied) |ring| {
                    polys[next] = ring;
                    next += 1;
                }
            },
            else => {},
        }
    }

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

fn premultiply(rgb: Rgb, opacity: u8) ![4]u8 {
    if (opacity > 100) return error.InvalidOpacity;
    const alpha: u16 = @as(u16, opacity) * 255 / 100;
    const a: u8 = @intCast(alpha);
    const r: u8 = @intCast(@as(u16, rgb.r) * alpha / 255);
    const g: u8 = @intCast(@as(u16, rgb.g) * alpha / 255);
    const b: u8 = @intCast(@as(u16, rgb.b) * alpha / 255);
    return .{ r, g, b, a };
}

fn buildRingPath(context: *z2d.Context, ring: anytype, origin_x: f64, origin_y: f64, x_scale: f64, y_scale: f64, min_y: f64, max_y: f64, coordinate_type: anytype) !void {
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
pub fn drawPolygon2d(context: *z2d.Context, rings: anytype, origin_x: f64, origin_y: f64, x_scale: f64, y_scale: f64, min_y: f64, max_y: f64, coordinate_type: anytype, stroke: Stroke, fill: FillStyle, point: ?PointStyle, pixel_scale: f64) !void {
    if (fill.opacity > 0) {
        const c = try premultiply(fill.rgb, fill.opacity);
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
            const c = try premultiply(ps.rgb, ps.opacity);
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

    const pg = (try resolvePolygon2d(arena.allocator(), &style_defs, &mappings, 0, &input_data)).?;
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

    const pg = (try resolvePolygon2d(arena.allocator(), &style_defs, &mappings, 0, &input_data)).?;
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

test "resolvePolygon2d combines groups in source order" {
    const TestMapping = struct { from: usize, to: usize };
    const TestPoint = struct { x: f32, y: f32 };
    const TestElem = union(enum) { polygon: []const []const TestPoint, other: void };
    const TestRow = struct { row: []const TestElem };
    const TestInputs = struct { input: []const TestRow };

    const style_defs = [_]TestStyle{.{ .styleNumber = 0, .styleValue = .{ .styleType = .poly2d, .attributes = null } }};
    const mappings = [_]TestMapping{.{ .from = 0, .to = 0 }};
    const ring_a = [_]TestPoint{ .{ .x = 1, .y = 2 }, .{ .x = 3, .y = 4 } };
    const ring_b = [_]TestPoint{.{ .x = 5, .y = 6 }};
    const rings_a = [_][]const TestPoint{&ring_a};
    const rings_b = [_][]const TestPoint{&ring_b};
    const input_data = TestInputs{ .input = &[1]TestRow{.{ .row = &[2]TestElem{ .{ .polygon = &rings_a }, .{ .polygon = &rings_b } } }} };

    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const pg = (try resolvePolygon2d(arena.allocator(), &style_defs, &mappings, 0, &input_data)).?;

    try testing.expectEqual(@as(usize, 2), pg.rings.len);
    try testing.expectEqual(@as(usize, 2), pg.rings[0].len);
    try testing.expectEqual(@as(usize, 1), pg.rings[1].len);
    try testing.expectEqual(@as(f32, 1), pg.rings[0][0].x);
    try testing.expectEqual(@as(f32, 6), pg.rings[1][0].y);
    // Resolver keeps every group, not only the last.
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

    try testing.expect((try resolvePolygon2d(arena.allocator(), &style_defs, &mappings, 0, &input_data)) == null);
    try testing.expect((try resolvePolygon2d(arena.allocator(), &style_defs, &mappings, 9, &input_data)) == null);
}

const TestCoordinateType = enum { xy, polar };
const test_white = z2d.pixel.RGBA{ .r = 255, .g = 255, .b = 255, .a = 255 };
const test_red = z2d.pixel.RGBA{ .r = 255, .g = 0, .b = 0, .a = 255 };
const test_blue = z2d.pixel.RGBA{ .r = 0, .g = 0, .b = 255, .a = 255 };
const test_black = z2d.pixel.RGBA{ .r = 0, .g = 0, .b = 0, .a = 255 };
const test_green = z2d.pixel.RGBA{ .r = 0, .g = 128, .b = 0, .a = 255 };
const test_no_stroke = Stroke{ .width = 0, .r = 0, .g = 0, .b = 0, .a = 0 };
const test_no_fill = FillStyle{ .rgb = .{ .r = 0, .g = 0, .b = 0 }, .opacity = 0 };

fn initTestSurface(width: i32, height: i32) !z2d.Surface {
    const surface = try z2d.Surface.init(.image_surface_rgba, testing.allocator, width, height);
    @memset(surface.image_surface_rgba.buf, test_white);
    return surface;
}

fn expectTestPixel(surface: *const z2d.Surface, x: i32, y: i32, expected: z2d.pixel.RGBA) !void {
    const actual = z2d.pixel.RGBA.fromPixel(surface.getPixel(x, y).?);
    try testing.expectEqual(expected, actual);
}

fn expectTestWhite(surface: *const z2d.Surface) !void {
    for (surface.image_surface_rgba.buf) |px| try testing.expectEqual(test_white, px);
}

fn drawTestPolygon(
    context: *z2d.Context,
    rings: anytype,
    origin_x: f64,
    origin_y: f64,
    coordinate_type: TestCoordinateType,
    stroke: Stroke,
    fill: FillStyle,
    point: ?PointStyle,
) !void {
    try drawPolygon2d(context, rings, origin_x, origin_y, 1, 1, 0, 63, coordinate_type, stroke, fill, point, 1);
}

fn renderSingleMarker(shape: pt2d.PointShape, size: u16, pixel_scale: f64) !z2d.Surface {
    var surface = try initTestSurface(64, 64);
    errdefer surface.deinit(testing.allocator);
    var context = z2d.Context.init(testing.io, testing.allocator, &surface);
    defer context.deinit();

    const ring = [_]Point{.{ .x = 0, .y = 0 }};
    const rings = [_][]const Point{&ring};
    const marker = PointStyle{ .shape = shape, .size = size, .rgb = .{ .r = 0, .g = 0, .b = 255 }, .opacity = 100 };
    try drawPolygon2d(&context, &rings, 20, 20, 1, 1, 0, 63, TestCoordinateType.xy, test_no_stroke, test_no_fill, marker, pixel_scale);
    return surface;
}

test "drawPolygon2d disabled aspects leave canvas untouched" {
    var surface = try initTestSurface(64, 64);
    defer surface.deinit(testing.allocator);
    var context = z2d.Context.init(testing.io, testing.allocator, &surface);
    defer context.deinit();

    const ring = [_]Point{ .{ .x = 0, .y = 0 }, .{ .x = 20, .y = 0 }, .{ .x = 20, .y = 10 }, .{ .x = 0, .y = 10 } };
    const rings = [_][]const Point{&ring};
    const invisible_marker = PointStyle{ .shape = .square, .size = 8, .rgb = .{ .r = 0, .g = 0, .b = 255 }, .opacity = 0 };
    try drawTestPolygon(&context, &rings, 10, 20, .xy, test_no_stroke, test_no_fill, invisible_marker);

    try expectTestWhite(&surface);
    // Disabled aspects emit no pixels.
}

test "drawPolygon2d closes and layers fill stroke and markers" {
    var surface = try initTestSurface(64, 64);
    defer surface.deinit(testing.allocator);
    var context = z2d.Context.init(testing.io, testing.allocator, &surface);
    defer context.deinit();

    const ring = [_]Point{ .{ .x = 0, .y = 0 }, .{ .x = 20, .y = 0 }, .{ .x = 20, .y = 10 }, .{ .x = 0, .y = 10 } };
    const rings = [_][]const Point{&ring};
    const stroke = Stroke{ .width = 2, .r = 0, .g = 0, .b = 0, .a = 255 };
    const fill = FillStyle{ .rgb = .{ .r = 255, .g = 0, .b = 0 }, .opacity = 100 };
    const marker = PointStyle{ .shape = .square, .size = 8, .rgb = .{ .r = 0, .g = 0, .b = 255 }, .opacity = 100 };
    try drawTestPolygon(&context, &rings, 10, 20, .xy, stroke, fill, marker);

    try expectTestPixel(&surface, 20, 15, test_red);
    try expectTestPixel(&surface, 20, 10, test_black);
    try expectTestPixel(&surface, 10, 15, test_black);
    try expectTestPixel(&surface, 10, 20, test_blue);
    try expectTestPixel(&surface, 5, 5, test_white);
    // Closing edge, then outline, then vertex markers.
}

test "drawPolygon2d premultiplies percentage opacity" {
    try testing.expectEqual([4]u8{ 0, 0, 0, 0 }, try premultiply(.{ .r = 255, .g = 128, .b = 64 }, 0));
    try testing.expectEqual([4]u8{ 127, 63, 31, 127 }, try premultiply(.{ .r = 255, .g = 128, .b = 64 }, 50));
    try testing.expectEqual([4]u8{ 255, 128, 64, 255 }, try premultiply(.{ .r = 255, .g = 128, .b = 64 }, 100));
    try testing.expectError(error.InvalidOpacity, premultiply(.{ .r = 255, .g = 128, .b = 64 }, 101));
    try testing.expectError(error.InvalidOpacity, premultiply(.{ .r = 255, .g = 128, .b = 64 }, 255));

    var surface = try initTestSurface(64, 64);
    defer surface.deinit(testing.allocator);
    var context = z2d.Context.init(testing.io, testing.allocator, &surface);
    defer context.deinit();

    const ring = [_]Point{ .{ .x = 0, .y = 0 }, .{ .x = 20, .y = 0 }, .{ .x = 20, .y = 10 }, .{ .x = 0, .y = 10 } };
    const rings = [_][]const Point{&ring};
    const fill = FillStyle{ .rgb = .{ .r = 255, .g = 0, .b = 0 }, .opacity = 50 };
    try drawTestPolygon(&context, &rings, 10, 20, .xy, test_no_stroke, fill, null);

    try expectTestPixel(&surface, 20, 15, .{ .r = 255, .g = 128, .b = 128, .a = 255 });
    try expectTestPixel(&surface, 5, 5, test_white);

    const invalid_fill = FillStyle{ .rgb = .{ .r = 255, .g = 0, .b = 0 }, .opacity = 101 };
    try testing.expectError(error.InvalidOpacity, drawTestPolygon(&context, &rings, 10, 20, .xy, test_no_stroke, invalid_fill, null));
    const invalid_marker = PointStyle{ .shape = .circle, .size = 8, .rgb = .{ .r = 0, .g = 0, .b = 255 }, .opacity = 101 };
    try testing.expectError(error.InvalidOpacity, drawTestPolygon(&context, &rings, 10, 20, .xy, test_no_stroke, test_no_fill, invalid_marker));
    // Valid blends render; invalid styles return errors.
}

test "drawPolygon2d distinguishes circle and square markers" {
    var square = try renderSingleMarker(.square, 8, 1);
    defer square.deinit(testing.allocator);
    var circle = try renderSingleMarker(.circle, 8, 1);
    defer circle.deinit(testing.allocator);

    try expectTestPixel(&square, 20, 20, test_blue);
    try expectTestPixel(&circle, 20, 20, test_blue);
    try expectTestPixel(&square, 23, 23, test_blue);
    try expectTestPixel(&circle, 23, 23, test_white);
    // Square corner lies outside the circle.
}

test "drawPolygon2d scales marker pixel size" {
    var normal = try renderSingleMarker(.square, 4, 1);
    defer normal.deinit(testing.allocator);
    var scaled = try renderSingleMarker(.square, 4, 2);
    defer scaled.deinit(testing.allocator);

    try expectTestPixel(&normal, 23, 23, test_white);
    try expectTestPixel(&scaled, 23, 23, test_blue);
    try expectTestPixel(&normal, 20, 20, test_blue);
    try expectTestPixel(&scaled, 20, 20, test_blue);
    // Double scale doubles marker extent.
}

test "drawPolygon2d renders independent rings and skips empty ones" {
    var surface = try initTestSurface(64, 64);
    defer surface.deinit(testing.allocator);
    var context = z2d.Context.init(testing.io, testing.allocator, &surface);
    defer context.deinit();

    const ring_a = [_]Point{ .{ .x = 0, .y = 0 }, .{ .x = 10, .y = 0 }, .{ .x = 10, .y = 10 }, .{ .x = 0, .y = 10 } };
    const empty_ring = [_]Point{};
    const ring_b = [_]Point{ .{ .x = 20, .y = 0 }, .{ .x = 30, .y = 0 }, .{ .x = 30, .y = 10 }, .{ .x = 20, .y = 10 } };
    const rings = [_][]const Point{ &ring_a, &empty_ring, &ring_b };
    const fill = FillStyle{ .rgb = .{ .r = 0, .g = 128, .b = 0 }, .opacity = 100 };
    try drawTestPolygon(&context, &rings, 5, 20, .xy, test_no_stroke, fill, null);

    try expectTestPixel(&surface, 10, 15, test_green);
    try expectTestPixel(&surface, 30, 15, test_green);
    try expectTestPixel(&surface, 20, 15, test_white);
    // Separate filled rings; empty ring ignored.
}

test "drawPolygon2d projects polar vertices before drawing" {
    var surface = try initTestSurface(64, 64);
    defer surface.deinit(testing.allocator);
    var context = z2d.Context.init(testing.io, testing.allocator, &surface);
    defer context.deinit();

    const ring = [_]Point{ .{ .x = 10, .y = 0 }, .{ .x = 10, .y = 90 }, .{ .x = 0, .y = 0 } };
    const rings = [_][]const Point{&ring};
    const fill = FillStyle{ .rgb = .{ .r = 255, .g = 0, .b = 0 }, .opacity = 100 };
    const marker = PointStyle{ .shape = .square, .size = 4, .rgb = .{ .r = 0, .g = 0, .b = 255 }, .opacity = 100 };
    try drawTestPolygon(&context, &rings, 20, 30, .polar, test_no_stroke, fill, marker);

    try expectTestPixel(&surface, 30, 30, test_blue);
    try expectTestPixel(&surface, 20, 20, test_blue);
    try expectTestPixel(&surface, 20, 30, test_blue);
    try expectTestPixel(&surface, 23, 27, test_red);
    try expectTestPixel(&surface, 28, 22, test_white);
    // Polar vertices become expected Cartesian pixels.
}
