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

pub const Point = struct { x: f64, y: f64 };
pub const Segment = struct { a: Point, b: Point };

const Vertex = struct { x: f64, y: f64, v: f64 };

/// Matrix cell `(r, c)` is a sample at the cell center in the same data
/// coordinates the grid uses: x = column + 0.5, y = dim_row - row - 0.5
/// (the first input row is at the top, exactly as in grid mode).
fn sample(values: []const f32, dim_row: usize, dim_col: usize, r: usize, c: usize) Vertex {
    return .{
        .x = @as(f64, @floatFromInt(c)) + 0.5,
        .y = @as(f64, @floatFromInt(dim_row - r)) - 0.5,
        .v = values[r * dim_col + c],
    };
}

/// A vertex exactly on the level counts as just above it, so every edge
/// either crosses the level strictly or not at all. This keeps a plateau at
/// the level from emitting spurious segments while still letting a contour
/// pass exactly through an on-level vertex (t = 0 or t = 1 lands on it).
fn adjusted(v: f64, level: f64, eps: f64) f64 {
    return if (v == level) level + eps else v;
}

/// Linear interpolation of the level crossing along one triangle edge, the
/// core of the PDAS contour algorithm. Returns null when the edge does not
/// cross the level (or carries a non-finite value).
fn crossing(a: Vertex, b: Vertex, level: f64, eps: f64) ?Point {
    if (!std.math.isFinite(a.v) or !std.math.isFinite(b.v)) return null;
    const va = adjusted(a.v, level, eps);
    const vb = adjusted(b.v, level, eps);
    if ((va < level) == (vb < level)) return null;
    const t = (level - va) / (vb - va);
    return .{ .x = a.x + t * (b.x - a.x), .y = a.y + t * (b.y - a.y) };
}

/// A triangle contributes one segment between its two level crossings (three
/// vertices always give an even number of crossings). Segments that collapse
/// onto a single point -- e.g. when the level passes exactly through the
/// shared cell-center vertex -- carry no line and are dropped.
fn emitTriangle(out: *std.ArrayList(Segment), alloc: std.mem.Allocator, t0: Vertex, t1: Vertex, t2: Vertex, level: f64, eps: f64) !void {
    var pts: [2]Point = undefined;
    var count: usize = 0;
    const edges = [_][2]Vertex{ .{ t0, t1 }, .{ t1, t2 }, .{ t2, t0 } };
    for (edges) |e| {
        if (crossing(e[0], e[1], level, eps)) |p| {
            if (count < 2) {
                pts[count] = p;
                count += 1;
            }
        }
    }
    if (count == 2) {
        const dx = pts[0].x - pts[1].x;
        const dy = pts[0].y - pts[1].y;
        if (@abs(dx) + @abs(dy) > 16.0 * eps) try out.append(alloc, .{ .a = pts[0], .b = pts[1] });
    }
}

/// Generates the contour segments of one level through a matrix sampled at
/// cell centers. Each group of four neighboring samples forms a quad, which
/// is split into four triangles around their mean center (this resolves
/// saddle cells without a preferred diagonal); every triangle is then
/// intersected with the level by linear edge interpolation.
///
/// Segment coordinates are matrix data coordinates (x in columns, y in
/// rows), so x runs 0.5 .. dim_col - 0.5 and y runs 0.5 .. dim_row - 0.5.
/// Fewer than two rows or columns, or a mismatched value count, yields no
/// segments.
pub fn segmentsForLevel(alloc: std.mem.Allocator, values: []const f32, dim_row: usize, dim_col: usize, level: f64) ![]Segment {
    if (dim_row < 2 or dim_col < 2 or values.len != dim_row * dim_col or !std.math.isFinite(level)) return alloc.alloc(Segment, 0);
    const eps = 1e-9 * @max(1.0, @abs(level));
    var out: std.ArrayList(Segment) = .empty;
    errdefer out.deinit(alloc);
    for (0..dim_row - 1) |r| {
        for (0..dim_col - 1) |c| {
            const a = sample(values, dim_row, dim_col, r, c);
            const b = sample(values, dim_row, dim_col, r, c + 1);
            const cc = sample(values, dim_row, dim_col, r + 1, c + 1);
            const d = sample(values, dim_row, dim_col, r + 1, c);
            const center = Vertex{
                .x = (a.x + b.x + cc.x + d.x) * 0.25,
                .y = (a.y + b.y + cc.y + d.y) * 0.25,
                .v = (a.v + b.v + cc.v + d.v) * 0.25,
            };
            try emitTriangle(&out, alloc, a, b, center, level, eps);
            try emitTriangle(&out, alloc, b, cc, center, level, eps);
            try emitTriangle(&out, alloc, cc, d, center, level, eps);
            try emitTriangle(&out, alloc, d, a, center, level, eps);
        }
    }
    return out.toOwnedSlice(alloc);
}

