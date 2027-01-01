const std = @import("std");
const testing = std.testing;
const z2d = @import("z2d");
const inputs = @import("plot_types");
const pt2d = @import("pt2d");
const polygon2d = @import("polygon2d");
const text_metrics = @import("text_metrics.zig");
const colors = @import("colors");
const contour = @import("contour.zig");
const colorNameToRGB = colors.colorNameToRGB;

const Vector = inputs.Vector;
const InputElement = inputs.InputElement;
const InputElementRow = inputs.InputElementRow;
const Inputs = inputs.Inputs;
const ValsRange = inputs.ValsRange;
const determine_pane_bounds = inputs.determine_pane_bounds;
const determine_pane_bounds_with_end = inputs.determine_pane_bounds_with_end;

const CoordinateType = enum {
    xy,
    polar,
};

const pi: f32 = 3.14159265359;

/// Converts a polar vector (r, phi_degrees) to Cartesian (x, y).
fn polarToCartesian(v: Vector) Vector {
    const angle_rad = v.y * pi / 180.0;
    return Vector{ .x = v.x * @cos(angle_rad), .y = v.x * @sin(angle_rad) };
}

test "getAnchorPoint" {
    const TestPoint = struct { x: f32, y: f32 };
    const TestAnchorPoint = union(enum) { point: TestPoint, fraction: void, beginning: void, end: void, middle: void };
    const TestAnchor = struct { point: TestAnchorPoint };
    const TestOp = union(enum) { anchor: TestAnchor, rotate: void, scale: void, mirror: void, none: void };
    const TestOps = struct { ops: []const TestOp };
    const TestPair = struct { operation: TestOps };

    // Empty pairs
    try testing.expectEqual(@as(?Vector, null), getAnchorPoint(&[0]TestPair{}, 0));

    // Single anchor at (5,6)
    const op1 = TestOp{ .anchor = .{ .point = .{ .point = .{ .x = 5.0, .y = 6.0 } } } };
    const pair1 = TestPair{ .operation = .{ .ops = &[1]TestOp{op1} } };
    const r1 = getAnchorPoint(&[1]TestPair{pair1}, 0);
    try testing.expectEqual(@as(f32, 5.0), r1.?.x);
    try testing.expectEqual(@as(f32, 6.0), r1.?.y);

    // Multiple ops, returns the last anchor point
    const op2a = TestOp{ .rotate = {} };
    const op2b = TestOp{ .anchor = .{ .point = .{ .point = .{ .x = 1.0, .y = 2.0 } } } };
    const op2c = TestOp{ .anchor = .{ .point = .{ .point = .{ .x = 3.0, .y = 4.0 } } } };
    const pair2 = TestPair{ .operation = .{ .ops = &[3]TestOp{ op2a, op2b, op2c } } };
    const r2 = getAnchorPoint(&[1]TestPair{pair2}, 0);
    try testing.expectEqual(@as(f32, 3.0), r2.?.x);
    try testing.expectEqual(@as(f32, 4.0), r2.?.y);

    // Non-point anchor (fraction) is skipped
    const op3a = TestOp{ .anchor = .{ .point = .{ .fraction = {} } } };
    const pair3 = TestPair{ .operation = .{ .ops = &[1]TestOp{op3a} } };
    try testing.expectEqual(@as(?Vector, null), getAnchorPoint(&[1]TestPair{pair3}, 0));

    // Index out of bounds
    try testing.expectEqual(@as(?Vector, null), getAnchorPoint(&[1]TestPair{pair1}, 5));
}

/// Returns the last explicit point anchor for a given output, or null if none found.
///
/// Scans all operations in the transformation pair for the given output index,
/// returning the coordinates of the last one that is an anchor with an explicit point.
/// Non-anchor ops (rotate, scale, mirror) and non-point anchors (fraction, beginning,
/// end, middle) are ignored.
///
/// Example:
/// ```
/// const pt = getAnchorPoint(&pairs, 0);
/// // pt = Vector{ .x = last_anchor.x, .y = last_anchor.y } or null
/// ```
fn getAnchorPoint(transformationPairs: anytype, output_index: usize) ?Vector {
    if (transformationPairs.len == 0 or output_index >= transformationPairs.len) {
        return null;
    }
    const pair = transformationPairs[output_index];
    const ops = pair.operation.ops;
    if (ops.len == 0) {
        return null;
    }
    var last_pin: ?Vector = null;
    for (ops) |op| {
        if (op == .anchor and op.anchor.point == .point) {
            const p = op.anchor.point.point;
            last_pin = Vector{ .x = p.x, .y = p.y };
        }
    }
    return last_pin;
}

/// A rendered plot image, returned as RGBA pixel data.
pub const RenderedImage = struct {
    pixels: []z2d.pixel.RGBA,
    width: i32,
    height: i32,
    allocator: std.mem.Allocator,
};

/// Resolved line style: width, color, cap mode, and join mode.
/// Dashing is applied directly to the context during resolution.
const LineStyle = struct {
    width: f64,
    r: u8,
    g: u8,
    b: u8,
    a: u8,
    cap_mode: z2d.options.CapMode,
    join_mode: z2d.options.JoinMode,
};

test "countVectors" {
    const TestElem = union(enum) { point: struct { x: f32, y: f32 }, vector: struct { x: f32, y: f32 }, vectors: []const struct { x: f32, y: f32 } };
    const TestRow = struct { row: []const TestElem };

    // Two vectors, one point
    const row1 = TestRow{ .row = &[3]TestElem{
        .{ .vector = .{ .x = 1, .y = 2 } },
        .{ .point = .{ .x = 3, .y = 4 } },
        .{ .vector = .{ .x = 5, .y = 6 } },
    } };
    try testing.expectEqual(@as(usize, 2), countVectors(&row1));

    // Only points
    const row2 = TestRow{ .row = &[2]TestElem{
        .{ .point = .{ .x = 1, .y = 2 } },
        .{ .point = .{ .x = 3, .y = 4 } },
    } };
    try testing.expectEqual(@as(usize, 0), countVectors(&row2));

    // Empty row
    const row3 = TestRow{ .row = &[0]TestElem{} };
    try testing.expectEqual(@as(usize, 0), countVectors(&row3));

    // All vectors
    const row4 = TestRow{ .row = &[3]TestElem{
        .{ .vector = .{ .x = 1, .y = 1 } },
        .{ .vector = .{ .x = 2, .y = 2 } },
        .{ .vector = .{ .x = 3, .y = 3 } },
    } };
    try testing.expectEqual(@as(usize, 3), countVectors(&row4));
}

/// Counts the number of vector elements in an input row.
/// Point elements are ignored.
///
/// Example:
/// ```
/// const n = countVectors(row);
/// // n = number of InputElement.vector entries in the row
/// ```
fn countVectors(row: anytype) usize {
    var count: usize = 0;
    for (row.row) |elem| {
        switch (elem) {
            .vector => count += 1,
            .vectors => |vs| count += vs.len,
            else => {},
        }
    }
    return count;
}

/// Checks whether ops are begin/end pairs produced by processOriginFixed.
/// Each pair must have a delta equal to the sum of input vectors.
fn isBeginEndPairs(ops: anytype, input_data: anytype, row_idx: usize) bool {
    if (ops.len % 2 != 0 or row_idx >= input_data.input.len) return false;
    const input_row = input_data.input[row_idx];
    var sum_x: f32 = 0;
    var sum_y: f32 = 0;
    for (input_row.row) |elem| {
        switch (elem) {
            .vector => |v| {
                sum_x += v.x;
                sum_y += v.y;
            },
            .vectors => |vs| {
                for (vs) |v| {
                    sum_x += v.x;
                    sum_y += v.y;
                }
            },
            else => {},
        }
    }
    for (0..ops.len / 2) |i| {
        const begin_op = ops[i * 2];
        const end_op = ops[i * 2 + 1];
        if (begin_op != .anchor or begin_op.anchor.point != .point or
            end_op != .anchor or end_op.anchor.point != .point)
        {
            return false;
        }
        const dx = end_op.anchor.point.point.x - begin_op.anchor.point.point.x;
        const dy = end_op.anchor.point.point.y - begin_op.anchor.point.point.y;
        if (@abs(dx - sum_x) > 0.001 or @abs(dy - sum_y) > 0.001) {
            return false;
        }
    }
    return true;
}

test "updateBounds" {
    var minX: f32 = 0;
    var maxX: f32 = 0;
    var minY: f32 = 0;
    var maxY: f32 = 0;
    var initialized = false;

    // First call initializes bounds to the point
    updateBounds(5.0, 10.0, &minX, &maxX, &minY, &maxY, &initialized);
    try testing.expect(initialized);
    try testing.expectEqual(@as(f32, 5.0), minX);
    try testing.expectEqual(@as(f32, 5.0), maxX);
    try testing.expectEqual(@as(f32, 10.0), minY);
    try testing.expectEqual(@as(f32, 10.0), maxY);

    // Wider point expands max
    updateBounds(15.0, 20.0, &minX, &maxX, &minY, &maxY, &initialized);
    try testing.expectEqual(@as(f32, 5.0), minX);
    try testing.expectEqual(@as(f32, 15.0), maxX);
    try testing.expectEqual(@as(f32, 10.0), minY);
    try testing.expectEqual(@as(f32, 20.0), maxY);

    // Negative point expands min
    updateBounds(-5.0, -10.0, &minX, &maxX, &minY, &maxY, &initialized);
    try testing.expectEqual(@as(f32, -5.0), minX);
    try testing.expectEqual(@as(f32, 15.0), maxX);
    try testing.expectEqual(@as(f32, -10.0), minY);
    try testing.expectEqual(@as(f32, 20.0), maxY);

    // Point within existing bounds does not change them
    updateBounds(0.0, 0.0, &minX, &maxX, &minY, &maxY, &initialized);
    try testing.expectEqual(@as(f32, -5.0), minX);
    try testing.expectEqual(@as(f32, 15.0), maxX);
    try testing.expectEqual(@as(f32, -10.0), minY);
    try testing.expectEqual(@as(f32, 20.0), maxY);
}

/// Updates running min/max bounds with a new point. Initializes bounds on first call.
///
/// Example:
/// ```
/// updateBounds(1.0, 2.0, &minX, &maxX, &minY, &maxY, &initialized);
/// ```
fn updateBounds(px: f32, py: f32, minX: *f32, maxX: *f32, minY: *f32, maxY: *f32, initialized: *bool) void {
    if (!initialized.*) {
        minX.* = px;
        maxX.* = px;
        minY.* = py;
        maxY.* = py;
        initialized.* = true;
    }
    if (px < minX.*) minX.* = px;
    if (px > maxX.*) maxX.* = px;
    if (py < minY.*) minY.* = py;
    if (py > maxY.*) maxY.* = py;
}

test "walkInputRowBounds" {
    const TestVec = struct { x: f32, y: f32 };
    const TestElem = union(enum) { point: TestVec, vector: TestVec, vectors: []const TestVec, polygon: []const []const TestVec, matrix2d: struct { dim_row: u16, dim_col: u16, values: []const f32 } };
    const TestRow = struct { row: []const TestElem };
    const TestInputs = struct { input: []const TestRow };

    var minX: f32 = 0;
    var maxX: f32 = 0;
    var minY: f32 = 0;
    var maxY: f32 = 0;
    var initialized = false;

    // Start at (10,10), then vector (1,2) -> (11,12), then point (0,0) -> (0,0)
    const row = TestRow{ .row = &[2]TestElem{
        .{ .vector = .{ .x = 1.0, .y = 2.0 } },
        .{ .point = .{ .x = 0.0, .y = 0.0 } },
    } };
    const test_inputs = TestInputs{ .input = &[1]TestRow{row} };

    walkInputRowBounds(10.0, 10.0, &test_inputs, 0, &minX, &maxX, &minY, &maxY, &initialized, CoordinateType.xy);
    try testing.expect(initialized);
    // After start (10,10): bounds = (10,10,10,10)
    // After vector (1,2): cur = (11,12), bounds = (10,11,10,12)
    // After point (0,0): cur = (0,0), bounds = (0,11,0,12)
    try testing.expectEqual(@as(f32, 0.0), minX);
    try testing.expectEqual(@as(f32, 11.0), maxX);
    try testing.expectEqual(@as(f32, 0.0), minY);
    try testing.expectEqual(@as(f32, 12.0), maxY);

    // idx out of range — no change
    updateBounds(100.0, 100.0, &minX, &maxX, &minY, &maxY, &initialized);
    walkInputRowBounds(0.0, 0.0, &test_inputs, 5, &minX, &maxX, &minY, &maxY, &initialized, CoordinateType.xy);
    try testing.expectEqual(@as(f32, 100.0), maxX);
}

test "walkInputRowBounds polar cumulative" {
    const Vec = struct { x: f32, y: f32 };
    const TestElem = union(enum) { point: Vec, vector: Vec, vectors: []const Vec, polygon: []const []const Vec, matrix2d: struct { dim_row: u16, dim_col: u16, values: []const f32 } };
    const TestRow = struct { row: []const TestElem };
    const TestInputs = struct { input: []const TestRow };

    // [[1,45], [1,10], [2,10]] in polar -> cumulative angles 45, 55, 65 degrees
    const vs = &[3]Vec{
        .{ .x = 1.0, .y = 45.0 },
        .{ .x = 1.0, .y = 10.0 },
        .{ .x = 2.0, .y = 10.0 },
    };
    const row = TestRow{ .row = &[1]TestElem{.{ .vectors = vs }} };
    const test_inputs = TestInputs{ .input = &[1]TestRow{row} };

    var minX: f32 = 0;
    var maxX: f32 = 0;
    var minY: f32 = 0;
    var maxY: f32 = 0;
    var initialized = false;

    walkInputRowBounds(0.0, 0.0, &test_inputs, 0, &minX, &maxX, &minY, &maxY, &initialized, CoordinateType.polar);
    try testing.expect(initialized);
    // After first vector (45°): (cos45, sin45) ~ (0.707, 0.707)
    // After second vector (55°): (0.707+cos55, 0.707+sin55) ~ (1.281, 1.526)
    // After third vector (65°): (1.281+2*cos65, 1.526+2*sin65) ~ (2.127, 3.339)
    try testing.expectApproxEqAbs(@as(f32, 0.0), minX, 0.001);
    try testing.expectApproxEqAbs(@as(f32, 2.126), maxX, 0.001);
    try testing.expectApproxEqAbs(@as(f32, 0.0), minY, 0.001);
    try testing.expectApproxEqAbs(@as(f32, 3.339), maxY, 0.001);
}

/// Walks through input vectors/points from a starting position, updating bounds
/// at each step. Vectors accumulate, points replace the current position.
/// For polar coordinates, angles are cumulative across the row.
///
/// Example:
/// ```
fn walkInputRowBounds(start_x: f32, start_y: f32, input_data: anytype, row_idx: usize, minX: *f32, maxX: *f32, minY: *f32, maxY: *f32, initialized: *bool, coordinate_type: anytype) void {
    if (row_idx >= input_data.input.len) return;
    const input_row = input_data.input[row_idx];
    var heading: f32 = 0.0;
    for (input_row.row) |elem| {
        switch (elem) {
            .vector => |v| {
                var dx = v.x;
                var dy = v.y;
                if (coordinate_type == .polar) {
                    heading += v.y;
                    const angle_rad = heading * pi / 180.0;
                    dx = v.x * @cos(angle_rad);
                    dy = v.x * @sin(angle_rad);
                }
                updateBounds(start_x, start_y, minX, maxX, minY, maxY, initialized);
                updateBounds(start_x + dx, start_y + dy, minX, maxX, minY, maxY, initialized);
            },
            .vectors => |vs| {
                var cur_x = start_x;
                var cur_y = start_y;
                updateBounds(cur_x, cur_y, minX, maxX, minY, maxY, initialized);
                for (vs) |v| {
                    var dx = v.x;
                    var dy = v.y;
                    if (coordinate_type == .polar) {
                        heading += v.y;
                        const angle_rad = heading * pi / 180.0;
                        dx = v.x * @cos(angle_rad);
                        dy = v.x * @sin(angle_rad);
                    }
                    cur_x += dx;
                    cur_y += dy;
                    updateBounds(cur_x, cur_y, minX, maxX, minY, maxY, initialized);
                }
            },
            .point => |p| {
                if (coordinate_type == .polar) {
                    const angle_rad = p.y * pi / 180.0;
                    updateBounds(p.x * @cos(angle_rad), p.x * @sin(angle_rad), minX, maxX, minY, maxY, initialized);
                } else {
                    updateBounds(p.x, p.y, minX, maxX, minY, maxY, initialized);
                }
            },
            .polygon => |rings| {
                for (rings) |ring| {
                    for (ring) |p| {
                        if (coordinate_type == .polar) {
                            const angle_rad = p.y * pi / 180.0;
                            updateBounds(p.x * @cos(angle_rad), p.x * @sin(angle_rad), minX, maxX, minY, maxY, initialized);
                        } else {
                            updateBounds(p.x, p.y, minX, maxX, minY, maxY, initialized);
                        }
                    }
                }
            },
            .matrix2d => {},
        }
    }
}

fn walkPolygonStepsBounds(steps: anytype, minX: *f32, maxX: *f32, minY: *f32, maxY: *f32, initialized: *bool, coordinate_type: anytype) void {
    for (steps) |step| {
        for (step.rings) |ring| {
            for (ring) |p| {
                if (coordinate_type == .polar) {
                    const angle_rad = p.y * pi / 180.0;
                    updateBounds(p.x * @cos(angle_rad), p.x * @sin(angle_rad), minX, maxX, minY, maxY, initialized);
                } else {
                    updateBounds(p.x, p.y, minX, maxX, minY, maxY, initialized);
                }
            }
        }
    }
}

