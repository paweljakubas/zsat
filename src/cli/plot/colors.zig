const std = @import("std");
const testing = std.testing;

pub const Rgb = struct { r: u8, g: u8, b: u8 };

pub const MatrixShade = struct { bucket: u8, opacity: u8 };

/// Maps a CSS color name to its 8-bit RGB triple.
///
/// Generic over the color enum type: the writer and the many color enums in
/// this project (draw.common.ColorName, test-local enums, ...) live in separate
/// modules, so switching structurally on the tag name avoids any type-identity
/// coupling between modules.
///
/// Example:
/// ```
/// const rgb = colorNameToRGB(common.ColorName.coral);
/// // rgb = .{ .r = 255, .g = 127, .b = 80 }
/// ```
pub fn colorNameToRGB(c: anytype) Rgb {
    return switch (c) {
        .aliceblue => .{ .r = 240, .g = 248, .b = 255 },
        .antiquewhite => .{ .r = 250, .g = 235, .b = 215 },
        .aqua => .{ .r = 0, .g = 255, .b = 255 },
        .aquamarine => .{ .r = 127, .g = 255, .b = 212 },
        .azure => .{ .r = 240, .g = 255, .b = 255 },
        .beige => .{ .r = 245, .g = 245, .b = 220 },
        .bisque => .{ .r = 255, .g = 228, .b = 196 },
        .black => .{ .r = 0, .g = 0, .b = 0 },
        .blanchedalmond => .{ .r = 255, .g = 235, .b = 205 },
        .blue => .{ .r = 0, .g = 0, .b = 255 },
        .blueviolet => .{ .r = 138, .g = 43, .b = 226 },
        .brown => .{ .r = 165, .g = 42, .b = 42 },
        .burlywood => .{ .r = 222, .g = 184, .b = 135 },
        .cadetblue => .{ .r = 95, .g = 158, .b = 160 },
        .chartreuse => .{ .r = 127, .g = 255, .b = 0 },
        .chocolate => .{ .r = 210, .g = 105, .b = 30 },
        .coral => .{ .r = 255, .g = 127, .b = 80 },
        .cornflowerblue => .{ .r = 100, .g = 149, .b = 237 },
        .cornsilk => .{ .r = 255, .g = 248, .b = 220 },
        .crimson => .{ .r = 220, .g = 20, .b = 60 },
        .cyan => .{ .r = 0, .g = 255, .b = 255 },
        .darkblue => .{ .r = 0, .g = 0, .b = 139 },
        .darkcyan => .{ .r = 0, .g = 139, .b = 139 },
        .darkgoldenrod => .{ .r = 184, .g = 134, .b = 11 },
        .darkgray => .{ .r = 169, .g = 169, .b = 169 },
        .darkgreen => .{ .r = 0, .g = 100, .b = 0 },
        .darkgrey => .{ .r = 169, .g = 169, .b = 169 },
        .darkkhaki => .{ .r = 189, .g = 183, .b = 107 },
        .darkmagenta => .{ .r = 139, .g = 0, .b = 139 },
        .darkolivegreen => .{ .r = 85, .g = 107, .b = 47 },
        .darkorange => .{ .r = 255, .g = 140, .b = 0 },
        .darkorchid => .{ .r = 153, .g = 50, .b = 204 },
        .darkred => .{ .r = 139, .g = 0, .b = 0 },
        .darksalmon => .{ .r = 233, .g = 150, .b = 122 },
        .darkseagreen => .{ .r = 143, .g = 188, .b = 143 },
        .darkslateblue => .{ .r = 72, .g = 61, .b = 139 },
        .darkslategray => .{ .r = 47, .g = 79, .b = 79 },
        .darkslategrey => .{ .r = 47, .g = 79, .b = 79 },
        .darkturquoise => .{ .r = 0, .g = 206, .b = 209 },
        .darkviolet => .{ .r = 148, .g = 0, .b = 211 },
        .deeppink => .{ .r = 255, .g = 20, .b = 147 },
        .deepskyblue => .{ .r = 0, .g = 191, .b = 255 },
        .dimgray => .{ .r = 105, .g = 105, .b = 105 },
        .dimgrey => .{ .r = 105, .g = 105, .b = 105 },
        .dodgerblue => .{ .r = 30, .g = 144, .b = 255 },
        .firebrick => .{ .r = 178, .g = 34, .b = 34 },
        .floralwhite => .{ .r = 255, .g = 250, .b = 240 },
        .forestgreen => .{ .r = 34, .g = 139, .b = 34 },
        .fuchsia => .{ .r = 255, .g = 0, .b = 255 },
        .gainsboro => .{ .r = 220, .g = 220, .b = 220 },
        .ghostwhite => .{ .r = 248, .g = 248, .b = 255 },
        .gold => .{ .r = 255, .g = 215, .b = 0 },
        .goldenrod => .{ .r = 218, .g = 165, .b = 32 },
        .gray => .{ .r = 128, .g = 128, .b = 128 },
        .green => .{ .r = 0, .g = 128, .b = 0 },
        .greenyellow => .{ .r = 173, .g = 255, .b = 47 },
        .grey => .{ .r = 128, .g = 128, .b = 128 },
        .honeydew => .{ .r = 240, .g = 255, .b = 240 },
        .hotpink => .{ .r = 255, .g = 105, .b = 180 },
        .indianred => .{ .r = 205, .g = 92, .b = 92 },
        .indigo => .{ .r = 75, .g = 0, .b = 130 },
        .ivory => .{ .r = 255, .g = 255, .b = 240 },
        .khaki => .{ .r = 240, .g = 230, .b = 140 },
        .lavender => .{ .r = 230, .g = 230, .b = 250 },
        .lavenderblush => .{ .r = 255, .g = 240, .b = 245 },
        .lawngreen => .{ .r = 124, .g = 252, .b = 0 },
        .lemonchiffon => .{ .r = 255, .g = 250, .b = 205 },
        .lightblue => .{ .r = 173, .g = 216, .b = 230 },
        .lightcoral => .{ .r = 240, .g = 128, .b = 128 },
        .lightcyan => .{ .r = 224, .g = 255, .b = 255 },
        .lightgoldenrodyellow => .{ .r = 250, .g = 250, .b = 210 },
        .lightgray => .{ .r = 211, .g = 211, .b = 211 },
        .lightgreen => .{ .r = 144, .g = 238, .b = 144 },
        .lightgrey => .{ .r = 211, .g = 211, .b = 211 },
        .lightpink => .{ .r = 255, .g = 182, .b = 193 },
        .lightsalmon => .{ .r = 255, .g = 160, .b = 122 },
        .lightseagreen => .{ .r = 32, .g = 178, .b = 170 },
        .lightskyblue => .{ .r = 135, .g = 206, .b = 250 },
        .lightslategray => .{ .r = 119, .g = 136, .b = 153 },
        .lightslategrey => .{ .r = 119, .g = 136, .b = 153 },
        .lightsteelblue => .{ .r = 176, .g = 196, .b = 222 },
        .lightyellow => .{ .r = 255, .g = 255, .b = 224 },
        .lime => .{ .r = 0, .g = 255, .b = 0 },
        .limegreen => .{ .r = 50, .g = 205, .b = 50 },
        .linen => .{ .r = 250, .g = 240, .b = 230 },
        .magenta => .{ .r = 255, .g = 0, .b = 255 },
        .maroon => .{ .r = 128, .g = 0, .b = 0 },
        .mediumaquamarine => .{ .r = 102, .g = 205, .b = 170 },
        .mediumblue => .{ .r = 0, .g = 0, .b = 205 },
        .mediumorchid => .{ .r = 186, .g = 85, .b = 211 },
        .mediumpurple => .{ .r = 147, .g = 112, .b = 219 },
        .mediumseagreen => .{ .r = 60, .g = 179, .b = 113 },
        .mediumslateblue => .{ .r = 123, .g = 104, .b = 238 },
        .mediumspringgreen => .{ .r = 0, .g = 250, .b = 154 },
        .mediumturquoise => .{ .r = 72, .g = 209, .b = 204 },
        .mediumvioletred => .{ .r = 199, .g = 21, .b = 133 },
        .midnightblue => .{ .r = 25, .g = 25, .b = 112 },
        .mintcream => .{ .r = 245, .g = 255, .b = 250 },
        .mistyrose => .{ .r = 255, .g = 228, .b = 225 },
        .moccasin => .{ .r = 255, .g = 228, .b = 181 },
        .navajowhite => .{ .r = 255, .g = 222, .b = 173 },
        .navy => .{ .r = 0, .g = 0, .b = 128 },
        .oldlace => .{ .r = 253, .g = 245, .b = 230 },
        .olive => .{ .r = 128, .g = 128, .b = 0 },
        .olivedrab => .{ .r = 107, .g = 142, .b = 35 },
        .orange => .{ .r = 255, .g = 165, .b = 0 },
        .orangered => .{ .r = 255, .g = 69, .b = 0 },
        .orchid => .{ .r = 218, .g = 112, .b = 214 },
        .palegoldenrod => .{ .r = 238, .g = 232, .b = 170 },
        .palegreen => .{ .r = 152, .g = 251, .b = 152 },
        .paleturquoise => .{ .r = 175, .g = 238, .b = 238 },
        .palevioletred => .{ .r = 219, .g = 112, .b = 147 },
        .papayawhip => .{ .r = 255, .g = 239, .b = 213 },
        .peachpuff => .{ .r = 255, .g = 218, .b = 185 },
        .peru => .{ .r = 205, .g = 133, .b = 63 },
        .pink => .{ .r = 255, .g = 192, .b = 203 },
        .plum => .{ .r = 221, .g = 160, .b = 221 },
        .powderblue => .{ .r = 176, .g = 224, .b = 230 },
        .purple => .{ .r = 128, .g = 0, .b = 128 },
        .rebeccapurple => .{ .r = 102, .g = 51, .b = 153 },
        .red => .{ .r = 255, .g = 0, .b = 0 },
        .rosybrown => .{ .r = 188, .g = 143, .b = 143 },
        .royalblue => .{ .r = 65, .g = 105, .b = 225 },
        .saddlebrown => .{ .r = 139, .g = 69, .b = 19 },
        .salmon => .{ .r = 250, .g = 128, .b = 114 },
        .sandybrown => .{ .r = 244, .g = 164, .b = 96 },
        .seagreen => .{ .r = 46, .g = 139, .b = 87 },
        .seashell => .{ .r = 255, .g = 245, .b = 238 },
        .sienna => .{ .r = 160, .g = 82, .b = 45 },
        .silver => .{ .r = 192, .g = 192, .b = 192 },
        .skyblue => .{ .r = 135, .g = 206, .b = 235 },
        .slateblue => .{ .r = 106, .g = 90, .b = 205 },
        .slategray => .{ .r = 112, .g = 128, .b = 144 },
        .slategrey => .{ .r = 112, .g = 128, .b = 144 },
        .snow => .{ .r = 255, .g = 250, .b = 250 },
        .springgreen => .{ .r = 0, .g = 255, .b = 127 },
        .steelblue => .{ .r = 70, .g = 130, .b = 180 },
        .tan => .{ .r = 210, .g = 180, .b = 140 },
        .teal => .{ .r = 0, .g = 128, .b = 128 },
        .thistle => .{ .r = 216, .g = 191, .b = 216 },
        .tomato => .{ .r = 255, .g = 99, .b = 71 },
        .turquoise => .{ .r = 64, .g = 224, .b = 208 },
        .violet => .{ .r = 238, .g = 130, .b = 238 },
        .wheat => .{ .r = 245, .g = 222, .b = 179 },
        .white => .{ .r = 255, .g = 255, .b = 255 },
        .whitesmoke => .{ .r = 245, .g = 245, .b = 245 },
        .yellow => .{ .r = 255, .g = 255, .b = 0 },
        .yellowgreen => .{ .r = 154, .g = 205, .b = 50 },
    };
}