fn pointsClose(p: Point, q: Point) bool {
    // On-level vertices are nudged by eps (~1e-9) to keep crossings strict,
    // so interpolated points can sit that far off the exact vertex again.
    return @abs(p.x - q.x) < 1e-6 and @abs(p.y - q.y) < 1e-6;
}

fn expectSegment(segments: []const Segment, a: Point, b: Point) !void {
    for (segments) |s| {
        if ((pointsClose(s.a, a) and pointsClose(s.b, b)) or (pointsClose(s.a, b) and pointsClose(s.b, a))) return;
    }
    std.debug.print("expected segment ({d},{d})-({d},{d}) not found among {d} segments:\n", .{ a.x, a.y, b.x, b.y, segments.len });
    for (segments) |s| {
        std.debug.print("  ({d},{d})-({d},{d})\n", .{ s.a.x, s.a.y, s.b.x, s.b.y });
    }
    return error.TestExpectedEqual;
}

test "constant matrix produces no segments, including at the constant level" {
    const a = testing.allocator;
    const values: [9]f32 = @splat(3);
    for ([_]f64{ 1.0, 3.0, 5.0 }) |level| {
        const segs = try segmentsForLevel(a, &values, 3, 3, level);
        defer a.free(segs);
        try testing.expectEqual(@as(usize, 0), segs.len);
    }
}

test "horizontal ramp gives a vertical contour with no degenerate segments" {
    const a = testing.allocator;
    const values = [_]f32{ 0, 1, 0, 1 };
    const segs = try segmentsForLevel(a, &values, 2, 2, 0.5);
    defer a.free(segs);
    // x = 1 from y = 0.5 to y = 1.5, joined at the on-level center (1, 1).
    try testing.expectEqual(@as(usize, 2), segs.len);
    try expectSegment(segs, .{ .x = 1.0, .y = 1.5 }, .{ .x = 1.0, .y = 1.0 });
    try expectSegment(segs, .{ .x = 1.0, .y = 0.5 }, .{ .x = 1.0, .y = 1.0 });
}

test "vertical ramp gives a horizontal contour" {
    const a = testing.allocator;
    const values = [_]f32{ 0, 0, 1, 1 };
    const segs = try segmentsForLevel(a, &values, 2, 2, 0.5);
    defer a.free(segs);
    try testing.expectEqual(@as(usize, 2), segs.len);
    try expectSegment(segs, .{ .x = 1.5, .y = 1.0 }, .{ .x = 1.0, .y = 1.0 });
    try expectSegment(segs, .{ .x = 0.5, .y = 1.0 }, .{ .x = 1.0, .y = 1.0 });
}

test "saddle cell at the center level crosses through the center" {
    const a = testing.allocator;
    const values = [_]f32{ 0, 2, 2, 0 };
    const segs = try segmentsForLevel(a, &values, 2, 2, 1.0);
    defer a.free(segs);
    try testing.expectEqual(@as(usize, 4), segs.len);
    try expectSegment(segs, .{ .x = 1.0, .y = 1.5 }, .{ .x = 1.0, .y = 1.0 });
    try expectSegment(segs, .{ .x = 1.5, .y = 1.0 }, .{ .x = 1.0, .y = 1.0 });
    try expectSegment(segs, .{ .x = 1.0, .y = 0.5 }, .{ .x = 1.0, .y = 1.0 });
    try expectSegment(segs, .{ .x = 0.5, .y = 1.0 }, .{ .x = 1.0, .y = 1.0 });
}