test "computeBounds" {
    const TestPoint = struct { x: f32, y: f32 };
    const TestAnchorPoint = union(enum) { point: TestPoint, fraction: void, beginning: void, end: void, middle: void };
    const TestAnchor = struct { point: TestAnchorPoint };
    const TestOp = union(enum) { anchor: TestAnchor, rotate: void, scale: void, mirror: void, none: void };
    const TestOps = struct { ops: []const TestOp };
    const TestPair = struct { operation: TestOps };

    const TestVec = struct { x: f32, y: f32 };
    const TestElem = union(enum) { point: TestVec, vector: TestVec, vectors: []const TestVec, polygon: []const []const TestVec, matrix2d: struct { dim_row: u16, dim_col: u16, values: []const f32 } };
    const TestRow = struct { row: []const TestElem };
    const TestInputs = struct { input: []const TestRow };
    const TestMapping = struct { from: usize, to: usize };

    // Fixed mode: one begin/end pair (1,1)->(5,5)
    const op_fixed = [_]TestOp{
        .{ .anchor = .{ .point = .{ .point = .{ .x = 1.0, .y = 1.0 } } } },
        .{ .anchor = .{ .point = .{ .point = .{ .x = 5.0, .y = 5.0 } } } },
    };
    const pair_fixed = TestPair{ .operation = .{ .ops = &op_fixed } };
    const outputs_fixed = struct { transformationPairs: []const TestPair }{ .transformationPairs = &[1]TestPair{pair_fixed} };
    const inputs_empty = TestInputs{ .input = &[0]TestRow{} };
    const r1 = computeBounds(&[0]u8{}, &outputs_fixed, &inputs_empty, &[1]enum { coord, origin, fixed }{.fixed}, &[1]CoordinateType{.xy}, &[0]TestMapping{});
    try testing.expectEqual(@as(f32, 1.0), r1.x[0]);
    try testing.expectEqual(@as(f32, 5.0), r1.x[1]);
    try testing.expectEqual(@as(f32, 1.0), r1.y[0]);
    try testing.expectEqual(@as(f32, 5.0), r1.y[1]);

    // Coord mode: all anchor points
    const op_coord = [_]TestOp{
        .{ .anchor = .{ .point = .{ .point = .{ .x = 2.0, .y = 3.0 } } } },
        .{ .anchor = .{ .point = .{ .point = .{ .x = 7.0, .y = 1.0 } } } },
    };
    const pair_coord = TestPair{ .operation = .{ .ops = &op_coord } };
    const outputs_coord = struct { transformationPairs: []const TestPair }{ .transformationPairs = &[1]TestPair{pair_coord} };
    const r2 = computeBounds(&[0]u8{}, &outputs_coord, &inputs_empty, &[1]enum { coord, origin, fixed }{.coord}, &[1]CoordinateType{.xy}, &[0]TestMapping{});
    try testing.expectEqual(@as(f32, 2.0), r2.x[0]);
    try testing.expectEqual(@as(f32, 7.0), r2.x[1]);
    try testing.expectEqual(@as(f32, 1.0), r2.y[0]);
    try testing.expectEqual(@as(f32, 3.0), r2.y[1]);

    // Origin mode: begin/end pair (100,100)->(103,104)
    const row = TestRow{ .row = &[1]TestElem{.{ .vector = .{ .x = 3.0, .y = 4.0 } }} };
    const test_inputs = TestInputs{ .input = &[1]TestRow{row} };
    const op_origin = [_]TestOp{
        .{ .anchor = .{ .point = .{ .point = .{ .x = 100.0, .y = 100.0 } } } },
        .{ .anchor = .{ .point = .{ .point = .{ .x = 103.0, .y = 104.0 } } } },
    };
    const pair_origin = TestPair{ .operation = .{ .ops = &op_origin } };
    const outputs_origin = struct { transformationPairs: []const TestPair }{ .transformationPairs = &[1]TestPair{pair_origin} };
    const r3 = computeBounds(&[0]u8{}, &outputs_origin, &test_inputs, &[1]enum { coord, origin, fixed }{.origin}, &[1]CoordinateType{.xy}, &[0]TestMapping{});
    // begin=(100,100), end=(103,104), bounds cover (100,100) and (103,104)
    try testing.expectEqual(@as(f32, 100.0), r3.x[0]);
    try testing.expectEqual(@as(f32, 103.0), r3.x[1]);
    try testing.expectEqual(@as(f32, 100.0), r3.y[0]);
    try testing.expectEqual(@as(f32, 104.0), r3.y[1]);

    // Empty outputs -> default bounds (0,0)-(1,1)
    const outputs_empty = struct { transformationPairs: []const TestPair }{ .transformationPairs = &[0]TestPair{} };
    const r4 = computeBounds(&[0]u8{}, &outputs_empty, &inputs_empty, &[0]enum { coord, origin, fixed }{}, &[0]CoordinateType{}, &[0]TestMapping{});
    try testing.expectEqual(@as(f32, 0.0), r4.x[0]);
    try testing.expectEqual(@as(f32, 1.0), r4.x[1]);
    try testing.expectEqual(@as(f32, 0.0), r4.y[0]);
    try testing.expectEqual(@as(f32, 1.0), r4.y[1]);

    // Single anchor: walk from anchor point
    const op_single = [_]TestOp{
        .{ .anchor = .{ .point = .{ .point = .{ .x = 5.0, .y = 5.0 } } } },
    };
    const pair_single = TestPair{ .operation = .{ .ops = &op_single } };
    const outputs_single = struct { transformationPairs: []const TestPair }{ .transformationPairs = &[1]TestPair{pair_single} };
    const r5 = computeBounds(&[0]u8{}, &outputs_single, &test_inputs, &[1]enum { coord, origin, fixed }{.fixed}, &[1]CoordinateType{.xy}, &[0]TestMapping{});
    // start=(5,5), vector=(3,4) -> end=(8,9), bounds cover (5,5) and (8,9)
    try testing.expectEqual(@as(f32, 5.0), r5.x[0]);
    try testing.expectEqual(@as(f32, 8.0), r5.x[1]);
    try testing.expectEqual(@as(f32, 5.0), r5.y[0]);
    try testing.expectEqual(@as(f32, 9.0), r5.y[1]);

    // Single anchor with polar multi-segment: cumulative angles
    const polar_vs = &[3]TestVec{
        .{ .x = 1.0, .y = 45.0 },
        .{ .x = 1.0, .y = 10.0 },
        .{ .x = 2.0, .y = 10.0 },
    };
    const polar_row = TestRow{ .row = &[1]TestElem{.{ .vectors = polar_vs }} };
    const polar_inputs = TestInputs{ .input = &[1]TestRow{polar_row} };
    const r6 = computeBounds(&[0]u8{}, &outputs_single, &polar_inputs, &[1]enum { coord, origin, fixed }{.fixed}, &[1]CoordinateType{.polar}, &[0]TestMapping{});
    // start=(5,5), polar vectors with cumulative heading 45, 55, 65
    // end ~ (5+2.126, 5+3.339) = (7.126, 8.339)
    try testing.expectApproxEqAbs(@as(f32, 5.0), r6.x[0], 0.001);
    try testing.expectApproxEqAbs(@as(f32, 7.126), r6.x[1], 0.001);
    try testing.expectApproxEqAbs(@as(f32, 5.0), r6.y[0], 0.001);
    try testing.expectApproxEqAbs(@as(f32, 8.339), r6.y[1], 0.001);

    // Pt2d: input points contribute their bounds directly, plus any explicit-point
    // anchor ops (the markers that are actually drawn)
    const TestPointShape = struct { value: enum { circle, square } };
    const TestPointSize = struct { value: u16 };
    const TestAttrs = struct { pointShape: ?TestPointShape, pointSize: ?TestPointSize };
    const TestStyleValue = struct { styleType: enum { vec2d, pt2d, poly2d, m2d }, attributes: ?TestAttrs };
    const TestStyle = struct { styleValue: TestStyleValue };
    const p_styles = [_]TestStyle{
        .{ .styleValue = .{ .styleType = .pt2d, .attributes = .{ .pointShape = .{ .value = .circle }, .pointSize = .{ .value = 10 } } } },
    };
    const p_mappings = [_]TestMapping{.{ .from = 0, .to = 0 }};
    const p_row = TestRow{ .row = &[2]TestElem{
        .{ .point = .{ .x = 3.0, .y = 4.0 } },
        .{ .point = .{ .x = -1.0, .y = 2.0 } },
    } };
    const p_inputs = TestInputs{ .input = &[1]TestRow{p_row} };
    const r7 = computeBounds(&p_styles, &outputs_single, &p_inputs, &[1]enum { coord, origin, fixed }{.fixed}, &[1]CoordinateType{.xy}, &p_mappings);
    // points (3,4) and (-1,2), plus the anchor op (5,5)
    try testing.expectEqual(@as(f32, -1.0), r7.x[0]);
    try testing.expectEqual(@as(f32, 5.0), r7.x[1]);
    try testing.expectEqual(@as(f32, 2.0), r7.y[0]);
    try testing.expectEqual(@as(f32, 5.0), r7.y[1]);

    // Pt2d polar: point (2,45) -> (2cos45, 2sin45) ~ (1.414, 1.414)
    const polar_p_row = TestRow{ .row = &[1]TestElem{.{ .point = .{ .x = 2.0, .y = 45.0 } }} };
    const polar_p_inputs = TestInputs{ .input = &[1]TestRow{polar_p_row} };
    const r8 = computeBounds(&p_styles, &outputs_single, &polar_p_inputs, &[1]enum { coord, origin, fixed }{.fixed}, &[1]CoordinateType{.polar}, &p_mappings);
    // point (2,45) -> (1.414, 1.414), plus the anchor op (5,5) in polar -> (5cos5, 5sin5) ~ (4.981, 0.4358)
    try testing.expectApproxEqAbs(@as(f32, 1.4142), r8.x[0], 0.001);
    try testing.expectApproxEqAbs(@as(f32, 4.9810), r8.x[1], 0.001);
    try testing.expectApproxEqAbs(@as(f32, 0.4358), r8.y[0], 0.001);
    try testing.expectApproxEqAbs(@as(f32, 1.4142), r8.y[1], 0.001);

    // Poly2d: every ring vertex contributes its bounds, plus any explicit-point
    // anchor ops (mirroring the pt2d case).
    const poly_styles = [_]TestStyle{
        .{ .styleValue = .{ .styleType = .poly2d, .attributes = null } },
    };
    const poly_ring_a = &[3]TestVec{
        .{ .x = 0.0, .y = 0.0 },
        .{ .x = 4.0, .y = -2.0 },
        .{ .x = 1.0, .y = 6.0 },
    };
    const poly_ring_b = &[2]TestVec{
        .{ .x = -3.0, .y = 1.0 },
        .{ .x = 2.0, .y = 2.0 },
    };
    const poly_row = TestRow{ .row = &[1]TestElem{.{ .polygon = &[2][]const TestVec{ poly_ring_a, poly_ring_b } }} };
    const poly_inputs = TestInputs{ .input = &[1]TestRow{poly_row} };
    const r9 = computeBounds(&poly_styles, &outputs_single, &poly_inputs, &[1]enum { coord, origin, fixed }{.fixed}, &[1]CoordinateType{.xy}, &p_mappings);
    // ring vertices span x in [-3,4], y in [-2,6], plus the anchor op (5,5)
    try testing.expectEqual(@as(f32, -3.0), r9.x[0]);
    try testing.expectEqual(@as(f32, 5.0), r9.x[1]);
    try testing.expectEqual(@as(f32, -2.0), r9.y[0]);
    try testing.expectEqual(@as(f32, 6.0), r9.y[1]);

    // Explicit polygon steps, rather than raw input or flattened anchors, define
    // the bounds of the states that will actually be drawn.
    const TestPolygonStep = struct { rings: []const []const TestVec };
    const TestStepPair = struct {
        operation: TestOps,
        polygonSteps: ?[]const TestPolygonStep,
    };
    const step_ring_a = &[1]TestVec{.{ .x = -4.0, .y = -5.0 }};
    const step_ring_b = &[2]TestVec{ .{ .x = 7.0, .y = 8.0 }, .{ .x = 6.0, .y = 9.0 } };
    const step_rings_a = &[1][]const TestVec{step_ring_a};
    const step_rings_b = &[1][]const TestVec{step_ring_b};
    const polygon_steps = &[2]TestPolygonStep{ .{ .rings = step_rings_a }, .{ .rings = step_rings_b } };
    const step_pair = TestStepPair{ .operation = .{ .ops = &op_single }, .polygonSteps = polygon_steps };
    const step_outputs = struct { transformationPairs: []const TestStepPair }{ .transformationPairs = &[1]TestStepPair{step_pair} };
    const r10 = computeBounds(&poly_styles, &step_outputs, &poly_inputs, &[1]enum { coord, origin, fixed }{.fixed}, &[1]CoordinateType{.xy}, &p_mappings);
    try testing.expectEqual(@as(f32, -4.0), r10.x[0]);
    try testing.expectEqual(@as(f32, 7.0), r10.x[1]);
    try testing.expectEqual(@as(f32, -5.0), r10.y[0]);
    try testing.expectEqual(@as(f32, 9.0), r10.y[1]);

    // Polygon steps are already Cartesian, even when the input style is polar.
    const cartesian_step_ring = &[2]TestVec{ .{ .x = 2.0, .y = 0.0 }, .{ .x = 0.0, .y = 2.0 } };
    const cartesian_step_rings = &[1][]const TestVec{cartesian_step_ring};
    const cartesian_steps = &[1]TestPolygonStep{.{ .rings = cartesian_step_rings }};
    const cartesian_pair = TestStepPair{ .operation = .{ .ops = &op_single }, .polygonSteps = cartesian_steps };
    const cartesian_outputs = struct { transformationPairs: []const TestStepPair }{ .transformationPairs = &[1]TestStepPair{cartesian_pair} };
    const r11 = computeBounds(&poly_styles, &cartesian_outputs, &poly_inputs, &[1]enum { coord, origin, fixed }{.fixed}, &[1]CoordinateType{.polar}, &p_mappings);
    try testing.expectEqual(@as(f32, 0.0), r11.x[0]);
    try testing.expectEqual(@as(f32, 2.0), r11.x[1]);
    try testing.expectEqual(@as(f32, 0.0), r11.y[0]);
    try testing.expectEqual(@as(f32, 2.0), r11.y[1]);
}

/// Finds the style index for a given input row via datum mappings. Rows without
/// a matching mapping fall back to style 0, matching `resolveStyle`.
fn isM2dStyle(style_defs: anytype, mappings: anytype, row_idx: usize) bool {
    const idx = styleIndexForRow(mappings, row_idx);
    if (idx >= style_defs.len) return false;
    return style_defs[idx].styleValue.styleType == .m2d;
}

fn m2dTxtOfRow(styles: anytype, mappings: anytype, row_idx: usize) ?struct {
    color: @TypeOf(styles[0].styleValue.attributes.?.txtColor.?),
    size: u16,
    opacity: u8,
    font: ?[]const u8,
} {
    const idx = styleIndexForRow(mappings, row_idx);
    if (idx >= styles.len) return null;
    const attrs = styles[idx].styleValue.attributes orelse return null;
    if (attrs.txtEnabled != true) return null;
    return .{
        .color = attrs.txtColor orelse .black,
        .size = attrs.txtSize orelse 16,
        .opacity = attrs.txtOpacity orelse 100,
        .font = attrs.txtFont,
    };
}

fn matrixDimsOfRow(input_data: anytype, row_idx: usize) ?struct { dim_row: u16, dim_col: u16 } {
    if (row_idx >= input_data.input.len) return null;
    for (input_data.input[row_idx].row) |elem| switch (elem) {
        .matrix2d => |m| return .{ .dim_row = m.dim_row, .dim_col = m.dim_col },
        else => {},
    };
    return null;
}

