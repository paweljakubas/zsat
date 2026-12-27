const mecha = @import("mecha");
const common = @import("common.zig");
const std = @import("std");
const testing = std.testing;

////Types
const sign = mecha.oneOf(.{
    mecha.utf8.char('+'),
    mecha.utf8.char('-'),
});

const exponent = mecha.combine(.{
    mecha.oneOf(.{ mecha.utf8.char('E'), mecha.utf8.char('e') }),
    sign,
    common.digits,
});

const scientific = mecha.combine(.{
    mecha.utf8.char('-').opt(),
    common.integer,
    mecha.combine(.{
        mecha.utf8.char('.'),
        common.digits,
    }).opt(),
    exponent,
});

const floatFromScientific = scientific.asStr().convert(mecha.toFloat(f32));

test "floatFromScientific" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const fa = arena.allocator();

    const r1 = try floatFromScientific.parse(fa, "2e+1");
    try testing.expectEqual(20.0, r1.value.ok);

    const r2 = try floatFromScientific.parse(fa, "9.87E+02");
    try testing.expectEqual(987.0, r2.value.ok);

    const r3 = try floatFromScientific.parse(fa, "4.321768e+003");
    try testing.expectEqual(4321.768, r3.value.ok);

    const r4 = try floatFromScientific.parse(fa, "-5.3e+004");
    try testing.expectEqual(-53000.0, r4.value.ok);

    const r5 = try floatFromScientific.parse(fa, "2e-1");
    try testing.expectEqual(0.2, r5.value.ok);

    const r6 = try floatFromScientific.parse(fa, "7.51E-09");
    try testing.expectEqual(0.00000000751, r6.value.ok);
}

pub const floatParser = mecha.oneOf(.{
    floatFromScientific,
    common.floatFromDecimal,
});

test "floatParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const fa = arena.allocator();

    const r1 = try floatParser.parse(fa, "2e+1");
    try testing.expectEqual(20.0, r1.value.ok);

    const r2 = try floatParser.parse(fa, "9.87E+02");
    try testing.expectEqual(987.0, r2.value.ok);

    const r3 = try floatParser.parse(fa, "4.321768e+003");
    try testing.expectEqual(4321.768, r3.value.ok);

    const r4 = try floatParser.parse(fa, "-5.3e+004");
    try testing.expectEqual(-53000.0, r4.value.ok);

    const r5 = try floatParser.parse(fa, "2e-1");
    try testing.expectEqual(0.2, r5.value.ok);

    const r6 = try floatParser.parse(fa, "7.51E-09");
    try testing.expectEqual(0.00000000751, r6.value.ok);

    const r7 = try floatParser.parse(fa, "1.11");
    try testing.expectEqual(1.11, r7.value.ok);

    const r8 = try floatParser.parse(fa, "-10.01");
    try testing.expectEqual(-10.01, r8.value.ok);

    const r9 = try floatParser.parse(fa, "1");
    try testing.expectEqual(1.0, r9.value.ok);

    const r10 = try floatParser.parse(fa, "-10");
    try testing.expectEqual(-10.0, r10.value.ok);
}

pub const Point = struct {
    x: f32,
    y: f32,
};

const pointParserRaw = mecha.combine(.{ common.skipOpenBracket, floatParser, common.skipComma, floatParser, common.skipCloseBracket });
const pointParserRawP = @TypeOf(pointParserRaw);
fn toPointParser(_: std.mem.Allocator, res: pointParserRawP.T) mecha.ConvertError!Point {
    return Point{ .x = res[0], .y = res[1] };
}
pub const pointParser = pointParserRaw.convert(toPointParser);

test "pointParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const fa = arena.allocator();

    const r1 = try pointParser.parse(fa, "(2,1.1)");
    const p1 = Point{ .x = 2.0, .y = 1.1 };
    try testing.expectEqual(p1, r1.value.ok);

    const r2 = try pointParser.parse(fa, " (2,-1.1) ");
    const p2 = Point{ .x = 2.0, .y = -1.1 };
    try testing.expectEqual(p2, r2.value.ok);

    const r3 = try pointParser.parse(fa, " (2e+003 , -1.1) ");
    const p3 = Point{ .x = 2000.0, .y = -1.1 };
    try testing.expectEqual(p3, r3.value.ok);
}

const pointsParser = mecha.combine(.{
    common.skipOpenBrace,
    pointParser.many(.{ .collect = true, .separator = common.skipComma }),
    common.skipCloseBrace,
});