pub fn matrixMinMax(values: []const f32) ?struct { min: f32, max: f32 } {
    if (values.len == 0) return null;
    var min = values[0];
    var max = values[0];
    for (values[1..]) |v| {
        if (v < min) min = v;
        if (v > max) max = v;
    }
    return .{ .min = min, .max = max };
}

pub fn matrixBucket(value: f32, min: f32, max: f32, fill_num: u8) u8 {
    if (fill_num < 2) return 0;
    if (min == max) return fill_num - 1;
    if (!std.math.isFinite(value) or value <= min) return 0;
    if (value >= max) return fill_num - 1;
    const frac = (@as(f64, value) - @as(f64, min)) / (@as(f64, max) - @as(f64, min));
    const idx: u64 = @intFromFloat(@floor(frac * @as(f64, fill_num)));
    return @intCast(@min(idx, @as(u64, fill_num - 1)));
}

pub fn matrixShade(value: f32, min: f32, max: f32, fill_num: u8) MatrixShade {
    const bucket = matrixBucket(value, min, max, fill_num);
    const opacity: u8 = if (bucket == 0) 0 else @intCast(@as(u16, bucket) * 100 / (fill_num - 1));
    return .{ .bucket = bucket, .opacity = opacity };
}

pub fn premultiplyOpacity(rgb: Rgb, opacity: u8) ![4]u8 {
    if (opacity > 100) return error.InvalidOpacity;
    const alpha: u16 = @as(u16, opacity) * 255 / 100;
    const a: u8 = @intCast(alpha);
    const r: u8 = @intCast(@as(u16, rgb.r) * alpha / 255);
    const g: u8 = @intCast(@as(u16, rgb.g) * alpha / 255);
    const b: u8 = @intCast(@as(u16, rgb.b) * alpha / 255);
    return .{ r, g, b, a };
}