fn drawMatrix2d(context: *z2d.Context, io: std.Io, metrics: *text_metrics.Cache, styles: anytype, mappings: anytype, row_idx: usize, input_data: anytype, origin_x: f64, origin_y: f64, x_scale: f64, y_scale: f64, min_y: f64, max_y: f64, pixel_scale: f64, stroke: LineStyle, active_font: []const u8) !void {
    if (row_idx >= input_data.input.len) return;
    const style_idx = styleIndexForRow(mappings, row_idx);
    if (style_idx >= styles.len) return;
    const sv = styles[style_idx].styleValue;
    if (sv.styleType != .m2d) return;

    const m = blk: {
        for (input_data.input[row_idx].row) |elem| switch (elem) {
            .matrix2d => |matrix| break :blk matrix,
            else => {},
        };
        return;
    };
    if (m.dim_row == 0 or m.dim_col == 0 or m.values.len != @as(usize, m.dim_row) * @as(usize, m.dim_col)) return;
    const range = colors.matrixMinMax(m.values) orelse return;

    if (sv.attributes) |attrs| {
        if ((attrs.mode orelse .grid) == .contour) {
            try drawMatrix2dContour(context, io, metrics, attrs, m, range, origin_x, origin_y, x_scale, y_scale, pixel_scale, active_font);
            return;
        }
    }

    var rgb: colors.Rgb = .{ .r = 0, .g = 0, .b = 0 };
    var fill_num: u8 = 2;
    if (sv.attributes) |attrs| {
        if (attrs.fillColor) |fc| rgb = colorNameToRGB(fc.value);
        if (attrs.fillNum) |fn_| fill_num = fn_.value;
    }

    const row_count: f64 = @floatFromInt(m.dim_row);
    for (0..m.dim_row) |r| {
        const py0 = @max(min_y, @round(origin_y - (row_count - @as(f64, @floatFromInt(r))) * y_scale));
        const py1 = @min(max_y, @round(origin_y - (row_count - @as(f64, @floatFromInt(r)) - 1) * y_scale));
        for (0..m.dim_col) |c| {
            const shade = colors.matrixShade(m.values[r * @as(usize, m.dim_col) + c], range.min, range.max, fill_num);
            if (shade.opacity == 0) continue;
            const px0 = @round(origin_x + @as(f64, @floatFromInt(c)) * x_scale);
            const px1 = @round(origin_x + (@as(f64, @floatFromInt(c)) + 1) * x_scale);
            const rgba = try colors.premultiplyOpacity(rgb, shade.opacity);
            context.setSourceToPixel(.{ .rgba = .{ .r = rgba[0], .g = rgba[1], .b = rgba[2], .a = rgba[3] } });
            context.resetPath();
            try context.moveTo(px0, py0);
            try context.lineTo(px1, py0);
            try context.lineTo(px1, py1);
            try context.lineTo(px0, py1);
            try context.closePath();
            try context.fill();
        }
    }

    if (stroke.width > 0) {
        context.setSourceToPixel(.{ .rgba = .{ .r = stroke.r, .g = stroke.g, .b = stroke.b, .a = stroke.a } });
        context.setLineWidth(stroke.width);
        context.setLineCapMode(stroke.cap_mode);
        context.setLineJoinMode(stroke.join_mode);
        for (0..m.dim_row) |r| {
            const py0 = @max(min_y, @round(origin_y - (row_count - @as(f64, @floatFromInt(r))) * y_scale));
            const py1 = @min(max_y, @round(origin_y - (row_count - @as(f64, @floatFromInt(r)) - 1) * y_scale));
            for (0..m.dim_col) |c| {
                const px0 = @round(origin_x + @as(f64, @floatFromInt(c)) * x_scale);
                const px1 = @round(origin_x + (@as(f64, @floatFromInt(c)) + 1) * x_scale);
                context.resetPath();
                try context.moveTo(px0, py0);
                try context.lineTo(px1, py0);
                try context.lineTo(px1, py1);
                try context.lineTo(px0, py1);
                try context.closePath();
                try context.stroke();
            }
        }
    }

    const txt = m2dTxtOfRow(styles, mappings, row_idx) orelse return;
    const font_size = @as(f64, @floatFromInt(txt.size)) * pixel_scale;
    const txt_rgb = colorNameToRGB(txt.color);
    const alpha: u16 = @intCast(@as(u16, txt.opacity) * 255 / 100);
    context.setSourceToPixel(.{ .rgba = .{
        .r = @intCast(@as(u16, txt_rgb.r) * alpha / 255),
        .g = @intCast(@as(u16, txt_rgb.g) * alpha / 255),
        .b = @intCast(@as(u16, txt_rgb.b) * alpha / 255),
        .a = @intCast(alpha),
    } });
    context.setFontSize(font_size);
    for (0..m.dim_row) |r| {
        const py0 = @max(min_y, @round(origin_y - (row_count - @as(f64, @floatFromInt(r))) * y_scale));
        const py1 = @min(max_y, @round(origin_y - (row_count - @as(f64, @floatFromInt(r)) - 1) * y_scale));
        const cy = (py0 + py1) * 0.5;
        for (0..m.dim_col) |c| {
            const px0 = @round(origin_x + @as(f64, @floatFromInt(c)) * x_scale);
            const px1 = @round(origin_x + (@as(f64, @floatFromInt(c)) + 1) * x_scale);
            const cx = (px0 + px1) * 0.5;
            const val_str = try std.fmt.allocPrint(std.heap.page_allocator, "{d}", .{m.values[r * @as(usize, m.dim_col) + c]});
            defer std.heap.page_allocator.free(val_str);
            const est_ink = text_metrics.InkBox{
                .x0 = 0.0,
                .x1 = font_size * 0.6 * @as(f64, @floatFromInt(val_str.len)),
                .y0 = 0.0,
                .y1 = font_size * 0.4,
            };
            const ink = metrics.get(io, active_font, font_size, val_str, est_ink);
            context.showText(val_str, cx - ink.midX(), cy - ink.midY()) catch {};
        }
    }
}

const ContourMode = enum {
    labels,
    gradient,
    bands,
};

fn contourModeOf(attrs: anytype) ?ContourMode {
    if ((attrs.mode orelse .grid) != .contour) return null;
    if (attrs.lines) |l| {
        if (l.txt) |t| if (t.enabled != false) return .labels;
        if ((l.fill orelse .none) == .on) return .bands;
    }
    return .gradient;
}

/// Draws the m2d matrix as contour lines (mode:contour) instead of shaded
/// cells. `lines` selects the level count, color, and pixel width; levels
/// and segments come from the contour module in matrix data coordinates,
/// which share the grid's data-to-device transform.
fn drawMatrix2dContour(context: *z2d.Context, io: std.Io, metrics: *text_metrics.Cache, attrs: anytype, m: anytype, range: anytype, origin_x: f64, origin_y: f64, x_scale: f64, y_scale: f64, pixel_scale: f64, active_font: []const u8) !void {
    const mode = contourModeOf(attrs) orelse return;
    const lines = attrs.lines;
    const n: usize = if (lines) |l| l.n orelse contour.default_level_count else contour.default_level_count;
    const line_rgb = if (lines) |l| colorNameToRGB(l.color orelse .black) else colors.Rgb{ .r = 0, .g = 0, .b = 0 };
    const width = @as(f64, @floatFromInt(if (lines) |l| l.width orelse 1 else 1)) * pixel_scale;
    const txt = if (lines) |l| l.txt else null;
    const label_size = @as(f64, @floatFromInt(if (txt) |t| t.size orelse 16 else 16)) * pixel_scale;
    const label_rgb = if (txt) |t| colorNameToRGB(t.color orelse .black) else colors.Rgb{ .r = 0, .g = 0, .b = 0 };
    const label_opacity: u8 = if (txt) |t| t.opacity orelse 100 else 100;
    const levels = try contour.levels(std.heap.page_allocator, range.min, range.max, n);
    defer std.heap.page_allocator.free(levels);
    if (levels.len == 0) return;

    if (mode == .bands) {
        const fill_rgb = if (attrs.fillColor) |fc| colorNameToRGB(fc.value) else colors.Rgb{ .r = 0, .g = 0, .b = 0 };
        const row_count: f64 = @floatFromInt(m.dim_row);
        for (0..m.dim_row) |r| {
            const py0 = @round(origin_y - (row_count - @as(f64, @floatFromInt(r))) * y_scale);
            const py1 = @round(origin_y - (row_count - @as(f64, @floatFromInt(r)) - 1) * y_scale);
            for (0..m.dim_col) |c| {
                const v: f64 = m.values[r * @as(usize, m.dim_col) + c];
                var band: usize = 0;
                for (levels) |lv| {
                    if (v >= lv) band += 1 else break;
                }
                const opacity: u8 = @intCast(@as(u16, @intCast(band)) * 100 / @as(u16, @intCast(levels.len)));
                if (opacity == 0) continue;
                const px0 = @round(origin_x + @as(f64, @floatFromInt(c)) * x_scale);
                const px1 = @round(origin_x + (@as(f64, @floatFromInt(c)) + 1) * x_scale);
                const rgba = try colors.premultiplyOpacity(fill_rgb, opacity);
                context.setSourceToPixel(.{ .rgba = .{ .r = rgba[0], .g = rgba[1], .b = rgba[2], .a = rgba[3] } });
                context.resetPath();
                try context.moveTo(px0, py0);
                try context.lineTo(px1, py0);
                try context.lineTo(px1, py1);
                try context.lineTo(px0, py1);
                try context.closePath();
                try context.fill();
            }
        }
    }

    context.setLineCapMode(.butt);
    context.setLineJoinMode(.miter);
    context.setDashes(&.{});
    context.setDashOffset(0);
    for (levels, 0..) |level, level_idx| {
        const segments = try contour.segmentsForLevel(std.heap.page_allocator, m.values, @as(usize, m.dim_row), @as(usize, m.dim_col), level);
        defer std.heap.page_allocator.free(segments);
        const opacity: u8 = switch (mode) {
            .labels, .bands => 100,
            .gradient => if (levels.len == 1) 100 else @intCast(@as(u16, @intCast(level_idx)) * 100 / (levels.len - 1)),
        };
        if (opacity > 0 and segments.len > 0) {
            const rgba = try colors.premultiplyOpacity(line_rgb, opacity);
            context.setSourceToPixel(.{ .rgba = .{ .r = rgba[0], .g = rgba[1], .b = rgba[2], .a = rgba[3] } });
            context.setLineWidth(width);
            context.resetPath();
            for (segments) |s| {
                try context.moveTo(origin_x + s.a.x * x_scale, origin_y - s.a.y * y_scale);
                try context.lineTo(origin_x + s.b.x * x_scale, origin_y - s.b.y * y_scale);
            }
            try context.stroke();
        }
        if (mode == .labels and segments.len > 0) {
            const default_clocks = [_]@TypeOf(txt.?.clocks.?[0]){.{ .hour = 12, .side = .up }};
            const clocks = txt.?.clocks orelse &default_clocks;
            const spec = clocks[level_idx % clocks.len];
            const angle = @as(f64, @floatFromInt(spec.hour)) * std.math.pi / 6.0;
            const dir = contour.Point{ .x = @sin(angle), .y = @cos(angle) };
            const center = contour.Point{ .x = @as(f64, @floatFromInt(m.dim_col)) * 0.5, .y = @as(f64, @floatFromInt(m.dim_row)) * 0.5 };
            const crossings = try contour.clockCrossings(std.heap.page_allocator, segments, center, dir);
            defer std.heap.page_allocator.free(crossings);
            if (crossings.len > 0) {
                var chosen = crossings[0];
                var best_proj = (chosen.p.x - center.x) * dir.x + (chosen.p.y - center.y) * dir.y;
                for (crossings[1..]) |c| {
                    const proj = (c.p.x - center.x) * dir.x + (c.p.y - center.y) * dir.y;
                    const better = if (spec.side == .up) proj > best_proj else proj < best_proj;
                    if (better) {
                        chosen = c;
                        best_proj = proj;
                    }
                }
                const text = try formatLegendValue(std.heap.page_allocator, level);
                defer std.heap.page_allocator.free(text);
                const ink = metrics.get(io, active_font, label_size, text, .{
                    .x0 = 0,
                    .x1 = label_size * 0.6 * @as(f64, @floatFromInt(text.len)),
                    .y0 = 0,
                    .y1 = label_size * 0.4,
                });
                const alpha: u16 = @intCast(@as(u16, label_opacity) * 255 / 100);
                context.setSourceToPixel(.{ .rgba = .{
                    .r = @intCast(@as(u16, label_rgb.r) * alpha / 255),
                    .g = @intCast(@as(u16, label_rgb.g) * alpha / 255),
                    .b = @intCast(@as(u16, label_rgb.b) * alpha / 255),
                    .a = @intCast(alpha),
                } });
                context.setFontSize(label_size);
                const nd_len = @sqrt(dir.x * dir.x * x_scale * x_scale + dir.y * dir.y * y_scale * y_scale);
                const ndx = dir.x * x_scale / nd_len;
                const ndy = -dir.y * y_scale / nd_len;
                var nx = -ndy;
                var ny = ndx;
                if (ny > 1e-6 or (@abs(ny) <= 1e-6 and nx < 0)) {
                    nx = -nx;
                    ny = -ny;
                }
                const offset = label_size + 2.0 * pixel_scale;
                const cx = origin_x + chosen.p.x * x_scale + nx * offset;
                const cy = origin_y - chosen.p.y * y_scale + ny * offset;
                context.showText(text, cx - ink.midX(), cy - ink.midY()) catch {};
            }
        }
    }
}

const LegendOrientation = enum { left, right, up, down };

const LegendLabel = struct {
    /// Position along the box stack in local pixels (from the stack's origin
    /// along its length: y for vertical legends, x for horizontal legends).
    pos: f64,
    text: []const u8,
    ink: text_metrics.InkBox,
};

const LegendPlan = struct {
    row_idx: usize,
    orientation: LegendOrientation,
    txt_location: LegendOrientation,
    box_w: f64,
    box_h: f64,
    stack_w: f64,
    stack_h: f64,
    gap: f64,
    label_gap: f64,
    pad: f64,
    show_labels: bool,
    labels: []const LegendLabel,
    label_color: colors.Rgb,
    label_opacity: u8,
    label_size: f64,
    fill_rgb: colors.Rgb,
    fill_num: u8,
    range_min: f32,
    range_max: f32,
    // Non-empty in contour mode with on-line labels off: one legend box per
    // contour level, or one per band between levels when `contour_bands`.
    contour_levels: []const f64,
    contour_bands: bool,
    stroke: LineStyle,
    border: LineStyle,
};

fn defaultContourLegend(styles: anytype) @TypeOf(styles[0].styleValue.attributes.?.legend.?) {
    var legend: @TypeOf(styles[0].styleValue.attributes.?.legend.?) = .{ .enabled = true };
    legend.txt = .{ .enabled = true };
    return legend;
}

fn m2dLegendOfRow(styles: anytype, mappings: anytype, row_idx: usize) ?@TypeOf(styles[0].styleValue.attributes.?.legend.?) {
    const idx = styleIndexForRow(mappings, row_idx);
    if (idx >= styles.len) return null;
    const attrs = styles[idx].styleValue.attributes orelse return null;
    if (attrs.legend) |l| {
        if (l.enabled) return l;
        if (!l.defaulted) return null;
    }
    switch (contourModeOf(attrs) orelse return null) {
        .labels => return null,
        .gradient, .bands => return defaultContourLegend(styles),
    }
}

fn matrix2dOfRow(input_data: anytype, row_idx: usize) ?@TypeOf(input_data.input[0].row[0].matrix2d) {
    if (row_idx >= input_data.input.len) return null;
    for (input_data.input[row_idx].row) |elem| switch (elem) {
        .matrix2d => |m| return m,
        else => {},
    };
    return null;
}

fn legendUsesMiddleLabels(alloc: std.mem.Allocator, values: []const f32, min_val: f64, max_val: f64, n: usize) !bool {
    if (values.len == 0 or n == 0) return true;

    const uniq = try alloc.alloc(f32, values.len);
    defer alloc.free(uniq);
    var uniq_len: usize = 0;
    outer: for (values) |v| {
        for (uniq[0..uniq_len]) |seen| {
            if (seen == v) continue :outer;
        }
        uniq[uniq_len] = v;
        uniq_len += 1;
    }
    // insertion sort (small n in practice; avoids std sort API differences)
    var i: usize = 1;
    while (i < uniq_len) : (i += 1) {
        const key = uniq[i];
        var j: usize = i;
        while (j > 0 and uniq[j - 1] > key) : (j -= 1) {
            uniq[j] = uniq[j - 1];
        }
        uniq[j] = key;
    }

    const counts = try alloc.alloc(usize, n);
    defer alloc.free(counts);
    @memset(counts, 0);
    const range_min: f32 = @floatCast(min_val);
    const range_max: f32 = @floatCast(max_val);
    for (uniq[0..uniq_len]) |v| {
        const bucket = colors.matrixBucket(v, range_min, range_max, @intCast(n));
        if (bucket >= counts.len) continue;
        counts[bucket] += 1;
        if (counts[bucket] > 1) return false;
    }
    return true;
}

fn resolveLegendLine(context: *z2d.Context, matrix_attrs: anytype, legend_line: anytype, inherit_base: bool, height: i32, pixel_scale: f64) !LineStyle {
    const base_attrs = if (inherit_base) matrix_attrs else null;
    const ll = legend_line orelse {
        if (base_attrs) |a| {
            return resolveLineAttrs(context, a.lineWidth, a.lineColor, a.lineOpacity, a.lineDashing, a.lineCap, a.lineJoin, height, pixel_scale);
        }
        context.setDashes(&.{});
        context.setDashOffset(0);
        return LineStyle{
            .width = 0,
            .r = 0,
            .g = 0,
            .b = 0,
            .a = 0,
            .cap_mode = .butt,
            .join_mode = .miter,
        };
    };
    const base_lw = if (base_attrs) |a| a.lineWidth else null;
    const base_lc = if (base_attrs) |a| a.lineColor else null;
    const base_lo = if (base_attrs) |a| a.lineOpacity else null;
    const base_ld = if (base_attrs) |a| a.lineDashing else null;
    const base_le = if (base_attrs) |a| a.lineCap else null;
    const base_lj = if (base_attrs) |a| a.lineJoin else null;
    const default_lw_value: u16 = if (inherit_base) 0 else 1;
    const lw = ll.lineWidth orelse base_lw orelse @as(@TypeOf(ll.lineWidth.?), .{ .reference = .output, .value = default_lw_value });
    const lc = ll.lineColor orelse base_lc orelse @as(@TypeOf(ll.lineColor.?), .{ .value = .black });
    const lo = ll.lineOpacity orelse base_lo orelse @as(@TypeOf(ll.lineOpacity.?), .{ .value = 100 });
    const ld = ll.lineDashing orelse base_ld;
    const le = ll.lineCap orelse base_le orelse @as(@TypeOf(ll.lineCap.?), .{ .value = .none });
    const lj = ll.lineJoin orelse base_lj orelse @as(@TypeOf(ll.lineJoin.?), .{ .value = .none });
    return resolveLineAttrs(context, @as(?@TypeOf(lw), lw), @as(?@TypeOf(lc), lc), @as(?@TypeOf(lo), lo), ld, @as(?@TypeOf(le), le), @as(?@TypeOf(lj), lj), height, pixel_scale);
}

