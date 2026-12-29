const std = @import("std");
const testing = std.testing;

/// Number of contour levels drawn when `lines` gives no explicit count.
pub const default_level_count: u8 = 5;

/// Computes `n` contour levels evenly spaced strictly inside `[min, max]`:
/// `min + (i+1) * (max - min) / (n + 1)` for `i = 0..n-1`.
///
/// The endpoints are excluded on purpose: a level exactly at the global
/// minimum or maximum only touches isolated vertices or flat areas instead
/// of producing a contour line. A constant field has no interior, so it
/// yields no levels at all.
pub fn levels(alloc: std.mem.Allocator, min: f32, max: f32, n: usize) ![]f64 {
    if (n == 0 or !std.math.isFinite(min) or !std.math.isFinite(max) or min >= max) return alloc.alloc(f64, 0);
    const lo: f64 = min;
    const hi: f64 = max;
    const out = try alloc.alloc(f64, n);
    for (0..n) |i| {
        out[i] = lo + @as(f64, @floatFromInt(i + 1)) * (hi - lo) / @as(f64, @floatFromInt(n + 1));
    }
    return out;
}

test "levels are evenly spaced strictly inside the range" {
    const a = testing.allocator;
    {
        const ls = try levels(a, 0, 2, 3);
        defer a.free(ls);
        try testing.expectEqualSlices(f64, &[_]f64{ 0.5, 1.0, 1.5 }, ls);
    }
    {
        const ls = try levels(a, -2, 4, 3);
        defer a.free(ls);
        try testing.expectEqualSlices(f64, &[_]f64{ -0.5, 1.0, 2.5 }, ls);
    }
    {
        const ls = try levels(a, 0, 1, 1);
        defer a.free(ls);
        try testing.expectEqualSlices(f64, &[_]f64{0.5}, ls);
    }
    {
        const ls = try levels(a, 0, 5, 2);
        defer a.free(ls);
        try testing.expectEqualSlices(f64, &[_]f64{ 5.0 / 3.0, 10.0 / 3.0 }, ls);
    }
}

test "levels of a constant, empty, or inverted range" {
    const a = testing.allocator;
    const cases = [_]struct { min: f32, max: f32, n: usize }{
        .{ .min = 5, .max = 5, .n = 3 },
        .{ .min = 0, .max = 2, .n = 0 },
        .{ .min = 2, .max = 0, .n = 3 },
    };
    for (cases) |c| {
        const ls = try levels(a, c.min, c.max, c.n);
        defer a.free(ls);
        try testing.expectEqual(@as(usize, 0), ls.len);
    }
}