test "level exactly at vertex values follows the diagonal exactly" {
    const a = testing.allocator;
    const values = [_]f32{ 0, 1, 1, 2 };
    const segs = try segmentsForLevel(a, &values, 2, 2, 1.0);
    defer a.free(segs);
    try testing.expectEqual(@as(usize, 2), segs.len);
    try expectSegment(segs, .{ .x = 1.5, .y = 1.5 }, .{ .x = 1.0, .y = 1.0 });
    try expectSegment(segs, .{ .x = 0.5, .y = 0.5 }, .{ .x = 1.0, .y = 1.0 });
}

test "peak in the middle of a 3x3 matrix closes an octagon" {
    const a = testing.allocator;
    const values = [_]f32{ 0, 0, 0, 0, 1, 0, 0, 0, 0 };
    const segs = try segmentsForLevel(a, &values, 3, 3, 0.5);
    defer a.free(segs);
    try testing.expectEqual(@as(usize, 8), segs.len);
    try expectSegment(segs, .{ .x = 1.5, .y = 2.0 }, .{ .x = 7.0 / 6.0, .y = 11.0 / 6.0 });
    try expectSegment(segs, .{ .x = 1.0, .y = 1.5 }, .{ .x = 7.0 / 6.0, .y = 11.0 / 6.0 });
}

test "too few samples or mismatched dimensions yield no segments" {
    const a = testing.allocator;
    const values = [_]f32{ 0, 1, 2, 3 };
    {
        const segs = try segmentsForLevel(a, &values, 1, 4, 0.5);
        defer a.free(segs);
        try testing.expectEqual(@as(usize, 0), segs.len);
    }
    {
        const segs = try segmentsForLevel(a, &values, 3, 3, 0.5);
        defer a.free(segs);
        try testing.expectEqual(@as(usize, 0), segs.len);
    }
}

pub const Crossing = struct {
    p: Point,
    /// Unit direction of the contour segment at the crossing (data space),
    /// used for tangent and orthogonal label rotation.
    dir: Point,
};

/// Finds the points where the line through `center` in direction `dir` (the
/// virtual clock line through the plot middle) crosses the given contour
/// segments. Every crossing with segment parameter u in [0, 1] is returned,
/// deduplicated so shared endpoints are not labeled twice.
///
/// When there are no proper crossings but a segment is collinear with the
/// clock line, the midpoint of the longest collinear segment is returned
/// instead, so a contour lying on the clock line still gets one label.
pub fn clockCrossings(alloc: std.mem.Allocator, segments: []const Segment, center: Point, dir: Point) ![]Crossing {
    const dir_len = @sqrt(dir.x * dir.x + dir.y * dir.y);
    if (dir_len == 0) return alloc.alloc(Crossing, 0);
    const dx = dir.x / dir_len;
    const dy = dir.y / dir_len;
    // Must stay well above the on-level epsilon (~1e-9) used in segment
    // generation, or nearly collinear segments are misread as proper
    // crossings at an endpoint instead of the collinear midpoint.
    const tol = 1e-6;

    var out: std.ArrayList(Crossing) = .empty;
    errdefer out.deinit(alloc);
    var best_len: f64 = 0;
    var best_mid = Point{ .x = 0, .y = 0 };
    var best_dir = Point{ .x = 0, .y = 0 };
    for (segments) |s| {
        const sx = s.b.x - s.a.x;
        const sy = s.b.y - s.a.y;
        const seg_len = @sqrt(sx * sx + sy * sy);
        const denom = sx * dy - sy * dx;
        if (@abs(denom) > tol * @max(1.0, seg_len)) {
            const u = ((center.x - s.a.x) * dy - (center.y - s.a.y) * dx) / denom;
            // Crossings exactly at a segment endpoint can land a hair
            // outside [0, 1] in floating point; tolerate and clamp it.
            if (u >= -tol and u <= 1.0 + tol) {
                const uc = @min(1.0, @max(0.0, u));
                const p = Point{ .x = s.a.x + uc * sx, .y = s.a.y + uc * sy };
                var duplicate = false;
                for (out.items) |q| {
                    if (@abs(p.x - q.p.x) < 1e-6 and @abs(p.y - q.p.y) < 1e-6) {
                        duplicate = true;
                        break;
                    }
                }
                if (!duplicate) try out.append(alloc, .{ .p = p, .dir = if (seg_len > 0) .{ .x = sx / seg_len, .y = sy / seg_len } else .{ .x = 0, .y = 0 } });
            }
        } else {
            const col = (s.a.x - center.x) * sy - (s.a.y - center.y) * sx;
            if (@abs(col) <= tol * @max(1.0, seg_len) and seg_len > best_len) {
                best_len = seg_len;
                best_mid = .{ .x = (s.a.x + s.b.x) * 0.5, .y = (s.a.y + s.b.y) * 0.5 };
                best_dir = .{ .x = sx / seg_len, .y = sy / seg_len };
            }
        }
    }
    if (out.items.len > 0 or best_len == 0) return out.toOwnedSlice(alloc);
    out.deinit(alloc);
    const single = try alloc.alloc(Crossing, 1);
    single[0] = .{ .p = best_mid, .dir = best_dir };
    return single;
}