fn chooseActiveFont(parsed_data: anytype) []const u8 {
    var active_font: []const u8 = text_metrics.default_font_path;
    if (@hasField(@TypeOf(parsed_data), "textOverlays") and parsed_data.textOverlays.len > 0) {
        if (!std.mem.eql(u8, parsed_data.textOverlays[0].font, "default")) active_font = parsed_data.textOverlays[0].font;
    }
    for (parsed_data.inputs.input, 0..) |_, row_idx| {
        if (!isM2dStyle(parsed_data.styles, parsed_data.datum.mappings, row_idx)) continue;
        if (m2dTxtOfRow(parsed_data.styles, parsed_data.datum.mappings, row_idx)) |txt| {
            if (txt.font) |f| {
                if (!std.mem.eql(u8, f, "default")) active_font = f;
            }
        }
        if (m2dLegendOfRow(parsed_data.styles, parsed_data.datum.mappings, row_idx)) |legend| {
            if (legend.txt) |t| {
                if (t.font) |f| {
                    if (!std.mem.eql(u8, f, "default")) active_font = f;
                }
            }
        }
        const style_idx = styleIndexForRow(parsed_data.datum.mappings, row_idx);
        const attrs = if (style_idx < parsed_data.styles.len) parsed_data.styles[style_idx].styleValue.attributes else null;
        if (attrs) |a| {
            if (a.lines) |lines| {
                if (lines.txt) |t| {
                    if (t.font) |f| {
                        if (!std.mem.eql(u8, f, "default")) active_font = f;
                    }
                }
            }
        }
    }
    return active_font;
}

fn legendNeedsFont(parsed_data: anytype) bool {
    for (parsed_data.inputs.input, 0..) |_, row_idx| {
        if (!isM2dStyle(parsed_data.styles, parsed_data.datum.mappings, row_idx)) continue;
        if (m2dTxtOfRow(parsed_data.styles, parsed_data.datum.mappings, row_idx)) |_| return true;
        const style_idx = styleIndexForRow(parsed_data.datum.mappings, row_idx);
        const attrs = if (style_idx < parsed_data.styles.len) parsed_data.styles[style_idx].styleValue.attributes else null;
        if (attrs) |a| {
            if (a.lines) |lines| {
                if (lines.txt) |t| {
                    if (t.enabled != false) return true;
                }
            }
        }
        if (m2dLegendOfRow(parsed_data.styles, parsed_data.datum.mappings, row_idx)) |legend| {
            if (legend.txt) |t| {
                if (t.enabled != false) return true;
            }
        }
    }
    return false;
}

fn formatLegendValue(alloc: std.mem.Allocator, value: f64) ![]const u8 {
    if (!std.math.isFinite(value)) return std.fmt.allocPrint(alloc, "{d}", .{value});
    const nearest_int = @round(value);
    if (@abs(value - nearest_int) < 1e-9 and @abs(nearest_int) < 1e15) {
        return std.fmt.allocPrint(alloc, "{d}", .{@as(i64, @intFromFloat(nearest_int))});
    }
    const raw = try std.fmt.allocPrint(alloc, "{d:.4}", .{value});
    defer alloc.free(raw);
    var end = raw.len;
    while (end > 0 and raw[end - 1] == '0') : (end -= 1) {}
    if (end > 0 and raw[end - 1] == '.') end -= 1;
    if (end == 0 or (end == 1 and raw[0] == '-')) return alloc.dupe(u8, "0");
    if (end == 2 and raw[0] == '-' and raw[1] == '0') return alloc.dupe(u8, "0");
    return alloc.dupe(u8, raw[0..end]);
}

fn buildLegendPlan(context: *z2d.Context, io: std.Io, metrics: *text_metrics.Cache, alloc: std.mem.Allocator, parsed_data: anytype, input_data: anytype, height: i32, pixel_scale: f64, active_font: []const u8) !?LegendPlan {
    for (input_data.input, 0..) |_, row_idx| {
        if (!isM2dStyle(parsed_data.styles, parsed_data.datum.mappings, row_idx)) continue;
        const legend = m2dLegendOfRow(parsed_data.styles, parsed_data.datum.mappings, row_idx) orelse continue;
        const m = matrix2dOfRow(input_data, row_idx) orelse continue;
        const range = colors.matrixMinMax(m.values) orelse continue;

        const style_idx = styleIndexForRow(parsed_data.datum.mappings, row_idx);
        const attrs = if (style_idx < parsed_data.styles.len) parsed_data.styles[style_idx].styleValue.attributes else null;
        // On-line labels suppress the legend; gradient lines use one shade box
        // per level, and filled bands use one box per band between levels.
        var contour_levels: []const f64 = &.{};
        var contour_bands = false;
        if (attrs) |a| {
            if (contourModeOf(a)) |mode| {
                switch (mode) {
                    .labels => continue,
                    .gradient, .bands => {
                        contour_bands = mode == .bands;
                        const lines = a.lines;
                        const level_count: usize = if (lines) |l| l.n orelse contour.default_level_count else contour.default_level_count;
                        contour_levels = try contour.levels(alloc, range.min, range.max, level_count);
                        if (contour_levels.len == 0) continue;
                    },
                }
            }
        }
        var rgb: colors.Rgb = .{ .r = 0, .g = 0, .b = 0 };
        var fill_num: u8 = 2;
        if (contour_levels.len > 0) {
            if (contour_bands) {
                if (attrs.?.fillColor) |fc| rgb = colorNameToRGB(fc.value);
            } else if (attrs.?.lines) |lines| {
                if (lines.color) |c| rgb = colorNameToRGB(c);
            }
        } else if (attrs) |a| {
            if (a.fillColor) |fc| rgb = colorNameToRGB(fc.value);
            if (a.fillNum) |fn_| fill_num = fn_.value;
        }

        const n: usize = if (contour_levels.len > 0)
            (if (contour_bands) contour_levels.len + 1 else contour_levels.len)
        else
            @max(@as(usize, 2), @as(usize, fill_num));
        const dx = @as(f64, @floatFromInt(legend.dx orelse 20)) * pixel_scale;
        const dy = @as(f64, @floatFromInt(legend.dy orelse 16)) * pixel_scale;
        const orientation: LegendOrientation = switch (legend.orientation orelse .right) {
            .left => .left,
            .right => .right,
            .up => .up,
            .down => .down,
        };
        const is_vertical = orientation == .left or orientation == .right;
        const stack_w = if (is_vertical) dx else @as(f64, @floatFromInt(n)) * dx;
        const stack_h = if (is_vertical) @as(f64, @floatFromInt(n)) * dy else dy;
        const stroke = try resolveLegendLine(context, attrs, legend.line, true, height, pixel_scale);
        const border = try resolveLegendLine(context, attrs, legend.border, false, height, pixel_scale);
        const border_spacing: f64 = if (legend.border) |b| @floatFromInt(b.spacing orelse 4) else 4.0;
        const pad = stroke.width * 0.5 + border.width * 0.5 + border_spacing * pixel_scale;

        const min_val = legend.min orelse @as(f64, range.min);
        const max_val = legend.max orelse @as(f64, range.max);
        const show_labels = legend.txt != null and legend.txt.?.enabled != false;
        const txt = if (show_labels) legend.txt.? else null;
        const default_txt_loc: LegendOrientation = switch (orientation) {
            .left => .left,
            .right => .right,
            .up => .up,
            .down => .down,
        };
        var txt_location = default_txt_loc;
        if (txt) |t| {
            if (t.location) |loc| {
                const candidate: LegendOrientation = switch (loc) {
                    .left => .left,
                    .right => .right,
                    .up => .up,
                    .down => .down,
                };
                const fits = switch (orientation) {
                    .left, .right => candidate == .left or candidate == .right,
                    .up, .down => candidate == .up or candidate == .down,
                };
                if (fits) txt_location = candidate;
            }
        }
        const label_color = if (txt) |t| colorNameToRGB(t.color orelse .black) else colors.Rgb{ .r = 0, .g = 0, .b = 0 };
        const label_opacity: u8 = if (txt) |t| t.opacity orelse 100 else 100;
        const label_size = @as(f64, @floatFromInt(if (txt) |t| t.size orelse 16 else 16)) * pixel_scale;

        var labels: []const LegendLabel = &.{};
        if (show_labels) {
            if (contour_levels.len > 0) {
                // One label per box at its middle: exact level values for
                // gradient lines, or the range minimum followed by the level
                // values for the bands between them.
                const count = if (contour_bands) contour_levels.len + 1 else contour_levels.len;
                var out = try alloc.alloc(LegendLabel, count);
                for (0..count) |k| {
                    const value: f64 = if (contour_bands and k == 0) min_val else contour_levels[if (contour_bands) k - 1 else k];
                    const text = try formatLegendValue(alloc, value);
                    const ink = metrics.get(io, active_font, label_size, text, .{
                        .x0 = 0,
                        .x1 = label_size * 0.6 * @as(f64, @floatFromInt(text.len)),
                        .y0 = 0,
                        .y1 = label_size * 0.4,
                    });
                    const pos = if (is_vertical) stack_h - (@as(f64, @floatFromInt(k)) + 0.5) * dy else (@as(f64, @floatFromInt(k)) + 0.5) * dx;
                    out[k] = .{ .pos = pos, .text = text, .ink = ink };
                }
                labels = out;
            } else {
                const use_middle = try legendUsesMiddleLabels(alloc, m.values, min_val, max_val, n);
                const count: usize = if (use_middle) n else n + 1;
                var out = try alloc.alloc(LegendLabel, count);
                for (0..count) |k| {
                    const value: f64 = if (count <= 1) min_val else if (k == 0) min_val else if (k == count - 1) max_val else min_val + @as(f64, @floatFromInt(k)) * (max_val - min_val) / @as(f64, @floatFromInt(count - 1));
                    const text = try formatLegendValue(alloc, value);
                    const ink = metrics.get(io, active_font, label_size, text, .{
                        .x0 = 0,
                        .x1 = label_size * 0.6 * @as(f64, @floatFromInt(text.len)),
                        .y0 = 0,
                        .y1 = label_size * 0.4,
                    });
                    const pos = if (is_vertical)
                        (if (use_middle) stack_h - (@as(f64, @floatFromInt(k)) + 0.5) * dy else stack_h - @as(f64, @floatFromInt(k)) * dy)
                    else
                        (if (use_middle) (@as(f64, @floatFromInt(k)) + 0.5) * dx else @as(f64, @floatFromInt(k)) * dx);
                    out[k] = .{ .pos = pos, .text = text, .ink = ink };
                }
                labels = out;
            }
        }

        return LegendPlan{
            .row_idx = row_idx,
            .orientation = orientation,
            .txt_location = txt_location,
            .box_w = dx,
            .box_h = dy,
            .stack_w = stack_w,
            .stack_h = stack_h,
            .gap = 10.0 * pixel_scale,
            .label_gap = 5.0 * pixel_scale,
            .pad = pad,
            .show_labels = show_labels,
            .labels = labels,
            .label_color = label_color,
            .label_opacity = label_opacity,
            .label_size = label_size,
            .fill_rgb = rgb,
            .fill_num = fill_num,
            .range_min = range.min,
            .range_max = range.max,
            .contour_levels = contour_levels,
            .contour_bands = contour_bands,
            .stroke = stroke,
            .border = border,
        };
    }
    return null;
}

const LegendRect = struct { x0: f64, y0: f64, x1: f64, y1: f64 };

const LegendLabelLayout = struct {
    min_x: f64,
    min_y: f64,
    max_x: f64,
    max_y: f64,
    bounds: LegendRect,
};

fn legendLabelPoint(plan: LegendPlan, label: LegendLabel) struct { x: f64, y: f64 } {
    const is_vertical = plan.orientation == .left or plan.orientation == .right;
    const center = if (is_vertical) plan.box_w * 0.5 else label.pos;
    const cross = if (is_vertical) label.pos else plan.box_h * 0.5;
    return switch (plan.txt_location) {
        .right => .{ .x = plan.stack_w + plan.label_gap - label.ink.x0, .y = cross - label.ink.midY() },
        .left => .{ .x = -plan.label_gap - label.ink.x1, .y = cross - label.ink.midY() },
        .down => .{ .x = center - label.ink.midX(), .y = plan.stack_h + plan.label_gap - label.ink.y0 },
        .up => .{ .x = center - label.ink.midX(), .y = -plan.label_gap - label.ink.y1 },
    };
}

fn legendContentBounds(plan: LegendPlan) LegendRect {
    var b = LegendRect{ .x0 = 0, .y0 = 0, .x1 = plan.stack_w, .y1 = plan.stack_h };
    if (!plan.show_labels) return b;
    for (plan.labels) |label| {
        const p = legendLabelPoint(plan, label);
        b.x0 = @min(b.x0, p.x + label.ink.x0);
        b.y0 = @min(b.y0, p.y + label.ink.y0);
        b.x1 = @max(b.x1, p.x + label.ink.x1);
        b.y1 = @max(b.y1, p.y + label.ink.y1);
    }
    return b;
}

const ReservedMargins = struct { left: f64, right: f64, top: f64, bottom: f64 };

fn legendReservedMargins(plan: LegendPlan) ReservedMargins {
    const cb = legendContentBounds(plan);
    const frame_w = (cb.x1 - cb.x0) + 2.0 * plan.pad;
    const frame_h = (cb.y1 - cb.y0) + 2.0 * plan.pad;
    const side_extent = plan.gap + frame_w + plan.border.width;
    const vert_extent = plan.gap + frame_h + plan.border.width;
    return switch (plan.orientation) {
        .right => .{ .left = 0, .right = side_extent, .top = 0, .bottom = 0 },
        .left => .{ .left = side_extent, .right = 0, .top = 0, .bottom = 0 },
        .down => .{ .left = 0, .right = 0, .top = 0, .bottom = vert_extent },
        .up => .{ .left = 0, .right = 0, .top = vert_extent, .bottom = 0 },
    };
}

fn strokeLegendRect(context: *z2d.Context, ls: LineStyle, x0: f64, y0: f64, x1: f64, y1: f64) !void {
    if (ls.width <= 0) return;
    context.setSourceToPixel(.{ .rgba = .{ .r = ls.r, .g = ls.g, .b = ls.b, .a = ls.a } });
    context.setLineWidth(ls.width);
    context.setLineCapMode(ls.cap_mode);
    context.setLineJoinMode(ls.join_mode);
    context.resetPath();
    try context.moveTo(x0, y0);
    try context.lineTo(x1, y0);
    try context.lineTo(x1, y1);
    try context.lineTo(x0, y1);
    try context.closePath();
    try context.stroke();
}

fn drawLegend(context: *z2d.Context, parsed_data: anytype, plan: LegendPlan, bounds: ValsRange, origin_x: f64, origin_y: f64, x_scale: f64, y_scale: f64, height: i32, pixel_scale: f64) !void {
    const matrix_left = origin_x + @as(f64, bounds.x[0]) * x_scale;
    const matrix_right = origin_x + @as(f64, bounds.x[1]) * x_scale;
    const matrix_top = origin_y - @as(f64, bounds.y[1]) * y_scale;
    const matrix_bottom = origin_y - @as(f64, bounds.y[0]) * y_scale;

    const row_idx = plan.row_idx;
    const legend = m2dLegendOfRow(parsed_data.styles, parsed_data.datum.mappings, row_idx) orelse return;
    const style_idx = styleIndexForRow(parsed_data.datum.mappings, row_idx);
    const attrs = if (style_idx < parsed_data.styles.len) parsed_data.styles[style_idx].styleValue.attributes else null;
    const n: usize = if (plan.contour_levels.len > 0)
        (if (plan.contour_bands) plan.contour_levels.len + 1 else plan.contour_levels.len)
    else
        @max(@as(usize, 2), @as(usize, plan.fill_num));

    const cb = legendContentBounds(plan);
    const frame_w = (cb.x1 - cb.x0) + 2.0 * plan.pad;
    const frame_h = (cb.y1 - cb.y0) + 2.0 * plan.pad;
    var frame_x0: f64 = 0;
    var frame_y0: f64 = 0;
    switch (plan.orientation) {
        .right => {
            frame_x0 = matrix_right + plan.gap + plan.border.width * 0.5;
            frame_y0 = (matrix_top + matrix_bottom) * 0.5 - frame_h * 0.5;
        },
        .left => {
            frame_x0 = matrix_left - plan.gap - plan.border.width * 0.5 - frame_w;
            frame_y0 = (matrix_top + matrix_bottom) * 0.5 - frame_h * 0.5;
        },
        .down => {
            frame_x0 = (matrix_left + matrix_right) * 0.5 - frame_w * 0.5;
            frame_y0 = matrix_bottom + plan.gap + plan.border.width * 0.5;
        },
        .up => {
            frame_x0 = (matrix_left + matrix_right) * 0.5 - frame_w * 0.5;
            frame_y0 = matrix_top - plan.gap - plan.border.width * 0.5 - frame_h;
        },
    }
    const stack_x = frame_x0 + plan.pad - cb.x0;
    const stack_y = frame_y0 + plan.pad - cb.y0;
    const is_vertical = plan.orientation == .left or plan.orientation == .right;

    for (0..n) |i| {
        const opacity: u8 = if (n == 1) 100 else @intCast(@as(u16, @intCast(i)) * 100 / (n - 1));
        const rgba = try colors.premultiplyOpacity(plan.fill_rgb, opacity);
        const bx = @round(if (is_vertical) stack_x else stack_x + @as(f64, @floatFromInt(i)) * plan.box_w);
        const by = @round(if (is_vertical) stack_y + @as(f64, @floatFromInt(n - 1 - i)) * plan.box_h else stack_y);
        const bx1 = @round(bx + plan.box_w);
        const by1 = @round(by + plan.box_h);
        if (opacity > 0) {
            context.setSourceToPixel(.{ .rgba = .{ .r = rgba[0], .g = rgba[1], .b = rgba[2], .a = rgba[3] } });
            context.resetPath();
            try context.moveTo(bx, by);
            try context.lineTo(bx1, by);
            try context.lineTo(bx1, by1);
            try context.lineTo(bx, by1);
            try context.closePath();
            try context.fill();
        }
        const box_stroke = try resolveLegendLine(context, attrs, legend.line, true, height, pixel_scale);
        try strokeLegendRect(context, box_stroke, bx, by, bx1, by1);
    }

    const border = try resolveLegendLine(context, attrs, legend.border, false, height, pixel_scale);
    try strokeLegendRect(context, border, @round(frame_x0), @round(frame_y0), @round(frame_x0 + frame_w), @round(frame_y0 + frame_h));

    if (plan.show_labels) {
        const alpha: u16 = @intCast(@as(u16, plan.label_opacity) * 255 / 100);
        context.setSourceToPixel(.{ .rgba = .{
            .r = @intCast(@as(u16, plan.label_color.r) * alpha / 255),
            .g = @intCast(@as(u16, plan.label_color.g) * alpha / 255),
            .b = @intCast(@as(u16, plan.label_color.b) * alpha / 255),
            .a = @intCast(alpha),
        } });
        context.setFontSize(plan.label_size);
        for (plan.labels) |label| {
            const p = legendLabelPoint(plan, label);
            context.showText(label.text, stack_x + p.x, stack_y + p.y) catch {};
        }
    }
}