test "pointsParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try pointsParser.parse(a, "{(2,1.1)}");
    const p1 = Point{ .x = 2.0, .y = 1.1 };
    try testing.expectEqualDeep(&[1]Point{p1}, r1.value.ok[0..1]);

    const r2 = try pointsParser.parse(a, "{(2,1.1), (-2, -1.1)}");
    const p2a = Point{ .x = 2.0, .y = 1.1 };
    const p2b = Point{ .x = -2.0, .y = -1.1 };
    try testing.expectEqualDeep(&[2]Point{ p2a, p2b }, r2.value.ok[0..2]);

    const r3 = try pointsParser.parse(a, "{(0,1.0), (0,-1.0), (1.0, 0)}");
    const p3a = Point{ .x = 0.0, .y = 1.0 };
    const p3b = Point{ .x = 0.0, .y = -1.0 };
    const p3c = Point{ .x = 1.0, .y = 0.0 };
    try testing.expectEqualDeep(&[3]Point{ p3a, p3b, p3c }, r3.value.ok[0..3]);
}

pub const Vector = struct {
    x: f32,
    y: f32,
};

/// Converts a polar vector (x=r, y=phi_degrees) to Cartesian (dx, dy).
/// This is used when CoordinateType is .polar in styles.
pub fn polarVectorToCartesian(v: Vector) Vector {
    const phi_rad = v.y * (pi / 180.0);
    return Vector{
        .x = v.x * @cos(phi_rad),
        .y = v.x * @sin(phi_rad),
    };
}

const vectorParserRaw = mecha.combine(.{ common.skipOpenSquare, floatParser, common.skipComma, floatParser, common.skipCloseSquare });
const vectorParserRawP = @TypeOf(vectorParserRaw);
fn toVectorParser(_: std.mem.Allocator, res: vectorParserRawP.T) mecha.ConvertError!Vector {
    return Vector{ .x = res[0], .y = res[1] };
}
const vectorParser = vectorParserRaw.convert(toVectorParser);

test "vectorParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const fa = arena.allocator();

    const r1 = try vectorParser.parse(fa, "[2,1.1]");
    const p1 = Vector{ .x = 2.0, .y = 1.1 };
    try testing.expectEqual(p1, r1.value.ok);

    const r2 = try vectorParser.parse(fa, " [2,-1.1] ");
    const p2 = Vector{ .x = 2.0, .y = -1.1 };
    try testing.expectEqual(p2, r2.value.ok);

    const r3 = try vectorParser.parse(fa, " [2e+003 , -1.1] ");
    const p3 = Vector{ .x = 2000.0, .y = -1.1 };
    try testing.expectEqual(p3, r3.value.ok);
}

test "polarVectorToCartesian" {
    // sqrt(2) @ 45° -> (1, 1)
    const v1 = polarVectorToCartesian(Vector{ .x = @sqrt(2.0), .y = 45.0 });
    try testing.expectApproxEqAbs(@as(f32, 1.0), v1.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 1.0), v1.y, 0.0001);

    // r=2 @ 90° -> (0, 2)
    const v2 = polarVectorToCartesian(Vector{ .x = 2.0, .y = 90.0 });
    try testing.expectApproxEqAbs(@as(f32, 0.0), v2.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 2.0), v2.y, 0.0001);

    // r=0 -> (0, 0)
    const v3 = polarVectorToCartesian(Vector{ .x = 0.0, .y = 45.0 });
    try testing.expectApproxEqAbs(@as(f32, 0.0), v3.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 0.0), v3.y, 0.0001);

    // r=1 @ 0° -> (1, 0)
    const v4 = polarVectorToCartesian(Vector{ .x = 1.0, .y = 0.0 });
    try testing.expectApproxEqAbs(@as(f32, 1.0), v4.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 0.0), v4.y, 0.0001);
}

pub const vectorsParser = mecha.combine(.{
    common.skipOpenSquare,
    vectorParser.many(.{ .collect = true, .separator = common.skipComma }),
    common.skipCloseSquare,
});

test "vectorsParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try vectorsParser.parse(a, "[[2,1.1]]");
    const p1 = Vector{ .x = 2.0, .y = 1.1 };
    try testing.expectEqualDeep(&[1]Vector{p1}, r1.value.ok[0..1]);
    const r2 = try vectorsParser.parse(a, "[[2,1.1], [-2, -1.1]]");
    const p2a = Vector{ .x = 2.0, .y = 1.1 };
    const p2b = Vector{ .x = -2.0, .y = -1.1 };
    try testing.expectEqualDeep(&[2]Vector{ p2a, p2b }, r2.value.ok[0..2]);

    const r3 = try vectorsParser.parse(a, "[[0,1.0], [0,-1.0], [1.0, 0]]");
    const p3a = Vector{ .x = 0.0, .y = 1.0 };
    const p3b = Vector{ .x = 0.0, .y = -1.0 };
    const p3c = Vector{ .x = 1.0, .y = 0.0 };
    try testing.expectEqualDeep(&[3]Vector{ p3a, p3b, p3c }, r3.value.ok[0..3]);
}