test "matrixMinMax" {
    const range = matrixMinMax(&[_]f32{ 3, -2, 5, 0 }).?;
    try testing.expectEqual(@as(f32, -2), range.min);
    try testing.expectEqual(@as(f32, 5), range.max);

    const single = matrixMinMax(&[_]f32{7}).?;
    try testing.expectEqual(@as(f32, 7), single.min);
    try testing.expectEqual(@as(f32, 7), single.max);

    try testing.expect(matrixMinMax(&.{}) == null);
}

test "matrixBucket equal width" {
    try testing.expectEqual(@as(u8, 0), matrixBucket(0, 0, 10, 2));
    try testing.expectEqual(@as(u8, 0), matrixBucket(4.99, 0, 10, 2));
    try testing.expectEqual(@as(u8, 1), matrixBucket(5, 0, 10, 2));
    try testing.expectEqual(@as(u8, 1), matrixBucket(10, 0, 10, 2));

    try testing.expectEqual(@as(u8, 0), matrixBucket(3.33, 0, 10, 3));
    try testing.expectEqual(@as(u8, 1), matrixBucket(3.34, 0, 10, 3));
    try testing.expectEqual(@as(u8, 1), matrixBucket(6.66, 0, 10, 3));
    try testing.expectEqual(@as(u8, 2), matrixBucket(6.67, 0, 10, 3));
    try testing.expectEqual(@as(u8, 2), matrixBucket(10, 0, 10, 3));

    try testing.expectEqual(@as(u8, 0), matrixBucket(0, 0, 10, 4));
    try testing.expectEqual(@as(u8, 1), matrixBucket(2.5, 0, 10, 4));
    try testing.expectEqual(@as(u8, 2), matrixBucket(5, 0, 10, 4));
    try testing.expectEqual(@as(u8, 3), matrixBucket(7.5, 0, 10, 4));
    try testing.expectEqual(@as(u8, 3), matrixBucket(10, 0, 10, 4));

    try testing.expectEqual(@as(u8, 2), matrixBucket(5, 5, 5, 3));
    try testing.expectEqual(@as(u8, 0), matrixBucket(-1, 0, 10, 3));
    try testing.expectEqual(@as(u8, 2), matrixBucket(11, 0, 10, 3));
    try testing.expectEqual(@as(u8, 0), matrixBucket(5, 0, 10, 1));
}