fn styleIndexForRow(mappings: anytype, row_idx: usize) usize {
    var style_idx: usize = 0;
    for (mappings) |mapping| {
        if (mapping.from == row_idx) {
            style_idx = mapping.to;
            break;
        }
    }
    return style_idx;
}

/// Computes the bounding box (min/max x/y) across all outputs, respecting each
/// output's coordinate orientation mode. Pt2d output rows contribute their
/// input point elements directly (with polar-to-Cartesian conversion).
///
/// Steps per orientation:
/// - coord: all anchor points from all polylines
/// - origin: last anchor's begin point + input polyline walk
/// - fixed: (begin, end) pairs from all anchors
/// - single anchor: anchor point + input polyline walk
/// - pt2d: all point elements of the input row
///
/// Example:
/// ```
/// const bounds = computeBounds(&styles, &outputs, &input_data, &coord_orientations, &coord_types, &mappings);
/// // bounds.x = {min_x, max_x}, bounds.y = {min_y, max_y}
/// ```
fn computeBounds(styles: anytype, outputs: anytype, input_data: anytype, coord_orientations: anytype, coord_types: anytype, mappings: anytype) ValsRange {
    var minX: f32 = 0.0;
    var maxX: f32 = 0.0;
    var minY: f32 = 0.0;
    var maxY: f32 = 0.0;
    var boundsInitialized = false;

    for (outputs.transformationPairs, 0..) |pair, row_idx| {
        const ops = pair.operation.ops;
        if (isM2dStyle(styles, mappings, row_idx)) {
            if (matrixDimsOfRow(input_data, row_idx)) |dims| {
                updateBounds(0.0, 0.0, &minX, &maxX, &minY, &maxY, &boundsInitialized);
                updateBounds(@floatFromInt(dims.dim_col), @floatFromInt(dims.dim_row), &minX, &maxX, &minY, &maxY, &boundsInitialized);
            }
            continue;
        }
        if (pt2d.resolvePointStyle(styles, mappings, row_idx)) |_| {
            if (row_idx < input_data.input.len) {
                for (input_data.input[row_idx].row) |elem| {
                    switch (elem) {
                        .point => |p| {
                            if (row_idx < coord_types.len and coord_types[row_idx] == .polar) {
                                const angle_rad = p.y * pi / 180.0;
                                updateBounds(p.x * @cos(angle_rad), p.x * @sin(angle_rad), &minX, &maxX, &minY, &maxY, &boundsInitialized);
                            } else {
                                updateBounds(p.x, p.y, &minX, &maxX, &minY, &maxY, &boundsInitialized);
                            }
                        },
                        else => {},
                    }
                }
            }
            if (row_idx < outputs.transformationPairs.len) {
                for (outputs.transformationPairs[row_idx].operation.ops) |op| {
                    if (op == .anchor and op.anchor.point == .point) {
                        const p = op.anchor.point.point;
                        if (row_idx < coord_types.len and coord_types[row_idx] == .polar) {
                            const angle_rad = p.y * pi / 180.0;
                            updateBounds(p.x * @cos(angle_rad), p.x * @sin(angle_rad), &minX, &maxX, &minY, &maxY, &boundsInitialized);
                        } else {
                            updateBounds(p.x, p.y, &minX, &maxX, &minY, &maxY, &boundsInitialized);
                        }
                    }
                }
            }
            continue;
        }
        const orientation = if (row_idx < coord_orientations.len) coord_orientations[row_idx] else .fixed;
        if (row_idx >= coord_types.len) continue;
        const coord_type = coord_types[row_idx];

        // Polygon bounds come from the exact states that will be rendered.
        // The legacy path remains for structural unit-test pairs which predate
        // explicit polygon steps; production outputs always carry them.
        if (polygon2d.isPoly2dStyle(styles, mappings, row_idx)) {
            if (@hasField(@TypeOf(pair), "polygonSteps")) {
                if (pair.polygonSteps) |steps| {
                    // Output steps are canonical Cartesian, including polar input.
                    walkPolygonStepsBounds(steps, &minX, &maxX, &minY, &maxY, &boundsInitialized, CoordinateType.xy);
                    continue;
                }
            }
            walkInputRowBounds(0.0, 0.0, input_data, row_idx, &minX, &maxX, &minY, &maxY, &boundsInitialized, coord_type);
            if (row_idx < outputs.transformationPairs.len) {
                for (outputs.transformationPairs[row_idx].operation.ops) |op| {
                    if (op == .anchor and op.anchor.point == .point) {
                        const p = op.anchor.point.point;
                        if (coord_type == .polar) {
                            const angle_rad = p.y * pi / 180.0;
                            updateBounds(p.x * @cos(angle_rad), p.x * @sin(angle_rad), &minX, &maxX, &minY, &maxY, &boundsInitialized);
                        } else {
                            updateBounds(p.x, p.y, &minX, &maxX, &minY, &maxY, &boundsInitialized);
                        }
                    }
                }
            }
            continue;
        }

        if (ops.len >= 2 and orientation == .coord) {
            for (ops) |op| {
                if (op == .anchor and op.anchor.point == .point) {
                    updateBounds(op.anchor.point.point.x, op.anchor.point.point.y, &minX, &maxX, &minY, &maxY, &boundsInitialized);
                }
            }
        } else if (ops.len >= 2 and orientation == .fixed) {
            for (0..ops.len / 2) |i| {
                const begin_op = ops[i * 2];
                const end_op = ops[i * 2 + 1];
                if (begin_op == .anchor and begin_op.anchor.point == .point) {
                    updateBounds(begin_op.anchor.point.point.x, begin_op.anchor.point.point.y, &minX, &maxX, &minY, &maxY, &boundsInitialized);
                }
                if (end_op == .anchor and end_op.anchor.point == .point) {
                    updateBounds(end_op.anchor.point.point.x, end_op.anchor.point.point.y, &minX, &maxX, &minY, &maxY, &boundsInitialized);
                }
            }
        } else if (ops.len >= 2 and orientation == .origin) {
            const vector_count = if (row_idx < input_data.input.len) countVectors(input_data.input[row_idx]) else 0;
            if (isBeginEndPairs(ops, input_data, row_idx)) {
                for (0..ops.len / 2) |i| {
                    const begin_op = ops[i * 2];
                    const end_op = ops[i * 2 + 1];
                    if (begin_op == .anchor and begin_op.anchor.point == .point) {
                        updateBounds(begin_op.anchor.point.point.x, begin_op.anchor.point.point.y, &minX, &maxX, &minY, &maxY, &boundsInitialized);
                    }
                    if (end_op == .anchor and end_op.anchor.point == .point) {
                        updateBounds(end_op.anchor.point.point.x, end_op.anchor.point.point.y, &minX, &maxX, &minY, &maxY, &boundsInitialized);
                    }
                }
            } else if (vector_count > 0 and ops.len % (vector_count + 1) == 0) {
                for (ops) |op| {
                    if (op == .anchor and op.anchor.point == .point) {
                        updateBounds(op.anchor.point.point.x, op.anchor.point.point.y, &minX, &maxX, &minY, &maxY, &boundsInitialized);
                    }
                }
            } else {
                const start_op = ops[ops.len - 2];
                if (start_op == .anchor and start_op.anchor.point == .point) {
                    const sx = start_op.anchor.point.point.x;
                    const sy = start_op.anchor.point.point.y;
                    walkInputRowBounds(sx, sy, input_data, row_idx, &minX, &maxX, &minY, &maxY, &boundsInitialized, coord_type);
                    updateBounds(sx, sy, &minX, &maxX, &minY, &maxY, &boundsInitialized);
                }
            }
        } else if (ops.len == 1) {
            const start_op = ops[0];
            if (start_op == .anchor and start_op.anchor.point == .point) {
                const sx = start_op.anchor.point.point.x;
                const sy = start_op.anchor.point.point.y;
                walkInputRowBounds(sx, sy, input_data, row_idx, &minX, &maxX, &minY, &maxY, &boundsInitialized, coord_type);
                updateBounds(sx, sy, &minX, &maxX, &minY, &maxY, &boundsInitialized);
            }
        }
    }

    if (!boundsInitialized) {
        minX = 0;
        maxX = 1;
        minY = 0;
        maxY = 1;
    }

    return ValsRange{ .x = .{ minX, maxX }, .y = .{ minY, maxY } };
}

/// Resolves line style (width, color, cap, join, dashing) for a given input row
/// from the parsed style definitions. Applies dashing directly to the context.
///
/// Looks up the style index from the datum mappings, then reads line width (supporting
/// normalized/global/output/local references), color with opacity blending, dashing
/// pattern/offset, line cap mode (butt/round/square), and line join mode (miter/round/bevel).
///
/// Example:
/// ```
/// const style = try resolveStyle(&ctx, styles, mappings, 0, height, pixel_scale);
/// // style.width, style.r/g/b/a, style.cap_mode, style.join_mode
/// ```
fn resolveLineAttrs(context: *z2d.Context, line_width: anytype, line_color: anytype, line_opacity: anytype, line_dashing: anytype, line_cap: anytype, line_join: anytype, height: i32, pixel_scale: f64) !LineStyle {
    var ls = LineStyle{
        .width = 10.0 * pixel_scale,
        .r = 0,
        .g = 0,
        .b = 0,
        .a = 255,
        .cap_mode = .butt,
        .join_mode = .miter,
    };

    if (line_width) |lw| {
        switch (lw.reference) {
            .normalized => {
                const h2: f64 = @floatFromInt(height);
                const v: f64 = @floatFromInt(lw.value);
                ls.width = v * h2 / 1000.0;
            },
            .global => {
                const v: f64 = @floatFromInt(lw.value);
                ls.width = v / 10.0 * pixel_scale;
            },
            .output => {
                const v: f64 = @floatFromInt(lw.value);
                ls.width = v * pixel_scale;
            },
            .local => {
                const v: f64 = @floatFromInt(lw.value);
                ls.width = v / 10.0 * pixel_scale;
            },
        }
    }
    if (line_color) |lc| {
        const rgb = colorNameToRGB(lc.value);
        ls.r = rgb.r;
        ls.g = rgb.g;
        ls.b = rgb.b;
    }
    if (line_opacity) |lo| {
        const alpha: u16 = @intCast(@as(u16, lo.value) * 255 / 100);
        ls.r = @intCast(@as(u16, ls.r) * alpha / 255);
        ls.g = @intCast(@as(u16, ls.g) * alpha / 255);
        ls.b = @intCast(@as(u16, ls.b) * alpha / 255);
        ls.a = @intCast(alpha);
    }

    if (line_dashing) |ld| {
        var dashes = try std.heap.page_allocator.alloc(f64, ld.onOff.len);
        for (ld.onOff, 0..) |val, i| {
            const v: f64 = @floatFromInt(val);
            dashes[i] = switch (ld.reference) {
                .normalized => v * @as(f64, @floatFromInt(height)) / 1000.0,
                .global => v / 10.0 * pixel_scale,
                .output => v * pixel_scale,
                .local => v / 10.0 * pixel_scale,
            };
        }
        context.setDashes(dashes);
        const offset_v: f64 = @floatFromInt(ld.offset);
        const offset_px = switch (ld.reference) {
            .normalized => offset_v * @as(f64, @floatFromInt(height)) / 1000.0,
            .global => offset_v / 10.0 * pixel_scale,
            .output => offset_v * pixel_scale,
            .local => offset_v / 10.0 * pixel_scale,
        };
        context.setDashOffset(-offset_px);
    } else {
        context.setDashes(&.{});
        context.setDashOffset(0);
    }

    if (line_cap) |cap| {
        ls.cap_mode = switch (cap.value) {
            .none => .butt,
            .butt => .butt,
            .round => .round,
            .square => .square,
        };
    }

    if (line_join) |join| {
        ls.join_mode = switch (join.value) {
            .none => .miter,
            .miter => .miter,
            .round => .round,
            .bevel => .bevel,
        };
    }

    return ls;
}

fn resolveStyle(context: *z2d.Context, styles: anytype, mappings: anytype, row_idx: usize, height: i32, pixel_scale: f64) !LineStyle {
    const style_idx = styleIndexForRow(mappings, row_idx);
    const attrs = if (style_idx < styles.len) styles[style_idx].styleValue.attributes else null;
    if (attrs) |a| {
        return resolveLineAttrs(context, a.lineWidth, a.lineColor, a.lineOpacity, a.lineDashing, a.lineCap, a.lineJoin, height, pixel_scale);
    }
    context.setDashes(&.{});
    context.setDashOffset(0);
    return LineStyle{
        .width = 10.0 * pixel_scale,
        .r = 0,
        .g = 0,
        .b = 0,
        .a = 255,
        .cap_mode = .butt,
        .join_mode = .miter,
    };
}

/// Draws a polyline from an anchor point through all input vectors/points.
/// Shared by origin mode (last anchor's begin) and single-anchor mode.
///
/// Steps:
/// - Convert start point to plot coordinates, moveTo
/// - Walk through input row elements:
///   - vector: add displacement to current position
///   - point: set absolute position
/// - Convert each intermediate position to plot coords, lineTo
/// - Clamp Y to [min_y, max_y] (viewport bounds)
/// - Stroke the path
///
/// Example:
/// ```
/// try drawPolylineFromAnchor(&ctx, 0, 0, &input_data, 0, origin_x, origin_y, x_scale, y_scale, min_y, max_y);
/// ```
fn drawPolylineFromAnchor(context: *z2d.Context, start_x: f64, start_y: f64, input_data: anytype, row_idx: usize, origin_x: f64, origin_y: f64, x_scale: f64, y_scale: f64, min_y: f64, max_y: f64, coordinate_type: anytype) !void {
    if (row_idx >= input_data.input.len) return;
    const input_row = input_data.input[row_idx];
    var heading: f32 = 0.0;

    for (input_row.row) |elem| {
        switch (elem) {
            .vector => |v| {
                var dx = @as(f64, v.x);
                var dy = @as(f64, v.y);
                if (coordinate_type == .polar) {
                    heading += v.y;
                    const angle_rad = heading * pi / 180.0;
                    dx = @as(f64, v.x) * @cos(angle_rad);
                    dy = @as(f64, v.x) * @sin(angle_rad);
                }
                context.resetPath();
                const bx = origin_x + start_x * x_scale;
                var by = origin_y - start_y * y_scale;
                if (by < min_y) by = min_y;
                if (by > max_y) by = max_y;
                try context.moveTo(bx, by);
                const ex = origin_x + (start_x + dx) * x_scale;
                var ey = origin_y - (start_y + dy) * y_scale;
                if (ey < min_y) ey = min_y;
                if (ey > max_y) ey = max_y;
                try context.lineTo(ex, ey);
                try context.stroke();
            },
            .vectors => |vs| {
                context.resetPath();
                var cur_x = start_x;
                var cur_y = start_y;
                var plot_x = origin_x + cur_x * x_scale;
                var plot_y = origin_y - cur_y * y_scale;
                if (plot_y < min_y) plot_y = min_y;
                if (plot_y > max_y) plot_y = max_y;
                try context.moveTo(plot_x, plot_y);
                for (vs) |v| {
                    var dx = @as(f64, v.x);
                    var dy = @as(f64, v.y);
                    if (coordinate_type == .polar) {
                        heading += v.y;
                        const angle_rad = heading * pi / 180.0;
                        dx = @as(f64, v.x) * @cos(angle_rad);
                        dy = @as(f64, v.x) * @sin(angle_rad);
                    }
                    cur_x += dx;
                    cur_y += dy;
                    plot_x = origin_x + cur_x * x_scale;
                    plot_y = origin_y - cur_y * y_scale;
                    if (plot_y < min_y) plot_y = min_y;
                    if (plot_y > max_y) plot_y = max_y;
                    try context.lineTo(plot_x, plot_y);
                }
                try context.stroke();
            },
            .point => |p| {
                var px = @as(f64, p.x);
                var py = @as(f64, p.y);
                if (coordinate_type == .polar) {
                    const angle_rad = p.y * pi / 180.0;
                    px = @as(f64, p.x) * @cos(angle_rad);
                    py = @as(f64, p.x) * @sin(angle_rad);
                }
                context.resetPath();
                const plot_px = origin_x + px * x_scale;
                var plot_py = origin_y - py * y_scale;
                if (plot_py < min_y) plot_py = min_y;
                if (plot_py > max_y) plot_py = max_y;
                try context.moveTo(plot_px, plot_py);
                try context.lineTo(plot_px, plot_py);
                try context.stroke();
            },
            // poly2d rows are dispatched to the polygon renderer instead of
            // this vector/point polyline path.
            .polygon, .matrix2d => {},
        }
    }
}