// A polygon ring is a run of point groups that flatten into one vertex list:
// `[{(0,0)},{(1,0)}]` and `[{(0,0),(1,0)}]` both mean the same two vertices.
const polygonRingParserRaw = mecha.combine(.{
    common.skipOpenSquare,
    pointsParser.many(.{ .collect = true, .min = 1, .separator = common.skipComma }),
    common.skipCloseSquare,
});
const polygonRingParserRawP = @TypeOf(polygonRingParserRaw);
fn toPolygonRing(arena: std.mem.Allocator, res: polygonRingParserRawP.T) mecha.ConvertError![]const Point {
    var ring = std.ArrayList(Point).empty;
    errdefer ring.deinit(arena);
    for (res) |group| {
        for (group) |p| try ring.append(arena, p);
    }
    return ring.toOwnedSlice(arena);
}
const polygonRingParser = polygonRingParserRaw.convert(toPolygonRing);

// One row of polygons: `[[ring],[ring]]`, sharing the row's style.
const polygonGroupParserRaw = mecha.combine(.{
    common.skipOpenSquare,
    polygonRingParser.many(.{ .collect = true, .min = 1, .separator = common.skipComma }),
    common.skipCloseSquare,
});
const polygonGroupParserRawP = @TypeOf(polygonGroupParserRaw);
fn toPolygonGroup(_: std.mem.Allocator, res: polygonGroupParserRawP.T) mecha.ConvertError![]const []const Point {
    return res;
}
const polygonGroupParser = polygonGroupParserRaw.convert(toPolygonGroup);

test "polygonGroupParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try polygonGroupParser.parse(a, "[[{(0,0)},{(1,0)},{(1,1)}]]");
    const ring1 = try a.dupe(Point, &[3]Point{ .{ .x = 0, .y = 0 }, .{ .x = 1, .y = 0 }, .{ .x = 1, .y = 1 } });
    const exp1 = [_][]const Point{ring1};
    try testing.expectEqualDeep(&exp1, r1.value.ok);

    // Points listed inside one brace flatten into the same ring.
    const r2 = try polygonGroupParser.parse(a, "[[{(0,0),(1,0),(1,1)}]]");
    try testing.expectEqualDeep(&exp1, r2.value.ok);

    // Two rings in one group share the row.
    const r3 = try polygonGroupParser.parse(a, "[[{(0,0)},{(1,0)}],[{(2,2)},{(3,2)}]]");
    const ring3a = try a.dupe(Point, &[2]Point{ .{ .x = 0, .y = 0 }, .{ .x = 1, .y = 0 } });
    const ring3b = try a.dupe(Point, &[2]Point{ .{ .x = 2, .y = 2 }, .{ .x = 3, .y = 2 } });
    const exp3 = [_][]const Point{ ring3a, ring3b };
    try testing.expectEqualDeep(&exp3, r3.value.ok);
}

pub const Matrix2d = struct {
    dim_row: u16,
    dim_col: u16,
    values: []const f32,
};

pub const InputElement = union(enum) {
    point: Point,
    vector: Vector,
    vectors: []const Vector,
    polygon: []const []const Point,
    matrix2d: Matrix2d,
};

pub const InputElementRow = struct {
    row: []const InputElement,
};

pub const Inputs = struct {
    input: []const InputElementRow,
};

const newlines = mecha.ascii.char('\n').many(.{ .collect = false, .min = 1 });
const rowSeparator = mecha.combine(.{ newlines.discard(), common.skipWhitespace });
const newlineParser = mecha.combine(.{ mecha.ascii.char('\n'), common.skipWhitespace });

const inputElementParser = mecha.oneOf(.{
    vectorParser.asStr().convert(struct {
        fn conv(_: std.mem.Allocator, str: []const u8) mecha.ConvertError!InputElement {
            const result = try vectorParser.parse(std.heap.page_allocator, str);
            return InputElement{ .vector = result.value.ok };
        }
    }.conv),
    pointParser.asStr().convert(struct {
        fn conv(_: std.mem.Allocator, str: []const u8) mecha.ConvertError!InputElement {
            const result = try pointParser.parse(std.heap.page_allocator, str);
            return InputElement{ .point = result.value.ok };
        }
    }.conv),
});

const inputElementRowParserRawVec = mecha.combine(.{
    common.skipOpenSquare,
    vectorParser.many(.{ .collect = true, .separator = common.skipComma }),
    common.skipCloseSquare,
}).asStr();

const inputElementRowParserRawPoint = mecha.combine(.{
    common.skipOpenBrace,
    pointParser.many(.{ .collect = true, .separator = common.skipComma }),
    common.skipCloseBrace,
}).asStr();