test "clockCrossings collinear contour falls back to the longest segment midpoint" {
    const a = testing.allocator;
    const segments = [_]Segment{
        .{ .a = .{ .x = 1, .y = 1.5 }, .b = .{ .x = 1, .y = 1.0 } },
        .{ .a = .{ .x = 1, .y = 1.0 }, .b = .{ .x = 1, .y = 0.5 } },
    };
    const pts = try clockCrossings(a, &segments, .{ .x = 1, .y = 1 }, .{ .x = 0, .y = 1 });
    defer a.free(pts);
    try testing.expectEqual(@as(usize, 1), pts.len);
    try testing.expect(pointsClose(pts[0].p, .{ .x = 1, .y = 1.25 }));
}

test "clockCrossings horizontal clock line crosses each vertical segment" {
    const a = testing.allocator;
    const segments = [_]Segment{
        .{ .a = .{ .x = 0.75, .y = 0.5 }, .b = .{ .x = 0.75, .y = 1.5 } },
        .{ .a = .{ .x = 1.25, .y = 0.5 }, .b = .{ .x = 1.25, .y = 1.5 } },
    };
    const pts = try clockCrossings(a, &segments, .{ .x = 1, .y = 1 }, .{ .x = 1, .y = 0 });
    defer a.free(pts);
    try testing.expectEqual(@as(usize, 2), pts.len);
    try testing.expect(pointsClose(pts[0].p, .{ .x = 0.75, .y = 1.0 }));
    try testing.expect(pointsClose(pts[1].p, .{ .x = 1.25, .y = 1.0 }));
}

test "clockCrossings parallel but not collinear yields nothing" {
    const a = testing.allocator;
    const segments = [_]Segment{.{ .a = .{ .x = 0.75, .y = 0.5 }, .b = .{ .x = 0.75, .y = 1.5 } }};
    const pts = try clockCrossings(a, &segments, .{ .x = 1, .y = 1 }, .{ .x = 0, .y = 1 });
    defer a.free(pts);
    try testing.expectEqual(@as(usize, 0), pts.len);
}

test "clockCrossings diagonal clock line" {
    const a = testing.allocator;
    const segments = [_]Segment{.{ .a = .{ .x = 1.25, .y = 0.5 }, .b = .{ .x = 1.25, .y = 1.5 } }};
    const pts = try clockCrossings(a, &segments, .{ .x = 1, .y = 1 }, .{ .x = 1, .y = 1 });
    defer a.free(pts);
    try testing.expectEqual(@as(usize, 1), pts.len);
    try testing.expect(pointsClose(pts[0].p, .{ .x = 1.25, .y = 1.25 }));
}

test "clockCrossings deduplicates shared segment endpoints" {
    const a = testing.allocator;
    const segments = [_]Segment{
        .{ .a = .{ .x = 0.5, .y = 1.0 }, .b = .{ .x = 1.0, .y = 1.0 } },
        .{ .a = .{ .x = 1.0, .y = 1.0 }, .b = .{ .x = 1.5, .y = 1.0 } },
    };
    const pts = try clockCrossings(a, &segments, .{ .x = 1, .y = 1 }, .{ .x = 0, .y = 1 });
    defer a.free(pts);
    try testing.expectEqual(@as(usize, 1), pts.len);
    try testing.expect(pointsClose(pts[0].p, .{ .x = 1.0, .y = 1.0 }));
}