/// Draws polylines in coord mode, where ops are organized into steps of
/// (vector_count + 1) consecutive anchor points. Each step represents one
/// anchor's full polyline (start + all vectors).
///
/// Steps:
/// - Determine points_per_step from vector count
/// - For each step:
///   - reset path, walk its anchor points
///   - convert to plot coordinates (clamp Y)
///   - moveTo first point, lineTo subsequent ones
///   - stroke the completed polyline
///
/// Example:
/// ```
/// try drawCoordPolylines(&ctx, ops, &input_data, 0, origin_x, origin_y, x_scale, y_scale, min_y, max_y);
/// ```
fn drawCoordPolylines(context: *z2d.Context, ops: anytype, input_data: anytype, row_idx: usize, origin_x: f64, origin_y: f64, x_scale: f64, y_scale: f64, min_y: f64, max_y: f64) !void {
    const vector_count = if (row_idx < input_data.input.len) countVectors(input_data.input[row_idx]) else 0;
    const points_per_step = if (vector_count > 0) vector_count + 1 else 1;
    const step_count = ops.len / points_per_step;

    for (0..step_count) |s| {
        context.resetPath();
        var first = true;
        const start = s * points_per_step;
        const end = start + points_per_step;
        for (start..end) |j| {
            const op = ops[j];
            if (op == .anchor and op.anchor.point == .point) {
                const px = @as(f64, op.anchor.point.point.x);
                const py = @as(f64, op.anchor.point.point.y);
                const plot_x = origin_x + px * x_scale;
                var plot_y = origin_y - py * y_scale;
                if (plot_y < min_y) plot_y = min_y;
                if (plot_y > max_y) plot_y = max_y;
                if (first) {
                    try context.moveTo(plot_x, plot_y);
                    first = false;
                } else {
                    try context.lineTo(plot_x, plot_y);
                }
            }
        }
        try context.stroke();
    }
}

/// Draws (begin, end) line segments for fixed mode, where ops are interleaved
/// begin/end point pairs (begin_0, end_0, begin_1, end_1, ...).
///
/// Steps:
/// - Iterate over ops as consecutive pairs
/// - For each pair with valid anchor points:
///   - convert begin and end to plot coordinates (clamp Y)
///   - reset path, moveTo begin, lineTo end, stroke
fn drawFixedPairs(context: *z2d.Context, ops: anytype, origin_x: f64, origin_y: f64, x_scale: f64, y_scale: f64, min_y: f64, max_y: f64) !void {
    const pair_count = ops.len / 2;
    for (0..pair_count) |i| {
        const begin_op = ops[i * 2];
        const end_op = ops[i * 2 + 1];
        if (begin_op == .anchor and begin_op.anchor.point == .point and
            end_op == .anchor and end_op.anchor.point == .point)
        {
            const bx = @as(f64, begin_op.anchor.point.point.x);
            const by = @as(f64, begin_op.anchor.point.point.y);
            const ex = @as(f64, end_op.anchor.point.point.x);
            const ey = @as(f64, end_op.anchor.point.point.y);
            const plot_bx = origin_x + bx * x_scale;
            var plot_by = origin_y - by * y_scale;
            const plot_ex = origin_x + ex * x_scale;
            var plot_ey = origin_y - ey * y_scale;
            if (plot_by < min_y) plot_by = min_y;
            if (plot_by > max_y) plot_by = max_y;
            if (plot_ey < min_y) plot_ey = min_y;
            if (plot_ey > max_y) plot_ey = max_y;

            context.resetPath();
            try context.moveTo(plot_bx, plot_by);
            try context.lineTo(plot_ex, plot_ey);
            try context.stroke();
        }
    }
}

/// Draws all axis overlays (lines, ticks, and value labels).
fn drawAxisOverlays(context: *z2d.Context, io: std.Io, metrics: *text_metrics.Cache, axisOverlays: anytype, origin_x: f64, origin_y: f64, x_scale: f64, y_scale: f64, min_y: f64, max_y: f64, pixel_scale: f64) !void {
    var font_set = false;
    defer if (font_set) context.deinitFont();
    // The font is loaded once for the whole figure, so labels must be measured
    // against whichever font actually made it into the context.
    var active_font: []const u8 = "";

    for (axisOverlays) |overlay| {
        const ax = origin_x + @as(f64, overlay.from.x) * x_scale;
        const ay = origin_y - @as(f64, overlay.from.y) * y_scale;
        const bx = origin_x + @as(f64, overlay.to.x) * x_scale;
        const by = origin_y - @as(f64, overlay.to.y) * y_scale;

        const ay_clamped = std.math.clamp(ay, min_y, max_y);
        const by_clamped = std.math.clamp(by, min_y, max_y);

        // Draw axis line
        const rgb_line = colorNameToRGB(overlay.line.color);
        const alpha_line: u16 = @intCast(@as(u16, overlay.line.opacity) * 255 / 100);
        const r_line: u8 = @intCast(@as(u16, rgb_line.r) * alpha_line / 255);
        const g_line: u8 = @intCast(@as(u16, rgb_line.g) * alpha_line / 255);
        const b_line: u8 = @intCast(@as(u16, rgb_line.b) * alpha_line / 255);
        const a_line: u8 = @intCast(alpha_line);
        context.setSourceToPixel(.{ .rgba = .{ .r = r_line, .g = g_line, .b = b_line, .a = a_line } });
        context.setLineWidth(@as(f64, @floatFromInt(overlay.line.size)) * pixel_scale);
        context.resetPath();
        try context.moveTo(ax, ay_clamped);
        try context.lineTo(bx, by_clamped);
        try context.stroke();

        // Pixel-space axis vector and perpendiculars
        const pdx = bx - ax;
        const pdy = by - ay;
        const plen = @sqrt(pdx * pdx + pdy * pdy);
        if (plen < 1e-10) continue;
        // "above" = left side of direction = (dy, -dx) normalized
        const abx = pdy / plen;
        const aby = -pdx / plen;
        // "below" = right side of direction = (-dy, dx) normalized
        const bbx = -pdy / plen;
        const bby = pdx / plen;

        // Data-space unit vector (for placing tick/value positions along axis)
        const ddx = overlay.to.x - overlay.from.x;
        const ddy = overlay.to.y - overlay.from.y;
        const dlen = @sqrt(ddx * ddx + ddy * ddy);
        const dux = if (dlen > 1e-10) ddx / dlen else 1.0;
        const duy = if (dlen > 1e-10) ddy / dlen else 0.0;
        // Positions are coordinates in the data frame, not offsets from the
        // from-point: a tick needs the point on the axis line whose projection
        // onto the axis direction equals the coordinate, so subtract the
        // from-point's own projection along that direction.
        const from_off = overlay.from.x * dux + overlay.from.y * duy;

        // Draw ticks
        if (overlay.ticks) |ticks| {
            const rgb_tick = colorNameToRGB(ticks.style.color);
            const alpha_tick: u16 = @intCast(@as(u16, ticks.style.opacity) * 255 / 100);
            const r_tick: u8 = @intCast(@as(u16, rgb_tick.r) * alpha_tick / 255);
            const g_tick: u8 = @intCast(@as(u16, rgb_tick.g) * alpha_tick / 255);
            const b_tick: u8 = @intCast(@as(u16, rgb_tick.b) * alpha_tick / 255);
            const a_tick: u8 = @intCast(alpha_tick);
            context.setSourceToPixel(.{ .rgba = .{ .r = r_tick, .g = g_tick, .b = b_tick, .a = a_tick } });
            context.setLineWidth(@as(f64, @floatFromInt(ticks.style.size)) * pixel_scale);

            const th = @as(f64, @floatFromInt(ticks.style.height)) * pixel_scale;

            for (ticks.positions) |pos| {
                const p_ax = overlay.from.x + dux * (pos - from_off);
                const p_ay = overlay.from.y + duy * (pos - from_off);
                const plot_px = origin_x + @as(f64, p_ax) * x_scale;
                const plot_py = origin_y - @as(f64, p_ay) * y_scale;

                switch (ticks.style.form) {
                    .above => {
                        context.resetPath();
                        try context.moveTo(plot_px, plot_py);
                        try context.lineTo(plot_px + abx * th, plot_py + aby * th);
                        try context.stroke();
                    },
                    .below => {
                        context.resetPath();
                        try context.moveTo(plot_px, plot_py);
                        try context.lineTo(plot_px + bbx * th, plot_py + bby * th);
                        try context.stroke();
                    },
                    .middle => {
                        context.resetPath();
                        try context.moveTo(plot_px - abx * th * 0.5, plot_py - aby * th * 0.5);
                        try context.lineTo(plot_px + abx * th * 0.5, plot_py + aby * th * 0.5);
                        try context.stroke();
                    },
                    .dot => {
                        context.resetPath();
                        try context.arc(plot_px, plot_py, th * 0.5, 0, 2 * std.math.pi);
                        try context.fill();
                    },
                    .square => {
                        const half = th * 0.5;
                        context.resetPath();
                        try context.moveTo(plot_px - half, plot_py - half);
                        try context.lineTo(plot_px + half, plot_py - half);
                        try context.lineTo(plot_px + half, plot_py + half);
                        try context.lineTo(plot_px - half, plot_py + half);
                        try context.closePath();
                        try context.fill();
                    },
                }
            }
        }

        // Draw values
        if (overlay.values) |vals| {
            const rgb_val = colorNameToRGB(vals.style.color);
            const alpha_val: u16 = @intCast(@as(u16, vals.style.opacity) * 255 / 100);
            const r_val: u8 = @intCast(@as(u16, rgb_val.r) * alpha_val / 255);
            const g_val: u8 = @intCast(@as(u16, rgb_val.g) * alpha_val / 255);
            const b_val: u8 = @intCast(@as(u16, rgb_val.b) * alpha_val / 255);
            const a_val: u8 = @intCast(alpha_val);
            context.setSourceToPixel(.{ .rgba = .{ .r = r_val, .g = g_val, .b = b_val, .a = a_val } });
            context.setFontSize(@as(f64, @floatFromInt(vals.style.size)) * pixel_scale);

            if (!font_set) {
                const font_path = if (std.mem.eql(u8, vals.style.font, "default"))
                    text_metrics.default_font_path
                else
                    vals.style.font;
                text_metrics.setContextFont(context, font_path);
                active_font = font_path;
                font_set = true;
            }

            // Value labels are placed relative to the tick that precedes them:
            // "above"/"below" is the side of the axis the tick points to, so the
            // label always sits beyond the tick tip, offset by `spacing`, no
            // matter how the axis is oriented. The `angle` attribute rotates the
            // label counter-clockwise from the axis direction (0 = the label
            // reads along the axis, which preserves horizontal-axis placement).
            const th = if (overlay.ticks) |ticks| @as(f64, @floatFromInt(ticks.style.height)) * pixel_scale else 0.0;
            const tick_form = if (overlay.ticks) |ticks| ticks.style.form else null;
            const font_size = @as(f64, @floatFromInt(vals.style.size)) * pixel_scale;
            const spacing = @as(f64, @floatFromInt(vals.style.spacing)) * pixel_scale;

            // Device-space unit vector along the axis (FROM -> TO); the label
            // reads in this direction when angle is 0.
            const adx = pdx / plen;
            const ady = pdy / plen;
            const axis_angle = std.math.atan2(ady, adx);
            // Positive angle rotates the label counter-clockwise on screen.
            const angle_offset = -switch (vals.style.angle) {
                .degrees => |d| @as(f64, d) * std.math.pi / 180.0,
                .radians => |r| @as(f64, r),
            };

            var tick_above_ext: f64 = 0.0;
            var tick_below_ext: f64 = 0.0;
            if (tick_form) |tf| {
                switch (tf) {
                    .above => tick_above_ext = th,
                    .below => tick_below_ext = th,
                    .middle => {
                        tick_above_ext = th * 0.5;
                        tick_below_ext = th * 0.5;
                    },
                    .dot, .square => {
                        tick_above_ext = th * 0.5;
                        tick_below_ext = th * 0.5;
                    },
                }
            }

            // The label side and its outward normal: "above" is the left side
            // of the axis direction, "below" the right side (device space).
            // This is general for any axis orientation, horizontal or vertical.
            const label_is_above = vals.style.form == .above;
            const label_nx: f64 = if (label_is_above) abx else bbx;
            const label_ny: f64 = if (label_is_above) aby else bby;
            // The label's near edge clears the axis: when an axis tick points to
            // this side the label sits `spacing` beyond the tick tip, otherwise
            // it sits `spacing` beyond the line's own outer edge. Both are
            // measured outward from the axis centre line.
            const side_ext = if (label_is_above) tick_above_ext else tick_below_ext;
            const line_half: f64 = @as(f64, @floatFromInt(overlay.line.size)) * pixel_scale * 0.5;
            const clear_off: f64 = if (side_ext > 0.0) side_ext + spacing else line_half + spacing;
            // With showText the top of the ascender sits at y (glyphs grow
            // downward), so above labels are placed on the negative local side
            // and below labels on the positive side.
            const y_local: f64 = if (label_is_above) -font_size else 0.0;
            const label_theta = axis_angle + angle_offset;
            const c_theta = @cos(label_theta);
            const s_theta = @sin(label_theta);

            for (vals.vals) |val| {
                const v_ax = overlay.from.x + dux * (val - from_off);
                const v_ay = overlay.from.y + duy * (val - from_off);
                const plot_vx = origin_x + @as(f64, v_ax) * x_scale;
                const plot_vy = origin_y - @as(f64, v_ay) * y_scale;

                const val_str = try std.fmt.allocPrint(std.heap.page_allocator, "{d}", .{val});
                defer std.heap.page_allocator.free(val_str);

                // Where the label actually inks, measured against the font in
                // use. The estimate is only a fallback: it assumes a monospace
                // advance of 0.6 * font_size and a digit ink middle 0.6 *
                // font_size below the em box top, both of which are wrong by
                // enough to be visible at larger sizes.
                const est_ink = text_metrics.InkBox{
                    .x0 = 0.0,
                    .x1 = font_size * 0.6 * @as(f64, @floatFromInt(val_str.len)),
                    .y0 = 0.0,
                    .y1 = font_size * 0.6,
                };
                const ink = metrics.get(io, active_font, font_size, val_str, est_ink);

                // Which point of the inked label lands on the anchor. The text
                // is always drawn at local x=0 and only the pivot moves, so the
                // mapping p -> anchor + R*(p - pivot) picks which edge is
                // pinned. All three are measured against the inked pixels, not
                // the advance width, so the edge that lands on the tick is the
                // edge the reader sees. `center` is the historical behaviour
                // and keeps the label symmetric about the tick, but a longer
                // number then grows in both directions and can reach back
                // across the axis line. `start` pins the leading edge and `end`
                // the trailing edge, so the near edge stays exactly `spacing`
                // off the axis whatever the digit count.
                const pivot_cx = switch (vals.style.edge) {
                    .center => ink.midX(),
                    .start => ink.x0,
                    .end => ink.x1,
                };
                // Vertically the ink middle is always the pivot, so the number
                // reads as centred on the tick at every angle.
                const text_cy = y_local + ink.midY();

                // The label extends away from the axis on the tick side. The
                // ink it produces is measured before the anchor is chosen, so
                // the anchor can be placed where the inked near edge (the edge
                // closest to the axis) lands exactly `clear_off` outward of the
                // axis centre line -- whatever the label `angle`. z2d's rotate
                // maps a local point (x, y) to (c*x - s*y, s*x + c*y), and
                // `pivot_cx`/`text_cy` are the pivot of the label's ink box, so
                // the pivot's own outward projection has to be added back when
                // turning the near-edge constraint into a pivot placement.
                const proj = struct {
                    fn p(nx: f64, ny: f64, c: f64, s: f64, y_off: f64, x: f64, y: f64) f64 {
                        const dy = y - y_off;
                        return nx * (c * x - s * dy) + ny * (s * x + c * dy);
                    }
                }.p;
                const ink_x0 = ink.x0;
                const ink_y0 = y_local + ink.y0;
                const ink_x1 = ink.x1;
                const ink_y1 = y_local + ink.y1;
                const min_proj = @min(
                    @min(proj(label_nx, label_ny, c_theta, s_theta, y_local, ink_x0, ink_y0), proj(label_nx, label_ny, c_theta, s_theta, y_local, ink_x1, ink_y0)),
                    @min(proj(label_nx, label_ny, c_theta, s_theta, y_local, ink_x0, ink_y1), proj(label_nx, label_ny, c_theta, s_theta, y_local, ink_x1, ink_y1)),
                );
                const proj_pivot = proj(label_nx, label_ny, c_theta, s_theta, y_local, pivot_cx, text_cy);
                const anchor_x = plot_vx + label_nx * (clear_off - min_proj + proj_pivot);
                const anchor_y = plot_vy + label_ny * (clear_off - min_proj + proj_pivot);

                // Rotate the label about that pivot and place the pivot exactly
                // on the anchor point. z2d's translate appends to the CTM
                // (CTM * T), so the sequence below maps the pivot point to the
                // anchor: point p -> anchor + R*(p - pivot).
                const saved_ctm = context.getTransformation();
                context.translate(anchor_x, anchor_y);
                context.rotate(axis_angle + angle_offset);
                context.translate(-pivot_cx, -text_cy);
                context.showText(val_str, 0, y_local) catch {};
                context.setTransformation(saved_ctm);
            }
        }
    }
}