const inputElementRowParserRawPolygon = mecha.combine(.{
    common.skipOpenSquare,
    polygonRingParser.many(.{ .collect = true, .min = 1, .separator = common.skipComma }),
    common.skipCloseSquare,
}).asStr();

const elementGroupParser = mecha.oneOf(.{
    inputElementRowParserRawVec,
    inputElementRowParserRawPoint,
    inputElementRowParserRawPolygon,
});

const inputElementRowParserRaw = mecha.combine(.{
    elementGroupParser,
    mecha.combine(.{ common.skipComma, elementGroupParser }).many(.{ .collect = true }),
});

const inputElementRowParserRawP = @TypeOf(inputElementRowParserRaw);
fn toInputElementRow(arena: std.mem.Allocator, res: inputElementRowParserRawP.T) mecha.ConvertError!InputElementRow {
    const firstGroup = res[0];
    const moreGroups = res[1];

    var elements = std.ArrayList(InputElement).empty;
    errdefer elements.deinit(arena);

    try processGroup(arena, &elements, firstGroup);
    for (moreGroups) |pair| {
        try processGroup(arena, &elements, pair);
    }

    return InputElementRow{ .row = try elements.toOwnedSlice(arena) };
}

fn processGroup(arena: std.mem.Allocator, elements: *std.ArrayList(InputElement), group: []const u8) !void {
    if (group.len >= 2 and group[1] == '[') {
        // A polygon row wraps rings: `[[{...}],[{...}]]`. A vector row is
        // `[[1,1],...]`; try the polygon parser first and fall back to vectors.
        const polygon_result = try polygonGroupParser.parse(arena, group);
        if (polygon_result.value == .ok) {
            try elements.append(arena, InputElement{ .polygon = polygon_result.value.ok });
            return;
        }
        const result = try vectorsParser.parse(std.heap.page_allocator, group);
        const vs = result.value.ok;
        if (vs.len == 1) {
            try elements.append(arena, InputElement{ .vector = vs[0] });
        } else {
            const copy = try arena.dupe(Vector, vs);
            try elements.append(arena, InputElement{ .vectors = copy });
        }
    } else if (group.len >= 2 and group[1] == '(') {
        const result = try pointsParser.parse(std.heap.page_allocator, group);
        for (result.value.ok) |p| {
            try elements.append(arena, InputElement{ .point = p });
        }
    }
}

const inputElementRowParser = inputElementRowParserRaw.convert(toInputElementRow);

const newlineWithRow = mecha.combine(.{
    newlineParser,
    inputElementRowParser,
});

const inputsParserRaw = mecha.combine(.{
    common.skipWhitespace,
    inputElementRowParser,
    newlineWithRow.many(.{ .collect = true }),
    common.skipWhitespace,
});

const inputsParserRawP = @TypeOf(inputsParserRaw);
fn toInputs(alloc: std.mem.Allocator, res: inputsParserRawP.T) mecha.ConvertError!Inputs {
    const firstRow = res[0];
    const moreRows = res[1];

    const totalRows = 1 + moreRows.len;
    var rows = try alloc.alloc(InputElementRow, totalRows);
    rows[0] = firstRow;
    for (moreRows, 0..) |pair, i| {
        rows[i + 1] = pair[1];
    }
    return Inputs{ .input = rows };
}

pub const inputsParser = inputsParserRaw.convert(toInputs);

const matrixDimensionParser = mecha.combine(.{
    common.skipAnyWhitespace,
    common.integer.asStr().convert(mecha.toInt(u16, 10)),
});

const matrixSeparatorParser = mecha.combine(.{
    common.skipAnyWhitespace,
    mecha.ascii.char('$').discard(),
    common.skipAnyWhitespace,
});

const matrix2dRawParser = mecha.combine(.{
    matrixDimensionParser,
    matrixDimensionParser,
    matrixSeparatorParser,
    floatParser.many(.{ .collect = true, .min = 1, .separator = common.skipAnyWhitespace }),
    common.skipAnyWhitespace,
});

const matrix2dRawParserP = @TypeOf(matrix2dRawParser);
fn toMatrix2d(_: std.mem.Allocator, res: matrix2dRawParserP.T) mecha.ConvertError!Matrix2d {
    const dim_row = res[0];
    const dim_col = res[1];
    const values = res[2];
    if (dim_row == 0 or dim_col == 0) return error.ConversionFailed;
    if (values.len != @as(usize, dim_row) * @as(usize, dim_col)) return error.ConversionFailed;
    return Matrix2d{ .dim_row = dim_row, .dim_col = dim_col, .values = values };
}

pub const matrix2dParser = matrix2dRawParser.convert(toMatrix2d);

