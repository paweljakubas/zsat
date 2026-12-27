const std = @import("std");
const testing = std.testing;

const mecha = @import("mecha");

const common = @import("common.zig");
const inputs = @import("inputs.zig");
const Styles = @import("styles.zig");
const Text = @import("text.zig");
const Axis = @import("axis.zig");
const geometry = @import("../transform/geometry.zig");

const CoordinateOrientation = Styles.CoordinateOrientation;
const CoordinateType = Styles.CoordinateType;
const PlotSteps = Styles.PlotSteps;

const Line = struct {
    a: f32,
    b: f32,
    c: f32,

    fn fromTwoPoints(x1: f32, y1: f32, x2: f32, y2: f32) Line {
        const a = y1 - y2;
        const b = x2 - x1;
        var c = -a * x1 - b * y1;
        if (@abs(c) < 1e-10) c = 0;
        return Line{ .a = a, .b = b, .c = c };
    }

    fn parallelDistance(d: f32, other: *const Line) Line {
        const denom = @sqrt(other.a * other.a + other.b * other.b);
        const offset = d * denom;
        return Line{ .a = other.a, .b = other.b, .c = other.c - offset };
    }

    fn intersection(l1: *const Line, l2: *const Line) inputs.Point {
        const det = l1.a * l2.b - l2.a * l1.b;
        if (@abs(det) < 1e-10) {
            return inputs.Point{ .x = 0, .y = 0 };
        }
        var x = (l1.b * l2.c - l2.b * l1.c) / det;
        var y = (l2.a * l1.c - l1.a * l2.c) / det;
        if (@abs(x) < 1e-10) x = 0;
        if (@abs(y) < 1e-10) y = 0;
        return inputs.Point{ .x = x, .y = y };
    }
};

////Types

//Handling the name of output
pub const Output = struct {
    name: []const u8,
};

const Composite = union(enum) {
    train: *const Train,
    hook: *const Hook,
};

const CompositeInside = union(enum) {
    stop: OneArgFunctionPartial,
    power: *const PoweredCompose,
    inside: *const Composite,
    nestedComposite: *const Composite,
};

//Train like in J
//(op1 op2 op3) x == (op1 x) op2 (op3 x)
pub const Train = struct {
    left: CompositeInside,
    middle: TwoArgCombinator,
    right: CompositeInside,
};

//Hook like in J
//(combinator op) x == x combinator (op x)
pub const Hook = struct {
    combinator: TwoArgCombinator,
    right: CompositeInside,
};

//Compose (&) like in J
//(op1 & op2 & op3) x == op1 (op2 (op3 x))
pub const Compose = struct {
    ops: []const OneArgFunctionPartial,
};

pub const TwoArgCombinator = enum {
    with, //the left arg is plotted together with the right arg
};

pub const OneArgFunctionPartial = union(enum) {
    none,
    anchor: AnchorPartial,
    rotate: RotatePartial,
    scale: ScalePartial,
    mirror: MirrorPartial,
    project: ProjectPartial,
    orthogonal: OrthogonalPartial,
    center: CenterPartial,
    shift: ShiftPartial,
};

//Anchor obj to point
pub const AnchorPartial = struct {
    point: GeneralPoint,
};

//Rotate by phi
//By default counter-clock wise if phi is positive. Point against which rotation occur must be specified.
pub const RotateArg = struct {
    phi: f32,
    point: GeneralPoint,
};

//Needs to be called with proper data
pub const RotatePartial = struct {
    elements: []const RotateArg, //each rotation arg works on each element of [elem1, elem2,...]
};

//Scale by vec
pub const ScaleArg = struct {
    translation: inputs.Vector,
};

//Needs to be called with proper data
pub const ScalePartial = struct {
    elements: []const ScaleArg, //each scale arg works on each element of [elem1, elem2,...]
};

//Mirror over line, vector, point or element
pub const MirrorPartial = struct {
    target: ProjectTarget,
};

//Project onto line or vector
pub const ProjectTarget = union(enum) {
    line: inputs.Line,
    vector: inputs.Vector,
    point: GeneralPoint,
    element: ElementReference,
};

pub const ProjectPartial = struct {
    target: ProjectTarget,
};

pub const OrthogonalPartial = struct {
    target: ProjectTarget,
};

//Replaces the current set of points with their center (centroid)
pub const CenterPartial = struct {};

//Shifts all points by a vector
pub const ShiftPartial = struct {
    vectors: []const inputs.Vector,
};

pub const ElementReference = union(enum) {
    self,
    other: []const u8,
};

pub const ElementFraction = struct {
    fromStart: i16, //in % from the start of the reference element
    element: ElementReference,
};

const GeneralPoint = union(enum) {
    point: inputs.Point,
    beginning: ElementReference,
    end: ElementReference,
    middle: ElementReference,
    fraction: ElementFraction,
    self,
};

fn anchorOp(p: inputs.Point) OneArgFunctionPartial {
    return .{ .anchor = .{ .point = .{ .point = p } } };
}

//Parsers
const outputSeparatorParser = mecha.combine(.{ common.skipWhitespace, mecha.ascii.char(',').discard(), common.skipWhitespace });
const outputCharacterParser =
    mecha.oneOf(.{ mecha.ascii.range('a', 'z'), mecha.ascii.range('A', 'Z'), mecha.ascii.range('0', '9') });
const outputNameParser = mecha.many(outputCharacterParser, .{ .collect = false });
const many_outputNameParser = mecha.many(outputNameParser, .{ .collect = true, .separator = outputSeparatorParser });
const outputsParserRaw =
    mecha.combine(.{ common.skipOpenBracket, many_outputNameParser, common.skipCloseBracket });
const outputsParserRawP = @TypeOf(outputsParserRaw);
fn toOutputsParser(arena: std.mem.Allocator, names: outputsParserRawP.T) mecha.ConvertError![]Output {
    var arr = try arena.alloc(Output, names.len);
    var ix: u8 = 0;
    for (names) |theRes| {
        arr[ix] = Output{ .name = theRes };
        ix += 1;
    }
    arena.free(names);
    return arr;
}
const outputsParser = outputsParserRaw.convert(toOutputsParser);

test "outputsParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try outputsParser.parse(a, "(out)");
    const o1 = Output{ .name = &[_]u8{ 'o', 'u', 't' } };
    const output1 = [1]Output{o1};
    try testing.expectEqualDeep(&output1, r1.value.ok[0..1]);

    const r2 = try outputsParser.parse(a, "( out )");
    const o2 = Output{ .name = &[_]u8{ 'o', 'u', 't' } };
    const output2 = [1]Output{o2};
    try testing.expectEqualDeep(&output2, r2.value.ok[0..1]);

    const r3 = try outputsParser.parse(a, "( out1, out2 )");
    const o3a = Output{ .name = &[_]u8{ 'o', 'u', 't', '1' } };
    const o3b = Output{ .name = &[_]u8{ 'o', 'u', 't', '2' } };
    const output3 = [2]Output{ o3a, o3b };
    try testing.expectEqualDeep(&output3, r3.value.ok[0..2]);

    const r4 = try outputsParser.parse(a, "( out1, out2, txt1 )");
    const o4a = Output{ .name = &[_]u8{ 'o', 'u', 't', '1' } };
    const o4b = Output{ .name = &[_]u8{ 'o', 'u', 't', '2' } };
    const o4c = Output{ .name = &[_]u8{ 't', 'x', 't', '1' } };
    const output4 = [3]Output{ o4a, o4b, o4c };
    try testing.expectEqualDeep(&output4, r4.value.ok[0..3]);
}

const selfParser = mecha.string("self").map(struct {
    fn toSelf(a: anytype) mecha.ConvertError!ElementReference {
        _ = a;
        return .self;
    }
}.toSelf);

const otherParser = common.nameParser.map(struct {
    fn toOther(a: anytype) mecha.ConvertError!ElementReference {
        return ElementReference{ .other = a };
    }
}.toOther);

const elementReferenceParser = mecha.oneOf(.{
    selfParser,
    otherParser,
});

test "elementReferenceParser" {
    const fa = testing.failing_allocator;

    const r1 = try elementReferenceParser.parse(fa, "self");
    try testing.expectEqual(.self, r1.value.ok);

    const r2 = try elementReferenceParser.parse(fa, "v2");
    try testing.expectEqual(ElementReference{ .other = "v2" }, r2.value.ok);

    const r3 = try elementReferenceParser.parse(fa, "line211");
    try testing.expectEqual(ElementReference{ .other = "line211" }, r3.value.ok);
}

const signedDigits = mecha.combine(.{
    mecha.utf8.char('-').opt(),
    mecha.ascii.range('0', '9').many(.{ .collect = false, .min = 1 }).asStr(),
}).map(struct {
    fn toSigned(a: anytype) mecha.ConvertError!i16 {
        const sign: i16 = if (a[0]) |_| -1 else 1;
        const num = std.fmt.parseInt(i16, a[1], 10) catch return error.ConversionFailed;
        return num * sign;
    }
}.toSigned);

const elementFractionParser = mecha.combine(.{
    common.skipWhitespace,
    signedDigits,
    common.skipWhitespace,
    mecha.utf8.char('%').discard(),
    common.skipWhitespace,
    elementReferenceParser,
    common.skipWhitespace,
}).map(struct {
    fn toElementFraction(a: anytype) mecha.ConvertError!ElementFraction {
        return ElementFraction{ .fromStart = try a[0], .element = try a[1] };
    }
}.toElementFraction);

test "elementFractionParser" {
    const fa = testing.failing_allocator;

    const r1 = try elementFractionParser.parse(fa, "0% self");
    const o1 = ElementFraction{ .fromStart = 0, .element = .self };
    try testing.expectEqualDeep(o1, r1.value.ok);

    const r2 = try elementFractionParser.parse(fa, "10% self");
    const o2 = ElementFraction{ .fromStart = 10, .element = .self };
    try testing.expectEqualDeep(o2, r2.value.ok);

    const r3 = try elementFractionParser.parse(fa, "-10% self");
    const o3 = ElementFraction{ .fromStart = -10, .element = .self };
    try testing.expectEqualDeep(o3, r3.value.ok);

    const r4 = try elementFractionParser.parse(fa, "0% v333");
    const o4 = ElementFraction{ .fromStart = 0, .element = ElementReference{ .other = "v333" } };
    try testing.expectEqualDeep(o4, r4.value.ok);

    const r5 = try elementFractionParser.parse(fa, "101% some");
    const o5 = ElementFraction{ .fromStart = 101, .element = ElementReference{ .other = "some" } };
    try testing.expectEqualDeep(o5, r5.value.ok);

    const r6 = try elementFractionParser.parse(fa, "-33% dot1");
    const o6 = ElementFraction{ .fromStart = -33, .element = ElementReference{ .other = "dot1" } };
    try testing.expectEqualDeep(o6, r6.value.ok);

    const r7 = try elementFractionParser.parse(fa, " -33 % dot1 ");
    const o7 = ElementFraction{ .fromStart = -33, .element = ElementReference{ .other = "dot1" } };
    try testing.expectEqualDeep(o7, r7.value.ok);

    const r8 = try elementFractionParser.parse(fa, " -033 % dot1 ");
    const o8 = ElementFraction{ .fromStart = -33, .element = ElementReference{ .other = "dot1" } };
    try testing.expectEqualDeep(o8, r8.value.ok);
}

const fractionGPParser = mecha.combine(.{
    common.skipOpenBracket,
    elementFractionParser,
    common.skipCloseBracket,
}).convert(struct {
    fn toFraction(_: std.mem.Allocator, res: anytype) mecha.ConvertError!GeneralPoint {
        return GeneralPoint{ .fraction = try res };
    }
}.toFraction);

const beginningGPParser = mecha.combine(.{
    common.skipOpenBracket,
    mecha.oneOf(.{
        mecha.string("beginning"),
        mecha.string("beg"),
        mecha.string("b"),
    }).discard(),
    common.skipWhitespace,
    elementReferenceParser,
    common.skipCloseBracket,
}).convert(struct {
    fn toBeginning(_: std.mem.Allocator, a: anytype) mecha.ConvertError!GeneralPoint {
        return GeneralPoint{ .beginning = try a };
    }
}.toBeginning);

const endGPParser = mecha.combine(.{
    common.skipOpenBracket,
    common.skipWhitespace,
    mecha.oneOf(.{
        mecha.string("end"),
        mecha.string("e"),
    }).discard(),
    common.skipWhitespace,
    elementReferenceParser,
    common.skipCloseBracket,
}).convert(struct {
    fn toEnd(_: std.mem.Allocator, a: anytype) mecha.ConvertError!GeneralPoint {
        return GeneralPoint{ .end = try a };
    }
}.toEnd);

const middleGPParser = mecha.combine(.{
    common.skipOpenBracket,
    common.skipWhitespace,
    mecha.oneOf(.{
        mecha.string("middle"),
        mecha.string("mid"),
        mecha.string("m"),
    }).discard(),
    common.skipWhitespace,
    elementReferenceParser,
    common.skipCloseBracket,
}).convert(struct {
    fn toMiddle(_: std.mem.Allocator, a: anytype) mecha.ConvertError!GeneralPoint {
        return GeneralPoint{ .middle = try a };
    }
}.toMiddle);

const pointParserLocal = mecha.combine(.{
    common.skipOpenBracket,
    common.floatFromDecimal,
    common.skipComma,
    common.floatFromDecimal,
    common.skipCloseBracket,
}).convert(struct {
    fn toPoint(_: std.mem.Allocator, a: anytype) mecha.ConvertError!inputs.Point {
        return inputs.Point{ .x = a[0], .y = a[1] };
    }
}.toPoint);

const pointGPParser = mecha.combine(.{
    common.skipOpenBrace,
    pointParserLocal,
    common.skipCloseBrace,
}).convert(struct {
    fn toPoint(_: std.mem.Allocator, a: anytype) mecha.ConvertError!GeneralPoint {
        return GeneralPoint{ .point = a };
    }
}.toPoint);

const selfGPParser = mecha.combine(.{
    common.skipOpenBracket,
    mecha.string("self").discard(),
    common.skipCloseBracket,
}).convert(struct {
    fn toSelf(_: std.mem.Allocator, _: anytype) mecha.ConvertError!GeneralPoint {
        return .self;
    }
}.toSelf);

const generalPointParser = mecha.oneOf(.{
    fractionGPParser,
    beginningGPParser,
    endGPParser,
    middleGPParser,
    pointGPParser,
    selfGPParser,
});

test "generalPointParser" {
    const fa = testing.failing_allocator;

    const r1 = try generalPointParser.parse(fa, "(0% self)");
    const f1 = ElementFraction{ .fromStart = 0, .element = .self };
    const o1 = GeneralPoint{ .fraction = f1 };
    try testing.expectEqualDeep(o1, r1.value.ok);

    const r2 = try generalPointParser.parse(fa, "(10% self)");
    const f2 = ElementFraction{ .fromStart = 10, .element = .self };
    const o2 = GeneralPoint{ .fraction = f2 };
    try testing.expectEqualDeep(o2, r2.value.ok);

    const r3 = try generalPointParser.parse(fa, "( beg self)");
    const o3 = GeneralPoint{ .beginning = .self };
    try testing.expectEqualDeep(o3, r3.value.ok);

    const r4 = try generalPointParser.parse(fa, "(beginning dot1)");
    const o4 = GeneralPoint{ .beginning = ElementReference{ .other = "dot1" } };
    try testing.expectEqualDeep(o4, r4.value.ok);

    const r5 = try generalPointParser.parse(fa, "(b dot1)");
    const o5 = GeneralPoint{ .beginning = ElementReference{ .other = "dot1" } };
    try testing.expectEqualDeep(o5, r5.value.ok);

    const r6 = try generalPointParser.parse(fa, "(end     self)");
    const o6 = GeneralPoint{ .end = .self };
    try testing.expectEqualDeep(o6, r6.value.ok);

    const r7 = try generalPointParser.parse(fa, "(e vec1)");
    const o7 = GeneralPoint{ .end = ElementReference{ .other = "vec1" } };
    try testing.expectEqualDeep(o7, r7.value.ok);

    const r8 = try generalPointParser.parse(fa, "(m vec1)");
    const o8 = GeneralPoint{ .middle = ElementReference{ .other = "vec1" } };
    try testing.expectEqualDeep(o8, r8.value.ok);

    const r9 = try generalPointParser.parse(fa, "(mid vec1)");
    const o9 = GeneralPoint{ .middle = ElementReference{ .other = "vec1" } };
    try testing.expectEqualDeep(o9, r9.value.ok);

    const r10 = try generalPointParser.parse(fa, "(middle vec1)");
    const o10 = GeneralPoint{ .middle = ElementReference{ .other = "vec1" } };
    try testing.expectEqualDeep(o10, r10.value.ok);

    const r11 = try generalPointParser.parse(fa, "{(-12,2.1)} ");
    const p11 = inputs.Point{ .x = -12.0, .y = 2.1 };
    const o11 = GeneralPoint{ .point = p11 };
    try testing.expectEqualDeep(o11, r11.value.ok);

    const r12 = try generalPointParser.parse(fa, "(self)");
    try testing.expectEqual(.self, r12.value.ok);
}

const rotationArgParser = mecha.combine(.{
    inputs.angleParser,
    common.skipWhitespace,
    mecha.oneOf(.{
        mecha.string("around"),
        mecha.string("a"),
    }).discard(),
    common.skipWhitespace,
    generalPointParser,
}).convert(struct {
    fn toRotateArg(_: std.mem.Allocator, a: anytype) mecha.ConvertError!RotateArg {
        const angle = a[0];
        const phi_degrees = switch (angle) {
            .degrees => |d| d,
            .radians => |r| std.math.radiansToDegrees(r),
        };
        return RotateArg{ .phi = phi_degrees, .point = a[1] };
    }
}.toRotateArg);

test "rotationArgParser" {
    const fa = testing.failing_allocator;

    const r1 = try rotationArgParser.parse(fa, "90 around (0% self)");
    const f1 = ElementFraction{ .fromStart = 0, .element = .self };
    const p1 = GeneralPoint{ .fraction = f1 };
    const o1 = RotateArg{ .phi = 90.0, .point = p1 };
    try testing.expectEqualDeep(o1, r1.value.ok);

    const r2 = try rotationArgParser.parse(fa, "-120 a (10% self)");
    const f2 = ElementFraction{ .fromStart = 10, .element = .self };
    const p2 = GeneralPoint{ .fraction = f2 };
    const o2 = RotateArg{ .phi = -120.0, .point = p2 };
    try testing.expectEqualDeep(o2, r2.value.ok);

    const r3 = try rotationArgParser.parse(fa, "0 a ( beg self)");
    const p3 = GeneralPoint{ .beginning = .self };
    const o3 = RotateArg{ .phi = 0.0, .point = p3 };
    try testing.expectEqualDeep(o3, r3.value.ok);

    const r4 = try rotationArgParser.parse(fa, "-30.5 around (beginning dot1)");
    const p4 = GeneralPoint{ .beginning = ElementReference{ .other = "dot1" } };
    const o4 = RotateArg{ .phi = -30.5, .point = p4 };
    try testing.expectEqualDeep(o4, r4.value.ok);

    const r5 = try rotationArgParser.parse(fa, "45 around (middle vec1)");
    const p5 = GeneralPoint{ .middle = ElementReference{ .other = "vec1" } };
    const o5 = RotateArg{ .phi = 45.0, .point = p5 };
    try testing.expectEqualDeep(o5, r5.value.ok);

    const r6 = try rotationArgParser.parse(fa, "-1234.9 around {(-12,2.1)} ");
    const p6 = inputs.Point{ .x = -12.0, .y = 2.1 };
    const gp6 = GeneralPoint{ .point = p6 };
    const o6 = RotateArg{ .phi = -1234.9, .point = gp6 };
    try testing.expectEqualDeep(o6, r6.value.ok);

    // Radian notation: 1r4p = pi/4 = 45 degrees
    const r7 = try rotationArgParser.parse(fa, "1r4p around (0% self)");
    const o7 = RotateArg{ .phi = 45.0, .point = p1 };
    try testing.expectApproxEqAbs(@as(f32, o7.phi), r7.value.ok.phi, 0.0001);
    try testing.expectEqualDeep(o7.point, r7.value.ok.point);

    // Radian notation: p = pi = 180 degrees
    const r8 = try rotationArgParser.parse(fa, "p a (0% self)");
    const o8 = RotateArg{ .phi = 180.0, .point = p1 };
    try testing.expectApproxEqAbs(@as(f32, o8.phi), r8.value.ok.phi, 0.0001);
    try testing.expectEqualDeep(o8.point, r8.value.ok.point);

    // Radian notation: 2p = 2*pi = 360 degrees
    const r9 = try rotationArgParser.parse(fa, "2p around (0% self)");
    const o9 = RotateArg{ .phi = 360.0, .point = p1 };
    try testing.expectApproxEqAbs(@as(f32, o9.phi), r9.value.ok.phi, 0.0001);
    try testing.expectEqualDeep(o9.point, r9.value.ok.point);

    // Negative radian notation: -1r4p = -pi/4 = -45 degrees
    const r10 = try rotationArgParser.parse(fa, "-1r4p around (0% self)");
    const o10 = RotateArg{ .phi = -45.0, .point = p1 };
    try testing.expectApproxEqAbs(@as(f32, o10.phi), r10.value.ok.phi, 0.0001);
    try testing.expectEqualDeep(o10.point, r10.value.ok.point);

    // Negative radian notation: -1r6p = -pi/6 = -30 degrees
    const r11 = try rotationArgParser.parse(fa, "-1r6p a (0% self)");
    const o11 = RotateArg{ .phi = -30.0, .point = p1 };
    try testing.expectApproxEqAbs(@as(f32, o11.phi), r11.value.ok.phi, 0.0001);
    try testing.expectEqualDeep(o11.point, r11.value.ok.point);

    // Negative radian notation: -4p = -4*pi = -720 degrees
    const r12 = try rotationArgParser.parse(fa, "-4p around (0% self)");
    const o12 = RotateArg{ .phi = -720.0, .point = p1 };
    try testing.expectApproxEqAbs(@as(f32, o12.phi), r12.value.ok.phi, 0.0001);
    try testing.expectEqualDeep(o12.point, r12.value.ok.point);

    // Rotate around (self)
    const r13 = try rotationArgParser.parse(fa, "45 around (self)");
    const o13 = RotateArg{ .phi = 45.0, .point = .self };
    try testing.expectEqualDeep(o13, r13.value.ok);
}

const rotatePartialParserRawInner = mecha.combine(.{
    common.skipWhitespace,
    mecha.oneOf(.{
        mecha.string("rotate"),
        mecha.string("r"),
    }).discard(),
    common.skipWhitespace,
    common.skipOpenSquare,
    rotationArgParser.many(.{ .collect = true, .separator = common.skipComma }),
    common.skipCloseSquare,
});
const rotatePartialParserRawWithout = rotatePartialParserRawInner;
const rotatePartialParserRawWith = mecha.combine(.{
    common.skipOpenBracket,
    rotatePartialParserRawInner,
    common.skipCloseBracket,
});

const rotatePartialParserRaw = mecha.oneOf(.{
    rotatePartialParserRawWith,
    rotatePartialParserRawWithout,
});
const rotatePartialParserRawP = @TypeOf(rotatePartialParserRaw);
fn toRotatePartial(_: std.mem.Allocator, res: rotatePartialParserRawP.T) mecha.ConvertError!RotatePartial {
    _ = undefined; // unused arena
    return RotatePartial{ .elements = res };
}
const rotatePartialParser = rotatePartialParserRaw.convert(toRotatePartial);

test "rotatePartialParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try rotatePartialParser.parse(a, "rotate [90 a (0% self)]");
    const f1 = ElementFraction{ .fromStart = 0, .element = .self };
    const p1 = GeneralPoint{ .fraction = f1 };
    const r1arg = RotateArg{ .phi = 90.0, .point = p1 };
    try testing.expectEqual(@as(usize, 1), r1.value.ok.elements.len);
    try testing.expectEqualDeep(r1arg, r1.value.ok.elements[0]);

    const r2 = try rotatePartialParser.parse(a, "r [-120 a (10% self)]");
    const f2 = ElementFraction{ .fromStart = 10, .element = .self };
    const p2 = GeneralPoint{ .fraction = f2 };
    const r2arg = RotateArg{ .phi = -120.0, .point = p2 };
    try testing.expectEqual(@as(usize, 1), r2.value.ok.elements.len);
    try testing.expectEqualDeep(r2arg, r2.value.ok.elements[0]);

    const r3 = try rotatePartialParser.parse(a, " rotate [0 around ( beg self) , -1234.9 a {(-12,2.1)} ]");
    const p3a = GeneralPoint{ .beginning = .self };
    const r3a = RotateArg{ .phi = 0.0, .point = p3a };
    const p3b = inputs.Point{ .x = -12.0, .y = 2.1 };
    const gp3 = GeneralPoint{ .point = p3b };
    const r3b = RotateArg{ .phi = -1234.9, .point = gp3 };
    try testing.expectEqual(@as(usize, 2), r3.value.ok.elements.len);
    try testing.expectEqualDeep(r3a, r3.value.ok.elements[0]);
    try testing.expectEqualDeep(r3b, r3.value.ok.elements[1]);

    const r4 = try rotatePartialParser.parse(a, "(r [-120 a (10% self)])");
    const f4 = ElementFraction{ .fromStart = 10, .element = .self };
    const p4 = GeneralPoint{ .fraction = f4 };
    const r4arg = RotateArg{ .phi = -120.0, .point = p4 };
    try testing.expectEqual(@as(usize, 1), r4.value.ok.elements.len);
    try testing.expectEqualDeep(r4arg, r4.value.ok.elements[0]);
}

const scalePartialParserRawInner = mecha.combine(.{
    common.skipWhitespace,
    mecha.oneOf(.{
        mecha.string("scale by"),
        mecha.string("s by"),
        mecha.string("scale"),
        mecha.string("s"),
    }).discard(),
    common.skipWhitespace,
    inputs.vectorsParser,
    common.skipWhitespace,
});
const scalePartialParserRawWithout = scalePartialParserRawInner;
const scalePartialParserRawWith = mecha.combine(.{
    common.skipOpenBracket,
    scalePartialParserRawInner,
    common.skipCloseBracket,
});

const scalePartialParserRaw = mecha.oneOf(.{
    scalePartialParserRawWith,
    scalePartialParserRawWithout,
});
const scalePartialParserRawP = @TypeOf(scalePartialParserRaw);
fn toScalePartial(arena: std.mem.Allocator, res: scalePartialParserRawP.T) mecha.ConvertError!ScalePartial {
    var args = try arena.alloc(ScaleArg, res.len);
    for (res, 0..) |v, i| {
        args[i] = ScaleArg{ .translation = v };
    }
    arena.free(res);
    return ScalePartial{ .elements = args };
}
const scalePartialParser = scalePartialParserRaw.convert(toScalePartial);

test "scalePartialParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try scalePartialParser.parse(a, "scale [[2,3]]");
    const v1 = inputs.Vector{ .x = 2.0, .y = 3.0 };
    const s1 = ScaleArg{ .translation = v1 };
    try testing.expectEqual(@as(usize, 1), r1.value.ok.elements.len);
    try testing.expectEqualDeep(s1, r1.value.ok.elements[0]);

    const r2 = try scalePartialParser.parse(a, "s by [[2.1,3.1]]");
    const v2 = inputs.Vector{ .x = 2.1, .y = 3.1 };
    const s2 = ScaleArg{ .translation = v2 };
    try testing.expectEqual(@as(usize, 1), r2.value.ok.elements.len);
    try testing.expectEqualDeep(s2, r2.value.ok.elements[0]);

    const r3 = try scalePartialParser.parse(a, "s by [[2.1,3.1], [-10.0, 1.1e+03]]");
    const v3a = inputs.Vector{ .x = 2.1, .y = 3.1 };
    const v3b = inputs.Vector{ .x = -10.0, .y = 1100.0 };
    const s3a = ScaleArg{ .translation = v3a };
    const s3b = ScaleArg{ .translation = v3b };
    try testing.expectEqual(@as(usize, 2), r3.value.ok.elements.len);
    try testing.expectEqualDeep(s3a, r3.value.ok.elements[0]);
    try testing.expectEqualDeep(s3b, r3.value.ok.elements[1]);

    const r4 = try scalePartialParser.parse(a, "(s by [[2.1,3.1]])");
    const v4 = inputs.Vector{ .x = 2.1, .y = 3.1 };
    const s4 = ScaleArg{ .translation = v4 };
    try testing.expectEqual(@as(usize, 1), r4.value.ok.elements.len);
    try testing.expectEqualDeep(s4, r4.value.ok.elements[0]);
}

const shiftPartialParserRawInner = mecha.combine(.{
    common.skipWhitespace,
    mecha.oneOf(.{
        mecha.string("shift"),
        mecha.string("sh"),
        mecha.string("s"),
        mecha.string("translate"),
        mecha.string("tr"),
    }).discard(),
    common.skipWhitespace,
    inputs.vectorsParser,
    common.skipWhitespace,
});
const shiftPartialParserRawWithout = shiftPartialParserRawInner;
const shiftPartialParserRawWith = mecha.combine(.{
    common.skipOpenBracket,
    shiftPartialParserRawInner,
    common.skipCloseBracket,
});

const shiftPartialParserRaw = mecha.oneOf(.{
    shiftPartialParserRawWith,
    shiftPartialParserRawWithout,
});
const shiftPartialParserRawP = @TypeOf(shiftPartialParserRaw);
fn toShiftPartial(arena: std.mem.Allocator, res: shiftPartialParserRawP.T) mecha.ConvertError!ShiftPartial {
    var args = try arena.alloc(inputs.Vector, res.len);
    for (res, 0..) |v, i| {
        args[i] = v;
    }
    arena.free(res);
    return ShiftPartial{ .vectors = args };
}
const shiftPartialParser = shiftPartialParserRaw.convert(toShiftPartial);

const anchorPartialParserRawInner = mecha.combine(.{
    common.skipWhitespace,
    mecha.oneOf(.{
        mecha.string("anchor"),
        mecha.string("a"),
    }).discard(),
    common.skipWhitespace,
    generalPointParser,
});
const anchorPartialParserRawWithout = anchorPartialParserRawInner;
const anchorPartialParserRawWith = mecha.combine(.{
    common.skipOpenBracket,
    anchorPartialParserRawInner,
    common.skipCloseBracket,
});

const anchorPartialParserRaw = mecha.oneOf(.{
    anchorPartialParserRawWith,
    anchorPartialParserRawWithout,
});
const anchorPartialParserRawP = @TypeOf(anchorPartialParserRaw);
fn toAnchorPartial(_: std.mem.Allocator, a: anytype) mecha.ConvertError!AnchorPartial {
    return AnchorPartial{ .point = a };
}
const anchorPartialParser = anchorPartialParserRaw.convert(toAnchorPartial);

test "anchorPartialParser" {
    const fa = testing.failing_allocator;

    const r1 = try anchorPartialParser.parse(fa, "anchor (0% self)");
    const f1 = ElementFraction{ .fromStart = 0, .element = .self };
    const gp1 = GeneralPoint{ .fraction = f1 };
    const o1 = AnchorPartial{ .point = gp1 };
    try testing.expectEqualDeep(o1, r1.value.ok);

    const r2 = try anchorPartialParser.parse(fa, "a (10% self)");
    const f2 = ElementFraction{ .fromStart = 10, .element = .self };
    const gp2 = GeneralPoint{ .fraction = f2 };
    const o2 = AnchorPartial{ .point = gp2 };
    try testing.expectEqualDeep(o2, r2.value.ok);

    const r3 = try anchorPartialParser.parse(fa, "a ( beg self)");
    const gp3 = GeneralPoint{ .beginning = .self };
    const o3 = AnchorPartial{ .point = gp3 };
    try testing.expectEqualDeep(o3, r3.value.ok);

    const r4 = try anchorPartialParser.parse(fa, "anchor (beginning dot1)");
    const gp4 = GeneralPoint{ .beginning = ElementReference{ .other = "dot1" } };
    const o4 = AnchorPartial{ .point = gp4 };
    try testing.expectEqualDeep(o4, r4.value.ok);

    const r5 = try anchorPartialParser.parse(fa, "a (b dot1)");
    const gp5 = GeneralPoint{ .beginning = ElementReference{ .other = "dot1" } };
    const o5 = AnchorPartial{ .point = gp5 };
    try testing.expectEqualDeep(o5, r5.value.ok);

    const r6 = try anchorPartialParser.parse(fa, "a (end     self)");
    const gp6 = GeneralPoint{ .end = .self };
    const o6 = AnchorPartial{ .point = gp6 };
    try testing.expectEqualDeep(o6, r6.value.ok);

    const r7 = try anchorPartialParser.parse(fa, "a (e vec1)");
    const gp7 = GeneralPoint{ .end = ElementReference{ .other = "vec1" } };
    const o7 = AnchorPartial{ .point = gp7 };
    try testing.expectEqualDeep(o7, r7.value.ok);

    const r8 = try anchorPartialParser.parse(fa, "a (m vec1)");
    const gp8 = GeneralPoint{ .middle = ElementReference{ .other = "vec1" } };
    const o8 = AnchorPartial{ .point = gp8 };
    try testing.expectEqualDeep(o8, r8.value.ok);

    const r9 = try anchorPartialParser.parse(fa, "anchor (mid vec1)");
    const gp9 = GeneralPoint{ .middle = ElementReference{ .other = "vec1" } };
    const o9 = AnchorPartial{ .point = gp9 };
    try testing.expectEqualDeep(o9, r9.value.ok);

    const r10 = try anchorPartialParser.parse(fa, "anchor (middle vec1)");
    const gp10 = GeneralPoint{ .middle = ElementReference{ .other = "vec1" } };
    const o10 = AnchorPartial{ .point = gp10 };
    try testing.expectEqualDeep(o10, r10.value.ok);

    const r11 = try anchorPartialParser.parse(fa, "anchor {(-12,2.1)} ");
    const p11 = inputs.Point{ .x = -12.0, .y = 2.1 };
    const gp11 = GeneralPoint{ .point = p11 };
    const o11 = AnchorPartial{ .point = gp11 };
    try testing.expectEqualDeep(o11, r11.value.ok);

    const r12 = try anchorPartialParser.parse(fa, "(a ( beg self))");
    const gp12 = GeneralPoint{ .beginning = .self };
    const o12 = AnchorPartial{ .point = gp12 };
    try testing.expectEqualDeep(o12, r12.value.ok);

    const r13 = try anchorPartialParser.parse(fa, "( anchor {(-12,2.1)} )");
    const p13 = inputs.Point{ .x = -12.0, .y = 2.1 };
    const gp13 = GeneralPoint{ .point = p13 };
    const o13 = AnchorPartial{ .point = gp13 };
    try testing.expectEqualDeep(o13, r13.value.ok);
}

const mirrorLineParser = mecha.combine(.{
    common.skipOpenBracket,
    inputs.lineParser,
    common.skipCloseBracket,
}).convert(struct {
    fn toLine(_: std.mem.Allocator, a: inputs.Line) mecha.ConvertError!inputs.Line {
        return a;
    }
}.toLine);

const mirrorPartialParserRawInner = mecha.combine(.{
    common.skipWhitespace,
    mecha.oneOf(.{
        mecha.string("mirror"),
        mecha.string("m"),
    }).discard(),
    common.skipWhitespace,
    projectTargetParser,
});
const mirrorPartialParserRawWithout = mirrorPartialParserRawInner;
const mirrorPartialParserRawWith = mecha.combine(.{
    common.skipOpenBracket,
    mirrorPartialParserRawInner,
    common.skipCloseBracket,
});
const mirrorPartialParserRaw = mecha.oneOf(.{
    mirrorPartialParserRawWith,
    mirrorPartialParserRawWithout,
});
const mirrorPartialParserRawP = @TypeOf(mirrorPartialParserRaw);
fn toMirrorPartial(_: std.mem.Allocator, res: mirrorPartialParserRawP.T) mecha.ConvertError!MirrorPartial {
    return MirrorPartial{ .target = try res };
}
const mirrorPartialParser = mirrorPartialParserRaw.convert(toMirrorPartial);

test "mirrorPartialParser" {
    const fa = testing.failing_allocator;

    const r1 = try mirrorPartialParser.parse(fa, "mirror (y=2x+1)");
    const l1 = inputs.Line{ .a = 1.0, .b = 2.0, .c = 1.0 };
    const m1 = MirrorPartial{ .target = .{ .line = l1 } };
    try testing.expectEqualDeep(m1, r1.value.ok);

    const r2 = try mirrorPartialParser.parse(fa, "mirror ( y=2x+1 )");
    const l2 = inputs.Line{ .a = 1.0, .b = 2.0, .c = 1.0 };
    const m2 = MirrorPartial{ .target = .{ .line = l2 } };
    try testing.expectEqualDeep(m2, r2.value.ok);

    const r3 = try mirrorPartialParser.parse(fa, "m (y=12x+1.1)");
    const l3 = inputs.Line{ .a = 1.0, .b = 12.0, .c = 1.1 };
    const m3 = MirrorPartial{ .target = .{ .line = l3 } };
    try testing.expectEqualDeep(m3, r3.value.ok);

    const r4 = try mirrorPartialParser.parse(fa, "m out2");
    const m4 = MirrorPartial{ .target = .{ .element = ElementReference{ .other = "out2" } } };
    try testing.expectEqualDeep(m4, r4.value.ok);

    const r5 = try mirrorPartialParser.parse(fa, "mirror {(1,2)}");
    const m5 = MirrorPartial{ .target = .{ .point = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 2.0 } } } };
    try testing.expectEqualDeep(m5, r5.value.ok);
}

const vectorParserLocal = mecha.combine(.{
    common.skipOpenSquare,
    common.floatFromDecimal,
    common.skipComma,
    common.floatFromDecimal,
    common.skipCloseSquare,
}).convert(struct {
    fn toVector(_: std.mem.Allocator, a: anytype) mecha.ConvertError!inputs.Vector {
        return inputs.Vector{ .x = a[0], .y = a[1] };
    }
}.toVector);

const elementReferencePlainParser = mecha.oneOf(.{
    mecha.string("self").map(struct {
        fn toSelfPlain(_: anytype) ElementReference {
            return .self;
        }
    }.toSelfPlain),
    common.nameParser.map(struct {
        fn toOtherPlain(name: anytype) ElementReference {
            return ElementReference{ .other = name };
        }
    }.toOtherPlain),
});

const projectTargetParser = mecha.oneOf(.{
    mirrorLineParser.map(struct {
        fn toLineTarget(l: inputs.Line) mecha.ConvertError!ProjectTarget {
            return ProjectTarget{ .line = l };
        }
    }.toLineTarget),
    generalPointParser.map(struct {
        fn toPointTarget(gp: GeneralPoint) mecha.ConvertError!ProjectTarget {
            return ProjectTarget{ .point = gp };
        }
    }.toPointTarget),
    elementReferencePlainParser.map(struct {
        fn toElemTarget(e: ElementReference) mecha.ConvertError!ProjectTarget {
            return ProjectTarget{ .element = e };
        }
    }.toElemTarget),
});

const projectPartialParserRawInner = mecha.combine(.{
    common.skipWhitespace,
    mecha.oneOf(.{
        mecha.string("project"),
        mecha.string("p"),
    }).discard(),
    common.skipWhitespace,
    projectTargetParser,
});
const projectPartialParserRawWithout = projectPartialParserRawInner;
const projectPartialParserRawWith = mecha.combine(.{
    common.skipOpenBracket,
    projectPartialParserRawInner,
    common.skipCloseBracket,
});
const projectPartialParserRaw = mecha.oneOf(.{
    projectPartialParserRawWith,
    projectPartialParserRawWithout,
});
const projectPartialParserRawP = @TypeOf(projectPartialParserRaw);
fn toProjectPartial(_: std.mem.Allocator, res: projectPartialParserRawP.T) mecha.ConvertError!ProjectPartial {
    return ProjectPartial{ .target = try res };
}
const projectPartialParser = projectPartialParserRaw.convert(toProjectPartial);

test "projectPartialParser" {
    const fa = testing.failing_allocator;

    const r1 = try projectPartialParser.parse(fa, "project (y=2x+1)");
    const l1 = inputs.Line{ .a = 1.0, .b = 2.0, .c = 1.0 };
    const m1 = ProjectPartial{ .target = ProjectTarget{ .line = l1 } };
    try testing.expectEqualDeep(m1, r1.value.ok);

    const r2 = try projectPartialParser.parse(fa, "(project {(1,2)})");
    const gp2 = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 2.0 } };
    const m2 = ProjectPartial{ .target = ProjectTarget{ .point = gp2 } };
    try testing.expectEqualDeep(m2, r2.value.ok);

    const r3 = try projectPartialParser.parse(fa, "p (beg self)");
    const gp3 = GeneralPoint{ .beginning = .self };
    const m3 = ProjectPartial{ .target = ProjectTarget{ .point = gp3 } };
    try testing.expectEqualDeep(m3, r3.value.ok);

    const r4 = try projectPartialParser.parse(fa, "p out2");
    const m4 = ProjectPartial{ .target = ProjectTarget{ .element = ElementReference{ .other = "out2" } } };
    try testing.expectEqualDeep(m4, r4.value.ok);
}

test "orthogonalPartialParser" {
    const fa = testing.failing_allocator;

    const r1 = try orthogonalPartialParser.parse(fa, "orthogonal (y=2x+1)");
    const l1 = inputs.Line{ .a = 1.0, .b = 2.0, .c = 1.0 };
    const m1 = OrthogonalPartial{ .target = ProjectTarget{ .line = l1 } };
    try testing.expectEqualDeep(m1, r1.value.ok);

    const r2 = try orthogonalPartialParser.parse(fa, "(orthogonal {(3,4)})");
    const gp2 = GeneralPoint{ .point = inputs.Point{ .x = 3.0, .y = 4.0 } };
    const m2 = OrthogonalPartial{ .target = ProjectTarget{ .point = gp2 } };
    try testing.expectEqualDeep(m2, r2.value.ok);

    const r3 = try orthogonalPartialParser.parse(fa, "o (end vec1)");
    const gp3 = GeneralPoint{ .end = ElementReference{ .other = "vec1" } };
    const m3 = OrthogonalPartial{ .target = ProjectTarget{ .point = gp3 } };
    try testing.expectEqualDeep(m3, r3.value.ok);

    const r4 = try orthogonalPartialParser.parse(fa, "o out2");
    const m4 = OrthogonalPartial{ .target = ProjectTarget{ .element = ElementReference{ .other = "out2" } } };
    try testing.expectEqualDeep(m4, r4.value.ok);
}

fn toTwoArgCombinator(_: std.mem.Allocator, res: []const u8) mecha.ConvertError!TwoArgCombinator {
    // "," is equivalent to "with": (op1 op2) x == (op1 x) with x
    if (std.mem.eql(u8, res, ",") or std.mem.eql(u8, res, "with")) return .with;
    return error.ConversionFailed;
}
const twoArgCombinatorParser =
    mecha.combine(.{ common.skipWhitespace, mecha.oneOf(.{ mecha.string("with"), mecha.string(",") }).asStr().convert(toTwoArgCombinator) });

test "twoArgCombinatorParser" {
    const fa = testing.failing_allocator;

    const r1 = try twoArgCombinatorParser.parse(fa, "with");
    try testing.expectEqual(.with, r1.value.ok);

    const r2 = try twoArgCombinatorParser.parse(fa, ",");
    try testing.expectEqual(.with, r2.value.ok);

    const r3 = try twoArgCombinatorParser.parse(fa, "rad");
    try testing.expectEqual(0, r3.index);
}

fn toRotatePartialUnion(_: std.mem.Allocator, res: rotatePartialParserRawP.T) mecha.ConvertError!OneArgFunctionPartial {
    const r = RotatePartial{ .elements = res };
    return OneArgFunctionPartial{ .rotate = r };
}
const rotatePartialUnionParser = rotatePartialParserRaw.convert(toRotatePartialUnion);
fn toScalePartialUnion(arena: std.mem.Allocator, res: scalePartialParserRawP.T) mecha.ConvertError!OneArgFunctionPartial {
    var args = try arena.alloc(ScaleArg, res.len);
    for (res, 0..) |v, i| {
        args[i] = ScaleArg{ .translation = v };
    }
    arena.free(res);
    const s = ScalePartial{ .elements = args };
    return OneArgFunctionPartial{ .scale = s };
}
const scalePartialUnionParser = scalePartialParserRaw.convert(toScalePartialUnion);
fn toAnchorPartialUnion(_: std.mem.Allocator, res: anytype) mecha.ConvertError!OneArgFunctionPartial {
    const p = AnchorPartial{ .point = res };
    return OneArgFunctionPartial{ .anchor = p };
}
const anchorPartialUnionParser = anchorPartialParserRaw.convert(toAnchorPartialUnion);
fn toMirrorPartialUnion(_: std.mem.Allocator, res: MirrorPartial) mecha.ConvertError!OneArgFunctionPartial {
    return OneArgFunctionPartial{ .mirror = res };
}
const mirrorPartialUnionParser = mirrorPartialParser.convert(toMirrorPartialUnion);
fn toProjectPartialUnion(_: std.mem.Allocator, res: ProjectPartial) mecha.ConvertError!OneArgFunctionPartial {
    return OneArgFunctionPartial{ .project = res };
}
const projectPartialUnionParser = projectPartialParser.convert(toProjectPartialUnion);

const orthogonalPartialParserRawInner = mecha.combine(.{
    common.skipWhitespace,
    mecha.oneOf(.{
        mecha.string("orthogonal"),
        mecha.string("o"),
    }).discard(),
    common.skipWhitespace,
    projectTargetParser,
});
const orthogonalPartialParserRawWithout = orthogonalPartialParserRawInner;
const orthogonalPartialParserRawWith = mecha.combine(.{
    common.skipOpenBracket,
    orthogonalPartialParserRawInner,
    common.skipCloseBracket,
});
const orthogonalPartialParserRaw = mecha.oneOf(.{
    orthogonalPartialParserRawWith,
    orthogonalPartialParserRawWithout,
});
const orthogonalPartialParserRawP = @TypeOf(orthogonalPartialParserRaw);
fn toOrthogonalPartial(_: std.mem.Allocator, res: orthogonalPartialParserRawP.T) mecha.ConvertError!OrthogonalPartial {
    return OrthogonalPartial{ .target = try res };
}
const orthogonalPartialParser = orthogonalPartialParserRaw.convert(toOrthogonalPartial);

fn toOrthogonalPartialUnion(_: std.mem.Allocator, res: OrthogonalPartial) mecha.ConvertError!OneArgFunctionPartial {
    return OneArgFunctionPartial{ .orthogonal = res };
}
const orthogonalPartialUnionParser = orthogonalPartialParser.convert(toOrthogonalPartialUnion);

const centerPartialParserRawInner = mecha.combine(.{
    common.skipWhitespace,
    mecha.oneOf(.{
        mecha.string("center"),
        mecha.string("c"),
    }).discard(),
    common.skipWhitespace,
});
const centerPartialParserRawWithout = centerPartialParserRawInner;
const centerPartialParserRawWith = mecha.combine(.{
    common.skipOpenBracket,
    centerPartialParserRawInner,
    common.skipCloseBracket,
});

const centerPartialParserRaw = mecha.oneOf(.{
    centerPartialParserRawWith,
    centerPartialParserRawWithout,
});
const centerPartialParserRawP = @TypeOf(centerPartialParserRaw);
fn toCenterPartial(_: std.mem.Allocator, _: centerPartialParserRawP.T) mecha.ConvertError!CenterPartial {
    return CenterPartial{};
}
const centerPartialParser = centerPartialParserRaw.convert(toCenterPartial);

fn toCenterPartialUnion(_: std.mem.Allocator, res: CenterPartial) mecha.ConvertError!OneArgFunctionPartial {
    return OneArgFunctionPartial{ .center = res };
}
const centerPartialUnionParser = centerPartialParser.convert(toCenterPartialUnion);
fn toShiftPartialUnion(_: std.mem.Allocator, res: ShiftPartial) mecha.ConvertError!OneArgFunctionPartial {
    return OneArgFunctionPartial{ .shift = res };
}
const shiftPartialUnionParser = shiftPartialParser.convert(toShiftPartialUnion);

test "centerPartialParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try centerPartialParser.parse(a, "center");
    try testing.expectEqual(CenterPartial{}, r1.value.ok);
    try testing.expectEqual(@as(usize, "center".len), r1.index);

    const r2 = try centerPartialParser.parse(a, " c ");
    try testing.expectEqual(CenterPartial{}, r2.value.ok);

    const r3 = try centerPartialParser.parse(a, "(center)");
    try testing.expectEqual(CenterPartial{}, r3.value.ok);
    try testing.expectEqual(@as(usize, "(center)".len), r3.index);

    const r4 = try centerPartialParser.parse(a, "(c)");
    try testing.expectEqual(CenterPartial{}, r4.value.ok);

    const r5 = try oneArgFunctionPartialParser.parse(a, "(c)");
    try testing.expectEqual(OneArgFunctionPartial{ .center = CenterPartial{} }, r5.value.ok);

    const r6 = try outputTransformationPairParser.parse(a, "(center) pt");
    try testing.expectEqual(@as(usize, "(center) pt".len), r6.index);
    try testing.expectEqual(OneArgFunctionPartial{ .center = CenterPartial{} }, r6.value.ok.operation.ops[0]);

    const r7 = try connectionParser.parse(a, "(pt) -> (center) pt");
    try testing.expectEqual(@as(usize, "(pt) -> (center) pt".len), r7.index);
    try testing.expectEqual(@as(usize, 1), r7.value.ok.transformationPairs.len);
    try testing.expectEqual(OneArgFunctionPartial{ .center = CenterPartial{} }, r7.value.ok.transformationPairs[0].operation.ops[0]);

    const r8 = try connectionParser.parse(a, "(pt) -> (c) pt");
    try testing.expectEqual(@as(usize, "(pt) -> (c) pt".len), r8.index);
    try testing.expectEqual(OneArgFunctionPartial{ .center = CenterPartial{} }, r8.value.ok.transformationPairs[0].operation.ops[0]);
}

const oneArgFunctionPartialParser = mecha.oneOf(.{
    anchorPartialUnionParser,
    rotatePartialUnionParser,
    shiftPartialUnionParser,
    scalePartialUnionParser,
    mirrorPartialUnionParser,
    projectPartialUnionParser,
    orthogonalPartialUnionParser,
    centerPartialUnionParser,
});

test "oneArgFunctionPartialParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try oneArgFunctionPartialParser.parse(a, "anchor (0% self)");
    const f1 = ElementFraction{ .fromStart = 0, .element = .self };
    const gp1 = GeneralPoint{ .fraction = f1 };
    const p1 = AnchorPartial{ .point = gp1 };
    const o1 = OneArgFunctionPartial{ .anchor = p1 };
    try testing.expectEqualDeep(o1, r1.value.ok);

    const r2 = try oneArgFunctionPartialParser.parse(a, "scale [[2,3]]");
    const v2 = inputs.Vector{ .x = 2.0, .y = 3.0 };
    const s2 = ScaleArg{ .translation = v2 };
    const o2 = OneArgFunctionPartial{ .scale = ScalePartial{ .elements = try a.dupe(ScaleArg, &[1]ScaleArg{s2}) } };
    try testing.expectEqualDeep(o2, r2.value.ok);

    const r3 = try oneArgFunctionPartialParser.parse(a, " rotate [0 around ( beg self) , -1234.9 a {(-12,2.1)} ]");
    const p3a = GeneralPoint{ .beginning = .self };
    const r3a = RotateArg{ .phi = 0.0, .point = p3a };
    const p3b = inputs.Point{ .x = -12.0, .y = 2.1 };
    const gp3 = GeneralPoint{ .point = p3b };
    const r3b = RotateArg{ .phi = -1234.9, .point = gp3 };
    const o3 = OneArgFunctionPartial{ .rotate = RotatePartial{ .elements = try a.dupe(RotateArg, &[2]RotateArg{ r3a, r3b }) } };
    try testing.expectEqualDeep(o3, r3.value.ok);

    const r4 = try oneArgFunctionPartialParser.parse(a, "(r [-120 a (10% self)])");
    const f4 = ElementFraction{ .fromStart = 10, .element = .self };
    const p4 = GeneralPoint{ .fraction = f4 };
    const r4a = RotateArg{ .phi = -120.0, .point = p4 };
    const o4 = OneArgFunctionPartial{ .rotate = RotatePartial{ .elements = try a.dupe(RotateArg, &[1]RotateArg{r4a}) } };
    try testing.expectEqualDeep(o4, r4.value.ok);

    const r5 = try oneArgFunctionPartialParser.parse(a, "(m (y=12x+1.1))");
    const l5 = inputs.Line{ .a = 1.0, .b = 12.0, .c = 1.1 };
    const m5 = MirrorPartial{ .target = .{ .line = l5 } };
    const o5 = OneArgFunctionPartial{ .mirror = m5 };
    try testing.expectEqualDeep(o5, r5.value.ok);
}

fn compositeToInside(arena: std.mem.Allocator, a: Composite) mecha.ConvertError!CompositeInside {
    const p = try arena.create(Composite);
    errdefer arena.destroy(p);
    p.* = a;
    return CompositeInside{ .inside = p };
}

fn compositeToNestedComposite(arena: std.mem.Allocator, a: Composite) mecha.ConvertError!CompositeInside {
    const p = try arena.create(Composite);
    errdefer arena.destroy(p);
    p.* = a;
    return CompositeInside{ .nestedComposite = p };
}

fn compositeInsideParserRef() mecha.Parser(CompositeInside) {
    return compositeInsideParser;
}

fn powerTineToCompositeInside(arena: std.mem.Allocator, args: anytype) mecha.ConvertError!CompositeInside {
    const compose = args[0];
    const times = args[1];
    if (times) |t| {
        if (t == 0) return error.ConversionFailed;
        const pc = try arena.create(PoweredCompose);
        pc.* = PoweredCompose{ .times = t, .compose = compose };
        return CompositeInside{ .power = pc };
    }
    // No power suffix - only take this branch if >= 2 ops? But compose.ops may be slice
    if (compose.ops.len >= 2) {
        const pc = try arena.create(PoweredCompose);
        pc.* = PoweredCompose{ .times = 1, .compose = compose };
        return CompositeInside{ .power = pc };
    }
    // single op, no suffix -> shouldn't happen here
    return error.ConversionFailed;
}

const compositeInsideParser = mecha.oneOf(.{
    mecha.combine(.{
        common.skipOpenBracket,
        composeParser,
        common.skipCloseBracket,
        powerSuffixParser,
    }).convert(powerTineToCompositeInside),
    oneArgFunctionPartialParser.map(struct {
        fn toStop(a: OneArgFunctionPartial) CompositeInside {
            return CompositeInside{ .stop = a };
        }
    }.toStop),
    mecha.combine(.{
        common.skipOpenBracket,
        mecha.ref(compositeParserRef),
        common.skipCloseBracket,
    }).convert(compositeToInside),
    mecha.combine(.{
        common.skipOpenBracket,
        mecha.ref(compositeParserRef),
        common.skipCloseBracket,
    }).convert(compositeToNestedComposite),
});

fn compositeParserRef() mecha.Parser(Composite) {
    return compositeParser;
}

fn parseTrainInner(arena: std.mem.Allocator, args: anytype) mecha.ConvertError!*Train {
    const left = args[0];
    const middle = args[1];
    const right = args[2];
    const train = try arena.create(Train);
    errdefer arena.destroy(train);
    train.* = Train{ .left = left, .middle = middle, .right = right };
    return train;
}

const trainParserInner = mecha.combine(.{
    mecha.ref(compositeInsideParserRef),
    common.skipWhitespace,
    twoArgCombinatorParser,
    common.skipWhitespace,
    mecha.ref(compositeInsideParserRef),
}).convert(parseTrainInner);

fn parseHookInner(arena: std.mem.Allocator, args: anytype) mecha.ConvertError!*Hook {
    const combinator = args[0];
    const right = args[1];
    const hook = try arena.create(Hook);
    errdefer arena.destroy(hook);
    hook.* = Hook{ .combinator = combinator, .right = right };
    return hook;
}

const hookParserInner = mecha.combine(.{
    twoArgCombinatorParser,
    common.skipWhitespace,
    mecha.ref(compositeInsideParserRef),
}).convert(parseHookInner);

const compositeParser = mecha.oneOf(.{
    trainParserInner.map(struct {
        fn toTrain(t: *Train) Composite {
            return Composite{ .train = t };
        }
    }.toTrain),
    hookParserInner.map(struct {
        fn toHook(h: *Hook) Composite {
            return Composite{ .hook = h };
        }
    }.toHook),
});

fn parseTrain(_: std.mem.Allocator, t: *Train) mecha.ConvertError!Train {
    return t.*;
}

const trainParser = mecha.combine(.{
    common.skipOpenBracket,
    trainParserInner,
    common.skipCloseBracket,
}).convert(parseTrain);

fn parseHook(_: std.mem.Allocator, h: *Hook) mecha.ConvertError!Hook {
    return h.*;
}

const hookParser = mecha.combine(.{
    common.skipOpenBracket,
    hookParserInner,
    common.skipCloseBracket,
}).convert(parseHook);

test "hookParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try hookParser.parse(a, "(with (anchor (0% self)))");
    const f1 = ElementFraction{ .fromStart = 0, .element = .self };
    const gp1 = GeneralPoint{ .fraction = f1 };
    const p1 = AnchorPartial{ .point = gp1 };
    const o1 = OneArgFunctionPartial{ .anchor = p1 };
    const h1 = Hook{ .combinator = .with, .right = CompositeInside{ .stop = o1 } };
    try testing.expectEqualDeep(h1, r1.value.ok);

    const r2 = try hookParser.parse(a, "(, (scale [[2,3]]))");
    const v2 = inputs.Vector{ .x = 2.0, .y = 3.0 };
    const s2 = ScaleArg{ .translation = v2 };
    const alloc2 = try a.dupe(ScaleArg, &[1]ScaleArg{s2});
    const o2 = OneArgFunctionPartial{ .scale = ScalePartial{ .elements = alloc2 } };
    const h2 = Hook{ .combinator = .with, .right = CompositeInside{ .stop = o2 } };
    try testing.expectEqualDeep(h2, r2.value.ok);
}

test "trainParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try trainParser.parse(a, "((anchor (0% self)) with (anchor {(-12,2.1)}))");
    const f1 = ElementFraction{ .fromStart = 0, .element = .self };
    const gp1a = GeneralPoint{ .fraction = f1 };
    const p1a = AnchorPartial{ .point = gp1a };
    const o1a = OneArgFunctionPartial{ .anchor = p1a };

    const p1b_point = inputs.Point{ .x = -12.0, .y = 2.1 };
    const gp1b = GeneralPoint{ .point = p1b_point };
    const p1b = AnchorPartial{ .point = gp1b };
    const o1b = OneArgFunctionPartial{ .anchor = p1b };

    const t1 = Train{ .left = CompositeInside{ .stop = o1a }, .middle = .with, .right = CompositeInside{ .stop = o1b } };
    try testing.expectEqualDeep(t1, r1.value.ok);

    const r2 = try trainParser.parse(a, "((r [-120 a (10% self)]) with (anchor {(-12,2.1)}))");

    const f2 = ElementFraction{ .fromStart = 10, .element = .self };
    const p2 = GeneralPoint{ .fraction = f2 };
    const r2a = RotateArg{ .phi = -120.0, .point = p2 };
    const alloc2 = try a.dupe(RotateArg, &[1]RotateArg{r2a});
    const o2a = OneArgFunctionPartial{ .rotate = RotatePartial{ .elements = alloc2 } };

    const p2b_point = inputs.Point{ .x = -12.0, .y = 2.1 };
    const gp2b = GeneralPoint{ .point = p2b_point };
    const p2b = AnchorPartial{ .point = gp2b };
    const o2b = OneArgFunctionPartial{ .anchor = p2b };

    const t2 = Train{ .left = CompositeInside{ .stop = o2a }, .middle = .with, .right = CompositeInside{ .stop = o2b } };
    try testing.expectEqualDeep(t2, r2.value.ok);

    //
    const r3 = try trainParser.parse(a, "((, (scale [[2,3]])) with (anchor {(-12,2.1)}))");

    const v3 = inputs.Vector{ .x = 2.0, .y = 3.0 };
    const s3 = ScaleArg{ .translation = v3 };
    const alloc3 = try a.dupe(ScaleArg, &[1]ScaleArg{s3});
    const o3 = OneArgFunctionPartial{ .scale = ScalePartial{ .elements = alloc3 } };
    const h3 = Hook{ .combinator = .with, .right = CompositeInside{ .stop = o3 } };

    const p3b_point = inputs.Point{ .x = -12.0, .y = 2.1 };
    const gp3b = GeneralPoint{ .point = p3b_point };
    const p3b = AnchorPartial{ .point = gp3b };
    const o3b = OneArgFunctionPartial{ .anchor = p3b };

    const t3 = Train{ .left = CompositeInside{ .inside = &Composite{ .hook = &h3 } }, .middle = .with, .right = CompositeInside{ .stop = o3b } };
    try testing.expectEqualDeep(t3, r3.value.ok);

    // The comma is a two-arg combinator equivalent to "with", usable as the middle of a train:
    // ((r [90 a (0% self)]) , (scale [[2,3]]))
    const r4 = try trainParser.parse(a, "((r [90 a (0% self)]) , (scale [[2,3]]))");

    const f4 = ElementFraction{ .fromStart = 0, .element = .self };
    const r4a = RotateArg{ .phi = 90.0, .point = GeneralPoint{ .fraction = f4 } };
    const alloc4a = try a.dupe(RotateArg, &[1]RotateArg{r4a});
    const o4a = OneArgFunctionPartial{ .rotate = RotatePartial{ .elements = alloc4a } };

    const v4 = inputs.Vector{ .x = 2.0, .y = 3.0 };
    const s4 = ScaleArg{ .translation = v4 };
    const alloc4b = try a.dupe(ScaleArg, &[1]ScaleArg{s4});
    const o4b = OneArgFunctionPartial{ .scale = ScalePartial{ .elements = alloc4b } };

    const t4 = Train{ .left = CompositeInside{ .stop = o4a }, .middle = .with, .right = CompositeInside{ .stop = o4b } };
    try testing.expectEqualDeep(t4, r4.value.ok);

    // Left tine can itself be a train:
    // ((anchor {(0,0)} with (anchor {(1,0)}) with (scale [[2,3]]))
    const r5 = try trainParser.parse(a, "((anchor {(0,0)} with anchor {(1,0)}) with (scale [[2,3]]))");
    try testing.expect(r5.value.ok.left == .inside);
    try testing.expect(std.meta.activeTag(r5.value.ok.left.inside.*) == .train);
    try testing.expectEqual(TwoArgCombinator.with, r5.value.ok.middle);
    try testing.expect(r5.value.ok.right == .stop);
    try testing.expect(r5.value.ok.right.stop == .scale);
}

// A single item of an `&` (compose) expression. A plain operation is an item
// with one op applied once. A powered group `(op1 & op2 & ...)^:n` is an item
// whose ops are applied `n` times. `toCompose` unwraps every item by appending
// its ops `times` times, so `power` becomes an ordinary repetition of ops.
const ComposeItem = struct {
    ops: []const OneArgFunctionPartial,
    times: u32,
};

fn toComposeItemFromOp(arena: std.mem.Allocator, op: OneArgFunctionPartial) mecha.ConvertError!ComposeItem {
    const ops = try arena.alloc(OneArgFunctionPartial, 1);
    ops[0] = op;
    return ComposeItem{ .ops = ops, .times = 1 };
}
const composeItemOpParser = oneArgFunctionPartialParser.convert(toComposeItemFromOp);

fn composeParserRef() mecha.Parser(Compose) {
    return composeParser;
}

fn toComposeItemFromPowered(arena: std.mem.Allocator, args: anytype) mecha.ConvertError!ComposeItem {
    _ = arena;
    const compose: Compose = args[0];
    const times: u32 = args[1] orelse 1;
    if (times == 0) return error.ConversionFailed;
    return ComposeItem{ .ops = compose.ops, .times = times };
}
const composeItemPoweredParser = mecha.combine(.{
    mecha.ref(composeParserRef),
    powerSuffixParser,
}).convert(toComposeItemFromPowered);

const composeItemParser = mecha.oneOf(.{
    composeItemPoweredParser,
    composeItemOpParser,
});

const composePartialItemParserRaw = mecha.combine(.{
    common.skipWhitespace,
    mecha.ascii.char('&').discard(),
    common.skipWhitespace,
    composeItemParser,
});
const many_composePartialItemParserRaw = mecha.many(composePartialItemParserRaw, .{ .min = 0 });
const composeParserRaw = mecha.combine(.{
    common.skipOpenBracket,
    composeItemParser,
    many_composePartialItemParserRaw,
    common.skipCloseBracket,
});
const composeParserRawP = @TypeOf(composeParserRaw);
fn toCompose(arena: std.mem.Allocator, args: composeParserRawP.T) mecha.ConvertError!Compose {
    var total: usize = args[0].times;
    for (args[1]) |item| total += item.times;

    const ops = try arena.alloc(OneArgFunctionPartial, total);
    var k: usize = 0;
    for (0..args[0].times) |_| {
        for (args[0].ops) |op| {
            ops[k] = op;
            k += 1;
        }
    }
    for (args[1]) |item| {
        for (0..item.times) |_| {
            for (item.ops) |op| {
                ops[k] = op;
                k += 1;
            }
        }
    }
    return Compose{ .ops = ops };
}
const composeParser = composeParserRaw.convert(toCompose);

test "composeParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try composeParser.parse(a, "(anchor (0% self) & scale [[2,3]])");

    const f1 = ElementFraction{ .fromStart = 0, .element = .self };
    const gp1 = GeneralPoint{ .fraction = f1 };
    const p1 = AnchorPartial{ .point = gp1 };
    const o1 = OneArgFunctionPartial{ .anchor = p1 };
    const v2 = inputs.Vector{ .x = 2.0, .y = 3.0 };
    const s2 = ScaleArg{ .translation = v2 };
    const alloc2 = try a.dupe(ScaleArg, &[1]ScaleArg{s2});
    const o2 = OneArgFunctionPartial{ .scale = ScalePartial{ .elements = alloc2 } };

    const c1 = Compose{ .ops = &[2]OneArgFunctionPartial{ o1, o2 } };
    try testing.expectEqualDeep(c1, r1.value.ok);

    const r2 = try composeParser.parse(a, "(a {(1,2)} & scale [[2,3]] & r [-120 a (10% self)])");
    try testing.expectEqual(@as(usize, 3), r2.value.ok.ops.len);
}

test "composeParser unwraps powered groups" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const rot = OneArgFunctionPartial{ .rotate = .{ .elements = &[_]RotateArg{
        .{ .phi = 90.0, .point = .{ .point = .{ .x = 0.0, .y = 0.0 } } },
    } } };
    const anchor = OneArgFunctionPartial{ .anchor = .{ .point = .{ .point = .{ .x = 1.0, .y = 1.0 } } } };

    const r1 = try composeParser.parse(a, "((r [90 a {(0,0)}])^:3 & a {(1,1)})");
    try testing.expectEqual(@as(usize, 4), r1.value.ok.ops.len);
    try testing.expectEqualDeep(rot, r1.value.ok.ops[0]);
    try testing.expectEqualDeep(rot, r1.value.ok.ops[1]);
    try testing.expectEqualDeep(rot, r1.value.ok.ops[2]);
    try testing.expectEqualDeep(anchor, r1.value.ok.ops[3]);

    const anchor2 = OneArgFunctionPartial{ .anchor = .{ .point = .{ .point = .{ .x = 2.0, .y = 2.0 } } } };
    const r2 = try composeParser.parse(a, "(a {(1,1)} & (r [90 a {(0,0)}])^:2 & a {(2,2)})");
    try testing.expectEqual(@as(usize, 4), r2.value.ok.ops.len);
    try testing.expectEqualDeep(anchor, r2.value.ok.ops[0]);
    try testing.expectEqualDeep(rot, r2.value.ok.ops[1]);
    try testing.expectEqualDeep(rot, r2.value.ok.ops[2]);
    try testing.expectEqualDeep(anchor2, r2.value.ok.ops[3]);

    // `^:0` is not a valid power: the suffix is rejected, which leaves `^:0`
    // unconsumed and makes the whole expression unparseable.
    const bad = try composeParser.parse(a, "((r [90 a {(0,0)}])^:0 & a {(1,1)})");
    try testing.expect(bad.value == .err);
}

//Handling the mapping of the name of output to the transformation of it
pub const PoweredCompose = struct {
    times: u32,
    compose: Compose,
};

/// One drawable polygon state in Cartesian coordinates. `rings` preserves the
/// input ring boundaries; operations such as `center` may replace them with a
/// single one-point ring.
pub const PolygonStep = struct {
    rings: []const []const inputs.Point,
};

pub const OutputTransformationPair = struct {
    outputName: []const u8,
    operation: Compose,
    composite: ?Composite = null,
    power: ?u32 = null,
    /// Explicit polygon geometry corresponding to `operation.ops`. Keeping this
    /// beside the generic anchors avoids reconstructing rings by counting them.
    polygonSteps: ?[]const PolygonStep = null,
};

const outputNameStrParser = mecha.many(outputCharacterParser, .{ .collect = true, .min = 1 }).asStr();
const powerSuffixParser = mecha.combine(.{
    common.skipCaretColon,
    mecha.convert(common.integer.asStr(), struct {
        fn toU32(_: std.mem.Allocator, s: []const u8) mecha.ConvertError!u32 {
            const n = std.fmt.parseInt(u32, s, 10) catch return error.ConversionFailed;
            if (n == 0) return error.ConversionFailed;
            return n;
        }
    }.toU32),
}).opt();
const outputTransformationPairParserRaw = mecha.combine(.{
    composeParser,
    powerSuffixParser,
    common.skipWhitespace,
    outputNameStrParser,
});
const outputTransformationPairParserRawP = @TypeOf(outputTransformationPairParserRaw);
fn toOutputTransformationPair(_: std.mem.Allocator, args: outputTransformationPairParserRawP.T) mecha.ConvertError!OutputTransformationPair {
    return OutputTransformationPair{
        .outputName = args[2],
        .operation = args[0],
        .power = args[1],
    };
}
const outputTransformationPairSingleOpParserRaw = mecha.combine(.{
    oneArgFunctionPartialParser,
    powerSuffixParser,
    common.skipWhitespace,
    outputNameStrParser,
});
const outputTransformationPairSingleOpParserRawP = @TypeOf(outputTransformationPairSingleOpParserRaw);
fn toOutputTransformationPairSingleOp(arena: std.mem.Allocator, args: outputTransformationPairSingleOpParserRawP.T) mecha.ConvertError!OutputTransformationPair {
    const ops = try arena.alloc(OneArgFunctionPartial, 1);
    ops[0] = args[0];
    return OutputTransformationPair{
        .outputName = args[2],
        .operation = Compose{ .ops = ops },
        .power = args[1],
    };
}
const outputTransformationPairCompositeParserRaw = mecha.combine(.{
    common.skipOpenBracket,
    compositeParser,
    common.skipCloseBracket,
    powerSuffixParser,
    common.skipWhitespace,
    outputNameStrParser,
});
const outputTransformationPairCompositeParserRawP = @TypeOf(outputTransformationPairCompositeParserRaw);
fn toOutputTransformationPairComposite(_: std.mem.Allocator, args: outputTransformationPairCompositeParserRawP.T) mecha.ConvertError!OutputTransformationPair {
    return OutputTransformationPair{
        .outputName = args[2],
        .operation = Compose{ .ops = &.{} },
        .composite = args[0],
        .power = args[1],
    };
}
const outputTransformationPairParser = mecha.oneOf(.{
    outputTransformationPairCompositeParserRaw.convert(toOutputTransformationPairComposite),
    outputTransformationPairParserRaw.convert(toOutputTransformationPair),
    outputTransformationPairSingleOpParserRaw.convert(toOutputTransformationPairSingleOp),
});

test "outputTransformationPairParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try outputTransformationPairParser.parse(a, "(anchor (0% self)) out");

    const f1 = ElementFraction{ .fromStart = 0, .element = .self };
    const gp1 = GeneralPoint{ .fraction = f1 };
    const p1 = AnchorPartial{ .point = gp1 };
    const o1 = OneArgFunctionPartial{ .anchor = p1 };
    const c1 = Compose{ .ops = &[1]OneArgFunctionPartial{o1} };

    const out1 = OutputTransformationPair{
        .outputName = "out",
        .operation = c1,
    };
    try testing.expectEqualDeep(out1, r1.value.ok);

    const r2 = try outputTransformationPairParser.parse(a, "(anchor {(1,2)} & scale [[2,3]]) out1");

    const pt2 = inputs.Point{ .x = 1.0, .y = 2 };
    const gp2 = GeneralPoint{ .point = pt2 };
    const p2 = AnchorPartial{ .point = gp2 };
    const o2a = OneArgFunctionPartial{ .anchor = p2 };
    const v2 = inputs.Vector{ .x = 2.0, .y = 3.0 };
    const s2 = ScaleArg{ .translation = v2 };
    const alloc2 = try a.dupe(ScaleArg, &[1]ScaleArg{s2});
    const o2b = OneArgFunctionPartial{ .scale = ScalePartial{ .elements = alloc2 } };
    const c2 = Compose{ .ops = &[2]OneArgFunctionPartial{ o2a, o2b } };

    const out2 = OutputTransformationPair{
        .outputName = "out1",
        .operation = c2,
    };
    try testing.expectEqualDeep(out2, r2.value.ok);
}

test "outputTransformationPairParser power kept in AST" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try outputTransformationPairParser.parse(a, "(anchor {(1,2)} & scale [[2,3]])^:3 out1");
    try testing.expectEqualStrings("out1", r1.value.ok.outputName);
    try testing.expectEqual(@as(?u32, 3), r1.value.ok.power);
    try testing.expectEqual(@as(usize, 2), r1.value.ok.operation.ops.len);
    try testing.expect(r1.value.ok.composite == null);

    const r2 = try outputTransformationPairParser.parse(a, "(anchor {(1,2)}) out1");
    try testing.expectEqual(@as(?u32, null), r2.value.ok.power);

    const r3 = try outputTransformationPairParser.parse(a, "anchor {(1,2)}^:2 out1");
    try testing.expectEqual(@as(?u32, 2), r3.value.ok.power);
    try testing.expectEqual(@as(usize, 1), r3.value.ok.operation.ops.len);

    const bad = try outputTransformationPairParser.parse(a, "(anchor {(1,2)})^:0 out1");
    try testing.expect(bad.value == .err);
}

test "unwrapPairPower expands power into repeated ops" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const rot = OneArgFunctionPartial{ .rotate = .{ .elements = &[_]RotateArg{
        .{ .phi = 90.0, .point = .{ .point = .{ .x = 0.0, .y = 0.0 } } },
    } } };
    const anchor = OneArgFunctionPartial{ .anchor = .{ .point = .{ .point = .{ .x = 1.0, .y = 1.0 } } } };
    const base_ops = [_]OneArgFunctionPartial{ rot, anchor };

    const pair = OutputTransformationPair{
        .outputName = "out",
        .operation = .{ .ops = &base_ops },
        .power = 3,
    };
    const conn = OutputsValidated{ .transformationPairs = &[_]OutputTransformationPair{pair} };

    const unwrapped = try unwrapPairPower(a, conn);
    const got = unwrapped.transformationPairs[0].operation.ops;
    try testing.expectEqual(@as(usize, 6), got.len);
    try testing.expect(unwrapped.transformationPairs[0].power == null);
    for (0..3) |rep| {
        try testing.expectEqualDeep(rot, got[rep * 2]);
        try testing.expectEqualDeep(anchor, got[rep * 2 + 1]);
    }
    try testing.expectEqualStrings("out", unwrapped.transformationPairs[0].outputName);
}

test "pair power unwrapping matches manual unrolling through toExplicitPoint" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const powered = try connectionParser.parse(a, "(out) -> (r [90 a {(0,0)}] & a {(1,1)})^:3 out");
    const unrolled = try connectionParser.parse(
        a,
        "(out) -> (r [90 a {(0,0)}] & a {(1,1)} & r [90 a {(0,0)}] & a {(1,1)} & r [90 a {(0,0)}] & a {(1,1)}) out",
    );

    const powered_conn = try validateConnection(a, 1, powered.value.ok);
    const unrolled_conn = try validateConnection(a, 1, unrolled.value.ok);

    const vector = inputs.InputElement{ .vector = .{ .x = 0.0, .y = 0.5 } };
    const row = inputs.InputElementRow{ .row = &[_]inputs.InputElement{vector} };
    const inp = inputs.Inputs{ .input = &[_]inputs.InputElementRow{row} };

    const powered_exp = try toExplicitPoint(a, inp, powered_conn, .fixed, .last, 0, .xy);
    const unrolled_exp = try toExplicitPoint(a, inp, unrolled_conn, .fixed, .last, 0, .xy);

    try testing.expectEqual(unrolled_exp.transformationPairs.len, powered_exp.transformationPairs.len);
    try testing.expectEqualDeep(unrolled_exp.transformationPairs, powered_exp.transformationPairs);
}

test "outputTransformationPairParser composite hook with comma" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try outputTransformationPairParser.parse(a, "(, (rotate [90 a (0% self)])) out");

    const f1 = ElementFraction{ .fromStart = 0, .element = .self };
    const gp1 = GeneralPoint{ .fraction = f1 };
    const r1a = RotateArg{ .phi = 90.0, .point = gp1 };
    const rot = OneArgFunctionPartial{ .rotate = RotatePartial{ .elements = try a.dupe(RotateArg, &[1]RotateArg{r1a}) } };
    const h1 = Hook{ .combinator = .with, .right = CompositeInside{ .stop = rot } };
    const exp1 = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{ .ops = &.{} },
        .composite = Composite{ .hook = &h1 },
    };
    try testing.expectEqualDeep(exp1, r1.value.ok);
}

test "connectionParser bare composite form" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try connectionParser.parse(a, "(, (rotate [90 a (0% self)])) out");

    try testing.expectEqual(@as(usize, 1), r1.value.ok.outputs.len);
    try testing.expectEqualStrings("out", r1.value.ok.outputs[0].name);
    try testing.expectEqual(@as(usize, 1), r1.value.ok.transformationPairs.len);
    const pair = r1.value.ok.transformationPairs[0];
    try testing.expectEqualStrings("out", pair.outputName);
    try testing.expect(pair.composite != null);
    try testing.expect(std.meta.activeTag(pair.composite.?) == .hook);
    try testing.expectEqual(TwoArgCombinator.with, pair.composite.?.hook.combinator);
    try testing.expect(pair.composite.?.hook.right == .stop);
}

test "rotatedString serializes a composite pair" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try connectionParser.parse(a, "(out) -> (, (rotate [90 a (0% self)])) out");
    const str = try rotatedString(a, r1.value.ok, 1);
    try testing.expectEqualStrings("(out) -> ((with r [90.0 a (0% self)]) out)", str);
}

pub const TextOutput = struct {
    item: Text.TextItem,
    ops: ?[]const OneArgFunctionPartial = null,
};

pub const AxisOutput = struct {
    item: Axis.AxisItem,
    from: inputs.Point,
    to: inputs.Point,
};

//Raw, pre-validation result of parsing the connection
pub const Connection = struct {
    outputs: []const Output,
    transformationPairs: []const OutputTransformationPair,
    textOutputs: []const TextOutput,
    axisOutputs: []const AxisOutput,
};

const TextTransformed = struct {
    item: Text.TextItem,
    operation: Compose,
};

const OutputItem = union(enum) {
    transformation: OutputTransformationPair,
    text: Text.TextItem,
    textTransformed: TextTransformed,
    axis: AxisOutput,
};

const textTransformationPairParserRaw = mecha.combine(.{
    composeParser,
    common.skipWhitespace,
    Text.textItemParser,
});
const textTransformationPairParser = textTransformationPairParserRaw.convert(struct {
    fn toTransformed(_: std.mem.Allocator, res: anytype) mecha.ConvertError!TextTransformed {
        return TextTransformed{ .operation = res[0], .item = res[1] };
    }
}.toTransformed);

const pointInBraceParser = mecha.combine(.{
    common.skipOpenBrace,
    inputs.pointParser,
    common.skipCloseBrace,
});

const axisFromToParserRaw = mecha.combine(.{
    common.skipWhitespace,
    mecha.oneOf(.{ mecha.string("fromTo"), mecha.string("ft") }).discard(),
    common.skipWhitespace,
    pointInBraceParser,
    pointInBraceParser,
});

const axisOutputParserRaw = mecha.combine(.{
    axisFromToParserRaw,
    common.skipWhitespace,
    Axis.axisItemParser,
});
const axisOutputParser = axisOutputParserRaw.convert(struct {
    fn toOutput(_: std.mem.Allocator, res: anytype) mecha.ConvertError!AxisOutput {
        return AxisOutput{
            .from = res[0][0],
            .to = res[0][1],
            .item = res[1],
        };
    }
}.toOutput);

const outputItemParser = mecha.oneOf(.{
    textTransformationPairParser.map(struct {
        fn toItem(tt: TextTransformed) mecha.ConvertError!OutputItem {
            return OutputItem{ .textTransformed = tt };
        }
    }.toItem),
    axisOutputParser.map(struct {
        fn toItem(ao: AxisOutput) mecha.ConvertError!OutputItem {
            return OutputItem{ .axis = ao };
        }
    }.toItem),
    outputTransformationPairParser.map(struct {
        fn toItem(pair: OutputTransformationPair) mecha.ConvertError!OutputItem {
            return OutputItem{ .transformation = pair };
        }
    }.toItem),
    Text.textItemParser.map(struct {
        fn toItem(item: Text.TextItem) mecha.ConvertError!OutputItem {
            return OutputItem{ .text = item };
        }
    }.toItem),
    outputNameStrParser.map(struct {
        const identityOps = [_]OneArgFunctionPartial{.{ .none = {} }};
        fn toIdentityItem(name: []const u8) mecha.ConvertError!OutputItem {
            return OutputItem{ .transformation = OutputTransformationPair{
                .outputName = name,
                .operation = Compose{ .ops = &identityOps },
            } };
        }
    }.toIdentityItem),
});

const outputItemsSeparatorParser = mecha.combine(.{common.skipComma});
const outputItemsParser = mecha.many(outputItemParser, .{ .collect = true, .separator = outputItemsSeparatorParser });
const outputItemsWithBracketsParser = mecha.combine(.{
    common.skipOpenBracket,
    outputItemsParser,
    common.skipCloseBracket,
});
const connectionParserRawSingle = mecha.combine(.{
    outputsParser,
    common.skipWhitespace,
    common.skipArrow,
    common.skipWhitespace,
    outputTransformationPairParser,
}).convert(struct {
    fn toSingle(arena: std.mem.Allocator, args: anytype) mecha.ConvertError!Connection {
        var arr = try arena.alloc(OutputTransformationPair, 1);
        arr[0] = args[1];
        return Connection{
            .outputs = args[0],
            .transformationPairs = arr,
            .textOutputs = &.{},
            .axisOutputs = &.{},
        };
    }
}.toSingle);
const connectionParserRawMultiple = mecha.combine(.{
    outputsParser,
    common.skipWhitespace,
    common.skipArrow,
    common.skipWhitespace,
    outputItemsWithBracketsParser,
}).convert(struct {
    fn toMultiple(arena: std.mem.Allocator, args: anytype) mecha.ConvertError!Connection {
        const items = args[1];
        var pairs = std.ArrayList(OutputTransformationPair).empty;
        var texts = std.ArrayList(TextOutput).empty;
        var axes = std.ArrayList(AxisOutput).empty;
        for (items) |item| {
            const unwrapped = try item;
            switch (unwrapped) {
                .transformation => |p| try pairs.append(arena, p),
                .text => |t| try texts.append(arena, TextOutput{ .item = t }),
                .textTransformed => |tt| try texts.append(arena, TextOutput{ .item = tt.item, .ops = tt.operation.ops }),
                .axis => |a| try axes.append(arena, a),
            }
        }
        arena.free(items);
        return Connection{
            .outputs = args[0],
            .transformationPairs = try pairs.toOwnedSlice(arena),
            .textOutputs = try texts.toOwnedSlice(arena),
            .axisOutputs = try axes.toOwnedSlice(arena),
        };
    }
}.toMultiple);
const identityTransformationParser = outputNameStrParser.convert(struct {
    fn toIdentityTransformation(arena: std.mem.Allocator, name: []const u8) mecha.ConvertError!OutputTransformationPair {
        const identityOp = OneArgFunctionPartial{ .none = {} };
        const ops = try arena.alloc(OneArgFunctionPartial, 1);
        ops[0] = identityOp;
        return OutputTransformationPair{
            .outputName = name,
            .operation = Compose{ .ops = ops },
        };
    }
}.toIdentityTransformation);
const connectionParserRawIdentity = mecha.combine(.{
    outputsParser,
    common.skipWhitespace,
    common.skipArrow,
    common.skipWhitespace,
    identityTransformationParser,
}).convert(struct {
    fn toIdentity(arena: std.mem.Allocator, args: anytype) mecha.ConvertError!Connection {
        var arr = try arena.alloc(OutputTransformationPair, 1);
        arr[0] = args[1];
        return Connection{
            .outputs = args[0],
            .transformationPairs = arr,
            .textOutputs = &.{},
            .axisOutputs = &.{},
        };
    }
}.toIdentity);
const identityTransformationMultipleParserRaw = mecha.combine(.{
    common.skipOpenBracket,
    mecha.many(outputNameStrParser, .{ .collect = true, .separator = outputSeparatorParser }),
    common.skipCloseBracket,
});
const identityTransformationMultipleParserRawP = @TypeOf(identityTransformationMultipleParserRaw);
fn toIdentityTransformationMultiple(arena: std.mem.Allocator, names: identityTransformationMultipleParserRawP.T) mecha.ConvertError![]OutputTransformationPair {
    var arr = try arena.alloc(OutputTransformationPair, names.len);
    for (names, 0..) |name, i| {
        const identityOp = OneArgFunctionPartial{ .none = {} };
        const ops = try arena.alloc(OneArgFunctionPartial, 1);
        ops[0] = identityOp;
        arr[i] = OutputTransformationPair{
            .outputName = name,
            .operation = Compose{ .ops = ops },
        };
    }
    arena.free(names);
    return arr;
}
const identityTransformationMultipleParser = identityTransformationMultipleParserRaw.convert(toIdentityTransformationMultiple);
const connectionParserRawIdentityMultiple = mecha.combine(.{
    outputsParser,
    common.skipWhitespace,
    common.skipArrow,
    common.skipWhitespace,
    identityTransformationMultipleParser,
}).convert(struct {
    fn toIdentityMultiple(_: std.mem.Allocator, args: anytype) mecha.ConvertError!Connection {
        return Connection{
            .outputs = args[0],
            .transformationPairs = args[1],
            .textOutputs = &.{},
            .axisOutputs = &.{},
        };
    }
}.toIdentityMultiple);
const endOfInputParser = mecha.Parser(void){
    .parse = struct {
        fn parse(_: std.mem.Allocator, str: []const u8) mecha.Error!mecha.Result(void) {
            if (str.len == 0) return mecha.Result(void).ok(0, {});
            return mecha.Result(void).err(0);
        }
    }.parse,
};
// A single transformation pair that must consume the whole input. This is tried
// first so that a single-pair expression like `(pt) -> (center) pt` is not
// mis-parsed as an items-list (e.g. `(center)` matching the bare identity name
// `center`) by `connectionParserRawMultiple`.
const connectionParserRawSingleFull = mecha.combine(.{
    connectionParserRawSingle,
    endOfInputParser,
});
const connectionParserRawBareComposite = mecha.combine(.{
    outputTransformationPairCompositeParserRaw.convert(toOutputTransformationPairComposite),
    endOfInputParser,
}).convert(struct {
    fn toBare(arena: std.mem.Allocator, pair: OutputTransformationPair) mecha.ConvertError!Connection {
        var arr = try arena.alloc(OutputTransformationPair, 1);
        arr[0] = pair;
        var outs = try arena.alloc(Output, 1);
        outs[0] = Output{ .name = pair.outputName };
        return Connection{
            .outputs = outs,
            .transformationPairs = arr,
            .textOutputs = &.{},
            .axisOutputs = &.{},
        };
    }
}.toBare);
pub const connectionParser = mecha.oneOf(.{
    connectionParserRawBareComposite,
    connectionParserRawSingleFull,
    connectionParserRawMultiple,
    connectionParserRawIdentityMultiple,
    connectionParserRawIdentity,
});

test "connectionParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try connectionParser.parse(a, "(out) -> (anchor (0% self)) out");

    const f1 = ElementFraction{ .fromStart = 0, .element = .self };
    const gpa1 = GeneralPoint{ .fraction = f1 };
    const ap1 = AnchorPartial{ .point = gpa1 };
    const of1 = OneArgFunctionPartial{ .anchor = ap1 };
    const c1 = Compose{ .ops = &[1]OneArgFunctionPartial{of1} };

    const tp1 = OutputTransformationPair{
        .outputName = "out",
        .operation = c1,
    };
    const out1 = Output{ .name = &[_]u8{ 'o', 'u', 't' } };
    const exp1 = Connection{
        .outputs = &[1]Output{out1},
        .transformationPairs = &[1]OutputTransformationPair{tp1},
        .textOutputs = &.{},
        .axisOutputs = &.{},
    };
    try testing.expectEqualDeep(exp1, r1.value.ok);

    const r2 = try connectionParser.parse(a, "(out1, out2) -> ( (anchor (30% self)) out1, (anchor {(1,2)} & scale [[2,3]]) out2 )");

    const f2a = ElementFraction{ .fromStart = 30, .element = .self };
    const gpa2a = GeneralPoint{ .fraction = f2a };
    const ap2a = AnchorPartial{ .point = gpa2a };
    const of2a = OneArgFunctionPartial{ .anchor = ap2a };
    const c2a = Compose{ .ops = &[1]OneArgFunctionPartial{of2a} };
    const tp2a = OutputTransformationPair{
        .outputName = "out1",
        .operation = c2a,
    };

    const pt2b = inputs.Point{ .x = 1.0, .y = 2 };
    const gpa2b = GeneralPoint{ .point = pt2b };
    const ap2b = AnchorPartial{ .point = gpa2b };
    const of2b_first = OneArgFunctionPartial{ .anchor = ap2b };
    const v2b = inputs.Vector{ .x = 2.0, .y = 3.0 };
    const s2b = ScaleArg{ .translation = v2b };
    const alloc2b = try a.dupe(ScaleArg, &[1]ScaleArg{s2b});
    const of2b_second = OneArgFunctionPartial{ .scale = ScalePartial{ .elements = alloc2b } };
    const c2b = Compose{ .ops = &[2]OneArgFunctionPartial{ of2b_first, of2b_second } };
    const tp2b = OutputTransformationPair{
        .outputName = "out2",
        .operation = c2b,
    };

    const out2a = Output{ .name = &[_]u8{ 'o', 'u', 't', '1' } };
    const out2b = Output{ .name = &[_]u8{ 'o', 'u', 't', '2' } };
    const exp2 = Connection{
        .outputs = &[2]Output{ out2a, out2b },
        .transformationPairs = &[2]OutputTransformationPair{ tp2a, tp2b },
        .textOutputs = &.{},
        .axisOutputs = &.{},
    };
    try testing.expectEqualDeep(exp2, r2.value.ok);
}

test "rotatedString expands outputs over rows" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // Two outputs with anchors at distinct points: the tuple and the pairs
    // both expand by rotation over three rows.
    const r1 = try connectionParser.parse(a, "(out1, out2) -> ((anchor {(0,0)}) out1, (anchor {(1,1)}) out2)");
    try testing.expectEqualStrings("(out1, out2, out1) -> ((anchor {(0.0,0.0)}) out1, (anchor {(1.0,1.0)}) out2, (anchor {(0.0,0.0)}) out1)", try rotatedString(a, r1.value.ok, 3));

    // A single output broadcasts to every row.
    const r2 = try connectionParser.parse(a, "(out) -> (anchor {(2,3)}) out");
    try testing.expectEqualStrings("(out, out) -> ((anchor {(2.0,3.0)}) out, (anchor {(2.0,3.0)}) out)", try rotatedString(a, r2.value.ok, 2));

    // Identity outputs stay bare names.
    const r3 = try connectionParser.parse(a, "(out1, out2) -> (out1, out2)");
    try testing.expectEqualStrings("(out1, out2, out1) -> (out1, out2, out1)", try rotatedString(a, r3.value.ok, 3));

    // Compose, rotate and scale are reconstructed.
    const r4 = try connectionParser.parse(a, "(out1) -> ((anchor {(0,0)} & r [-120 a (10% self)] & scale [[2,3]]) out1)");
    try testing.expectEqualStrings("(out1, out1) -> ((anchor {(0.0,0.0)} & r [-120.0 a (10% self)] & scale [[2.0,3.0]]) out1, (anchor {(0.0,0.0)} & r [-120.0 a (10% self)] & scale [[2.0,3.0]]) out1)", try rotatedString(a, r4.value.ok, 2));

    // The rotated output (complete form) must re-parse to the same expanded connection.
    const rotated = try rotatedString(a, r1.value.ok, 3);
    const reparsed = try connectionParser.parse(a, rotated);
    try testing.expectEqual(@as(usize, 3), reparsed.value.ok.outputs.len);
    try testing.expectEqual(@as(usize, 3), reparsed.value.ok.transformationPairs.len);
    try testing.expectEqualDeep(r1.value.ok.transformationPairs[0], reparsed.value.ok.transformationPairs[0]);
    try testing.expectEqualDeep(r1.value.ok.transformationPairs[1], reparsed.value.ok.transformationPairs[1]);
    try testing.expectEqualDeep(r1.value.ok.transformationPairs[0], reparsed.value.ok.transformationPairs[2]);
}

test "connectionParser identity multiple" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try connectionParser.parse(a, "(out1, out2) -> (out1, out2)");
    try testing.expectEqual(@as(usize, 2), r1.value.ok.outputs.len);
    try testing.expectEqualStrings("out1", r1.value.ok.outputs[0].name);
    try testing.expectEqualStrings("out2", r1.value.ok.outputs[1].name);
    try testing.expectEqual(@as(usize, 2), r1.value.ok.transformationPairs.len);
    try testing.expectEqualStrings("out1", r1.value.ok.transformationPairs[0].outputName);
    try testing.expectEqualStrings("out2", r1.value.ok.transformationPairs[1].outputName);
    try testing.expectEqual(@as(usize, 1), r1.value.ok.transformationPairs[0].operation.ops.len);
    try testing.expectEqual(.none, r1.value.ok.transformationPairs[0].operation.ops[0]);

    const r2 = try connectionParser.parse(a, " ( out1 , out2 ) -> ( out1 , out2 ) ");
    try testing.expectEqual(@as(usize, 2), r2.value.ok.outputs.len);
    try testing.expectEqualStrings("out1", r2.value.ok.transformationPairs[0].outputName);
    try testing.expectEqualStrings("out2", r2.value.ok.transformationPairs[1].outputName);
}

test "connectionParser bare single op and mixed items" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try connectionParser.parse(a, "(out1, out2, out3) -> (out1, out2, a {(0,0)} out3)");
    try testing.expectEqual(@as(usize, 3), r1.value.ok.outputs.len);
    try testing.expectEqual(@as(usize, 3), r1.value.ok.transformationPairs.len);
    try testing.expectEqualStrings("out1", r1.value.ok.transformationPairs[0].outputName);
    try testing.expectEqualStrings("out2", r1.value.ok.transformationPairs[1].outputName);
    try testing.expectEqualStrings("out3", r1.value.ok.transformationPairs[2].outputName);
    try testing.expectEqual(.none, r1.value.ok.transformationPairs[0].operation.ops[0]);
    try testing.expectEqual(@as(f32, 0.0), r1.value.ok.transformationPairs[2].operation.ops[0].anchor.point.point.x);
    try testing.expectEqual(@as(f32, 0.0), r1.value.ok.transformationPairs[2].operation.ops[0].anchor.point.point.y);

    const r2 = try connectionParser.parse(a, "(out) -> a {(1,2)} out");
    try testing.expectEqual(@as(usize, 1), r2.value.ok.transformationPairs.len);
    try testing.expectEqualStrings("out", r2.value.ok.transformationPairs[0].outputName);
    try testing.expectEqual(@as(f32, 1.0), r2.value.ok.transformationPairs[0].operation.ops[0].anchor.point.point.x);
    try testing.expectEqual(@as(f32, 2.0), r2.value.ok.transformationPairs[0].operation.ops[0].anchor.point.point.y);

    const r3 = try connectionParser.parse(a, "(out1, out2, out3) -> (out1, (m out3) out2, a {(0,0)} out3)");
    try testing.expectEqual(@as(usize, 3), r3.value.ok.transformationPairs.len);
    try testing.expectEqual(.none, r3.value.ok.transformationPairs[0].operation.ops[0]);
    try testing.expectEqual(@as(usize, 1), r3.value.ok.transformationPairs[1].operation.ops.len);
    try testing.expect(r3.value.ok.transformationPairs[1].operation.ops[0] == .mirror);
    try testing.expectEqualDeep(
        ElementReference{ .other = "out3" },
        r3.value.ok.transformationPairs[1].operation.ops[0].mirror.target.element,
    );
    try testing.expectEqual(
        inputs.Line{ .a = 1.0, .b = 1.0, .c = 0.0 },
        (try mirrorPartialParser.parse(a, "m (y=x)")).value.ok.target.line,
    );
}

test "toExplicitPoint bare mirror against element output" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const p1 = inputs.InputElement{ .point = .{ .x = 0.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{p1} };
    const v = inputs.InputElement{ .vector = .{ .x = 1.0, .y = 1.0 } };
    const vrow = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[2]inputs.InputElementRow{ row, vrow } };

    const r = try connectionParser.parse(a, "(out1, out2) -> ((m out2) out1, a {(0,0)} out2)");
    const validated = try validateConnection(a, @intCast(r.value.ok.outputs.len), r.value.ok);
    const transformed = try toExplicitPoint(a, inp, validated, .fixed, .all, 0, .xy);

    // out1 = point (0,1) mirrored over the line through (0,0) along [1,1] (y=x).
    // Mirror of (0,1) over y=x is (1,0).
    const ops = transformed.transformationPairs[0].operation.ops;
    var found: ?inputs.Point = null;
    for (ops) |op| {
        if (op == .anchor and op.anchor.point == .point) {
            const p = op.anchor.point.point;
            if (@abs(p.x - 1.0) < 0.0001 and @abs(p.y - 0.0) < 0.0001) {
                found = p;
            }
        }
    }
    try testing.expect(found != null);
}

test "toExplicitPoint anchor translates point rows to centroid" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const p1 = inputs.InputElement{ .point = .{ .x = 0.0, .y = 0.0 } };
    const p2 = inputs.InputElement{ .point = .{ .x = 4.0, .y = 0.0 } };
    const p3 = inputs.InputElement{ .point = .{ .x = 2.0, .y = 6.0 } };
    const row = inputs.InputElementRow{ .row = &[3]inputs.InputElement{ p1, p2, p3 } };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    // Single pure anchor: triangle centroid (2,2) must move to (1,2), so every
    // point shifts by (-1,0).
    const r = try connectionParser.parse(a, "(pt) -> (anchor {(1,2)}) pt");
    const validated = try validateConnection(a, @intCast(r.value.ok.outputs.len), r.value.ok);
    const transformed = try toExplicitPoint(a, inp, validated, .fixed, .last, 0, .xy);

    var count: usize = 0;
    for (transformed.transformationPairs[0].operation.ops) |op| {
        if (op == .anchor and op.anchor.point == .point) count += 1;
    }
    try testing.expectEqual(@as(usize, 3), count);

    const expected = [_]inputs.Point{
        .{ .x = -1.0, .y = 0.0 },
        .{ .x = 3.0, .y = 0.0 },
        .{ .x = 1.0, .y = 6.0 },
    };
    var idx: usize = 0;
    for (transformed.transformationPairs[0].operation.ops) |op| {
        if (op == .anchor and op.anchor.point == .point) {
            try testing.expectApproxEqAbs(expected[idx].x, op.anchor.point.point.x, 0.0001);
            try testing.expectApproxEqAbs(expected[idx].y, op.anchor.point.point.y, 0.0001);
            idx += 1;
        }
    }
}

test "toExplicitPoint anchor single point moves to anchor" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const p1 = inputs.InputElement{ .point = .{ .x = 5.0, .y = 5.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{p1} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    // A single point has a degenerate centroid (the point itself), so anchoring
    // simply moves it onto the anchor.
    const r = try connectionParser.parse(a, "(pt) -> (anchor {(1,2)}) pt");
    const validated = try validateConnection(a, @intCast(r.value.ok.outputs.len), r.value.ok);
    const transformed = try toExplicitPoint(a, inp, validated, .fixed, .last, 0, .xy);

    var count: usize = 0;
    for (transformed.transformationPairs[0].operation.ops) |op| {
        if (op == .anchor and op.anchor.point == .point) {
            try testing.expectApproxEqAbs(@as(f32, 1.0), op.anchor.point.point.x, 0.0001);
            try testing.expectApproxEqAbs(@as(f32, 2.0), op.anchor.point.point.y, 0.0001);
            count += 1;
        }
    }
    try testing.expectEqual(@as(usize, 1), count);
}

test "toExplicitPoint anchor in compose with rotate on point row" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const p1 = inputs.InputElement{ .point = .{ .x = 0.0, .y = 0.0 } };
    const p2 = inputs.InputElement{ .point = .{ .x = 4.0, .y = 0.0 } };
    const p3 = inputs.InputElement{ .point = .{ .x = 2.0, .y = 6.0 } };
    const row = inputs.InputElementRow{ .row = &[3]inputs.InputElement{ p1, p2, p3 } };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    // Anchor first (translate so centroid (2,2) -> (1,2)), then rotate 90 degrees
    // counter-clockwise around (0,0): (x,y) -> (-y,x).
    // Translated: {(-1,0),(3,0),(1,6)} -> rotated: {(0,-1),(0,3),(-6,1)}.
    const r = try connectionParser.parse(a, "(pt) -> (rotate [90 a {(-0,0)}] & anchor {(1,2)}) pt");
    const validated = try validateConnection(a, @intCast(r.value.ok.outputs.len), r.value.ok);
    const transformed = try toExplicitPoint(a, inp, validated, .fixed, .last, 0, .xy);

    const expected = [_]inputs.Point{
        .{ .x = 0.0, .y = -1.0 },
        .{ .x = 0.0, .y = 3.0 },
        .{ .x = -6.0, .y = 1.0 },
    };
    var idx: usize = 0;
    var count: usize = 0;
    for (transformed.transformationPairs[0].operation.ops) |op| {
        if (op == .anchor and op.anchor.point == .point) {
            try testing.expectApproxEqAbs(expected[idx].x, op.anchor.point.point.x, 0.001);
            try testing.expectApproxEqAbs(expected[idx].y, op.anchor.point.point.y, 0.001);
            idx += 1;
            count += 1;
        }
    }
    try testing.expectEqual(@as(usize, 3), count);
}

test "toExplicitPoint pure anchor on point row with identity sibling" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const p1 = inputs.InputElement{ .point = .{ .x = 0.3, .y = 0.3 } };
    const p2 = inputs.InputElement{ .point = .{ .x = 0.33, .y = 0.45 } };
    const p3 = inputs.InputElement{ .point = .{ .x = 0.75, .y = 0.75 } };
    const prow = inputs.InputElementRow{ .row = &[3]inputs.InputElement{ p1, p2, p3 } };
    const v1 = inputs.InputElement{ .vector = .{ .x = 1.0, .y = 0.75 } };
    const vrow = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v1} };
    // Input rows pair with outputs by index: out1 = vec2d row, out2 = point row.
    const inp = inputs.Inputs{ .input = &[2]inputs.InputElementRow{ vrow, prow } };

    // out1 is a vec2d row anchored at (0,0). The identity none-op in another pair
    // would normally pull everything into Phase 2; the point row's pure anchor must
    // still translate its set so the centroid lands on (0.75,0.25).
    const r = try connectionParser.parse(a, "(out1, out2) -> (a {(0,0)} out1, a {(0.75, 0.25)} out2)");
    const validated = try validateConnection(a, @intCast(r.value.ok.outputs.len), r.value.ok);
    const transformed = try toExplicitPoint(a, inp, validated, .fixed, .last, 0, .xy);

    // out2 (point row): centroid (0.46, 0.5) shifted by (0.29, -0.25)
    const expected = [_]inputs.Point{
        .{ .x = 0.59, .y = 0.05 },
        .{ .x = 0.62, .y = 0.20 },
        .{ .x = 1.04, .y = 0.50 },
    };
    var idx: usize = 0;
    var count: usize = 0;
    for (transformed.transformationPairs[1].operation.ops) |op| {
        if (op == .anchor and op.anchor.point == .point) {
            try testing.expectApproxEqAbs(expected[idx].x, op.anchor.point.point.x, 0.0001);
            try testing.expectApproxEqAbs(expected[idx].y, op.anchor.point.point.y, 0.0001);
            idx += 1;
            count += 1;
        }
    }
    try testing.expectEqual(@as(usize, 3), count);
}

test "toExplicitPoint vec2d center single vector is midpoint" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const v1 = inputs.InputElement{ .vector = .{ .x = 2.0, .y = 0.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v1} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const r = try connectionParser.parse(a, "(out) -> (center) out");
    const validated = try validateConnection(a, @intCast(r.value.ok.outputs.len), r.value.ok);
    const transformed = try toExplicitPoint(a, inp, validated, .fixed, .last, 0, .xy);

    try testing.expectEqual(@as(usize, 1), transformed.transformationPairs[0].operation.ops.len);
    const op = transformed.transformationPairs[0].operation.ops[0];
    try testing.expect(op == .anchor);
    try testing.expectEqual(inputs.Point{ .x = 1.0, .y = 0.0 }, op.anchor.point.point);
}

test "toExplicitPoint vec2d center chain is length-weighted centroid" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const v1 = inputs.InputElement{ .vector = .{ .x = 2.0, .y = 0.0 } };
    const v2 = inputs.InputElement{ .vector = .{ .x = 0.0, .y = 2.0 } };
    const row = inputs.InputElementRow{ .row = &[2]inputs.InputElement{ v1, v2 } };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const r = try connectionParser.parse(a, "(out) -> (center) out");
    const validated = try validateConnection(a, @intCast(r.value.ok.outputs.len), r.value.ok);
    const transformed = try toExplicitPoint(a, inp, validated, .fixed, .last, 0, .xy);

    // polyline (0,0) -> (2,0) -> (2,2); two equal segments, weighted centroid (1.5, 0.5)
    try testing.expectEqual(@as(usize, 1), transformed.transformationPairs[0].operation.ops.len);
    const op = transformed.transformationPairs[0].operation.ops[0];
    try testing.expect(op == .anchor);
    try testing.expectApproxEqAbs(@as(f32, 1.5), op.anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 0.5), op.anchor.point.point.y, 0.0001);
}

test "toExplicitPoint vec2d center weights segments by length" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const v1 = inputs.InputElement{ .vector = .{ .x = 4.0, .y = 0.0 } };
    const v2 = inputs.InputElement{ .vector = .{ .x = 0.0, .y = 3.0 } };
    const row = inputs.InputElementRow{ .row = &[2]inputs.InputElement{ v1, v2 } };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const r = try connectionParser.parse(a, "(out) -> (center) out");
    const validated = try validateConnection(a, @intCast(r.value.ok.outputs.len), r.value.ok);
    const transformed = try toExplicitPoint(a, inp, validated, .fixed, .last, 0, .xy);

    // Segments: (0,0)-(4,0) mid (2,0) len 4; (4,0)-(4,3) mid (4,1.5) len 3
    // Weighted: (4*(2,0) + 3*(4,1.5)) / 7 = (20/7, 4.5/7)
    try testing.expectEqual(@as(usize, 1), transformed.transformationPairs[0].operation.ops.len);
    const op = transformed.transformationPairs[0].operation.ops[0];
    try testing.expect(op == .anchor);
    try testing.expectApproxEqAbs(@as(f32, 20.0 / 7.0), op.anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 4.5 / 7.0), op.anchor.point.point.y, 0.0001);
}

test "toExplicitPoint vec2d center degenerate segments" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const v1 = inputs.InputElement{ .vector = .{ .x = 0.0, .y = 0.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v1} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const r = try connectionParser.parse(a, "(out) -> (center) out");
    const validated = try validateConnection(a, @intCast(r.value.ok.outputs.len), r.value.ok);
    const transformed = try toExplicitPoint(a, inp, validated, .fixed, .last, 0, .xy);

    try testing.expectEqual(@as(usize, 1), transformed.transformationPairs[0].operation.ops.len);
    const op = transformed.transformationPairs[0].operation.ops[0];
    try testing.expect(op == .anchor);
    try testing.expectEqual(inputs.Point{ .x = 0.0, .y = 0.0 }, op.anchor.point.point);
}

test "toExplicitPoint vec2d center after anchor keeps centroid relative to anchor" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const v1 = inputs.InputElement{ .vector = .{ .x = 2.0, .y = 0.0 } };
    const v2 = inputs.InputElement{ .vector = .{ .x = 0.0, .y = 2.0 } };
    const row = inputs.InputElementRow{ .row = &[2]inputs.InputElement{ v1, v2 } };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    // Anchor at (5,5) makes the chain (5,5) -> (7,5) -> (7,7); center = (6.5, 5.5)
    const r = try connectionParser.parse(a, "(out) -> (center & a {(5,5)}) out");
    const validated = try validateConnection(a, @intCast(r.value.ok.outputs.len), r.value.ok);
    const transformed = try toExplicitPoint(a, inp, validated, .fixed, .last, 0, .xy);

    try testing.expectEqual(@as(usize, 1), transformed.transformationPairs[0].operation.ops.len);
    const op = transformed.transformationPairs[0].operation.ops[0];
    try testing.expect(op == .anchor);
    try testing.expectApproxEqAbs(@as(f32, 6.5), op.anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 5.5), op.anchor.point.point.y, 0.0001);
}

test "toExplicitPoint pt2d center is point centroid" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const p1 = inputs.InputElement{ .point = .{ .x = 0.0, .y = 0.0 } };
    const p2 = inputs.InputElement{ .point = .{ .x = 2.0, .y = 0.0 } };
    const p3 = inputs.InputElement{ .point = .{ .x = 0.0, .y = 2.0 } };
    const row = inputs.InputElementRow{ .row = &[3]inputs.InputElement{ p1, p2, p3 } };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const r = try connectionParser.parse(a, "(pt) -> (center) pt");
    const validated = try validateConnection(a, @intCast(r.value.ok.outputs.len), r.value.ok);
    const transformed = try toExplicitPoint(a, inp, validated, .fixed, .last, 0, .xy);

    try testing.expectEqual(@as(usize, 1), transformed.transformationPairs[0].operation.ops.len);
    const op = transformed.transformationPairs[0].operation.ops[0];
    try testing.expect(op == .anchor);
    try testing.expectApproxEqAbs(@as(f32, 2.0 / 3.0), op.anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 2.0 / 3.0), op.anchor.point.point.y, 0.0001);
}

test "toExplicitPoint pt2d shift translates all points" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const p1 = inputs.InputElement{ .point = .{ .x = 0.0, .y = 0.0 } };
    const p2 = inputs.InputElement{ .point = .{ .x = 1.0, .y = 0.0 } };
    const row = inputs.InputElementRow{ .row = &[2]inputs.InputElement{ p1, p2 } };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const r = try connectionParser.parse(a, "(pt) -> (s [[0.5, 1.5]]) pt");
    const validated = try validateConnection(a, @intCast(r.value.ok.outputs.len), r.value.ok);
    const transformed = try toExplicitPoint(a, inp, validated, .fixed, .last, 0, .xy);

    try testing.expectEqual(@as(usize, 2), transformed.transformationPairs[0].operation.ops.len);
    const op1 = transformed.transformationPairs[0].operation.ops[0];
    const op2 = transformed.transformationPairs[0].operation.ops[1];
    try testing.expect(op1 == .anchor);
    try testing.expect(op2 == .anchor);
    try testing.expectApproxEqAbs(@as(f32, 0.5), op1.anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 1.5), op1.anchor.point.point.y, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 1.5), op2.anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 1.5), op2.anchor.point.point.y, 0.0001);
}

fn transformPolygonForTest(
    allocator: std.mem.Allocator,
    inp: inputs.Inputs,
    output_text: []const u8,
    orientation: CoordinateOrientation,
    plot_steps: PlotSteps,
) !OutputTransformationPair {
    const parsed = try connectionParser.parse(allocator, output_text);
    const validated = try validateConnection(allocator, @intCast(parsed.value.ok.outputs.len), parsed.value.ok);
    const transformed = try toExplicitPoint(allocator, inp, validated, orientation, plot_steps, 0, .xy);
    return transformed.transformationPairs[0];
}

fn transformPolarPolygonForTest(
    allocator: std.mem.Allocator,
    inp: inputs.Inputs,
    output_text: []const u8,
    orientation: CoordinateOrientation,
    plot_steps: PlotSteps,
) !OutputTransformationPair {
    const parsed = try connectionParser.parse(allocator, output_text);
    const validated = try validateConnection(allocator, @intCast(parsed.value.ok.outputs.len), parsed.value.ok);
    const transformed = try toExplicitPointForPoly2d(allocator, inp, validated, orientation, plot_steps, 0, .polar);
    return transformed.transformationPairs[0];
}

fn expectPolygonPoint(expected: inputs.Point, actual: inputs.Point) !void {
    try testing.expectApproxEqAbs(expected.x, actual.x, 0.0001);
    try testing.expectApproxEqAbs(expected.y, actual.y, 0.0001);
}

test "poly2d identity and shift preserve multi-ring output steps" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const ring_a = [_]inputs.Point{ .{ .x = 0, .y = 0 }, .{ .x = 1, .y = 0 }, .{ .x = 0, .y = 1 } };
    const ring_b = [_]inputs.Point{ .{ .x = 2, .y = 2 }, .{ .x = 3, .y = 2 } };
    const rings = [_][]const inputs.Point{ &ring_a, &ring_b };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{.{ .polygon = &rings }} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const identity = try transformPolygonForTest(a, inp, "(pt) -> pt", .fixed, .last);
    const identity_steps = identity.polygonSteps.?;
    try testing.expectEqual(@as(usize, 1), identity_steps.len);
    try testing.expectEqual(@as(usize, 2), identity_steps[0].rings.len);
    try testing.expectEqual(@as(usize, 3), identity_steps[0].rings[0].len);
    try testing.expectEqual(@as(usize, 2), identity_steps[0].rings[1].len);
    try expectPolygonPoint(.{ .x = 0, .y = 1 }, identity_steps[0].rings[0][2]);
    try expectPolygonPoint(.{ .x = 3, .y = 2 }, identity_steps[0].rings[1][1]);

    const shifted = try transformPolygonForTest(a, inp, "(pt) -> (sh [[0.5,-1]]) pt", .fixed, .last);
    const shifted_steps = shifted.polygonSteps.?;
    try testing.expectEqual(@as(usize, 1), shifted_steps.len);
    try testing.expectEqual(@as(usize, 5), shifted.operation.ops.len);
    try testing.expectEqual(@as(usize, 3), shifted_steps[0].rings[0].len);
    try testing.expectEqual(@as(usize, 2), shifted_steps[0].rings[1].len);
    try expectPolygonPoint(.{ .x = 0.5, .y = -1 }, shifted_steps[0].rings[0][0]);
    try expectPolygonPoint(.{ .x = 1.5, .y = -1 }, shifted_steps[0].rings[0][1]);
    try expectPolygonPoint(.{ .x = 0.5, .y = 0 }, shifted_steps[0].rings[0][2]);
    try expectPolygonPoint(.{ .x = 2.5, .y = 1 }, shifted_steps[0].rings[1][0]);
    try expectPolygonPoint(.{ .x = 3.5, .y = 1 }, shifted_steps[0].rings[1][1]);
}

test "poly2d all retains original and transformed ring states" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const ring_a = [_]inputs.Point{ .{ .x = 0, .y = 0 }, .{ .x = 1, .y = 0 }, .{ .x = 0, .y = 1 } };
    const ring_b = [_]inputs.Point{ .{ .x = 2, .y = 2 }, .{ .x = 3, .y = 2 } };
    const rings = [_][]const inputs.Point{ &ring_a, &ring_b };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{.{ .polygon = &rings }} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const result = try transformPolygonForTest(a, inp, "(pt) -> (sh [[0.5,-1]]) pt", .fixed, .all);
    const steps = result.polygonSteps.?;
    try testing.expectEqual(@as(usize, 2), steps.len);
    try testing.expectEqual(@as(usize, 10), result.operation.ops.len);
    try testing.expectEqual(@as(usize, 2), steps[0].rings.len);
    try testing.expectEqual(@as(usize, 2), steps[1].rings.len);
    try expectPolygonPoint(.{ .x = 0, .y = 0 }, steps[0].rings[0][0]);
    try expectPolygonPoint(.{ .x = 3, .y = 2 }, steps[0].rings[1][1]);
    try expectPolygonPoint(.{ .x = 0.5, .y = -1 }, steps[1].rings[0][0]);
    try expectPolygonPoint(.{ .x = 3.5, .y = 1 }, steps[1].rings[1][1]);
}

test "poly2d center retains a one-point polygon instead of raw rings" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const ring_a = [_]inputs.Point{ .{ .x = 0, .y = 0 }, .{ .x = 1, .y = 0 }, .{ .x = 0, .y = 1 } };
    const ring_b = [_]inputs.Point{ .{ .x = 2, .y = 2 }, .{ .x = 3, .y = 2 } };
    const rings = [_][]const inputs.Point{ &ring_a, &ring_b };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{.{ .polygon = &rings }} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const last = try transformPolygonForTest(a, inp, "(pt) -> (c) pt", .fixed, .last);
    const last_steps = last.polygonSteps.?;
    try testing.expectEqual(@as(usize, 1), last_steps.len);
    try testing.expectEqual(@as(usize, 1), last_steps[0].rings.len);
    try testing.expectEqual(@as(usize, 1), last_steps[0].rings[0].len);
    try expectPolygonPoint(.{ .x = 1.2, .y = 1.0 }, last_steps[0].rings[0][0]);

    const all = try transformPolygonForTest(a, inp, "(pt) -> (c) pt", .fixed, .all);
    const all_steps = all.polygonSteps.?;
    try testing.expectEqual(@as(usize, 2), all_steps.len);
    try testing.expectEqual(@as(usize, 2), all_steps[0].rings.len);
    try testing.expectEqual(@as(usize, 3), all_steps[0].rings[0].len);
    try testing.expectEqual(@as(usize, 1), all_steps[1].rings.len);
    try testing.expectEqual(@as(usize, 1), all_steps[1].rings[0].len);
    try expectPolygonPoint(.{ .x = 0, .y = 0 }, all_steps[0].rings[0][0]);
    try expectPolygonPoint(.{ .x = 1.2, .y = 1.0 }, all_steps[1].rings[0][0]);
}

test "poly2d pure anchors preserve rings in every orientation" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const ring = [_]inputs.Point{ .{ .x = 0, .y = 0 }, .{ .x = 1, .y = 0 }, .{ .x = 0, .y = 1 } };
    const rings = [_][]const inputs.Point{&ring};
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{.{ .polygon = &rings }} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    for ([_]CoordinateOrientation{ .fixed, .origin, .coord }) |orientation| {
        const result = try transformPolygonForTest(a, inp, "(pt) -> (a {(2,3)}) pt", orientation, .last);
        const steps = result.polygonSteps.?;
        try testing.expectEqual(@as(usize, 1), steps.len);
        try testing.expectEqual(@as(usize, 1), steps[0].rings.len);
        try testing.expectEqual(@as(usize, 3), steps[0].rings[0].len);
        try expectPolygonPoint(.{ .x = 5.0 / 3.0, .y = 8.0 / 3.0 }, steps[0].rings[0][0]);
        try expectPolygonPoint(.{ .x = 8.0 / 3.0, .y = 8.0 / 3.0 }, steps[0].rings[0][1]);
        try expectPolygonPoint(.{ .x = 5.0 / 3.0, .y = 11.0 / 3.0 }, steps[0].rings[0][2]);
    }

    const all = try transformPolygonForTest(a, inp, "(pt) -> (a {(2,3)}) pt", .fixed, .all);
    try testing.expectEqual(@as(usize, 2), all.polygonSteps.?.len);
    try testing.expectEqual(@as(usize, 6), all.operation.ops.len);
}

test "poly2d composite steps may have different ring shapes" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const ring_a = [_]inputs.Point{ .{ .x = 0, .y = 0 }, .{ .x = 1, .y = 0 }, .{ .x = 0, .y = 1 } };
    const ring_b = [_]inputs.Point{ .{ .x = 2, .y = 2 }, .{ .x = 3, .y = 2 } };
    const rings = [_][]const inputs.Point{ &ring_a, &ring_b };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{.{ .polygon = &rings }} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const result = try transformPolygonForTest(a, inp, "(pt) -> (((c) with (sh [[1,0]])) pt)", .fixed, .last);
    const steps = result.polygonSteps.?;
    try testing.expectEqual(@as(usize, 2), steps.len);
    try testing.expectEqual(@as(usize, 6), result.operation.ops.len);
    try testing.expectEqual(@as(usize, 1), steps[0].rings.len);
    try testing.expectEqual(@as(usize, 1), steps[0].rings[0].len);
    try expectPolygonPoint(.{ .x = 1.2, .y = 1.0 }, steps[0].rings[0][0]);
    try testing.expectEqual(@as(usize, 2), steps[1].rings.len);
    try expectPolygonPoint(.{ .x = 1, .y = 0 }, steps[1].rings[0][0]);
    try expectPolygonPoint(.{ .x = 4, .y = 2 }, steps[1].rings[1][1]);
}

test "poly2d rotate mirror and power preserve ring membership" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const ring_a = [_]inputs.Point{ .{ .x = 0, .y = 0 }, .{ .x = 1, .y = 0 }, .{ .x = 0, .y = 1 } };
    const ring_b = [_]inputs.Point{ .{ .x = 2, .y = 2 }, .{ .x = 3, .y = 2 } };
    const rings = [_][]const inputs.Point{ &ring_a, &ring_b };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{.{ .polygon = &rings }} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const rotated = try transformPolygonForTest(a, inp, "(pt) -> (r [90 a {(0,0)}]) pt", .fixed, .last);
    const rotated_steps = rotated.polygonSteps.?;
    try testing.expectEqual(@as(usize, 1), rotated_steps.len);
    try testing.expectEqual(@as(usize, 2), rotated_steps[0].rings.len);
    try expectPolygonPoint(.{ .x = 0, .y = 0 }, rotated_steps[0].rings[0][0]);
    try expectPolygonPoint(.{ .x = 0, .y = 1 }, rotated_steps[0].rings[0][1]);
    try expectPolygonPoint(.{ .x = -1, .y = 0 }, rotated_steps[0].rings[0][2]);
    try expectPolygonPoint(.{ .x = -2, .y = 2 }, rotated_steps[0].rings[1][0]);
    try expectPolygonPoint(.{ .x = -2, .y = 3 }, rotated_steps[0].rings[1][1]);

    const mirrored = try transformPolygonForTest(a, inp, "(pt) -> (m (y=x)) pt", .fixed, .last);
    const mirrored_steps = mirrored.polygonSteps.?;
    try testing.expectEqual(@as(usize, 2), mirrored_steps[0].rings.len);
    try expectPolygonPoint(.{ .x = 0, .y = 0 }, mirrored_steps[0].rings[0][0]);
    try expectPolygonPoint(.{ .x = 0, .y = 1 }, mirrored_steps[0].rings[0][1]);
    try expectPolygonPoint(.{ .x = 1, .y = 0 }, mirrored_steps[0].rings[0][2]);
    try expectPolygonPoint(.{ .x = 2, .y = 2 }, mirrored_steps[0].rings[1][0]);
    try expectPolygonPoint(.{ .x = 2, .y = 3 }, mirrored_steps[0].rings[1][1]);

    const powered = try transformPolygonForTest(a, inp, "(pt) -> ((sh [[1,0]])^:2) pt", .fixed, .last);
    const powered_steps = powered.polygonSteps.?;
    try testing.expectEqual(@as(usize, 2), powered_steps[0].rings.len);
    try expectPolygonPoint(.{ .x = 2, .y = 0 }, powered_steps[0].rings[0][0]);
    try expectPolygonPoint(.{ .x = 3, .y = 0 }, powered_steps[0].rings[0][1]);
    try expectPolygonPoint(.{ .x = 2, .y = 1 }, powered_steps[0].rings[0][2]);
    try expectPolygonPoint(.{ .x = 4, .y = 2 }, powered_steps[0].rings[1][0]);
    try expectPolygonPoint(.{ .x = 5, .y = 2 }, powered_steps[0].rings[1][1]);
}

test "poly2d multiple groups share one ordered ring template" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const ring_a = [_]inputs.Point{ .{ .x = 0, .y = 0 }, .{ .x = 1, .y = 0 }, .{ .x = 0, .y = 1 } };
    const ring_b = [_]inputs.Point{ .{ .x = 2, .y = 2 }, .{ .x = 3, .y = 2 } };
    const ring_c = [_]inputs.Point{.{ .x = 4, .y = 4 }};
    const rings_a = [_][]const inputs.Point{&ring_a};
    const rings_b = [_][]const inputs.Point{ &ring_b, &ring_c };
    const row = inputs.InputElementRow{ .row = &[2]inputs.InputElement{ .{ .polygon = &rings_a }, .{ .polygon = &rings_b } } };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const result = try transformPolygonForTest(a, inp, "(pt) -> (sh [[1,-1]]) pt", .fixed, .all);
    const steps = result.polygonSteps.?;
    try testing.expectEqual(@as(usize, 2), steps.len);
    try testing.expectEqual(@as(usize, 12), result.operation.ops.len);
    for (steps) |step| {
        try testing.expectEqual(@as(usize, 3), step.rings.len);
        try testing.expectEqual(@as(usize, 3), step.rings[0].len);
        try testing.expectEqual(@as(usize, 2), step.rings[1].len);
        try testing.expectEqual(@as(usize, 1), step.rings[2].len);
    }
    try expectPolygonPoint(.{ .x = 0, .y = 0 }, steps[0].rings[0][0]);
    try expectPolygonPoint(.{ .x = 2, .y = 2 }, steps[0].rings[1][0]);
    try expectPolygonPoint(.{ .x = 4, .y = 4 }, steps[0].rings[2][0]);
    try expectPolygonPoint(.{ .x = 1, .y = -1 }, steps[1].rings[0][0]);
    try expectPolygonPoint(.{ .x = 3, .y = 1 }, steps[1].rings[1][0]);
    try expectPolygonPoint(.{ .x = 5, .y = 3 }, steps[1].rings[2][0]);

    const centered = try transformPolygonForTest(a, inp, "(pt) -> (c) pt", .fixed, .last);
    const centered_steps = centered.polygonSteps.?;
    try testing.expectEqual(@as(usize, 1), centered_steps.len);
    try testing.expectEqual(@as(usize, 1), centered_steps[0].rings.len);
    try expectPolygonPoint(.{ .x = 10.0 / 6.0, .y = 9.0 / 6.0 }, centered_steps[0].rings[0][0]);
    // Both groups retain source order and share centroid calculations.
}

test "poly2d polar transforms operate in Cartesian space" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const ring = [_]inputs.Point{ .{ .x = 2, .y = 0 }, .{ .x = 2, .y = 90 }, .{ .x = 0, .y = 0 } };
    const rings = [_][]const inputs.Point{&ring};
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{.{ .polygon = &rings }} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const identity = try transformPolarPolygonForTest(a, inp, "(pt) -> pt", .fixed, .last);
    const identity_steps = identity.polygonSteps.?;
    try testing.expectEqual(@as(usize, 1), identity_steps.len);
    try expectPolygonPoint(.{ .x = 2, .y = 0 }, identity_steps[0].rings[0][0]);
    try expectPolygonPoint(.{ .x = 0, .y = 2 }, identity_steps[0].rings[0][1]);
    try expectPolygonPoint(.{ .x = 0, .y = 0 }, identity_steps[0].rings[0][2]);

    const shifted = try transformPolarPolygonForTest(a, inp, "(pt) -> (sh [[1,0]]) pt", .fixed, .all);
    const shifted_steps = shifted.polygonSteps.?;
    try testing.expectEqual(@as(usize, 2), shifted_steps.len);
    try expectPolygonPoint(.{ .x = 2, .y = 0 }, shifted_steps[0].rings[0][0]);
    try expectPolygonPoint(.{ .x = 3, .y = 0 }, shifted_steps[1].rings[0][0]);
    try expectPolygonPoint(.{ .x = 1, .y = 2 }, shifted_steps[1].rings[0][1]);
    try expectPolygonPoint(.{ .x = 1, .y = 0 }, shifted_steps[1].rings[0][2]);

    const anchored = try transformPolarPolygonForTest(a, inp, "(pt) -> (a {(1,1)}) pt", .fixed, .last);
    const anchored_steps = anchored.polygonSteps.?;
    try expectPolygonPoint(.{ .x = 7.0 / 3.0, .y = 1.0 / 3.0 }, anchored_steps[0].rings[0][0]);
    try expectPolygonPoint(.{ .x = 1.0 / 3.0, .y = 7.0 / 3.0 }, anchored_steps[0].rings[0][1]);
    try expectPolygonPoint(.{ .x = 1.0 / 3.0, .y = 1.0 / 3.0 }, anchored_steps[0].rings[0][2]);

    const rotated = try transformPolarPolygonForTest(a, inp, "(pt) -> (r [90 a {(0,0)}]) pt", .fixed, .last);
    const rotated_steps = rotated.polygonSteps.?;
    try expectPolygonPoint(.{ .x = 0, .y = 2 }, rotated_steps[0].rings[0][0]);
    try expectPolygonPoint(.{ .x = -2, .y = 0 }, rotated_steps[0].rings[0][1]);
    try expectPolygonPoint(.{ .x = 0, .y = 0 }, rotated_steps[0].rings[0][2]);

    const mirrored = try transformPolarPolygonForTest(a, inp, "(pt) -> (m (y=x)) pt", .fixed, .last);
    const mirrored_steps = mirrored.polygonSteps.?;
    try expectPolygonPoint(.{ .x = 0, .y = 2 }, mirrored_steps[0].rings[0][0]);
    try expectPolygonPoint(.{ .x = 2, .y = 0 }, mirrored_steps[0].rings[0][1]);
    try expectPolygonPoint(.{ .x = 0, .y = 0 }, mirrored_steps[0].rings[0][2]);

    const projected = try transformPolarPolygonForTest(a, inp, "(pt) -> (p (y=0)) pt", .fixed, .last);
    const projected_steps = projected.polygonSteps.?;
    try expectPolygonPoint(.{ .x = 2, .y = 0 }, projected_steps[0].rings[0][0]);
    try expectPolygonPoint(.{ .x = 0, .y = 0 }, projected_steps[0].rings[0][1]);
    try expectPolygonPoint(.{ .x = 0, .y = 0 }, projected_steps[0].rings[0][2]);

    const centered = try transformPolarPolygonForTest(a, inp, "(pt) -> (c) pt", .fixed, .last);
    const centered_steps = centered.polygonSteps.?;
    try testing.expectEqual(@as(usize, 1), centered_steps[0].rings[0].len);
    try expectPolygonPoint(.{ .x = 2.0 / 3.0, .y = 2.0 / 3.0 }, centered_steps[0].rings[0][0]);
    // Every polar transform uses Cartesian geometry.
}

test "connectionParser with text items" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try connectionParser.parse(a, "(out) -> ((anchor {(0,0)}) out, t0, t1{\"hello\"})");
    try testing.expectEqual(@as(usize, 1), r1.value.ok.transformationPairs.len);
    try testing.expectEqual(@as(usize, 2), r1.value.ok.textOutputs.len);
    try testing.expectEqualStrings("t0", r1.value.ok.textOutputs[0].item.name);
    try testing.expect(r1.value.ok.textOutputs[0].item.override == null);
    try testing.expectEqualStrings("t1", r1.value.ok.textOutputs[1].item.name);
    try testing.expectEqualStrings("hello", r1.value.ok.textOutputs[1].item.override.?.value.?);
}

test "connectionParser with axis item" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try connectionParser.parse(a, "(out) -> ((anchor {(0,0)}) out, ft {(0,0)} {(2,0)} a0)");
    try testing.expectEqual(@as(usize, 1), r1.value.ok.transformationPairs.len);
    try testing.expectEqual(@as(usize, 1), r1.value.ok.axisOutputs.len);
    try testing.expectEqualStrings("a0", r1.value.ok.axisOutputs[0].item.name);
    try testing.expectEqual(@as(f32, 0), r1.value.ok.axisOutputs[0].from.x);
    try testing.expectEqual(@as(f32, 2), r1.value.ok.axisOutputs[0].to.x);
}

test "validateConnection relaxes name check with axis overlay" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const pair1 = OutputTransformationPair{ .outputName = "out0", .operation = .{ .ops = &.{} } };
    const pair2 = OutputTransformationPair{ .outputName = "out2", .operation = .{ .ops = &.{} } };
    const conn = Connection{
        .outputs = &[_]Output{ .{ .name = "out0" }, .{ .name = "out1" } },
        .transformationPairs = &[_]OutputTransformationPair{ pair1, pair2 },
        .textOutputs = &.{},
        .axisOutputs = &[_]AxisOutput{.{
            .item = .{ .name = "a0" },
            .from = .{ .x = 0, .y = 0 },
            .to = .{ .x = 2, .y = 0 },
        }},
    };
    const res = try validateConnection(a, 2, conn);
    try testing.expectEqual(@as(usize, 2), res.transformationPairs.len);

    // Without overlays the undeclared "out2" must still be rejected.
    const conn2 = Connection{
        .outputs = &[_]Output{ .{ .name = "out0" }, .{ .name = "out1" } },
        .transformationPairs = &[_]OutputTransformationPair{ pair1, pair2 },
        .textOutputs = &.{},
        .axisOutputs = &.{},
    };
    try testing.expectError(OutputError.ArgumentInPairInvalid, validateConnection(a, 2, conn2));
}

test "connectionParser with transformed text" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try connectionParser.parse(a, "(out) -> ((anchor {(0,0)}) out, (anchor {(1,2)}) t0, (r [45 a {(0,0)}]) t1)");
    try testing.expectEqual(@as(usize, 1), r1.value.ok.transformationPairs.len);
    try testing.expectEqual(@as(usize, 2), r1.value.ok.textOutputs.len);
    try testing.expectEqualStrings("t0", r1.value.ok.textOutputs[0].item.name);
    try testing.expect(r1.value.ok.textOutputs[0].ops != null);
    try testing.expectEqualStrings("t1", r1.value.ok.textOutputs[1].item.name);
    try testing.expect(r1.value.ok.textOutputs[1].ops != null);
}

/// Extracts the final position and angle from a sequence of one-arg operations
/// intended for a text overlay. Operations are applied right-to-left to match
/// `&` composition semantics: the last op in the array is applied first.
///
/// - `.anchor` sets the text position to the anchor point.
/// - `.rotate` accumulates the angle. If no explicit anchor has been set yet,
///   the rotation center is used as the default position (so the text sits at
///   the center and is rotated around itself). Otherwise, the current position
///   is rotated around the center.
/// - `.scale` scales the current position coordinates.
pub fn extractTextPositionAndAngle(ops: []const OneArgFunctionPartial) struct { x: f32, y: f32, angle: f32 } {
    var x: f32 = 0;
    var y: f32 = 0;
    var angle: f32 = 0;
    var has_anchor = false;

    // Apply ops in reverse order (right-to-left) matching & composition semantics
    var i: usize = ops.len;
    while (i > 0) {
        i -= 1;
        const op = ops[i];
        switch (op) {
            .anchor => |a| {
                if (a.point == .point) {
                    x = a.point.point.x;
                    y = a.point.point.y;
                    has_anchor = true;
                }
            },
            .rotate => |r| {
                if (r.elements.len > 0) {
                    const arg = r.elements[0];
                    angle += arg.phi;
                    if (arg.point == .point) {
                        if (!has_anchor) {
                            // No explicit anchor yet: use rotation center as default position
                            x = arg.point.point.x;
                            y = arg.point.point.y;
                            has_anchor = true;
                        } else {
                            // Rotate the current position around the center
                            const rad = std.math.degreesToRadians(arg.phi);
                            const cos = std.math.cos(rad);
                            const sin = std.math.sin(rad);
                            const dx = x - arg.point.point.x;
                            const dy = y - arg.point.point.y;
                            x = arg.point.point.x + (dx * cos - dy * sin);
                            y = arg.point.point.y + (dx * sin + dy * cos);
                        }
                    } else if (arg.point == .self) {
                        // Rotating around self: position doesn't change, only angle accumulates.
                    }
                }
            },
            .scale => |s| {
                if (s.elements.len > 0) {
                    const arg = s.elements[0];
                    if (!has_anchor) {
                        x = arg.translation.x;
                        y = arg.translation.y;
                        has_anchor = true;
                    } else {
                        x *= arg.translation.x;
                        y *= arg.translation.y;
                    }
                }
            },
            else => {},
        }
    }
    return .{ .x = x, .y = y, .angle = angle };
}

test "extractTextPositionAndAngle" {
    // Single anchor
    const ops1 = [_]OneArgFunctionPartial{
        .{ .anchor = .{ .point = .{ .point = .{ .x = 1.0, .y = 2.0 } } } },
    };
    const r1 = extractTextPositionAndAngle(&ops1);
    try testing.expectEqual(@as(f32, 1.0), r1.x);
    try testing.expectEqual(@as(f32, 2.0), r1.y);
    try testing.expectEqual(@as(f32, 0.0), r1.angle);

    // Rotate then anchor: execution order is anchor first, then rotate
    // Start at (0,0) -> anchor to (0.8,0.8) -> rotate 45° around (0.5,0.5)
    const ops2 = [_]OneArgFunctionPartial{
        .{ .rotate = .{ .elements = &[_]RotateArg{
            .{ .phi = 45.0, .point = .{ .point = .{ .x = 0.5, .y = 0.5 } } },
        } } },
        .{ .anchor = .{ .point = .{ .point = .{ .x = 0.8, .y = 0.8 } } } },
    };
    const r2 = extractTextPositionAndAngle(&ops2);
    // (0.8,0.8) rotated 45° around (0.5,0.5):
    // dx=0.3, dy=0.3 -> rotated: (0, 0.42426)
    // final = (0.5, 0.92426)
    try testing.expectApproxEqAbs(@as(f32, 0.5), r2.x, 0.001);
    try testing.expectApproxEqAbs(@as(f32, 0.92426), r2.y, 0.001);
    try testing.expectApproxEqAbs(@as(f32, 45.0), r2.angle, 0.001);

    // Anchor then rotate: execution order is rotate first, then anchor
    // Start at (0,0) -> rotate 45° around (0,0) -> anchor to (1,1)
    const ops3 = [_]OneArgFunctionPartial{
        .{ .anchor = .{ .point = .{ .point = .{ .x = 1.0, .y = 1.0 } } } },
        .{ .rotate = .{ .elements = &[_]RotateArg{
            .{ .phi = 45.0, .point = .{ .point = .{ .x = 0.0, .y = 0.0 } } },
        } } },
    };
    const r3 = extractTextPositionAndAngle(&ops3);
    // After rotate: (0,0) stays (0,0). Then anchor: (1,1)
    try testing.expectEqual(@as(f32, 1.0), r3.x);
    try testing.expectEqual(@as(f32, 1.0), r3.y);
    try testing.expectApproxEqAbs(@as(f32, 45.0), r3.angle, 0.001);

    // Scale then anchor: execution order is anchor first, then scale
    const ops4 = [_]OneArgFunctionPartial{
        .{ .scale = .{ .elements = &[_]ScaleArg{
            .{ .translation = .{ .x = 2.0, .y = 3.0 } },
        } } },
        .{ .anchor = .{ .point = .{ .point = .{ .x = 1.0, .y = 1.0 } } } },
    };
    const r4 = extractTextPositionAndAngle(&ops4);
    try testing.expectEqual(@as(f32, 2.0), r4.x);
    try testing.expectEqual(@as(f32, 3.0), r4.y);
    try testing.expectEqual(@as(f32, 0.0), r4.angle);

    // Multiple rotations: angles add, position rotates sequentially
    const ops5 = [_]OneArgFunctionPartial{
        .{ .rotate = .{ .elements = &[_]RotateArg{
            .{ .phi = 90.0, .point = .{ .point = .{ .x = 1.0, .y = 1.0 } } },
        } } },
        .{ .rotate = .{ .elements = &[_]RotateArg{
            .{ .phi = 90.0, .point = .{ .point = .{ .x = 0.0, .y = 0.0 } } },
        } } },
    };
    const r5 = extractTextPositionAndAngle(&ops5);
    // Start (0,0) -> rotate 90° around (0,0) -> still (0,0)
    // -> rotate 90° around (1,1): (0,0) -> (2,0)
    try testing.expectApproxEqAbs(@as(f32, 2.0), r5.x, 0.001);
    try testing.expectApproxEqAbs(@as(f32, 0.0), r5.y, 0.001);
    try testing.expectApproxEqAbs(@as(f32, 180.0), r5.angle, 0.001);

    // Non-point anchors are ignored (position stays at origin)
    const ops6 = [_]OneArgFunctionPartial{
        .{ .anchor = .{ .point = .{ .fraction = .{ .fromStart = 50, .element = .self } } } },
    };
    const r6 = extractTextPositionAndAngle(&ops6);
    try testing.expectEqual(@as(f32, 0.0), r6.x);
    try testing.expectEqual(@as(f32, 0.0), r6.y);
    try testing.expectEqual(@as(f32, 0.0), r6.angle);

    // Rotate around (self): position stays at anchor, angle accumulates
    const ops7 = [_]OneArgFunctionPartial{
        .{ .rotate = .{ .elements = &[_]RotateArg{
            .{ .phi = 45.0, .point = .self },
        } } },
        .{ .anchor = .{ .point = .{ .point = .{ .x = 0.5, .y = 0.5 } } } },
    };
    const r7 = extractTextPositionAndAngle(&ops7);
    // anchor first -> (0.5, 0.5), rotate around self -> stays (0.5, 0.5)
    try testing.expectEqual(@as(f32, 0.5), r7.x);
    try testing.expectEqual(@as(f32, 0.5), r7.y);
    try testing.expectApproxEqAbs(@as(f32, 45.0), r7.angle, 0.001);

    // Bare rotate with explicit center and no anchor: center becomes the default position
    const ops8 = [_]OneArgFunctionPartial{
        .{ .rotate = .{ .elements = &[_]RotateArg{
            .{ .phi = 45.0, .point = .{ .point = .{ .x = 0.5, .y = 0.5 } } },
        } } },
    };
    const r8 = extractTextPositionAndAngle(&ops8);
    // No anchor yet, so rotation center (0.5,0.5) is used as default position
    try testing.expectEqual(@as(f32, 0.5), r8.x);
    try testing.expectEqual(@as(f32, 0.5), r8.y);
    try testing.expectApproxEqAbs(@as(f32, 45.0), r8.angle, 0.001);
}

pub const OutputError = error{
    ArgumentInPairInvalid,
    WrongNumberOfOutputs,
    CannotDetermineExplicitPoint,
};

pub const ToExplicitPointError = error{
    CannotDetermineExplicitPoint,
    PolygonOutputShapeUnsupported,
    OutOfMemory,
};

pub const OutputsValidated = struct {
    transformationPairs: []const OutputTransformationPair,
};

// Validate 'Connection' to get 'OutputsValidated' if
// (a) outputName's in each transformationPairs of the connection is in 'outputs'
//     (if not `OutputError.ArgumentInPairInvalid` triggered)
// (b) the number of outputs is the same as the one specified in numberOfOutputs arg
//     (if not `OutputError.WrongNumberOfOutputs` triggered)
// Otherwise, one of the errors from OutputError is emitted.
//
// When the connection carries overlay items (axis `ft` or text overlays), the
// strict name check is relaxed: a transformation pair may reference an output
// name that is not listed in the outputs tuple. The overlays are extra items
// on the right-hand side that do not correspond to declared outputs, so the
// pair names can be introduced implicitly and are resolved positionally.
pub fn validateConnection(_: std.mem.Allocator, numberOfOutputs: u8, connection: Connection) !OutputsValidated {
    if (connection.outputs.len != numberOfOutputs) {
        return OutputError.WrongNumberOfOutputs;
    }

    const has_overlays = connection.axisOutputs.len > 0 or connection.textOutputs.len > 0;

    for (connection.transformationPairs) |pair| {
        var found = false;
        if (has_overlays) {
            found = true;
        } else {
            for (connection.outputs) |output| {
                if (std.mem.eql(u8, output.name, pair.outputName)) {
                    found = true;
                    break;
                }
            }
        }

        if (!found) {
            return OutputError.ArgumentInPairInvalid;
        }
    }

    return OutputsValidated{ .transformationPairs = connection.transformationPairs };
}

/// Serializes the connection as an explicit multiple-form outputs string, with
/// the output tuple and the transformation pairs expanded over `rows` rows:
/// row i uses the (i % count)-th entry. Only the rotation-relevant parts are
/// reconstructed; overlay text/axis outputs are not part of the rotation.
/// Used to show the effective mapping in --debug.
pub fn rotatedString(arena: std.mem.Allocator, connection: Connection, rows: u8) ![]const u8 {
    if (connection.outputs.len == 0 or connection.transformationPairs.len == 0) {
        return "(?) -> (?)";
    }

    var buf = std.ArrayList(u8).empty;
    try buf.append(arena, '(');
    for (0..rows) |i| {
        if (i > 0) try buf.appendSlice(arena, ", ");
        try buf.appendSlice(arena, connection.outputs[i % connection.outputs.len].name);
    }
    try buf.appendSlice(arena, ") -> (");
    for (0..rows) |i| {
        if (i > 0) try buf.appendSlice(arena, ", ");
        const pair = connection.transformationPairs[i % connection.transformationPairs.len];
        try appendTransformationPair(&buf, arena, pair);
    }
    try buf.append(arena, ')');
    return buf.toOwnedSlice(arena);
}

fn appendTransformationPair(buf: *std.ArrayList(u8), arena: std.mem.Allocator, pair: OutputTransformationPair) !void {
    if (pair.composite) |c| {
        try appendComposite(buf, arena, c);
        if (pair.power) |p| {
            try buf.appendSlice(arena, try std.fmt.allocPrint(arena, "^:{d}", .{p}));
        }
        try buf.append(arena, ' ');
        try buf.appendSlice(arena, pair.outputName);
        return;
    }
    const ops = pair.operation.ops;
    if (ops.len == 1 and ops[0] == .none) {
        try buf.appendSlice(arena, pair.outputName);
        return;
    }
    try buf.append(arena, '(');
    for (ops, 0..) |op, i| {
        if (i > 0) try buf.appendSlice(arena, " & ");
        try appendOp(buf, arena, op);
    }
    try buf.append(arena, ')');
    if (pair.power) |p| {
        try buf.appendSlice(arena, try std.fmt.allocPrint(arena, "^:{d}", .{p}));
    }
    try buf.append(arena, ' ');
    try buf.appendSlice(arena, pair.outputName);
}

fn appendComposite(buf: *std.ArrayList(u8), arena: std.mem.Allocator, c: Composite) anyerror!void {
    try buf.append(arena, '(');
    switch (c) {
        .hook => |h| {
            try appendTwoArgCombinator(buf, arena, h.combinator);
            try buf.append(arena, ' ');
            try appendCompositeInside(buf, arena, h.right);
        },
        .train => |t| {
            try appendCompositeInside(buf, arena, t.left);
            try buf.append(arena, ' ');
            try appendTwoArgCombinator(buf, arena, t.middle);
            try buf.append(arena, ' ');
            try appendCompositeInside(buf, arena, t.right);
        },
    }
    try buf.append(arena, ')');
}

fn appendCompositeInside(buf: *std.ArrayList(u8), arena: std.mem.Allocator, tine: CompositeInside) anyerror!void {
    switch (tine) {
        .inside => |c| try appendComposite(buf, arena, c.*),
        .nestedComposite => |c| try appendComposite(buf, arena, c.*),
        .power => |pc| {
            try buf.append(arena, '(');
            const ops = pc.compose.ops;
            for (ops, 0..) |op, i| {
                if (i > 0) try buf.appendSlice(arena, " & ");
                try appendOp(buf, arena, op);
            }
            try buf.append(arena, ')');
            try buf.appendSlice(arena, "^:");
            try buf.appendSlice(arena, std.fmt.allocPrint(arena, "{}", .{pc.times}) catch unreachable);
        },
        .stop => |op| try appendOp(buf, arena, op),
    }
}

fn appendTwoArgCombinator(buf: *std.ArrayList(u8), arena: std.mem.Allocator, comb: TwoArgCombinator) !void {
    _ = comb;
    try buf.appendSlice(arena, "with");
}

fn appendOp(buf: *std.ArrayList(u8), arena: std.mem.Allocator, op: OneArgFunctionPartial) !void {
    switch (op) {
        .none => {},
        .center => try buf.appendSlice(arena, "center"),
        .shift => |sh| {
            try buf.appendSlice(arena, "shift [");
            for (sh.vectors, 0..) |v, i| {
                if (i > 0) try buf.appendSlice(arena, ", ");
                try buf.appendSlice(arena, "[");
                try buf.appendSlice(arena, try std.fmt.allocPrint(arena, "{d}", .{v.x}));
                try buf.appendSlice(arena, ", ");
                try buf.appendSlice(arena, try std.fmt.allocPrint(arena, "{d}", .{v.y}));
                try buf.appendSlice(arena, "]");
            }
            try buf.appendSlice(arena, "]");
        },
        .anchor => |a| {
            try buf.appendSlice(arena, "anchor ");
            try appendGeneralPoint(buf, arena, a.point);
        },
        .rotate => |r| {
            try buf.appendSlice(arena, "r [");
            for (r.elements, 0..) |arg, i| {
                if (i > 0) try buf.appendSlice(arena, ", ");
                try appendFloat(buf, arena, arg.phi);
                try buf.appendSlice(arena, " a ");
                try appendGeneralPoint(buf, arena, arg.point);
            }
            try buf.append(arena, ']');
        },
        .scale => |s| {
            try buf.appendSlice(arena, "scale [");
            for (s.elements, 0..) |arg, i| {
                if (i > 0) try buf.appendSlice(arena, ", ");
                try appendVector(buf, arena, arg.translation);
            }
            try buf.append(arena, ']');
        },
        .mirror => |m| {
            try buf.appendSlice(arena, "mirror ");
            try appendTarget(buf, arena, m.target);
        },
        .project => |p| {
            try buf.appendSlice(arena, "project ");
            try appendTarget(buf, arena, p.target);
        },
        .orthogonal => |o| {
            try buf.appendSlice(arena, "orthogonal ");
            try appendTarget(buf, arena, o.target);
        },
    }
}

fn appendTarget(buf: *std.ArrayList(u8), arena: std.mem.Allocator, target: ProjectTarget) !void {
    switch (target) {
        .line => |l| {
            try buf.appendSlice(arena, "(y=");
            try appendFloat(buf, arena, l.b);
            try buf.appendSlice(arena, "x");
            if (l.c >= 0) {
                try buf.appendSlice(arena, "+");
            } else {
                try buf.appendSlice(arena, "-");
            }
            try appendFloat(buf, arena, if (l.c >= 0) l.c else -l.c);
            try buf.append(arena, ')');
        },
        .vector => |v| {
            try buf.appendSlice(arena, "vector ");
            try appendVector(buf, arena, v);
        },
        .point => |gp| {
            try appendGeneralPoint(buf, arena, gp);
        },
        .element => |ref| {
            try appendElementReference(buf, arena, ref);
        },
    }
}

fn appendElementReference(buf: *std.ArrayList(u8), arena: std.mem.Allocator, ref: ElementReference) !void {
    switch (ref) {
        .self => try buf.appendSlice(arena, "self"),
        .other => |name| try buf.appendSlice(arena, name),
    }
}

fn appendGeneralPoint(buf: *std.ArrayList(u8), arena: std.mem.Allocator, gp: GeneralPoint) !void {
    switch (gp) {
        .point => |p| {
            try buf.append(arena, '{');
            try buf.append(arena, '(');
            try appendFloat(buf, arena, p.x);
            try buf.appendSlice(arena, ",");
            try appendFloat(buf, arena, p.y);
            try buf.append(arena, ')');
            try buf.append(arena, '}');
        },
        .beginning => |ref| {
            try buf.appendSlice(arena, "(beg ");
            try appendElementReference(buf, arena, ref);
            try buf.append(arena, ')');
        },
        .end => |ref| {
            try buf.appendSlice(arena, "(e ");
            try appendElementReference(buf, arena, ref);
            try buf.append(arena, ')');
        },
        .middle => |ref| {
            try buf.appendSlice(arena, "(m ");
            try appendElementReference(buf, arena, ref);
            try buf.append(arena, ')');
        },
        .fraction => |f| {
            try buf.appendSlice(arena, "(");
            try buf.appendSlice(arena, try std.fmt.allocPrint(arena, "{d}% ", .{f.fromStart}));
            try appendElementReference(buf, arena, f.element);
            try buf.append(arena, ')');
        },
        .self => try buf.appendSlice(arena, "(self)"),
    }
}

fn appendVector(buf: *std.ArrayList(u8), arena: std.mem.Allocator, v: inputs.Vector) !void {
    try buf.append(arena, '[');
    try appendFloat(buf, arena, v.x);
    try buf.appendSlice(arena, ",");
    try appendFloat(buf, arena, v.y);
    try buf.append(arena, ']');
}

fn appendFloat(buf: *std.ArrayList(u8), arena: std.mem.Allocator, x: f32) !void {
    const s = try std.fmt.allocPrint(arena, "{d}", .{x});
    try buf.appendSlice(arena, s);
    if (std.mem.indexOfAny(u8, s, ".eE") == null) {
        try buf.appendSlice(arena, ".0");
    }
}

/// Converts a point from local frame coordinates to global coordinates.
///
/// The local frame is defined by:
///   - origin: current_origin
///   - x-axis: (current_x_axis_x, current_x_axis_y), a unit vector
///   - y-axis: (current_perp_x, current_perp_y), a unit vector perpendicular to x-axis
///
/// The conversion works by constructing two lines:
///   - line_x: parallel to x-axis, passing through `origin + anchor_y * perp`
///   - line_y: parallel to y-axis, passing through `origin + anchor_x * x_axis`
/// The intersection of these two lines gives the global position.
///
/// Example usage:
/// ```
/// const gp = computeAnchorGlobal(1.0, 2.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0);
/// // With identity frame, global = (1, 2)
/// ```
fn computeAnchorGlobal(
    anchor_x: f32,
    anchor_y: f32,
    current_origin_x: f32,
    current_origin_y: f32,
    current_x_axis_x: f32,
    current_x_axis_y: f32,
    current_perp_x: f32,
    current_perp_y: f32,
) inputs.Point {
    const local_px = anchor_x;
    const local_py = anchor_y;
    const line_x_p1_x = current_origin_x + local_py * current_perp_x;
    const line_x_p1_y = current_origin_y + local_py * current_perp_y;
    const line_x_p2_x = line_x_p1_x + current_x_axis_x;
    const line_x_p2_y = line_x_p1_y + current_x_axis_y;
    const line_x = Line.fromTwoPoints(line_x_p1_x, line_x_p1_y, line_x_p2_x, line_x_p2_y);
    const line_y_p1_x = current_origin_x + local_px * current_x_axis_x;
    const line_y_p1_y = current_origin_y + local_px * current_x_axis_y;
    const line_y_p2_x = line_y_p1_x + current_perp_x;
    const line_y_p2_y = line_y_p1_y + current_perp_y;
    const line_y = Line.fromTwoPoints(line_y_p1_x, line_y_p1_y, line_y_p2_x, line_y_p2_y);
    const global_point = line_y.intersection(&line_x);
    return global_point;
}

test "computeAnchorGlobal" {
    // Identity frame: origin=(0,0), x_axis=(1,0), perp=(0,1)
    // Anchor (1,2) -> global (1,2)
    const r1 = computeAnchorGlobal(1.0, 2.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0);
    try testing.expectEqual(@as(f32, 1.0), r1.x);
    try testing.expectEqual(@as(f32, 2.0), r1.y);

    // Non-identity frame: origin=(10,10), x_axis=(0,1), perp=(-1,0) (rotated 90° CW)
    // Anchor (2,3) local -> intersect frame lines
    const r2 = computeAnchorGlobal(2.0, 3.0, 10.0, 10.0, 0.0, 1.0, -1.0, 0.0);
    // line_x: origin + 3*perp = (10-3, 10) = (7,10), direction x_axis=(0,1)
    // line_y: origin + 2*x_axis = (10, 12), direction perp=(-1,0)
    // intersect: x=7, y=12
    try testing.expectEqual(@as(f32, 7.0), r2.x);
    try testing.expectEqual(@as(f32, 12.0), r2.y);
}

/// Updates the local coordinate frame after processing an anchor.
///
/// Sets the frame origin to the computed global position of the current anchor,
/// then derives the next x-axis direction from the delta to the next anchor.
/// The perpendicular is set as a 90° counter-clockwise rotation of the x-axis.
///
/// Example:
/// ```
/// var ox: f32 = 0, oy: f32 = 0;
/// var xax: f32 = 1, xay: f32 = 0;
/// var px: f32 = 0, py: f32 = 1;
/// updateCoordFrame(&ox, &oy, &xax, &xay, &px, &py,
///     0, 0, 5, 5, 3, 4);
/// // origin becomes (5,5), x_axis = (3,4) normalized = (0.6, 0.8), perp = (-0.8, 0.6)
/// ```
fn updateCoordFrame(
    current_origin_x: *f32,
    current_origin_y: *f32,
    current_x_axis_x: *f32,
    current_x_axis_y: *f32,
    current_perp_x: *f32,
    current_perp_y: *f32,
    anchor_x: f32,
    anchor_y: f32,
    global_x: f32,
    global_y: f32,
    next_anchor_x: f32,
    next_anchor_y: f32,
) void {
    current_origin_x.* = global_x;
    current_origin_y.* = global_y;
    const dx = next_anchor_x - anchor_x;
    const dy = next_anchor_y - anchor_y;
    const len = @sqrt(dx * dx + dy * dy);
    if (len > 1e-10) {
        current_x_axis_x.* = dx / len;
        current_x_axis_y.* = dy / len;
        current_perp_x.* = -current_x_axis_y.*;
        current_perp_y.* = current_x_axis_x.*;
    }
}

test "updateCoordFrame" {
    var ox: f32 = 0.0;
    var oy: f32 = 0.0;
    var xax: f32 = 1.0;
    var xay: f32 = 0.0;
    var px: f32 = 0.0;
    var py: f32 = 1.0;

    // anchor=(5,5), global=(5,5), next=(3,4)
    updateCoordFrame(&ox, &oy, &xax, &xay, &px, &py, 5.0, 5.0, 5.0, 5.0, 3.0, 4.0);
    try testing.expectEqual(@as(f32, 5.0), ox);
    try testing.expectEqual(@as(f32, 5.0), oy);
    // dx = 3-5 = -2, dy = 4-5 = -1, len = sqrt(5) ≈ 2.236
    try testing.expectApproxEqAbs(@as(f32, -2.0 / @sqrt(5.0)), xax, 0.001);
    try testing.expectApproxEqAbs(@as(f32, -1.0 / @sqrt(5.0)), xay, 0.001);
    // perp = (-xay, xax)
    try testing.expectApproxEqAbs(@as(f32, 1.0 / @sqrt(5.0)), px, 0.001);
    try testing.expectApproxEqAbs(@as(f32, -2.0 / @sqrt(5.0)), py, 0.001);
}

/// Generates a polyline of anchor ops from a start point and vectors in a local frame.
///
/// Each vector (x, y) is transformed to global via: x * x_axis + y * perp.
/// The first op anchors at the start point; subsequent ops anchor at successively displaced points.
/// Returns `OneArgFunctionPartial` with `len = vectors.len + 1`.
///
/// Example:
/// ```
/// const ops = try generateCoordPolyline(a, &.{.{1,0}, {0,1}}, 0, 0, 1, 0, 0, 1);
/// // ops[0] = anchor (0,0), ops[1] = anchor (1,0), ops[2] = anchor (1,1)
/// ```
fn generateCoordPolyline(
    allocator: std.mem.Allocator,
    vectors: []const inputs.Vector,
    start_x: f32,
    start_y: f32,
    x_axis_x: f32,
    x_axis_y: f32,
    perp_x: f32,
    perp_y: f32,
) ![]OneArgFunctionPartial {
    const num_points = vectors.len + 1;
    var ops = try allocator.alloc(OneArgFunctionPartial, num_points);
    ops[0] = anchorOp(inputs.Point{ .x = start_x, .y = start_y });
    var cur_x: f32 = start_x;
    var cur_y: f32 = start_y;
    for (vectors, 0..) |v, j| {
        const gx = v.x * x_axis_x + v.y * perp_x;
        const gy = v.x * x_axis_y + v.y * perp_y;
        cur_x += gx;
        cur_y += gy;
        ops[j + 1] = anchorOp(inputs.Point{ .x = cur_x, .y = cur_y });
    }
    return ops;
}

test "generateCoordPolyline" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const vectors = [_]inputs.Vector{ .{ .x = 2.0, .y = 0.0 }, .{ .x = 0.0, .y = 3.0 } };
    const ops = try generateCoordPolyline(a, &vectors, 1.0, 1.0, 1.0, 0.0, 0.0, 1.0);
    defer a.free(ops);

    try testing.expectEqual(@as(usize, 3), ops.len);
    try testing.expectEqual(@as(f32, 1.0), ops[0].anchor.point.point.x);
    try testing.expectEqual(@as(f32, 1.0), ops[0].anchor.point.point.y);
    // vector (2,0) in identity frame -> (3, 1)
    try testing.expectEqual(@as(f32, 3.0), ops[1].anchor.point.point.x);
    try testing.expectEqual(@as(f32, 1.0), ops[1].anchor.point.point.y);
    // vector (1, -2) in rotated frame
    const vectors2 = [_]inputs.Vector{ .{ .x = 1.0, .y = 0.0 }, .{ .x = 0.0, .y = -2.0 } };
    const ops2 = try generateCoordPolyline(a, &vectors2, 0.0, 0.0, 0.0, 1.0, -1.0, 0.0);
    defer a.free(ops2);
    // (1,0) in (x_axis=(0,1), perp=(-1,0)) -> (0,1)
    // (0,-2) in (x_axis=(0,1), perp=(-1,0)) -> (2,0)
    try testing.expectEqual(@as(f32, 0.0), ops2[0].anchor.point.point.x);
    try testing.expectEqual(@as(f32, 0.0), ops2[0].anchor.point.point.y);
    try testing.expectEqual(@as(f32, 0.0), ops2[1].anchor.point.point.x);
    try testing.expectEqual(@as(f32, 1.0), ops2[1].anchor.point.point.y);
    try testing.expectEqual(@as(f32, 2.0), ops2[2].anchor.point.point.x);
    try testing.expectEqual(@as(f32, 1.0), ops2[2].anchor.point.point.y);
}

/// Counts input vectors for the given output index and returns an allocated slice of them.
/// Caller owns the returned slice.
///
/// Example:
/// ```
/// const vectors = try collectVectors(a, inp, 0);
/// // vectors now contains all InputElement.vector values from inp.input[0]
/// ```
fn collectVectors(allocator: std.mem.Allocator, inp: inputs.Inputs, idx: usize, coordinate_type: CoordinateType, orientation: CoordinateOrientation) ![]inputs.Vector {
    var count: usize = 0;
    if (idx < inp.input.len) {
        for (inp.input[idx].row) |elem| {
            switch (elem) {
                .vector => count += 1,
                .vectors => |vs| count += vs.len,
                .point => {},
                .polygon, .matrix2d => {},
            }
        }
    }
    var vectors = try allocator.alloc(inputs.Vector, count);
    var vidx: usize = 0;
    var cumulative_angle: f32 = 0.0;
    if (idx < inp.input.len) {
        for (inp.input[idx].row) |elem| {
            switch (elem) {
                .vector => |v| {
                    var vr = v;
                    if (coordinate_type == .polar) {
                        if (orientation == .coord) {
                            vr = inputs.polarVectorToCartesian(v);
                        } else {
                            cumulative_angle += v.y;
                            vr = inputs.polarVectorToCartesian(.{ .x = v.x, .y = cumulative_angle });
                        }
                    }
                    vectors[vidx] = vr;
                    vidx += 1;
                },
                .vectors => |vs| {
                    for (vs) |v| {
                        var vr = v;
                        if (coordinate_type == .polar) {
                            if (orientation == .coord) {
                                vr = inputs.polarVectorToCartesian(v);
                            } else {
                                cumulative_angle += v.y;
                                vr = inputs.polarVectorToCartesian(.{ .x = v.x, .y = cumulative_angle });
                            }
                        }
                        vectors[vidx] = vr;
                        vidx += 1;
                    }
                },
                .point => {},
                .polygon, .matrix2d => {},
            }
        }
    }
    return vectors;
}

/// Builds the base polyline for a compose that contains no anchor op: the
/// element's own geometry. Point elements become a polyline through their
/// points; otherwise vectors are accumulated from the origin.
fn collectBasePolyline(allocator: std.mem.Allocator, inp: inputs.Inputs, idx: usize, vectors: []const inputs.Vector) ![]inputs.Point {
    if (idx < inp.input.len) {
        var points = std.ArrayList(inputs.Point).empty;
        errdefer points.deinit(allocator);
        for (inp.input[idx].row) |elem| {
            switch (elem) {
                .point => |p| try points.append(allocator, p),
                .polygon => |rings| for (rings) |ring| {
                    for (ring) |p| try points.append(allocator, p);
                },
                else => {},
            }
        }
        if (points.items.len > 0) {
            return points.toOwnedSlice(allocator);
        }
        points.deinit(allocator);
    }
    var poly = try allocator.alloc(inputs.Point, vectors.len + 1);
    poly[0] = inputs.Point{ .x = 0, .y = 0 };
    var cur = poly[0];
    for (vectors, 0..) |v, j| {
        cur = inputs.Point{ .x = cur.x + v.x, .y = cur.y + v.y };
        poly[j + 1] = cur;
    }
    return poly;
}

test "collectVectors" {
    const v1 = inputs.InputElement{ .vector = .{ .x = 1.0, .y = 2.0 } };
    const v2 = inputs.InputElement{ .vector = .{ .x = 3.0, .y = 4.0 } };
    const p = inputs.InputElement{ .point = .{ .x = 5.0, .y = 6.0 } };
    const row = inputs.InputElementRow{ .row = &[3]inputs.InputElement{ v1, v2, p } };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const vectors = try collectVectors(a, inp, 0, .xy, .fixed);
    defer a.free(vectors);
    try testing.expectEqual(@as(usize, 2), vectors.len);
    try testing.expectEqual(@as(f32, 1.0), vectors[0].x);
    try testing.expectEqual(@as(f32, 2.0), vectors[0].y);
    try testing.expectEqual(@as(f32, 3.0), vectors[1].x);
    try testing.expectEqual(@as(f32, 4.0), vectors[1].y);

    // idx out of range -> empty
    const empty = try collectVectors(a, inp, 5, .xy, .fixed);
    try testing.expectEqual(@as(usize, 0), empty.len);

    // polar multi-segment in fixed mode: cumulative angles
    const pv1 = inputs.InputElement{ .vector = .{ .x = 1.0, .y = 0.0 } };
    const pv2 = inputs.InputElement{ .vector = .{ .x = 1.0, .y = 90.0 } };
    const polar_row = inputs.InputElementRow{ .row = &[2]inputs.InputElement{ pv1, pv2 } };
    const polar_inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{polar_row} };
    const polar_fixed = try collectVectors(a, polar_inp, 0, .polar, .fixed);
    defer a.free(polar_fixed);
    try testing.expectEqual(@as(usize, 2), polar_fixed.len);
    try testing.expectApproxEqAbs(@as(f32, 1.0), polar_fixed[0].x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 0.0), polar_fixed[0].y, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 0.0), polar_fixed[1].x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 1.0), polar_fixed[1].y, 0.0001);

    // polar multi-segment in coord mode: absolute angles
    const polar_coord = try collectVectors(a, polar_inp, 0, .polar, .coord);
    defer a.free(polar_coord);
    try testing.expectEqual(@as(usize, 2), polar_coord.len);
    try testing.expectApproxEqAbs(@as(f32, 1.0), polar_coord[0].x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 0.0), polar_coord[0].y, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 0.0), polar_coord[1].x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 1.0), polar_coord[1].y, 0.0001);
}

test "collectBasePolyline" {
    const row = inputs.InputElementRow{ .row = &[3]inputs.InputElement{
        inputs.InputElement{ .point = .{ .x = 5.0, .y = 6.0 } },
        inputs.InputElement{ .point = .{ .x = 7.0, .y = 8.0 } },
        inputs.InputElement{ .vector = .{ .x = 1.0, .y = 2.0 } },
    } };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const vectors = try collectVectors(a, inp, 0, .xy, .fixed);
    defer a.free(vectors);

    const base = try collectBasePolyline(a, inp, 0, vectors);
    defer a.free(base);
    try testing.expectEqual(@as(usize, 2), base.len);
    try testing.expectEqual(@as(f32, 5.0), base[0].x);
    try testing.expectEqual(@as(f32, 6.0), base[0].y);
    try testing.expectEqual(@as(f32, 7.0), base[1].x);
    try testing.expectEqual(@as(f32, 8.0), base[1].y);

    const empty_row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{
        inputs.InputElement{ .vector = .{ .x = 1.0, .y = 2.0 } },
    } };
    const empty_inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{empty_row} };
    const v2 = try collectVectors(a, empty_inp, 0, .xy, .fixed);
    defer a.free(v2);
    const base2 = try collectBasePolyline(a, empty_inp, 0, v2);
    defer a.free(base2);
    try testing.expectEqual(@as(usize, 2), base2.len);
    try testing.expectEqual(@as(f32, 0.0), base2[0].x);
    try testing.expectEqual(@as(f32, 0.0), base2[0].y);
    try testing.expectEqual(@as(f32, 1.0), base2[1].x);
    try testing.expectEqual(@as(f32, 2.0), base2[1].y);

    // Polygon rows flatten every ring vertex into the base polyline, in order.
    const ring_a = &[2]inputs.Point{
        .{ .x = 1.0, .y = 1.0 },
        .{ .x = 2.0, .y = 1.0 },
    };
    const ring_b = &[1]inputs.Point{
        .{ .x = 5.0, .y = 5.0 },
    };
    const poly_row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{
        inputs.InputElement{ .polygon = &[2][]const inputs.Point{ ring_a, ring_b } },
    } };
    const poly_inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{poly_row} };
    const pv = try collectVectors(a, poly_inp, 0, .xy, .fixed);
    defer a.free(pv);
    try testing.expectEqual(@as(usize, 0), pv.len);
    const poly_base = try collectBasePolyline(a, poly_inp, 0, pv);
    defer a.free(poly_base);
    try testing.expectEqual(@as(usize, 3), poly_base.len);
    try testing.expectEqual(@as(f32, 1.0), poly_base[0].x);
    try testing.expectEqual(@as(f32, 1.0), poly_base[0].y);
    try testing.expectEqual(@as(f32, 2.0), poly_base[1].x);
    try testing.expectEqual(@as(f32, 1.0), poly_base[1].y);
    try testing.expectEqual(@as(f32, 5.0), poly_base[2].x);
    try testing.expectEqual(@as(f32, 5.0), poly_base[2].y);
}

/// Counts explicit point anchors in a composition and returns them in reverse order.
/// Reverse order matches `&` composition semantics where the last operation is applied first.
/// Caller owns the returned slice.
///
/// Example:
/// ```
/// const ops = [_]OneArgFunctionPartial{
///     .{ .anchor = .{ .point = .{ .point = .{2,2} } } },
///     .{ .anchor = .{ .point = .{ .point = .{1,1} } } },
/// };
/// const anchors = try collectAnchorsReversed(a, &ops);
/// // anchors = [(1,1), (2,2)]  — reversed order
/// ```
fn collectAnchorsReversed(allocator: std.mem.Allocator, ops: []const OneArgFunctionPartial) ![]inputs.Point {
    var count: usize = 0;
    for (ops) |op| {
        if (op == .anchor and op.anchor.point == .point) {
            count += 1;
        }
    }
    var anchors = try allocator.alloc(inputs.Point, count);
    var idx: usize = count;
    for (ops) |op| {
        if (op == .anchor and op.anchor.point == .point) {
            idx -= 1;
            anchors[idx] = op.anchor.point.point;
        }
    }
    return anchors;
}

test "collectAnchorsReversed" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // Two explicit-point anchors, one non-anchor op (should be skipped)
    const ops = [_]OneArgFunctionPartial{
        .{ .anchor = .{ .point = .{ .point = .{ .x = 2.0, .y = 2.0 } } } },
        .{ .rotate = RotatePartial{ .elements = &.{} } },
        .{ .anchor = .{ .point = .{ .point = .{ .x = 1.0, .y = 1.0 } } } },
    };
    const anchors = try collectAnchorsReversed(a, &ops);
    defer a.free(anchors);
    try testing.expectEqual(@as(usize, 2), anchors.len);
    // Reversed order: (1,1) first, then (2,2)
    try testing.expectEqual(@as(f32, 1.0), anchors[0].x);
    try testing.expectEqual(@as(f32, 1.0), anchors[0].y);
    try testing.expectEqual(@as(f32, 2.0), anchors[1].x);
    try testing.expectEqual(@as(f32, 2.0), anchors[1].y);

    // Non-point anchor (fraction) should be skipped
    const frac = GeneralPoint{ .fraction = .{ .fromStart = 50, .element = .self } };
    const ops2 = [_]OneArgFunctionPartial{
        .{ .anchor = .{ .point = .{ .point = .{ .x = 5.0, .y = 5.0 } } } },
        .{ .anchor = .{ .point = frac } },
    };
    const anchors2 = try collectAnchorsReversed(a, &ops2);
    defer a.free(anchors2);
    try testing.expectEqual(@as(usize, 1), anchors2.len);
}

test "sumInputVectors" {
    // Two vectors: [1,2] + [3,4] = [4,6]
    const v1 = inputs.InputElement{ .vector = .{ .x = 1.0, .y = 2.0 } };
    const v2 = inputs.InputElement{ .vector = .{ .x = 3.0, .y = 4.0 } };
    const row = inputs.InputElementRow{ .row = &[2]inputs.InputElement{ v1, v2 } };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const sum = sumInputVectors(inp, 0, .xy);
    try testing.expectEqual(@as(f32, 4.0), sum.x);
    try testing.expectEqual(@as(f32, 6.0), sum.y);

    // idx out of range -> (0,0)
    const sum2 = sumInputVectors(inp, 5, .xy);
    try testing.expectEqual(@as(f32, 0.0), sum2.x);
    try testing.expectEqual(@as(f32, 0.0), sum2.y);

    // Point elements are skipped
    const p = inputs.InputElement{ .point = .{ .x = 10.0, .y = 20.0 } };
    const v3 = inputs.InputElement{ .vector = .{ .x = -1.0, .y = 1.0 } };
    const row2 = inputs.InputElementRow{ .row = &[2]inputs.InputElement{ p, v3 } };
    const inp2 = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row2} };
    const sum3 = sumInputVectors(inp2, 0, .xy);
    try testing.expectEqual(@as(f32, -1.0), sum3.x);
    try testing.expectEqual(@as(f32, 1.0), sum3.y);

    // polar multi-segment cumulative angles
    const pv1 = inputs.InputElement{ .vector = .{ .x = 1.0, .y = 0.0 } };
    const pv2 = inputs.InputElement{ .vector = .{ .x = 1.0, .y = 90.0 } };
    const polar_row = inputs.InputElementRow{ .row = &[2]inputs.InputElement{ pv1, pv2 } };
    const polar_inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{polar_row} };
    const polar_sum = sumInputVectors(polar_inp, 0, .polar);
    try testing.expectApproxEqAbs(@as(f32, 1.0), polar_sum.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 1.0), polar_sum.y, 0.0001);
}

/// Sums all input vectors for the given output index into a single (x, y) pair.
///
/// Example:
/// ```
/// const sum = sumInputVectors(inp, 0);
/// // sum.x = total x displacement, sum.y = total y displacement
/// ```
fn sumInputVectors(inp: inputs.Inputs, idx: usize, coordinate_type: CoordinateType) struct { x: f32, y: f32 } {
    var input_x: f32 = 0.0;
    var input_y: f32 = 0.0;
    var cumulative_angle: f32 = 0.0;
    if (idx < inp.input.len) {
        const row = inp.input[idx];
        for (row.row) |elem| {
            switch (elem) {
                .vector => |v| {
                    const resolved = if (coordinate_type == .polar) blk: {
                        cumulative_angle += v.y;
                        break :blk inputs.polarVectorToCartesian(.{ .x = v.x, .y = cumulative_angle });
                    } else v;
                    input_x += resolved.x;
                    input_y += resolved.y;
                },
                .vectors => |vs| {
                    for (vs) |v| {
                        const resolved = if (coordinate_type == .polar) blk: {
                            cumulative_angle += v.y;
                            break :blk inputs.polarVectorToCartesian(.{ .x = v.x, .y = cumulative_angle });
                        } else v;
                        input_x += resolved.x;
                        input_y += resolved.y;
                    }
                },
                .point => {},
                .polygon, .matrix2d => {},
            }
        }
    }
    return .{ .x = input_x, .y = input_y };
}

test "flattenPolylinesToOps" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // Two polylines: [(1,1),(2,2)] and [(3,3)]
    const poly1 = try a.alloc(inputs.Point, 2);
    poly1[0] = .{ .x = 1.0, .y = 1.0 };
    poly1[1] = .{ .x = 2.0, .y = 2.0 };
    const poly2 = try a.alloc(inputs.Point, 1);
    poly2[0] = .{ .x = 3.0, .y = 3.0 };

    const polylines = try a.alloc([]inputs.Point, 2);
    polylines[0] = poly1;
    polylines[1] = poly2;

    const result = try flattenPolylinesToOps(a, polylines, 2, "out");
    try testing.expectEqualStrings("out", result.outputName);
    try testing.expectEqual(@as(usize, 3), result.operation.ops.len);
    try testing.expectEqual(@as(f32, 1.0), result.operation.ops[0].anchor.point.point.x);
    try testing.expectEqual(@as(f32, 2.0), result.operation.ops[1].anchor.point.point.x);
    try testing.expectEqual(@as(f32, 3.0), result.operation.ops[2].anchor.point.point.x);
    // polylines should be freed by flattenPolylinesToOps — don't free them here
}

/// Returns all rings in source order for a row containing only polygon groups.
/// A single group is borrowed directly; multiple groups are flattened into a
/// newly allocated ring-index slice without copying any vertices. Mixed rows
/// retain their generic point behavior but have no polygon template.
fn polygonTemplate(allocator: std.mem.Allocator, inp: inputs.Inputs, idx: usize) ToExplicitPointError!?[]const []const inputs.Point {
    if (idx >= inp.input.len) return null;
    var template: ?[]const []const inputs.Point = null;
    var ring_count: usize = 0;
    var group_count: usize = 0;
    for (inp.input[idx].row) |elem| {
        switch (elem) {
            .polygon => |rings| {
                if (template == null) template = rings;
                ring_count += rings.len;
                group_count += 1;
            },
            else => return null,
        }
    }
    if (group_count <= 1) return template;

    const combined = try allocator.alloc([]const inputs.Point, ring_count);
    var next: usize = 0;
    for (inp.input[idx].row) |elem| {
        switch (elem) {
            .polygon => |rings| for (rings) |ring| {
                combined[next] = ring;
                next += 1;
            },
            else => unreachable,
        }
    }
    return combined;
}

fn rawPolygonSteps(allocator: std.mem.Allocator, inp: inputs.Inputs, idx: usize) ToExplicitPointError!?[]const PolygonStep {
    const template = (try polygonTemplate(allocator, inp, idx)) orelse return null;
    const steps = try allocator.alloc(PolygonStep, 1);
    steps[0] = .{ .rings = template };
    return steps;
}

/// Copies each transformed polyline into explicit polygon steps before the
/// generic flattener releases it. Full-size polylines use the original ring
/// lengths; a one-point result (notably `center`) becomes one one-point ring.
fn polygonStepsFromPolylines(
    allocator: std.mem.Allocator,
    polylines: [][]inputs.Point,
    poly_count: usize,
    inp: inputs.Inputs,
    idx: usize,
) ToExplicitPointError!?[]const PolygonStep {
    const template = (try polygonTemplate(allocator, inp, idx)) orelse return null;
    var total_points: usize = 0;
    for (template) |ring| total_points += ring.len;

    const steps = try allocator.alloc(PolygonStep, poly_count);
    for (0..poly_count) |step_idx| {
        const poly = polylines[step_idx];
        if (poly.len == total_points) {
            const rings = try allocator.alloc([]const inputs.Point, template.len);
            var offset: usize = 0;
            for (template, 0..) |ring, ring_idx| {
                rings[ring_idx] = try allocator.dupe(inputs.Point, poly[offset .. offset + ring.len]);
                offset += ring.len;
            }
            steps[step_idx] = .{ .rings = rings };
        } else if (poly.len == 1) {
            const rings = try allocator.alloc([]const inputs.Point, 1);
            rings[0] = try allocator.dupe(inputs.Point, poly);
            steps[step_idx] = .{ .rings = rings };
        } else {
            return ToExplicitPointError.PolygonOutputShapeUnsupported;
        }
    }
    return steps;
}

fn flattenPolylinesForInput(
    allocator: std.mem.Allocator,
    polylines: [][]inputs.Point,
    poly_count: usize,
    output_name: []const u8,
    inp: inputs.Inputs,
    idx: usize,
) ToExplicitPointError!OutputTransformationPair {
    const polygon_steps = try polygonStepsFromPolylines(allocator, polylines, poly_count, inp, idx);
    var pair = try flattenPolylinesToOps(allocator, polylines, poly_count, output_name);
    pair.polygonSteps = polygon_steps;
    return pair;
}

/// Flattens processed polylines back into a sequence of anchor ops and frees the polylines.
/// Each polyline point becomes a separate anchor operation.
///
/// Example:
/// ```
/// const polylines = try a.alloc([]inputs.Point, 1);
/// polylines[0] = &[_]inputs.Point{.{1,1}, .{2,2}};
/// const result = try flattenPolylinesToOps(a, polylines, 1, "out");
/// // result.operation.ops = [anchor (1,1), anchor (2,2)]
/// ```
fn flattenPolylinesToOps(allocator: std.mem.Allocator, polylines: [][]inputs.Point, poly_count: usize, output_name: []const u8) !OutputTransformationPair {
    var total_points: usize = 0;
    for (0..poly_count) |j| total_points += polylines[j].len;

    var new_ops = try allocator.alloc(OneArgFunctionPartial, total_points);
    var op_idx: usize = 0;
    for (0..poly_count) |j| {
        const poly = polylines[j];
        for (poly) |p| {
            new_ops[op_idx] = OneArgFunctionPartial{ .anchor = .{ .point = .{ .point = p } } };
            op_idx += 1;
        }
    }

    for (0..poly_count) |j| allocator.free(polylines[j]);
    allocator.free(polylines);

    return OutputTransformationPair{
        .outputName = output_name,
        .operation = .{ .ops = new_ops },
    };
}

test "processCoordNoVectors" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const anchors = [_]inputs.Point{ .{ .x = 1.0, .y = 1.0 }, .{ .x = 2.0, .y = 2.0 } };
    const ops = try processCoordNoVectors(a, &anchors);
    defer a.free(ops);

    // 2 anchors -> 4 ops (begin+end per anchor)
    try testing.expectEqual(@as(usize, 4), ops.len);
    // Anchor 0 at (1,1) in global frame
    try testing.expectEqual(@as(f32, 1.0), ops[0].anchor.point.point.x);
    try testing.expectEqual(@as(f32, 1.0), ops[0].anchor.point.point.y);
    try testing.expectEqual(@as(f32, 1.0), ops[1].anchor.point.point.x);
    try testing.expectEqual(@as(f32, 1.0), ops[1].anchor.point.point.y);
    // Frame after anchor 0: origin=(1,1), x_axis=(0.707,0.707), perp=(-0.707,0.707)
    // Anchor 1 at (2,2) local -> global via line intersection: (1.0, 3.8284)
    try testing.expectApproxEqAbs(@as(f32, 1.0), ops[2].anchor.point.point.x, 0.01);
    try testing.expectApproxEqAbs(@as(f32, 3.8284), ops[2].anchor.point.point.y, 0.01);
    try testing.expectApproxEqAbs(@as(f32, 1.0), ops[3].anchor.point.point.x, 0.01);
    try testing.expectApproxEqAbs(@as(f32, 3.8284), ops[3].anchor.point.point.y, 0.01);
}

/// Generates begin/end ops for each anchor in coord mode when there are no input vectors.
/// Each anchor produces a (begin, end) point pair — both set to the same global position
/// (no displacement since there are no vectors to apply).
///
/// Steps:
/// - Initialize frame at first anchor's absolute position with x-axis = (1,0), y-axis = (0,1)
/// - For each anchor:
///   - Anchor 0: placed at its absolute (anchor_x, anchor_y)
///   - Anchor i>0: compute global position via line intersection of two lines:
///     line_x = origin + local_b * perp direction (running parallel to x-axis)
///     line_y = origin + local_a * x-axis direction (running parallel to y-axis)
///     The intersection gives the global point in the local frame
///   - Emit begin and end ops at this global position
///   - Update frame origin to the computed global position
///   - Derive next x-axis direction from (anchors[i+1] - anchor_i), normalize, set perpendicular
///
/// Example:
/// ```
/// const ops = try processCoordNoVectors(a, &.{.{1,1}, .{2,2}});
/// // ops.len = 4: [(1,1),(1,1),(2,2),(2,2)]
/// ```
fn processCoordNoVectors(allocator: std.mem.Allocator, anchors: []const inputs.Point) ![]OneArgFunctionPartial {
    var new_ops = try allocator.alloc(OneArgFunctionPartial, 2 * anchors.len);
    var cur_origin_x: f32 = anchors[0].x;
    var cur_origin_y: f32 = anchors[0].y;
    var cur_x_axis_x: f32 = 1.0;
    var cur_x_axis_y: f32 = 0.0;
    var cur_perp_x: f32 = 0.0;
    var cur_perp_y: f32 = 1.0;

    for (0..anchors.len) |i| {
        const anchor_x = anchors[i].x;
        const anchor_y = anchors[i].y;

        const global_pt = if (i == 0)
            inputs.Point{ .x = anchor_x, .y = anchor_y }
        else
            computeAnchorGlobal(anchor_x, anchor_y, cur_origin_x, cur_origin_y, cur_x_axis_x, cur_x_axis_y, cur_perp_x, cur_perp_y);
        const global_x = global_pt.x;
        const global_y = global_pt.y;

        new_ops[i * 2] = anchorOp(inputs.Point{ .x = global_x, .y = global_y });
        new_ops[i * 2 + 1] = anchorOp(inputs.Point{ .x = global_x, .y = global_y });

        if (i < anchors.len - 1) {
            updateCoordFrame(&cur_origin_x, &cur_origin_y, &cur_x_axis_x, &cur_x_axis_y, &cur_perp_x, &cur_perp_y, anchor_x, anchor_y, global_x, global_y, anchors[i + 1].x, anchors[i + 1].y);
        }
    }
    return new_ops;
}

test "processCoordAllSteps" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // 2 anchors, 1 vector -> 2 * (1+1) = 4 ops
    const anchors = [_]inputs.Point{ .{ .x = 1.0, .y = 1.0 }, .{ .x = 2.0, .y = 2.0 } };
    const vectors = [_]inputs.Vector{.{ .x = 1.0, .y = 0.0 }};
    const ops = try processCoordAllSteps(a, &anchors, &vectors);
    defer a.free(ops);

    try testing.expectEqual(@as(usize, 4), ops.len);
    // Step 0 (global frame, anchor 1,1): ops 0-1
    try testing.expectEqual(@as(f32, 1.0), ops[0].anchor.point.point.x);
    try testing.expectEqual(@as(f32, 1.0), ops[0].anchor.point.point.y);
    try testing.expectEqual(@as(f32, 2.0), ops[1].anchor.point.point.x);
    try testing.expectEqual(@as(f32, 1.0), ops[1].anchor.point.point.y);
    // Step 1 (rotated frame along (1,1)->(2,2), anchor 2,2): ops 2-3
    // x_axis = (1,1)/sqrt(2) ≈ (0.707,0.707), perp = (-0.707,0.707)
    // Frame origin after step 0: (1,1), x_axis=(0.707,0.707), perp=(-0.707,0.707)
    // Anchor 2,2 local -> global via line intersection: (1.0, 3.8284)
    try testing.expectApproxEqAbs(@as(f32, 1.0), ops[2].anchor.point.point.x, 0.01);
    try testing.expectApproxEqAbs(@as(f32, 3.8284), ops[2].anchor.point.point.y, 0.01);
    // vector (1,0) in frame -> gx=1*0.707+0*(-0.707)=0.707, gy=1*0.707+0*0.707=0.707
    // global end = (1+0.707, 3.828+0.707) ≈ (1.707, 4.535)
    try testing.expectApproxEqAbs(@as(f32, 1.7071), ops[3].anchor.point.point.x, 0.01);
    try testing.expectApproxEqAbs(@as(f32, 4.5355), ops[3].anchor.point.point.y, 0.01);
}

/// Generates polylines for all intermediate anchor steps in coord mode (plot_steps == .all).
///
/// Steps:
/// - Initialize frame at first anchor's absolute position
/// - For each anchor:
///   - Anchor 0: placed at (anchor_x, anchor_y)
///   - Anchor i>0: compute global position via line intersection (local frame to global)
///   - Generate a full polyline at this global position: start point + vectors transformed
///     through the local frame (each vector's (x, y) is converted via x_axis and perp)
///   - Append polyline points to a flat output array
///   - Update frame for the next anchor using the delta (anchors[i+1] - anchor_i)
///
/// Example:
/// ```
/// const ops = try processCoordAllSteps(a, &.{.{1,1}, .{2,2}}, &.{.{1,0}});
/// // ops.len = 4 (2 anchors * (1 vector + 1))
/// ```
fn processCoordAllSteps(allocator: std.mem.Allocator, anchors: []const inputs.Point, vectors: []const inputs.Vector) ![]OneArgFunctionPartial {
    const num_points = anchors.len * (vectors.len + 1);
    var all_ops = try allocator.alloc(OneArgFunctionPartial, num_points);

    var cur_origin_x: f32 = anchors[0].x;
    var cur_origin_y: f32 = anchors[0].y;
    var cur_x_axis_x: f32 = 1.0;
    var cur_x_axis_y: f32 = 0.0;
    var cur_perp_x: f32 = 0.0;
    var cur_perp_y: f32 = 1.0;

    var op_idx: usize = 0;
    for (0..anchors.len) |i| {
        const anchor_x = anchors[i].x;
        const anchor_y = anchors[i].y;

        var global_x: f32 = anchor_x;
        var global_y: f32 = anchor_y;
        if (i > 0) {
            const gp = computeAnchorGlobal(anchor_x, anchor_y, cur_origin_x, cur_origin_y, cur_x_axis_x, cur_x_axis_y, cur_perp_x, cur_perp_y);
            global_x = gp.x;
            global_y = gp.y;
        }

        const step_ops = try generateCoordPolyline(allocator, vectors, global_x, global_y, cur_x_axis_x, cur_x_axis_y, cur_perp_x, cur_perp_y);
        defer allocator.free(step_ops);
        for (step_ops, 0..) |op, j| {
            all_ops[op_idx + j] = op;
        }
        op_idx += step_ops.len;

        if (i < anchors.len - 1) {
            updateCoordFrame(&cur_origin_x, &cur_origin_y, &cur_x_axis_x, &cur_x_axis_y, &cur_perp_x, &cur_perp_y, anchor_x, anchor_y, global_x, global_y, anchors[i + 1].x, anchors[i + 1].y);
        }
    }

    return all_ops;
}

test "processCoordLastStep" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // Single anchor: acts like global frame, vectors applied directly
    const anchors1 = [_]inputs.Point{.{ .x = 3.0, .y = 4.0 }};
    const vectors1 = [_]inputs.Vector{.{ .x = 1.0, .y = 2.0 }};
    const ops1 = try processCoordLastStep(a, &anchors1, &vectors1);
    defer a.free(ops1);
    try testing.expectEqual(@as(usize, 2), ops1.len);
    try testing.expectEqual(@as(f32, 3.0), ops1[0].anchor.point.point.x);
    try testing.expectEqual(@as(f32, 4.0), ops1[0].anchor.point.point.y);
    try testing.expectEqual(@as(f32, 4.0), ops1[1].anchor.point.point.x);
    try testing.expectEqual(@as(f32, 6.0), ops1[1].anchor.point.point.y);

    // Two anchors: walk frame through both, only emit polyline at last
    const anchors2 = [_]inputs.Point{ .{ .x = 1.0, .y = 1.0 }, .{ .x = 2.0, .y = 2.0 } };
    const vectors2 = [_]inputs.Vector{.{ .x = 1.0, .y = 1.0 }};
    const ops2 = try processCoordLastStep(a, &anchors2, &vectors2);
    defer a.free(ops2);
    try testing.expectEqual(@as(usize, 2), ops2.len);
}

/// Generates a single polyline for the final anchor in coord mode (plot_steps == .last).
///
/// Steps:
/// - Walk through all anchors sequentially, updating the local frame at each step
///   (same frame-walk as processCoordAllSteps, but without emitting intermediate points)
/// - After the last anchor, compute its global position in the final frame
/// - Generate one polyline at the last global position: start point + vectors
///   transformed through the local frame (vector (x, y) -> x * x_axis + y * perp in global)
///
/// Example:
/// ```
/// const ops = try processCoordLastStep(a, &.{.{3,4}}, &.{.{1,2}});
/// // ops.len = 2: [(3,4), (4,6)]
/// ```
fn processCoordLastStep(allocator: std.mem.Allocator, anchors: []const inputs.Point, vectors: []const inputs.Vector) ![]OneArgFunctionPartial {
    var cur_origin_x: f32 = anchors[0].x;
    var cur_origin_y: f32 = anchors[0].y;
    var cur_x_axis_x: f32 = 1.0;
    var cur_x_axis_y: f32 = 0.0;
    var cur_perp_x: f32 = 0.0;
    var cur_perp_y: f32 = 1.0;

    for (0..anchors.len - 1) |i| {
        const anchor_x = anchors[i].x;
        const anchor_y = anchors[i].y;
        var global_x: f32 = anchor_x;
        var global_y: f32 = anchor_y;

        if (i > 0) {
            const gp = computeAnchorGlobal(anchor_x, anchor_y, cur_origin_x, cur_origin_y, cur_x_axis_x, cur_x_axis_y, cur_perp_x, cur_perp_y);
            global_x = gp.x;
            global_y = gp.y;
        }

        updateCoordFrame(&cur_origin_x, &cur_origin_y, &cur_x_axis_x, &cur_x_axis_y, &cur_perp_x, &cur_perp_y, anchor_x, anchor_y, global_x, global_y, anchors[i + 1].x, anchors[i + 1].y);
    }

    const last_anchor_x = anchors[anchors.len - 1].x;
    const last_anchor_y = anchors[anchors.len - 1].y;
    var last_global_x: f32 = last_anchor_x;
    var last_global_y: f32 = last_anchor_y;

    if (anchors.len > 1) {
        const gp = computeAnchorGlobal(last_anchor_x, last_anchor_y, cur_origin_x, cur_origin_y, cur_x_axis_x, cur_x_axis_y, cur_perp_x, cur_perp_y);
        last_global_x = gp.x;
        last_global_y = gp.y;
    }

    const num_points = vectors.len + 1;
    var new_ops = try allocator.alloc(OneArgFunctionPartial, num_points);
    new_ops[0] = anchorOp(inputs.Point{ .x = last_global_x, .y = last_global_y });

    var cur_x: f32 = last_global_x;
    var cur_y: f32 = last_global_y;
    for (vectors, 0..) |v, j| {
        const gx = v.x * cur_x_axis_x + v.y * cur_perp_x;
        const gy = v.x * cur_x_axis_y + v.y * cur_perp_y;
        cur_x += gx;
        cur_y += gy;
        new_ops[j + 1] = anchorOp(inputs.Point{ .x = cur_x, .y = cur_y });
    }

    return new_ops;
}

test "processRotateOp" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // Polyline (1,1)->(2,2), rotate 90° around (1,1) (rotation point is in polyline)
    const prev = [_]inputs.Point{ .{ .x = 1.0, .y = 1.0 }, .{ .x = 2.0, .y = 2.0 } };
    const arg = RotateArg{ .phi = 90.0, .point = .{ .fraction = .{ .fromStart = 0, .element = .self } } };
    const rot_pt = inputs.Point{ .x = 1.0, .y = 1.0 };
    const poly = try processRotateOp(a, &prev, arg, rot_pt);
    defer a.free(poly);
    try testing.expectEqual(@as(usize, 2), poly.len);
    // Rotation center kept at (1,1)
    try testing.expectEqual(@as(f32, 1.0), poly[0].x);
    try testing.expectEqual(@as(f32, 1.0), poly[0].y);
    // (2,2) rotated 90° around (1,1) = (0, 2)?
    // dx=1, dy=1 -> rotated: dx*cos90 - dy*sin90 = 0-1 = -1, dx*sin90 + dy*cos90 = 1+0 = 1
    // So (1-1, 1+1) = (0, 2)
    try testing.expectApproxEqAbs(@as(f32, 0.0), poly[1].x, 0.01);
    try testing.expectApproxEqAbs(@as(f32, 2.0), poly[1].y, 0.01);

    // Rotate around a point NOT in the polyline: (1,1)->(2,2) around (3,3) by 90°
    const rot_pt2 = inputs.Point{ .x = 3.0, .y = 3.0 };
    const poly2 = try processRotateOp(a, &prev, arg, rot_pt2);
    defer a.free(poly2);
    // (1,1): dx=-2,dy=-2 -> rot: -2*0 - (-2)*1 = 2, -2*1 + (-2)*0 = -2 -> (5,1)
    // (2,2): dx=-1,dy=-1 -> rot: -1*0 - (-1)*1 = 1, -1*1 + (-1)*0 = -1 -> (4,2)
    try testing.expectApproxEqAbs(@as(f32, 5.0), poly2[0].x, 0.01);
    try testing.expectApproxEqAbs(@as(f32, 1.0), poly2[0].y, 0.01);
    try testing.expectApproxEqAbs(@as(f32, 4.0), poly2[1].x, 0.01);
    try testing.expectApproxEqAbs(@as(f32, 2.0), poly2[1].y, 0.01);
}

/// Rotates a polyline around a given point by the specified angle.
///
/// Steps:
/// - Check if the rotation center is one of the polyline points
/// - If yes: keep the rotation center in place, rotate all other points around it
/// - If no: rotate every point in the polyline around the center
/// - Uses geometry.rotateByAngleAroundPoint for the per-point rotation math
///
/// Example:
/// ```
/// const poly = try processRotateOp(a, &.{.{1,1}, .{2,2}}, arg, .{1,1});
/// // poly[0]=(1,1) (kept in place), poly[1]=(1, 1+√2) (rotated 45° around (1,1))
/// ```
fn processRotateOp(allocator: std.mem.Allocator, prev_poly: []const inputs.Point, arg: RotateArg, rot_pt: inputs.Point) ![]inputs.Point {
    var rot_pt_in_poly = false;
    for (prev_poly) |p| {
        if (p.x == rot_pt.x and p.y == rot_pt.y) {
            rot_pt_in_poly = true;
            break;
        }
    }
    var poly = try allocator.alloc(inputs.Point, prev_poly.len);
    if (rot_pt_in_poly) {
        var out_idx: usize = 0;
        for (prev_poly) |p| {
            if (p.x == rot_pt.x and p.y == rot_pt.y) {
                poly[out_idx] = rot_pt;
            } else {
                poly[out_idx] = geometry.rotateByAngleAroundPoint(.{ .degrees = arg.phi }, rot_pt, p, null);
            }
            out_idx += 1;
        }
    } else {
        for (prev_poly, 0..) |p, j| {
            poly[j] = geometry.rotateByAngleAroundPoint(.{ .degrees = arg.phi }, rot_pt, p, null);
        }
    }
    return poly;
}

test "processScaleOp" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const prev = [_]inputs.Point{ .{ .x = 1.0, .y = 1.0 }, .{ .x = 2.0, .y = 2.0 } };
    const vectors = [_]inputs.Vector{.{ .x = 1.0, .y = 1.0 }};
    const arg = ScaleArg{ .translation = .{ .x = 2.0, .y = 3.0 } };

    // Fixed mode: poly[0] stays at prev[0], poly[1] = prev[0] + (prev[1]-prev[0]) * (2,3)
    // (1,1) + (1,1)*(2,3) = (1+2, 1+3) = (3,4)
    const poly1 = try processScaleOp(a, &prev, arg, &vectors, .fixed, null);
    defer a.free(poly1);
    try testing.expectEqual(@as(usize, 2), poly1.len);
    try testing.expectEqual(@as(f32, 1.0), poly1[0].x);
    try testing.expectEqual(@as(f32, 1.0), poly1[0].y);
    try testing.expectEqual(@as(f32, 3.0), poly1[1].x);
    try testing.expectEqual(@as(f32, 4.0), poly1[1].y);

    // Coord mode: vectors transformed in local frame
    const poly2 = try processScaleOp(a, &prev, arg, &vectors, .coord, null);
    defer a.free(poly2);
    try testing.expectEqual(@as(usize, 2), poly2.len);
}

/// Scales a polyline by a translation factor.
///
/// Steps by mode:
/// - coord: vectors are applied in the local frame (x-axis along polyline direction,
///   y-axis perpendicular). Each vector is converted from local to global coordinates,
///   scaled by arg.translation, and accumulated to successive polyline points.
/// - non-coord (fixed/origin): points are scaled relative to the first point:
///   poly[j+1] = poly[0] + (prev_poly[j+1] - poly[0]) * translation
/// - origin adds ctx_begin offset to every point after scaling.
///
/// Example:
/// ```
/// const poly = try processScaleOp(a, &.{.{1,1},{2,2}}, arg, &.{.{1,1}}, .fixed, null);
/// // poly[0]=(1,1), poly[1]=(1+(2-1)*2, 1+(2-1)*3) = (3,4)
/// ```
fn processScaleOp(allocator: std.mem.Allocator, prev_poly: []const inputs.Point, arg: ScaleArg, vectors: []const inputs.Vector, orientation: CoordinateOrientation, ctx_begin: ?inputs.Point) ![]inputs.Point {
    var poly = try allocator.alloc(inputs.Point, prev_poly.len);
    if (orientation == .coord) {
        const dx = prev_poly[prev_poly.len - 1].x - prev_poly[0].x;
        const dy = prev_poly[prev_poly.len - 1].y - prev_poly[0].y;
        const len = @sqrt(@as(f64, dx) * @as(f64, dx) + @as(f64, dy) * @as(f64, dy));
        var x_axis_x: f64 = 1.0;
        var x_axis_y: f64 = 0.0;
        if (len > 1e-10) {
            x_axis_x = @as(f64, dx) / len;
            x_axis_y = @as(f64, dy) / len;
        }
        const perp_x = -x_axis_y;
        const perp_y = x_axis_x;
        var cur_x: f64 = prev_poly[0].x;
        var cur_y: f64 = prev_poly[0].y;
        for (vectors, 0..) |v, j| {
            const gx = @as(f64, v.x) * x_axis_x + @as(f64, v.y) * perp_x;
            const gy = @as(f64, v.x) * x_axis_y + @as(f64, v.y) * perp_y;
            if (j == 0) {
                cur_x += gx;
                cur_y += gy;
                poly[0] = .{ .x = @floatCast(cur_x), .y = @floatCast(cur_y) };
                cur_x += gx * @as(f64, arg.translation.x);
                cur_y += gy * @as(f64, arg.translation.y);
                poly[1] = .{ .x = @floatCast(cur_x), .y = @floatCast(cur_y) };
            } else {
                cur_x += gx * @as(f64, arg.translation.x);
                cur_y += gy * @as(f64, arg.translation.y);
                poly[j + 1] = .{ .x = @floatCast(cur_x), .y = @floatCast(cur_y) };
            }
        }
    } else {
        poly[0] = prev_poly[0];
        for (prev_poly[1..], 0..) |p, j| {
            poly[j + 1] = inputs.Point{
                .x = poly[0].x + (p.x - poly[0].x) * arg.translation.x,
                .y = poly[0].y + (p.y - poly[0].y) * arg.translation.y,
            };
        }
        if (orientation == .origin) {
            for (poly) |*p| {
                p.x += ctx_begin.?.x;
                p.y += ctx_begin.?.y;
            }
        }
    }
    return poly;
}

test "processMirrorOp" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // Polyline (1,1)->(2,1), mirror over y=x (a=1,b=1,c=0)
    // (1,1) is on the line, so it stays fixed; (2,1) reflects to (1,2)
    const prev = [_]inputs.Point{ .{ .x = 1.0, .y = 1.0 }, .{ .x = 2.0, .y = 1.0 } };
    const line = inputs.Line{ .a = 1.0, .b = 1.0, .c = 0.0 };

    const poly = try processMirrorOp(a, &prev, line, .fixed, null);
    defer a.free(poly);
    try testing.expectEqual(@as(usize, 2), poly.len);
    try testing.expectEqual(@as(f32, 1.0), poly[0].x);
    try testing.expectEqual(@as(f32, 1.0), poly[0].y);
    try testing.expectEqual(@as(f32, 1.0), poly[1].x);
    try testing.expectEqual(@as(f32, 2.0), poly[1].y);

    // Polyline (0,0)->(1,1), mirror over vertical line x=0.5
    // Both points move: (0,0)->(1,0) and (1,1)->(0,1)
    const prev2 = [_]inputs.Point{ .{ .x = 0.0, .y = 0.0 }, .{ .x = 1.0, .y = 1.0 } };
    const line2 = inputs.Line{ .a = 0.0, .b = 1.0, .c = -0.5 };
    const poly2 = try processMirrorOp(a, &prev2, line2, .fixed, null);
    defer a.free(poly2);
    try testing.expectEqual(@as(usize, 2), poly2.len);
    try testing.expectEqual(@as(f32, 1.0), poly2[0].x);
    try testing.expectEqual(@as(f32, 0.0), poly2[0].y);
    try testing.expectEqual(@as(f32, 0.0), poly2[1].x);
    try testing.expectEqual(@as(f32, 1.0), poly2[1].y);

    // Same in coord mode (single-segment polyline, x-axis = (1,0), perp = (0,1))
    const poly3 = try processMirrorOp(a, &prev, line, .coord, null);
    defer a.free(poly3);
    try testing.expectEqual(@as(usize, 2), poly3.len);
    try testing.expectEqual(@as(f32, 1.0), poly3[0].x);
    try testing.expectEqual(@as(f32, 1.0), poly3[0].y);
    try testing.expectEqual(@as(f32, 1.0), poly3[1].x);
    try testing.expectEqual(@as(f32, 2.0), poly3[1].y);

    // Origin mode: polyline (1,0)->(2,0), mirror over y=x with origin at (1,0)
    // Local: (0,0)->(1,0), mirror over y=x -> (0,0)->(0,1), global -> (1,0)->(1,1)
    const prev3 = [_]inputs.Point{ .{ .x = 1.0, .y = 0.0 }, .{ .x = 2.0, .y = 0.0 } };
    const poly4 = try processMirrorOp(a, &prev3, line, .origin, inputs.Point{ .x = 1.0, .y = 0.0 });
    defer a.free(poly4);
    try testing.expectEqual(@as(usize, 2), poly4.len);
    try testing.expectEqual(@as(f32, 1.0), poly4[0].x);
    try testing.expectEqual(@as(f32, 0.0), poly4[0].y);
    try testing.expectEqual(@as(f32, 1.0), poly4[1].x);
    try testing.expectEqual(@as(f32, 1.0), poly4[1].y);
}

/// Mirrors a polyline over a given line. Every point is reflected geometrically
/// across the line using geometry.mirrorPointOverLine.
///
/// By mode:
/// - fixed: mirror is applied in global coordinates directly.
/// - origin: points are translated by -ctx_begin, mirrored, then translated back.
///   This makes the mirror line pass through the local origin (ctx_begin).
/// - coord: points are transformed to a local frame (origin at poly[0], x-axis along
///   the polyline direction), mirrored in local coordinates, then transformed back.
///
/// Example:
/// ```
/// const poly = try processMirrorOp(a, &.{.{1,1},{2,1}}, line, .fixed, null);
/// // poly[0]=(1,1), poly[1]=(1,2) — both points reflected over y=x
/// ```
fn processMirrorOp(allocator: std.mem.Allocator, prev_poly: []const inputs.Point, line: inputs.Line, orientation: CoordinateOrientation, ctx_begin: ?inputs.Point) ![]inputs.Point {
    var poly = try allocator.alloc(inputs.Point, prev_poly.len);
    if (orientation == .fixed) {
        for (prev_poly, 0..) |p, j| {
            poly[j] = geometry.mirrorPointOverLine(p, line, null);
        }
    } else if (orientation == .origin) {
        const origin = ctx_begin orelse inputs.Point{ .x = 0, .y = 0 };
        for (prev_poly, 0..) |p, j| {
            const p_local = inputs.Point{ .x = p.x - origin.x, .y = p.y - origin.y };
            const p_mirror = geometry.mirrorPointOverLine(p_local, line, null);
            poly[j] = inputs.Point{ .x = p_mirror.x + origin.x, .y = p_mirror.y + origin.y };
        }
    } else { // .coord
        const dx = prev_poly[prev_poly.len - 1].x - prev_poly[0].x;
        const dy = prev_poly[prev_poly.len - 1].y - prev_poly[0].y;
        const len = @sqrt(@as(f64, dx) * @as(f64, dx) + @as(f64, dy) * @as(f64, dy));
        var x_axis_x: f64 = 1.0;
        var x_axis_y: f64 = 0.0;
        if (len > 1e-10) {
            x_axis_x = @as(f64, dx) / len;
            x_axis_y = @as(f64, dy) / len;
        }
        const perp_x = -x_axis_y;
        const perp_y = x_axis_x;
        const origin = prev_poly[0];

        for (prev_poly, 0..) |p, j| {
            const rdx = @as(f64, p.x) - @as(f64, origin.x);
            const rdy = @as(f64, p.y) - @as(f64, origin.y);
            const local_x = rdx * x_axis_x + rdy * x_axis_y;
            const local_y = rdx * perp_x + rdy * perp_y;

            const p_local = inputs.Point{ .x = @floatCast(local_x), .y = @floatCast(local_y) };
            const p_mirror = geometry.mirrorPointOverLine(p_local, line, null);

            const gx = @as(f64, p_mirror.x) * x_axis_x + @as(f64, p_mirror.y) * perp_x;
            const gy = @as(f64, p_mirror.x) * x_axis_y + @as(f64, p_mirror.y) * perp_y;
            poly[j] = inputs.Point{ .x = @floatCast(@as(f64, origin.x) + gx), .y = @floatCast(@as(f64, origin.y) + gy) };
        }
    }
    return poly;
}

/// Projects a polyline onto a line or vector target.
///
/// The result preserves the projected shape: the beginning of the polyline is
/// orthogonally projected onto the target line, and each subsequent point follows
/// the projection of its displacement vector onto the line direction.
///
/// By mode:
/// - fixed: projection is applied in global coordinates directly.
/// - origin: points are translated by -ctx_begin, projected, then translated back.
/// - coord: points are transformed to a local frame (origin at poly[0], x-axis along
///   the polyline direction), projected in local coordinates, then transformed back.
fn processProjectOp(allocator: std.mem.Allocator, prev_poly: []const inputs.Point, target: ProjectTarget, orientation: CoordinateOrientation, ctx_begin: ?inputs.Point, preserve_start: bool) ![]inputs.Point {
    const line: inputs.Line = switch (target) {
        .line => |l| l,
        .vector => |v| inputs.Line{ .a = v.x, .b = v.y, .c = 0 },
        .point => unreachable, // resolved to vector before calling
        .element => unreachable, // resolved to line before calling
    };
    const dir_x = line.a;
    const dir_y = line.b;
    const denom = dir_x * dir_x + dir_y * dir_y;

    var poly = try allocator.alloc(inputs.Point, prev_poly.len);
    if (denom < 1e-10) {
        @memcpy(poly, prev_poly);
        return poly;
    }

    if (orientation == .fixed) {
        const p0 = prev_poly[0];
        const p0_proj = if (preserve_start) p0 else geometry.projectPointOntoLine(p0, line);
        for (prev_poly, 0..) |p, j| {
            const dx = p.x - p0.x;
            const dy = p.y - p0.y;
            const dot = dx * dir_x + dy * dir_y;
            const scale = dot / denom;
            poly[j] = inputs.Point{
                .x = p0_proj.x + scale * dir_x,
                .y = p0_proj.y + scale * dir_y,
            };
        }
    } else if (orientation == .origin) {
        const origin = ctx_begin orelse inputs.Point{ .x = 0, .y = 0 };
        const p0 = prev_poly[0];
        const p0_local = inputs.Point{ .x = p0.x - origin.x, .y = p0.y - origin.y };
        const p0_proj_local = if (preserve_start) p0_local else geometry.projectPointOntoLine(p0_local, line);
        for (prev_poly, 0..) |p, j| {
            const p_local = inputs.Point{ .x = p.x - origin.x, .y = p.y - origin.y };
            const dx = p_local.x - p0_local.x;
            const dy = p_local.y - p0_local.y;
            const dot = dx * dir_x + dy * dir_y;
            const scale = dot / denom;
            poly[j] = inputs.Point{
                .x = p0_proj_local.x + scale * dir_x + origin.x,
                .y = p0_proj_local.y + scale * dir_y + origin.y,
            };
        }
    } else { // .coord
        const dx = prev_poly[prev_poly.len - 1].x - prev_poly[0].x;
        const dy = prev_poly[prev_poly.len - 1].y - prev_poly[0].y;
        const len = @sqrt(@as(f64, dx) * @as(f64, dx) + @as(f64, dy) * @as(f64, dy));
        var x_axis_x: f64 = 1.0;
        var x_axis_y: f64 = 0.0;
        if (len > 1e-10) {
            x_axis_x = @as(f64, dx) / len;
            x_axis_y = @as(f64, dy) / len;
        }
        const perp_x = -x_axis_y;
        const perp_y = x_axis_x;
        const origin = prev_poly[0];

        const p0_local = inputs.Point{ .x = 0, .y = 0 };
        const p0_proj_local = if (preserve_start) p0_local else geometry.projectPointOntoLine(p0_local, line);
        for (prev_poly, 0..) |p, j| {
            const rdx = @as(f64, p.x) - @as(f64, origin.x);
            const rdy = @as(f64, p.y) - @as(f64, origin.y);
            const local_x: f32 = @floatCast(rdx * x_axis_x + rdy * x_axis_y);
            const local_y: f32 = @floatCast(rdx * perp_x + rdy * perp_y);
            const p_local = inputs.Point{ .x = local_x, .y = local_y };

            const pdx = p_local.x - p0_local.x;
            const pdy = p_local.y - p0_local.y;
            const dot = pdx * dir_x + pdy * dir_y;
            const scale = dot / denom;
            const p_proj_local = inputs.Point{
                .x = p0_proj_local.x + scale * dir_x,
                .y = p0_proj_local.y + scale * dir_y,
            };

            const gx = @as(f64, p_proj_local.x) * x_axis_x + @as(f64, p_proj_local.y) * perp_x;
            const gy = @as(f64, p_proj_local.x) * x_axis_y + @as(f64, p_proj_local.y) * perp_y;
            poly[j] = inputs.Point{ .x = @floatCast(@as(f64, origin.x) + gx), .y = @floatCast(@as(f64, origin.y) + gy) };
        }
    }
    return poly;
}

/// Computes the orthogonal component of a polyline w.r.t. a line or vector target.
///
/// For each displacement vector `out`, the orthogonal component `o` satisfies
/// `proj + o = out` where `proj` is the projection onto the target direction.
/// Geometrically, the result starts at the same foot-point `P0_proj` as projection
/// and follows the perpendicular direction.
///
/// By mode:
/// - fixed: orthogonal component is applied in global coordinates.
/// - origin: same as fixed but in a local frame centered at ctx_begin.
/// - coord: points are transformed to a local frame, orthogonal component computed,
///   then transformed back.
fn processOrthogonalOp(allocator: std.mem.Allocator, prev_poly: []const inputs.Point, target: ProjectTarget, orientation: CoordinateOrientation, ctx_begin: ?inputs.Point, preserve_start: bool) ![]inputs.Point {
    const line: inputs.Line = switch (target) {
        .line => |l| l,
        .vector => |v| inputs.Line{ .a = v.x, .b = v.y, .c = 0 },
        .point => unreachable, // resolved to vector before calling
        .element => unreachable, // resolved to line before calling
    };
    const dir_x = line.a;
    const dir_y = line.b;
    const denom = dir_x * dir_x + dir_y * dir_y;

    var poly = try allocator.alloc(inputs.Point, prev_poly.len);
    if (denom < 1e-10) {
        const p0 = prev_poly[0];
        const p0_proj = if (preserve_start) p0 else geometry.projectPointOntoLine(p0, line);
        for (poly) |*p| p.* = p0_proj;
        return poly;
    }

    if (orientation == .fixed) {
        const p0 = prev_poly[0];
        const p0_proj = if (preserve_start) p0 else geometry.projectPointOntoLine(p0, line);
        for (prev_poly, 0..) |p, j| {
            const dx = p.x - p0.x;
            const dy = p.y - p0.y;
            const dot = dx * dir_x + dy * dir_y;
            const scale = dot / denom;
            poly[j] = inputs.Point{
                .x = p0_proj.x + dx - scale * dir_x,
                .y = p0_proj.y + dy - scale * dir_y,
            };
        }
    } else if (orientation == .origin) {
        const origin = ctx_begin orelse inputs.Point{ .x = 0, .y = 0 };
        const p0 = prev_poly[0];
        const p0_local = inputs.Point{ .x = p0.x - origin.x, .y = p0.y - origin.y };
        const p0_proj_local = if (preserve_start) p0_local else geometry.projectPointOntoLine(p0_local, line);
        for (prev_poly, 0..) |p, j| {
            const p_local = inputs.Point{ .x = p.x - origin.x, .y = p.y - origin.y };
            const dx = p_local.x - p0_local.x;
            const dy = p_local.y - p0_local.y;
            const dot = dx * dir_x + dy * dir_y;
            const scale = dot / denom;
            poly[j] = inputs.Point{
                .x = p0_proj_local.x + dx - scale * dir_x + origin.x,
                .y = p0_proj_local.y + dy - scale * dir_y + origin.y,
            };
        }
    } else { // .coord
        const dx = prev_poly[prev_poly.len - 1].x - prev_poly[0].x;
        const dy = prev_poly[prev_poly.len - 1].y - prev_poly[0].y;
        const len = @sqrt(@as(f64, dx) * @as(f64, dx) + @as(f64, dy) * @as(f64, dy));
        var x_axis_x: f64 = 1.0;
        var x_axis_y: f64 = 0.0;
        if (len > 1e-10) {
            x_axis_x = @as(f64, dx) / len;
            x_axis_y = @as(f64, dy) / len;
        }
        const perp_x = -x_axis_y;
        const perp_y = x_axis_x;
        const origin = prev_poly[0];

        const p0_local = inputs.Point{ .x = 0, .y = 0 };
        const p0_proj_local = if (preserve_start) p0_local else geometry.projectPointOntoLine(p0_local, line);
        for (prev_poly, 0..) |p, j| {
            const rdx = @as(f64, p.x) - @as(f64, origin.x);
            const rdy = @as(f64, p.y) - @as(f64, origin.y);
            const local_x: f32 = @floatCast(rdx * x_axis_x + rdy * x_axis_y);
            const local_y: f32 = @floatCast(rdx * perp_x + rdy * perp_y);
            const p_local = inputs.Point{ .x = local_x, .y = local_y };

            const pdx = p_local.x - p0_local.x;
            const pdy = p_local.y - p0_local.y;
            const dot = pdx * dir_x + pdy * dir_y;
            const scale = dot / denom;
            const p_ortho_local = inputs.Point{
                .x = p0_proj_local.x + pdx - scale * dir_x,
                .y = p0_proj_local.y + pdy - scale * dir_y,
            };

            const gx = @as(f64, p_ortho_local.x) * x_axis_x + @as(f64, p_ortho_local.y) * perp_x;
            const gy = @as(f64, p_ortho_local.x) * x_axis_y + @as(f64, p_ortho_local.y) * perp_y;
            poly[j] = inputs.Point{ .x = @floatCast(@as(f64, origin.x) + gx), .y = @floatCast(@as(f64, origin.y) + gy) };
        }
    }
    return poly;
}

const UnitVectorKind = enum { project, orthogonal };

/// Generates a unit-length polyline anchored at `pt` and aligned with `out` itself.
///
/// - `project`: direction is the unit vector parallel to the original polyline.
/// - `orthogonal`: direction is the unit vector 90° CCW from the original polyline.
///
/// Point count is preserved; cumulative arc-length proportion determines placement
/// along the unit segment so the total length is 1.
fn processUnitVectorAtPoint(allocator: std.mem.Allocator, prev_poly: []const inputs.Point, pt: inputs.Point, kind: UnitVectorKind) ![]inputs.Point {
    var poly = try allocator.alloc(inputs.Point, prev_poly.len);

    const dx = @as(f64, prev_poly[prev_poly.len - 1].x) - @as(f64, prev_poly[0].x);
    const dy = @as(f64, prev_poly[prev_poly.len - 1].y) - @as(f64, prev_poly[0].y);
    const len = @sqrt(dx * dx + dy * dy);

    var ux: f64 = 1.0;
    var uy: f64 = 0.0;
    if (len > 1e-10) {
        ux = dx / len;
        uy = dy / len;
    }

    if (kind == .orthogonal) {
        const tmp = ux;
        ux = -uy;
        uy = tmp;
    }

    var arc_len: f64 = 0.0;
    var prev_x = @as(f64, prev_poly[0].x);
    var prev_y = @as(f64, prev_poly[0].y);
    for (prev_poly, 0..) |p, j| {
        const px = @as(f64, p.x);
        const py = @as(f64, p.y);
        if (j > 0) {
            const seg_dx = px - prev_x;
            const seg_dy = py - prev_y;
            arc_len += @sqrt(seg_dx * seg_dx + seg_dy * seg_dy);
        }
        poly[j] = inputs.Point{
            .x = @floatCast(@as(f64, pt.x) + ux * arc_len),
            .y = @floatCast(@as(f64, pt.y) + uy * arc_len),
        };
        prev_x = px;
        prev_y = py;
    }

    // Scale so total length is exactly 1
    const total_arc = arc_len;
    if (total_arc > 1e-10) {
        for (poly) |*p| {
            const rel_x = @as(f64, p.x) - @as(f64, pt.x);
            const rel_y = @as(f64, p.y) - @as(f64, pt.y);
            p.x = @floatCast(@as(f64, pt.x) + rel_x / total_arc);
            p.y = @floatCast(@as(f64, pt.y) + rel_y / total_arc);
        }
    }

    return poly;
}

test "processOriginFixed" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // Single anchor pair: (a {(2,2)} & a {(1,1)}) with fixed mode, input sum=[1,1]
    const ops = [_]OneArgFunctionPartial{
        .{ .anchor = .{ .point = .{ .point = .{ .x = 2.0, .y = 2.0 } } } },
        .{ .anchor = .{ .point = .{ .point = .{ .x = 1.0, .y = 1.0 } } } },
    };
    const pair = OutputTransformationPair{ .outputName = "out", .operation = .{ .ops = &ops } };
    const validated = OutputsValidated{ .transformationPairs = &[1]OutputTransformationPair{pair} };

    const v = inputs.InputElement{ .vector = .{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    // Fixed mode: anchors [(1,1), (2,2)] -> begin=(1,1), end=(2,2); begin=(2,2), end=(3,3)
    const res = try processOriginFixed(a, validated, inp, .fixed, .xy, .last);
    try testing.expectEqual(@as(usize, 1), res.transformationPairs.len);
    try testing.expectEqual(@as(usize, 4), res.transformationPairs[0].operation.ops.len);
    try testing.expectEqual(@as(f32, 1.0), res.transformationPairs[0].operation.ops[0].anchor.point.point.x);
    try testing.expectEqual(@as(f32, 2.0), res.transformationPairs[0].operation.ops[1].anchor.point.point.x);
    try testing.expectEqual(@as(f32, 2.0), res.transformationPairs[0].operation.ops[2].anchor.point.point.x);
    try testing.expectEqual(@as(f32, 3.0), res.transformationPairs[0].operation.ops[3].anchor.point.point.x);

    // Origin mode: begin=(1,1), end=(2,2); origin=(1,1), begin=(1+2,1+2)=(3,3), end=(4,4)
    const res2 = try processOriginFixed(a, validated, inp, .origin, .xy, .last);
    try testing.expectEqual(@as(usize, 4), res2.transformationPairs[0].operation.ops.len);
    try testing.expectEqual(@as(f32, 1.0), res2.transformationPairs[0].operation.ops[0].anchor.point.point.x);
    try testing.expectEqual(@as(f32, 2.0), res2.transformationPairs[0].operation.ops[1].anchor.point.point.x);
    try testing.expectEqual(@as(f32, 3.0), res2.transformationPairs[0].operation.ops[2].anchor.point.point.x);
    try testing.expectEqual(@as(f32, 4.0), res2.transformationPairs[0].operation.ops[3].anchor.point.point.x);
}

/// Resolves an element reference to a line for use as a project/orthogonal target.
/// The referenced output is evaluated to its explicit anchor ops, and a line
/// is constructed from the first and last points of its polyline.
fn resolveElementToLine(
    allocator: std.mem.Allocator,
    inp: inputs.Inputs,
    outputs: OutputsValidated,
    ref: ElementReference,
    _: usize,
    coordinate_type: CoordinateType,
    orientation: CoordinateOrientation,
    plot_steps: PlotSteps,
) ToExplicitPointError!inputs.Line {
    const target_idx: usize = switch (ref) {
        .self => return ToExplicitPointError.CannotDetermineExplicitPoint,
        .other => |name| blk: {
            for (outputs.transformationPairs, 0..) |pair, i| {
                if (std.mem.eql(u8, pair.outputName, name)) {
                    break :blk i;
                }
            }
            return ToExplicitPointError.CannotDetermineExplicitPoint;
        },
    };

    if (target_idx >= inp.input.len) {
        return ToExplicitPointError.CannotDetermineExplicitPoint;
    }

    // Evaluate target output to explicit ops
    const evaluated = try toExplicitPoint(allocator, inp, outputs, orientation, plot_steps, target_idx, coordinate_type);
    const eval_ops = evaluated.transformationPairs[target_idx].operation.ops;

    var begin: ?inputs.Point = null;
    var end: ?inputs.Point = null;

    for (eval_ops) |op| {
        if (op == .anchor and op.anchor.point == .point) {
            const p = op.anchor.point.point;
            if (begin == null) begin = p;
            end = p;
        }
    }

    const b = begin orelse return ToExplicitPointError.CannotDetermineExplicitPoint;
    var e = end orelse b;

    // If only one explicit point was found, compute the endpoint from input vectors
    if (e.x == b.x and e.y == b.y) {
        var sum_x: f32 = 0.0;
        var sum_y: f32 = 0.0;
        for (inp.input[target_idx].row) |elem| {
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
                .point => {},
                .polygon, .matrix2d => {},
            }
        }
        e = inputs.Point{ .x = b.x + sum_x, .y = b.y + sum_y };
    }

    const dx = e.x - b.x;
    const dy = e.y - b.y;
    var c = dx * b.y - dy * b.x;
    if (@abs(c) < 1e-10) c = 0;
    return inputs.Line{ .a = dx, .b = dy, .c = c };
}

/// Returns true when the input row is a point row (pt2d), i.e. it contains at
/// least one explicit point element.
fn isPointRow(inp: inputs.Inputs, idx: usize) bool {
    if (idx >= inp.input.len) return false;
    for (inp.input[idx].row) |elem| {
        switch (elem) {
            .point => return true,
            .polygon => return true,
            else => {},
        }
    }
    return false;
}

test "isPointRow treats polygon rows as point rows" {
    const ring = &[1]inputs.Point{.{ .x = 0.0, .y = 0.0 }};
    const poly_row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{
        inputs.InputElement{ .polygon = &[1][]const inputs.Point{ring} },
    } };
    const vec_row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{
        inputs.InputElement{ .vector = .{ .x = 1.0, .y = 1.0 } },
    } };
    const inp = inputs.Inputs{ .input = &[2]inputs.InputElementRow{ poly_row, vec_row } };

    try testing.expect(isPointRow(inp, 0));
    try testing.expect(!isPointRow(inp, 1));
    try testing.expect(!isPointRow(inp, 2));
}

/// Computes the "center" point of a polyline.
///
/// Point rows: the centroid (arithmetic mean) of the points.
///
/// Vector rows: the polyline is a chain of segments, so the center is the
/// centroid of the segment midpoints weighted by each segment's length — for a
/// single vector this is simply the midpoint of the vector. When every segment
/// is degenerate (zero length) the arithmetic mean of the polyline points is
/// returned instead.
fn polylineCenter(poly: []const inputs.Point, is_point_row: bool) inputs.Point {
    var cx: f32 = 0;
    var cy: f32 = 0;
    if (is_point_row) {
        for (poly) |p| {
            cx += p.x;
            cy += p.y;
        }
        const count: f32 = @floatFromInt(poly.len);
        return inputs.Point{ .x = cx / count, .y = cy / count };
    }
    var total_len: f32 = 0;
    for (poly, 0..) |p, i| {
        if (i == 0) continue;
        const q = poly[i - 1];
        const len = std.math.sqrt((p.x - q.x) * (p.x - q.x) + (p.y - q.y) * (p.y - q.y));
        cx += len * (q.x + p.x) / 2.0;
        cy += len * (q.y + p.y) / 2.0;
        total_len += len;
    }
    if (total_len > 0) {
        return inputs.Point{ .x = cx / total_len, .y = cy / total_len };
    }
    var ax: f32 = 0;
    var ay: f32 = 0;
    for (poly) |p| {
        ax += p.x;
        ay += p.y;
    }
    const count: f32 = @floatFromInt(poly.len);
    return inputs.Point{ .x = ax / count, .y = ay / count };
}

/// Translates every point of `poly` so that its centroid lands on `target`.
/// A single-point polyline moves its point exactly onto `target`. Allocates a
/// new polyline and leaves `poly` untouched.
fn translatePolylineToPoint(allocator: std.mem.Allocator, poly: []const inputs.Point, target: inputs.Point) ![]inputs.Point {
    var cx: f32 = 0;
    var cy: f32 = 0;
    for (poly) |p| {
        cx += p.x;
        cy += p.y;
    }
    const count: f32 = @floatFromInt(poly.len);
    const dx = target.x - cx / count;
    const dy = target.y - cy / count;
    var result = try allocator.alloc(inputs.Point, poly.len);
    for (poly, 0..) |p, j| {
        result[j] = inputs.Point{ .x = p.x + dx, .y = p.y + dy };
    }
    return result;
}

/// Processes anchors for a point row: translates the input point set so its
/// centroid lands on each anchor in application order, preserving internal
/// distances and orientation. Polygon rows also retain explicit ring steps;
/// their `all` mode keeps the original and final states.
fn processPointRowAnchors(allocator: std.mem.Allocator, inp: inputs.Inputs, idx: usize, pair: OutputTransformationPair, coordinate_type: CoordinateType, orientation: CoordinateOrientation, plot_steps: PlotSteps) ToExplicitPointError!OutputTransformationPair {
    const anchors = try collectAnchorsReversed(allocator, pair.operation.ops);
    defer allocator.free(anchors);
    if (anchors.len == 0) {
        var result = pair;
        result.polygonSteps = try rawPolygonSteps(allocator, inp, idx);
        return result;
    }

    const vectors = try collectVectors(allocator, inp, idx, coordinate_type, orientation);
    defer allocator.free(vectors);
    const base = try collectBasePolyline(allocator, inp, idx, vectors);
    var cur_poly = base;
    for (anchors) |a| {
        const next = try translatePolylineToPoint(allocator, cur_poly, a);
        if (cur_poly.ptr != base.ptr) allocator.free(cur_poly);
        cur_poly = next;
    }

    const keep_original = plot_steps == .all and (try polygonTemplate(allocator, inp, idx)) != null;
    const step_count: usize = if (keep_original) 2 else 1;
    const polylines = try allocator.alloc([]inputs.Point, step_count);
    if (keep_original) {
        polylines[0] = base;
        polylines[1] = cur_poly;
    } else {
        polylines[0] = cur_poly;
        allocator.free(base);
    }
    return flattenPolylinesForInput(allocator, polylines, step_count, pair.outputName, inp, idx);
}

/// Processes anchors in origin or fixed mode, expanding each anchor into a
/// (begin, end) point pair using the input vector sum.
///
/// Steps:
/// - Iterate over all transformation pairs
/// - Collect explicit-point anchors in reverse order (matching `&` semantics)
/// - Skip pairs with fewer than 2 anchors (copy unchanged)
/// - Sum all input vectors for this output into an (x, y) displacement
/// - For each anchor:
///   - Origin mode: begin = anchor + running origin, then origin := begin
///     (each anchor defines a new local origin for the next)
///   - Fixed mode: begin = anchor (no accumulation, each is independent)
///   - end = begin + input_sum
///
/// Example:
/// ```
/// const res = try processOriginFixed(a, validated, inp, .fixed);
/// // Each anchor becomes (begin=anchor, end=anchor+input_sum)
/// ```
fn processOriginFixed(
    allocator: std.mem.Allocator,
    outputs: OutputsValidated,
    inp: inputs.Inputs,
    orientation: CoordinateOrientation,
    coordinate_type: CoordinateType,
    plot_steps: PlotSteps,
) ToExplicitPointError!OutputsValidated {
    var result_pairs = try allocator.alloc(OutputTransformationPair, outputs.transformationPairs.len);

    for (outputs.transformationPairs, 0..) |pair, idx| {
        const anchors = try collectAnchorsReversed(allocator, pair.operation.ops);
        if (isPointRow(inp, idx)) {
            allocator.free(anchors);
            result_pairs[idx] = try processPointRowAnchors(allocator, inp, idx, pair, coordinate_type, orientation, plot_steps);
            continue;
        }
        if (anchors.len < 2) {
            result_pairs[idx] = pair;
            continue;
        }

        var new_ops_with_end = try allocator.alloc(OneArgFunctionPartial, 2 * anchors.len);
        const input_sum = sumInputVectors(inp, idx, coordinate_type);

        var origin_x: f32 = 0.0;
        var origin_y: f32 = 0.0;
        for (0..anchors.len) |i| {
            const p = anchors[i];
            const begin_x = if (orientation == .origin) p.x + origin_x else p.x;
            const begin_y = if (orientation == .origin) p.y + origin_y else p.y;
            const end_x = begin_x + input_sum.x;
            const end_y = begin_y + input_sum.y;
            new_ops_with_end[i * 2] = OneArgFunctionPartial{
                .anchor = AnchorPartial{
                    .point = GeneralPoint{ .point = inputs.Point{ .x = begin_x, .y = begin_y } },
                },
            };
            new_ops_with_end[i * 2 + 1] = OneArgFunctionPartial{
                .anchor = AnchorPartial{
                    .point = GeneralPoint{ .point = inputs.Point{ .x = end_x, .y = end_y } },
                },
            };
            if (orientation == .origin) {
                origin_x = begin_x;
                origin_y = begin_y;
            }
        }

        result_pairs[idx] = OutputTransformationPair{
            .outputName = pair.outputName,
            .operation = .{ .ops = new_ops_with_end },
        };
    }

    return OutputsValidated{ .transformationPairs = result_pairs };
}

/// Converts all anchor references in outputs to explicit (x, y) point coordinates.
///
/// Processing follows four phases (early-exit when a phase fully handles the data):
///
/// Evaluates a composite (hook/train) expression for a single output index and
/// returns the polylines produced by every tine. Each returned polyline is owned
/// by the caller (and freed by flattenPolylinesToOps). The composite's identity
/// side draws the element's own base geometry.
fn evalCompositePolyline(
    allocator: std.mem.Allocator,
    composite: Composite,
    base: []const inputs.Point,
    vectors: []const inputs.Vector,
    inp: inputs.Inputs,
    outputs: OutputsValidated,
    idx: usize,
    orientation: CoordinateOrientation,
    coordinate_type: CoordinateType,
    plot_steps: PlotSteps,
) ToExplicitPointError![][]inputs.Point {
    switch (composite) {
        .hook => |h| {
            // (combinator op) x == x combinator (op x) : the unchanged element
            // is plotted together with the right tine's result.
            const right = try evalCompositeTine(allocator, h.right, base, vectors, inp, outputs, idx, orientation, coordinate_type, plot_steps);
            const res = try allocator.alloc([]inputs.Point, right.len + 1);
            res[0] = try allocator.dupe(inputs.Point, base);
            for (right, 0..) |tine_poly, j| res[j + 1] = tine_poly;
            allocator.free(right);
            return res;
        },
        .train => |t| {
            // (op1 op2 op3) x == (op1 x) op2 (op3 x) : both tines' results are
            // plotted together.
            const left = try evalCompositeTine(allocator, t.left, base, vectors, inp, outputs, idx, orientation, coordinate_type, plot_steps);
            const right = try evalCompositeTine(allocator, t.right, base, vectors, inp, outputs, idx, orientation, coordinate_type, plot_steps);
            const res = try allocator.alloc([]inputs.Point, left.len + right.len);
            for (left, 0..) |tine_poly, j| res[j] = tine_poly;
            allocator.free(left);
            for (right, 0..) |tine_poly, j| res[left.len + j] = tine_poly;
            allocator.free(right);
            return res;
        },
    }
}

/// Evaluates a single tine of a composite: either a nested composite (recurse)
/// or a single-operation stop, applied to the element's base polyline.
fn evalCompositeTine(
    allocator: std.mem.Allocator,
    tine: CompositeInside,
    base: []const inputs.Point,
    vectors: []const inputs.Vector,
    inp: inputs.Inputs,
    outputs: OutputsValidated,
    idx: usize,
    orientation: CoordinateOrientation,
    coordinate_type: CoordinateType,
    plot_steps: PlotSteps,
) ToExplicitPointError![][]inputs.Point {
    switch (tine) {
        .inside => |c| return evalCompositePolyline(allocator, c.*, base, vectors, inp, outputs, idx, orientation, coordinate_type, plot_steps),
        .nestedComposite => |c| return evalCompositePolyline(allocator, c.*, base, vectors, inp, outputs, idx, orientation, coordinate_type, plot_steps),
        .power => |pc| {
            const current_start = try allocator.dupe(inputs.Point, base);
            var current = current_start;
            var results_list: std.ArrayList([]inputs.Point) = .empty;
            const times = pc.times;
            var i: u32 = 0;
            while (i < times) : (i += 1) {
                const next = try applyComposeToPolyline(allocator, pc.compose, current, vectors, inp, outputs, idx, orientation, coordinate_type, plot_steps);
                allocator.free(current);
                current = next;
                if (plot_steps == .last and i < times - 1) {
                    allocator.free(current);
                    current = try allocator.dupe(inputs.Point, base);
                    const next2 = try applyComposeToPolyline(allocator, pc.compose, current, vectors, inp, outputs, idx, orientation, coordinate_type, plot_steps);
                    allocator.free(current);
                    current = next2;
                }
                if (plot_steps != .last or i == times - 1) {
                    try results_list.append(allocator, current);
                    current = try allocator.dupe(inputs.Point, current);
                }
            }
            allocator.free(current);
            return results_list.toOwnedSlice(allocator);
        },
        .stop => |op| {
            const res = try allocator.alloc([]inputs.Point, 1);
            res[0] = try applyCompositeStopOp(allocator, op, base, vectors, inp, outputs, idx, orientation, coordinate_type, plot_steps);
            return res;
        },
    }
}

/// Applies a single operation to the base polyline, mirroring the per-op logic
/// used by Phase 2 during a plain compose. The base polyline is never consumed;
/// `.none` yields a copy of it.
fn applyCompositeStopOp(
    allocator: std.mem.Allocator,
    op: OneArgFunctionPartial,
    prev_poly: []const inputs.Point,
    vectors: []const inputs.Vector,
    inp: inputs.Inputs,
    outputs: OutputsValidated,
    idx: usize,
    orientation: CoordinateOrientation,
    coordinate_type: CoordinateType,
    plot_steps: PlotSteps,
) ToExplicitPointError![]inputs.Point {
    const ctx_begin: ?inputs.Point = prev_poly[0];
    const ctx_end: ?inputs.Point = prev_poly[prev_poly.len - 1];

    if (op == .anchor) {
        const pt = switch (op.anchor.point) {
            .point => |p| p,
            .beginning => |ref| try getExplicitPoint(inp, outputs, ref, idx, .{ .beginning = .self }, orientation),
            .end => |ref| try getExplicitPoint(inp, outputs, ref, idx, .{ .end = .self }, orientation),
            .middle => |ref| try getExplicitPoint(inp, outputs, ref, idx, .{ .middle = .self }, orientation),
            .fraction => |frac| try getExplicitPoint(inp, outputs, frac.element, idx, .{ .fraction = frac }, orientation),
            .self => ctx_begin orelse inputs.Point{ .x = 0, .y = 0 },
        };
        if (isPointRow(inp, idx)) {
            return translatePolylineToPoint(allocator, prev_poly, pt);
        }
        const poly = try allocator.alloc(inputs.Point, vectors.len + 1);
        poly[0] = pt;
        var cur = pt;
        for (vectors, 0..) |v, j| {
            cur = inputs.Point{ .x = cur.x + v.x, .y = cur.y + v.y };
            poly[j + 1] = cur;
        }
        return poly;
    } else if (op == .rotate) {
        const arg = op.rotate.elements[0];
        const rot_pt = try resolveGeneralPoint(allocator, arg.point, ctx_begin, ctx_end, inp, outputs, orientation, coordinate_type, plot_steps);
        return processRotateOp(allocator, prev_poly, arg, rot_pt);
    } else if (op == .scale) {
        const arg = op.scale.elements[0];
        return processScaleOp(allocator, prev_poly, arg, vectors, orientation, ctx_begin);
    } else if (op == .mirror) {
        switch (op.mirror.target) {
            .line => |l| {
                return processMirrorOp(allocator, prev_poly, l, orientation, ctx_begin);
            },
            .vector => |v| {
                return processMirrorOp(allocator, prev_poly, inputs.Line{ .a = v.x, .b = v.y, .c = 0 }, orientation, ctx_begin);
            },
            .element => |eref| {
                const line = try resolveElementToLine(allocator, inp, outputs, eref, idx, coordinate_type, orientation, plot_steps);
                return processMirrorOp(allocator, prev_poly, line, orientation, ctx_begin);
            },
            .point => |gp| {
                const pt = try resolveGeneralPoint(allocator, gp, ctx_begin, ctx_end, inp, outputs, orientation, coordinate_type, plot_steps);
                const poly = try allocator.alloc(inputs.Point, prev_poly.len);
                for (prev_poly, 0..) |p, j| {
                    poly[j] = inputs.Point{ .x = 2 * pt.x - p.x, .y = 2 * pt.y - p.y };
                }
                return poly;
            },
        }
    } else if (op == .project) {
        switch (op.project.target) {
            .point => |gp| {
                const pt = try resolveGeneralPoint(allocator, gp, ctx_begin, ctx_end, inp, outputs, orientation, coordinate_type, plot_steps);
                return processUnitVectorAtPoint(allocator, prev_poly, pt, .project);
            },
            .element => |eref| {
                const line = try resolveElementToLine(allocator, inp, outputs, eref, idx, coordinate_type, orientation, plot_steps);
                return processProjectOp(allocator, prev_poly, .{ .line = line }, orientation, ctx_begin, false);
            },
            else => |target| {
                return processProjectOp(allocator, prev_poly, target, orientation, ctx_begin, false);
            },
        }
    } else if (op == .orthogonal) {
        switch (op.orthogonal.target) {
            .point => |gp| {
                const pt = try resolveGeneralPoint(allocator, gp, ctx_begin, ctx_end, inp, outputs, orientation, coordinate_type, plot_steps);
                return processUnitVectorAtPoint(allocator, prev_poly, pt, .orthogonal);
            },
            .element => |eref| {
                const line = try resolveElementToLine(allocator, inp, outputs, eref, idx, coordinate_type, orientation, plot_steps);
                const total_dx = prev_poly[prev_poly.len - 1].x - prev_poly[0].x;
                const total_dy = prev_poly[prev_poly.len - 1].y - prev_poly[0].y;
                const denom = line.a * line.a + line.b * line.b;
                var proj_dx: f32 = 0;
                var proj_dy: f32 = 0;
                if (denom > 1e-10) {
                    const dot = total_dx * line.a + total_dy * line.b;
                    const scale = dot / denom;
                    proj_dx = scale * line.a;
                    proj_dy = scale * line.b;
                }
                const orth_poly = try processOrthogonalOp(allocator, prev_poly, .{ .line = line }, orientation, ctx_begin, false);
                for (orth_poly) |*p| {
                    p.x += proj_dx;
                    p.y += proj_dy;
                }
                return orth_poly;
            },
            else => |target| {
                return processOrthogonalOp(allocator, prev_poly, target, orientation, ctx_begin, false);
            },
        }
    } else if (op == .shift) {
        var cur: []inputs.Point = try allocator.dupe(inputs.Point, prev_poly);
        for (op.shift.vectors) |v| {
            var shifted = try allocator.alloc(inputs.Point, cur.len);
            for (cur, 0..) |p, j| {
                shifted[j] = inputs.Point{ .x = p.x + v.x, .y = p.y + v.y };
            }
            allocator.free(cur);
            cur = shifted;
        }
        return cur;
    } else if (op == .center) {
        const poly = try allocator.alloc(inputs.Point, 1);
        poly[0] = polylineCenter(prev_poly, isPointRow(inp, idx));
        return poly;
    } else if (op == .none) {
        return allocator.dupe(inputs.Point, prev_poly);
    } else unreachable;
}

/// Whether a composite contains a scale or orthogonal tine op that is forbidden
/// for point (pt2d) output from the tine's own base geometry.
pub fn compositeRejectsPointOps(c: Composite, is_pt2d: bool) bool {
    return switch (c) {
        .hook => |h| compositeInsideRejectsPointOps(h.right, is_pt2d),
        .train => |t| compositeInsideRejectsPointOps(t.left, is_pt2d) or compositeInsideRejectsPointOps(t.right, is_pt2d),
    };
}

fn compositeInsideRejectsPointOps(tine: CompositeInside, is_pt2d: bool) bool {
    return switch (tine) {
        .inside => |c| compositeRejectsPointOps(c.*, is_pt2d),
        .nestedComposite => |c| compositeRejectsPointOps(c.*, is_pt2d),
        .power => |pc| {
            var r = false;
            for (pc.compose.ops) |op| {
                r = r or switch (op) {
                    .scale => is_pt2d,
                    .orthogonal => is_pt2d,
                    else => false,
                };
            }
            if (r) return true;
            // also check any nested composites? ops don't contain composites, composites are outside
            return false;
        },
        .stop => |op| switch (op) {
            .scale => is_pt2d,
            .orthogonal => is_pt2d,
            else => false,
        },
    };
}

fn applyComposeToPolyline(
    allocator: std.mem.Allocator,
    compose: Compose,
    base: []const inputs.Point,
    vectors: []const inputs.Vector,
    inp: inputs.Inputs,
    outputs: OutputsValidated,
    idx: usize,
    orientation: CoordinateOrientation,
    coordinate_type: CoordinateType,
    plot_steps: PlotSteps,
) ToExplicitPointError![]inputs.Point {
    const current = try allocator.dupe(inputs.Point, base);
    var ctx_begin: ?inputs.Point = if (current.len > 0) current[0] else null;
    var ctx_end: ?inputs.Point = if (current.len > 0) current[current.len - 1] else null;
    var polylines_arr = try allocator.alloc([]inputs.Point, compose.ops.len + 1);
    var poly_count: usize = 0;
    var i = compose.ops.len;
    while (i > 0) {
        i -= 1;
        const op = compose.ops[i];
        if (op != .anchor and poly_count == 0) {
            polylines_arr[poly_count] = try allocator.dupe(inputs.Point, current);
            ctx_begin = polylines_arr[poly_count][0];
            ctx_end = polylines_arr[poly_count][polylines_arr[poly_count].len - 1];
            poly_count += 1;
        }
        var poly: []inputs.Point = undefined;
        if (op == .anchor) {
            const pt = switch (op.anchor.point) {
                .point => |p| p,
                .beginning => |ref| try getExplicitPoint(inp, outputs, ref, idx, .{ .beginning = .self }, orientation),
                .end => |ref| try getExplicitPoint(inp, outputs, ref, idx, .{ .end = .self }, orientation),
                .middle => |ref| try getExplicitPoint(inp, outputs, ref, idx, .{ .middle = .self }, orientation),
                .fraction => |frac| try getExplicitPoint(inp, outputs, frac.element, idx, .{ .fraction = frac }, orientation),
                .self => ctx_begin orelse inputs.Point{ .x = 0, .y = 0 },
            };
            if (isPointRow(inp, idx)) {
                if (poly_count == 0) {
                    poly = try translatePolylineToPoint(allocator, current, pt);
                } else {
                    poly = try translatePolylineToPoint(allocator, polylines_arr[poly_count - 1], pt);
                }
            } else {
                poly = try allocator.alloc(inputs.Point, vectors.len + 1);
                poly[0] = pt;
                var cur_pt = pt;
                for (vectors, 0..) |v, j| {
                    cur_pt = inputs.Point{ .x = cur_pt.x + v.x, .y = cur_pt.y + v.y };
                    poly[j + 1] = cur_pt;
                }
            }
            polylines_arr[poly_count] = poly;
            ctx_begin = poly[0];
            ctx_end = poly[poly.len - 1];
            poly_count += 1;
        } else if (op == .rotate) {
            const arg = op.rotate.elements[0];
            const prev_poly = if (poly_count == 0) current else polylines_arr[poly_count - 1];
            const rot_pt = try resolveGeneralPoint(allocator, arg.point, ctx_begin, ctx_end, inp, outputs, orientation, coordinate_type, plot_steps);
            poly = try processRotateOp(allocator, prev_poly, arg, rot_pt);
            polylines_arr[poly_count] = poly;
            poly_count += 1;
        } else if (op == .scale) {
            const arg = op.scale.elements[0];
            const prev_poly = if (poly_count == 0) current else polylines_arr[poly_count - 1];
            poly = try processScaleOp(allocator, prev_poly, arg, vectors, orientation, ctx_begin);
            polylines_arr[poly_count] = poly;
            poly_count += 1;
        } else if (op == .mirror) {
            const prev_poly = if (poly_count == 0) current else polylines_arr[poly_count - 1];
            switch (op.mirror.target) {
                .line => |l| {
                    poly = try processMirrorOp(allocator, prev_poly, l, orientation, ctx_begin);
                },
                .vector => |v| {
                    poly = try processMirrorOp(allocator, prev_poly, inputs.Line{ .a = v.x, .b = v.y, .c = 0 }, orientation, ctx_begin);
                },
                .element => |eref| {
                    const line = try resolveElementToLine(allocator, inp, outputs, eref, idx, coordinate_type, orientation, plot_steps);
                    poly = try processMirrorOp(allocator, prev_poly, line, orientation, ctx_begin);
                },
                .point => |gp| {
                    const pt = try resolveGeneralPoint(allocator, gp, ctx_begin, ctx_end, inp, outputs, orientation, coordinate_type, plot_steps);
                    poly = try allocator.alloc(inputs.Point, prev_poly.len);
                    for (prev_poly, 0..) |p, j| {
                        poly[j] = inputs.Point{ .x = 2 * pt.x - p.x, .y = 2 * pt.y - p.y };
                    }
                },
            }
            polylines_arr[poly_count] = poly;
            poly_count += 1;
        } else if (op == .shift) {
            const prev_poly = if (poly_count == 0) current else polylines_arr[poly_count - 1];
            var cur_poly = try allocator.dupe(inputs.Point, prev_poly);
            for (op.shift.vectors) |v| {
                var shifted = try allocator.alloc(inputs.Point, cur_poly.len);
                for (cur_poly, 0..) |p, j| {
                    shifted[j] = inputs.Point{ .x = p.x + v.x, .y = p.y + v.y };
                }
                allocator.free(cur_poly);
                cur_poly = shifted;
            }
            polylines_arr[poly_count] = cur_poly;
            poly_count += 1;
        } else if (op == .center) {
            const prev_poly = if (poly_count == 0) current else polylines_arr[poly_count - 1];
            const poly_c = try allocator.alloc(inputs.Point, 1);
            poly_c[0] = polylineCenter(prev_poly, isPointRow(inp, idx));
            polylines_arr[poly_count] = poly_c;
            poly_count += 1;
        } else if (op == .none) {
            const prev_poly = if (poly_count == 0) current else polylines_arr[poly_count - 1];
            polylines_arr[poly_count] = try allocator.dupe(inputs.Point, prev_poly);
            poly_count += 1;
        } else {
            const prev_poly = if (poly_count == 0) current else polylines_arr[poly_count - 1];
            polylines_arr[poly_count] = try allocator.dupe(inputs.Point, prev_poly);
            poly_count += 1;
        }
    }
    allocator.free(current);
    const result = try allocator.dupe(inputs.Point, polylines_arr[poly_count - 1]);
    for (0..poly_count) |k| {
        allocator.free(polylines_arr[k]);
    }
    allocator.free(polylines_arr);
    return result;
}

/// Unwraps the `power` (`^:n`) suffix on every transformation pair into its
/// expanded form: the pair's operations repeated `n` times. The result is the
/// same list of operations one would get by writing the operation out `n`
/// times joined with `&`. This is done before any phase runs so that from this
/// point on a powered pair is indistinguishable from an ordinary, manually
/// unrolled pair. Composite pairs (train/hook) are left untouched because a
/// compound result is not a single polyline and therefore cannot be threaded.
fn unwrapPairPower(allocator: std.mem.Allocator, outputs: OutputsValidated) ToExplicitPointError!OutputsValidated {
    var has_power = false;
    for (outputs.transformationPairs) |pair| {
        if (pair.power != null and pair.composite == null) {
            has_power = true;
            break;
        }
    }
    if (!has_power) return outputs;

    const result = try allocator.alloc(OutputTransformationPair, outputs.transformationPairs.len);
    for (outputs.transformationPairs, 0..) |pair, i| {
        const times = pair.power orelse 1;
        if (pair.power == null or pair.composite != null) {
            result[i] = pair;
            continue;
        }
        const src = pair.operation.ops;
        const ops = try allocator.alloc(OneArgFunctionPartial, src.len * @as(usize, times));
        var k: usize = 0;
        for (0..times) |_| {
            for (src) |op| {
                ops[k] = op;
                k += 1;
            }
        }
        result[i] = OutputTransformationPair{
            .outputName = pair.outputName,
            .operation = .{ .ops = ops },
        };
    }
    return OutputsValidated{ .transformationPairs = result };
}

/// Phase 1 — Scan: Detect any non-point references (beginning, end, middle, fraction)
/// among all anchors. This flag gates Phase 3 vs Phase 4.
///
/// Phase 2 — Compose with non-anchor ops: If any transformation pair contains a
/// rotate, scale, or mirror op, process it right-to-left (matching `&` semantics):
/// - Build polylines from anchor points + input vectors
/// - Transform each polyline through each non-anchor op in sequence
/// - Flatten resulting polylines back to flat anchor ops
/// - ctx_begin/ctx_end are tracked after each op for self-referencing elements
///
/// Phase 3 — Expand plain anchors (no non-anchor ops, no non-point refs):
/// origin/fixed mode → processOriginFixed: each anchor becomes a (begin, end) pair
/// using the input vector sum, with origin accumulation in origin mode.
/// coord mode → local frame chaining: each anchor positions in a frame derived from
/// (anchors[i+1] - anchor_i) direction, with three sub-branches for vector vs no-vector
/// and all-steps vs last-step handling (see processCoordNoVectors/AllSteps/LastStep).
///
/// Phase 4 — Resolve references: If Phase 1 found non-point references (and Phase 2
/// did not trigger), resolve them via resolveNonPointReferences, replacing each
/// beginning/end/middle/fraction with its explicit point coordinate.
pub fn toExplicitPoint(allocator: std.mem.Allocator, inp: inputs.Inputs, outputs_in: OutputsValidated, orientation: CoordinateOrientation, plot_steps: PlotSteps, output_idx: usize, coordinate_type: CoordinateType) ToExplicitPointError!OutputsValidated {
    const outputs = try unwrapPairPower(allocator, outputs_in);
    var has_non_point_refs = false;
    for (outputs.transformationPairs) |pair| {
        for (pair.operation.ops) |op| {
            if (op == .anchor) {
                switch (op.anchor.point) {
                    .point => {},
                    else => has_non_point_refs = true,
                }
            }
        }
    }

    // Phase 2: Compose with non-anchor operations (rotate, scale, mirror)
    //
    // Steps:
    // - Scan all transformation pairs for any non-anchor op
    // - If none found, skip to Phase 3
    // - For each pair with mixed ops (anchors + transforms):
    //   - Collect input vectors
    //   - Process ops right-to-left (matching & composition):
    //     - anchor: build polyline from resolved point + vectors
    //     - rotate: rotate previous polyline around the rotation center
    //     - scale:  scale previous polyline (coord: local frame; non-coord: relative)
    //     - mirror: mirror previous polyline over a line
    //   - ctx_begin/ctx_end updated after each op for self-references
    //   - Flatten all polylines back to a flat sequence of anchor ops
    {
        var has_non_anchor = false;
        for (outputs.transformationPairs) |pair| {
            if (pair.composite != null) {
                has_non_anchor = true;
                break;
            }
            for (pair.operation.ops) |op| {
                if (op != .anchor) {
                    has_non_anchor = true;
                    break;
                }
            }
            if (has_non_anchor) break;
        }

        if (has_non_anchor) {
            var result_pairs = try allocator.alloc(OutputTransformationPair, outputs.transformationPairs.len);

            for (outputs.transformationPairs, 0..) |pair, idx| {
                if (idx != output_idx) {
                    result_pairs[idx] = pair;
                    continue;
                }

                if (pair.composite) |composite| {
                    // Composite (hook/train) pair: evaluate each tine against the
                    // element's base geometry and flatten every resulting polyline
                    // into anchor ops. Unlike a plain compose, ALL tines are kept
                    // even when plot_steps == .last because the compound is a
                    // combination of results, not a sequence of intermediate steps.
                    const vectors = try collectVectors(allocator, inp, idx, coordinate_type, orientation);
                    defer allocator.free(vectors);
                    const base = try collectBasePolyline(allocator, inp, idx, vectors);
                    defer allocator.free(base);
                    const polylines = try evalCompositePolyline(allocator, composite, base, vectors, inp, outputs, idx, orientation, coordinate_type, plot_steps);
                    result_pairs[idx] = try flattenPolylinesForInput(allocator, polylines, polylines.len, pair.outputName, inp, idx);
                    continue;
                }

                const ops = pair.operation.ops;
                const num_ops = ops.len;

                var has_mixed = false;
                for (ops) |op| {
                    if (op != .anchor) {
                        has_mixed = true;
                        break;
                    }
                }

                if (!has_mixed) {
                    if (isPointRow(inp, idx)) {
                        // Pure-anchor point row in a mixed compose: translate the
                        // input point set so its centroid lands on each anchor.
                        // With plot_steps == .all, keep the original set as the
                        // first step so the movement is visible.
                        const vectors = try collectVectors(allocator, inp, idx, coordinate_type, orientation);
                        defer allocator.free(vectors);
                        const base = try collectBasePolyline(allocator, inp, idx, vectors);
                        const anchors = try collectAnchorsReversed(allocator, ops);
                        defer allocator.free(anchors);
                        var polylines = try allocator.alloc([]inputs.Point, 2);
                        polylines[0] = base;
                        var cur_poly = base;
                        for (anchors) |a| {
                            const next = try translatePolylineToPoint(allocator, cur_poly, a);
                            if (cur_poly.ptr != base.ptr) allocator.free(cur_poly);
                            cur_poly = next;
                        }
                        polylines[1] = cur_poly;
                        if (plot_steps == .last) {
                            allocator.free(polylines[0]);
                            polylines[0] = polylines[1];
                            result_pairs[idx] = try flattenPolylinesForInput(allocator, polylines, 1, pair.outputName, inp, idx);
                        } else {
                            result_pairs[idx] = try flattenPolylinesForInput(allocator, polylines, 2, pair.outputName, inp, idx);
                        }
                    } else {
                        result_pairs[idx] = pair;
                    }
                    continue;
                }

                const vectors = try collectVectors(allocator, inp, idx, coordinate_type, orientation);
                defer allocator.free(vectors);

                var ctx_begin: ?inputs.Point = null;
                var ctx_end: ?inputs.Point = null;

                // +1 slot to accommodate a synthesized base polyline when the
                // compose contains no anchor op.
                var polylines = try allocator.alloc([]inputs.Point, num_ops + 1);
                var poly_count: usize = 0;

                var i: usize = num_ops;
                while (i > 0) {
                    i -= 1;
                    const op = ops[i];

                    if (op != .anchor and poly_count == 0) {
                        const base = try collectBasePolyline(allocator, inp, idx, vectors);
                        polylines[poly_count] = base;
                        ctx_begin = base[0];
                        ctx_end = base[base.len - 1];
                        poly_count += 1;
                    }

                    var poly: []inputs.Point = undefined;
                    if (op == .anchor) {
                        const pt = switch (op.anchor.point) {
                            .point => |p| p,
                            .beginning => |ref| try getExplicitPoint(inp, outputs, ref, idx, .{ .beginning = .self }, orientation),
                            .end => |ref| try getExplicitPoint(inp, outputs, ref, idx, .{ .end = .self }, orientation),
                            .middle => |ref| try getExplicitPoint(inp, outputs, ref, idx, .{ .middle = .self }, orientation),
                            .fraction => |frac| try getExplicitPoint(inp, outputs, frac.element, idx, .{ .fraction = frac }, orientation),
                            .self => ctx_begin orelse inputs.Point{ .x = 0, .y = 0 },
                        };
                        if (isPointRow(inp, idx)) {
                            if (poly_count == 0) {
                                const base = try collectBasePolyline(allocator, inp, idx, vectors);
                                poly = try translatePolylineToPoint(allocator, base, pt);
                                allocator.free(base);
                            } else {
                                poly = try translatePolylineToPoint(allocator, polylines[poly_count - 1], pt);
                            }
                        } else {
                            poly = try allocator.alloc(inputs.Point, vectors.len + 1);
                            poly[0] = pt;
                            var cur = pt;
                            for (vectors, 0..) |v, j| {
                                cur = inputs.Point{ .x = cur.x + v.x, .y = cur.y + v.y };
                                poly[j + 1] = cur;
                            }
                        }
                    } else if (op == .rotate) {
                        const arg = op.rotate.elements[0];
                        const prev_poly = polylines[poly_count - 1];
                        const rot_pt = try resolveGeneralPoint(allocator, arg.point, ctx_begin, ctx_end, inp, outputs, orientation, coordinate_type, plot_steps);
                        poly = try processRotateOp(allocator, prev_poly, arg, rot_pt);
                    } else if (op == .scale) {
                        const arg = op.scale.elements[0];
                        const prev_poly = polylines[poly_count - 1];
                        poly = try processScaleOp(allocator, prev_poly, arg, vectors, orientation, ctx_begin);
                    } else if (op == .mirror) {
                        const prev_poly = polylines[poly_count - 1];
                        switch (op.mirror.target) {
                            .line => |l| {
                                poly = try processMirrorOp(allocator, prev_poly, l, orientation, ctx_begin);
                            },
                            .vector => |v| {
                                poly = try processMirrorOp(allocator, prev_poly, inputs.Line{ .a = v.x, .b = v.y, .c = 0 }, orientation, ctx_begin);
                            },
                            .element => |eref| {
                                const line = try resolveElementToLine(allocator, inp, outputs, eref, idx, coordinate_type, orientation, plot_steps);
                                poly = try processMirrorOp(allocator, prev_poly, line, orientation, ctx_begin);
                            },
                            .point => |gp| {
                                const pt = try resolveGeneralPoint(allocator, gp, ctx_begin, ctx_end, inp, outputs, orientation, coordinate_type, plot_steps);
                                poly = try allocator.alloc(inputs.Point, prev_poly.len);
                                for (prev_poly, 0..) |p, j| {
                                    poly[j] = inputs.Point{ .x = 2 * pt.x - p.x, .y = 2 * pt.y - p.y };
                                }
                            },
                        }
                    } else if (op == .project) {
                        const prev_poly = polylines[poly_count - 1];
                        switch (op.project.target) {
                            .point => |gp| {
                                const pt = try resolveGeneralPoint(allocator, gp, ctx_begin, ctx_end, inp, outputs, orientation, coordinate_type, plot_steps);
                                poly = try processUnitVectorAtPoint(allocator, prev_poly, pt, .project);
                            },
                            .element => |eref| {
                                const line = try resolveElementToLine(allocator, inp, outputs, eref, idx, coordinate_type, orientation, plot_steps);
                                poly = try processProjectOp(allocator, prev_poly, .{ .line = line }, orientation, ctx_begin, false);
                            },
                            else => |target| {
                                poly = try processProjectOp(allocator, prev_poly, target, orientation, ctx_begin, false);
                            },
                        }
                    } else if (op == .orthogonal) {
                        const prev_poly = polylines[poly_count - 1];
                        switch (op.orthogonal.target) {
                            .point => |gp| {
                                const pt = try resolveGeneralPoint(allocator, gp, ctx_begin, ctx_end, inp, outputs, orientation, coordinate_type, plot_steps);
                                poly = try processUnitVectorAtPoint(allocator, prev_poly, pt, .orthogonal);
                            },
                            .element => |eref| {
                                const line = try resolveElementToLine(allocator, inp, outputs, eref, idx, coordinate_type, orientation, plot_steps);
                                // For orthogonal relative to another output, the result should start
                                // at the end of where the projection onto that output would land.
                                // Compute the projection component, run orthogonal with preserve_start=false
                                // (which anchors at the foot on the referenced line), then shift by the
                                // projection component so the orthogonal begins at the projection's end.
                                const total_dx = prev_poly[prev_poly.len - 1].x - prev_poly[0].x;
                                const total_dy = prev_poly[prev_poly.len - 1].y - prev_poly[0].y;
                                const denom = line.a * line.a + line.b * line.b;
                                var proj_dx: f32 = 0;
                                var proj_dy: f32 = 0;
                                if (denom > 1e-10) {
                                    const dot = total_dx * line.a + total_dy * line.b;
                                    const scale = dot / denom;
                                    proj_dx = scale * line.a;
                                    proj_dy = scale * line.b;
                                }
                                const orth_poly = try processOrthogonalOp(allocator, prev_poly, .{ .line = line }, orientation, ctx_begin, false);
                                for (orth_poly) |*p| {
                                    p.x += proj_dx;
                                    p.y += proj_dy;
                                }
                                poly = orth_poly;
                            },
                            else => |target| {
                                poly = try processOrthogonalOp(allocator, prev_poly, target, orientation, ctx_begin, false);
                            },
                        }
                    } else if (op == .shift) {
                        const prev_poly = polylines[poly_count - 1];
                        var cur = prev_poly;
                        var owned = false;
                        for (op.shift.vectors) |v| {
                            var shifted = try allocator.alloc(inputs.Point, cur.len);
                            for (cur, 0..) |p, j| {
                                shifted[j] = inputs.Point{ .x = p.x + v.x, .y = p.y + v.y };
                            }
                            if (owned and cur.ptr != prev_poly.ptr) {
                                allocator.free(cur);
                            }
                            cur = shifted;
                            owned = true;
                        }
                        poly = cur;
                    } else if (op == .center) {
                        const prev_poly = polylines[poly_count - 1];
                        poly = try allocator.alloc(inputs.Point, 1);
                        poly[0] = polylineCenter(prev_poly, isPointRow(inp, idx));
                    } else continue;
                    polylines[poly_count] = poly;
                    ctx_begin = poly[0];
                    ctx_end = poly[poly.len - 1];
                    poly_count += 1;
                }

                if (plot_steps == .last and poly_count > 1) {
                    for (0..poly_count - 1) |j| {
                        allocator.free(polylines[j]);
                    }
                    polylines[0] = polylines[poly_count - 1];
                    result_pairs[idx] = try flattenPolylinesForInput(allocator, polylines, 1, pair.outputName, inp, idx);
                } else {
                    result_pairs[idx] = try flattenPolylinesForInput(allocator, polylines, poly_count, pair.outputName, inp, idx);
                }
            }

            return OutputsValidated{ .transformationPairs = result_pairs };
        }
    }

    // ORIGIN and FIXED MODE: common handling via processOriginFixed
    if ((orientation == .origin or orientation == .fixed) and !has_non_point_refs) {
        return try processOriginFixed(allocator, outputs, inp, orientation, coordinate_type, plot_steps);
    }

    // Phase 3 (coord): chained frame-based geometry for any number of anchors
    //
    // Each anchor i defines a new local frame using the delta (anchors[i+1] - anchor_i)
    // as the x-axis direction. Subsequent anchors are positioned via line intersection
    // in the current frame.
    //
    // Steps:
    // - Only process the output_idx pair; copy others unchanged
    // - Collect explicit-point anchors in reverse order
    // - Collect input vectors
    // - Three sub-branches:
    //   A. vectors.len == 0: processCoordNoVectors — each anchor gets begin=end at
    //      its global position (line intersection of two frame-aligned lines)
    //   B. plot_steps == .all and >1 anchors: processCoordAllSteps — generate full
    //      polylines at every anchor position (all intermediate steps visible)
    //   C. otherwise: processCoordLastStep — walk all anchors to build the frame,
    //      then emit one polyline at the final anchor position
    if (orientation == .coord and !has_non_point_refs) {
        var result_pairs = try allocator.alloc(OutputTransformationPair, outputs.transformationPairs.len);

        for (outputs.transformationPairs, 0..) |pair, idx| {
            if (idx != output_idx) {
                result_pairs[idx] = pair;
                continue;
            }
            // A polygon has no vector frame for `coord` to reorient. Treat its
            // anchors as centroid translations, just like the other point rows,
            // and retain the complete transformed rings.
            if ((try polygonTemplate(allocator, inp, idx)) != null) {
                result_pairs[idx] = try processPointRowAnchors(allocator, inp, idx, pair, coordinate_type, orientation, plot_steps);
                continue;
            }
            const anchors = try collectAnchorsReversed(allocator, pair.operation.ops);
            if (anchors.len < 1) {
                result_pairs[idx] = pair;
                continue;
            }

            const vectors = try collectVectors(allocator, inp, output_idx, coordinate_type, .coord);
            defer allocator.free(vectors);

            if (vectors.len == 0) {
                const new_ops = try processCoordNoVectors(allocator, anchors);
                result_pairs[idx] = OutputTransformationPair{
                    .outputName = pair.outputName,
                    .operation = .{ .ops = new_ops },
                };
                continue;
            }

            if (plot_steps == .all and anchors.len > 1) {
                const new_ops = try processCoordAllSteps(allocator, anchors, vectors);
                result_pairs[idx] = OutputTransformationPair{
                    .outputName = pair.outputName,
                    .operation = .{ .ops = new_ops },
                };
            } else {
                const new_ops = try processCoordLastStep(allocator, anchors, vectors);
                result_pairs[idx] = OutputTransformationPair{
                    .outputName = pair.outputName,
                    .operation = .{ .ops = new_ops },
                };
            }
        }

        return OutputsValidated{ .transformationPairs = result_pairs };
    }

    if (!has_non_point_refs) {
        return outputs;
    }

    const resolved = try resolveNonPointReferences(allocator, inp, outputs, orientation);
    if ((try polygonTemplate(allocator, inp, output_idx)) != null) {
        const result_pairs = try allocator.alloc(OutputTransformationPair, resolved.transformationPairs.len);
        @memcpy(result_pairs, resolved.transformationPairs);
        result_pairs[output_idx] = try processPointRowAnchors(allocator, inp, output_idx, resolved.transformationPairs[output_idx], coordinate_type, orientation, plot_steps);
        return .{ .transformationPairs = result_pairs };
    }
    return resolved;
}

fn polarPolygonPointToCartesian(p: inputs.Point) inputs.Point {
    const angle = @as(f64, p.y) * std.math.pi / 180.0;
    return .{
        .x = @floatCast(@as(f64, p.x) * @cos(angle)),
        .y = @floatCast(@as(f64, p.x) * @sin(angle)),
    };
}

/// Converts only the selected polygon row to Cartesian coordinates. Other rows
/// are borrowed unchanged because their styles may use different coordinates.
fn cartesianPolygonInput(allocator: std.mem.Allocator, inp: inputs.Inputs, idx: usize) ToExplicitPointError!inputs.Inputs {
    const rows = try allocator.dupe(inputs.InputElementRow, inp.input);
    if (idx >= rows.len) return .{ .input = rows };

    const elements = try allocator.dupe(inputs.InputElement, rows[idx].row);
    for (elements) |*elem| {
        switch (elem.*) {
            .polygon => |rings| {
                const cartesian_rings = try allocator.alloc([]const inputs.Point, rings.len);
                for (rings, 0..) |ring, ring_idx| {
                    const cartesian_ring = try allocator.alloc(inputs.Point, ring.len);
                    for (ring, 0..) |p, point_idx| cartesian_ring[point_idx] = polarPolygonPointToCartesian(p);
                    cartesian_rings[ring_idx] = cartesian_ring;
                }
                elem.* = .{ .polygon = cartesian_rings };
            },
            else => {},
        }
    }
    rows[idx].row = elements;
    return .{ .input = rows };
}

/// Runs polygon output transformations in Cartesian space. Polar input is
/// canonicalized first, so anchors, centroids, shifts, rotations, mirrors, and
/// projections all operate on the shape that will be rendered.
pub fn toExplicitPointForPoly2d(allocator: std.mem.Allocator, inp: inputs.Inputs, outputs_in: OutputsValidated, orientation: CoordinateOrientation, plot_steps: PlotSteps, output_idx: usize, coordinate_type: CoordinateType) ToExplicitPointError!OutputsValidated {
    if (coordinate_type == .xy) return toExplicitPoint(allocator, inp, outputs_in, orientation, plot_steps, output_idx, coordinate_type);
    const cartesian_input = try cartesianPolygonInput(allocator, inp, output_idx);
    return toExplicitPoint(allocator, cartesian_input, outputs_in, orientation, plot_steps, output_idx, .xy);
}

test "resolveNonPointReferences" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // Pair with beginning reference to other output
    const eref = ElementReference{ .other = "out2" };
    const gp = GeneralPoint{ .beginning = eref };
    const ops = [_]OneArgFunctionPartial{
        .{ .anchor = .{ .point = gp } },
    };
    const pair1 = OutputTransformationPair{ .outputName = "out1", .operation = .{ .ops = &ops } };
    const pair2 = OutputTransformationPair{ .outputName = "out2", .operation = .{ .ops = &[1]OneArgFunctionPartial{.{ .anchor = .{ .point = .{ .point = .{ .x = 1.0, .y = 1.0 } } } }} } };
    const validated = OutputsValidated{ .transformationPairs = &[2]OutputTransformationPair{ pair1, pair2 } };

    const v = inputs.InputElement{ .vector = .{ .x = 2.0, .y = 3.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[2]inputs.InputElementRow{ row, row } };

    const res = try resolveNonPointReferences(a, inp, validated, .fixed);
    try testing.expectEqual(@as(usize, 2), res.transformationPairs.len);
    // out1's beginning reference to out2 resolved: beginning of [2,3] = (0,0)
    try testing.expectEqual(@as(f32, 0.0), res.transformationPairs[0].operation.ops[0].anchor.point.point.x);
    try testing.expectEqual(@as(f32, 0.0), res.transformationPairs[0].operation.ops[0].anchor.point.point.y);
}

/// Resolves non-point element references (beginning, end, middle, fraction) in all ops
/// to explicit point coordinates. Ops that already have explicit points or are
/// non-anchor ops are passed through unchanged.
///
/// Example:
/// ```
/// const res = try resolveNonPointReferences(a, inp, validated, .fixed);
/// // res.transformationPairs[i].operation.ops[j] all have .point = explicit (x,y)
/// ```
fn resolveNonPointReferences(allocator: std.mem.Allocator, inp: inputs.Inputs, outputs: OutputsValidated, orientation: CoordinateOrientation) ToExplicitPointError!OutputsValidated {
    var result_pairs = try allocator.alloc(OutputTransformationPair, outputs.transformationPairs.len);

    for (outputs.transformationPairs, 0..) |pair, idx| {
        var new_ops = try allocator.alloc(OneArgFunctionPartial, pair.operation.ops.len);

        for (pair.operation.ops, 0..) |op, op_idx| {
            switch (op) {
                .anchor => |anchor| {
                    var new_point = anchor.point;
                    switch (anchor.point) {
                        .point => {},
                        .beginning => |eref| {
                            const explicit = try getExplicitPoint(inp, outputs, eref, idx, .{ .beginning = .self }, orientation);
                            new_point = .{ .point = explicit };
                        },
                        .end => |eref| {
                            const explicit = try getExplicitPoint(inp, outputs, eref, idx, .{ .end = .self }, orientation);
                            new_point = .{ .point = explicit };
                        },
                        .middle => |eref| {
                            const explicit = try getExplicitPoint(inp, outputs, eref, idx, .{ .middle = .self }, orientation);
                            new_point = .{ .point = explicit };
                        },
                        .fraction => |frac| {
                            const explicit = try getExplicitPoint(inp, outputs, frac.element, idx, .{ .fraction = frac }, orientation);
                            new_point = .{ .point = explicit };
                        },
                        .self => {},
                    }
                    new_ops[op_idx] = OneArgFunctionPartial{ .anchor = .{ .point = new_point } };
                },
                else => {
                    new_ops[op_idx] = op;
                },
            }
        }

        result_pairs[idx] = OutputTransformationPair{
            .outputName = pair.outputName,
            .operation = .{ .ops = new_ops },
        };
    }

    return OutputsValidated{ .transformationPairs = result_pairs };
}

test "resolveGeneralPoint" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const p = inputs.Point{ .x = 3.0, .y = 4.0 };
    const ctx_b = inputs.Point{ .x = 1.0, .y = 1.0 };
    const ctx_e = inputs.Point{ .x = 3.0, .y = 3.0 };

    const v = inputs.InputElement{ .vector = .{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };
    const pair = OutputTransformationPair{ .outputName = "out", .operation = .{ .ops = &.{} } };
    const validated = OutputsValidated{ .transformationPairs = &[1]OutputTransformationPair{pair} };

    // Direct point
    const r1 = try resolveGeneralPoint(a, .{ .point = p }, ctx_b, ctx_e, inp, validated, .fixed, .xy, .last);
    try testing.expectEqual(@as(f32, 3.0), r1.x);
    try testing.expectEqual(@as(f32, 4.0), r1.y);

    // Beginning of self
    const r2 = try resolveGeneralPoint(a, .{ .beginning = .self }, ctx_b, ctx_e, inp, validated, .fixed, .xy, .last);
    try testing.expectEqual(@as(f32, 1.0), r2.x);
    try testing.expectEqual(@as(f32, 1.0), r2.y);

    // End of self
    const r3 = try resolveGeneralPoint(a, .{ .end = .self }, ctx_b, ctx_e, inp, validated, .fixed, .xy, .last);
    try testing.expectEqual(@as(f32, 3.0), r3.x);
    try testing.expectEqual(@as(f32, 3.0), r3.y);

    // Middle of self
    const r4 = try resolveGeneralPoint(a, .{ .middle = .self }, ctx_b, ctx_e, inp, validated, .fixed, .xy, .last);
    try testing.expectEqual(@as(f32, 2.0), r4.x);
    try testing.expectEqual(@as(f32, 2.0), r4.y);

    // Fraction 50% of self = (1,1) + 0.5*((3,3)-(1,1)) = (2,2)
    const r5 = try resolveGeneralPoint(a, .{ .fraction = .{ .fromStart = 50, .element = .self } }, ctx_b, ctx_e, inp, validated, .fixed, .xy, .last);
    try testing.expectEqual(@as(f32, 2.0), r5.x);
    try testing.expectEqual(@as(f32, 2.0), r5.y);

    // Fraction -50% of self = (1,1) + -0.5*((3,3)-(1,1)) = (0,0)
    const r6 = try resolveGeneralPoint(a, .{ .fraction = .{ .fromStart = -50, .element = .self } }, ctx_b, ctx_e, inp, validated, .fixed, .xy, .last);
    try testing.expectEqual(@as(f32, 0.0), r6.x);
    try testing.expectEqual(@as(f32, 0.0), r6.y);

    // Beginning of other output (out2 has no explicit ops, so falls back to raw input: beginning = (0,0))
    const eref = ElementReference{ .other = "out2" };
    const v2 = inputs.InputElement{ .vector = .{ .x = 5.0, .y = 5.0 } };
    const row2 = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v2} };
    const inp2 = inputs.Inputs{ .input = &[2]inputs.InputElementRow{ row, row2 } };
    const pair2 = OutputTransformationPair{ .outputName = "out2", .operation = .{ .ops = &.{} } };
    const validated2 = OutputsValidated{ .transformationPairs = &[2]OutputTransformationPair{ pair, pair2 } };
    const r7 = try resolveGeneralPoint(a, .{ .beginning = eref }, ctx_b, ctx_e, inp2, validated2, .fixed, .xy, .last);
    try testing.expectEqual(@as(f32, 0.0), r7.x);
    try testing.expectEqual(@as(f32, 0.0), r7.y);
}

/// Resolves a GeneralPoint (which may be a direct point, reference to beginning/end/middle
/// of self or another output, or a fractional position) to an explicit (x, y) coordinate.
///
/// Context (ctx_begin, ctx_end) is used for self-referencing elements in the current
/// transformation pipeline. For references to other outputs, the input data is consulted.
///
/// Example:
/// ```
/// const pt = try resolveGeneralPoint(.{.beginning = .self}, ctx_b, ctx_e, ...);
/// // pt = ctx_begin
/// ```
fn resolveGeneralPoint(
    allocator: std.mem.Allocator,
    pt: GeneralPoint,
    ctx_begin: ?inputs.Point,
    ctx_end: ?inputs.Point,
    inp: inputs.Inputs,
    outputs: OutputsValidated,
    orientation: CoordinateOrientation,
    coordinate_type: CoordinateType,
    plot_steps: PlotSteps,
) ToExplicitPointError!inputs.Point {
    switch (pt) {
        .point => |p| return p,
        .beginning => |ref| {
            if (ref == .self) return ctx_begin orelse return ToExplicitPointError.CannotDetermineExplicitPoint;
            return getTransformedExplicitPoint(allocator, inp, outputs, ref, .{ .beginning = .self }, orientation, coordinate_type, plot_steps);
        },
        .end => |ref| {
            if (ref == .self) return ctx_end orelse return ToExplicitPointError.CannotDetermineExplicitPoint;
            return getTransformedExplicitPoint(allocator, inp, outputs, ref, .{ .end = .self }, orientation, coordinate_type, plot_steps);
        },
        .middle => |ref| {
            if (ref == .self) {
                const b = ctx_begin orelse return ToExplicitPointError.CannotDetermineExplicitPoint;
                const e = ctx_end orelse return ToExplicitPointError.CannotDetermineExplicitPoint;
                return inputs.Point{ .x = (b.x + e.x) / 2.0, .y = (b.y + e.y) / 2.0 };
            }
            return getTransformedExplicitPoint(allocator, inp, outputs, ref, .{ .middle = .self }, orientation, coordinate_type, plot_steps);
        },
        .fraction => |frac| {
            if (frac.element == .self) {
                const b = ctx_begin orelse return ToExplicitPointError.CannotDetermineExplicitPoint;
                const e = ctx_end orelse return ToExplicitPointError.CannotDetermineExplicitPoint;
                const dx = e.x - b.x;
                const dy = e.y - b.y;
                const factor = @as(f32, @floatFromInt(frac.fromStart)) / 100.0;
                return inputs.Point{ .x = b.x + dx * factor, .y = b.y + dy * factor };
            }
            return getTransformedExplicitPoint(allocator, inp, outputs, frac.element, .{ .fraction = frac }, orientation, coordinate_type, plot_steps);
        },
        .self => return ctx_begin orelse return ToExplicitPointError.CannotDetermineExplicitPoint,
    }
}

test "getExplicitPoint" {
    // Two outputs: out1 has vectors [1,1], out2 has vectors [2,3]
    const v1 = inputs.InputElement{ .vector = .{ .x = 1.0, .y = 1.0 } };
    const v2 = inputs.InputElement{ .vector = .{ .x = 2.0, .y = 3.0 } };
    const row1 = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v1} };
    const row2 = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v2} };
    const inp = inputs.Inputs{ .input = &[2]inputs.InputElementRow{ row1, row2 } };

    const pair1 = OutputTransformationPair{ .outputName = "out1", .operation = .{ .ops = &.{} } };
    const pair2 = OutputTransformationPair{ .outputName = "out2", .operation = .{ .ops = &.{} } };
    const validated = OutputsValidated{ .transformationPairs = &[2]OutputTransformationPair{ pair1, pair2 } };

    // End of out2 (idx=0 referencing other=out2): sum of out2 vectors = (2,3)
    const r1 = try getExplicitPoint(inp, validated, .{ .other = "out2" }, 0, .{ .end = .self }, .fixed);
    try testing.expectEqual(@as(f32, 2.0), r1.x);
    try testing.expectEqual(@as(f32, 3.0), r1.y);

    // Beginning of out2 = (0,0)
    const r2 = try getExplicitPoint(inp, validated, .{ .other = "out2" }, 0, .{ .beginning = .self }, .fixed);
    try testing.expectEqual(@as(f32, 0.0), r2.x);
    try testing.expectEqual(@as(f32, 0.0), r2.y);

    // Middle of out2 = end/2 = (1, 1.5)
    const r3 = try getExplicitPoint(inp, validated, .{ .other = "out2" }, 0, .{ .middle = .self }, .fixed);
    try testing.expectEqual(@as(f32, 1.0), r3.x);
    try testing.expectEqual(@as(f32, 1.5), r3.y);

    // Fraction 50% of out2: factor = 50/100 = 0.5, (2,3)*0.5 = (1, 1.5)
    const r4 = try getExplicitPoint(inp, validated, .{ .other = "out2" }, 0, .{ .fraction = .{ .fromStart = 50, .element = .self } }, .fixed);
    try testing.expectEqual(@as(f32, 1.0), r4.x);
    try testing.expectEqual(@as(f32, 1.5), r4.y);

    // Fraction -50% of out2: factor = -50/100 = -0.5, (2,3)*-0.5 = (-1, -1.5)
    const r5 = try getExplicitPoint(inp, validated, .{ .other = "out2" }, 0, .{ .fraction = .{ .fromStart = -50, .element = .self } }, .fixed);
    try testing.expectEqual(@as(f32, -1.0), r5.x);
    try testing.expectEqual(@as(f32, -1.5), r5.y);

    // Self reference -> error (can't resolve self here, only .other)
    try testing.expectError(ToExplicitPointError.CannotDetermineExplicitPoint, getExplicitPoint(inp, validated, .self, 0, .{ .end = .self }, .fixed));

    // Unknown output name -> error
    try testing.expectError(ToExplicitPointError.CannotDetermineExplicitPoint, getExplicitPoint(inp, validated, .{ .other = "nonexistent" }, 0, .{ .end = .self }, .fixed));

    // Empty row -> error
    const row_empty = inputs.InputElementRow{ .row = &.{} };
    const inp_empty = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row_empty} };
    const pair_empty = OutputTransformationPair{ .outputName = "out", .operation = .{ .ops = &.{} } };
    const validated_empty = OutputsValidated{ .transformationPairs = &[1]OutputTransformationPair{pair_empty} };
    try testing.expectError(ToExplicitPointError.CannotDetermineExplicitPoint, getExplicitPoint(inp_empty, validated_empty, .{ .other = "out" }, 0, .{ .end = .self }, .fixed));
}

/// Looks up an explicit point coordinate for a given element reference from input data.
///
/// Only `.other` references are resolved here (`.self` returns CannotDetermineExplicitPoint).
/// The reference is resolved by summing all vectors in the target output's input row,
/// then returning a position based on pt_type:
///   - .beginning → (0, 0)
///   - .end → (sum_x, sum_y)
///   - .middle → (sum_x/2, sum_y/2)
///   - .fraction → (sum_x * (fromStart/100), sum_y * (fromStart/100))
///
/// Example:
/// ```
/// const pt = try getExplicitPoint(inp, validated, .{.other = "out2"}, 0, .{.end = .self}, .fixed);
/// // pt = (sum of out2's input vectors)
/// ```
fn getExplicitPoint(inp: inputs.Inputs, outputs: OutputsValidated, ref: ElementReference, current_idx: usize, pt_type: GeneralPoint, orientation: CoordinateOrientation) ToExplicitPointError!inputs.Point {
    _ = orientation;
    const target_idx: usize = switch (ref) {
        .self => current_idx,
        .other => |name| blk: {
            for (outputs.transformationPairs, 0..) |pair, i| {
                if (std.mem.eql(u8, pair.outputName, name)) {
                    break :blk i;
                }
            }
            return ToExplicitPointError.CannotDetermineExplicitPoint;
        },
    };

    // For .self references, we cannot determine explicit point at any index
    // because there's no accumulated path to reference
    if (ref == .self) {
        return ToExplicitPointError.CannotDetermineExplicitPoint;
    }

    // For .other, can reference any other output - we look at their raw input data

    if (target_idx >= inp.input.len) {
        return ToExplicitPointError.CannotDetermineExplicitPoint;
    }

    const row = inp.input[target_idx];
    if (row.row.len == 0) {
        return ToExplicitPointError.CannotDetermineExplicitPoint;
    }

    var start_x: f32 = 0.0;
    var start_y: f32 = 0.0;
    var end_x: f32 = 0.0;
    var end_y: f32 = 0.0;

    for (row.row) |elem| {
        switch (elem) {
            .vector => |v| {
                end_x = start_x + v.x;
                end_y = start_y + v.y;
                start_x = end_x;
                start_y = end_y;
            },
            .vectors => |vs| {
                for (vs) |v| {
                    end_x = start_x + v.x;
                    end_y = start_y + v.y;
                    start_x = end_x;
                    start_y = end_y;
                }
            },
            .point => {},
            .polygon, .matrix2d => {},
        }
    }

    return switch (pt_type) {
        .point => .{ .x = 0.0, .y = 0.0 }, // shouldn't happen, handled before
        .beginning => .{ .x = 0.0, .y = 0.0 },
        .end => .{ .x = end_x, .y = end_y },
        .middle => .{ .x = end_x / 2.0, .y = end_y / 2.0 },
        .fraction => |frac| {
            if (end_x == 0.0 and end_y == 0.0) {
                return ToExplicitPointError.CannotDetermineExplicitPoint;
            }
            // fraction: point at given percentage from the beginning (0%) to the end (100%)
            const factor = @as(f32, @floatFromInt(frac.fromStart)) / 100.0;
            const x = end_x * factor;
            const y = end_y * factor;
            return .{ .x = x, .y = y };
        },
        .self => .{ .x = 0.0, .y = 0.0 },
    };
}

/// Evaluates a referenced output to explicit ops and extracts a specific point
/// (beginning, end, middle, or fraction) from its resulting polyline.
/// If the evaluated output has no explicit points, falls back to getExplicitPoint
/// which uses raw input vector sums.
fn getTransformedExplicitPoint(
    allocator: std.mem.Allocator,
    inp: inputs.Inputs,
    outputs: OutputsValidated,
    ref: ElementReference,
    pt_type: GeneralPoint,
    orientation: CoordinateOrientation,
    coordinate_type: CoordinateType,
    plot_steps: PlotSteps,
) ToExplicitPointError!inputs.Point {
    const target_idx: usize = switch (ref) {
        .self => return ToExplicitPointError.CannotDetermineExplicitPoint,
        .other => |name| blk: {
            for (outputs.transformationPairs, 0..) |pair, i| {
                if (std.mem.eql(u8, pair.outputName, name)) {
                    break :blk i;
                }
            }
            return ToExplicitPointError.CannotDetermineExplicitPoint;
        },
    };

    // Shortcut: if target ops are already all explicit-point anchors, extract directly
    // without calling toExplicitPoint. This avoids infinite recursion when
    // toExplicitPoint would reach Phase 4 due to non-point refs in OTHER outputs.
    const target_pair = outputs.transformationPairs[target_idx];
    var all_explicit = true;
    for (target_pair.operation.ops) |op| {
        if (op == .anchor) {
            if (op.anchor.point != .point) {
                all_explicit = false;
                break;
            }
        } else {
            // Non-anchor ops need full evaluation
            all_explicit = false;
            break;
        }
    }

    var first: ?inputs.Point = null;
    var last: ?inputs.Point = null;

    if (all_explicit) {
        for (target_pair.operation.ops) |op| {
            if (op == .anchor and op.anchor.point == .point) {
                const p = op.anchor.point.point;
                if (first == null) first = p;
                last = p;
            }
        }
    } else {
        const evaluated = try toExplicitPoint(allocator, inp, outputs, orientation, plot_steps, target_idx, coordinate_type);
        const eval_ops = evaluated.transformationPairs[target_idx].operation.ops;
        for (eval_ops) |op| {
            if (op == .anchor and op.anchor.point == .point) {
                const p = op.anchor.point.point;
                if (first == null) first = p;
                last = p;
            }
        }
    }

    // If the evaluated output has no explicit points yet, fall back to raw input data
    if (first == null) {
        return getExplicitPoint(inp, outputs, ref, target_idx, pt_type, orientation);
    }

    // Compute input vector sum for the target output
    var sum_x: f32 = 0.0;
    var sum_y: f32 = 0.0;
    if (target_idx < inp.input.len) {
        for (inp.input[target_idx].row) |elem| {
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
                .point => {},
                .polygon, .matrix2d => {},
            }
        }
    }

    const b = first.?;
    // If only one explicit point was found, add the input sum to get the actual end
    var e = last orelse b;
    if (first != null and last != null and first.?.x == last.?.x and first.?.y == last.?.y) {
        e = inputs.Point{ .x = b.x + sum_x, .y = b.y + sum_y };
    }

    return switch (pt_type) {
        .point => .{ .x = 0.0, .y = 0.0 },
        .beginning => b,
        .end => e,
        .middle => .{ .x = (b.x + e.x) / 2.0, .y = (b.y + e.y) / 2.0 },
        .fraction => |frac| {
            const dx = e.x - b.x;
            const dy = e.y - b.y;
            const factor = @as(f32, @floatFromInt(frac.fromStart)) / 100.0;
            return .{ .x = b.x + dx * factor, .y = b.y + dy * factor };
        },
        .self => b,
    };
}

test "toExplicitPoint" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const p1 = inputs.Point{ .x = 1.0, .y = 2 };
    const gpa1 = GeneralPoint{ .point = p1 };
    const ap1 = AnchorPartial{ .point = gpa1 };
    const of1 = OneArgFunctionPartial{ .anchor = ap1 };
    const c1 = Compose{ .ops = &[1]OneArgFunctionPartial{of1} };

    const tp1 = OutputTransformationPair{
        .outputName = "out",
        .operation = c1,
    };
    const outputValidated1 = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp1},
    };
    const v1 = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row1 = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v1} };
    const input1 = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row1} };

    const res1 = try toExplicitPoint(a, input1, outputValidated1, .fixed, .last, 0, .xy);
    try testing.expectEqualDeep(res1, outputValidated1);

    const p2 = ElementFraction{ .fromStart = 30, .element = .self };
    const gpa2 = GeneralPoint{ .fraction = p2 };
    const ap2 = AnchorPartial{ .point = gpa2 };
    const of2 = OneArgFunctionPartial{ .anchor = ap2 };
    const c2 = Compose{ .ops = &[1]OneArgFunctionPartial{of2} };

    const tp2 = OutputTransformationPair{
        .outputName = "out",
        .operation = c2,
    };
    const outputValidated2 = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp2},
    };
    const v2 = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row2 = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v2} };
    const input2 = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row2} };

    const res2 = toExplicitPoint(a, input2, outputValidated2, .fixed, .last, 0, .xy);
    try testing.expectError(ToExplicitPointError.CannotDetermineExplicitPoint, res2);

    const f3a = ElementFraction{ .fromStart = 50, .element = ElementReference{ .other = "out2" } };
    const gpa3a = GeneralPoint{ .fraction = f3a };
    const ap3a = AnchorPartial{ .point = gpa3a };
    const of3a = OneArgFunctionPartial{ .anchor = ap3a };
    const c3a = Compose{ .ops = &[1]OneArgFunctionPartial{of3a} };
    const tp3a = OutputTransformationPair{
        .outputName = "out1",
        .operation = c3a,
    };

    const pt3b = inputs.Point{ .x = 1.0, .y = 1.0 };
    const gpa3b = GeneralPoint{ .point = pt3b };
    const ap3b = AnchorPartial{ .point = gpa3b };
    const of3b = OneArgFunctionPartial{ .anchor = ap3b };
    const c3b = Compose{ .ops = &[1]OneArgFunctionPartial{of3b} };
    const tp3b = OutputTransformationPair{
        .outputName = "out2",
        .operation = c3b,
    };

    const outputValidated3 = OutputsValidated{
        .transformationPairs = &[2]OutputTransformationPair{ tp3a, tp3b },
    };
    const v3a = inputs.InputElement{ .vector = inputs.Vector{ .x = 0.0, .y = 1.0 } };
    const v3b = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row3a = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v3a} };
    const row3b = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v3b} };
    const input3 = inputs.Inputs{ .input = &[2]inputs.InputElementRow{ row3a, row3b } };

    const pt3c = inputs.Point{ .x = 0.5, .y = 0.5 };
    const gpa3c = GeneralPoint{ .point = pt3c };
    const ap3c = AnchorPartial{ .point = gpa3c };
    const of3c = OneArgFunctionPartial{ .anchor = ap3c };
    const c3c = Compose{ .ops = &[1]OneArgFunctionPartial{of3c} };
    const tp3c = OutputTransformationPair{
        .outputName = "out1",
        .operation = c3c,
    };

    const outputValidated3post = OutputsValidated{
        .transformationPairs = &[2]OutputTransformationPair{ tp3c, tp3b },
    };
    const res3 = try toExplicitPoint(a, input3, outputValidated3, .fixed, .last, 0, .xy);
    try testing.expectEqualDeep(res3, outputValidated3post);

    const f4a = ElementFraction{ .fromStart = 50, .element = ElementReference{ .other = "out2" } };
    const gpa4a = GeneralPoint{ .fraction = f4a };
    const ap4a = AnchorPartial{ .point = gpa4a };
    const of4a = OneArgFunctionPartial{ .anchor = ap4a };
    const c4a = Compose{ .ops = &[1]OneArgFunctionPartial{of4a} };
    const tp4a = OutputTransformationPair{
        .outputName = "out1",
        .operation = c4a,
    };
    const p4 = ElementFraction{ .fromStart = 0, .element = .self };
    const gpa4b = GeneralPoint{ .fraction = p4 };
    const ap4b = AnchorPartial{ .point = gpa4b };
    const of4b = OneArgFunctionPartial{ .anchor = ap4b };
    const c4b = Compose{ .ops = &[1]OneArgFunctionPartial{of4b} };
    const tp4b = OutputTransformationPair{
        .outputName = "out2",
        .operation = c4b,
    };
    const outputValidated4 = OutputsValidated{
        .transformationPairs = &[2]OutputTransformationPair{ tp4a, tp4b },
    };
    const v4a = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row4a = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v4a} };
    const v4b = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row4b = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v4b} };
    const input4 = inputs.Inputs{ .input = &[2]inputs.InputElementRow{ row4a, row4b } };

    const res4 = toExplicitPoint(a, input4, outputValidated4, .fixed, .last, 0, .xy);
    try testing.expectError(ToExplicitPointError.CannotDetermineExplicitPoint, res4);

    const f5a = ElementFraction{ .fromStart = -50, .element = ElementReference{ .other = "out2" } };
    const gpa5a = GeneralPoint{ .fraction = f5a };
    const ap5a = AnchorPartial{ .point = gpa5a };
    const of5a = OneArgFunctionPartial{ .anchor = ap5a };
    const c5a = Compose{ .ops = &[1]OneArgFunctionPartial{of5a} };
    const tp5a = OutputTransformationPair{
        .outputName = "out1",
        .operation = c5a,
    };

    const pt5b = inputs.Point{ .x = 1.0, .y = 1.0 };
    const gpa5b = GeneralPoint{ .point = pt5b };
    const ap5b = AnchorPartial{ .point = gpa5b };
    const of5b = OneArgFunctionPartial{ .anchor = ap5b };
    const c5b = Compose{ .ops = &[1]OneArgFunctionPartial{of5b} };
    const tp5b = OutputTransformationPair{
        .outputName = "out2",
        .operation = c5b,
    };

    const outputValidated5 = OutputsValidated{
        .transformationPairs = &[2]OutputTransformationPair{ tp5a, tp5b },
    };
    const v5a = inputs.InputElement{ .vector = inputs.Vector{ .x = 0.0, .y = 1.0 } };
    const v5b = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row5a = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v5a} };
    const row5b = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v5b} };
    const input5 = inputs.Inputs{ .input = &[2]inputs.InputElementRow{ row5a, row5b } };

    const pt5c = inputs.Point{ .x = -0.5, .y = -0.5 };
    const gpa5c = GeneralPoint{ .point = pt5c };
    const ap5c = AnchorPartial{ .point = gpa5c };
    const of5c = OneArgFunctionPartial{ .anchor = ap5c };
    const c5c = Compose{ .ops = &[1]OneArgFunctionPartial{of5c} };
    const tp5c = OutputTransformationPair{
        .outputName = "out1",
        .operation = c5c,
    };

    const outputValidated5post = OutputsValidated{
        .transformationPairs = &[2]OutputTransformationPair{ tp5c, tp5b },
    };
    const res5 = try toExplicitPoint(a, input5, outputValidated5, .fixed, .last, 0, .xy);
    try testing.expectEqualDeep(res5, outputValidated5post);

    const f6a = ElementFraction{ .fromStart = 30, .element = ElementReference{ .other = "out1" } };
    const gpa6a = GeneralPoint{ .fraction = f6a };
    const ap6a = AnchorPartial{ .point = gpa6a };
    const of6a = OneArgFunctionPartial{ .anchor = ap6a };
    const c6a = Compose{ .ops = &[1]OneArgFunctionPartial{of6a} };
    const tp6a = OutputTransformationPair{
        .outputName = "out2",
        .operation = c6a,
    };

    const pt6b = inputs.Point{ .x = 1.0, .y = 1.0 };
    const gpa6b = GeneralPoint{ .point = pt6b };
    const ap6b = AnchorPartial{ .point = gpa6b };
    const of6b = OneArgFunctionPartial{ .anchor = ap6b };
    const c6b = Compose{ .ops = &[1]OneArgFunctionPartial{of6b} };
    const tp6b = OutputTransformationPair{
        .outputName = "out1",
        .operation = c6b,
    };

    const outputValidated6 = OutputsValidated{
        .transformationPairs = &[2]OutputTransformationPair{ tp6b, tp6a },
    };
    const v6a = inputs.InputElement{ .vector = inputs.Vector{ .x = 0.0, .y = 1.0 } };
    const v6b = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 0.0 } };
    const v6c = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row6a = inputs.InputElementRow{ .row = &[2]inputs.InputElement{ v6a, v6b } };
    const row6b = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v6c} };
    const input6 = inputs.Inputs{ .input = &[2]inputs.InputElementRow{ row6a, row6b } };

    const pt6c = inputs.Point{ .x = 0.3, .y = 0.3 };
    const gpa6c = GeneralPoint{ .point = pt6c };
    const ap6c = AnchorPartial{ .point = gpa6c };
    const of6c = OneArgFunctionPartial{ .anchor = ap6c };
    const c6c = Compose{ .ops = &[1]OneArgFunctionPartial{of6c} };
    const tp6c = OutputTransformationPair{
        .outputName = "out2",
        .operation = c6c,
    };

    const outputValidated6post = OutputsValidated{
        .transformationPairs = &[2]OutputTransformationPair{ tp6b, tp6c },
    };
    const res6 = try toExplicitPoint(a, input6, outputValidated6, .fixed, .last, 0, .xy);
    try testing.expectEqualDeep(res6, outputValidated6post);
}

test "toExplicitPoint coord mode - one anchor" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // (a {(1,1)}) with input [[1,1]]
    // One anchor in global frame: begin=(1,1), end=(1,1)+(1,1)=(2,2)
    const tp1a = OutputTransformationPair{
        .outputName = "out",
        .operation = .{
            .ops = &[1]OneArgFunctionPartial{
                .{ .anchor = .{ .point = .{ .point = .{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp1a},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .coord, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    // begin = (1,1)
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 1.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 1.0);

    // end = (2,2) - input (1,1) added in global frame
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 2.0, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 2.0, 0.01);
}

test "toExplicitPoint coord mode - compose with two anchors" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // (a {(2,2)} & a {(1,1)}) with input [[1,1]]
    // In Compose.ops, they appear in source order: first (2,2), then (1,1)
    // & applies anchors in reverse: first (1,1), then (2,2)
    // Step 0: anchor (1,1) in global frame, input (1,1) -> segment (1,1)->(2,2)
    // Step 1: new frame with origin (1,1), x_axis along (1,1)->(2,2)
    //         anchor (2,2) in local frame -> global (1, 3.828)
    //         input (1,1) in local frame -> global (0, 1.414), end = (1, 5.242)
    // Only last step plotted: (1, 3.828) -> (1, 5.242)
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 2.0, .y = 2.0 } } } },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .coord, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    // Only last step plotted: begin=(1,3.828), end=(1,5.242)
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 1.0, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 3.828, 0.01);

    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 1.0, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 5.242, 0.01);
}

test "toExplicitPoint coord mode - compose with three anchors" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // (a {(0,1)} & a {(2,2)} & a {(1,1)}) with input [[1,1]]
    // Only last step plotted in frame after two anchors
    // Frame after anchors (1,1) and (2,2): origin (1, 3.828), x_axis vertical (0,1)
    // Last anchor (0,1) local -> global (0, 3.828)
    // Input (1,1) local -> global (-1, 1), end = (-1, 4.828)
    // Polyline: (0, 3.828) -> (-1, 4.828)
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[3]OneArgFunctionPartial{
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 0.0, .y = 1.0 } } } },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 2.0, .y = 2.0 } } } },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .coord, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    // Only last step: begin=(1.4472, 2.9340), end=(1.0, 1.5924)
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 1.4472138, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 2.9340003, 0.01);

    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 1.0000002, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 1.5923595, 0.01);
}

test "toExplicitPoint coord mode - compose with three anchors input [-1,0]" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // (a {(0,1)} & a {(2,2)} & a {(1,1)}) with input [[-1,0]]
    // Only last step plotted
    // Frame after anchors (1,1) and (2,2): origin (1, 3.828), x_axis (-0.8944, -0.4472)
    // Last anchor (0,1) local -> global (1.4472, 2.9340)
    // Input (-1,0) local -> global (0.8944, 0.4472), end = (2.3416, 3.3812)
    // Polyline: (1.4472, 2.9340) -> (2.3416, 3.3812)
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[3]OneArgFunctionPartial{
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 0.0, .y = 1.0 } } } },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 2.0, .y = 2.0 } } } },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = -1.0, .y = 0.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .coord, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    // Only last step: begin=(1.4472, 2.9340), end=(2.3416, 3.3812)
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 1.4472138, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 2.9340003, 0.01);

    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 2.3416405, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 3.3811657, 0.01);
}

test "toExplicitPoint fixed mode - compose with two anchors" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // (a {(2,2)} & a {(1,1)}) with input [[1,1]]
    // & applies in reverse: first (1,1), then (2,2)
    // (a) first we have vector [1,1] anchored at (1,1), which means we have vector starting at (1,1) and ending at (2,2)
    // (b) then second anchor acts, and moves beginning to (2,2) meaning we have vector starting at (2,2) and ending at (3,3)
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 2.0, .y = 2.0 } } } },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 4);

    // (a {(2,2)} & a {(1,1)}) with input [[1,1]]
    // i=0: begin (1,1), end (2,2)
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 1.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 1.0);

    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 2.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 2.0);

    // i=1: begin (2,2), end (3,3)
    try testing.expectEqual(res.transformationPairs[0].operation.ops[2].anchor.point.point.x, 2.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[2].anchor.point.point.y, 2.0);

    try testing.expectEqual(res.transformationPairs[0].operation.ops[3].anchor.point.point.x, 3.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[3].anchor.point.point.y, 3.0);
}

test "toExplicitPoint hook comma draws identity together with rotated element" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // (, (rotate [90 a (0% self)])) out with input [[1,1]]
    // = the element plotted together with its rotation by 90°.
    const rot_point = GeneralPoint{ .fraction = .{ .fromStart = 0, .element = .self } };
    const rot_arg = RotateArg{ .phi = 90.0, .point = rot_point };
    const rot_elements = try a.dupe(RotateArg, &[1]RotateArg{rot_arg});
    const rotate_op = OneArgFunctionPartial{ .rotate = RotatePartial{ .elements = rot_elements } };
    const hook = Hook{ .combinator = .with, .right = CompositeInside{ .stop = rotate_op } };
    const composite = Composite{ .hook = &hook };

    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{ .ops = &.{} },
        .composite = composite,
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 4);

    // Hook keeps every tine even with plot_steps == .last:
    // the unchanged base (0,0)->(1,1), then the rotated polyline (0,0)->(-1,1).
    const expected = [_][2]f32{ .{ 0.0, 0.0 }, .{ 1.0, 1.0 }, .{ 0.0, 0.0 }, .{ -1.0, 1.0 } };
    for (res.transformationPairs[0].operation.ops, 0..) |op, i| {
        try testing.expectApproxEqAbs(expected[i][0], op.anchor.point.point.x, 0.001);
        try testing.expectApproxEqAbs(expected[i][1], op.anchor.point.point.y, 0.001);
    }
}

test "toExplicitPoint train draws both tine results" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // (anchor {(2,0)} on none) out with input [[1,1]]
    // = (anchor at (2,0)) together with (the element unchanged).
    const anchor_op = OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 2.0, .y = 0.0 } } } };
    const none_op = OneArgFunctionPartial{ .none = {} };
    const train = Train{
        .left = CompositeInside{ .stop = anchor_op },
        .middle = .with,
        .right = CompositeInside{ .stop = none_op },
    };
    const composite = Composite{ .train = &train };

    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{ .ops = &.{} },
        .composite = composite,
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 4);

    // Left tine anchors at (2,0): (2,0)->(3,1). Right tine is identity: (0,0)->(1,1).
    const expected = [_][2]f32{ .{ 2.0, 0.0 }, .{ 3.0, 1.0 }, .{ 0.0, 0.0 }, .{ 1.0, 1.0 } };
    for (res.transformationPairs[0].operation.ops, 0..) |op, i| {
        try testing.expectApproxEqAbs(expected[i][0], op.anchor.point.point.x, 0.001);
        try testing.expectApproxEqAbs(expected[i][1], op.anchor.point.point.y, 0.001);
    }
}

test "toExplicitPoint train comma middle draws rotate with scale" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // (rotate [90 a (0% self)] , scale [[2,3]]) out with input [[1,1]]:
    // left tine: rotate 90 around element's beginning -> (0,0)->(-1,1)
    // right tine: scale by (2,3) in fixed mode -> (0,0)->(2,3)
    const rot_point = GeneralPoint{ .fraction = .{ .fromStart = 0, .element = .self } };
    const rot_arg = RotateArg{ .phi = 90.0, .point = rot_point };
    const rot_elements = try a.dupe(RotateArg, &[1]RotateArg{rot_arg});
    const rotate_op = OneArgFunctionPartial{ .rotate = RotatePartial{ .elements = rot_elements } };
    const scale_arg = ScaleArg{ .translation = inputs.Vector{ .x = 2.0, .y = 3.0 } };
    const scale_elements = try a.dupe(ScaleArg, &[1]ScaleArg{scale_arg});
    const scale_op = OneArgFunctionPartial{ .scale = ScalePartial{ .elements = scale_elements } };
    const train = Train{
        .left = CompositeInside{ .stop = rotate_op },
        .middle = .with,
        .right = CompositeInside{ .stop = scale_op },
    };
    const composite = Composite{ .train = &train };

    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{ .ops = &.{} },
        .composite = composite,
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 4);

    const expected = [_][2]f32{ .{ 0.0, 0.0 }, .{ -1.0, 1.0 }, .{ 0.0, 0.0 }, .{ 2.0, 3.0 } };
    for (res.transformationPairs[0].operation.ops, 0..) |op, i| {
        try testing.expectApproxEqAbs(expected[i][0], op.anchor.point.point.x, 0.001);
        try testing.expectApproxEqAbs(expected[i][1], op.anchor.point.point.y, 0.001);
    }
}

test "toExplicitPoint train supports a hook as a tine" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // (rotate [90 a (0% self)] with (, (anchor {(2,0)}))) out with input [[1,1]]:
    // left tine: rotate 90 -> (0,0)->(-1,1)
    // right tine: hook (, (anchor {(2,0)})) -> identity (0,0)->(1,1) then (2,0)->(3,1)
    const rot_point = GeneralPoint{ .fraction = .{ .fromStart = 0, .element = .self } };
    const rot_arg = RotateArg{ .phi = 90.0, .point = rot_point };
    const rot_elements = try a.dupe(RotateArg, &[1]RotateArg{rot_arg});
    const rotate_op = OneArgFunctionPartial{ .rotate = RotatePartial{ .elements = rot_elements } };
    const anchor_op = OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 2.0, .y = 0.0 } } } };
    const hook = Hook{ .combinator = .with, .right = CompositeInside{ .stop = anchor_op } };
    const train = Train{
        .left = CompositeInside{ .stop = rotate_op },
        .middle = .with,
        .right = CompositeInside{ .inside = &Composite{ .hook = &hook } },
    };
    const composite = Composite{ .train = &train };

    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{ .ops = &.{} },
        .composite = composite,
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 6);

    const expected = [_][2]f32{ .{ 0.0, 0.0 }, .{ -1.0, 1.0 }, .{ 0.0, 0.0 }, .{ 1.0, 1.0 }, .{ 2.0, 0.0 }, .{ 3.0, 1.0 } };
    for (res.transformationPairs[0].operation.ops, 0..) |op, i| {
        try testing.expectApproxEqAbs(expected[i][0], op.anchor.point.point.x, 0.001);
        try testing.expectApproxEqAbs(expected[i][1], op.anchor.point.point.y, 0.001);
    }
}

test "toExplicitPoint train nested inside a train" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // ((anchor {(2,0)} with anchor {(0,0)}) with (anchor {(1,0)} with anchor {(0,0)})) out with [[1,1]]
    // left tine (inner train): (2,0)->(3,1) together with identity (0,0)->(1,1)
    // right tine (inner train): (1,0)->(2,1) together with identity (0,0)->(1,1)
    const mk_anchor = struct {
        fn make(x: f32) CompositeInside {
            const op = OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = x, .y = 0.0 } } } };
            return CompositeInside{ .stop = op };
        }
    };
    const left = try a.create(Train);
    left.* = Train{ .left = mk_anchor.make(2.0), .middle = .with, .right = mk_anchor.make(0.0) };
    const right = try a.create(Train);
    right.* = Train{ .left = mk_anchor.make(1.0), .middle = .with, .right = mk_anchor.make(0.0) };
    const left_composite = try a.create(Composite);
    left_composite.* = Composite{ .train = left };
    const right_composite = try a.create(Composite);
    right_composite.* = Composite{ .train = right };
    const outer = try a.create(Train);
    outer.* = Train{ .left = CompositeInside{ .inside = left_composite }, .middle = .with, .right = CompositeInside{ .inside = right_composite } };
    const composite = Composite{ .train = outer };

    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{ .ops = &.{} },
        .composite = composite,
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 8);

    const expected = [_][2]f32{
        .{ 2.0, 0.0 }, .{ 3.0, 1.0 }, .{ 0.0, 0.0 }, .{ 1.0, 1.0 },
        .{ 1.0, 0.0 }, .{ 2.0, 1.0 }, .{ 0.0, 0.0 }, .{ 1.0, 1.0 },
    };
    for (res.transformationPairs[0].operation.ops, 0..) |op, i| {
        try testing.expectApproxEqAbs(expected[i][0], op.anchor.point.point.x, 0.001);
        try testing.expectApproxEqAbs(expected[i][1], op.anchor.point.point.y, 0.001);
    }
}

test "toExplicitPoint fixed mode - compose with three anchors" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // (a {(0,1)} & a {(2,2)} & a {(1,1)}) with input [[1,1]]
    // (a) first we have vector [1,1] anchored at (1,1), which means we have vector starting at (1,1) and ending at (2,2)
    // (b) then second anchor acts, and moves the beginning to (2,2) meaning we have vector starting at (2,2) and ending at (3,3)
    // (c) then the third anchor acts, and moves the beginning to (0,1)) meaning we have vector starting at (0,1) and ending at (1,2)
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = .{
            .ops = &[3]OneArgFunctionPartial{
                .{ .anchor = .{ .point = .{ .point = .{ .x = 0.0, .y = 1.0 } } } },
                .{ .anchor = .{ .point = .{ .point = .{ .x = 2.0, .y = 2.0 } } } },
                .{ .anchor = .{ .point = .{ .point = .{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 6);

    // Forward order: anchors = [(0,1), (2,2), (1,1)], input = (1,1)
    // i=0: begin (1,1), end (2,2)
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 1.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 1.0);

    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 2.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 2.0);

    // i=1: begin (2,2), end (3,3)
    try testing.expectEqual(res.transformationPairs[0].operation.ops[2].anchor.point.point.x, 2.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[2].anchor.point.point.y, 2.0);

    try testing.expectEqual(res.transformationPairs[0].operation.ops[3].anchor.point.point.x, 3.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[3].anchor.point.point.y, 3.0);

    // i=2: begin (0,1), end (1,2)
    try testing.expectEqual(res.transformationPairs[0].operation.ops[4].anchor.point.point.x, 0.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[4].anchor.point.point.y, 1.0);

    try testing.expectEqual(res.transformationPairs[0].operation.ops[5].anchor.point.point.x, 1.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[5].anchor.point.point.y, 2.0);
}

test "toExplicitPoint origin mode - compose with two anchors" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // (a {(2,2)} & a {(1,1)}) with input [[1,1]]
    // (a) after applying of a {(1,1)} on [[1,1]] we have vector with begiining at (1,1) and ending at (2,2)
    // (b) origin is moved to (1,1) in global frame, the same x-axis (now y=1 in global frame) as well as y-axis (now x=1 in global frame), and all constitute a new local frame
    // (c) a {(2,2)} acts in a new local frame. And it moves vector beginning to (2,2) in local frame, which is (3,3) in global frame. The ending of the vector is now at (4,4) in the global frame
    // We output 4 ops: first anchor (begin, end), second anchor (begin, end)
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 2.0, .y = 2.0 } } } },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .origin, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 4);

    // (a {(2,2)} & a {(1,1)}) with input [[1,1]]
    // input = (1, 1)
    // First anchor (1,1): begin (1,1), end (2,2)
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 1.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 1.0);

    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 2.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 2.0);

    // Second anchor (2,2): begin (3,3), end (4,4)
    try testing.expectEqual(res.transformationPairs[0].operation.ops[2].anchor.point.point.x, 3.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[2].anchor.point.point.y, 3.0);

    try testing.expectEqual(res.transformationPairs[0].operation.ops[3].anchor.point.point.x, 4.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[3].anchor.point.point.y, 4.0);
}

test "toExplicitPoint origin mode - compose with three anchors" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // (a {(0,1)} & a {(2,2)} & a {(1,1)}) with input [[1,1]]
    // (a) after applying of a {(1,1)} on [[1,1]] we have vector with begiining at (1,1) and ending at (2,2)
    // (b) origin is moved to (1,1) in global frame, the same x-axis (now y=1 in global frame) as well as y-axis (now x=1 in global frame), and all constitute a new local frame
    // (c) a {(2,2)} acts in a new local frame. And it moves vector beginning to (2,2) in local frame, which is (3,3) in global frame. The ending of the vector is now at (4,4) in the global frame
    // (d) origin is moved to the beginning of the vector, that is (3,3) in global frame, the same x-axis (now y=3 in global frame) as well as y-axis (now x=3 in global frame), and all constitute a new local frame
    // (e) a {(0,1)} acts in a new local frame. And it moves vector beginning to (0,1) in local frame, which is (2,3) in global frame. The ending of the vector is now at (3,4) in the global frame
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = .{
            .ops = &[3]OneArgFunctionPartial{
                .{ .anchor = .{ .point = .{ .point = .{ .x = 0.0, .y = 1.0 } } } },
                .{ .anchor = .{ .point = .{ .point = .{ .x = 2.0, .y = 2.0 } } } },
                .{ .anchor = .{ .point = .{ .point = .{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .origin, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 6);

    // i=0: begin = (1,1), end = (2,2)
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 1.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 1.0);

    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 2.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 2.0);

    // i=1: begin = (3,3), end = (4,4)
    try testing.expectEqual(res.transformationPairs[0].operation.ops[2].anchor.point.point.x, 3.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[2].anchor.point.point.y, 3.0);

    try testing.expectEqual(res.transformationPairs[0].operation.ops[3].anchor.point.point.x, 4.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[3].anchor.point.point.y, 4.0);

    // i=2: begin = (3,4), end = (4,5)
    try testing.expectEqual(res.transformationPairs[0].operation.ops[4].anchor.point.point.x, 3.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[4].anchor.point.point.y, 4.0);

    try testing.expectEqual(res.transformationPairs[0].operation.ops[5].anchor.point.point.x, 4.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[5].anchor.point.point.y, 5.0);
}

test "toExplicitPoint origin mode - compose with three anchors input [-1,0]" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // (a {(0,1)} & a {(2,2)} & a {(1,1)}) with input [[-1,0]]
    // (a) after applying of a {(1,1)} on [[-1,0]] we have vector with begining at (1,1) and ending at (0,1)
    // (b) origin is moved to (1,1) in global frame, the same x-axis (now y=1 in global frame) as well as y-axis (now x=1 in global frame), and all constitute a new local frame
    // (c) a {(2,2)} acts in a new local frame. And it moves vector beginning to (2,2) in local frame, which is (3,3) in global frame. The ending of the vector is now at (2,3) in the global frame
    // (d) origin is moved to the beginning of the vector, that is (3,3) in global frame, the same x-axis (now y=3 in global frame) as well as y-axis (now x=3 in global frame), and all constitute a new local frame
    // (e) a {(0,1)} acts in a new local frame constituted in (d). And it moves vector beginning to (0,1) in the current local frame, which is (3,4) in global frame. The ending of the vector is now at (2,4) in the global frame
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = .{
            .ops = &[3]OneArgFunctionPartial{
                .{ .anchor = .{ .point = .{ .point = .{ .x = 0.0, .y = 1.0 } } } },
                .{ .anchor = .{ .point = .{ .point = .{ .x = 2.0, .y = 2.0 } } } },
                .{ .anchor = .{ .point = .{ .point = .{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = -1.0, .y = 0.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .origin, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 6);

    // (a {(0,1)} & a {(2,2)} & a {(1,1)}) with input [[-1,0]]
    // First anchor (1,1): begin (1,1), end (0,1)
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 1.0, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 1.0, 0.01);

    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 0.0, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 1.0, 0.01);

    // Second anchor (2,2): begin (3,3), end (2,3)
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[2].anchor.point.point.x, 3.0, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[2].anchor.point.point.y, 3.0, 0.01);

    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[3].anchor.point.point.x, 2.0, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[3].anchor.point.point.y, 3.0, 0.01);

    // Third anchor (0,1): begin (3,4), end (2,4)
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[4].anchor.point.point.x, 3.0, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[4].anchor.point.point.y, 4.0, 0.01);

    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[5].anchor.point.point.x, 2.0, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[5].anchor.point.point.y, 4.0, 0.01);
}

test "toExplicitPoint fixed mode - compose with two anchors multi-segment input" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // (a {(2,2)} & a {(1,1)}) with input [[1,1],[1,-1]]
    // Fixed mode sums all vectors: (1+1, 1+(-1)) = (2, 0)
    // Anchors reversed: [(1,1), (2,2)]
    // i=0: begin=(1,1), end=(1+2,1+0)=(3,1)
    // i=1: begin=(2,2), end=(2+2,2+0)=(4,2)
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 2.0, .y = 2.0 } } } },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v1 = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const v2 = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = -1.0 } };
    const row = inputs.InputElementRow{ .row = &[2]inputs.InputElement{ v1, v2 } };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 4);

    // i=0: begin=(1,1), end=(3,1)
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 1.0, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 1.0, 0.01);

    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 3.0, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 1.0, 0.01);

    // i=1: begin=(2,2), end=(4,2)
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[2].anchor.point.point.x, 2.0, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[2].anchor.point.point.y, 2.0, 0.01);

    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[3].anchor.point.point.x, 4.0, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[3].anchor.point.point.y, 2.0, 0.01);
}

test "toExplicitPoint origin mode - compose with two anchors multi-segment input" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // (a {(2,2)} & a {(1,1)}) with input [[1,1],[1,-1]]
    // Origin mode sums all vectors: (1+1, 1+(-1)) = (2, 0)
    // Anchors reversed: [(1,1), (2,2)]
    // i=0: p=(1,1), origin=(0,0), begin=(1,1), end=(3,1), origin becomes (1,1)
    // i=1: p=(2,2), origin=(1,1), begin=(3,3), end=(5,3)
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 2.0, .y = 2.0 } } } },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v1 = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const v2 = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = -1.0 } };
    const row = inputs.InputElementRow{ .row = &[2]inputs.InputElement{ v1, v2 } };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .origin, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 4);

    // i=0: begin=(1,1), end=(3,1)
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 1.0, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 1.0, 0.01);

    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 3.0, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 1.0, 0.01);

    // i=1: begin=(3,3), end=(5,3)
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[2].anchor.point.point.x, 3.0, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[2].anchor.point.point.y, 3.0, 0.01);

    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[3].anchor.point.point.x, 5.0, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[3].anchor.point.point.y, 3.0, 0.01);
}

test "toExplicitPoint coord mode - compose with three anchors multi-segment input" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // (a {(0,1)} & a {(2,2)} & a {(1,1)}) with input [[1,1],[1,-1]]
    // Frame after anchors (1,1) and (2,2): origin=(1.0,3.8284), x_axis=(-0.8944,-0.4472), perp=(0.4472,-0.8944)
    // Last anchor (0,1) local -> global (1.4472, 2.9340)
    // Apply [1,1] in frame: end1 = (1.0000, 1.5924)
    // Apply [1,-1] from end1: end2 = (-0.3416, 2.0396)
    // Polyline: (1.4472, 2.9340) -> (1.0000, 1.5924) -> (-0.3416, 2.0396)
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = .{
            .ops = &[3]OneArgFunctionPartial{
                .{ .anchor = .{ .point = .{ .point = .{ .x = 0.0, .y = 1.0 } } } },
                .{ .anchor = .{ .point = .{ .point = .{ .x = 2.0, .y = 2.0 } } } },
                .{ .anchor = .{ .point = .{ .point = .{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v1 = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const v2 = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = -1.0 } };
    const row = inputs.InputElementRow{ .row = &[2]inputs.InputElement{ v1, v2 } };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .coord, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 3);

    // Point 0: begin at last anchor global
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 1.4472, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 2.9340, 0.01);

    // Point 1: after applying [1,1] in frame
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 1.0000, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 1.5924, 0.01);

    // Point 2: after applying [1,-1] in frame
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[2].anchor.point.point.x, -0.3416, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[2].anchor.point.point.y, 2.0396, 0.01);
}

test "toExplicitPoint coord mode all - compose with two anchors multi-segment" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // (a {(2,2)} & a {(1,1)}) with input [[1,1],[1,-1]]
    // Anchors reversed: [(1,1), (2,2)]
    // Step 0 (global frame, anchor (1,1)): (1,1) -> (2,2) -> (3,1)
    // Step 1 (rotated frame, anchor (2,2)): (2,2) -> (3,3) -> (3.5,2.5)
    // Total ops: 2 * 3 = 6
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 2.0, .y = 2.0 } } } },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v1 = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const v2 = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = -1.0 } };
    const row = inputs.InputElementRow{ .row = &[2]inputs.InputElement{ v1, v2 } };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .coord, .all, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 6);

    // Step 0: (1,1) -> (2,2) -> (3,1)
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 1.0, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 1.0, 0.01);

    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 2.0, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 2.0, 0.01);

    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[2].anchor.point.point.x, 3.0, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[2].anchor.point.point.y, 1.0, 0.01);

    // Step 1: (1, 3.828) -> (1, 5.243) -> (2.414, 5.243)
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[3].anchor.point.point.x, 1.0, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[3].anchor.point.point.y, 3.8284, 0.01);

    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[4].anchor.point.point.x, 1.0, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[4].anchor.point.point.y, 5.2426, 0.01);

    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[5].anchor.point.point.x, 2.4142, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[5].anchor.point.point.y, 5.2426, 0.01);
}

test "toExplicitPoint coord mode all - compose with three anchors multi-segment" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // (a {(0,1)} & a {(2,2)} & a {(1,1)}) with input [[1,1]]
    // Anchors reversed: [(1,1), (2,2), (0,1)]
    // Step 0 (global frame, anchor (1,1)): (1,1) -> (2,2)
    // Step 1 (frame after (1,1)->(2,2), anchor (2,2)): frame origin=(1,1), x_axis=(0.707,0.707)
    //   anchor (2,2) local -> global: line intersection at (2,2)
    //   input [1,1] in frame -> (2.707, 3.707)
    //   Polyline: (2,2) -> (2.707, 3.707)
    // Step 2 (frame after (2,2)->(0,1), anchor (0,1)): frame origin=(2,2), x_axis=(-0.894,-0.447)
    //   anchor (0,1) local -> global: (1.447, 2.934)
    //   input [1,1] in frame -> (1.0, 1.592)
    //   Polyline: (1.447, 2.934) -> (1.0, 1.592)
    // Total ops: 3 * 2 = 6
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = .{
            .ops = &[3]OneArgFunctionPartial{
                .{ .anchor = .{ .point = .{ .point = .{ .x = 0.0, .y = 1.0 } } } },
                .{ .anchor = .{ .point = .{ .point = .{ .x = 2.0, .y = 2.0 } } } },
                .{ .anchor = .{ .point = .{ .point = .{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .coord, .all, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 6);

    // Step 0: (1,1) -> (2,2)
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 1.0, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 1.0, 0.01);

    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 2.0, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 2.0, 0.01);

    // Step 1: (1, 3.828) -> (1, 5.243)
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[2].anchor.point.point.x, 1.0, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[2].anchor.point.point.y, 3.8284, 0.01);

    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[3].anchor.point.point.x, 1.0, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[3].anchor.point.point.y, 5.2426, 0.01);

    // Step 2: (1.447, 2.934) -> (1.0, 1.592)
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[4].anchor.point.point.x, 1.4472, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[4].anchor.point.point.y, 2.9340, 0.01);

    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[5].anchor.point.point.x, 1.0, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[5].anchor.point.point.y, 1.5924, 0.01);
}

test "toExplicitPoint - compose with anchor and rotation" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // (rotate [45 a (0% self)] & a {(1,1)}) with input [[1,1]]
    // & applies in reverse: first anchor (1,1), then rotate
    // (a) first we have vector [1,1] anchored at (1,1), which means we have vector starting at (1,1) and ending at (2,2)
    // (b) then rotation acts, and as we rotate around the beginning of itself, ie (1,1), we have the resultant vector starting at (1,1) and ending at (1,1+sqrt(2))
    const f1 = ElementFraction{ .fromStart = 0, .element = .self };
    const p1 = GeneralPoint{ .fraction = f1 };
    const r1arg = RotateArg{ .phi = 45.0, .point = p1 };
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .rotate = RotatePartial{ .elements = try a.dupe(RotateArg, &[1]RotateArg{r1arg}) } },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    // Final polyline after rotation: begin (1,1), end (1,1+sqrt(2))
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 1.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 1.0);

    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 1.0);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 2.414, 0.01);
}

test "toExplicitPoint - compose with anchor and rotation multi-segment" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // (rotate 45 (beg self)) & (anchor {(1,1)}) with input [[1,1],[1,-1]]
    // & applies in reverse: first anchor (1,1), then rotate
    // Input sum: (2,0)
    // (a) anchor at (1,1): segment from (1,1) to (3,1)
    // (b) rotate around beginning of self (= (1,1)) by 45°: segment from (1,1) to (2.414, 2.414)
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .rotate = RotatePartial{ .elements = try a.dupe(RotateArg, &[1]RotateArg{.{ .phi = 45.0, .point = GeneralPoint{ .beginning = .self } }}) } },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v1 = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const v2 = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = -1.0 } };
    const row = inputs.InputElementRow{ .row = &[2]inputs.InputElement{ v1, v2 } };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 3);

    // Final polyline after rotation: each anchor point rotated around (1,1) by 45°
    // (1,1) -> (1, 2.414) -> (2.414, 2.414)
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 1.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 1.0);

    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 1.0, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 2.414, 0.01);

    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[2].anchor.point.point.x, 2.414, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[2].anchor.point.point.y, 2.414, 0.01);
}

test "toExplicitPoint - compose with anchor and rotation 360 multi-segment" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // (rotate 360 (beg self)) & (anchor {(1,1)}) with input [[1,1],[1,-1]]
    // Rotate 360° is identity: both polylines should be identical
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .rotate = RotatePartial{ .elements = try a.dupe(RotateArg, &[1]RotateArg{.{ .phi = 360.0, .point = GeneralPoint{ .beginning = .self } }}) } },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v1 = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const v2 = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = -1.0 } };
    const row = inputs.InputElementRow{ .row = &[2]inputs.InputElement{ v1, v2 } };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 3);

    // Final polyline after rotation: 360° is identity, same as anchor
    // (1,1) -> (2,2) -> (3,1)
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 1.0, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 1.0, 0.01);

    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 2.0, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 2.0, 0.01);

    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[2].anchor.point.point.x, 3.0, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[2].anchor.point.point.y, 1.0, 0.01);
}

test "toExplicitPoint - compose with anchor and rotation around end self" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // ((rotate [45 around (end self)]) & (anchor {(1,1)})) with input [[1,1]]
    // & applies in reverse: first anchor (1,1), then rotate around end of self
    // (a) anchor at (1,1) with vector [1,1]: polyline from (1,1) to (2,2)
    // (b) rotate around end of itself, i.e. (2,2), by 45°:
    //     remaining non-rotation point (1,1) rotated around (2,2)
    //     → rotate (1,1) around (2,2) by 45°: (2, 2-√2)
    //     polyline preserves original order: (2, 2-√2) -> (2,2)
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .rotate = RotatePartial{ .elements = try a.dupe(RotateArg, &[1]RotateArg{.{ .phi = 45.0, .point = GeneralPoint{ .end = .self } }}) } },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    // Final polyline after rotation preserves order: (2, 2-√2) -> (2,2)
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 2.0);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 2.0 - std.math.sqrt2, 0.01);

    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 2.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 2.0);
}

test "toExplicitPoint - compose with anchor and rotation around end self multi-segment" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // ((rotate [45 around (end self)]) & (anchor {(1,1)})) with input [[1,1],[1,-1]]
    // & applies in reverse: first anchor (1,1), then rotate around end of self
    // (a) anchor at (1,1) with vectors [1,1],[1,-1]: polyline (1,1)->(2,2)->(3,1)
    // (b) rotate around end of itself, i.e. (3,1), by 45°:
    //     remaining non-rotation points rotated around (3,1)
    //     (1,1)→(1.586, -0.414), (2,2)→(1.586, 1.0)
    //     polyline preserves original order: (1.586, -0.414) -> (1.586, 1.0) -> (3,1)
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .rotate = RotatePartial{ .elements = try a.dupe(RotateArg, &[1]RotateArg{.{ .phi = 45.0, .point = GeneralPoint{ .end = .self } }}) } },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v1 = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const v2 = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = -1.0 } };
    const row = inputs.InputElementRow{ .row = &[2]inputs.InputElement{ v1, v2 } };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 3);

    // Final polyline after rotation preserves order: rotated (1,1) -> rotated (2,2) -> (3,1)
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 3.0 - std.math.sqrt2, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 1.0 - std.math.sqrt2, 0.01);

    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 3.0 - std.math.sqrt2, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 1.0, 0.01);

    try testing.expectEqual(res.transformationPairs[0].operation.ops[2].anchor.point.point.x, 3.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[2].anchor.point.point.y, 1.0);
}

test "toExplicitPoint - compose with anchor and rotation around mid self" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // ((rotate [-45 around (mid self)]) & (anchor {(1,1)})) with input [[1,1]]
    // & applies in reverse: first anchor (1,1), then rotate around midpoint of self
    // (a) anchor at (1,1) with vector [1,1]: polyline (1,1)->(2,2)
    // (b) mid self = (1.5, 1.5), not a polyline vertex, so just rotate all points
    //     rotate (1,1) around (1.5,1.5) by -45°: (1.5-√2/2, 1.5)
    //     rotate (2,2) around (1.5,1.5) by -45°: (1.5+√2/2, 1.5)
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .rotate = RotatePartial{ .elements = try a.dupe(RotateArg, &[1]RotateArg{.{ .phi = -45.0, .point = GeneralPoint{ .middle = .self } }}) } },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    // Final polyline after rotation: both points rotated (mid self not a vertex)
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 1.5 - std.math.sqrt2 / 2.0, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 1.5, 0.01);

    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 1.5 + std.math.sqrt2 / 2.0, 0.01);
    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 1.5, 0.01);
}

test "toExplicitPoint fixed - compose with anchor and scale 1" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // ((scale [[1,1]]) & (anchor {(1,1)})) with input [[1,1]]
    // & applies in reverse: first anchor (1,1), then rotate around end of self
    // (a) anchor at (1,1) with vector [1,1]: polyline from (1,1) to (2,2)
    // (b) scale [1,1] does not change anything: polyline from (1,1) to (2,2)
    const v1 = inputs.Vector{ .x = 1.0, .y = 1.0 };
    const s1 = ScaleArg{ .translation = v1 };
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .scale = ScalePartial{ .elements = try a.dupe(ScaleArg, &[1]ScaleArg{s1}) } },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    // Final polyline after scale: (1,1) -> (2, 2)
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 1.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 1.0);

    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 2.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 2.0);
}

test "toExplicitPoint fixed - compose with anchor and scale 2" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // ((scale [[3,3]]) & (anchor {(1,1)})) with input [[1,1]]
    // & applies in reverse: first anchor (1,1), then rotate around end of self
    // (a) anchor at (1,1) with vector [1,1]: polyline from (1,1) to (2,2)
    // (b) scale [3,3] does not change anything: polyline from (1,1) to (4,4)
    const v1 = inputs.Vector{ .x = 3.0, .y = 3.0 };
    const s1 = ScaleArg{ .translation = v1 };
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .scale = ScalePartial{ .elements = try a.dupe(ScaleArg, &[1]ScaleArg{s1}) } },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    // Final polyline after scale: (1,1) -> (4, 4)
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 1.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 1.0);

    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 4.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 4.0);
}

test "toExplicitPoint fixed - compose with anchor and scale 3" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // ((scale [[2,3]]) & (anchor {(1,1)})) with input [[1,1]]
    // & applies in reverse: first anchor (1,1), then rotate around end of self
    // (a) anchor at (1,1) with vector [1,1]: polyline from (1,1) to (2,2)
    // (b) scale [2,3] does not change anything: polyline from (1,1) to (3,4)
    const v1 = inputs.Vector{ .x = 2.0, .y = 3.0 };
    const s1 = ScaleArg{ .translation = v1 };
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .scale = ScalePartial{ .elements = try a.dupe(ScaleArg, &[1]ScaleArg{s1}) } },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    // Final polyline after scale: (1,1) -> (3, 4)
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 1.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 1.0);

    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 3.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 4.0);
}

test "toExplicitPoint origin - compose with anchor and scale 1" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // ((scale [[1,1]]) & (anchor {(1,1)})) with input [[1,1]]
    // & applies in reverse: first anchor (1,1), then rotate around end of self
    // (a) anchor at (1,1) with vector [1,1]: polyline from (1,1) to (2,2)
    // (b) scale [1,1] does not change anything: polyline from (2,2) to (3,3)
    const v1 = inputs.Vector{ .x = 1.0, .y = 1.0 };
    const s1 = ScaleArg{ .translation = v1 };
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .scale = ScalePartial{ .elements = try a.dupe(ScaleArg, &[1]ScaleArg{s1}) } },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .origin, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    // Final polyline after scale: (2,2) -> (3, 3)
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 2.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 2.0);

    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 3.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 3.0);
}

test "toExplicitPoint origin - compose with anchor and scale 2" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // ((scale [[3,3]]) & (anchor {(1,1)})) with input [[1,1]]
    // & applies in reverse: first anchor (1,1), then rotate around end of self
    // (a) anchor at (1,1) with vector [1,1]: polyline from (1,1) to (2,2)
    // (b) scale [3,3] acts on [1,1] vector: polyline from (1,1) to (4,4) in local frame, ie. (2,2) to (5,5) in global frame
    const v1 = inputs.Vector{ .x = 3.0, .y = 3.0 };
    const s1 = ScaleArg{ .translation = v1 };
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .scale = ScalePartial{ .elements = try a.dupe(ScaleArg, &[1]ScaleArg{s1}) } },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .origin, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    // Final polyline after scale: (2,2) -> (5, 5)
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 2.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 2.0);

    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 5.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 5.0);
}

test "toExplicitPoint origin - compose with anchor and scale 3" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // ((scale [[2,3]]) & (anchor {(1,1)})) with input [[1,1]]
    // & applies in reverse: first anchor (1,1), then rotate around end of self
    // (a) anchor at (1,1) with vector [1,1]: polyline from (1,1) to (2,2)
    // (b) scale [2,3] acts on [1,1] vector: polyline from (1,1) to (3,4) in local frame, (2,2) to (4,5) in global frame
    const v1 = inputs.Vector{ .x = 2.0, .y = 3.0 };
    const s1 = ScaleArg{ .translation = v1 };
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .scale = ScalePartial{ .elements = try a.dupe(ScaleArg, &[1]ScaleArg{s1}) } },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .origin, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    // Final polyline after scale: (2,2) -> (4, 5)
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 2.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 2.0);

    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 4.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 5.0);
}

test "toExplicitPoint coord - compose with anchor and scale 1" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // ((scale [[1,1]]) & (anchor {(1,1)})) with input [[1,1]]
    // & applies in reverse: first anchor (1,1), then rotate around end of self
    // (a) anchor at (1,1) with vector [1,1]: polyline from (1,1) to (2,2)
    // (b) scale [1,1] does not affect the vector wrt to new local frame: polyline from (1, 1+sqrt(2)) to (1, 2srqt(2))
    const v1 = inputs.Vector{ .x = 1.0, .y = 1.0 };
    const s1 = ScaleArg{ .translation = v1 };
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .scale = ScalePartial{ .elements = try a.dupe(ScaleArg, &[1]ScaleArg{s1}) } },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .coord, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    // Final polyline after scale: (1, 1+ sqrt(2)) -> (1, 1 + 2srqt(2))
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 1.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 1.0 + std.math.sqrt(2.0));

    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 1.0 + 2.0 * std.math.sqrt(2.0));
}

test "toExplicitPoint coord - compose with anchor and scale 2" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // ((scale [[3,3]]) & (anchor {(1,1)})) with input [[1,1]]
    // & applies in reverse: first anchor (1,1), then rotate around end of self
    // (a) anchor at (1,1) with vector [1,1]: polyline from (1,1) to (2,2)
    // (b) scale [3,3] does affect the vector wrt to new local frame: polyline from (1, 1+sqrt(2)) to (1, 1 + 4srqt(2))
    const v1 = inputs.Vector{ .x = 3.0, .y = 3.0 };
    const s1 = ScaleArg{ .translation = v1 };
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .scale = ScalePartial{ .elements = try a.dupe(ScaleArg, &[1]ScaleArg{s1}) } },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .coord, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    // Final polyline after scale: (1, 1+ sqrt(2)) -> (1, 1 + 4srqt(2))
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 1.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 1.0 + std.math.sqrt(2.0));

    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 1.0 + 4.0 * std.math.sqrt(2.0));
}

test "toExplicitPoint fixed - compose with anchor and mirror 1" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // ((mirror (y=x)) & (anchor {(1,1)})) with input [[1,0]]
    // & applies in reverse: first anchor (1,1), then mirror
    // (a) anchor at (1,1) with vector [1,0]: polyline from (1,1) to (2,1)
    // (b) mirror (y=x) reflects vector wrt to y=x: polyline from (1, 1) to (1, 2)
    const l1 = inputs.Line{ .a = 1.0, .b = 1.0, .c = 0.0 };
    const m1 = MirrorPartial{ .target = .{ .line = l1 } };
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .mirror = m1 },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 0.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    // Final polyline after mirror: (1, 1) -> (1, 2)
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 1.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 1.0);

    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 1.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 2.0);
}

test "toExplicitPoint origin - compose with anchor and mirror 1" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // ((mirror (y=x)) & (anchor {(1,0)})) with input [[1,0]]
    // & applies in reverse: first anchor (1,0), then mirror
    // (a) anchor at (1,0) with vector [1,0]: polyline from (1,0) to (2,0)
    // (b) mirror (y=x) reflects vector wrt to y=x, but with local frame having origin at (1,0): polyline from (1, 0) to (1, 1)
    const l1 = inputs.Line{ .a = 1.0, .b = 1.0, .c = 0.0 };
    const m1 = MirrorPartial{ .target = .{ .line = l1 } };
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .mirror = m1 },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 0.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 0.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .origin, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    // Final polyline after mirror: (1, 0) -> (1, 1)
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 1.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 0.0);

    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 1.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 1.0);
}

test "toExplicitPoint coord - compose with anchor and mirror 1" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // ((mirror (y=x)) & (anchor {(1,1)})) with input [[1,1]]
    // & applies in reverse: first anchor (1,1), then mirror
    // (a) anchor at (1,1) with vector [1,1]: polyline from (1,1) to (2,2)
    // (b) mirror (y=x) reflects vector wrt to y=x, but with local frame having origin at (1,1) and x axis along vector from step (a). Result: polyline from (1, 1) to (0, 2)
    const l1 = inputs.Line{ .a = 1.0, .b = 1.0, .c = 0.0 };
    const m1 = MirrorPartial{ .target = .{ .line = l1 } };
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .mirror = m1 },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .coord, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    // Final polyline after mirror: (1, 1) -> (0, 2)
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 1.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 1.0);

    try testing.expectApproxEqAbs(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 0.0, 0.0001);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 2.0);
}

test "toExplicitPoint fixed - polar coordinates" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // Two anchors (0,0) and (5,5) with polar vector [sqrt(2), 45]
    // Polar [sqrt(2),45] resolves to Cartesian (1,1)
    // fixed mode: begin=(0,0), end=(0+1,0+1)=(1,1); begin=(5,5), end=(5+1,5+1)=(6,6)
    const gp1 = GeneralPoint{ .point = inputs.Point{ .x = 0.0, .y = 0.0 } };
    const gp2 = GeneralPoint{ .point = inputs.Point{ .x = 5.0, .y = 5.0 } };
    const ap1 = AnchorPartial{ .point = gp1 };
    const ap2 = AnchorPartial{ .point = gp2 };
    const of1 = OneArgFunctionPartial{ .anchor = ap1 };
    const of2 = OneArgFunctionPartial{ .anchor = ap2 };
    const c = Compose{ .ops = &[2]OneArgFunctionPartial{ of1, of2 } };
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = c,
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };
    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = @sqrt(2.0), .y = 45.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .polar);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 4);
    // Anchors are collected in reverse order: (5,5) first, then (0,0)
    // First anchor pair (reversed): (5,5) -> (6,6)
    try testing.expectApproxEqAbs(@as(f32, 5.0), res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 5.0), res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 6.0), res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 6.0), res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 0.0001);
    // Second anchor pair (reversed): (0,0) -> (1,1)
    try testing.expectApproxEqAbs(@as(f32, 0.0), res.transformationPairs[0].operation.ops[2].anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 0.0), res.transformationPairs[0].operation.ops[2].anchor.point.point.y, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 1.0), res.transformationPairs[0].operation.ops[3].anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 1.0), res.transformationPairs[0].operation.ops[3].anchor.point.point.y, 0.0001);
}

test "toExplicitPoint polar - verify xy still works" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // With .xy coordinate type, vector (1,1) should be used as-is
    const gp1 = GeneralPoint{ .point = inputs.Point{ .x = 0.0, .y = 0.0 } };
    const gp2 = GeneralPoint{ .point = inputs.Point{ .x = 5.0, .y = 5.0 } };
    const ap1 = AnchorPartial{ .point = gp1 };
    const ap2 = AnchorPartial{ .point = gp2 };
    const of1 = OneArgFunctionPartial{ .anchor = ap1 };
    const of2 = OneArgFunctionPartial{ .anchor = ap2 };
    const c = Compose{ .ops = &[2]OneArgFunctionPartial{ of1, of2 } };
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = c,
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };
    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 4);
    // Anchors are collected in reverse order: (5,5) first, then (0,0)
    // First anchor pair (reversed): (5,5) -> (6,6)
    try testing.expectApproxEqAbs(@as(f32, 5.0), res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 5.0), res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 6.0), res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 6.0), res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 0.0001);
    // Second anchor pair (reversed): (0,0) -> (1,1)  (xy vector (1,1) applied as-is)
    try testing.expectApproxEqAbs(@as(f32, 0.0), res.transformationPairs[0].operation.ops[2].anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 0.0), res.transformationPairs[0].operation.ops[2].anchor.point.point.y, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 1.0), res.transformationPairs[0].operation.ops[3].anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 1.0), res.transformationPairs[0].operation.ops[3].anchor.point.point.y, 0.0001);
}
test "toExplicitPoint fixed mode - rotate & anchor with plot_steps last" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // (rotate [90 a (0% self)] & anchor {(0,0)}) with input [[1,1]]
    // plot_steps == .last should only emit the final polyline after rotation,
    // not the intermediate polyline after the anchor.
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .rotate = RotatePartial{ .elements = &[1]RotateArg{RotateArg{ .phi = 90.0, .point = GeneralPoint{ .fraction = ElementFraction{ .fromStart = 0, .element = .self } } }} } },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 0.0, .y = 0.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    // With plot_steps == .last, only the final rotated polyline should be emitted.
    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    // Should be exactly 2 ops: begin and end of the final rotated polyline
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    // Rotation of (0,0)->(1,1) by 90 degrees around (0,0) gives (0,0)->(-1,1)
    try testing.expectApproxEqAbs(@as(f32, 0.0), res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 0.0), res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, -1.0), res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 1.0), res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 0.0001);
}

test "toExplicitPoint fixed mode - rotate & anchor with plot_steps all" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // (rotate [90 a (0% self)] & anchor {(0,0)}) with input [[1,1]]
    // plot_steps == .all should emit both intermediate and final polylines.
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .rotate = RotatePartial{ .elements = &[1]RotateArg{RotateArg{ .phi = 90.0, .point = GeneralPoint{ .fraction = ElementFraction{ .fromStart = 0, .element = .self } } }} } },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 0.0, .y = 0.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    // With plot_steps == .all, both the intermediate and final polylines should be emitted.
    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .all, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    // Should be 4 ops: begin+end of intermediate, then begin+end of final
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 4);

    // Intermediate polyline: (0,0) -> (1,1)
    try testing.expectApproxEqAbs(@as(f32, 0.0), res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 0.0), res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 1.0), res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 1.0), res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 0.0001);

    // Final rotated polyline: (0,0) -> (-1,1)
    try testing.expectApproxEqAbs(@as(f32, 0.0), res.transformationPairs[0].operation.ops[2].anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 0.0), res.transformationPairs[0].operation.ops[2].anchor.point.point.y, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, -1.0), res.transformationPairs[0].operation.ops[3].anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 1.0), res.transformationPairs[0].operation.ops[3].anchor.point.point.y, 0.0001);
}

test "toExplicitPoint fixed - compose with anchor and project onto line" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // ((project (y=0)) & (anchor {(1,1)})) with input [[1,0]]
    // & applies in reverse: first anchor (1,1), then project onto horizontal line
    // (a) anchor at (1,1) with vector [1,0]: polyline from (1,1) to (2,1)
    // (b) project onto y=0: shift line to y=1 (through beginning), project, shift back
    //     (1,1) -> (1,0), (2,1) -> (2,0)
    const l1 = inputs.Line{ .a = 1.0, .b = 0.0, .c = 0.0 };
    const p1 = ProjectPartial{ .target = ProjectTarget{ .line = l1 } };
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .project = p1 },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 0.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    // Final polyline after project: (1, 0) -> (2, 0)
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 1.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 0.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 2.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 0.0);
}

test "toExplicitPoint fixed - compose with anchor and project onto vector" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // ((project (y=0)) & (anchor {(1,1)})) with input [[1,1]]
    // (a) anchor at (1,1) with vector [1,1]: polyline from (1,1) to (2,2)
    // (b) project onto horizontal line y=0:
    //     P0=(1,1) orthogonally projected onto y=0 -> (1,0)
    //     displacement (1,1) projected onto horizontal -> (1,0)
    //     result: (1,0) -> (2,0)
    const p1 = ProjectPartial{ .target = ProjectTarget{ .line = inputs.Line{ .a = 1.0, .b = 0.0, .c = 0.0 } } };
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .project = p1 },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    // Final polyline: (1, 0) -> (2, 0)
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 1.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 0.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 2.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 0.0);
}

test "toExplicitPoint fixed - compose with anchor and project onto 45deg line" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // ((project (y=x)) & (anchor {(0,1)})) with input [[1,0]]
    // (a) anchor at (0,1) with vector [1,0]: polyline from (0,1) to (1,1)
    // (b) project onto y=x:
    //     P0=(0,1) orthogonally projected onto y=x -> (0.5, 0.5)
    //     displacement (1,0) projected onto direction (1,1) -> (0.5, 0.5)
    //     result: (0.5, 0.5) -> (1.0, 1.0)
    const l1 = inputs.Line{ .a = 1.0, .b = 1.0, .c = 0.0 };
    const p1 = ProjectPartial{ .target = ProjectTarget{ .line = l1 } };
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .project = p1 },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 0.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 0.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    // Final polyline: (0.5, 0.5) -> (1.0, 1.0)
    try testing.expectApproxEqAbs(@as(f32, 0.5), res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 0.5), res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 1.0), res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 1.0), res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 0.0001);
}

test "toExplicitPoint origin - compose with anchor and project onto line" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // ((project (y=0)) & (anchor {(1,1)})) with input [[1,0]]
    // Origin mode: local frame at (1,1), project in local frame, shift back
    // Local polyline: (0,0) -> (1,0), project onto y=0: (0,0) -> (1,0)
    // Global: (1,1) -> (2,1)
    const l1 = inputs.Line{ .a = 1.0, .b = 0.0, .c = 0.0 };
    const p1 = ProjectPartial{ .target = ProjectTarget{ .line = l1 } };
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .project = p1 },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 0.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .origin, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    // Origin mode: beginning moves to previous end = (1,1), then vector is projected
    // But wait, in origin mode, the first anchor creates begin=(1,1), end=(2,1).
    // Then project acts on this polyline with origin at ctx_begin=(1,1).
    // Local: (0,0) -> (1,0). Project onto y=0: same. Global: (1,1) -> (2,1).
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 1.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 1.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 2.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 1.0);
}

test "toExplicitPoint coord - compose with anchor and project onto line" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // ((project (y=0)) & (anchor {(1,1)})) with input [[1,1]]
    // & applies in reverse: first anchor (1,1), then project
    // (a) anchor at (1,1) with vector [1,1]: polyline from (1,1) to (2,2)
    // (b) coord mode: local frame origin=(1,1), x-axis=(0.707,0.707), perp=(-0.707,0.707)
    //     line y=0 in global is a*x - b*y + c = 0 with a=1,b=0,c=0
    //     In local frame: x_local = (0.707,0.707), y_local = (-0.707,0.707)
    //     The line y=0 (global) becomes: 1*(1 + 0.707*lx - 0.707*ly) = 0 ???
    //     Actually projectOp uses the line directly in local coordinates, so
    //     local point (0,0) on line a=1,b=0,c=0 means (0,0) is on y=0 in local frame.
    //     So the local frame x-axis IS the line y=0 in local coords.
    //     Projecting vector [1,1] in local (which is (sqrt(2), 0) in local frame coords)
    //     onto local y=0: it's already on it. So result: (1,1) -> (2,2).
    const l1 = inputs.Line{ .a = 1.0, .b = 0.0, .c = 0.0 };
    const p1 = ProjectPartial{ .target = ProjectTarget{ .line = l1 } };
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .project = p1 },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .coord, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    // In coord mode with y=0 as target, the local x-axis is along the polyline
    // which is at 45deg. The line y=0 in local frame IS the x-axis.
    // So projecting onto it preserves the vector.
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 1.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 1.0);
    try testing.expectApproxEqAbs(@as(f32, 2.0), res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 2.0), res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 0.0001);
}

test "toExplicitPoint fixed - compose with anchor and project onto vector multi-segment" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // ((project (y=0)) & (anchor {(1,1)})) with input [[1,1],[1,-1]]
    // (a) anchor at (1,1): polyline (1,1)->(2,2)->(3,1)
    // (b) project onto horizontal line y=0:
    //     P0=(1,1) orthogonally projected onto y=0 -> (1,0)
    //     displacements: (1,1)->(1,0), (2,0)->(2,0)
    //     result: (1,0) -> (2,0) -> (3,0)
    const p1 = ProjectPartial{ .target = ProjectTarget{ .line = inputs.Line{ .a = 1.0, .b = 0.0, .c = 0.0 } } };
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .project = p1 },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v1 = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const v2 = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = -1.0 } };
    const row = inputs.InputElementRow{ .row = &[2]inputs.InputElement{ v1, v2 } };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 3);

    // Final polyline: (1,0) -> (2,0) -> (3,0)
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 1.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 0.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 2.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 0.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[2].anchor.point.point.x, 3.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[2].anchor.point.point.y, 0.0);
}

test "toExplicitPoint fixed - compose with anchor and orthogonal onto line" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // ((orthogonal (y=0)) & (anchor {(0,1)})) with input [[2,1]]
    // (a) anchor at (0,1) with vector [2,1]: polyline from (0,1) to (2,2)
    // (b) orthogonal to y=0 (horizontal):
    //     P0=(0,1) orthogonally projected onto y=0 -> (0,0)
    //     displacement (2,1), orthogonal = (0,1)
    //     result: (0,0) -> (0,1)
    const l1 = inputs.Line{ .a = 1.0, .b = 0.0, .c = 0.0 };
    const o1 = OrthogonalPartial{ .target = ProjectTarget{ .line = l1 } };
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .orthogonal = o1 },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 0.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 2.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    // projection of same would be (0,0) -> (2,0); orthogonal is (0,0) -> (0,1)
    // proj + ortho = (2,1) = original displacement
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 0.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 0.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 0.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 1.0);
}

test "toExplicitPoint fixed - compose with anchor and orthogonal onto vector" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // ((orthogonal (y=0)) & (anchor {(1,1)})) with input [[1,1]]
    // (a) anchor at (1,1) with vector [1,1]: polyline from (1,1) to (2,2)
    // (b) orthogonal to horizontal line y=0:
    //     P0=(1,1) orthogonally projected onto y=0 -> (1,0)
    //     displacement (1,1), orthogonal = (0,1)
    //     result: (1,0) -> (1,1)
    const o1 = OrthogonalPartial{ .target = ProjectTarget{ .line = inputs.Line{ .a = 1.0, .b = 0.0, .c = 0.0 } } };
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .orthogonal = o1 },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    // projection of same would be (1,0) -> (2,0); orthogonal is (1,0) -> (1,1)
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 1.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 0.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 1.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 1.0);
}

test "toExplicitPoint fixed - compose with anchor and orthogonal onto 45deg line" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // ((orthogonal (y=x)) & (anchor {(0,1)})) with input [[1,0]]
    // (a) anchor at (0,1) with vector [1,0]: polyline from (0,1) to (1,1)
    // (b) orthogonal to y=x:
    //     P0=(0,1) orthogonally projected onto y=x -> (0.5, 0.5)
    //     displacement (1,0), orthogonal = (0.5, -0.5)
    //     result: (0.5, 0.5) -> (1.0, 0.0)
    const l1 = inputs.Line{ .a = 1.0, .b = 1.0, .c = 0.0 };
    const o1 = OrthogonalPartial{ .target = ProjectTarget{ .line = l1 } };
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .orthogonal = o1 },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 0.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 0.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    // projection of same would be (0.5,0.5) -> (1.0,1.0); orthogonal is (0.5,0.5) -> (1.0,0.0)
    // proj + ortho (from same start) = (0.5,0.5) + (1.0,1.0) + (1.0,0.0) - 2*(0.5,0.5)
    // = (1.0, 1.0) - wait, let me just verify the math.
    // proj displacement = (0.5, 0.5), ortho displacement = (0.5, -0.5)
    // sum = (1.0, 0.0) = original displacement. Good.
    try testing.expectApproxEqAbs(@as(f32, 0.5), res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 0.5), res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 1.0), res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 0.0), res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 0.0001);
}

test "toExplicitPoint fixed - compose with anchor and orthogonal multi-segment" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // ((orthogonal (y=0)) & (anchor {(1,1)})) with input [[1,1],[1,-1]]
    // (a) anchor at (1,1): polyline (1,1)->(2,2)->(3,1)
    // (b) orthogonal to horizontal line y=0:
    //     P0=(1,1) orthogonally projected onto y=0 -> (1,0)
    //     displacements: (1,1)->(0,1), (2,0)->(0,0)
    //     result: (1,0) -> (1,1) -> (1,1)
    const o1 = OrthogonalPartial{ .target = ProjectTarget{ .line = inputs.Line{ .a = 1.0, .b = 0.0, .c = 0.0 } } };
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .orthogonal = o1 },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 1.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v1 = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const v2 = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = -1.0 } };
    const row = inputs.InputElementRow{ .row = &[2]inputs.InputElement{ v1, v2 } };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 3);

    // Final polyline: (1,0) -> (1,1) -> (1,0)
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 1.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 0.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 1.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 1.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[2].anchor.point.point.x, 1.0);
    try testing.expectEqual(res.transformationPairs[0].operation.ops[2].anchor.point.point.y, 0.0);
}

test "toExplicitPoint fixed - project onto explicit point is unit vector" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // ((project {(2,0)}) & (anchor {(0,1)})) with input [[2,1]]
    // (a) anchor at (0,1) with vector [2,1]: polyline from (0,1) to (2,2)
    // (b) project onto point (2,0):
    //     out direction = (2,2) - (0,1) = (2,1), |out| = sqrt(5)
    //     UNIT projection parallel to out: (2/sqrt(5), 1/sqrt(5)) ≈ (0.8944, 0.4472)
    //     result anchored at (2,0): (2,0) -> (2.8944, 0.4472)
    const gp = GeneralPoint{ .point = inputs.Point{ .x = 2.0, .y = 0.0 } };
    const p1 = ProjectPartial{ .target = ProjectTarget{ .point = gp } };
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .project = p1 },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 0.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 2.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    try testing.expectApproxEqAbs(@as(f32, 2.0), res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 0.0), res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 2.0 + 2.0 / @sqrt(5.0)), res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 1.0 / @sqrt(5.0)), res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 0.0001);

    // Verify unit length
    const dx = res.transformationPairs[0].operation.ops[1].anchor.point.point.x - res.transformationPairs[0].operation.ops[0].anchor.point.point.x;
    const dy = res.transformationPairs[0].operation.ops[1].anchor.point.point.y - res.transformationPairs[0].operation.ops[0].anchor.point.point.y;
    const len = @sqrt(dx * dx + dy * dy);
    try testing.expectApproxEqAbs(@as(f32, 1.0), len, 0.0001);
}

test "toExplicitPoint fixed - orthogonal onto explicit point is unit vector" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // ((orthogonal {(2,0)}) & (anchor {(0,1)})) with input [[2,1]]
    // (a) anchor at (0,1) with vector [2,1]: polyline from (0,1) to (2,2)
    // (b) orthogonal to point (2,0):
    //     out direction = (2,2) - (0,1) = (2,1), |out| = sqrt(5)
    //     UNIT orthogonal (90° CCW from out): (-1/sqrt(5), 2/sqrt(5)) ≈ (-0.4472, 0.8944)
    //     result anchored at (2,0): (2,0) -> (1.5528, 0.8944)
    const gp = GeneralPoint{ .point = inputs.Point{ .x = 2.0, .y = 0.0 } };
    const o1 = OrthogonalPartial{ .target = ProjectTarget{ .point = gp } };
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .orthogonal = o1 },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 0.0, .y = 1.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 2.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    try testing.expectApproxEqAbs(@as(f32, 2.0), res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 0.0), res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 2.0 - 1.0 / @sqrt(5.0)), res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 2.0 / @sqrt(5.0)), res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 0.0001);

    // Verify unit length
    const dx = res.transformationPairs[0].operation.ops[1].anchor.point.point.x - res.transformationPairs[0].operation.ops[0].anchor.point.point.x;
    const dy = res.transformationPairs[0].operation.ops[1].anchor.point.point.y - res.transformationPairs[0].operation.ops[0].anchor.point.point.y;
    const len = @sqrt(dx * dx + dy * dy);
    try testing.expectApproxEqAbs(@as(f32, 1.0), len, 0.0001);
}

test "toExplicitPoint fixed - project onto point gives unit along out" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // ((project {(5,0)}) & (anchor {(0,0)})) with input [[3,4]]
    // polyline (0,0) -> (3,4), out = (3,4), |out| = 5
    // UNIT projection parallel to out: (3/5, 4/5) = (0.6, 0.8)
    // result anchored at (5,0): (5,0) -> (5.6, 0.8)
    const gp = GeneralPoint{ .point = inputs.Point{ .x = 5.0, .y = 0.0 } };
    const p1 = ProjectPartial{ .target = ProjectTarget{ .point = gp } };
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .project = p1 },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 0.0, .y = 0.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 3.0, .y = 4.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    // Unit projection result: (5,0) -> (5.6, 0.8)
    try testing.expectApproxEqAbs(@as(f32, 5.0), res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 0.0), res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 5.0 + 3.0 / 5.0), res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 4.0 / 5.0), res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 0.0001);

    // Verify unit length
    const dx = res.transformationPairs[0].operation.ops[1].anchor.point.point.x - res.transformationPairs[0].operation.ops[0].anchor.point.point.x;
    const dy = res.transformationPairs[0].operation.ops[1].anchor.point.point.y - res.transformationPairs[0].operation.ops[0].anchor.point.point.y;
    const len = @sqrt(dx * dx + dy * dy);
    try testing.expectApproxEqAbs(@as(f32, 1.0), len, 0.0001);
}

test "toExplicitPoint fixed - orthogonal onto point gives unit CCW from out" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // ((orthogonal {(5,0)}) & (anchor {(0,0)})) with input [[3,4]]
    // polyline (0,0) -> (3,4), out = (3,4), |out| = 5
    // UNIT orthogonal (90° CCW from out): (-4/5, 3/5) = (-0.8, 0.6)
    // result anchored at (5,0): (5,0) -> (4.2, 0.6)
    const gp = GeneralPoint{ .point = inputs.Point{ .x = 5.0, .y = 0.0 } };
    const o1 = OrthogonalPartial{ .target = ProjectTarget{ .point = gp } };
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .orthogonal = o1 },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 0.0, .y = 0.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 3.0, .y = 4.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    // Unit orthogonal result: (5,0) -> (4.2, 0.6)
    try testing.expectApproxEqAbs(@as(f32, 5.0), res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 0.0), res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 5.0 - 4.0 / 5.0), res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 3.0 / 5.0), res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 0.0001);

    // Verify unit length
    const dx = res.transformationPairs[0].operation.ops[1].anchor.point.point.x - res.transformationPairs[0].operation.ops[0].anchor.point.point.x;
    const dy = res.transformationPairs[0].operation.ops[1].anchor.point.point.y - res.transformationPairs[0].operation.ops[0].anchor.point.point.y;
    const len = @sqrt(dx * dx + dy * dy);
    try testing.expectApproxEqAbs(@as(f32, 1.0), len, 0.0001);
}

test "toExplicitPoint fixed - project onto self-referenced point is unit" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // ((project (end self)) & (anchor {(0,0)})) with input [[1,1]]
    // (a) anchor at (0,0): polyline (0,0)->(1,1)
    // (b) project onto (end self) = (1,1):
    //     out direction = (1,1) - (0,0) = (1,1), |out| = sqrt(2)
    //     UNIT projection parallel to out: (1/sqrt(2), 1/sqrt(2)) ≈ (0.7071, 0.7071)
    //     result anchored at (1,1): (1,1) -> (1.7071, 1.7071)
    const gp = GeneralPoint{ .end = .self };
    const p1 = ProjectPartial{ .target = ProjectTarget{ .point = gp } };
    const tp = OutputTransformationPair{
        .outputName = "out",
        .operation = Compose{
            .ops = &[2]OneArgFunctionPartial{
                OneArgFunctionPartial{ .project = p1 },
                OneArgFunctionPartial{ .anchor = AnchorPartial{ .point = GeneralPoint{ .point = inputs.Point{ .x = 0.0, .y = 0.0 } } } },
            },
        },
    };
    const outputValidated = OutputsValidated{
        .transformationPairs = &[1]OutputTransformationPair{tp},
    };

    const v = inputs.InputElement{ .vector = inputs.Vector{ .x = 1.0, .y = 1.0 } };
    const row = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v} };
    const inp = inputs.Inputs{ .input = &[1]inputs.InputElementRow{row} };

    const res = try toExplicitPoint(a, inp, outputValidated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 1);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    // Unit projection anchored at (1,1)
    try testing.expectApproxEqAbs(@as(f32, 1.0), res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 1.0), res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 1.0 + 1.0 / @sqrt(2.0)), res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 1.0 + 1.0 / @sqrt(2.0)), res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 0.0001);

    // Verify unit length
    const dx = res.transformationPairs[0].operation.ops[1].anchor.point.point.x - res.transformationPairs[0].operation.ops[0].anchor.point.point.x;
    const dy = res.transformationPairs[0].operation.ops[1].anchor.point.point.y - res.transformationPairs[0].operation.ops[0].anchor.point.point.y;
    const len = @sqrt(dx * dx + dy * dy);
    try testing.expectApproxEqAbs(@as(f32, 1.0), len, 0.0001);
}

test "toExplicitPoint fixed - project onto referenced output" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // out1: vector [2,0.5], anchored at (0.5,0.5) -> line from (0.5,0.5) to (2.5,1.0)
    // out0: vector [1,1], anchored at (1,1), then projected onto out1's line
    const v0 = inputs.InputElement{ .vector = .{ .x = 1.0, .y = 1.0 } };
    const v1 = inputs.InputElement{ .vector = .{ .x = 2.0, .y = 0.5 } };
    const row0 = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v0} };
    const row1 = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v1} };
    const inp = inputs.Inputs{ .input = &[2]inputs.InputElementRow{ row0, row1 } };

    const ops1 = [_]OneArgFunctionPartial{
        .{ .anchor = .{ .point = .{ .point = .{ .x = 0.5, .y = 0.5 } } } },
    };
    const pair1 = OutputTransformationPair{ .outputName = "out1", .operation = .{ .ops = &ops1 } };

    const ops0 = [_]OneArgFunctionPartial{
        .{ .project = .{ .target = .{ .element = ElementReference{ .other = "out1" } } } },
        .{ .anchor = .{ .point = .{ .point = .{ .x = 1.0, .y = 1.0 } } } },
    };
    const pair0 = OutputTransformationPair{ .outputName = "out0", .operation = .{ .ops = &ops0 } };

    const validated = OutputsValidated{ .transformationPairs = &[2]OutputTransformationPair{ pair0, pair1 } };

    const res = try toExplicitPoint(a, inp, validated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 2);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    // out1: from (0.5,0.5) to (2.5,1.0), direction (2,0.5)
    // line equation: a=2, b=0.5, c=0.75
    // Projection is drawn ON out2's actual line (preserve_start=false):
    // foot F = projectPointOntoLine((1,1), line) = (1.088235, 0.647059)
    // displacement [1,1] projected onto direction (2,0.5):
    //   dot = 1*2 + 1*0.5 = 2.5
    //   denom = 4 + 0.25 = 4.25
    //   scale = 2.5 / 4.25 = 0.5882353
    //   proj_component = (1.176471, 0.294118)
    // poly[0] = F = (1.088235, 0.647059)
    // poly[1] = F + proj_component = (2.264706, 0.941177)

    try testing.expectApproxEqAbs(@as(f32, 1.088235), res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 0.647059), res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 2.264706), res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 0.941177), res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 0.0001);
}

test "toExplicitPoint fixed - orthogonal onto referenced output" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // out1: vector [2,0.5], anchored at (0.5,0.5)
    // out0: vector [1,1], anchored at (1,1), orthogonal onto out1
    const v0 = inputs.InputElement{ .vector = .{ .x = 1.0, .y = 1.0 } };
    const v1 = inputs.InputElement{ .vector = .{ .x = 2.0, .y = 0.5 } };
    const row0 = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v0} };
    const row1 = inputs.InputElementRow{ .row = &[1]inputs.InputElement{v1} };
    const inp = inputs.Inputs{ .input = &[2]inputs.InputElementRow{ row0, row1 } };

    const ops1 = [_]OneArgFunctionPartial{
        .{ .anchor = .{ .point = .{ .point = .{ .x = 0.5, .y = 0.5 } } } },
    };
    const pair1 = OutputTransformationPair{ .outputName = "out1", .operation = .{ .ops = &ops1 } };

    const ops0 = [_]OneArgFunctionPartial{
        .{ .orthogonal = .{ .target = .{ .element = ElementReference{ .other = "out1" } } } },
        .{ .anchor = .{ .point = .{ .point = .{ .x = 1.0, .y = 1.0 } } } },
    };
    const pair0 = OutputTransformationPair{ .outputName = "out0", .operation = .{ .ops = &ops0 } };

    const validated = OutputsValidated{ .transformationPairs = &[2]OutputTransformationPair{ pair0, pair1 } };

    const res = try toExplicitPoint(a, inp, validated, .fixed, .last, 0, .xy);

    try testing.expectEqual(res.transformationPairs.len, 2);
    try testing.expectEqual(res.transformationPairs[0].operation.ops.len, 2);

    // Orthogonal starts at the end of projection result (on out2's line):
    // P = F + proj_component = (2.264706, 0.941177)
    // orthogonal_component = [1,1] - proj_component = (-0.176471, 0.705882)
    // poly[0] = P = (2.264706, 0.941177)
    // poly[1] = P + orthogonal_component = (2.088235, 1.647059)

    try testing.expectApproxEqAbs(@as(f32, 2.264706), res.transformationPairs[0].operation.ops[0].anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 0.941177), res.transformationPairs[0].operation.ops[0].anchor.point.point.y, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 2.088235), res.transformationPairs[0].operation.ops[1].anchor.point.point.x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 1.647059), res.transformationPairs[0].operation.ops[1].anchor.point.point.y, 0.0001);

    // Verify: projection + orthogonal (as vectors) = original vector
    // projection vector = (1.176471, 0.294118)
    // orthogonal vector = (-0.176471, 0.705882)
    // sum = (1.0, 1.0) = original out0 vector
    const proj_vec_x: f32 = 1.176471;
    const proj_vec_y: f32 = 0.294118;
    const orth_vec_x: f32 = -0.176471;
    const orth_vec_y: f32 = 0.705882;
    try testing.expectApproxEqAbs(@as(f32, 1.0), proj_vec_x + orth_vec_x, 0.0001);
    try testing.expectApproxEqAbs(@as(f32, 1.0), proj_vec_y + orth_vec_y, 0.0001);
}