/// Device-space bounding box of everything an axis overlay paints that can
/// extend beyond the data area: the axis line itself (which the drawing code
/// clamps into the draw rect), the tick strokes, and the value labels at their
/// chosen clearance and rotation. Used during layout to reserve per-side
/// margin room so overlay content never runs under the pane border.
const DeviceBox = struct {
    x0: f64,
    y0: f64,
    x1: f64,
    y1: f64,

    fn include(self: *DeviceBox, x: f64, y: f64) void {
        self.x0 = @min(self.x0, x);
        self.y0 = @min(self.y0, y);
        self.x1 = @max(self.x1, x);
        self.y1 = @max(self.y1, y);
    }
};

fn axisOverlayDeviceBounds(
    overlay: anytype,
    io: std.Io,
    metrics: *text_metrics.Cache,
    origin_x: f64,
    origin_y: f64,
    x_scale: f64,
    y_scale: f64,
    pixel_scale: f64,
) DeviceBox {
    const ax = origin_x + @as(f64, overlay.from.x) * x_scale;
    const ay = origin_y - @as(f64, overlay.from.y) * y_scale;
    const bx = origin_x + @as(f64, overlay.to.x) * x_scale;
    const by = origin_y - @as(f64, overlay.to.y) * y_scale;

    var box = DeviceBox{
        .x0 = @min(ax, bx),
        .y0 = @min(ay, by),
        .x1 = @max(ax, bx),
        .y1 = @max(ay, by),
    };

    const pdx = bx - ax;
    const pdy = by - ay;
    const plen = @sqrt(pdx * pdx + pdy * pdy);
    if (plen < 1e-10) return box;
    const abx = pdy / plen;
    const aby = -pdx / plen;
    const bbx = -pdy / plen;
    const bby = pdx / plen;

    const ddx = overlay.to.x - overlay.from.x;
    const ddy = overlay.to.y - overlay.from.y;
    const dlen = @sqrt(ddx * ddx + ddy * ddy);
    const dux = if (dlen > 1e-10) ddx / dlen else 1.0;
    const duy = if (dlen > 1e-10) ddy / dlen else 0.0;
    const from_off = overlay.from.x * dux + overlay.from.y * duy;

    if (overlay.ticks) |ticks| {
        const th = @as(f64, @floatFromInt(ticks.style.height)) * pixel_scale;
        for (ticks.positions) |pos| {
            const p_ax = overlay.from.x + dux * (pos - from_off);
            const p_ay = overlay.from.y + duy * (pos - from_off);
            const plot_px = origin_x + @as(f64, p_ax) * x_scale;
            const plot_py = origin_y - @as(f64, p_ay) * y_scale;
            switch (ticks.style.form) {
                .above => box.include(plot_px + abx * th, plot_py + aby * th),
                .below => box.include(plot_px + bbx * th, plot_py + bby * th),
                .middle, .dot, .square => {
                    box.include(plot_px - abx * th * 0.5, plot_py - aby * th * 0.5);
                    box.include(plot_px + abx * th * 0.5, plot_py + aby * th * 0.5);
                },
            }
        }
    }

    if (overlay.values) |vals| {
        const font_path = if (std.mem.eql(u8, vals.style.font, "default"))
            text_metrics.default_font_path
        else
            vals.style.font;
        const th = if (overlay.ticks) |ticks| @as(f64, @floatFromInt(ticks.style.height)) * pixel_scale else 0.0;
        const tick_form = if (overlay.ticks) |ticks| ticks.style.form else null;
        const font_size = @as(f64, @floatFromInt(vals.style.size)) * pixel_scale;
        const spacing = @as(f64, @floatFromInt(vals.style.spacing)) * pixel_scale;

        const adx = pdx / plen;
        const ady = pdy / plen;
        const axis_angle = std.math.atan2(ady, adx);
        const angle_offset = -switch (vals.style.angle) {
            .degrees => |d| @as(f64, d) * std.math.pi / 180.0,
            .radians => |r| @as(f64, r),
        };

        var tick_above_ext: f64 = 0.0;
        var tick_below_ext: f64 = 0.0;
        if (tick_form) |tf| {
            switch (tf) {
                .above => tick_above_ext = th,
                .below => tick_below_ext = th,
                .middle, .dot, .square => {
                    tick_above_ext = th * 0.5;
                    tick_below_ext = th * 0.5;
                },
            }
        }

        const label_is_above = vals.style.form == .above;
        const label_nx: f64 = if (label_is_above) abx else bbx;
        const label_ny: f64 = if (label_is_above) aby else bby;
        const side_ext = if (label_is_above) tick_above_ext else tick_below_ext;
        const line_half: f64 = @as(f64, @floatFromInt(overlay.line.size)) * pixel_scale * 0.5;
        const clear_off: f64 = if (side_ext > 0.0) side_ext + spacing else line_half + spacing;
        const y_local: f64 = if (label_is_above) -font_size else 0.0;
        const label_theta = axis_angle + angle_offset;
        const c_theta = @cos(label_theta);
        const s_theta = @sin(label_theta);

        const proj = struct {
            fn p(nx: f64, ny: f64, c: f64, s: f64, y_off: f64, x: f64, y: f64) f64 {
                const dy = y - y_off;
                return nx * (c * x - s * dy) + ny * (s * x + c * dy);
            }
        }.p;

        for (vals.vals) |val| {
            const v_ax = overlay.from.x + dux * (val - from_off);
            const v_ay = overlay.from.y + duy * (val - from_off);
            const plot_vx = origin_x + @as(f64, v_ax) * x_scale;
            const plot_vy = origin_y - @as(f64, v_ay) * y_scale;

            const val_str = std.fmt.allocPrint(std.heap.page_allocator, "{d}", .{val}) catch continue;
            defer std.heap.page_allocator.free(val_str);

            const est_ink = text_metrics.InkBox{
                .x0 = 0.0,
                .x1 = font_size * 0.6 * @as(f64, @floatFromInt(val_str.len)),
                .y0 = 0.0,
                .y1 = font_size * 0.6,
            };
            const ink = metrics.get(io, font_path, font_size, val_str, est_ink);

            const pivot_cx = switch (vals.style.edge) {
                .center => ink.midX(),
                .start => ink.x0,
                .end => ink.x1,
            };
            const text_cy = y_local + ink.midY();

            const ink_x0 = ink.x0;
            const ink_y0 = y_local + ink.y0;
            const ink_x1 = ink.x1;
            const ink_y1 = y_local + ink.y1;
            const min_proj = @min(
                @min(proj(label_nx, label_ny, c_theta, s_theta, y_local, ink_x0, ink_y0), proj(label_nx, label_ny, c_theta, s_theta, y_local, ink_x1, ink_y0)),
                @min(proj(label_nx, label_ny, c_theta, s_theta, y_local, ink_x0, ink_y1), proj(label_nx, label_ny, c_theta, s_theta, y_local, ink_x1, ink_y1)),
            );
            const proj_pivot = proj(label_nx, label_ny, c_theta, s_theta, y_local, pivot_cx, text_cy);

            // point p -> anchor + R*(p - pivot)
            const anchor_x = plot_vx + label_nx * (clear_off - min_proj + proj_pivot);
            const anchor_y = plot_vy + label_ny * (clear_off - min_proj + proj_pivot);
            box.include(anchor_x + c_theta * (ink_x0 - pivot_cx) - s_theta * (ink_y0 - text_cy), anchor_y + s_theta * (ink_x0 - pivot_cx) + c_theta * (ink_y0 - text_cy));
            box.include(anchor_x + c_theta * (ink_x1 - pivot_cx) - s_theta * (ink_y0 - text_cy), anchor_y + s_theta * (ink_x1 - pivot_cx) + c_theta * (ink_y0 - text_cy));
            box.include(anchor_x + c_theta * (ink_x0 - pivot_cx) - s_theta * (ink_y1 - text_cy), anchor_y + s_theta * (ink_x0 - pivot_cx) + c_theta * (ink_y1 - text_cy));
            box.include(anchor_x + c_theta * (ink_x1 - pivot_cx) - s_theta * (ink_y1 - text_cy), anchor_y + s_theta * (ink_x1 - pivot_cx) + c_theta * (ink_y1 - text_cy));
        }
    }

    return box;
}

/// Renders all parsed outputs onto a z2d canvas and returns the resulting image
/// (or writes it to a PNG file if output_path is provided).
///
/// Processing phases:
/// 1. Canvas setup: create surface, fill pane background (default opaque white)
/// 2. Bounds computation: find min/max X/Y across all outputs via computeBounds
/// 3. Coordinate transform: compute scale and origin from bounds + margin
/// 4. Drawing loop: for each input row:
///    a. Resolve line style (width, color, dashing, caps) via resolveStyle
///    b. Pt2d rows: draw each input point as a marker via pt2d.drawPoints
///    c. Draw data based on orientation:
///       - coord: drawCoordPolylines (multiple polyline steps)
///       - origin: drawPolylineFromAnchor (input polyline at last anchor)
///       - fixed: drawFixedPairs ((begin, end) segments)
///       - single anchor: drawPolylineFromAnchor (input polyline from anchor)
/// 5. Output: write PNG or return RenderedImage with pixel data
/// How far one line of a multi line text sits below the previous one, as a
/// multiple of the text size. z2d keeps the metrics of a loaded font to itself,
/// so this is a plain factor rather than the ascent and descent of the font at
/// hand; it sits close enough to the fonts in use.
fn text_line_height(size: u16) f64 {
    return @as(f64, @floatFromInt(size)) * 1.2;
}

/// Draws one text overlay at `plot_x`, `plot_y`, as many lines as the value
/// holds. The lines are separated by `\n`, which the parser has already decoded
/// into a real newline, and each one after the first is put a line height below
/// the previous one. A value without any is a single line, as it always was.
fn drawTextOverlay(context: *z2d.Context, txt: anytype, plot_x: f64, plot_y: f64, line_height: f64) void {
    var lines = std.mem.splitScalar(u8, txt.value, '\n');
    var index: usize = 0;
    while (lines.next()) |line| {
        const offset = @as(f64, @floatFromInt(index)) * line_height;
        if (txt.angle != 0) {
            const saved = context.transformation;
            // Data-space angles are CCW with y-up; z2d screen space is y-down,
            // so we negate the angle to preserve the same visual orientation.
            const angle_rad = -std.math.degreesToRadians(@as(f64, txt.angle));
            context.transformation = z2d.Transformation.identity.translate(plot_x, plot_y).rotate(angle_rad);
            context.showText(line, 0, offset) catch {};
            context.transformation = saved;
        } else {
            context.showText(line, plot_x, plot_y + offset) catch {};
        }
        index += 1;
    }
}