pub const matrix2dInputsParser = matrix2dParser.convert(struct {
    fn conv(alloc: std.mem.Allocator, matrix: Matrix2d) mecha.ConvertError!Inputs {
        const elements = try alloc.dupe(InputElement, &[1]InputElement{.{ .matrix2d = matrix }});
        const rows = try alloc.dupe(InputElementRow, &[1]InputElementRow{.{ .row = elements }});
        return Inputs{ .input = rows };
    }
}.conv);

test "matrix2dParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try matrix2dParser.parse(a, "2 3 $ 1 2 3 4 5 6");
    try testing.expectEqual(@as(u16, 2), r1.value.ok.dim_row);
    try testing.expectEqual(@as(u16, 3), r1.value.ok.dim_col);
    const expected1 = [_]f32{ 1, 2, 3, 4, 5, 6 };
    try testing.expectEqualSlices(f32, &expected1, r1.value.ok.values);

    const r2 = try matrix2dParser.parse(a, "  2\t2\n$\n -1 2.5\n 3 -4  ");
    try testing.expectEqual(@as(u16, 2), r2.value.ok.dim_row);
    try testing.expectEqual(@as(u16, 2), r2.value.ok.dim_col);
    const expected2 = [_]f32{ -1, 2.5, 3, -4 };
    try testing.expectEqualSlices(f32, &expected2, r2.value.ok.values);

    const bad_count = try matrix2dParser.parse(a, "2 2 $ 1 2 3");
    try testing.expect(bad_count.value == .err);

    const zero_dim = try matrix2dParser.parse(a, "0 2 $ 1 2");
    try testing.expect(zero_dim.value == .err);

    const missing_separator = try matrix2dParser.parse(a, "2 2 1 2 3 4");
    try testing.expect(missing_separator.value == .err);
    // Matrix grammar validates dimensions and exact element count.
}

test "matrix2dInputsParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r = try matrix2dInputsParser.parse(a, "1 3 $ 0 5 10");
    try testing.expectEqual(@as(usize, 1), r.value.ok.input.len);
    try testing.expectEqual(@as(usize, 1), r.value.ok.input[0].row.len);
    switch (r.value.ok.input[0].row[0]) {
        .matrix2d => |m| {
            try testing.expectEqual(@as(u16, 1), m.dim_row);
            try testing.expectEqual(@as(u16, 3), m.dim_col);
            const expected = [_]f32{ 0, 5, 10 };
            try testing.expectEqualSlices(f32, &expected, m.values);
        },
        else => return error.TestUnexpectedResult,
    }
    // One matrix becomes one input row.
}