test "matrixShade opacity" {
    try testing.expectEqual(MatrixShade{ .bucket = 0, .opacity = 0 }, matrixShade(0, 0, 10, 2));
    try testing.expectEqual(MatrixShade{ .bucket = 1, .opacity = 100 }, matrixShade(10, 0, 10, 2));

    try testing.expectEqual(MatrixShade{ .bucket = 0, .opacity = 0 }, matrixShade(0, 0, 3, 3));
    try testing.expectEqual(MatrixShade{ .bucket = 1, .opacity = 50 }, matrixShade(1, 0, 3, 3));
    try testing.expectEqual(MatrixShade{ .bucket = 2, .opacity = 100 }, matrixShade(2, 0, 3, 3));

    try testing.expectEqual(@as(u8, 0), matrixShade(0, 0, 3, 4).opacity);
    try testing.expectEqual(@as(u8, 33), matrixShade(1, 0, 3, 4).opacity);
    try testing.expectEqual(@as(u8, 66), matrixShade(2, 0, 3, 4).opacity);
    try testing.expectEqual(@as(u8, 100), matrixShade(3, 0, 3, 4).opacity);
}

test "matrix shade rgba premultiplication" {
    try testing.expectEqual([4]u8{ 0, 0, 0, 0 }, try premultiplyOpacity(.{ .r = 255, .g = 0, .b = 0 }, 0));
    try testing.expectEqual([4]u8{ 127, 0, 0, 127 }, try premultiplyOpacity(.{ .r = 255, .g = 0, .b = 0 }, 50));
    try testing.expectEqual([4]u8{ 255, 0, 0, 255 }, try premultiplyOpacity(.{ .r = 255, .g = 0, .b = 0 }, 100));
    try testing.expectError(error.InvalidOpacity, premultiplyOpacity(.{ .r = 255, .g = 0, .b = 0 }, 101));
}