pub fn plot_via_z2d(io: std.Io, parsed_data: anytype, output_path: ?[]const u8) !RenderedImage {
    if (parsed_data.panes.len == 0) {
        return error.NoPanes;
    }
    const pane = parsed_data.panes[0];
    const outputs = parsed_data.outputs;
    const input_data = parsed_data.inputs;
    var width: i32 = 600;
    var height: i32 = 600;
    if (pane.paneValue.paneSize) |s| {
        width = @intCast(s.width);
        height = @intCast(s.height);
    }

    // All pixel dimensions (line widths, marker sizes, tick sizes, font sizes,
    // spacing, margins, borders) are expressed for the default 600x600 pane.
    // Scaling them linearly with the pane size keeps the whole figure looking
    // identical when the rendered image is rescaled (e.g. terminal display).
    const pixel_scale: f64 = @min(@as(f64, @floatFromInt(width)), @as(f64, @floatFromInt(height))) / 600.0;

    var surface = try z2d.Surface.init(.image_surface_rgba, std.heap.page_allocator, width, height);
    defer surface.deinit(std.heap.page_allocator);

    var context = z2d.Context.init(io, std.heap.page_allocator, &surface);

    // Resolve pane border (inline or from parsed border definitions)
    const pane_border = blk: {
        const pb = pane.paneValue.border;
        switch (pb) {
            .none => break :blk null,
            .defined => |b| break :blk b,
            .ref => |name| {
                if (@hasField(@TypeOf(parsed_data), "borders")) {
                    for (parsed_data.borders) |bdef| {
                        if (std.mem.eql(u8, bdef.name, name)) {
                            break :blk bdef.w;
                        }
                    }
                }
                break :blk null;
            },
        }
    };
    const border_width: f64 = if (pane_border) |b| @as(f64, @floatFromInt(b.width)) * pixel_scale else 0.0;

    var metrics = text_metrics.Cache.init(std.heap.page_allocator);
    defer metrics.deinit();
    const active_font = chooseActiveFont(parsed_data);
    var legend_arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer legend_arena.deinit();
    const legend_plan = try buildLegendPlan(&context, io, &metrics, legend_arena.allocator(), parsed_data, input_data, height, pixel_scale, active_font);
    const legend_reserved = if (legend_plan) |p| legendReservedMargins(p) else ReservedMargins{ .left = 0, .right = 0, .top = 0, .bottom = 0 };

    // Keep the plot pane at its specified size and place the legend in canvas
    // space added outside that pane, so changing the legend or its border never
    // shrinks or moves the matrix.
    const ext_left: i32 = if (legend_plan != null) @intFromFloat(@ceil(@max(0.0, legend_reserved.left))) else 0;
    const ext_right: i32 = if (legend_plan != null) @intFromFloat(@ceil(@max(0.0, legend_reserved.right))) else 0;
    const ext_top: i32 = if (legend_plan != null) @intFromFloat(@ceil(@max(0.0, legend_reserved.top))) else 0;
    const ext_bottom: i32 = if (legend_plan != null) @intFromFloat(@ceil(@max(0.0, legend_reserved.bottom))) else 0;
    const ext_left_f: f64 = @floatFromInt(ext_left);
    const ext_top_f: f64 = @floatFromInt(ext_top);
    const canvas_w: i32 = width + ext_left + ext_right;
    const canvas_h: i32 = height + ext_top + ext_bottom;

    if (canvas_w != width or canvas_h != height) {
        surface.deinit(std.heap.page_allocator);
        surface = try z2d.Surface.init(.image_surface_rgba, std.heap.page_allocator, canvas_w, canvas_h);
        context = z2d.Context.init(io, std.heap.page_allocator, &surface);
    }

    // Resolve pane background (defaults to opaque white) and fill the whole
    // drawing area. A background with opacity below 100 blends toward white,
    // like every other object color; the border, when present, is drawn on top.
    var bg_r: u8 = 255;
    var bg_g: u8 = 255;
    var bg_b: u8 = 255;
    var bg_a: u8 = 255;
    switch (pane.paneValue.background) {
        .none => {},
        .defined => |b| {
            const rgb = colorNameToRGB(b.color);
            bg_a = @intCast(@as(u16, b.opacity) * 255 / 100);
            bg_r = @intCast(@as(u16, rgb.r) * bg_a / 255);
            bg_g = @intCast(@as(u16, rgb.g) * bg_a / 255);
            bg_b = @intCast(@as(u16, rgb.b) * bg_a / 255);
        },
    }
    context.setSourceToPixel(.{ .rgba = .{ .r = bg_r, .g = bg_g, .b = bg_b, .a = bg_a } });
    context.setLineWidth(0.0); // Disable stroke during fill
    try context.moveTo(0, 0);
    try context.lineTo(@floatFromInt(canvas_w), 0);
    try context.lineTo(@floatFromInt(canvas_w), @floatFromInt(canvas_h));
    try context.lineTo(0, @floatFromInt(canvas_h));
    try context.closePath();
    try context.fill();
    context.setLineWidth(10.0); // Re-enable for data lines
    context.resetPath(); // Clear path state after fill

    // Draw border around the plot pane if present
    if (pane_border) |border_val| {
        const bw = @as(f64, @floatFromInt(border_val.width)) * pixel_scale;
        const rgb = colorNameToRGB(border_val.color);
        const alpha: u16 = @intCast(@as(u16, border_val.opacity) * 255 / 100);
        const r: u8 = @intCast(@as(u16, rgb.r) * alpha / 255);
        const g: u8 = @intCast(@as(u16, rgb.g) * alpha / 255);
        const b: u8 = @intCast(@as(u16, rgb.b) * alpha / 255);
        const a: u8 = @intCast(alpha);
        context.setSourceToPixel(.{ .rgba = .{ .r = r, .g = g, .b = b, .a = a } });
        context.setLineWidth(bw);
        context.resetPath();
        const half_bw = bw / 2.0;
        const x0 = ext_left_f + half_bw;
        const y0 = ext_top_f + half_bw;
        const x1 = ext_left_f + @as(f64, @floatFromInt(width)) - half_bw;
        const y1 = ext_top_f + @as(f64, @floatFromInt(height)) - half_bw;
        try context.moveTo(x0, y0);
        try context.lineTo(x1, y0);
        try context.lineTo(x1, y1);
        try context.lineTo(x0, y1);
        try context.closePath();
        try context.stroke();
    }

    const CoordOrientation = @typeInfo(@TypeOf(parsed_data.styles[0].styleValue.coordinateOrientation)).optional.child;
    const coord_orientations = try std.heap.page_allocator.alloc(CoordOrientation, outputs.transformationPairs.len);
    defer std.heap.page_allocator.free(coord_orientations);
    for (0..outputs.transformationPairs.len) |idx| {
        const style_idx = styleIndexForRow(parsed_data.datum.mappings, idx);
        coord_orientations[idx] = if (style_idx < parsed_data.styles.len and parsed_data.styles[style_idx].styleValue.coordinateOrientation != null)
            parsed_data.styles[style_idx].styleValue.coordinateOrientation.?
        else
            .fixed;
    }

    const StyleCoordType = @typeInfo(@TypeOf(parsed_data.styles[0].styleValue.coordinateSystem)).optional.child;
    const coord_types = try std.heap.page_allocator.alloc(StyleCoordType, outputs.transformationPairs.len);
    defer std.heap.page_allocator.free(coord_types);
    for (0..outputs.transformationPairs.len) |idx| {
        const style_idx = styleIndexForRow(parsed_data.datum.mappings, idx);
        coord_types[idx] = if (style_idx < parsed_data.styles.len and parsed_data.styles[style_idx].styleValue.coordinateSystem != null)
            parsed_data.styles[style_idx].styleValue.coordinateSystem.?
        else
            .xy;
    }

    var bounds = computeBounds(parsed_data.styles, outputs, input_data, coord_orientations, coord_types, parsed_data.datum.mappings);
    if (@hasField(@TypeOf(parsed_data), "textOverlays")) {
        for (parsed_data.textOverlays) |txt| {
            if (txt.x < bounds.x[0]) bounds.x[0] = txt.x;
            if (txt.x > bounds.x[1]) bounds.x[1] = txt.x;
            if (txt.y < bounds.y[0]) bounds.y[0] = txt.y;
            if (txt.y > bounds.y[1]) bounds.y[1] = txt.y;
        }
    }
    if (@hasField(@TypeOf(parsed_data), "axisOverlays")) {
        for (parsed_data.axisOverlays) |axis| {
            if (axis.from.x < bounds.x[0]) bounds.x[0] = axis.from.x;
            if (axis.from.x > bounds.x[1]) bounds.x[1] = axis.from.x;
            if (axis.from.y < bounds.y[0]) bounds.y[0] = axis.from.y;
            if (axis.from.y > bounds.y[1]) bounds.y[1] = axis.from.y;
            if (axis.to.x < bounds.x[0]) bounds.x[0] = axis.to.x;
            if (axis.to.x > bounds.x[1]) bounds.x[1] = axis.to.x;
            if (axis.to.y < bounds.y[0]) bounds.y[0] = axis.to.y;
            if (axis.to.y > bounds.y[1]) bounds.y[1] = axis.to.y;
        }
    }

    const x_range = bounds.x[1] - bounds.x[0];
    const y_range = bounds.y[1] - bounds.y[0];

    const margin: f64 = 20.0 * pixel_scale;
    const min_margin = margin + border_width;

    if (x_range >= 0 and y_range >= 0) {
        // Reserve per-side margin room for axis ticks and value labels that
        // point away from the data area, so they clear the pane border. The
        // overlay extents are device pixels (tick heights, label ink), so a
        // couple of fixed-point iterations settle on the needed room even
        // though the axis direction in device space depends on the scales.
        var m_left = min_margin;
        var m_right = min_margin;
        var m_top = min_margin;
        var m_bottom = min_margin;

        var extra_left: f64 = 0.0;
        var extra_right: f64 = 0.0;
        var extra_top: f64 = 0.0;
        var extra_bottom: f64 = 0.0;

        var x_scale: f64 = 0;
        var y_scale: f64 = 0;
        var origin_x: f64 = 0;
        var origin_y: f64 = 0;

        var iter: usize = 0;
        while (iter < 4) : (iter += 1) {
            const draw_width = @as(f64, @floatFromInt(canvas_w)) - m_left - m_right;
            const draw_height = @as(f64, @floatFromInt(canvas_h)) - m_top - m_bottom;
            const rX = if (x_range > 0) draw_width / @as(f64, x_range) else draw_width;
            const rY = if (y_range > 0) draw_height / @as(f64, y_range) else draw_height;

            x_scale = rX;
            y_scale = rY;

            origin_x = m_left - @as(f64, bounds.x[0]) * x_scale;
            origin_y = @as(f64, @floatFromInt(canvas_h)) - m_bottom + @as(f64, bounds.y[0]) * y_scale;

            if (@hasField(@TypeOf(parsed_data), "axisOverlays")) {
                for (parsed_data.axisOverlays) |overlay| {
                    const env = axisOverlayDeviceBounds(overlay, io, &metrics, origin_x, origin_y, x_scale, y_scale, pixel_scale);
                    extra_left = @max(extra_left, m_left - env.x0);
                    extra_right = @max(extra_right, env.x1 - (@as(f64, @floatFromInt(canvas_w)) - m_right));
                    extra_top = @max(extra_top, m_top - env.y0);
                    extra_bottom = @max(extra_bottom, env.y1 - (@as(f64, @floatFromInt(canvas_h)) - m_bottom));
                }
            }

            m_left = min_margin + @max(0.0, extra_left) + ext_left_f;
            m_right = min_margin + @max(0.0, extra_right) + @as(f64, @floatFromInt(ext_right));
            m_top = min_margin + @max(0.0, extra_top) + ext_top_f;
            m_bottom = min_margin + @max(0.0, extra_bottom) + @as(f64, @floatFromInt(ext_bottom));
        }

        // Re-derive the transforms from the settled margins.
        const draw_width = @as(f64, @floatFromInt(canvas_w)) - m_left - m_right;
        const draw_height = @as(f64, @floatFromInt(canvas_h)) - m_top - m_bottom;
        x_scale = if (x_range > 0) draw_width / @as(f64, x_range) else draw_width;
        y_scale = if (y_range > 0) draw_height / @as(f64, y_range) else draw_height;

        origin_x = m_left - @as(f64, bounds.x[0]) * x_scale;
        origin_y = @as(f64, @floatFromInt(canvas_h)) - m_bottom + @as(f64, bounds.y[0]) * y_scale;
        const min_y = m_top;
        const max_y = @as(f64, @floatFromInt(canvas_h)) - m_bottom;

        const need_font = (@hasField(@TypeOf(parsed_data), "textOverlays") and parsed_data.textOverlays.len > 0) or legendNeedsFont(parsed_data);
        var font_loaded = false;
        defer if (font_loaded) context.deinitFont();
        if (need_font) {
            text_metrics.setContextFont(&context, active_font);
            font_loaded = true;
        }

        for (parsed_data.inputs.input, 0..) |_, row_idx| {
            const style = try resolveStyle(&context, parsed_data.styles, parsed_data.datum.mappings, row_idx, height, pixel_scale);
            context.setSourceToPixel(.{ .rgba = .{ .r = style.r, .g = style.g, .b = style.b, .a = style.a } });
            context.setLineWidth(style.width);
            context.setLineCapMode(style.cap_mode);
            context.setLineJoinMode(style.join_mode);

            if (isM2dStyle(parsed_data.styles, parsed_data.datum.mappings, row_idx)) {
                try drawMatrix2d(&context, io, &metrics, parsed_data.styles, parsed_data.datum.mappings, row_idx, input_data, origin_x, origin_y, x_scale, y_scale, min_y, max_y, pixel_scale, style, active_font);
                continue;
            }
            if (row_idx < coord_types.len) {
                var row_arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
                defer row_arena.deinit();
                if (try polygon2d.resolvePolygon2d(row_arena.allocator(), parsed_data.styles, parsed_data.datum.mappings, row_idx, input_data)) |pg| {
                    if (row_idx >= outputs.transformationPairs.len) return error.PolygonGeometryUnavailable;
                    const pair = outputs.transformationPairs[row_idx];
                    if (@hasField(@TypeOf(pair), "polygonSteps")) {
                        if (pair.polygonSteps) |steps| {
                            const stroke = polygon2d.Stroke{ .width = style.width, .r = style.r, .g = style.g, .b = style.b, .a = style.a };
                            for (steps) |step| {
                                try polygon2d.drawPolygon2d(&context, step.rings, origin_x, origin_y, x_scale, y_scale, min_y, max_y, CoordinateType.xy, stroke, pg.fill, pg.point, pixel_scale);
                            }
                            continue;
                        }
                    }
                    return error.PolygonGeometryUnavailable;
                }
                if (pt2d.resolvePointStyle(parsed_data.styles, parsed_data.datum.mappings, row_idx)) |ps| {
                    const marker_size: u16 = @intFromFloat(@as(f64, @floatFromInt(ps.size)) * pixel_scale);
                    var has_anchor_points = false;
                    if (row_idx < outputs.transformationPairs.len) {
                        for (outputs.transformationPairs[row_idx].operation.ops) |op| {
                            if (op == .anchor and op.anchor.point == .point) {
                                has_anchor_points = true;
                                break;
                            }
                        }
                    }
                    if (has_anchor_points) {
                        try pt2d.drawOutputPoints(&context, outputs.transformationPairs[row_idx].operation.ops, origin_x, origin_y, x_scale, y_scale, min_y, max_y, coord_types[row_idx], ps.shape, marker_size);
                    } else {
                        try pt2d.drawPoints(&context, input_data, row_idx, origin_x, origin_y, x_scale, y_scale, min_y, max_y, coord_types[row_idx], ps.shape, marker_size);
                    }
                    continue;
                }
            }

            const orientation = if (row_idx < coord_orientations.len) coord_orientations[row_idx] else .fixed;
            if (row_idx >= coord_types.len) continue;
            const ct = coord_types[row_idx];

            if (row_idx < outputs.transformationPairs.len) {
                const pair = outputs.transformationPairs[row_idx];
                const ops = pair.operation.ops;

                if (ops.len >= 2) {
                    if (orientation == .coord) {
                        try drawCoordPolylines(&context, ops, input_data, row_idx, origin_x, origin_y, x_scale, y_scale, min_y, max_y);
                    } else if (orientation == .origin) {
                        const vector_count = if (row_idx < input_data.input.len) countVectors(input_data.input[row_idx]) else 0;
                        if (isBeginEndPairs(ops, input_data, row_idx)) {
                            try drawFixedPairs(&context, ops, origin_x, origin_y, x_scale, y_scale, min_y, max_y);
                        } else if (vector_count > 0 and ops.len % (vector_count + 1) == 0) {
                            try drawCoordPolylines(&context, ops, input_data, row_idx, origin_x, origin_y, x_scale, y_scale, min_y, max_y);
                        } else {
                            const start_op = ops[ops.len - 2];
                            if (start_op == .anchor and start_op.anchor.point == .point) {
                                try drawPolylineFromAnchor(&context, @as(f64, start_op.anchor.point.point.x), @as(f64, start_op.anchor.point.point.y), input_data, row_idx, origin_x, origin_y, x_scale, y_scale, min_y, max_y, ct);
                            }
                        }
                    } else {
                        const vector_count = if (row_idx < input_data.input.len) countVectors(input_data.input[row_idx]) else 0;
                        if (vector_count > 0 and ops.len % (vector_count + 1) == 0) {
                            try drawCoordPolylines(&context, ops, input_data, row_idx, origin_x, origin_y, x_scale, y_scale, min_y, max_y);
                        } else {
                            try drawFixedPairs(&context, ops, origin_x, origin_y, x_scale, y_scale, min_y, max_y);
                        }
                    }
                }
                if (ops.len == 1) {
                    const start_op = ops[0];
                    if (start_op == .anchor and start_op.anchor.point == .point) {
                        try drawPolylineFromAnchor(&context, @as(f64, start_op.anchor.point.point.x), @as(f64, start_op.anchor.point.point.y), input_data, row_idx, origin_x, origin_y, x_scale, y_scale, min_y, max_y, ct);
                    }
                }
            }
        }

        if (legend_plan) |plan| {
            try drawLegend(&context, parsed_data, plan, bounds, origin_x, origin_y, x_scale, y_scale, height, pixel_scale);
            context.setDashes(&.{});
            context.setDashOffset(0);
        }

        // Draw text overlays
        if (@hasField(@TypeOf(parsed_data), "textOverlays") and parsed_data.textOverlays.len > 0) {
            for (parsed_data.textOverlays) |txt| {
                const plot_x = origin_x + @as(f64, txt.x) * x_scale;
                const plot_y = origin_y - @as(f64, txt.y) * y_scale;

                const rgb = colorNameToRGB(txt.color);
                const alpha: u16 = @intCast(@as(u16, txt.opacity) * 255 / 100);
                const r: u8 = @intCast(@as(u16, rgb.r) * alpha / 255);
                const g: u8 = @intCast(@as(u16, rgb.g) * alpha / 255);
                const b: u8 = @intCast(@as(u16, rgb.b) * alpha / 255);
                const a: u8 = @intCast(alpha);
                context.setSourceToPixel(.{ .rgba = .{ .r = r, .g = g, .b = b, .a = a } });
                context.setFontSize(@as(f64, @floatFromInt(txt.size)) * pixel_scale);

                drawTextOverlay(&context, txt, plot_x, plot_y, text_line_height(txt.size) * pixel_scale);
            }
        }

        // Draw axis overlays
        if (@hasField(@TypeOf(parsed_data), "axisOverlays") and parsed_data.axisOverlays.len > 0) {
            try drawAxisOverlays(&context, io, &metrics, parsed_data.axisOverlays, origin_x, origin_y, x_scale, y_scale, min_y, max_y, pixel_scale);
        }
    }

    if (output_path) |filename| {
        try z2d.png_exporter.writeToPNGFile(io, surface, filename, .{});
    }

    const pixels = switch (surface) {
        .image_surface_rgba => |s| s.buf,
        else => unreachable,
    };
    const duped = try std.heap.page_allocator.dupe(z2d.pixel.RGBA, pixels);

    return .{
        .pixels = duped,
        .width = canvas_w,
        .height = canvas_h,
        .allocator = std.heap.page_allocator,
    };
}

test "colorNameToRGB" {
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

    try testing.expectEqual(@as(u8, 0), (colorNameToRGB(@as(TestColor, .black))).r);
    try testing.expectEqual(@as(u8, 0), (colorNameToRGB(@as(TestColor, .black))).g);
    try testing.expectEqual(@as(u8, 0), (colorNameToRGB(@as(TestColor, .black))).b);

    try testing.expectEqual(@as(u8, 255), (colorNameToRGB(@as(TestColor, .white))).r);
    try testing.expectEqual(@as(u8, 255), (colorNameToRGB(@as(TestColor, .white))).g);
    try testing.expectEqual(@as(u8, 255), (colorNameToRGB(@as(TestColor, .white))).b);

    try testing.expectEqual(@as(u8, 255), (colorNameToRGB(@as(TestColor, .red))).r);
    try testing.expectEqual(@as(u8, 0), (colorNameToRGB(@as(TestColor, .red))).g);
    try testing.expectEqual(@as(u8, 0), (colorNameToRGB(@as(TestColor, .red))).b);

    try testing.expectEqual(@as(u8, 0), (colorNameToRGB(@as(TestColor, .green))).r);
    try testing.expectEqual(@as(u8, 128), (colorNameToRGB(@as(TestColor, .green))).g);
    try testing.expectEqual(@as(u8, 0), (colorNameToRGB(@as(TestColor, .green))).b);

    try testing.expectEqual(@as(u8, 0), (colorNameToRGB(@as(TestColor, .blue))).r);
    try testing.expectEqual(@as(u8, 0), (colorNameToRGB(@as(TestColor, .blue))).g);
    try testing.expectEqual(@as(u8, 255), (colorNameToRGB(@as(TestColor, .blue))).b);

    try testing.expectEqual(@as(u8, 240), (colorNameToRGB(@as(TestColor, .aliceblue))).r);
    try testing.expectEqual(@as(u8, 248), (colorNameToRGB(@as(TestColor, .aliceblue))).g);
    try testing.expectEqual(@as(u8, 255), (colorNameToRGB(@as(TestColor, .aliceblue))).b);

    try testing.expectEqual(@as(u8, 255), (colorNameToRGB(@as(TestColor, .coral))).r);
    try testing.expectEqual(@as(u8, 127), (colorNameToRGB(@as(TestColor, .coral))).g);
    try testing.expectEqual(@as(u8, 80), (colorNameToRGB(@as(TestColor, .coral))).b);
}

test "legendUsesMiddleLabels counts distinct matrix values per bucket" {
    try testing.expect(try legendUsesMiddleLabels(testing.allocator, &[_]f32{ 0, 1, 2 }, 0, 2, 3));
    try testing.expect(try legendUsesMiddleLabels(testing.allocator, &[_]f32{ 2, 0, 1, 2, 1 }, 0, 2, 3));
    // More than one distinct value falls into a bucket -> boundary mode.
    try testing.expect(!try legendUsesMiddleLabels(testing.allocator, &[_]f32{ 0, 1, 2, 3, 4, 5 }, 0, 5, 2));
    try testing.expect(!try legendUsesMiddleLabels(testing.allocator, &[_]f32{ 0, 1, 2, 3 }, 0, 3, 3));
    try testing.expect(try legendUsesMiddleLabels(testing.allocator, &[_]f32{ 0, 1, 2, 3 }, 0, 3, 4));
    // A constant field has a single distinct value -> middle mode.
    try testing.expect(try legendUsesMiddleLabels(testing.allocator, &[_]f32{ 5, 5, 5 }, 5, 5, 3));
}

test "formatLegendValue formats integers and trimmed decimals" {
    const a = testing.allocator;
    const cases = [_]struct { v: f64, expected: []const u8 }{
        .{ .v = 0, .expected = "0" },
        .{ .v = 15, .expected = "15" },
        .{ .v = -3, .expected = "-3" },
        .{ .v = 2.5, .expected = "2.5" },
        .{ .v = 10.0 / 3.0, .expected = "3.3333" },
        .{ .v = -0.00001, .expected = "0" },
    };
    for (cases) |c| {
        const s = try formatLegendValue(a, c.v);
        defer a.free(s);
        try testing.expectEqualStrings(c.expected, s);
    }
}

test {
    _ = @import("contour.zig");
}