test "inputsParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try inputsParser.parse(a, "[[2,1.1]]");
    const p1 = InputElement{ .vector = Vector{ .x = 2.0, .y = 1.1 } };
    const row1 = InputElementRow{ .row = &[1]InputElement{p1} };
    const in1 = Inputs{ .input = &[1]InputElementRow{row1} };
    try testing.expectEqualDeep(in1, r1.value.ok);

    const r2 = try inputsParser.parse(a, "[[2,1.1], [-2, -1.1]]");
    const vs2 = try a.dupe(Vector, &[2]Vector{ Vector{ .x = 2.0, .y = 1.1 }, Vector{ .x = -2.0, .y = -1.1 } });
    const row2 = InputElementRow{ .row = &[1]InputElement{InputElement{ .vectors = vs2 }} };
    const in2 = Inputs{ .input = &[1]InputElementRow{row2} };
    try testing.expectEqualDeep(in2, r2.value.ok);

    const r3 = try inputsParser.parse(a, "[[0,1.0], [0,-1.0], [1.0, 0]]");
    const vs3 = try a.dupe(Vector, &[3]Vector{ Vector{ .x = 0.0, .y = 1.0 }, Vector{ .x = 0.0, .y = -1.0 }, Vector{ .x = 1.0, .y = 0.0 } });
    const row3 = InputElementRow{ .row = &[1]InputElement{InputElement{ .vectors = vs3 }} };
    const in3 = Inputs{ .input = &[1]InputElementRow{row3} };
    try testing.expectEqualDeep(in3, r3.value.ok);

    const r4 = try inputsParser.parse(a, "[[0,1.0], [0,-1.0]] \n [[1.0, 0]]");
    const vs4 = try a.dupe(Vector, &[2]Vector{ Vector{ .x = 0.0, .y = 1.0 }, Vector{ .x = 0.0, .y = -1.0 } });
    const p4c = InputElement{ .vector = Vector{ .x = 1.0, .y = 0.0 } };
    const row4a = InputElementRow{ .row = &[1]InputElement{InputElement{ .vectors = vs4 }} };
    const row4b = InputElementRow{ .row = &[1]InputElement{p4c} };
    const in4 = Inputs{ .input = &[2]InputElementRow{ row4a, row4b } };
    try testing.expectEqualDeep(in4, r4.value.ok);

    const r5 = try inputsParser.parse(a, "{(2,1.1), (-2, -1.1)}");
    const p5a = InputElement{ .point = Point{ .x = 2.0, .y = 1.1 } };
    const p5b = InputElement{ .point = Point{ .x = -2.0, .y = -1.1 } };
    const row5 = InputElementRow{ .row = &[2]InputElement{ p5a, p5b } };
    const in5 = Inputs{ .input = &[1]InputElementRow{row5} };
    try testing.expectEqualDeep(in5, r5.value.ok);

    const r6 = try inputsParser.parse(a, "[[0,1.0], [0,-1.0]] \n [[1.0, 0]]\n {(2,1.1), (-2, -1.1)}");
    const vs6 = try a.dupe(Vector, &[2]Vector{ Vector{ .x = 0.0, .y = 1.0 }, Vector{ .x = 0.0, .y = -1.0 } });
    const p6c = InputElement{ .vector = Vector{ .x = 1.0, .y = 0.0 } };
    const p6d = InputElement{ .point = Point{ .x = 2.0, .y = 1.1 } };
    const p6e = InputElement{ .point = Point{ .x = -2.0, .y = -1.1 } };
    const row6a = InputElementRow{ .row = &[1]InputElement{InputElement{ .vectors = vs6 }} };
    const row6b = InputElementRow{ .row = &[1]InputElement{p6c} };
    const row6c = InputElementRow{ .row = &[2]InputElement{ p6d, p6e } };
    const in6 = Inputs{ .input = &[3]InputElementRow{ row6a, row6b, row6c } };
    try testing.expectEqualDeep(in6, r6.value.ok);

    const r7 = try inputsParser.parse(a, "[[1,1]],[[-1,0]]");
    const p7a = InputElement{ .vector = Vector{ .x = 1.0, .y = 1.0 } };
    const p7b = InputElement{ .vector = Vector{ .x = -1.0, .y = 0.0 } };
    const row7 = InputElementRow{ .row = &[2]InputElement{ p7a, p7b } };
    const in7 = Inputs{ .input = &[1]InputElementRow{row7} };
    try testing.expectEqualDeep(in7, r7.value.ok);

    // One polygon ring shaped like a triangle.
    const r8 = try inputsParser.parse(a, "[[{(0,0)},{(1,0)},{(1,1)}]]");
    const ring8 = try a.dupe(Point, &[3]Point{ .{ .x = 0, .y = 0 }, .{ .x = 1, .y = 0 }, .{ .x = 1, .y = 1 } });
    const rings8 = try a.dupe([]const Point, &[1][]const Point{ring8});
    const poly8 = InputElement{ .polygon = rings8 };
    const row8 = InputElementRow{ .row = &[1]InputElement{poly8} };
    const in8 = Inputs{ .input = &[1]InputElementRow{row8} };
    try testing.expectEqualDeep(in8, r8.value.ok);

    // Two rings in one row share the style.
    const r9 = try inputsParser.parse(a, "[[{(0,0)},{(1,0)}],[{(2,2)},{(3,2)}]]");
    const ring9a = try a.dupe(Point, &[2]Point{ .{ .x = 0, .y = 0 }, .{ .x = 1, .y = 0 } });
    const ring9b = try a.dupe(Point, &[2]Point{ .{ .x = 2, .y = 2 }, .{ .x = 3, .y = 2 } });
    const rings9 = try a.dupe([]const Point, &[2][]const Point{ ring9a, ring9b });
    const poly9 = InputElement{ .polygon = rings9 };
    const row9 = InputElementRow{ .row = &[1]InputElement{poly9} };
    const in9 = Inputs{ .input = &[1]InputElementRow{row9} };
    try testing.expectEqualDeep(in9, r9.value.ok);

    // A polygon row is rejected when its brackets are unbalanced.
    const bad = try inputsParser.parse(a, "[[{(0,0)}]");
    try testing.expect(bad.value == .err);
}

pub const Angle = union(enum) {
    degrees: f32,
    radians: f32,
};

pub const pi: f32 = 3.14159265359;

const angleParserPiSuffix = mecha.combine(.{
    mecha.utf8.char('p'),
});

const angleParserPiSuffixP = @TypeOf(angleParserPiSuffix);
fn parsePiSuffix(_: std.mem.Allocator, _: angleParserPiSuffixP.T) mecha.ConvertError!f32 {
    return pi;
}

const angleParserWithRatio = mecha.combine(.{
    common.integerWithSign,
    mecha.utf8.char('r'),
    common.integerWithSign,
    mecha.utf8.char('p'),
}).asStr();

const angleParserWithRatioP = @TypeOf(angleParserWithRatio);
fn parseWithRatio(_: std.mem.Allocator, res: angleParserWithRatioP.T) mecha.ConvertError!f32 {
    const slash_index = std.mem.indexOfScalar(u8, res, 'r').?;
    const p_index = std.mem.indexOfScalar(u8, res, 'p').?;
    const numerator = std.fmt.parseInt(i32, res[0..slash_index], 10) catch return error.ConversionFailed;
    const denominator = std.fmt.parseInt(i32, res[slash_index + 1 .. p_index], 10) catch return error.ConversionFailed;
    const num_f: f32 = @floatFromInt(numerator);
    const den_f: f32 = @floatFromInt(denominator);
    return (num_f / den_f) * pi;
}

const angleParserWithInt = mecha.combine(.{
    common.integerWithSign,
    mecha.utf8.char('p'),
}).asStr();

const angleParserWithIntP = @TypeOf(angleParserWithInt);
fn parseWithInt(_: std.mem.Allocator, res: angleParserWithIntP.T) mecha.ConvertError!f32 {
    const p_index = std.mem.indexOfScalar(u8, res, 'p').?;
    const multiplier = std.fmt.parseInt(i32, res[0..p_index], 10) catch return error.ConversionFailed;
    const mult_f: f32 = @floatFromInt(multiplier);
    return mult_f * pi;
}

const angleParserRadians = mecha.oneOf(.{
    angleParserWithRatio.convert(parseWithRatio),
    angleParserWithInt.convert(parseWithInt),
    angleParserPiSuffix.convert(parsePiSuffix),
});

const angleParserRadiansP = @TypeOf(angleParserRadians);
fn parseRadians(_: std.mem.Allocator, res: angleParserRadiansP.T) mecha.ConvertError!Angle {
    return Angle{ .radians = res };
}

const angleParserDegrees = floatParser;

const angleParserDegreesP = @TypeOf(angleParserDegrees);
fn parseDegrees(_: std.mem.Allocator, res: angleParserDegreesP.T) mecha.ConvertError!Angle {
    return Angle{ .degrees = res };
}

pub const angleParser = mecha.oneOf(.{
    angleParserRadians.convert(parseRadians),
    angleParserDegrees.convert(parseDegrees),
});

test "angleParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try angleParser.parse(a, "90");
    const a1 = Angle{ .degrees = 90.0 };
    try testing.expectEqualDeep(a1, r1.value.ok);

    const r2 = try angleParser.parse(a, "90.0");
    const a2 = Angle{ .degrees = 90.0 };
    try testing.expectEqualDeep(a2, r2.value.ok);

    const r3 = try angleParser.parse(a, "-90");
    const a3 = Angle{ .degrees = -90.0 };
    try testing.expectEqualDeep(a3, r3.value.ok);

    const r4 = try angleParser.parse(a, "p");
    const a4 = Angle{ .radians = pi };
    try testing.expectEqualDeep(a4, r4.value.ok);

    const r5 = try angleParser.parse(a, "1r4p");
    const a5 = Angle{ .radians = 0.25 * pi };
    try testing.expectEqualDeep(a5, r5.value.ok);

    const r6 = try angleParser.parse(a, "5r12p");
    const a6 = Angle{ .radians = 5.0 * pi / 12.0 };
    try testing.expectApproxEqAbs(a6.radians, r6.value.ok.radians, 0.0001);

    const r7 = try angleParser.parse(a, "4p");
    const a7 = Angle{ .radians = 4 * pi };
    try testing.expectEqualDeep(a7, r7.value.ok);

    // Negative radian notations
    const r8 = try angleParser.parse(a, "-1r4p");
    const a8 = Angle{ .radians = -0.25 * pi };
    try testing.expectEqualDeep(a8, r8.value.ok);

    const r9 = try angleParser.parse(a, "-1r6p");
    const a9 = Angle{ .radians = -pi / 6.0 };
    try testing.expectApproxEqAbs(a9.radians, r9.value.ok.radians, 0.0001);

    const r10 = try angleParser.parse(a, "-4p");
    const a10 = Angle{ .radians = -4 * pi };
    try testing.expectEqualDeep(a10, r10.value.ok);
}

//ay=bx+c
pub const Line = struct {
    a: f32,
    b: f32,
    c: f32,
};

fn toYLineType(_: std.mem.Allocator, res: anytype) !Line {
    if (res.len == 4) {
        const coeff_sign: f32 = if (res[2] == '-') -1.0 else 1.0;
        return Line{ .a = 1.0, .b = res[1], .c = coeff_sign * res[3] };
    } else {
        return Line{ .a = 1.0, .b = 0.0, .c = res[1] };
    }
}

fn toXLineType(_: std.mem.Allocator, res: anytype) !Line {
    return Line{ .a = 0.0, .b = 1.0, .c = -res[1] };
}

const xLineParserRaw = mecha.combine(.{
    mecha.utf8.char('x'),
    common.skipWhitespace,
    mecha.utf8.char('=').discard(),
    common.skipWhitespace,
    floatParser,
});

const xLineParserVal = xLineParserRaw.convert(toXLineType);

const yLineWithXParser = mecha.combine(.{
    mecha.utf8.char('y'),
    common.skipWhitespace,
    mecha.utf8.char('=').discard(),
    common.skipWhitespace,
    floatParser,
    mecha.utf8.char('*').opt().discard(),
    mecha.utf8.char('x').discard(),
    common.skipWhitespace,
    mecha.oneOf(.{ mecha.utf8.char('+'), mecha.utf8.char('-') }),
    common.skipWhitespace,
    floatParser,
});

const yLineWithX = yLineWithXParser.convert(toYLineType);

const yLineWithXNoConstParser = mecha.combine(.{
    mecha.utf8.char('y'),
    common.skipWhitespace,
    mecha.utf8.char('=').discard(),
    common.skipWhitespace,
    floatParser,
    mecha.utf8.char('*').opt().discard(),
    mecha.utf8.char('x').discard(),
    common.skipWhitespace,
}).convert(struct {
    fn conv(_: std.mem.Allocator, res: anytype) mecha.ConvertError!Line {
        return Line{ .a = 1.0, .b = res[1], .c = 0.0 };
    }
}.conv);

const yLineWithoutXParser = mecha.combine(.{
    mecha.utf8.char('y'),
    common.skipWhitespace,
    mecha.utf8.char('=').discard(),
    common.skipWhitespace,
    floatParser,
});

const yLineWithoutX = yLineWithoutXParser.convert(toYLineType);

const yLineXOnlyParser = mecha.combine(.{
    mecha.utf8.char('y'),
    common.skipWhitespace,
    mecha.utf8.char('=').discard(),
    common.skipWhitespace,
    mecha.utf8.char('x').discard(),
    common.skipWhitespace,
}).convert(struct {
    fn conv(_: std.mem.Allocator, _: anytype) mecha.ConvertError!Line {
        return Line{ .a = 1.0, .b = 1.0, .c = 0.0 };
    }
}.conv);

const yLineParser = mecha.oneOf(.{ yLineWithX, yLineWithXNoConstParser, yLineWithoutX, yLineXOnlyParser });

pub const lineParser = mecha.oneOf(.{ xLineParserVal, yLineParser });

test "lineParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try lineParser.parse(a, "y=2x+1");
    const l1 = Line{ .a = 1.0, .b = 2.0, .c = 1.0 };
    try testing.expectEqualDeep(l1, r1.value.ok);

    const r2 = try lineParser.parse(a, "y=0.2x+100");
    const l2 = Line{ .a = 1.0, .b = 0.2, .c = 100.0 };
    try testing.expectEqualDeep(l2, r2.value.ok);

    const r3 = try lineParser.parse(a, "y=-0.2x + 100");
    const l3 = Line{ .a = 1.0, .b = -0.2, .c = 100.0 };
    try testing.expectEqualDeep(l3, r3.value.ok);

    const r4 = try lineParser.parse(a, "y=100.1");
    const l4 = Line{ .a = 1.0, .b = 0.0, .c = 100.1 };
    try testing.expectEqualDeep(l4, r4.value.ok);

    const r5 = try lineParser.parse(a, "x=100.1");
    const l5 = Line{ .a = 0.0, .b = 1.0, .c = -100.1 };
    try testing.expectEqualDeep(l5, r5.value.ok);

    const r6 = try lineParser.parse(a, "y = 0");
    const l6 = Line{ .a = 1.0, .b = 0.0, .c = 0.0 };
    try testing.expectEqualDeep(l6, r6.value.ok);

    const r7 = try lineParser.parse(a, "x =0");
    const l7 = Line{ .a = 0.0, .b = 1.0, .c = 0.0 };
    try testing.expectEqualDeep(l7, r7.value.ok);

    const r8 = try lineParser.parse(a, "y=x");
    const l8 = Line{ .a = 1.0, .b = 1.0, .c = 0.0 };
    try testing.expectEqualDeep(l8, r8.value.ok);

    // With explicit multiplication sign
    const r9 = try lineParser.parse(a, "y=0.3*x+1");
    const l9 = Line{ .a = 1.0, .b = 0.3, .c = 1.0 };
    try testing.expectEqualDeep(l9, r9.value.ok);

    const r10 = try lineParser.parse(a, "y=2*x-5");
    const l10 = Line{ .a = 1.0, .b = 2.0, .c = -5.0 };
    try testing.expectEqualDeep(l10, r10.value.ok);
}
