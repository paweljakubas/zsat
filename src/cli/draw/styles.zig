const std = @import("std");
const testing = std.testing;

const mecha = @import("mecha");
const common = @import("common.zig");
const text = @import("text.zig");
const inputs = @import("inputs.zig");

// style
pub const StyleType = enum {
    vec2d,
    pt2d,
    poly2d,
    m2d,

    pub fn defaultStyleType() StyleType {
        return .vec2d;
    }
};

// coordinate system type
pub const CoordinateType = enum {
    xy, //(x,y)
    polar, //(r, phi)

    pub fn defaultCoordinateType() CoordinateType {
        return .xy;
    }
};

// coordinate axis position
pub const CoordinateOrientation = enum {
    fixed, //coordinate alays stays the same positioned in the space, following figure borders
    origin, //origin of the coordinate system will "move" to the end of the previous calculation
    coord, //origin will be the end of the previous calculation, and x axis will be along last element, y axis will be perpendicular and crossing new origin

    pub fn defaultCoordinateOrientation() CoordinateOrientation {
        return .fixed;
    }
};

// plot the last results or intermediate steps also (think about functional scan)
pub const PlotSteps = enum {
    last, //the last step oly is plotted, ie., after the last operation
    all, //each step is plotted, ie., after every step

    pub fn defaultPlotSteps() PlotSteps {
        return .last;
    }
};

pub const Style = struct {
    styleNumber: u8,
    styleValue: StyleValue,
    name: ?[]const u8 = null,
};

pub const StyleValue = struct {
    styleType: ?StyleType = null,
    coordinateSystem: ?CoordinateType = null,
    coordinateOrientation: ?CoordinateOrientation = null,
    plotSteps: ?PlotSteps = null,
    attributes: ?Attributes = null,
    // The style this one inherits from, spelled as it was written: `e0`, or
    // `ns::e0` / `p::e0` when it was collected from a namespace import. It is a
    // name rather than a number so that the two namespaces of an aliased import
    // stay apart. See resolveStyles for how it is looked up.
    baseStyle: ?[]const u8 = null,
};

const StyleValueUnion = union(enum) {
    styleType: StyleType,
    coordinateSystem: CoordinateType,
    coordinateOrientation: CoordinateOrientation,
    plotSteps: PlotSteps,
    attributes: Attributes,
};

pub const ReferenceFrame = enum {
    local, // in reference to local reference frame, for example, 200 means 1/5 in the context to something, so when something get larger then the attribute is scaled accordingly
    global, // in reference to global reference frame, for example, 50 means 5% computed wrt the final vector space
    normalized, // in reference to global reference frame, for example, 10 means 1% of the height/width of the final diagram
    output, // in reference to the requested output size of diagram, for example, 10 in pixels
};

pub const LineWidthType = struct {
    reference: ReferenceFrame,
    value: u16, // in 0.1 % for local/global/normalized and in number of pixels for output

    pub fn defaultLineWidthType() LineWidthType {
        return LineWidthType{
            .reference = .normalized,
            .value = 20,
        };
    }
};

pub const LineColorType = struct {
    value: common.ColorName,

    pub fn defaultLineColorType() LineColorType {
        return LineColorType{
            .value = .black,
        };
    }
};

pub const LineOpacityType = struct {
    value: u8, // The opacity is a value between 100 (completely opaque, the default) and 0 (completely transparent) with relation to the current opacity.

    pub fn defaultLineOpacityType() LineOpacityType {
        return LineOpacityType{
            .value = 100,
        };
    }
};

pub const FillColorType = struct {
    value: common.ColorName,

    pub fn defaultFillColorType() FillColorType {
        return FillColorType{
            .value = .grey,
        };
    }
};

pub const FillOpacityType = struct {
    value: u8, // Same 0-100 scale as the line opacity, 0 makes the fill invisible.

    pub fn defaultFillOpacityType() FillOpacityType {
        return FillOpacityType{
            .value = 75,
        };
    }
};

pub const FillNumType = struct {
    value: u8, // Number of shade buckets for matrix2d, at least 2.

    pub fn defaultFillNumType() FillNumType {
        return FillNumType{
            .value = 2,
        };
    }
};

pub const LineCap = enum {
    none,
    butt,
    round,
    square,
};

pub const LineCapType = struct {
    value: LineCap,

    pub fn defaultLineCapType() LineCapType {
        return LineCapType{
            .value = .none,
        };
    }
};

pub const LineJoin = enum {
    none,
    miter,
    round,
    bevel,
};

pub const LineJoinType = struct {
    value: LineJoin,

    pub fn defaultLineJoinType() LineJoinType {
        return LineJoinType{
            .value = .none,
        };
    }
};

pub const LineDashingType = struct {
    reference: ReferenceFrame,
    onOff: []const u16, // dash segments: pixels for output, 0.1%/10 for local/global (10=1%), 0.1%/1000 for normalized (10=1%)
    offset: i16, // dash offset from path origin: pixels for output, same units as onOff for others

    pub fn defaultLineDashingType() LineDashingType {
        return LineDashingType{
            .reference = .normalized,
            .onOff = &[2]u16{ 10, 10 },
            .offset = 0,
        };
    }
};

pub const LegendOrientation = enum {
    left,
    right,
    up,
    down,
};

/// How a matrix2d object is drawn: `grid` shades the cells (the default),
/// `contour` draws contour lines through the cell values instead.
pub const M2dMode = enum {
    grid,
    contour,
};

/// Which end of the clock line a contour label is picked at: `up` is toward
/// the clock hour (near clock number), `down` is toward the opposite end.
pub const ContourLabelSide = enum {
    up,
    down,
};

/// One clock-line selector for a contour label: hour 1-12 plus which end of
/// the line to label (`up` = near the clock number, `down` = opposite end).
pub const ContourClock = struct {
    hour: u8,
    side: ContourLabelSide,
};

pub const defaultContourClocks = [_]ContourClock{.{ .hour = 12, .side = .up }};

/// Level-value labels for `lines` in m2d contour mode. Off by default; a
/// `txt:[...]` block turns them on, with the same attributes as cell `txt`.
/// `o` picks one or more clock selectors (`CLOCK[u|d]` or `[CLOCK[u|d], ...]`),
/// cycled through the level labels in order (default `12u`).
pub const ContourTxt = struct {
    enabled: ?bool = null,
    color: ?common.ColorName = null,
    size: ?u16 = null,
    opacity: ?u8 = null,
    font: ?[]const u8 = null,
    clocks: ?[]const ContourClock = null,
};

/// Whether areas between contour lines are filled: `none` (default) draws
/// only the lines, `on` fills each band between levels with the band's
/// shade of `lines.c`.
pub const ContourFill = enum {
    none,
    on,
};

/// `lines` block for m2d `mode:contour`: `n` levels drawn with color `c` and
/// width `w` in pixels, plus optional level-value labels in `txt`.
pub const ContourLines = struct {
    n: ?u8 = null,
    color: ?common.ColorName = null,
    width: ?u16 = null,
    txt: ?ContourTxt = null,
    fill: ?ContourFill = null,
};

pub const LegendLine = struct {
    lineWidth: ?LineWidthType = null,
    lineColor: ?LineColorType = null,
    lineOpacity: ?LineOpacityType = null,
    lineCap: ?LineCapType = null,
    lineJoin: ?LineJoinType = null,
    lineDashing: ?LineDashingType = null,
    // border only: gap in pixels between the frame and the boxes/labels.
    spacing: ?u16 = null,
};

pub const LegendTxt = struct {
    enabled: ?bool = null,
    color: ?common.ColorName = null,
    size: ?u16 = null,
    opacity: ?u8 = null,
    font: ?[]const u8 = null,
    location: ?LegendOrientation = null,
};

pub const LegendStyle = struct {
    enabled: bool = false,
    /// Set on the built-in m2d default so contour modes can tell an omitted
    /// legend from an explicit `legend:none`.
    defaulted: bool = false,
    dx: ?u16 = null,
    dy: ?u16 = null,
    orientation: ?LegendOrientation = null,
    min: ?f64 = null,
    max: ?f64 = null,
    line: ?LegendLine = null,
    border: ?LegendLine = null,
    txt: ?LegendTxt = null,
};

pub const Attributes = struct {
    lineWidth: ?LineWidthType = null,
    lineColor: ?LineColorType = null,
    lineOpacity: ?LineOpacityType = null,
    lineCap: ?LineCapType = null,
    lineJoin: ?LineJoinType = null,
    lineDashing: ?LineDashingType = null,
    pointShape: ?PointShapeType = null,
    pointSize: ?PointSizeType = null,
    // poly2d: the polygon fill, and the vertex markers whose presence -- not
    // just their look -- is what draws them, hence the tri-state enable flag.
    fillColor: ?FillColorType = null,
    fillOpacity: ?FillOpacityType = null,
    fillNum: ?FillNumType = null,
    pointColor: ?LineColorType = null,
    pointOpacity: ?LineOpacityType = null,
    pointEnabled: ?bool = null,
    txtEnabled: ?bool = null,
    txtColor: ?common.ColorName = null,
    txtSize: ?u16 = null,
    txtOpacity: ?u8 = null,
    txtFont: ?[]const u8 = null,
    // legend border only: gap in pixels between the frame and its contents.
    spacing: ?u16 = null,
    mode: ?M2dMode = null,
    lines: ?ContourLines = null,
    legend: ?LegendStyle = null,
};

pub const PointShape = enum {
    circle,
    square,
};

pub const PointShapeType = struct {
    value: PointShape,

    pub fn defaultPointShapeType() PointShapeType {
        return PointShapeType{ .value = .circle };
    }
};

pub const PointSizeType = struct {
    value: u16, // diameter/side length in pixels

    pub fn defaultPointSizeType() PointSizeType {
        return PointSizeType{ .value = 10 };
    }
};

fn attributesEmpty(a: Attributes) bool {
    return a.lineWidth == null and a.lineColor == null and a.lineOpacity == null and
        a.lineCap == null and a.lineJoin == null and a.lineDashing == null and
        a.pointShape == null and a.pointSize == null and
        a.fillColor == null and a.fillOpacity == null and a.fillNum == null and
        a.pointColor == null and a.pointOpacity == null and a.pointEnabled == null and
        a.txtEnabled == null and a.txtColor == null and a.txtSize == null and
        a.txtOpacity == null and a.txtFont == null and a.spacing == null and a.mode == null and a.lines == null and a.legend == null;
}

const AttributesUnion = union(enum) {
    lineWidth: LineWidthType,
    lineColor: LineColorType,
    lineOpacity: LineOpacityType,
    lineCap: LineCapType,
    lineJoin: LineJoinType,
    lineDashing: ?LineDashingType,
    pointShape: PointShapeType,
    pointSize: PointSizeType,
    fillColor: FillColorType,
    fillOpacity: FillOpacityType,
    fillNum: FillNumType,
    pointColor: LineColorType,
    pointOpacity: LineOpacityType,
    pointEnabled: bool,
    txtEnabled: bool,
    txtColor: common.ColorName,
    txtSize: u16,
    txtOpacity: u8,
    txtFont: []const u8,
    spacing: u16,
    legendBlock: LegendStyle,
};

//Parsers
const skipOpenRecBracket =
    mecha.combine(.{ common.skipWhitespace, mecha.ascii.char('[').discard() });
const skipCloseRecBracket =
    mecha.combine(.{ common.skipWhitespace, mecha.ascii.char(']').discard(), common.skipWhitespace });

const styleNumberParserRaw =
    mecha.combine(.{ common.skipWhitespace, mecha.ascii.char('e').discard(), mecha.ascii.range('0', '9').many(.{ .collect = false, .min = 1, .max = 2 }).asStr().convert(mecha.toInt(u8, 10)) });
const styleNumberParserRawP = @TypeOf(styleNumberParserRaw);

test "styleNumber" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try styleNumberParserRaw.parse(a, "e2");
    try testing.expectEqual(2, r1.value.ok);

    const r2 = try styleNumberParserRaw.parse(a, " e0");
    try testing.expectEqual(0, r2.value.ok);

    const r3 = try styleNumberParserRaw.parse(a, " e11");
    try testing.expectEqual(11, r3.value.ok);

    const r4 = try styleNumberParserRaw.parse(a, "11");
    try testing.expectEqual(0, r4.index);
}

const styleTypeParserRaw =
    mecha.combine(.{ common.skipWhitespace, mecha.convert(mecha.oneOf(.{ mecha.string("pt2d"), mecha.string("vec2d"), mecha.string("poly2d"), mecha.string("m2d") }).asStr(), mecha.toEnum(StyleType)) });
const styleTypeParserRawP = @TypeOf(styleTypeParserRaw);
fn toElementTypeUnion(_: std.mem.Allocator, res: styleTypeParserRawP.T) mecha.ConvertError!StyleValueUnion {
    return StyleValueUnion{ .styleType = res };
}
const styleTypeUnionParser = styleTypeParserRaw.convert(toElementTypeUnion);

test "styleType" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try styleTypeParserRaw.parse(a, "vec2d");
    try testing.expectEqual(.vec2d, r1.value.ok);

    const r2 = try styleTypeParserRaw.parse(a, " vec2d");
    try testing.expectEqual(.vec2d, r2.value.ok);

    const r3 = try styleTypeParserRaw.parse(a, "pt2d");
    try testing.expectEqual(.pt2d, r3.value.ok);

    const r4 = try styleTypeParserRaw.parse(a, "dot");
    try testing.expectEqual(0, r4.index);

    const r5 = try styleTypeParserRaw.parse(a, "poly2d");
    try testing.expectEqual(.poly2d, r5.value.ok);

    const r6 = try styleTypeParserRaw.parse(a, "m2d");
    try testing.expectEqual(.m2d, r6.value.ok);
}

test "styleTypeUnion" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try styleTypeUnionParser.parse(a, "vec2d");
    try testing.expectEqual(StyleValueUnion{ .styleType = .vec2d }, r1.value.ok);

    const r2 = try styleTypeUnionParser.parse(a, " vec2d");
    try testing.expectEqual(StyleValueUnion{ .styleType = .vec2d }, r2.value.ok);
}

const coordinateTypeParserRaw =
    mecha.combine(.{ common.skipWhitespace, mecha.convert(mecha.oneOf(.{ mecha.string("xy"), mecha.string("polar") }).asStr(), mecha.toEnum(CoordinateType)) });
const coordinateTypeParserRawP = @TypeOf(coordinateTypeParserRaw);
fn toCoordinateTypeUnion(_: std.mem.Allocator, res: coordinateTypeParserRawP.T) mecha.ConvertError!StyleValueUnion {
    return StyleValueUnion{ .coordinateSystem = res };
}
const coordinateTypeUnionParser = coordinateTypeParserRaw.convert(toCoordinateTypeUnion);

test "coordinateType" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try coordinateTypeParserRaw.parse(a, "xy");
    try testing.expectEqual(.xy, r1.value.ok);

    const r2 = try coordinateTypeParserRaw.parse(a, " xy");
    try testing.expectEqual(.xy, r2.value.ok);

    const r3 = try coordinateTypeParserRaw.parse(a, "polar");
    try testing.expectEqual(.polar, r3.value.ok);

    const r4 = try coordinateTypeParserRaw.parse(a, "rad");
    try testing.expectEqual(0, r4.index);
}

test "coordinateTypeUnion" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try coordinateTypeUnionParser.parse(a, "xy");
    try testing.expectEqual(StyleValueUnion{ .coordinateSystem = .xy }, r1.value.ok);

    const r2 = try coordinateTypeUnionParser.parse(a, " xy");
    try testing.expectEqual(StyleValueUnion{ .coordinateSystem = .xy }, r2.value.ok);

    const r3 = try coordinateTypeUnionParser.parse(a, "polar");
    try testing.expectEqual(StyleValueUnion{ .coordinateSystem = .polar }, r3.value.ok);
}

const coordinateOrientationParserRaw =
    mecha.combine(.{ common.skipWhitespace, mecha.convert(mecha.oneOf(.{ mecha.string("fixed"), mecha.string("origin"), mecha.string("coord") }).asStr(), mecha.toEnum(CoordinateOrientation)) });
const coordinateOrientationParserRawP = @TypeOf(coordinateOrientationParserRaw);
fn toCoordinateOrientationUnion(_: std.mem.Allocator, res: coordinateOrientationParserRawP.T) mecha.ConvertError!StyleValueUnion {
    return StyleValueUnion{ .coordinateOrientation = res };
}
const coordinateOrientationUnionParser = coordinateOrientationParserRaw.convert(toCoordinateOrientationUnion);

test "coordinateOrientationParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try coordinateOrientationParserRaw.parse(a, "fixed");
    try testing.expectEqual(.fixed, r1.value.ok);

    const r2 = try coordinateOrientationParserRaw.parse(a, " fixed");
    try testing.expectEqual(.fixed, r2.value.ok);

    const r3 = try coordinateOrientationParserRaw.parse(a, " origin");
    try testing.expectEqual(.origin, r3.value.ok);

    const r4 = try coordinateOrientationParserRaw.parse(a, " coord");
    try testing.expectEqual(.coord, r4.value.ok);

    const r5 = try coordinateOrientationParserRaw.parse(a, "var");
    try testing.expectEqual(0, r5.index);
}

test "coordinateOrientationUnionParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try coordinateOrientationUnionParser.parse(a, "fixed");
    try testing.expectEqual(StyleValueUnion{ .coordinateOrientation = .fixed }, r1.value.ok);

    const r2 = try coordinateOrientationUnionParser.parse(a, " fixed");
    try testing.expectEqual(StyleValueUnion{ .coordinateOrientation = .fixed }, r2.value.ok);

    const r3 = try coordinateOrientationUnionParser.parse(a, " origin");
    try testing.expectEqual(StyleValueUnion{ .coordinateOrientation = .origin }, r3.value.ok);
}

const plotStepsParserRaw =
    mecha.combine(.{ common.skipWhitespace, mecha.convert(mecha.oneOf(.{ mecha.string("last"), mecha.string("all") }).asStr(), mecha.toEnum(PlotSteps)) });
const plotStepsParserRawP = @TypeOf(plotStepsParserRaw);
fn toPlotStepsUnion(_: std.mem.Allocator, res: plotStepsParserRawP.T) mecha.ConvertError!StyleValueUnion {
    return StyleValueUnion{ .plotSteps = res };
}
const plotStepsUnionParser = plotStepsParserRaw.convert(toPlotStepsUnion);

test "plotStepsParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try plotStepsParserRaw.parse(a, "last");
    try testing.expectEqual(.last, r1.value.ok);

    const r2 = try plotStepsParserRaw.parse(a, " last");
    try testing.expectEqual(.last, r2.value.ok);

    const r3 = try plotStepsParserRaw.parse(a, " all");
    try testing.expectEqual(.all, r3.value.ok);

    const r4 = try plotStepsParserRaw.parse(a, "var");
    try testing.expectEqual(0, r4.index);
}

test "plotStepsUnionParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try plotStepsUnionParser.parse(a, "last");
    try testing.expectEqual(StyleValueUnion{ .plotSteps = .last }, r1.value.ok);

    const r2 = try plotStepsUnionParser.parse(a, " all");
    try testing.expectEqual(StyleValueUnion{ .plotSteps = .all }, r2.value.ok);
}

//LineWidth parser
const lineWidthTypeParserRaw =
    mecha.combine(.{ mecha.oneOf(.{ mecha.string("lineL"), mecha.string("lineG"), mecha.string("lineN"), mecha.string("lineO"), mecha.string("line"), mecha.string("lL"), mecha.string("lG"), mecha.string("lN"), mecha.string("lO"), mecha.string("l") }), common.skipWhitespace, mecha.ascii.char(':').discard(), common.skipWhitespace, mecha.int(u16, .{}) });
const lineWidthTypeParserRawP = @TypeOf(lineWidthTypeParserRaw);
const LineWidthT = enum {
    l,
    lL,
    lG,
    lN,
    lO,
    line,
    lineL,
    lineG,
    lineN,
    lineO,
};
fn toLineWidthType(_: std.mem.Allocator, res: lineWidthTypeParserRawP.T) mecha.ConvertError!LineWidthType {
    const to = struct {
        fn to(str: []const u8) ?LineWidthT {
            return std.meta.stringToEnum(LineWidthT, str);
        }
    }.to;
    if (to(res[0])) |validT| {
        const switchRes: ReferenceFrame = switch (validT) {
            .l, .line, .lN, .lineN => .normalized,
            .lL, .lineL => .local,
            .lG, .lineG => .global,
            .lO, .lineO => .output,
        };
        return .{
            .reference = switchRes,
            .value = res[1],
        };
    } else {
        return error.ConversionFailed;
    }
}
const lineWidthTypeParserTyped = lineWidthTypeParserRaw.convert(toLineWidthType);
fn toLineWidthUnion(_: std.mem.Allocator, res: lineWidthTypeParserRawP.T) mecha.ConvertError!AttributesUnion {
    const to = struct {
        fn to(str: []const u8) ?LineWidthT {
            return std.meta.stringToEnum(LineWidthT, str);
        }
    }.to;
    if (to(res[0])) |validT| {
        const switchRes: ReferenceFrame = switch (validT) {
            .l, .line, .lN, .lineN => .normalized,
            .lL, .lineL => .local,
            .lG, .lineG => .global,
            .lO, .lineO => .output,
        };
        return AttributesUnion{ .lineWidth = .{
            .reference = switchRes,
            .value = res[1],
        } };
    } else {
        return error.ConversionFailed;
    }
}
const lineWidthUnionParser = lineWidthTypeParserRaw.convert(toLineWidthUnion);

const lineSizeParserRaw = mecha.combine(.{
    mecha.oneOf(.{ mecha.string("size"), mecha.string("s") }).discard(),
    common.skipWhitespace,
    mecha.ascii.char(':').discard(),
    common.skipWhitespace,
    mecha.int(u16, .{}),
});
const lineSizeUnionParser = lineSizeParserRaw.convert(struct {
    fn conv(_: std.mem.Allocator, res: u16) mecha.ConvertError!AttributesUnion {
        return AttributesUnion{ .lineWidth = .{ .reference = .output, .value = res } };
    }
}.conv);

const lineWidthWParserRaw = mecha.combine(.{
    mecha.oneOf(.{ mecha.string("width"), mecha.string("w") }).discard(),
    common.skipWhitespace,
    mecha.ascii.char(':').discard(),
    common.skipWhitespace,
    mecha.int(u16, .{}),
});
const lineWidthWUnionParser = lineWidthWParserRaw.convert(struct {
    fn conv(_: std.mem.Allocator, res: u16) mecha.ConvertError!AttributesUnion {
        return AttributesUnion{ .lineWidth = .{ .reference = .output, .value = res } };
    }
}.conv);

const legendSpacingParserRaw = mecha.combine(.{
    mecha.oneOf(.{ mecha.string("spacing"), mecha.string("s") }).discard(),
    common.skipWhitespace,
    mecha.ascii.char(':').discard(),
    common.skipWhitespace,
    mecha.int(u16, .{}),
});
const legendSpacingUnionParser = legendSpacingParserRaw.convert(struct {
    fn conv(_: std.mem.Allocator, res: u16) mecha.ConvertError!AttributesUnion {
        return AttributesUnion{ .spacing = res };
    }
}.conv);

test "LineWidthTypeParserRaw" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const Parser = @TypeOf(lineWidthTypeParserRaw);

    const r1 = try lineWidthTypeParserRaw.parse(a, "l:10");
    try testing.expectEqual(Parser.T{ "l", 10 }, r1.value.ok);

    const r2 = try lineWidthTypeParserRaw.asStr().parse(a, "l  :  10");
    try testing.expectEqualStrings("l  :  10", r2.value.ok);

    const r3 = try lineWidthTypeParserRaw.parse(a, "lL  :  10");
    try testing.expectEqual(Parser.T{ "lL", 10 }, r3.value.ok);

    const r4 = try lineWidthTypeParserRaw.parse(a, "lineG  :  10");
    try testing.expectEqual(Parser.T{ "lineG", 10 }, r4.value.ok);
}

test "LineWidthTypeParserTyped" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try lineWidthTypeParserTyped.parse(a, "l:10");
    try testing.expectEqual(LineWidthType{ .reference = .normalized, .value = 10 }, r1.value.ok);

    const r2 = try lineWidthTypeParserTyped.parse(a, "l  :  10");
    try testing.expectEqual(LineWidthType{ .reference = .normalized, .value = 10 }, r2.value.ok);

    const r3 = try lineWidthTypeParserTyped.parse(a, "lG  :  6");
    try testing.expectEqual(LineWidthType{ .reference = .global, .value = 6 }, r3.value.ok);

    const r4 = try lineWidthTypeParserTyped.parse(a, "line:10");
    try testing.expectEqual(LineWidthType{ .reference = .normalized, .value = 10 }, r4.value.ok);
}

//LineColor parser
const lineColorTypeParserRaw =
    mecha.combine(.{ mecha.oneOf(.{ mecha.string("color"), mecha.string("c") }).discard(), common.skipWhitespace, mecha.ascii.char(':').discard(), common.skipWhitespace, common.colorNameParserTyped });
const lineColorTypeParserRawP = @TypeOf(lineColorTypeParserRaw);
fn toLineColorType(_: std.mem.Allocator, res: lineColorTypeParserRawP.T) mecha.ConvertError!LineColorType {
    return .{ .value = res };
}
const lineColorTypeParserTyped = lineColorTypeParserRaw.convert(toLineColorType);
fn toLineColorUnion(_: std.mem.Allocator, res: lineColorTypeParserRawP.T) mecha.ConvertError!AttributesUnion {
    return AttributesUnion{ .lineColor = .{ .value = res } };
}
const lineColorUnionParser = lineColorTypeParserRaw.convert(toLineColorUnion);

test "LineWColorTypeParserTyped" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try lineColorTypeParserTyped.parse(a, "c:green");
    try testing.expectEqual(LineColorType{ .value = .green }, r1.value.ok);

    const r2 = try lineColorTypeParserTyped.parse(a, "c :  green");
    try testing.expectEqual(LineColorType{ .value = .green }, r2.value.ok);

    const r3 = try lineColorTypeParserTyped.parse(a, "color : yellow");
    try testing.expectEqual(LineColorType{ .value = .yellow }, r3.value.ok);
}

//LineOpacity parser
const lineOpacityTypeParserRaw =
    mecha.combine(.{ mecha.oneOf(.{ mecha.string("opacity"), mecha.string("o") }).discard(), common.skipWhitespace, mecha.ascii.char(':').discard(), common.skipWhitespace, mecha.int(u8, .{}) });
const lineOpacityTypeParserRawP = @TypeOf(lineOpacityTypeParserRaw);
fn validateOpacity(value: u8) mecha.ConvertError!u8 {
    if (value > 100) return error.ConversionFailed;
    return value;
}
fn toLineOpacityType(_: std.mem.Allocator, res: lineOpacityTypeParserRawP.T) mecha.ConvertError!LineOpacityType {
    return .{ .value = try validateOpacity(res) };
}
const lineOpacityTypeParserTyped = lineOpacityTypeParserRaw.convert(toLineOpacityType);
fn toLineOpacityUnion(_: std.mem.Allocator, res: lineOpacityTypeParserRawP.T) mecha.ConvertError!AttributesUnion {
    return AttributesUnion{ .lineOpacity = .{ .value = try validateOpacity(res) } };
}
const lineOpacityUnionParser = lineOpacityTypeParserRaw.convert(toLineOpacityUnion);

test "LineOpacityTypeParserTyped" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try lineOpacityTypeParserTyped.parse(a, "o:10");
    try testing.expectEqual(LineOpacityType{ .value = 10 }, r1.value.ok);

    const r2 = try lineOpacityTypeParserTyped.parse(a, "o  :  10");
    try testing.expectEqual(LineOpacityType{ .value = 10 }, r2.value.ok);

    const r3 = try lineOpacityTypeParserTyped.parse(a, "opacity  :  6");
    try testing.expectEqual(LineOpacityType{ .value = 6 }, r3.value.ok);

    const r_zero = try lineOpacityTypeParserTyped.parse(a, "o:0");
    try testing.expectEqual(LineOpacityType{ .value = 0 }, r_zero.value.ok);
    const r_hundred = try lineOpacityTypeParserTyped.parse(a, "o:100");
    try testing.expectEqual(LineOpacityType{ .value = 100 }, r_hundred.value.ok);

    for ([_][]const u8{ "o:101", "o:255", "o:-1", "o:256", "o:999999" }) |input| {
        const invalid = try lineOpacityTypeParserTyped.parse(a, input);
        try testing.expect(invalid.value == .err or invalid.index != input.len);
    }
    // Percentage endpoints pass; everything outside fails.
}

//LineCap parser
const lineCapTypeParserRaw =
    mecha.combine(.{ mecha.oneOf(.{ mecha.string("cap"), mecha.string("e") }).discard(), common.skipWhitespace, mecha.ascii.char(':').discard(), common.skipWhitespace, mecha.oneOf(.{ mecha.string("none"), mecha.string("n"), mecha.string("butt"), mecha.string("b"), mecha.string("round"), mecha.string("r"), mecha.string("square"), mecha.string("s") }) });
const lineCapTypeParserRawP = @TypeOf(lineCapTypeParserRaw);
const LineCapT = enum {
    none,
    n,
    butt,
    b,
    round,
    r,
    square,
    s,
};
fn toLineCapType(_: std.mem.Allocator, res: lineCapTypeParserRawP.T) mecha.ConvertError!LineCapType {
    const to = struct {
        fn to(str: []const u8) ?LineCapT {
            return std.meta.stringToEnum(LineCapT, str);
        }
    }.to;
    if (to(res)) |validT| {
        const switchRes: LineCap = switch (validT) {
            .none => .none,
            .n => .none,
            .butt => .butt,
            .b => .butt,
            .round => .round,
            .r => .round,
            .square => .square,
            .s => .square,
        };
        return .{
            .value = switchRes,
        };
    } else {
        return error.ConversionFailed;
    }
}
const lineCapTypeParserTyped = lineCapTypeParserRaw.convert(toLineCapType);
fn toLineCapUnion(_: std.mem.Allocator, res: lineCapTypeParserRawP.T) mecha.ConvertError!AttributesUnion {
    const to = struct {
        fn to(str: []const u8) ?LineCapT {
            return std.meta.stringToEnum(LineCapT, str);
        }
    }.to;
    if (to(res)) |validT| {
        const switchRes: LineCap = switch (validT) {
            .none => .none,
            .n => .none,
            .butt => .butt,
            .b => .butt,
            .round => .round,
            .r => .round,
            .square => .square,
            .s => .square,
        };
        return AttributesUnion{ .lineCap = .{
            .value = switchRes,
        } };
    } else {
        return error.ConversionFailed;
    }
}
const lineCapUnionParser = lineCapTypeParserRaw.convert(toLineCapUnion);

test "LineCapTypeParserTyped" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try lineCapTypeParserTyped.parse(a, "e: n");
    try testing.expectEqual(LineCapType{ .value = .none }, r1.value.ok);

    const r2 = try lineCapTypeParserTyped.parse(a, "cap  :  none");
    try testing.expectEqual(LineCapType{ .value = .none }, r2.value.ok);

    const r3 = try lineCapTypeParserTyped.parse(a, "e  :  b");
    try testing.expectEqual(LineCapType{ .value = .butt }, r3.value.ok);
}

//LineJoin parser
const lineJoinTypeParserRaw =
    mecha.combine(.{ mecha.oneOf(.{ mecha.string("join"), mecha.string("j") }).discard(), common.skipWhitespace, mecha.ascii.char(':').discard(), common.skipWhitespace, mecha.oneOf(.{ mecha.string("none"), mecha.string("n"), mecha.string("miter"), mecha.string("mitter"), mecha.string("m"), mecha.string("round"), mecha.string("r"), mecha.string("bevel"), mecha.string("b") }) });
const lineJoinTypeParserRawP = @TypeOf(lineJoinTypeParserRaw);
const LineJoinT = enum {
    none,
    n,
    miter,
    mitter,
    m,
    round,
    r,
    bevel,
    b,
};
fn toLineJoinType(_: std.mem.Allocator, res: lineJoinTypeParserRawP.T) mecha.ConvertError!LineJoinType {
    const to = struct {
        fn to(str: []const u8) ?LineJoinT {
            return std.meta.stringToEnum(LineJoinT, str);
        }
    }.to;
    if (to(res)) |validT| {
        const switchRes: LineJoin = switch (validT) {
            .none => .none,
            .n => .none,
            .miter, .mitter => .miter,
            .m => .miter,
            .round => .round,
            .r => .round,
            .bevel => .bevel,
            .b => .bevel,
        };
        return .{
            .value = switchRes,
        };
    } else {
        return error.ConversionFailed;
    }
}
const lineJoinTypeParserTyped = lineJoinTypeParserRaw.convert(toLineJoinType);
fn toLineJoinUnion(_: std.mem.Allocator, res: lineJoinTypeParserRawP.T) mecha.ConvertError!AttributesUnion {
    const to = struct {
        fn to(str: []const u8) ?LineJoinT {
            return std.meta.stringToEnum(LineJoinT, str);
        }
    }.to;
    if (to(res)) |validT| {
        const switchRes: LineJoin = switch (validT) {
            .none => .none,
            .n => .none,
            .miter, .mitter => .miter,
            .m => .miter,
            .round => .round,
            .r => .round,
            .bevel => .bevel,
            .b => .bevel,
        };
        return AttributesUnion{ .lineJoin = .{
            .value = switchRes,
        } };
    } else {
        return error.ConversionFailed;
    }
}
const lineJoinUnionParser = lineJoinTypeParserRaw.convert(toLineJoinUnion);

test "LineJoinTypeParserTyped" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try lineJoinTypeParserTyped.parse(a, "j: n");
    try testing.expectEqual(LineJoinType{ .value = .none }, r1.value.ok);

    const r2 = try lineJoinTypeParserTyped.parse(a, "join  :  none");
    try testing.expectEqual(LineJoinType{ .value = .none }, r2.value.ok);

    const r3 = try lineJoinTypeParserTyped.parse(a, "j  :  b");
    try testing.expectEqual(LineJoinType{ .value = .bevel }, r3.value.ok);

    const r4 = try lineJoinTypeParserTyped.parse(a, "j:miter");
    try testing.expectEqual(LineJoinType{ .value = .miter }, r4.value.ok);
    const r5 = try lineJoinTypeParserTyped.parse(a, "j:mitter");
    try testing.expectEqual(LineJoinType{ .value = .miter }, r5.value.ok);
    const r6 = try lineJoinTypeParserTyped.parse(a, "join:m");
    try testing.expectEqual(LineJoinType{ .value = .miter }, r6.value.ok);
    // Canonical and legacy spellings agree.
}

//LineDashing parser
const lineDashingTypeParserRaw =
    mecha.combine(.{ mecha.oneOf(.{ mecha.string("dashL"), mecha.string("dashG"), mecha.string("dashN"), mecha.string("dashO"), mecha.string("dash"), mecha.string("dL"), mecha.string("dG"), mecha.string("dN"), mecha.string("dO"), mecha.string("d") }), common.skipWhitespace, mecha.ascii.char(':').discard(), common.skipWhitespace, mecha.string("[").discard(), common.skipWhitespace, mecha.int(u16, .{}).many(.{ .collect = true, .min = 2, .separator = mecha.combine(.{ common.skipWhitespace, mecha.string(","), common.skipWhitespace }).discard() }), common.skipWhitespace, mecha.string("]").discard(), common.skipWhitespace, mecha.opt(mecha.int(i16, .{})) });
const lineDashingTypeParserRawP = @TypeOf(lineDashingTypeParserRaw);
const LineDashingT = enum {
    d,
    dL,
    dG,
    dN,
    dO,
    dash,
    dashL,
    dashG,
    dashN,
    dashO,
};
fn toLineDashingType(_: std.mem.Allocator, res: lineDashingTypeParserRawP.T) mecha.ConvertError!LineDashingType {
    const to = struct {
        fn to(str: []const u8) ?LineDashingT {
            return std.meta.stringToEnum(LineDashingT, str);
        }
    }.to;
    if (to(res[0])) |validT| {
        const reference: ReferenceFrame = switch (validT) {
            .d, .dash, .dO, .dashO => .output,
            .dL, .dashL => .local,
            .dG, .dashG => .global,
            .dN, .dashN => .normalized,
        };
        return .{
            .reference = reference,
            .onOff = res[1],
            .offset = res[2] orelse 0,
        };
    } else {
        return error.ConversionFailed;
    }
}
const lineDashingTypeParserTyped = lineDashingTypeParserRaw.convert(toLineDashingType);
fn toLineDashingUnion(_: std.mem.Allocator, res: lineDashingTypeParserRawP.T) mecha.ConvertError!AttributesUnion {
    const to = struct {
        fn to(str: []const u8) ?LineDashingT {
            return std.meta.stringToEnum(LineDashingT, str);
        }
    }.to;
    if (to(res[0])) |validT| {
        const reference: ReferenceFrame = switch (validT) {
            .d, .dash, .dO, .dashO => .output,
            .dL, .dashL => .local,
            .dG, .dashG => .global,
            .dN, .dashN => .normalized,
        };
        return AttributesUnion{ .lineDashing = .{
            .reference = reference,
            .onOff = res[1],
            .offset = res[2] orelse 0,
        } };
    } else {
        return error.ConversionFailed;
    }
}
const lineDashingUnionParser = lineDashingTypeParserRaw.convert(toLineDashingUnion);

const lineDashingNullParserRaw = mecha.combine(.{
    mecha.oneOf(.{ mecha.string("dash"), mecha.string("d") }),
    common.skipWhitespace,
    mecha.ascii.char(':').discard(),
    common.skipWhitespace,
    mecha.oneOf(.{ mecha.string("null"), mecha.string("none") }),
});
const lineDashingNullParser = lineDashingNullParserRaw.convert(struct {
    fn toNull(_: std.mem.Allocator, _: anytype) mecha.ConvertError!AttributesUnion {
        return AttributesUnion{ .lineDashing = null };
    }
}.toNull);

//PointShape parser
const pointShapeParserRaw =
    mecha.combine(.{ mecha.oneOf(.{ mecha.string("shape"), mecha.string("sh") }).discard(), common.skipWhitespace, mecha.ascii.char(':').discard(), common.skipWhitespace, mecha.convert(mecha.oneOf(.{ mecha.string("circle"), mecha.string("square") }).asStr(), mecha.toEnum(PointShape)) });
const pointShapeParserRawP = @TypeOf(pointShapeParserRaw);
fn toPointShape(_: std.mem.Allocator, res: pointShapeParserRawP.T) mecha.ConvertError!PointShapeType {
    return .{ .value = res };
}
const pointShapeParserTyped = pointShapeParserRaw.convert(toPointShape);

//PointSize parser
const pointSizeParserRaw =
    mecha.combine(.{ mecha.oneOf(.{ mecha.string("size"), mecha.string("s") }).discard(), common.skipWhitespace, mecha.ascii.char(':').discard(), common.skipWhitespace, mecha.int(u16, .{}) });
const pointSizeParserRawP = @TypeOf(pointSizeParserRaw);
fn toPointSize(_: std.mem.Allocator, res: pointSizeParserRawP.T) mecha.ConvertError!PointSizeType {
    return .{ .value = res };
}
const pointSizeParserTyped = pointSizeParserRaw.convert(toPointSize);

fn toPointShapeUnion(_: std.mem.Allocator, res: pointShapeParserRawP.T) mecha.ConvertError!AttributesUnion {
    return AttributesUnion{ .pointShape = .{ .value = res } };
}
const pointShapeUnionParser = pointShapeParserRaw.convert(toPointShapeUnion);

fn toPointSizeUnion(_: std.mem.Allocator, res: pointSizeParserRawP.T) mecha.ConvertError!AttributesUnion {
    return AttributesUnion{ .pointSize = .{ .value = res } };
}
const pointSizeUnionParser = pointSizeParserRaw.convert(toPointSizeUnion);

test "pointShapeParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try pointShapeParserTyped.parse(a, "sh:circle");
    try testing.expectEqual(PointShapeType{ .value = .circle }, r1.value.ok);

    const r2 = try pointShapeParserTyped.parse(a, "sh  :  square");
    try testing.expectEqual(PointShapeType{ .value = .square }, r2.value.ok);

    const r3 = try pointShapeParserTyped.parse(a, "shape : circle");
    try testing.expectEqual(PointShapeType{ .value = .circle }, r3.value.ok);

    const r4 = try pointShapeParserTyped.parse(a, "circle");
    try testing.expectEqual(0, r4.index);
}

test "pointSizeParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try pointSizeParserTyped.parse(a, "s:10");
    try testing.expectEqual(PointSizeType{ .value = 10 }, r1.value.ok);

    const r2 = try pointSizeParserTyped.parse(a, "s  :  5");
    try testing.expectEqual(PointSizeType{ .value = 5 }, r2.value.ok);

    const r3 = try pointSizeParserTyped.parse(a, "size : 20");
    try testing.expectEqual(PointSizeType{ .value = 20 }, r3.value.ok);

    const r4 = try pointSizeParserTyped.parse(a, "10");
    try testing.expectEqual(0, r4.index);
}

test "LineDashingTypeParserTyped" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try lineDashingTypeParserTyped.parse(a, "d: [2 , 3] 1");
    try testing.expectEqualDeep(LineDashingType{ .reference = .output, .onOff = &[2]u16{ 2, 3 }, .offset = 1 }, r1.value.ok);

    const r2 = try lineDashingTypeParserTyped.parse(a, "d  :  [2   ,    3]    1");
    try testing.expectEqualDeep(LineDashingType{ .reference = .output, .onOff = &[_]u16{ 2, 3 }, .offset = 1 }, r2.value.ok);

    const r3 = try lineDashingTypeParserTyped.parse(a, "dG  :  [ 2,3,10] 0");
    try testing.expectEqualDeep(LineDashingType{ .reference = .global, .onOff = &[_]u16{ 2, 3, 10 }, .offset = 0 }, r3.value.ok);

    const r4 = try lineDashingTypeParserTyped.parse(a, "dashN  :  [ 2,3,10] 0");
    try testing.expectEqualDeep(LineDashingType{ .reference = .normalized, .onOff = &[_]u16{ 2, 3, 10 }, .offset = 0 }, r4.value.ok);
}

// poly2d sub-block parsers. `fill:[...]` and `point:[...]` accept the same
// per-attribute key syntax as the flat list, so the raw parsers above are
// reused and only the target field differs.
fn toFillColorUnion(_: std.mem.Allocator, res: lineColorTypeParserRawP.T) mecha.ConvertError!AttributesUnion {
    return AttributesUnion{ .fillColor = FillColorType{ .value = res } };
}
const fillColorUnionParser = lineColorTypeParserRaw.convert(toFillColorUnion);

fn toFillOpacityUnion(_: std.mem.Allocator, res: lineOpacityTypeParserRawP.T) mecha.ConvertError!AttributesUnion {
    return AttributesUnion{ .fillOpacity = FillOpacityType{ .value = try validateOpacity(res) } };
}
const fillOpacityUnionParser = lineOpacityTypeParserRaw.convert(toFillOpacityUnion);

const fillNumTypeParserRaw =
    mecha.combine(.{ mecha.oneOf(.{ mecha.string("fillNum"), mecha.string("n") }).discard(), common.skipWhitespace, mecha.ascii.char(':').discard(), common.skipWhitespace, mecha.int(u8, .{}) });
const fillNumTypeParserRawP = @TypeOf(fillNumTypeParserRaw);
fn toFillNumUnion(_: std.mem.Allocator, res: fillNumTypeParserRawP.T) mecha.ConvertError!AttributesUnion {
    if (res < 2) return error.ConversionFailed;
    return AttributesUnion{ .fillNum = FillNumType{ .value = res } };
}
const fillNumUnionParser = fillNumTypeParserRaw.convert(toFillNumUnion);

test "fillNumUnionParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try fillNumUnionParser.parse(a, "n:3");
    try testing.expectEqual(AttributesUnion{ .fillNum = .{ .value = 3 } }, r1.value.ok);

    const r2 = try fillNumUnionParser.parse(a, "fillNum : 4");
    try testing.expectEqual(AttributesUnion{ .fillNum = .{ .value = 4 } }, r2.value.ok);

    const r3 = try fillNumUnionParser.parse(a, "n:1");
    try testing.expect(r3.value == .err or r3.index != 3);
}

fn toPointColorUnion(_: std.mem.Allocator, res: lineColorTypeParserRawP.T) mecha.ConvertError!AttributesUnion {
    return AttributesUnion{ .pointColor = LineColorType{ .value = res } };
}
const pointColorUnionParser = lineColorTypeParserRaw.convert(toPointColorUnion);

fn toPointOpacityUnion(_: std.mem.Allocator, res: lineOpacityTypeParserRawP.T) mecha.ConvertError!AttributesUnion {
    return AttributesUnion{ .pointOpacity = LineOpacityType{ .value = try validateOpacity(res) } };
}
const pointOpacityUnionParser = lineOpacityTypeParserRaw.convert(toPointOpacityUnion);

// `none` inside a point block says the markers stay off while the fields next
// to it are kept, which is how an inherited `point:[...]` reads back after an
// override turned the markers off.
fn toPointEnabledUnion(_: std.mem.Allocator, _: []const u8) mecha.ConvertError!AttributesUnion {
    return AttributesUnion{ .pointEnabled = false };
}
const pointNoneUnionParser = mecha.string("none").convert(toPointEnabledUnion);

//Attributes parser
const attributesUnionParser = mecha.oneOf(.{
    lineWidthUnionParser,
    lineColorUnionParser,
    lineOpacityUnionParser,
    lineCapUnionParser,
    lineJoinUnionParser,
    lineDashingNullParser,
    lineDashingUnionParser,
    pointShapeUnionParser,
    pointSizeUnionParser,
});

test "attributesUnionParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try attributesUnionParser.parse(a, "l:10");
    try testing.expectEqual(AttributesUnion{ .lineWidth = .{ .reference = .normalized, .value = 10 } }, r1.value.ok);

    const r2 = try attributesUnionParser.parse(a, "l  :  10");
    try testing.expectEqual(AttributesUnion{ .lineWidth = .{ .reference = .normalized, .value = 10 } }, r2.value.ok);

    const r3 = try attributesUnionParser.parse(a, "lG  :  6");
    try testing.expectEqual(AttributesUnion{ .lineWidth = .{ .reference = .global, .value = 6 } }, r3.value.ok);

    const r4 = try attributesUnionParser.parse(a, "c:green");
    try testing.expectEqual(AttributesUnion{ .lineColor = .{ .value = .green } }, r4.value.ok);

    const r5 = try attributesUnionParser.parse(a, "c :  green");
    try testing.expectEqual(AttributesUnion{ .lineColor = .{ .value = .green } }, r5.value.ok);

    const r6 = try attributesUnionParser.parse(a, "c : yellow");
    try testing.expectEqual(AttributesUnion{ .lineColor = .{ .value = .yellow } }, r6.value.ok);

    const r7 = try attributesUnionParser.parse(a, "o:10");
    try testing.expectEqual(AttributesUnion{ .lineOpacity = .{ .value = 10 } }, r7.value.ok);

    const r8 = try attributesUnionParser.parse(a, "o  :  10");
    try testing.expectEqual(AttributesUnion{ .lineOpacity = .{ .value = 10 } }, r8.value.ok);

    const r9 = try attributesUnionParser.parse(a, "o  :  6");
    try testing.expectEqual(AttributesUnion{ .lineOpacity = .{ .value = 6 } }, r9.value.ok);

    const r10 = try attributesUnionParser.parse(a, "e: n");
    try testing.expectEqual(AttributesUnion{ .lineCap = .{ .value = .none } }, r10.value.ok);

    const r11 = try attributesUnionParser.parse(a, "e  :  none");
    try testing.expectEqual(AttributesUnion{ .lineCap = .{ .value = .none } }, r11.value.ok);

    const r12 = try attributesUnionParser.parse(a, "e  :  b");
    try testing.expectEqual(AttributesUnion{ .lineCap = .{ .value = .butt } }, r12.value.ok);

    const r13 = try attributesUnionParser.parse(a, "j: n");
    try testing.expectEqual(AttributesUnion{ .lineJoin = .{ .value = .none } }, r13.value.ok);

    const r14 = try attributesUnionParser.parse(a, "j  :  none");
    try testing.expectEqual(AttributesUnion{ .lineJoin = .{ .value = .none } }, r14.value.ok);

    const r15 = try attributesUnionParser.parse(a, "j  :  b");
    try testing.expectEqual(AttributesUnion{ .lineJoin = .{ .value = .bevel } }, r15.value.ok);

    const r16 = try attributesUnionParser.parse(a, "d: [2 , 3] 1");
    try testing.expectEqualDeep(AttributesUnion{ .lineDashing = .{ .reference = .output, .onOff = &[2]u16{ 2, 3 }, .offset = 1 } }, r16.value.ok);

    const r17 = try attributesUnionParser.parse(a, "d  :  [2   ,    3]    1");
    try testing.expectEqualDeep(AttributesUnion{ .lineDashing = .{ .reference = .output, .onOff = &[_]u16{ 2, 3 }, .offset = 1 } }, r17.value.ok);

    const r18 = try attributesUnionParser.parse(a, "dG  :  [ 2,3,10] 0");
    try testing.expectEqualDeep(AttributesUnion{ .lineDashing = .{ .reference = .global, .onOff = &[_]u16{ 2, 3, 10 }, .offset = 0 } }, r18.value.ok);

    const r19 = try attributesUnionParser.parse(a, "sh:square");
    try testing.expectEqual(AttributesUnion{ .pointShape = .{ .value = .square } }, r19.value.ok);

    const r20 = try attributesUnionParser.parse(a, "s:5");
    try testing.expectEqual(AttributesUnion{ .pointSize = .{ .value = 5 } }, r20.value.ok);
}

const attributeSeparatorParser = mecha.combine(.{ common.skipWhitespace, mecha.ascii.char(',').discard(), common.skipWhitespace });
const many_attributesUnionParser = mecha.many(attributesUnionParser, .{ .separator = attributeSeparatorParser });
fn manyToAttributes(arena: std.mem.Allocator, fields: []AttributesUnion) mecha.ConvertError!Attributes {
    var res = Attributes{};
    for (fields) |field| switch (field) {
        .lineWidth => |f| res.lineWidth = f,
        .lineColor => |f| res.lineColor = f,
        .lineOpacity => |f| res.lineOpacity = f,
        .lineCap => |f| res.lineCap = f,
        .lineJoin => |f| res.lineJoin = f,
        .lineDashing => |f| res.lineDashing = f,
        .pointShape => |f| res.pointShape = f,
        .pointSize => |f| res.pointSize = f,
        .fillColor => |f| res.fillColor = f,
        .fillOpacity => |f| res.fillOpacity = f,
        .fillNum => |f| res.fillNum = f,
        .pointColor => |f| res.pointColor = f,
        .pointOpacity => |f| res.pointOpacity = f,
        .pointEnabled => |f| res.pointEnabled = f,
        .txtEnabled => |f| res.txtEnabled = f,
        .txtColor => |f| res.txtColor = f,
        .txtSize => |f| res.txtSize = f,
        .txtOpacity => |f| res.txtOpacity = f,
        .txtFont => |f| res.txtFont = f,
        .spacing => |f| res.spacing = f,
        .legendBlock => |f| res.legend = f,
    };

    arena.free(fields);
    return res;
}
const attributesParser = many_attributesUnionParser.convert(manyToAttributes);

const attributesParserBracketed = mecha.combine(.{ skipOpenRecBracket, attributesParser, skipCloseRecBracket });
const attributesParserBracketedP = @TypeOf(attributesParserBracketed);
fn toAttributesUnion(_: std.mem.Allocator, res: attributesParserBracketedP.T) mecha.ConvertError!StyleValueUnion {
    return StyleValueUnion{ .attributes = res };
}
const attributesParserBracketedUnion = attributesParserBracketed.convert(toAttributesUnion);

test "many_attributesUnionParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try many_attributesUnionParser.parse(a, "l:10");
    try testing.expectEqualDeep(&[1]AttributesUnion{AttributesUnion{ .lineWidth = .{ .reference = .normalized, .value = 10 } }}, r1.value.ok);

    const r2 = try many_attributesUnionParser.parse(a, "o  :  6");
    try testing.expectEqualDeep(&[1]AttributesUnion{AttributesUnion{ .lineOpacity = .{ .value = 6 } }}, r2.value.ok);

    const r3 = try many_attributesUnionParser.parse(a, "l:10 , o  :  6");
    try testing.expectEqualDeep(&[2]AttributesUnion{ AttributesUnion{ .lineWidth = .{ .reference = .normalized, .value = 10 } }, AttributesUnion{ .lineOpacity = .{ .value = 6 } } }, r3.value.ok);

    const r4 = try many_attributesUnionParser.parse(a, "dG  :  [ 2,3,10] 0");
    try testing.expectEqualDeep(&[1]AttributesUnion{AttributesUnion{ .lineDashing = .{ .reference = .global, .onOff = &[_]u16{ 2, 3, 10 }, .offset = 0 } }}, r4.value.ok);

    const r5 = try many_attributesUnionParser.parse(a, "l:10 ,dG  :  [ 2,3,10] 0, o  :  6");
    try testing.expectEqualDeep(&[3]AttributesUnion{ AttributesUnion{ .lineWidth = .{ .reference = .normalized, .value = 10 } }, AttributesUnion{ .lineDashing = .{ .reference = .global, .onOff = &[_]u16{ 2, 3, 10 }, .offset = 0 } }, AttributesUnion{ .lineOpacity = .{ .value = 6 } } }, r5.value.ok);

    const r6 = try many_attributesUnionParser.parse(a, "sh:circle, s:5");
    try testing.expectEqualDeep(&[2]AttributesUnion{ AttributesUnion{ .pointShape = .{ .value = .circle } }, AttributesUnion{ .pointSize = .{ .value = 5 } } }, r6.value.ok);
}

test "attributesParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try attributesParser.parse(a, "l:10");
    const styles1 = Attributes{
        .lineWidth = LineWidthType{ .reference = .normalized, .value = 10 },
        .lineColor = null,
        .lineOpacity = null,
        .lineCap = null,
        .lineJoin = null,
        .lineDashing = null,
    };
    try testing.expectEqual(styles1, r1.value.ok);

    const r2 = try attributesParser.parse(a, "l:10, o  :  6");
    const styles2 = Attributes{
        .lineWidth = LineWidthType{ .reference = .normalized, .value = 10 },
        .lineColor = null,
        .lineOpacity = LineOpacityType{ .value = 6 },
        .lineCap = null,
        .lineJoin = null,
        .lineDashing = null,
    };
    try testing.expectEqual(styles2, r2.value.ok);

    const r3 = try attributesParser.parse(a, "dG  :  [ 2,3,10] 0,l:10, o  :  6");
    const styles3 = Attributes{
        .lineWidth = LineWidthType{ .reference = .normalized, .value = 10 },
        .lineColor = null,
        .lineOpacity = LineOpacityType{ .value = 6 },
        .lineCap = null,
        .lineJoin = null,
        .lineDashing = LineDashingType{ .reference = .global, .onOff = &[_]u16{ 2, 3, 10 }, .offset = 0 },
    };
    try testing.expectEqualDeep(styles3, r3.value.ok);

    const r4 = try attributesParser.parse(a, "sh:circle, s:5");
    const styles4 = Attributes{
        .pointShape = PointShapeType{ .value = .circle },
        .pointSize = PointSizeType{ .value = 5 },
    };
    try testing.expectEqualDeep(styles4, r4.value.ok);
}

test "attributesParserBracketedUnion" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try attributesParserBracketedUnion.parse(a, "[l:10]");
    const styles1 = Attributes{
        .lineWidth = LineWidthType{ .reference = .normalized, .value = 10 },
        .lineColor = null,
        .lineOpacity = null,
        .lineCap = null,
        .lineJoin = null,
        .lineDashing = null,
    };
    const exp_value1 = StyleValueUnion{ .attributes = styles1 };
    try testing.expectEqual(exp_value1, r1.value.ok);

    const r2 = try attributesParserBracketedUnion.parse(a, "[l:10, o  :  6]");
    const styles2 = Attributes{
        .lineWidth = LineWidthType{ .reference = .normalized, .value = 10 },
        .lineColor = null,
        .lineOpacity = LineOpacityType{ .value = 6 },
        .lineCap = null,
        .lineJoin = null,
        .lineDashing = null,
    };
    const exp_value2 = StyleValueUnion{ .attributes = styles2 };
    try testing.expectEqual(exp_value2, r2.value.ok);

    const r3 = try attributesParserBracketedUnion.parse(a, "[dG  :  [ 2,3,10] 0,l:10, o  :  6]");
    const styles3 = Attributes{
        .lineWidth = LineWidthType{ .reference = .normalized, .value = 10 },
        .lineColor = null,
        .lineOpacity = LineOpacityType{ .value = 6 },
        .lineCap = null,
        .lineJoin = null,
        .lineDashing = LineDashingType{ .reference = .global, .onOff = &[_]u16{ 2, 3, 10 }, .offset = 0 },
    };
    const exp_value3 = StyleValueUnion{ .attributes = styles3 };
    try testing.expectEqualDeep(exp_value3, r3.value.ok);

    const r4 = try attributesParserBracketedUnion.parse(a, "[sh:circle, s:5]");
    const styles4 = Attributes{
        .pointShape = PointShapeType{ .value = .circle },
        .pointSize = PointSizeType{ .value = 5 },
    };
    const exp_value4 = StyleValueUnion{ .attributes = styles4 };
    try testing.expectEqual(exp_value4, r4.value.ok);

    const r5 = try attributesParserBracketedUnion.parse(a, "[c: red, o: 50, sh:square, s: 5]");
    const styles5 = Attributes{
        .lineColor = LineColorType{ .value = .red },
        .lineOpacity = LineOpacityType{ .value = 50 },
        .pointShape = PointShapeType{ .value = .square },
        .pointSize = PointSizeType{ .value = 5 },
    };
    const exp_value5 = StyleValueUnion{ .attributes = styles5 };
    try testing.expectEqual(exp_value5, r5.value.ok);
}

// poly2d sub-blocks: `line:[...] | none`, `fill:[...] | none`,
// `point:[...] | none` at the style-body level. Each body is the flat key
// syntax restricted to that block's keys; the `none` form collapses to the
// one field that turns the aspect off.
const lineBlockAttrUnionParser = mecha.oneOf(.{
    lineWidthUnionParser,
    lineSizeUnionParser,
    lineColorUnionParser,
    lineOpacityUnionParser,
    lineCapUnionParser,
    lineJoinUnionParser,
    lineDashingNullParser,
    lineDashingUnionParser,
});
const lineBlockAttrsParser = mecha.many(lineBlockAttrUnionParser, .{ .separator = attributeSeparatorParser }).convert(manyToAttributes);

const fillBlockAttrsParser = mecha.many(mecha.oneOf(.{
    fillColorUnionParser,
    fillOpacityUnionParser,
    fillNumUnionParser,
}), .{ .separator = attributeSeparatorParser }).convert(manyToAttributes);

const pointBlockAttrsParser = mecha.many(mecha.oneOf(.{
    pointNoneUnionParser,
    pointShapeUnionParser,
    pointSizeUnionParser,
    pointColorUnionParser,
    pointOpacityUnionParser,
}), .{ .separator = attributeSeparatorParser }).convert(manyToAttributes);

const lineNoneAttrsParser = mecha.string("none").convert(struct {
    fn toAttrs(_: std.mem.Allocator, _: []const u8) mecha.ConvertError!Attributes {
        return Attributes{ .lineWidth = LineWidthType{ .reference = .output, .value = 0 } };
    }
}.toAttrs);

const fillNoneAttrsParser = mecha.string("none").convert(struct {
    fn toAttrs(_: std.mem.Allocator, _: []const u8) mecha.ConvertError!Attributes {
        return Attributes{ .fillOpacity = FillOpacityType{ .value = 0 } };
    }
}.toAttrs);

const pointNoneAttrsParser = mecha.string("none").convert(struct {
    fn toAttrs(_: std.mem.Allocator, _: []const u8) mecha.ConvertError!Attributes {
        return Attributes{ .pointEnabled = false };
    }
}.toAttrs);

const lineBlockContentParser = mecha.oneOf(.{
    lineNoneAttrsParser,
    mecha.combine(.{ skipOpenRecBracket, common.skipWhitespace, lineBlockAttrsParser, skipCloseRecBracket }),
});

const fillBlockContentParser = mecha.oneOf(.{
    fillNoneAttrsParser,
    mecha.combine(.{ skipOpenRecBracket, common.skipWhitespace, fillBlockAttrsParser, skipCloseRecBracket }),
});

// A point block turns the markers on by being written at all, unless it says
// `none` itself; that keeps `point:[sh:square]` meaning "on, square markers"
// and `point:[none, sh:square]` meaning "off, but remember the shape".
const pointBlockContentParser = mecha.oneOf(.{
    pointNoneAttrsParser,
    mecha.combine(.{ skipOpenRecBracket, common.skipWhitespace, pointBlockAttrsParser, skipCloseRecBracket }).convert(struct {
        fn enableMarkers(_: std.mem.Allocator, res: anytype) mecha.ConvertError!Attributes {
            var attrs = res;
            if (attrs.pointEnabled == null) attrs.pointEnabled = true;
            return attrs;
        }
    }.enableMarkers),
});

const lineBlockParserRaw = mecha.combine(.{
    mecha.string("line").discard(),
    common.skipWhitespace,
    mecha.ascii.char(':').discard(),
    common.skipWhitespace,
    lineBlockContentParser,
});
const lineBlockParserRawP = @TypeOf(lineBlockParserRaw);
fn toLineBlockUnion(_: std.mem.Allocator, res: lineBlockParserRawP.T) mecha.ConvertError!StyleValueUnion {
    return StyleValueUnion{ .attributes = res };
}
const lineBlockUnionParser = lineBlockParserRaw.convert(toLineBlockUnion);

const fillBlockParserRaw = mecha.combine(.{
    mecha.string("fill").discard(),
    common.skipWhitespace,
    mecha.ascii.char(':').discard(),
    common.skipWhitespace,
    fillBlockContentParser,
});
const fillBlockParserRawP = @TypeOf(fillBlockParserRaw);
fn toFillBlockUnion(_: std.mem.Allocator, res: fillBlockParserRawP.T) mecha.ConvertError!StyleValueUnion {
    return StyleValueUnion{ .attributes = res };
}
const fillBlockUnionParser = fillBlockParserRaw.convert(toFillBlockUnion);

const pointBlockParserRaw = mecha.combine(.{
    mecha.string("point").discard(),
    common.skipWhitespace,
    mecha.ascii.char(':').discard(),
    common.skipWhitespace,
    pointBlockContentParser,
});
const pointBlockParserRawP = @TypeOf(pointBlockParserRaw);
fn toPointBlockUnion(_: std.mem.Allocator, res: pointBlockParserRawP.T) mecha.ConvertError!StyleValueUnion {
    return StyleValueUnion{ .attributes = res };
}
const pointBlockUnionParser = pointBlockParserRaw.convert(toPointBlockUnion);

const txtColorParserRaw = mecha.combine(.{
    mecha.oneOf(.{ mecha.string("color"), mecha.string("c") }).discard(),
    common.skipWhitespace,
    mecha.ascii.char(':').discard(),
    common.skipWhitespace,
    common.colorNameParserTyped,
});
const txtColorUnionParser = txtColorParserRaw.convert(struct {
    fn conv(_: std.mem.Allocator, res: common.ColorName) mecha.ConvertError!AttributesUnion {
        return AttributesUnion{ .txtColor = res };
    }
}.conv);

const txtSizeParserRaw = mecha.combine(.{
    mecha.oneOf(.{ mecha.string("size"), mecha.string("s") }).discard(),
    common.skipWhitespace,
    mecha.ascii.char(':').discard(),
    common.skipWhitespace,
    mecha.int(u16, .{}),
});
const txtSizeUnionParser = txtSizeParserRaw.convert(struct {
    fn conv(_: std.mem.Allocator, res: u16) mecha.ConvertError!AttributesUnion {
        return AttributesUnion{ .txtSize = res };
    }
}.conv);

const txtOpacityParserRaw = mecha.combine(.{
    mecha.oneOf(.{ mecha.string("opacity"), mecha.string("o") }).discard(),
    common.skipWhitespace,
    mecha.ascii.char(':').discard(),
    common.skipWhitespace,
    mecha.int(u8, .{}),
});
const txtOpacityUnionParser = txtOpacityParserRaw.convert(struct {
    fn conv(_: std.mem.Allocator, res: u8) mecha.ConvertError!AttributesUnion {
        return AttributesUnion{ .txtOpacity = res };
    }
}.conv);

const txtFontParserRaw = mecha.combine(.{
    mecha.oneOf(.{ mecha.string("font"), mecha.string("f") }).discard(),
    common.skipWhitespace,
    mecha.ascii.char(':').discard(),
    common.skipWhitespace,
    text.textValueParser,
});
const txtFontUnionParser = txtFontParserRaw.convert(struct {
    fn conv(_: std.mem.Allocator, res: []const u8) mecha.ConvertError!AttributesUnion {
        return AttributesUnion{ .txtFont = res };
    }
}.conv);

const txtBlockAttrsParser = mecha.many(mecha.oneOf(.{
    txtColorUnionParser,
    txtSizeUnionParser,
    txtOpacityUnionParser,
    txtFontUnionParser,
}), .{ .separator = attributeSeparatorParser, .min = 1 }).convert(manyToAttributes);

const txtNoneAttrsParser = mecha.string("none").convert(struct {
    fn toAttrs(_: std.mem.Allocator, _: []const u8) mecha.ConvertError!Attributes {
        return Attributes{ .txtEnabled = false };
    }
}.toAttrs);

const txtBlockContentParser = mecha.oneOf(.{
    txtNoneAttrsParser,
    mecha.combine(.{ skipOpenRecBracket, common.skipWhitespace, txtBlockAttrsParser, skipCloseRecBracket }).convert(struct {
        fn enableTxt(_: std.mem.Allocator, res: Attributes) mecha.ConvertError!Attributes {
            var attrs = res;
            attrs.txtEnabled = true;
            return attrs;
        }
    }.enableTxt),
});

const txtBlockParserRaw = mecha.combine(.{
    mecha.string("txt").discard(),
    common.skipWhitespace,
    mecha.ascii.char(':').discard(),
    common.skipWhitespace,
    txtBlockContentParser,
});
const txtBlockParserRawP = @TypeOf(txtBlockParserRaw);
fn toTxtBlockUnion(_: std.mem.Allocator, res: txtBlockParserRawP.T) mecha.ConvertError!StyleValueUnion {
    return StyleValueUnion{ .attributes = res };
}
const txtBlockUnionParser = txtBlockParserRaw.convert(toTxtBlockUnion);

const LegendAttrUnion = union(enum) {
    dx: u16,
    dy: u16,
    orientation: LegendOrientation,
    min: f64,
    max: f64,
    line: LegendLine,
    border: LegendLine,
    txt: LegendTxt,
};

pub fn defaultLegendTxtLocation(orientation: LegendOrientation) LegendOrientation {
    return switch (orientation) {
        .left => .left,
        .right => .right,
        .up => .up,
        .down => .down,
    };
}

pub fn legendTxtLocationFits(orientation: LegendOrientation, location: LegendOrientation) bool {
    return switch (orientation) {
        .left, .right => location == .left or location == .right,
        .up, .down => location == .up or location == .down,
    };
}

const legendDxParserRaw = mecha.combine(.{
    mecha.oneOf(.{ mecha.string("dimx"), mecha.string("dx") }).discard(),
    common.skipWhitespace,
    mecha.ascii.char(':').discard(),
    common.skipWhitespace,
    mecha.int(u16, .{}),
});
const legendDxUnionParser = legendDxParserRaw.convert(struct {
    fn conv(_: std.mem.Allocator, res: u16) mecha.ConvertError!LegendAttrUnion {
        return LegendAttrUnion{ .dx = res };
    }
}.conv);

const legendDyParserRaw = mecha.combine(.{
    mecha.oneOf(.{ mecha.string("dimy"), mecha.string("dy") }).discard(),
    common.skipWhitespace,
    mecha.ascii.char(':').discard(),
    common.skipWhitespace,
    mecha.int(u16, .{}),
});
const legendDyUnionParser = legendDyParserRaw.convert(struct {
    fn conv(_: std.mem.Allocator, res: u16) mecha.ConvertError!LegendAttrUnion {
        return LegendAttrUnion{ .dy = res };
    }
}.conv);

const legendOrientationValueParser = mecha.oneOf(.{
    mecha.string("left").convert(struct {
        fn conv(_: std.mem.Allocator, _: []const u8) mecha.ConvertError!LegendOrientation {
            return .left;
        }
    }.conv),
    mecha.string("right").convert(struct {
        fn conv(_: std.mem.Allocator, _: []const u8) mecha.ConvertError!LegendOrientation {
            return .right;
        }
    }.conv),
    mecha.string("up").convert(struct {
        fn conv(_: std.mem.Allocator, _: []const u8) mecha.ConvertError!LegendOrientation {
            return .up;
        }
    }.conv),
    mecha.string("down").convert(struct {
        fn conv(_: std.mem.Allocator, _: []const u8) mecha.ConvertError!LegendOrientation {
            return .down;
        }
    }.conv),
});

const legendOrientationParserRaw = mecha.combine(.{
    mecha.oneOf(.{ mecha.string("orientation"), mecha.string("o") }).discard(),
    common.skipWhitespace,
    mecha.ascii.char(':').discard(),
    common.skipWhitespace,
    legendOrientationValueParser,
});
const legendOrientationUnionParser = legendOrientationParserRaw.convert(struct {
    fn conv(_: std.mem.Allocator, res: LegendOrientation) mecha.ConvertError!LegendAttrUnion {
        return LegendAttrUnion{ .orientation = res };
    }
}.conv);

const legendMinParserRaw = mecha.combine(.{
    mecha.string("min").discard(),
    common.skipWhitespace,
    mecha.ascii.char(':').discard(),
    common.skipWhitespace,
    inputs.floatParser,
});
const legendMinUnionParser = legendMinParserRaw.convert(struct {
    fn conv(_: std.mem.Allocator, res: f64) mecha.ConvertError!LegendAttrUnion {
        return LegendAttrUnion{ .min = res };
    }
}.conv);

const legendMaxParserRaw = mecha.combine(.{
    mecha.string("max").discard(),
    common.skipWhitespace,
    mecha.ascii.char(':').discard(),
    common.skipWhitespace,
    inputs.floatParser,
});
const legendMaxUnionParser = legendMaxParserRaw.convert(struct {
    fn conv(_: std.mem.Allocator, res: f64) mecha.ConvertError!LegendAttrUnion {
        return LegendAttrUnion{ .max = res };
    }
}.conv);

fn lineAttrsToLegendLine(attrs: Attributes) LegendLine {
    return .{
        .lineWidth = attrs.lineWidth,
        .lineColor = attrs.lineColor,
        .lineOpacity = attrs.lineOpacity,
        .lineCap = attrs.lineCap,
        .lineJoin = attrs.lineJoin,
        .lineDashing = attrs.lineDashing,
        .spacing = attrs.spacing,
    };
}

const legendLineBlockAttrsParser = lineBlockAttrsParser.convert(struct {
    fn conv(_: std.mem.Allocator, attrs: Attributes) mecha.ConvertError!LegendLine {
        return lineAttrsToLegendLine(attrs);
    }
}.conv);
// In `border`, `w`/`width` is the frame thickness and `s`/`spacing` is the
// gap between the frame and its contents (unlike `line`, where `s` is the
// line thickness).
const legendBorderAttrUnionParser = mecha.oneOf(.{
    lineWidthWUnionParser,
    lineWidthUnionParser,
    legendSpacingUnionParser,
    lineColorUnionParser,
    lineOpacityUnionParser,
    lineCapUnionParser,
    lineJoinUnionParser,
    lineDashingNullParser,
    lineDashingUnionParser,
});
const legendBorderBlockAttrsParser = mecha.many(legendBorderAttrUnionParser, .{ .separator = attributeSeparatorParser }).convert(manyToAttributes).convert(struct {
    fn conv(_: std.mem.Allocator, attrs: Attributes) mecha.ConvertError!LegendLine {
        return lineAttrsToLegendLine(attrs);
    }
}.conv);

const legendLineNoneContentParser = mecha.string("none").convert(struct {
    fn conv(_: std.mem.Allocator, _: []const u8) mecha.ConvertError!LegendLine {
        return .{ .lineWidth = LineWidthType{ .reference = .output, .value = 0 } };
    }
}.conv);

const legendLineContentParser = mecha.oneOf(.{
    legendLineNoneContentParser,
    mecha.combine(.{ skipOpenRecBracket, common.skipWhitespace, legendLineBlockAttrsParser, skipCloseRecBracket }),
});
const legendBorderContentParser = mecha.oneOf(.{
    legendLineNoneContentParser,
    mecha.combine(.{ skipOpenRecBracket, common.skipWhitespace, legendBorderBlockAttrsParser, skipCloseRecBracket }),
});

const legendLineParserRaw = mecha.combine(.{
    mecha.string("line").discard(),
    common.skipWhitespace,
    mecha.ascii.char(':').discard(),
    common.skipWhitespace,
    legendLineContentParser,
});
const legendLineUnionParser = legendLineParserRaw.convert(struct {
    fn conv(_: std.mem.Allocator, res: LegendLine) mecha.ConvertError!LegendAttrUnion {
        return LegendAttrUnion{ .line = res };
    }
}.conv);

const legendBorderParserRaw = mecha.combine(.{
    mecha.string("border").discard(),
    common.skipWhitespace,
    mecha.ascii.char(':').discard(),
    common.skipWhitespace,
    legendBorderContentParser,
});
const legendBorderUnionParser = legendBorderParserRaw.convert(struct {
    fn conv(_: std.mem.Allocator, res: LegendLine) mecha.ConvertError!LegendAttrUnion {
        return LegendAttrUnion{ .border = res };
    }
}.conv);

const LegendTxtAttrUnion = union(enum) {
    color: common.ColorName,
    size: u16,
    opacity: u8,
    font: []const u8,
    location: LegendOrientation,
};

const legendTxtOpacityParserRaw = mecha.combine(.{
    mecha.string("opacity").discard(),
    common.skipWhitespace,
    mecha.ascii.char(':').discard(),
    common.skipWhitespace,
    mecha.int(u8, .{}),
});
const legendTxtLocationParserRaw = mecha.combine(.{
    mecha.oneOf(.{ mecha.string("location"), mecha.string("o") }).discard(),
    common.skipWhitespace,
    mecha.ascii.char(':').discard(),
    common.skipWhitespace,
    legendOrientationValueParser,
});

const legendTxtAttrUnionParser = mecha.oneOf(.{
    legendTxtOpacityParserRaw.convert(struct {
        fn conv(_: std.mem.Allocator, res: u8) mecha.ConvertError!LegendTxtAttrUnion {
            return LegendTxtAttrUnion{ .opacity = try validateOpacity(res) };
        }
    }.conv),
    legendTxtLocationParserRaw.convert(struct {
        fn conv(_: std.mem.Allocator, res: LegendOrientation) mecha.ConvertError!LegendTxtAttrUnion {
            return LegendTxtAttrUnion{ .location = res };
        }
    }.conv),
    txtColorParserRaw.convert(struct {
        fn conv(_: std.mem.Allocator, res: common.ColorName) mecha.ConvertError!LegendTxtAttrUnion {
            return LegendTxtAttrUnion{ .color = res };
        }
    }.conv),
    txtSizeParserRaw.convert(struct {
        fn conv(_: std.mem.Allocator, res: u16) mecha.ConvertError!LegendTxtAttrUnion {
            return LegendTxtAttrUnion{ .size = res };
        }
    }.conv),
    txtFontParserRaw.convert(struct {
        fn conv(_: std.mem.Allocator, res: []const u8) mecha.ConvertError!LegendTxtAttrUnion {
            return LegendTxtAttrUnion{ .font = res };
        }
    }.conv),
});

fn manyToLegendTxt(arena: std.mem.Allocator, fields: []LegendTxtAttrUnion) mecha.ConvertError!LegendTxt {
    var res = LegendTxt{ .enabled = true };
    for (fields) |field| switch (field) {
        .color => |v| res.color = v,
        .size => |v| res.size = v,
        .opacity => |v| res.opacity = v,
        .font => |v| res.font = v,
        .location => |v| res.location = v,
    };
    arena.free(fields);
    return res;
}

const legendTxtBlockAttrsParser = mecha.many(legendTxtAttrUnionParser, .{ .separator = attributeSeparatorParser, .min = 1 }).convert(manyToLegendTxt);

const legendTxtContentParser = mecha.oneOf(.{
    mecha.string("none").convert(struct {
        fn conv(_: std.mem.Allocator, _: []const u8) mecha.ConvertError!LegendTxt {
            return .{ .enabled = false };
        }
    }.conv),
    mecha.combine(.{ skipOpenRecBracket, common.skipWhitespace, legendTxtBlockAttrsParser, skipCloseRecBracket }),
});

const legendTxtParserRaw = mecha.combine(.{
    mecha.string("txt").discard(),
    common.skipWhitespace,
    mecha.ascii.char(':').discard(),
    common.skipWhitespace,
    legendTxtContentParser,
});
const legendTxtUnionParser = legendTxtParserRaw.convert(struct {
    fn conv(_: std.mem.Allocator, res: LegendTxt) mecha.ConvertError!LegendAttrUnion {
        return LegendAttrUnion{ .txt = res };
    }
}.conv);

const legendAttrUnionParser = mecha.oneOf(.{
    legendDxUnionParser,
    legendDyUnionParser,
    legendOrientationUnionParser,
    legendMinUnionParser,
    legendMaxUnionParser,
    legendLineUnionParser,
    legendBorderUnionParser,
    legendTxtUnionParser,
});
const legendAttrsParser = mecha.many(legendAttrUnionParser, .{ .collect = true, .min = 1, .separator = mecha.oneOf(.{ common.skipComma, common.skipWhitespace }) });
fn manyToLegend(arena: std.mem.Allocator, fields: []LegendAttrUnion) mecha.ConvertError!LegendStyle {
    var res = LegendStyle{ .enabled = true };
    for (fields) |field| switch (field) {
        .dx => |v| res.dx = v,
        .dy => |v| res.dy = v,
        .orientation => |v| res.orientation = v,
        .min => |v| res.min = v,
        .max => |v| res.max = v,
        .line => |v| res.line = v,
        .border => |v| res.border = v,
        .txt => |v| res.txt = v,
    };
    arena.free(fields);
    if (res.orientation) |o| {
        if (res.txt) |t| {
            if (t.location) |loc| {
                if (!legendTxtLocationFits(o, loc)) return error.ConversionFailed;
            }
        }
    }
    return res;
}
const legendBlockAttrsParser = legendAttrsParser.convert(manyToLegend);

const legendNoneParser = mecha.string("none").convert(struct {
    fn conv(_: std.mem.Allocator, _: []const u8) mecha.ConvertError!LegendStyle {
        return LegendStyle{ .enabled = false };
    }
}.conv);

const legendContentParser = mecha.oneOf(.{
    legendNoneParser,
    mecha.combine(.{ skipOpenRecBracket, common.skipWhitespace, legendBlockAttrsParser, skipCloseRecBracket }),
});

const legendBlockParserRaw = mecha.combine(.{
    mecha.string("legend").discard(),
    common.skipWhitespace,
    mecha.ascii.char(':').discard(),
    common.skipWhitespace,
    legendContentParser,
});
const legendBlockParserRawP = @TypeOf(legendBlockParserRaw);
fn toLegendBlockUnion(_: std.mem.Allocator, res: legendBlockParserRawP.T) mecha.ConvertError!StyleValueUnion {
    return StyleValueUnion{ .attributes = Attributes{ .legend = res } };
}
const legendBlockUnionParser = legendBlockParserRaw.convert(toLegendBlockUnion);

const m2dModeValueParser = mecha.oneOf(.{
    mecha.string("grid").convert(struct {
        fn conv(_: std.mem.Allocator, _: []const u8) mecha.ConvertError!M2dMode {
            return .grid;
        }
    }.conv),
    mecha.string("contour").convert(struct {
        fn conv(_: std.mem.Allocator, _: []const u8) mecha.ConvertError!M2dMode {
            return .contour;
        }
    }.conv),
});
const m2dModeBlockParserRaw = mecha.combine(.{
    mecha.string("mode").discard(),
    common.skipWhitespace,
    mecha.ascii.char(':').discard(),
    common.skipWhitespace,
    m2dModeValueParser,
});
const m2dModeBlockUnionParser = m2dModeBlockParserRaw.convert(struct {
    fn conv(_: std.mem.Allocator, res: M2dMode) mecha.ConvertError!StyleValueUnion {
        return StyleValueUnion{ .attributes = Attributes{ .mode = res } };
    }
}.conv);

const ContourTxtAttrUnion = union(enum) {
    color: common.ColorName,
    size: u16,
    opacity: u8,
    font: []const u8,
    clocks: []const ContourClock,
};

const contourClockItemRaw = mecha.combine(.{
    mecha.int(u8, .{}),
    mecha.opt(mecha.oneOf(.{ mecha.ascii.char('u'), mecha.ascii.char('d') })),
});

const contourClockItemParser = contourClockItemRaw.convert(struct {
    fn conv(_: std.mem.Allocator, res: @TypeOf(contourClockItemRaw).T) mecha.ConvertError!ContourClock {
        const hour = res[0];
        if (hour < 1 or hour > 12) return error.ConversionFailed;
        const side: ContourLabelSide = if (res[1]) |suffix| switch (suffix) {
            'u' => .up,
            'd' => .down,
            else => return error.ConversionFailed,
        } else .up;
        return ContourClock{ .hour = hour, .side = side };
    }
}.conv);

const contourClockListParser = mecha.combine(.{
    mecha.string("[").discard(),
    common.skipWhitespace,
    contourClockItemParser.many(.{
        .collect = true,
        .min = 1,
        .separator = mecha.combine(.{ common.skipWhitespace, mecha.ascii.char(',').discard(), common.skipWhitespace }).discard(),
    }),
    common.skipWhitespace,
    mecha.string("]").discard(),
});

const contourClocksParserRaw = mecha.combine(.{
    mecha.string("o").discard(),
    common.skipWhitespace,
    mecha.ascii.char(':').discard(),
    common.skipWhitespace,
    mecha.oneOf(.{
        contourClockListParser,
        contourClockItemParser.convert(struct {
            fn conv(allocator: std.mem.Allocator, c: ContourClock) mecha.ConvertError![]ContourClock {
                return allocator.dupe(ContourClock, &.{c});
            }
        }.conv),
    }),
});

const contourTxtAttrUnionParser = mecha.oneOf(.{
    contourClocksParserRaw.convert(struct {
        fn conv(_: std.mem.Allocator, res: @TypeOf(contourClocksParserRaw).T) mecha.ConvertError!ContourTxtAttrUnion {
            return ContourTxtAttrUnion{ .clocks = res };
        }
    }.conv),
    txtColorParserRaw.convert(struct {
        fn conv(_: std.mem.Allocator, res: common.ColorName) mecha.ConvertError!ContourTxtAttrUnion {
            return ContourTxtAttrUnion{ .color = res };
        }
    }.conv),
    txtSizeParserRaw.convert(struct {
        fn conv(_: std.mem.Allocator, res: u16) mecha.ConvertError!ContourTxtAttrUnion {
            return ContourTxtAttrUnion{ .size = res };
        }
    }.conv),
    legendTxtOpacityParserRaw.convert(struct {
        fn conv(_: std.mem.Allocator, res: u8) mecha.ConvertError!ContourTxtAttrUnion {
            return ContourTxtAttrUnion{ .opacity = try validateOpacity(res) };
        }
    }.conv),
    txtFontParserRaw.convert(struct {
        fn conv(_: std.mem.Allocator, res: []const u8) mecha.ConvertError!ContourTxtAttrUnion {
            return ContourTxtAttrUnion{ .font = res };
        }
    }.conv),
});

fn manyToContourTxt(arena: std.mem.Allocator, fields: []ContourTxtAttrUnion) mecha.ConvertError!ContourTxt {
    var res = ContourTxt{ .enabled = true };
    for (fields) |field| switch (field) {
        .color => |v| res.color = v,
        .size => |v| res.size = v,
        .opacity => |v| res.opacity = v,
        .font => |v| res.font = v,
        .clocks => |v| res.clocks = v,
    };
    arena.free(fields);
    return res;
}

const contourTxtBlockAttrsParser = mecha.many(contourTxtAttrUnionParser, .{ .separator = attributeSeparatorParser, .min = 1 }).convert(manyToContourTxt);

const contourTxtContentParser = mecha.oneOf(.{
    mecha.string("none").convert(struct {
        fn conv(_: std.mem.Allocator, _: []const u8) mecha.ConvertError!ContourTxt {
            return .{ .enabled = false };
        }
    }.conv),
    mecha.combine(.{ skipOpenRecBracket, common.skipWhitespace, contourTxtBlockAttrsParser, skipCloseRecBracket }),
});

const contourTxtParserRaw = mecha.combine(.{
    mecha.string("txt").discard(),
    common.skipWhitespace,
    mecha.ascii.char(':').discard(),
    common.skipWhitespace,
    contourTxtContentParser,
});

const ContourAttrUnion = union(enum) {
    n: u8,
    color: common.ColorName,
    width: u16,
    txt: ContourTxt,
    fill: ContourFill,
};

const contourNParserRaw = mecha.combine(.{
    mecha.string("n").discard(),
    common.skipWhitespace,
    mecha.ascii.char(':').discard(),
    common.skipWhitespace,
    mecha.int(u8, .{}),
});

const contourFillValueParser = mecha.oneOf(.{
    mecha.string("none").convert(struct {
        fn conv(_: std.mem.Allocator, _: []const u8) mecha.ConvertError!ContourFill {
            return .none;
        }
    }.conv),
    mecha.string("on").convert(struct {
        fn conv(_: std.mem.Allocator, _: []const u8) mecha.ConvertError!ContourFill {
            return .on;
        }
    }.conv),
});
const contourFillParserRaw = mecha.combine(.{
    mecha.string("fill").discard(),
    common.skipWhitespace,
    mecha.ascii.char(':').discard(),
    common.skipWhitespace,
    contourFillValueParser,
});

const contourAttrUnionParser = mecha.oneOf(.{
    contourNParserRaw.convert(struct {
        fn conv(_: std.mem.Allocator, res: u8) mecha.ConvertError!ContourAttrUnion {
            if (res < 1) return error.ConversionFailed;
            return ContourAttrUnion{ .n = res };
        }
    }.conv),
    lineWidthWParserRaw.convert(struct {
        fn conv(_: std.mem.Allocator, res: u16) mecha.ConvertError!ContourAttrUnion {
            return ContourAttrUnion{ .width = res };
        }
    }.conv),
    txtColorParserRaw.convert(struct {
        fn conv(_: std.mem.Allocator, res: common.ColorName) mecha.ConvertError!ContourAttrUnion {
            return ContourAttrUnion{ .color = res };
        }
    }.conv),
    contourTxtParserRaw.convert(struct {
        fn conv(_: std.mem.Allocator, res: ContourTxt) mecha.ConvertError!ContourAttrUnion {
            return ContourAttrUnion{ .txt = res };
        }
    }.conv),
    contourFillParserRaw.convert(struct {
        fn conv(_: std.mem.Allocator, res: ContourFill) mecha.ConvertError!ContourAttrUnion {
            return ContourAttrUnion{ .fill = res };
        }
    }.conv),
});

fn manyToContourLines(arena: std.mem.Allocator, fields: []ContourAttrUnion) mecha.ConvertError!ContourLines {
    var res = ContourLines{};
    for (fields) |field| switch (field) {
        .n => |v| res.n = v,
        .color => |v| res.color = v,
        .width => |v| res.width = v,
        .txt => |v| res.txt = v,
        .fill => |v| res.fill = v,
    };
    arena.free(fields);
    return res;
}

const contourLinesBlockAttrsParser = mecha.many(contourAttrUnionParser, .{ .separator = attributeSeparatorParser, .min = 1 }).convert(manyToContourLines);

const contourLinesContentParser = mecha.combine(.{ skipOpenRecBracket, common.skipWhitespace, contourLinesBlockAttrsParser, skipCloseRecBracket });

const contourLinesBlockParserRaw = mecha.combine(.{
    mecha.string("lines").discard(),
    common.skipWhitespace,
    mecha.ascii.char(':').discard(),
    common.skipWhitespace,
    contourLinesContentParser,
});
const contourLinesBlockUnionParser = contourLinesBlockParserRaw.convert(struct {
    fn conv(_: std.mem.Allocator, res: ContourLines) mecha.ConvertError!StyleValueUnion {
        return StyleValueUnion{ .attributes = Attributes{ .lines = res } };
    }
}.conv);

//Style parser
const styleValueUnionParser = mecha.oneOf(.{
    styleTypeUnionParser,
    coordinateTypeUnionParser,
    coordinateOrientationUnionParser,
    plotStepsUnionParser,
    lineBlockUnionParser,
    fillBlockUnionParser,
    pointBlockUnionParser,
    txtBlockUnionParser,
    legendBlockUnionParser,
    m2dModeBlockUnionParser,
    contourLinesBlockUnionParser,
    attributesParserBracketedUnion,
});
// Between body fields either a comma or plain whitespace separates them, so
// both `vec2d polar` and `line:[...], fill:[...]` read as one run.
const many_styleValueUnionParser = mecha.many(styleValueUnionParser, .{ .separator = mecha.oneOf(.{ common.skipComma, common.skipWhitespace }) });

/// Copies every set field of `src` over `dst`; the fields `src` leaves null
/// keep what `dst` already had. Sub-blocks of one body arrive as separate
/// attribute sets and inheritance arrives as an override, and both have to
/// accumulate field for field rather than replace the whole struct.
fn mergeLegendLine(dst: *?LegendLine, src: ?LegendLine) void {
    if (src) |s| {
        if (dst.*) |*d| {
            if (s.lineWidth) |v| d.lineWidth = v;
            if (s.lineColor) |v| d.lineColor = v;
            if (s.lineOpacity) |v| d.lineOpacity = v;
            if (s.lineCap) |v| d.lineCap = v;
            if (s.lineJoin) |v| d.lineJoin = v;
            if (s.lineDashing) |v| d.lineDashing = v;
            if (s.spacing) |v| d.spacing = v;
        } else {
            dst.* = s;
        }
    }
}

fn mergeLegendTxt(dst: *?LegendTxt, src: ?LegendTxt) void {
    if (src) |s| {
        if (dst.*) |*d| {
            if (s.enabled) |v| d.enabled = v;
            if (s.color) |v| d.color = v;
            if (s.size) |v| d.size = v;
            if (s.opacity) |v| d.opacity = v;
            if (s.font) |v| d.font = v;
            if (s.location) |v| d.location = v;
        } else {
            dst.* = s;
        }
    }
}

fn mergeContourTxt(dst: *?ContourTxt, src: ?ContourTxt) void {
    if (src) |s| {
        if (dst.*) |*d| {
            if (s.enabled) |v| d.enabled = v;
            if (s.color) |v| d.color = v;
            if (s.size) |v| d.size = v;
            if (s.opacity) |v| d.opacity = v;
            if (s.font) |v| d.font = v;
            if (s.clocks) |v| d.clocks = v;
        } else {
            dst.* = s;
        }
    }
}

fn mergeContourLines(dst: *?ContourLines, src: ?ContourLines) void {
    if (src) |s| {
        if (dst.*) |*d| {
            if (s.n) |v| d.n = v;
            if (s.color) |v| d.color = v;
            if (s.width) |v| d.width = v;
            if (s.fill) |v| d.fill = v;
            mergeContourTxt(&d.txt, s.txt);
        } else {
            dst.* = s;
        }
    }
}

fn mergeAttributes(dst: *Attributes, src: Attributes) void {
    if (src.lineWidth) |v| dst.lineWidth = v;
    if (src.lineColor) |v| dst.lineColor = v;
    if (src.lineOpacity) |v| dst.lineOpacity = v;
    if (src.lineCap) |v| dst.lineCap = v;
    if (src.lineJoin) |v| dst.lineJoin = v;
    if (src.lineDashing) |v| dst.lineDashing = v;
    if (src.pointShape) |v| dst.pointShape = v;
    if (src.pointSize) |v| dst.pointSize = v;
    if (src.fillColor) |v| dst.fillColor = v;
    if (src.fillOpacity) |v| dst.fillOpacity = v;
    if (src.fillNum) |v| dst.fillNum = v;
    if (src.pointColor) |v| dst.pointColor = v;
    if (src.pointOpacity) |v| dst.pointOpacity = v;
    if (src.pointEnabled) |v| dst.pointEnabled = v;
    if (src.txtEnabled) |v| dst.txtEnabled = v;
    if (src.txtColor) |v| dst.txtColor = v;
    if (src.txtSize) |v| dst.txtSize = v;
    if (src.txtOpacity) |v| dst.txtOpacity = v;
    if (src.spacing) |v| dst.spacing = v;
    if (src.mode) |v| dst.mode = v;
    mergeContourLines(&dst.lines, src.lines);
    if (src.txtFont) |v| dst.txtFont = v;
    if (src.legend) |sl| {
        if (!sl.enabled) {
            dst.legend = LegendStyle{ .enabled = false, .defaulted = false };
        } else if (dst.legend) |*dl| {
            if (dl.enabled) {
                if (sl.dx) |v| dl.dx = v;
                if (sl.dy) |v| dl.dy = v;
                if (sl.orientation) |v| dl.orientation = v;
                if (sl.min) |v| dl.min = v;
                if (sl.max) |v| dl.max = v;
                mergeLegendLine(&dl.line, sl.line);
                mergeLegendLine(&dl.border, sl.border);
                mergeLegendTxt(&dl.txt, sl.txt);
            } else {
                dl.* = sl;
            }
        } else {
            dst.legend = sl;
        }
    }
}

fn mergeStyleAttributes(style_value: *StyleValue, attrs: Attributes) void {
    if (attributesEmpty(attrs)) return;
    var merged = style_value.attributes orelse Attributes{};
    mergeAttributes(&merged, attrs);
    style_value.attributes = merged;
}

fn manyToStyleValue(arena: std.mem.Allocator, fields: []StyleValueUnion) mecha.ConvertError!StyleValue {
    var res = StyleValue{};
    for (fields) |field| switch (field) {
        .styleType => |f| res.styleType = f,
        .coordinateSystem => |f| res.coordinateSystem = f,
        .coordinateOrientation => |f| res.coordinateOrientation = f,
        .plotSteps => |f| res.plotSteps = f,
        .attributes => |f| mergeStyleAttributes(&res, f),
    };

    arena.free(fields);
    return res;
}
const styleValueParser = many_styleValueUnionParser.convert(manyToStyleValue);

test "styleValueParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r0 = try styleValueParser.parse(a, "vec2d polar");
    const exp_value0 = StyleValue{
        .styleType = .vec2d,
        .coordinateSystem = .polar,
    };
    try testing.expectEqual(exp_value0, r0.value.ok);

    const r1 = try styleValueParser.parse(a, "vec2d [l:10, o  :  6]");
    const styles1 = Attributes{
        .lineWidth = LineWidthType{ .reference = .normalized, .value = 10 },
        .lineColor = null,
        .lineOpacity = LineOpacityType{ .value = 6 },
        .lineCap = null,
        .lineJoin = null,
        .lineDashing = null,
    };
    const exp_value1 = StyleValue{
        .styleType = .vec2d,
        .attributes = styles1,
    };
    try testing.expectEqual(exp_value1, r1.value.ok);

    const r2 = try styleValueParser.parse(a, "vec2d  [l:10, o  :  6]");
    const styles2 = Attributes{
        .lineWidth = LineWidthType{ .reference = .normalized, .value = 10 },
        .lineColor = null,
        .lineOpacity = LineOpacityType{ .value = 6 },
        .lineCap = null,
        .lineJoin = null,
        .lineDashing = null,
    };
    const exp_value2 = StyleValue{
        .styleType = .vec2d,
        .attributes = styles2,
    };
    try testing.expectEqual(exp_value2, r2.value.ok);

    const r3 = try styleValueParser.parse(a, "vec2d polar [dG  :  [ 2,3,10] 0,l:10, o  :  6]");
    const styles3 = Attributes{
        .lineWidth = LineWidthType{ .reference = .normalized, .value = 10 },
        .lineColor = null,
        .lineOpacity = LineOpacityType{ .value = 6 },
        .lineCap = null,
        .lineJoin = null,
        .lineDashing = LineDashingType{ .reference = .global, .onOff = &[_]u16{ 2, 3, 10 }, .offset = 0 },
    };
    const exp_value3 = StyleValue{
        .styleType = .vec2d,
        .coordinateSystem = .polar,
        .attributes = styles3,
    };
    try testing.expectEqualDeep(exp_value3, r3.value.ok);

    const r4 = try styleValueParser.parse(a, "pt2d [sh:square, s:5]");
    const styles4 = Attributes{
        .pointShape = PointShapeType{ .value = .square },
        .pointSize = PointSizeType{ .value = 5 },
    };
    const exp_value4 = StyleValue{
        .styleType = .pt2d,
        .attributes = styles4,
    };
    try testing.expectEqualDeep(exp_value4, r4.value.ok);

    const r5 = try styleValueParser.parse(a, "poly2d line:[l:10, c:red] fill:[c:blue, o:40] point:[sh:square, s:8]");
    const exp_value5 = StyleValue{
        .styleType = .poly2d,
        .attributes = Attributes{
            .lineWidth = LineWidthType{ .reference = .normalized, .value = 10 },
            .lineColor = LineColorType{ .value = .red },
            .fillColor = FillColorType{ .value = .blue },
            .fillOpacity = FillOpacityType{ .value = 40 },
            .pointShape = PointShapeType{ .value = .square },
            .pointSize = PointSizeType{ .value = 8 },
            .pointEnabled = true,
        },
    };
    try testing.expectEqualDeep(exp_value5, r5.value.ok);

    // The three `none` forms each turn exactly one aspect off.
    const r6 = try styleValueParser.parse(a, "poly2d line:none fill:none point:none");
    const exp_value6 = StyleValue{
        .styleType = .poly2d,
        .attributes = Attributes{
            .lineWidth = LineWidthType{ .reference = .output, .value = 0 },
            .fillOpacity = FillOpacityType{ .value = 0 },
            .pointEnabled = false,
        },
    };
    try testing.expectEqualDeep(exp_value6, r6.value.ok);

    // `none` inside a point block keeps the marker fields set next to it.
    const r7 = try styleValueParser.parse(a, "poly2d point:[none, c:red, sh:square]");
    const exp_value7 = StyleValue{
        .styleType = .poly2d,
        .attributes = Attributes{
            .pointShape = PointShapeType{ .value = .square },
            .pointColor = LineColorType{ .value = .red },
            .pointEnabled = false,
        },
    };
    try testing.expectEqualDeep(exp_value7, r7.value.ok);

    // A flat list and a sub-block in one body have to accumulate, not
    // overwrite each other.
    const r8 = try styleValueParser.parse(a, "poly2d [l:10] fill:[c:red]");
    const exp_value8 = StyleValue{
        .styleType = .poly2d,
        .attributes = Attributes{
            .lineWidth = LineWidthType{ .reference = .normalized, .value = 10 },
            .fillColor = FillColorType{ .value = .red },
        },
    };
    try testing.expectEqualDeep(exp_value8, r8.value.ok);
}

test "poly2d opacity blocks enforce percentage range" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const valid = try styleValueParser.parse(a, "poly2d [o:0] line:[o:100] fill:[o:0] point:[o:100]");
    try testing.expect(valid.value == .ok);
    try testing.expectEqual(@as(u8, 100), valid.value.ok.attributes.?.lineOpacity.?.value);
    try testing.expectEqual(@as(u8, 0), valid.value.ok.attributes.?.fillOpacity.?.value);
    try testing.expectEqual(@as(u8, 100), valid.value.ok.attributes.?.pointOpacity.?.value);

    for ([_][]const u8{
        "poly2d [o:101]",
        "poly2d line:[o:101]",
        "poly2d fill:[o:101]",
        "poly2d point:[o:101]",
        "poly2d line:[o:255]",
        "poly2d fill:[o:255]",
        "poly2d point:[o:255]",
        "poly2d line:[o:-1]",
        "poly2d fill:[o:256]",
        "poly2d point:[o:999999]",
    }) |input| {
        const invalid = try styleValueParser.parse(a, input);
        try testing.expect(invalid.value == .err or invalid.index != input.len);
    }
    // Every opacity block rejects out-of-range values.
}

const bodyParser = mecha.combine(.{ common.skipOpenBrace, many_styleValueUnionParser, common.skipCloseBrace });
const styleParserRaw = mecha.combine(.{
    styleNumberParserRaw,
    mecha.opt(mecha.ascii.char(':').discard()),
    common.skipWhitespace,
    mecha.opt(common.lineStyleRefParser),
    common.skipWhitespace,
    mecha.opt(bodyParser),
});
const styleParserRawP = @TypeOf(styleParserRaw);
fn toStyle(_: std.mem.Allocator, res: styleParserRawP.T) mecha.ConvertError!Style {
    const styleNumber = res[0];
    const baseStyle = res[2];
    const body = res[3];

    var styleValue = StyleValue{};
    if (baseStyle) |bs| {
        styleValue.baseStyle = bs;
    }
    if (body) |b| {
        for (b) |field| switch (field) {
            .styleType => |f| styleValue.styleType = f,
            .coordinateSystem => |f| styleValue.coordinateSystem = f,
            .coordinateOrientation => |f| styleValue.coordinateOrientation = f,
            .plotSteps => |f| styleValue.plotSteps = f,
            .attributes => |f| mergeStyleAttributes(&styleValue, f),
        };
    }
    return Style{ .styleNumber = styleNumber, .styleValue = styleValue };
}
pub const styleParser = styleParserRaw.convert(toStyle);

pub const pointStyleOffset: u8 = 128;
pub const PointStyleDefinition = struct {
    styleNumber: u8,
    styleValue: StyleValue,
};

const pointStyleNumberParserRaw =
    mecha.combine(.{ common.skipWhitespace, mecha.ascii.char('p').discard(), mecha.ascii.range('0', '9').many(.{ .collect = false, .min = 1, .max = 2 }).asStr().convert(mecha.toInt(u8, 10)) });
const pointStyleParserRaw = mecha.combine(.{
    pointStyleNumberParserRaw,
    mecha.opt(mecha.ascii.char(':').discard()),
    common.skipWhitespace,
    mecha.opt(common.pointStyleRefParser),
    common.skipWhitespace,
    mecha.opt(bodyParser),
});
const pointStyleParserRawP = @TypeOf(pointStyleParserRaw);
fn toPointStyle(_: std.mem.Allocator, res: pointStyleParserRawP.T) mecha.ConvertError!PointStyleDefinition {
    const number = res[0];
    const base = res[2];
    const body = res[3];
    var styleValue = StyleValue{ .styleType = .pt2d };
    if (base) |base_name| styleValue.baseStyle = base_name;
    if (body) |fields| {
        for (fields) |field| switch (field) {
            .styleType => |style_type| styleValue.styleType = style_type,
            .coordinateSystem => |coordinate_system| styleValue.coordinateSystem = coordinate_system,
            .coordinateOrientation => |coordinate_orientation| styleValue.coordinateOrientation = coordinate_orientation,
            .plotSteps => |plot_steps| styleValue.plotSteps = plot_steps,
            .attributes => |attributes| mergeStyleAttributes(&styleValue, attributes),
        };
    }
    if (styleValue.styleType != .pt2d) return error.ConversionFailed;
    return .{ .styleNumber = pointStyleOffset + number, .styleValue = styleValue };
}
pub const pointStyleParser = pointStyleParserRaw.convert(toPointStyle);

test "pointStyleParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r = try pointStyleParser.parse(a, "p0:{pt2d [sh:square, s:15, c: grey]}");
    try testing.expectEqual(@as(u8, 128), r.value.ok.styleNumber);
    try testing.expectEqual(StyleType.pt2d, r.value.ok.styleValue.styleType);
    try testing.expectEqual(PointShape.square, r.value.ok.styleValue.attributes.?.pointShape.?.value);
    try testing.expectEqual(@as(u16, 15), r.value.ok.styleValue.attributes.?.pointSize.?.value);
}

test "stylesParser pN" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r = try stylesParser.parse(a, "p0:{pt2d [sh:square, s:15]}");
    try testing.expectEqual(@as(usize, 1), r.value.ok.len);
    try testing.expectEqual(@as(u8, 128), r.value.ok[0].styleNumber);
}

test "styleParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r0 = try styleParser.parse(a, "e0:{vec2d polar}");
    const exp_value0 = StyleValue{
        .styleType = .vec2d,
        .coordinateSystem = .polar,
    };
    const exp_element0 = Style{
        .styleNumber = 0,
        .styleValue = exp_value0,
    };
    try testing.expectEqual(exp_element0, r0.value.ok);

    const r1 = try styleParser.parse(a, "e8: {vec2d [l:10]}");
    const styles1 = Attributes{
        .lineWidth = LineWidthType{ .reference = .normalized, .value = 10 },
        .lineColor = null,
        .lineOpacity = null,
        .lineCap = null,
        .lineJoin = null,
        .lineDashing = null,
    };
    const exp_value1 = StyleValue{
        .styleType = .vec2d,
        .attributes = styles1,
    };
    const exp_element1 = Style{
        .styleNumber = 8,
        .styleValue = exp_value1,
    };
    try testing.expectEqual(exp_element1, r1.value.ok);

    const r2 = try styleParser.parse(a, " e8: {  vec2d  [l:10, o  :  6]}");
    const styles2 = Attributes{
        .lineWidth = LineWidthType{ .reference = .normalized, .value = 10 },
        .lineColor = null,
        .lineOpacity = LineOpacityType{ .value = 6 },
        .lineCap = null,
        .lineJoin = null,
        .lineDashing = null,
    };
    const exp_value2 = StyleValue{
        .styleType = .vec2d,
        .attributes = styles2,
    };
    const exp_element2 = Style{
        .styleNumber = 8,
        .styleValue = exp_value2,
    };
    try testing.expectEqual(exp_element2, r2.value.ok);

    const r3 = try styleParser.parse(a, "e11: { vec2d polar [dG  :  [ 2,3,10] 0,l:10, o  :  6]}");
    const styles3 = Attributes{
        .lineWidth = LineWidthType{ .reference = .normalized, .value = 10 },
        .lineColor = null,
        .lineOpacity = LineOpacityType{ .value = 6 },
        .lineCap = null,
        .lineJoin = null,
        .lineDashing = LineDashingType{ .reference = .global, .onOff = &[_]u16{ 2, 3, 10 }, .offset = 0 },
    };
    const exp_value3 = StyleValue{
        .styleType = .vec2d,
        .coordinateSystem = .polar,
        .attributes = styles3,
    };
    const exp_element3 = Style{
        .styleNumber = 11,
        .styleValue = exp_value3,
    };
    try testing.expectEqualDeep(exp_element3, r3.value.ok);

    const r4 = try styleParser.parse(a, "e1: {vec2d }");
    const exp_value4 = StyleValue{
        .styleType = .vec2d,
    };
    const exp_element4 = Style{
        .styleNumber = 1,
        .styleValue = exp_value4,
    };
    try testing.expectEqualDeep(exp_element4, r4.value.ok);

    const r5 = try styleParser.parse(a, "e0:{vec2d polar all}");
    const exp_value5 = StyleValue{
        .styleType = .vec2d,
        .coordinateSystem = .polar,
        .plotSteps = .all,
    };
    const exp_element5 = Style{
        .styleNumber = 0,
        .styleValue = exp_value5,
    };
    try testing.expectEqual(exp_element5, r5.value.ok);

    // Test partial style without vec2d (should use defaults)
    const r6 = try styleParser.parse(a, "e0:{[l:15, c: red]}");
    const styles6 = Attributes{
        .lineWidth = LineWidthType{ .reference = .normalized, .value = 15 },
        .lineColor = LineColorType{ .value = .red },
        .lineOpacity = null,
        .lineCap = null,
        .lineJoin = null,
        .lineDashing = null,
    };
    const exp_value6 = StyleValue{
        .attributes = styles6,
    };
    const exp_element6 = Style{
        .styleNumber = 0,
        .styleValue = exp_value6,
    };
    try testing.expectEqual(exp_element6, r6.value.ok);

    // Test partial style without colon
    const r7 = try styleParser.parse(a, "e0{[l:15, c: red]}");
    const exp_element7 = Style{
        .styleNumber = 0,
        .styleValue = exp_value6,
    };
    try testing.expectEqual(exp_element7, r7.value.ok);

    // Test reference style with base
    const r8 = try styleParser.parse(a, "e0: e0{[l:15, c: red]}");
    const exp_value8 = StyleValue{
        .baseStyle = "e0",
        .attributes = styles6,
    };
    const exp_element8 = Style{
        .styleNumber = 0,
        .styleValue = exp_value8,
    };
    try testing.expectEqualDeep(exp_element8, r8.value.ok);

    // Test copy style
    const r9 = try styleParser.parse(a, "e1: e0");
    const exp_value9 = StyleValue{
        .baseStyle = "e0",
    };
    const exp_element9 = Style{
        .styleNumber = 1,
        .styleValue = exp_value9,
    };
    try testing.expectEqualDeep(exp_element9, r9.value.ok);
}

const styleSeparatorParser = mecha.combine(.{ common.skipWhitespace, mecha.ascii.char(',').discard(), common.skipWhitespace });
const pointStyleAsStyleParser = pointStyleParser.map(struct {
    fn toStyle(p: PointStyleDefinition) Style {
        return .{ .styleNumber = p.styleNumber, .styleValue = p.styleValue };
    }
}.toStyle);
const styleOrPointParser = mecha.oneOf(.{ styleParser, pointStyleAsStyleParser });
const stylesParserRaw = mecha.many(styleOrPointParser, .{ .collect = true, .separator = styleSeparatorParser });
const stylesParserRawP = @TypeOf(stylesParserRaw);

pub const defaultStyleValue = StyleValue{
    .styleType = .vec2d,
    .coordinateSystem = .xy,
    .coordinateOrientation = .fixed,
    .plotSteps = .last,
    .attributes = Attributes{
        .lineWidth = LineWidthType{ .reference = .output, .value = 10 },
        .lineColor = LineColorType{ .value = .black },
        .lineOpacity = LineOpacityType{ .value = 100 },
        .lineCap = LineCapType{ .value = .none },
        .lineJoin = LineJoinType{ .value = .none },
        .lineDashing = null,
        .pointShape = PointShapeType{ .value = .circle },
        .pointSize = PointSizeType{ .value = 10 },
        .fillColor = FillColorType{ .value = .grey },
        .fillOpacity = FillOpacityType{ .value = 75 },
        .pointColor = null,
        .pointOpacity = null,
        .pointEnabled = null,
    },
};

pub const m2dDefaultStyleValue = blk: {
    var sv = defaultStyleValue;
    sv.styleType = .m2d;
    sv.attributes.?.lineWidth = LineWidthType{ .reference = .output, .value = 0 };
    sv.attributes.?.fillColor = FillColorType{ .value = .black };
    sv.attributes.?.fillNum = FillNumType{ .value = 2 };
    sv.attributes.?.txtEnabled = false;
    sv.attributes.?.txtColor = .black;
    sv.attributes.?.txtSize = 16;
    sv.attributes.?.txtOpacity = 100;
    sv.attributes.?.txtFont = null;
    sv.attributes.?.legend = LegendStyle{ .enabled = false, .defaulted = true };
    sv.attributes.?.mode = .grid;
    break :blk sv;
};

/// The name a style is known by: the one --styles collected it under, or, for a
/// style parsed on its own, the `eN`/`pN` its number spells. Point styles live
/// above `pointStyleOffset` in the numbering, which is what tells the two apart.
fn styleKey(arena: std.mem.Allocator, style: Style) ![]const u8 {
    if (style.name) |name| return name;
    if (style.styleNumber < pointStyleOffset)
        return std.fmt.allocPrint(arena, "e{d}", .{style.styleNumber});
    return std.fmt.allocPrint(arena, "p{d}", .{style.styleNumber - pointStyleOffset});
}

pub fn resolveStyles(arena: std.mem.Allocator, styles: []const Style) ![]Style {
    var map = std.StringHashMap(StyleValue).init(arena);
    defer map.deinit();

    const keys = try arena.alloc([]const u8, styles.len);
    for (styles, 0..) |style, i| keys[i] = try styleKey(arena, style);

    // A base naming a style nothing has defined yet falls back to the defaults,
    // which is what `e0` starts out as. A definition collected as `e0` -- from
    // `use ns` or written inline -- overwrites that as it is resolved, so a
    // redefinition is what everything after it inherits from.
    try map.put("e0", defaultStyleValue);

    var result = try arena.alloc(Style, styles.len);
    for (styles, 0..) |style, i| {
        result[i] = style;
        var resolved = if (style.styleValue.baseStyle) |base| blk: {
            const base_value = map.get(base) orelse defaultStyleValue;
            var r = base_value;
            if (style.styleValue.styleType == .m2d and r.styleType != .m2d) {
                r = m2dDefaultStyleValue;
            }
            r.baseStyle = null;
            break :blk r;
        } else blk: {
            var r = if (style.styleValue.styleType == .m2d) m2dDefaultStyleValue else defaultStyleValue;
            r.baseStyle = null;
            break :blk r;
        };

        if (style.styleValue.attributes) |override_attrs| {
            var resolved_attrs = resolved.attributes orelse Attributes{};
            mergeAttributes(&resolved_attrs, override_attrs);
            resolved.attributes = resolved_attrs;
        }

        if (style.styleValue.styleType) |st| resolved.styleType = st;
        if (style.styleValue.coordinateSystem) |cs| resolved.coordinateSystem = cs;
        if (style.styleValue.coordinateOrientation) |co| resolved.coordinateOrientation = co;
        if (style.styleValue.plotSteps) |ps| resolved.plotSteps = ps;

        result[i].styleValue = resolved;
        try map.put(keys[i], result[i].styleValue);
    }

    return result;
}

fn toStylesSlice(arena: std.mem.Allocator, raw: stylesParserRawP.T) mecha.ConvertError![]Style {
    const result = try arena.alloc(Style, raw.len);
    @memcpy(result, raw);
    arena.free(raw);
    return result;
}
pub const stylesParser = stylesParserRaw.convert(toStylesSlice);

test "stylesParser" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r0 = try stylesParser.parse(a, "e0:{vec2d polar}, e8:{vec2d [l:10]}");
    const exp_value0 = StyleValue{
        .styleType = .vec2d,
        .coordinateSystem = .polar,
    };
    const exp_element0 = Style{
        .styleNumber = 0,
        .styleValue = exp_value0,
    };

    const styles1 = Attributes{
        .lineWidth = LineWidthType{ .reference = .normalized, .value = 10 },
        .lineColor = null,
        .lineOpacity = null,
        .lineCap = null,
        .lineJoin = null,
        .lineDashing = null,
    };
    const exp_value1 = StyleValue{
        .styleType = .vec2d,
        .attributes = styles1,
    };
    const exp_element1 = Style{
        .styleNumber = 8,
        .styleValue = exp_value1,
    };
    const exp_styles0 = [2]Style{ exp_element0, exp_element1 };
    try testing.expectEqualDeep(&exp_styles0, r0.value.ok);

    const r1 = try stylesParser.parse(a, " e8: {  vec2d  [l:10, o  :  6]}, e11: { vec2d polar [dG  :  [ 2,3,10] 0,l:10, o  :  6]}");
    const styles2 = Attributes{
        .lineWidth = LineWidthType{ .reference = .normalized, .value = 10 },
        .lineColor = null,
        .lineOpacity = LineOpacityType{ .value = 6 },
        .lineCap = null,
        .lineJoin = null,
        .lineDashing = null,
    };
    const exp_value2 = StyleValue{
        .styleType = .vec2d,
        .attributes = styles2,
    };
    const exp_element2 = Style{
        .styleNumber = 8,
        .styleValue = exp_value2,
    };

    const styles3 = Attributes{
        .lineWidth = LineWidthType{ .reference = .normalized, .value = 10 },
        .lineColor = null,
        .lineOpacity = LineOpacityType{ .value = 6 },
        .lineCap = null,
        .lineJoin = null,
        .lineDashing = LineDashingType{ .reference = .global, .onOff = &[_]u16{ 2, 3, 10 }, .offset = 0 },
    };
    const exp_value3 = StyleValue{
        .styleType = .vec2d,
        .coordinateSystem = .polar,
        .attributes = styles3,
    };
    const exp_element3 = Style{
        .styleNumber = 11,
        .styleValue = exp_value3,
    };

    const exp_styles1 = [2]Style{ exp_element2, exp_element3 };
    try testing.expectEqualDeep(&exp_styles1, r1.value.ok);
}

test "styleParser pt2d" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try styleParser.parse(a, "e0:{pt2d [sh:square, s:5, c: red, o: 50]}");
    const styles1 = Attributes{
        .pointShape = PointShapeType{ .value = .square },
        .pointSize = PointSizeType{ .value = 5 },
        .lineColor = LineColorType{ .value = .red },
        .lineOpacity = LineOpacityType{ .value = 50 },
    };
    const exp_value1 = StyleValue{
        .styleType = .pt2d,
        .attributes = styles1,
    };
    const exp_element1 = Style{
        .styleNumber = 0,
        .styleValue = exp_value1,
    };
    try testing.expectEqualDeep(exp_element1, r1.value.ok);

    const r2 = try styleParser.parse(a, "e1: e0");
    const exp_element2 = Style{
        .styleNumber = 1,
        .styleValue = StyleValue{ .baseStyle = "e0" },
    };
    try testing.expectEqualDeep(exp_element2, r2.value.ok);
}

test "resolveStyles pt2d" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try stylesParser.parse(a, "e0:{pt2d [sh:square]}, e1: e0{[s:5]}");
    const resolved = try resolveStyles(a, r1.value.ok);
    try testing.expectEqual(StyleType.pt2d, resolved[0].styleValue.styleType);
    try testing.expectEqual(PointShape.square, resolved[0].styleValue.attributes.?.pointShape.?.value);
    // e1 inherits shape from e0 and overrides size
    try testing.expectEqual(PointShape.square, resolved[1].styleValue.attributes.?.pointShape.?.value);
    try testing.expectEqual(@as(u16, 5), resolved[1].styleValue.attributes.?.pointSize.?.value);
    // defaults for color/opacity fill in
    try testing.expectEqual(LineColorType{ .value = .black }, resolved[1].styleValue.attributes.?.lineColor.?);
    try testing.expectEqual(LineOpacityType{ .value = 100 }, resolved[1].styleValue.attributes.?.lineOpacity.?);
}

test "serializeStyle pt2d" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try stylesParser.parse(a, "e0:{pt2d [sh:square, s:5]}");
    const resolved = try resolveStyles(a, r1.value.ok);
    const s = try serializeStyle(a, resolved[0]);
    try testing.expectEqualStrings("e0:{pt2d xy fixed last [sh:square, s:5, c: black, o: 100]}", s);
}

test "resolveStyles poly2d inheritance" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // e1 folds the fill it inherits from e0 together with the marker override
    // of its own, and the aspects nobody named fall back to the defaults.
    const r1 = try stylesParser.parse(a, "e0:{poly2d fill:[c:red], point:[sh:square]}, e1: e0{point:none}");
    const resolved = try resolveStyles(a, r1.value.ok);
    try testing.expectEqual(StyleType.poly2d, resolved[1].styleValue.styleType);
    try testing.expectEqual(FillColorType{ .value = .red }, resolved[1].styleValue.attributes.?.fillColor.?);
    try testing.expectEqual(FillOpacityType{ .value = 75 }, resolved[1].styleValue.attributes.?.fillOpacity.?);
    try testing.expectEqual(false, resolved[1].styleValue.attributes.?.pointEnabled.?);
    // `point:none` turns the markers off but does not forget their shape.
    try testing.expectEqual(PointShape.square, resolved[1].styleValue.attributes.?.pointShape.?.value);
    try testing.expectEqual(@as(u16, 10), resolved[1].styleValue.attributes.?.lineWidth.?.value);
}

test "serializeStyle poly2d" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try stylesParser.parse(a, "e0:{poly2d line:[l:6, c:blue, o:80], fill:[c:red], point:[sh:square, s:8]}");
    const resolved = try resolveStyles(a, r1.value.ok);
    const s = try serializeStyle(a, resolved[0]);
    try testing.expectEqualStrings(
        "e0:{poly2d xy fixed last [line:[l:6, c: blue, o: 80, e:none, j: none, d:none], fill:[c: red, o: 75], point:[sh:square, s:8, c: blue, o: 80]]}",
        s,
    );

    // Without a marker block the point aspect reads as off.
    const r2 = try stylesParser.parse(a, "e1:{poly2d}");
    const resolved2 = try resolveStyles(a, r2.value.ok);
    const s2 = try serializeStyle(a, resolved2[0]);
    try testing.expectEqualStrings(
        "e1:{poly2d xy fixed last [line:[l:10, c: black, o: 100, e:none, j: none, d:none], fill:[c: grey, o: 75], point:[none, sh:circle, s:10, c: black, o: 100]]}",
        s2,
    );
}

/// The value of a `d:` key in a fully spelled-out style: the pattern with its
/// offset, or `none` when the line does not dash.
fn dashingValue(allocator: std.mem.Allocator, has_dashing: bool, ld: LineDashingType) ![]const u8 {
    if (!has_dashing or ld.onOff.len == 0) return allocator.dupe(u8, "none");
    var dash_parts: std.ArrayList([]const u8) = .empty;
    defer {
        for (dash_parts.items) |p| allocator.free(p);
        dash_parts.deinit(allocator);
    }
    try dash_parts.append(allocator, try allocator.dupe(u8, "["));
    for (ld.onOff, 0..) |v, i| {
        if (i > 0) try dash_parts.append(allocator, try allocator.dupe(u8, ", "));
        try dash_parts.append(allocator, try std.fmt.allocPrint(allocator, "{}", .{v}));
    }
    try dash_parts.append(allocator, try allocator.dupe(u8, "]"));
    const inner = try std.mem.join(allocator, "", dash_parts.items);
    defer allocator.free(inner);
    return std.fmt.allocPrint(allocator, "{s} {}", .{ inner, ld.offset });
}

fn m2dLineWidthTag(reference: ReferenceFrame) []const u8 {
    return switch (reference) {
        .output => "s",
        else => lineWidthTag(reference),
    };
}

fn legendBorderWidthTag(reference: ReferenceFrame) []const u8 {
    return switch (reference) {
        .output => "w",
        else => lineWidthTag(reference),
    };
}

fn legendLineBlock(allocator: std.mem.Allocator, name: []const u8, line: ?LegendLine, full: bool, is_border: bool) ![]const u8 {
    const base = m2dDefaultStyleValue.attributes.?;
    const default_lw: LineWidthType = if (is_border) .{ .reference = .output, .value = 1 } else base.lineWidth.?;
    const lw = if (line) |l| l.lineWidth orelse default_lw else default_lw;
    const lc = if (line) |l| l.lineColor orelse base.lineColor.? else base.lineColor.?;
    const lo = if (line) |l| l.lineOpacity orelse base.lineOpacity.? else base.lineOpacity.?;
    const le = if (line) |l| l.lineCap orelse base.lineCap.? else base.lineCap.?;
    const lj = if (line) |l| l.lineJoin orelse base.lineJoin.? else base.lineJoin.?;
    const has_dash = if (line) |l| (l.lineDashing != null and l.lineDashing.?.onOff.len > 0) else false;
    const explicit = line orelse LegendLine{};
    const width_is_zero = if (explicit.lineWidth) |w| w.reference == .output and w.value == 0 else false;
    const is_none = width_is_zero and
        explicit.lineColor == null and
        explicit.lineOpacity == null and
        explicit.lineCap == null and
        explicit.lineJoin == null and
        explicit.lineDashing == null and
        explicit.spacing == null;
    if (is_none) return std.fmt.allocPrint(allocator, "{s}:none", .{name});

    var fields: std.ArrayList([]const u8) = .empty;
    defer {
        for (fields.items) |f| allocator.free(f);
        fields.deinit(allocator);
    }
    if (full or explicit.lineWidth != null)
        try fields.append(allocator, try std.fmt.allocPrint(allocator, "{s}:{}", .{ if (is_border) legendBorderWidthTag(lw.reference) else m2dLineWidthTag(lw.reference), lw.value }));
    if (full or explicit.lineColor != null)
        try fields.append(allocator, try std.fmt.allocPrint(allocator, "c:{s}", .{@tagName(lc.value)}));
    if (full or explicit.lineOpacity != null)
        try fields.append(allocator, try std.fmt.allocPrint(allocator, "o:{}", .{lo.value}));
    if (full or explicit.lineCap != null)
        try fields.append(allocator, try std.fmt.allocPrint(allocator, "e:{s}", .{@tagName(le.value)}));
    if (full or explicit.lineJoin != null)
        try fields.append(allocator, try std.fmt.allocPrint(allocator, "j:{s}", .{@tagName(lj.value)}));
    if (full) {
        const dv = try dashingValue(allocator, has_dash, if (line) |l| l.lineDashing orelse LineDashingType.defaultLineDashingType() else LineDashingType.defaultLineDashingType());
        defer allocator.free(dv);
        try fields.append(allocator, try std.fmt.allocPrint(allocator, "d:{s}", .{dv}));
    } else if (line) |l| {
        if (l.lineDashing) |dashing| {
            if (dashing.onOff.len == 0) {
                try fields.append(allocator, try allocator.dupe(u8, "d:none"));
            } else {
                var dashes: std.ArrayList([]const u8) = .empty;
                defer dashes.deinit(allocator);
                for (dashing.onOff, 0..) |v, i| {
                    if (i > 0) try dashes.append(allocator, try allocator.dupe(u8, ", "));
                    try dashes.append(allocator, try std.fmt.allocPrint(allocator, "{}", .{v}));
                }
                try fields.append(allocator, try std.fmt.allocPrint(allocator, "{s}:[{s}] {}", .{ dashingTag(dashing.reference), try std.mem.join(allocator, "", dashes.items), dashing.offset }));
            }
        }
    }
    if (is_border and (full or explicit.spacing != null)) {
        const sp = if (line) |l| l.spacing orelse 4 else 4;
        try fields.append(allocator, try std.fmt.allocPrint(allocator, "s:{}", .{sp}));
    }
    const inner = try std.mem.join(allocator, ", ", fields.items);
    defer allocator.free(inner);
    return std.fmt.allocPrint(allocator, "{s}:[{s}]", .{ name, inner });
}

fn legendTxtBlock(allocator: std.mem.Allocator, txt: ?LegendTxt, full: bool, default_loc: LegendOrientation) ![]const u8 {
    if (txt == null or txt.?.enabled == false) return allocator.dupe(u8, "txt:none");
    const t = txt.?;
    const color = t.color orelse .black;
    const size = t.size orelse 16;
    const opacity = t.opacity orelse 100;
    const font = t.font orelse "default";
    const loc = t.location orelse default_loc;
    var fields: std.ArrayList([]const u8) = .empty;
    defer {
        for (fields.items) |f| allocator.free(f);
        fields.deinit(allocator);
    }
    if (full or t.color != null) try fields.append(allocator, try std.fmt.allocPrint(allocator, "c:{s}", .{@tagName(color)}));
    if (full or t.size != null) try fields.append(allocator, try std.fmt.allocPrint(allocator, "s:{}", .{size}));
    if (full or t.location != null) try fields.append(allocator, try std.fmt.allocPrint(allocator, "o:{s}", .{@tagName(loc)}));
    if (full or t.font != null) try fields.append(allocator, try std.fmt.allocPrint(allocator, "f:{s}", .{font}));
    if (full or t.opacity != null) try fields.append(allocator, try std.fmt.allocPrint(allocator, "opacity:{}", .{opacity}));
    if (fields.items.len == 0) try fields.append(allocator, try allocator.dupe(u8, "c:black"));
    const inner = try std.mem.join(allocator, ", ", fields.items);
    defer allocator.free(inner);
    return std.fmt.allocPrint(allocator, "txt:[{s}]", .{inner});
}

fn serializeContourTxt(allocator: std.mem.Allocator, txt: ?ContourTxt, full: bool) ![]const u8 {
    if (txt == null or txt.?.enabled == false) return allocator.dupe(u8, "txt:none");
    const t = txt.?;
    const color = t.color orelse .black;
    const size = t.size orelse 16;
    const opacity = t.opacity orelse 100;
    const font = t.font orelse "default";
    var fields: std.ArrayList([]const u8) = .empty;
    defer {
        for (fields.items) |f| allocator.free(f);
        fields.deinit(allocator);
    }
    if (full or t.color != null) try fields.append(allocator, try std.fmt.allocPrint(allocator, "c:{s}", .{@tagName(color)}));
    if (full or t.size != null) try fields.append(allocator, try std.fmt.allocPrint(allocator, "s:{}", .{size}));
    if (full or t.opacity != null) try fields.append(allocator, try std.fmt.allocPrint(allocator, "opacity:{}", .{opacity}));
    if (full or t.font != null) try fields.append(allocator, try std.fmt.allocPrint(allocator, "f:{s}", .{font}));
    if (full or t.clocks != null) {
        const clocks = t.clocks orelse &defaultContourClocks;
        if (clocks.len == 1) {
            const suffix: []const u8 = switch (clocks[0].side) {
                .up => "u",
                .down => "d",
            };
            try fields.append(allocator, try std.fmt.allocPrint(allocator, "o:{}{s}", .{ clocks[0].hour, suffix }));
        } else {
            var parts: std.ArrayList([]const u8) = .empty;
            defer {
                for (parts.items) |p| allocator.free(p);
                parts.deinit(allocator);
            }
            for (clocks) |c| {
                const suffix: []const u8 = switch (c.side) {
                    .up => "u",
                    .down => "d",
                };
                try parts.append(allocator, try std.fmt.allocPrint(allocator, "{}{s}", .{ c.hour, suffix }));
            }
            const inner_clocks = try std.mem.join(allocator, ", ", parts.items);
            defer allocator.free(inner_clocks);
            try fields.append(allocator, try std.fmt.allocPrint(allocator, "o:[{s}]", .{inner_clocks}));
        }
    }
    if (fields.items.len == 0) try fields.append(allocator, try allocator.dupe(u8, "c:black"));
    const inner = try std.mem.join(allocator, ", ", fields.items);
    defer allocator.free(inner);
    return std.fmt.allocPrint(allocator, "txt:[{s}]", .{inner});
}

fn serializeContourLines(allocator: std.mem.Allocator, lines: ?ContourLines, full: bool, contour_mode: bool) ![]const u8 {
    if (lines == null) {
        if (full and contour_mode) return allocator.dupe(u8, ", lines:[n:5, c:black, w:1, txt:none]");
        return allocator.dupe(u8, "");
    }
    const l = lines.?;
    var fields: std.ArrayList([]const u8) = .empty;
    defer {
        for (fields.items) |f| allocator.free(f);
        fields.deinit(allocator);
    }
    if (full or l.n != null) try fields.append(allocator, try std.fmt.allocPrint(allocator, "n:{}", .{l.n orelse 5}));
    if (full or l.color != null) try fields.append(allocator, try std.fmt.allocPrint(allocator, "c:{s}", .{@tagName(l.color orelse .black)}));
    if (full or l.width != null) try fields.append(allocator, try std.fmt.allocPrint(allocator, "w:{}", .{l.width orelse 1}));
    const txt_part = try serializeContourTxt(allocator, l.txt, full);
    defer allocator.free(txt_part);
    if (full or l.txt != null) try fields.append(allocator, try allocator.dupe(u8, txt_part));
    if (l.fill) |f| {
        if (full or f != .none) try fields.append(allocator, try std.fmt.allocPrint(allocator, "fill:{s}", .{@tagName(f)}));
    }
    if (fields.items.len == 0) try fields.append(allocator, try allocator.dupe(u8, "n:5"));
    const inner = try std.mem.join(allocator, ", ", fields.items);
    defer allocator.free(inner);
    return std.fmt.allocPrint(allocator, ", lines:[{s}]", .{inner});
}

fn serializeLegend(allocator: std.mem.Allocator, legend: ?LegendStyle, full: bool) ![]const u8 {
    const l = legend orelse LegendStyle{};
    if (!l.enabled) return if (full) allocator.dupe(u8, ", legend:none") else allocator.dupe(u8, "");

    var fields: std.ArrayList([]const u8) = .empty;
    defer {
        for (fields.items) |f| allocator.free(f);
        fields.deinit(allocator);
    }
    const dx = l.dx orelse 20;
    const dy = l.dy orelse 16;
    const o = l.orientation orelse .right;
    if (full or l.dx != null) try fields.append(allocator, try std.fmt.allocPrint(allocator, "dx:{}", .{dx}));
    if (full or l.dy != null) try fields.append(allocator, try std.fmt.allocPrint(allocator, "dy:{}", .{dy}));
    if (full or l.orientation != null) try fields.append(allocator, try std.fmt.allocPrint(allocator, "o:{s}", .{@tagName(o)}));
    if (l.min) |v| try fields.append(allocator, try std.fmt.allocPrint(allocator, "min:{d}", .{v}));
    if (l.max) |v| try fields.append(allocator, try std.fmt.allocPrint(allocator, "max:{d}", .{v}));

    const line_part = try legendLineBlock(allocator, "line", l.line, full, false);
    defer allocator.free(line_part);
    if (full or l.line != null) try fields.append(allocator, try allocator.dupe(u8, line_part));
    const border_part = try legendLineBlock(allocator, "border", l.border, full, true);
    defer allocator.free(border_part);
    if (full or l.border != null) try fields.append(allocator, try allocator.dupe(u8, border_part));
    const txt_part = try legendTxtBlock(allocator, l.txt, full, defaultLegendTxtLocation(o));
    defer allocator.free(txt_part);
    if (full or l.txt != null) try fields.append(allocator, try allocator.dupe(u8, txt_part));
    if (fields.items.len == 0) try fields.append(allocator, try allocator.dupe(u8, "dx:20"));

    const inner = try std.mem.join(allocator, ", ", fields.items);
    defer allocator.free(inner);
    return std.fmt.allocPrint(allocator, ", legend:[{s}]", .{inner});
}

/// Serializes a resolved Style to its string representation, filling in defaults.
/// Suitable for --debug output so users see the effective settings.
pub fn serializeStyle(allocator: std.mem.Allocator, style: Style) ![]const u8 {
    var parts = std.ArrayList([]const u8).empty;
    defer {
        for (parts.items) |p| allocator.free(p);
        parts.deinit(allocator);
    }

    const sv = style.styleValue;

    const name_prefix = if (style.name) |name|
        try std.fmt.allocPrint(allocator, "{s}:{{", .{name})
    else
        try std.fmt.allocPrint(allocator, "e{}:{{", .{style.styleNumber});
    try parts.append(allocator, name_prefix);

    // Type
    const st = sv.styleType orelse .vec2d;
    try parts.append(allocator, try allocator.dupe(u8, @tagName(st)));

    // Coordinate system
    const cs = sv.coordinateSystem orelse .xy;
    try parts.append(allocator, try std.fmt.allocPrint(allocator, " {s}", .{@tagName(cs)}));

    // Orientation
    const co = sv.coordinateOrientation orelse .fixed;
    try parts.append(allocator, try std.fmt.allocPrint(allocator, " {s}", .{@tagName(co)}));

    // Plot steps
    const ps = sv.plotSteps orelse .last;
    try parts.append(allocator, try std.fmt.allocPrint(allocator, " {s}", .{@tagName(ps)}));

    if (st == .m2d) {
        const base = m2dDefaultStyleValue.attributes.?;
        const attrs = sv.attributes orelse base;
        const l = attrs.lineWidth orelse base.lineWidth.?;
        const lc = attrs.lineColor orelse base.lineColor.?;
        const lo = attrs.lineOpacity orelse base.lineOpacity.?;
        const le = attrs.lineCap orelse base.lineCap.?;
        const lj = attrs.lineJoin orelse base.lineJoin.?;
        const has_dashing = attrs.lineDashing != null;
        const ld = attrs.lineDashing orelse LineDashingType.defaultLineDashingType();
        const dash_value = try dashingValue(allocator, has_dashing, ld);
        defer allocator.free(dash_value);
        const fc = attrs.fillColor orelse base.fillColor.?;
        const fn_ = attrs.fillNum orelse base.fillNum.?;
        const txt_enabled = attrs.txtEnabled orelse base.txtEnabled.?;
        const txt_color = attrs.txtColor orelse base.txtColor.?;
        const txt_size = attrs.txtSize orelse base.txtSize.?;
        const txt_opacity = attrs.txtOpacity orelse base.txtOpacity.?;
        const txt_font = attrs.txtFont orelse base.txtFont orelse "default";
        const txt_part = if (txt_enabled)
            try std.fmt.allocPrint(allocator, ", txt:[c: {s}, s: {}, f: {s}, o: {}]", .{
                @tagName(txt_color),
                txt_size,
                txt_font,
                txt_opacity,
            })
        else
            try allocator.dupe(u8, ", txt:none");
        defer allocator.free(txt_part);
        const legend_part = try serializeLegend(allocator, attrs.legend orelse base.legend, true);
        defer allocator.free(legend_part);
        const mode = attrs.mode orelse base.mode.?;
        const lines_part = try serializeContourLines(allocator, attrs.lines, true, mode == .contour);
        defer allocator.free(lines_part);
        try parts.append(allocator, try std.fmt.allocPrint(allocator, " [mode:{s}, line:[{s}:{}, c: {s}, o: {}, e:{s}, j: {s}, d:{s}], fill:[c: {s}, n: {}]{s}{s}{s}]}}", .{
            @tagName(mode),
            m2dLineWidthTag(l.reference),
            l.value,
            @tagName(lc.value),
            lo.value,
            @tagName(le.value),
            @tagName(lj.value),
            dash_value,
            @tagName(fc.value),
            fn_.value,
            txt_part,
            lines_part,
            legend_part,
        }));
        return try std.mem.join(allocator, "", parts.items);
    }

    // Attributes. A poly2d writes its aspects as sub-blocks, so it returns a
    // line shaped like ` [line:[...], fill:[...], point:[...]]}` instead of the
    // one flat list the other types share.
    if (st == .poly2d) {
        const attrs = sv.attributes orelse Attributes{};
        const l = attrs.lineWidth orelse LineWidthType.defaultLineWidthType();
        const lc = attrs.lineColor orelse LineColorType.defaultLineColorType();
        const lo = attrs.lineOpacity orelse LineOpacityType.defaultLineOpacityType();
        const le = attrs.lineCap orelse LineCapType.defaultLineCapType();
        const lj = attrs.lineJoin orelse LineJoinType.defaultLineJoinType();
        const has_dashing = attrs.lineDashing != null;
        const ld = attrs.lineDashing orelse LineDashingType.defaultLineDashingType();
        const fc = attrs.fillColor orelse FillColorType.defaultFillColorType();
        const fo = attrs.fillOpacity orelse FillOpacityType.defaultFillOpacityType();
        const psh = attrs.pointShape orelse PointShapeType.defaultPointShapeType();
        const psz = attrs.pointSize orelse PointSizeType.defaultPointSizeType();
        const pc = attrs.pointColor orelse lc;
        const po = attrs.pointOpacity orelse lo;
        const dash_value = try dashingValue(allocator, has_dashing, ld);
        defer allocator.free(dash_value);
        const marker_head: []const u8 = if (attrs.pointEnabled == true) "" else "none, ";

        try parts.append(allocator, try std.fmt.allocPrint(allocator, " [line:[l:{}, c: {s}, o: {}, e:{s}, j: {s}, d:{s}], fill:[c: {s}, o: {}], point:[{s}sh:{s}, s:{}, c: {s}, o: {}]]}}", .{
            l.value,
            @tagName(lc.value),
            lo.value,
            @tagName(le.value),
            @tagName(lj.value),
            dash_value,
            @tagName(fc.value),
            fo.value,
            marker_head,
            @tagName(psh.value),
            psz.value,
            @tagName(pc.value),
            po.value,
        }));

        return try std.mem.join(allocator, "", parts.items);
    }

    // Attributes
    if (st == .pt2d) {
        const attrs = sv.attributes orelse Attributes{};
        const psh = attrs.pointShape orelse PointShapeType.defaultPointShapeType();
        const psz = attrs.pointSize orelse PointSizeType.defaultPointSizeType();
        const pc = attrs.lineColor orelse LineColorType.defaultLineColorType();
        const po = attrs.lineOpacity orelse LineOpacityType.defaultLineOpacityType();

        try parts.append(allocator, try std.fmt.allocPrint(allocator, " [sh:{s}, s:{}, c: {s}, o: {}]}}", .{
            @tagName(psh.value),
            psz.value,
            @tagName(pc.value),
            po.value,
        }));

        return try std.mem.join(allocator, "", parts.items);
    }

    const attrs = sv.attributes orelse Attributes{};
    const l = attrs.lineWidth orelse LineWidthType.defaultLineWidthType();
    const lc = attrs.lineColor orelse LineColorType.defaultLineColorType();
    const lo = attrs.lineOpacity orelse LineOpacityType.defaultLineOpacityType();
    const le = attrs.lineCap orelse LineCapType.defaultLineCapType();
    const lj = attrs.lineJoin orelse LineJoinType.defaultLineJoinType();
    const has_dashing = attrs.lineDashing != null;
    const ld = attrs.lineDashing orelse LineDashingType.defaultLineDashingType();

    try parts.append(allocator, try std.fmt.allocPrint(allocator, " [l:{}, c: {s}, o: {}, e:{s}, j: {s}, d:", .{
        l.value,
        @tagName(lc.value),
        lo.value,
        @tagName(le.value),
        @tagName(lj.value),
    }));

    // Dashing pattern
    try parts.append(allocator, try dashingValue(allocator, has_dashing, ld));
    try parts.append(allocator, try allocator.dupe(u8, "]}"));

    return try std.mem.join(allocator, "", parts.items);
}
/// The `l` prefix that goes with a width in the given units. Plain `l` means
/// normalized, so any other frame has to be spelled out or a width would come
/// back measured against the diagram instead of what it was measured against.
fn lineWidthTag(reference: ReferenceFrame) []const u8 {
    return switch (reference) {
        .normalized => "l",
        .local => "lL",
        .global => "lG",
        .output => "lO",
    };
}

/// The `d` prefix that goes with a dashing pattern in the given units. Here the
/// bare prefix means output rather than normalized, so normalized is spelled out.
fn dashingTag(reference: ReferenceFrame) []const u8 {
    return switch (reference) {
        .normalized => "dN",
        .local => "dL",
        .global => "dG",
        .output => "d",
    };
}

/// Serializes a resolved style into a definition line that stands on its own:
/// the base it inherited from is already folded into the values, and every
/// field left at its default is left out so the saved line leans on the
/// built-in defaults instead of restating them. `name` is written as given.
/// This is the counterpart of `serializeStyle`, which spells out every field
/// and so is better suited to showing a style than to storing one.
///
/// The baseline is `defaultStyleValue`, what `resolveStyles` actually starts a
/// style from, and not the `default*Type()` helpers, which describe the
/// attribute on its own and do not always agree -- the default line width is
/// 20 in normalized units there but 10 in output units here. Comparing against
/// the wrong one would drop a field the resolution fills in, or keep one that
/// reads back as something else. Whole structs are compared, so the unit a
/// number is expressed in is part of the comparison; dashing holds a slice and
/// is handled on its own.
pub fn serializeStyleMinimal(allocator: std.mem.Allocator, name: []const u8, style: Style) ![]const u8 {
    const sv = style.styleValue;
    const attrs = sv.attributes orelse Attributes{};
    const base_attrs = defaultStyleValue.attributes.?;
    const base_style_type: StyleType = defaultStyleValue.styleType orelse .vec2d;
    const base_system: CoordinateType = defaultStyleValue.coordinateSystem orelse .xy;
    const base_orientation: CoordinateOrientation = defaultStyleValue.coordinateOrientation orelse .fixed;
    const base_steps: PlotSteps = defaultStyleValue.plotSteps orelse .last;

    // Type, coordinate system, orientation and step mode are read as a run of
    // words in this order, so they cannot be left out one by one: dropping a
    // leading one would slide the rest along and `all` would arrive as the
    // type. Whatever is written therefore runs from the type through the last
    // field that is not a default, and an all-default style writes none of them.
    const style_type = sv.styleType orelse base_style_type;
    const coordinate_system = sv.coordinateSystem orelse base_system;
    const orientation = sv.coordinateOrientation orelse base_orientation;
    const steps = sv.plotSteps orelse base_steps;
    const head_words = [_][]const u8{ @tagName(style_type), @tagName(coordinate_system), @tagName(orientation), @tagName(steps) };
    const default_words = [_][]const u8{ @tagName(base_style_type), @tagName(base_system), @tagName(base_orientation), @tagName(base_steps) };

    var head: std.ArrayList([]const u8) = .empty;
    defer head.deinit(allocator);
    var last_set: ?usize = null;
    for (head_words, default_words, 0..) |word, base_word, i| {
        if (!std.mem.eql(u8, word, base_word)) last_set = i;
    }
    if (last_set) |last| {
        for (head_words[0 .. last + 1]) |word| {
            try head.append(allocator, try allocator.dupe(u8, word));
        }
    }

    var body: std.ArrayList([]const u8) = .empty;
    defer body.deinit(allocator);

    if (style_type == .m2d) {
        const m2d_attrs = m2dDefaultStyleValue.attributes.?;
        if (attrs.mode) |m| {
            if (m != .grid) try body.append(allocator, try std.fmt.allocPrint(allocator, "mode:{s}", .{@tagName(m)}));
        }
        var line_fields: std.ArrayList([]const u8) = .empty;
        defer line_fields.deinit(allocator);
        const width = attrs.lineWidth orelse m2d_attrs.lineWidth.?;
        if (width.reference != m2d_attrs.lineWidth.?.reference or width.value != m2d_attrs.lineWidth.?.value) try line_fields.append(allocator, try std.fmt.allocPrint(allocator, "{s}:{}", .{ m2dLineWidthTag(width.reference), width.value }));
        const line_color = attrs.lineColor orelse m2d_attrs.lineColor.?;
        if (line_color.value != m2d_attrs.lineColor.?.value) try line_fields.append(allocator, try std.fmt.allocPrint(allocator, "c:{s}", .{@tagName(line_color.value)}));
        const line_opacity = attrs.lineOpacity orelse m2d_attrs.lineOpacity.?;
        if (line_opacity.value != m2d_attrs.lineOpacity.?.value) try line_fields.append(allocator, try std.fmt.allocPrint(allocator, "o:{}", .{line_opacity.value}));
        const cap = attrs.lineCap orelse m2d_attrs.lineCap.?;
        if (cap.value != m2d_attrs.lineCap.?.value) try line_fields.append(allocator, try std.fmt.allocPrint(allocator, "e:{s}", .{@tagName(cap.value)}));
        const join = attrs.lineJoin orelse m2d_attrs.lineJoin.?;
        if (join.value != m2d_attrs.lineJoin.?.value) try line_fields.append(allocator, try std.fmt.allocPrint(allocator, "j:{s}", .{@tagName(join.value)}));
        if (attrs.lineDashing) |dashing| {
            if (dashing.onOff.len == 0) {
                try line_fields.append(allocator, try allocator.dupe(u8, "d:none"));
            } else {
                var dashes: std.ArrayList([]const u8) = .empty;
                defer dashes.deinit(allocator);
                for (dashing.onOff, 0..) |v, i| {
                    if (i > 0) try dashes.append(allocator, try allocator.dupe(u8, ", "));
                    try dashes.append(allocator, try std.fmt.allocPrint(allocator, "{}", .{v}));
                }
                try line_fields.append(allocator, try std.fmt.allocPrint(allocator, "{s}:[{s}] {}", .{ dashingTag(dashing.reference), try std.mem.join(allocator, "", dashes.items), dashing.offset }));
            }
        }
        if (line_fields.items.len > 0) {
            try body.append(allocator, try std.fmt.allocPrint(allocator, "line:[{s}]", .{try std.mem.join(allocator, ", ", line_fields.items)}));
        }
        var fill_fields: std.ArrayList([]const u8) = .empty;
        defer fill_fields.deinit(allocator);
        const fill_color = attrs.fillColor orelse m2d_attrs.fillColor.?;
        if (fill_color.value != m2d_attrs.fillColor.?.value) try fill_fields.append(allocator, try std.fmt.allocPrint(allocator, "c:{s}", .{@tagName(fill_color.value)}));
        const fill_num = attrs.fillNum orelse m2d_attrs.fillNum.?;
        if (fill_num.value != m2d_attrs.fillNum.?.value) try fill_fields.append(allocator, try std.fmt.allocPrint(allocator, "n:{}", .{fill_num.value}));
        if (fill_fields.items.len > 0) {
            try body.append(allocator, try std.fmt.allocPrint(allocator, "fill:[{s}]", .{try std.mem.join(allocator, ", ", fill_fields.items)}));
        }
        const txt_enabled = attrs.txtEnabled orelse m2d_attrs.txtEnabled.?;
        if (txt_enabled) {
            var txt_fields: std.ArrayList([]const u8) = .empty;
            defer txt_fields.deinit(allocator);
            const txt_color = attrs.txtColor orelse m2d_attrs.txtColor.?;
            if (txt_color != m2d_attrs.txtColor.?) try txt_fields.append(allocator, try std.fmt.allocPrint(allocator, "c:{s}", .{@tagName(txt_color)}));
            const txt_size = attrs.txtSize orelse m2d_attrs.txtSize.?;
            if (txt_size != m2d_attrs.txtSize.?) try txt_fields.append(allocator, try std.fmt.allocPrint(allocator, "s:{}", .{txt_size}));
            const txt_font = attrs.txtFont orelse m2d_attrs.txtFont orelse "default";
            if (!std.mem.eql(u8, txt_font, "default")) try txt_fields.append(allocator, try std.fmt.allocPrint(allocator, "f:{s}", .{txt_font}));
            const txt_opacity = attrs.txtOpacity orelse m2d_attrs.txtOpacity.?;
            if (txt_opacity != m2d_attrs.txtOpacity.?) try txt_fields.append(allocator, try std.fmt.allocPrint(allocator, "o:{}", .{txt_opacity}));
            if (txt_fields.items.len == 0) try txt_fields.append(allocator, try allocator.dupe(u8, "c:black"));
            try body.append(allocator, try std.fmt.allocPrint(allocator, "txt:[{s}]", .{try std.mem.join(allocator, ", ", txt_fields.items)}));
        }
        const lines_part = try serializeContourLines(allocator, attrs.lines, false, false);
        defer allocator.free(lines_part);
        if (lines_part.len > 0) try body.append(allocator, try std.fmt.allocPrint(allocator, "lines:[{s}]", .{lines_part[9 .. lines_part.len - 1]}));
        if (attrs.legend) |l| {
            if (!l.enabled) {
                if (!l.defaulted) try body.append(allocator, try allocator.dupe(u8, "legend:none"));
            } else {
                const legend_part = try serializeLegend(allocator, l, false);
                defer allocator.free(legend_part);
                if (legend_part.len > 0) try body.append(allocator, try std.fmt.allocPrint(allocator, "legend:[{s}]", .{legend_part[10 .. legend_part.len - 1]}));
            }
        }
    } else if (style_type == .poly2d) {
        // Each aspect gets its own sub-block, and only the parts that differ
        // from the defaults go in: an aspect left alone writes no block at all.
        var line_fields: std.ArrayList([]const u8) = .empty;
        defer line_fields.deinit(allocator);
        const width = attrs.lineWidth orelse base_attrs.lineWidth.?;
        if (width.reference != base_attrs.lineWidth.?.reference or width.value != base_attrs.lineWidth.?.value) try line_fields.append(allocator, try std.fmt.allocPrint(allocator, "{s}:{}", .{ lineWidthTag(width.reference), width.value }));
        const line_color = attrs.lineColor orelse base_attrs.lineColor.?;
        if (line_color.value != base_attrs.lineColor.?.value) try line_fields.append(allocator, try std.fmt.allocPrint(allocator, "c:{s}", .{@tagName(line_color.value)}));
        const line_opacity = attrs.lineOpacity orelse base_attrs.lineOpacity.?;
        if (line_opacity.value != base_attrs.lineOpacity.?.value) try line_fields.append(allocator, try std.fmt.allocPrint(allocator, "o:{}", .{line_opacity.value}));
        const cap = attrs.lineCap orelse base_attrs.lineCap.?;
        if (cap.value != base_attrs.lineCap.?.value) try line_fields.append(allocator, try std.fmt.allocPrint(allocator, "e:{s}", .{@tagName(cap.value)}));
        const join = attrs.lineJoin orelse base_attrs.lineJoin.?;
        if (join.value != base_attrs.lineJoin.?.value) try line_fields.append(allocator, try std.fmt.allocPrint(allocator, "j:{s}", .{@tagName(join.value)}));
        // Dashing is an aspect of the stroke, so it joins the line fields
        // rather than standing as a body field of its own.
        if (attrs.lineDashing) |dashing| {
            if (dashing.onOff.len == 0) {
                try line_fields.append(allocator, try allocator.dupe(u8, "d:none"));
            } else {
                var dashes: std.ArrayList([]const u8) = .empty;
                defer dashes.deinit(allocator);
                for (dashing.onOff, 0..) |v, i| {
                    if (i > 0) try dashes.append(allocator, try allocator.dupe(u8, ", "));
                    try dashes.append(allocator, try std.fmt.allocPrint(allocator, "{}", .{v}));
                }
                try line_fields.append(allocator, try std.fmt.allocPrint(allocator, "{s}:[{s}] {}", .{ dashingTag(dashing.reference), try std.mem.join(allocator, "", dashes.items), dashing.offset }));
            }
        }
        if (line_fields.items.len > 0) {
            try body.append(allocator, try std.fmt.allocPrint(allocator, "line:[{s}]", .{try std.mem.join(allocator, ", ", line_fields.items)}));
        }

        var fill_fields: std.ArrayList([]const u8) = .empty;
        defer fill_fields.deinit(allocator);
        const fill_color = attrs.fillColor orelse base_attrs.fillColor.?;
        if (fill_color.value != base_attrs.fillColor.?.value) try fill_fields.append(allocator, try std.fmt.allocPrint(allocator, "c:{s}", .{@tagName(fill_color.value)}));
        const fill_opacity = attrs.fillOpacity orelse base_attrs.fillOpacity.?;
        if (fill_opacity.value != base_attrs.fillOpacity.?.value) try fill_fields.append(allocator, try std.fmt.allocPrint(allocator, "o:{}", .{fill_opacity.value}));
        if (fill_fields.items.len > 0) {
            try body.append(allocator, try std.fmt.allocPrint(allocator, "fill:[{s}]", .{try std.mem.join(allocator, ", ", fill_fields.items)}));
        }

        if (attrs.pointEnabled) |enabled| {
            // A marker block carries `none` first while the markers are off, so
            // the shape and size an override inherited stay readable.
            var point_fields: std.ArrayList([]const u8) = .empty;
            defer point_fields.deinit(allocator);
            if (!enabled) try point_fields.append(allocator, try allocator.dupe(u8, "none"));
            const shape = attrs.pointShape orelse base_attrs.pointShape.?;
            if (shape.value != base_attrs.pointShape.?.value) try point_fields.append(allocator, try std.fmt.allocPrint(allocator, "sh:{s}", .{@tagName(shape.value)}));
            const size = attrs.pointSize orelse base_attrs.pointSize.?;
            if (size.value != base_attrs.pointSize.?.value) try point_fields.append(allocator, try std.fmt.allocPrint(allocator, "s:{}", .{size.value}));
            // These two start from nothing rather than from a default, so
            // writing them down whenever they are set is what keeps them from
            // reading back as null.
            if (attrs.pointColor) |marker_color| try point_fields.append(allocator, try std.fmt.allocPrint(allocator, "c:{s}", .{@tagName(marker_color.value)}));
            if (attrs.pointOpacity) |marker_opacity| try point_fields.append(allocator, try std.fmt.allocPrint(allocator, "o:{}", .{marker_opacity.value}));
            try body.append(allocator, try std.fmt.allocPrint(allocator, "point:[{s}]", .{try std.mem.join(allocator, ", ", point_fields.items)}));
        } else if (attrs.pointShape != null or attrs.pointSize != null) {
            // No marker block was ever written, so the fields stay in the flat
            // list a pt2d would use and the enable flag stays unset.
            var flat_fields: std.ArrayList([]const u8) = .empty;
            defer flat_fields.deinit(allocator);
            const shape = attrs.pointShape orelse base_attrs.pointShape.?;
            if (shape.value != base_attrs.pointShape.?.value) try flat_fields.append(allocator, try std.fmt.allocPrint(allocator, "sh:{s}", .{@tagName(shape.value)}));
            const size = attrs.pointSize orelse base_attrs.pointSize.?;
            if (size.value != base_attrs.pointSize.?.value) try flat_fields.append(allocator, try std.fmt.allocPrint(allocator, "s:{}", .{size.value}));
            if (flat_fields.items.len > 0) try body.append(allocator, try std.fmt.allocPrint(allocator, "[{s}]", .{try std.mem.join(allocator, ", ", flat_fields.items)}));
        }
    } else {
        if (style_type == .pt2d) {
            const shape = attrs.pointShape orelse base_attrs.pointShape.?;
            if (shape.value != base_attrs.pointShape.?.value) try body.append(allocator, try std.fmt.allocPrint(allocator, "sh:{s}", .{@tagName(shape.value)}));
            const size = attrs.pointSize orelse base_attrs.pointSize.?;
            if (size.value != base_attrs.pointSize.?.value) try body.append(allocator, try std.fmt.allocPrint(allocator, "s:{}", .{size.value}));
            const color = attrs.lineColor orelse base_attrs.lineColor.?;
            if (color.value != base_attrs.lineColor.?.value) try body.append(allocator, try std.fmt.allocPrint(allocator, "c:{s}", .{@tagName(color.value)}));
            const opacity = attrs.lineOpacity orelse base_attrs.lineOpacity.?;
            if (opacity.value != base_attrs.lineOpacity.?.value) try body.append(allocator, try std.fmt.allocPrint(allocator, "o:{}", .{opacity.value}));
        } else {
            const width = attrs.lineWidth orelse base_attrs.lineWidth.?;
            if (width.reference != base_attrs.lineWidth.?.reference or width.value != base_attrs.lineWidth.?.value) try body.append(allocator, try std.fmt.allocPrint(allocator, "{s}:{}", .{ lineWidthTag(width.reference), width.value }));
            const color = attrs.lineColor orelse base_attrs.lineColor.?;
            if (color.value != base_attrs.lineColor.?.value) try body.append(allocator, try std.fmt.allocPrint(allocator, "c:{s}", .{@tagName(color.value)}));
            const opacity = attrs.lineOpacity orelse base_attrs.lineOpacity.?;
            if (opacity.value != base_attrs.lineOpacity.?.value) try body.append(allocator, try std.fmt.allocPrint(allocator, "o:{}", .{opacity.value}));
            const cap = attrs.lineCap orelse base_attrs.lineCap.?;
            if (cap.value != base_attrs.lineCap.?.value) try body.append(allocator, try std.fmt.allocPrint(allocator, "e:{s}", .{@tagName(cap.value)}));
            const join = attrs.lineJoin orelse base_attrs.lineJoin.?;
            if (join.value != base_attrs.lineJoin.?.value) try body.append(allocator, try std.fmt.allocPrint(allocator, "j:{s}", .{@tagName(join.value)}));
        }

        // A resolved style without dashing draws a solid line, so only a style that
        // asked for some needs it written out, and `d:none` has to be kept as it
        // turns dashing back off.
        if (attrs.lineDashing) |dashing| {
            if (dashing.onOff.len == 0) {
                try body.append(allocator, try allocator.dupe(u8, "d:none"));
            } else {
                var dashes: std.ArrayList([]const u8) = .empty;
                defer dashes.deinit(allocator);
                for (dashing.onOff, 0..) |v, i| {
                    if (i > 0) try dashes.append(allocator, try allocator.dupe(u8, ", "));
                    try dashes.append(allocator, try std.fmt.allocPrint(allocator, "{}", .{v}));
                }
                try body.append(allocator, try std.fmt.allocPrint(allocator, "{s}:[{s}] {}", .{ dashingTag(dashing.reference), try std.mem.join(allocator, "", dashes.items), dashing.offset }));
            }
        }
    }

    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    const parts = try std.mem.join(allocator, " ", head.items);
    const attrs_text = try std.mem.join(allocator, ", ", body.items);
    if (style_type == .poly2d or style_type == .m2d) {
        // The sub-blocks bracket themselves, so there is no outer [] around
        // them; the only space needed is the one between the head words and
        // the first block, and only while there are both.
        const core: []const u8 = if (head.items.len == 0)
            attrs_text
        else if (body.items.len == 0)
            parts
        else
            try std.fmt.allocPrint(allocator, "{s} {s}", .{ parts, attrs_text });
        try out.appendSlice(allocator, try std.fmt.allocPrint(allocator, "{s}:{{{s}}}", .{ name, core }));
    } else {
        // An all-default style type needs no words of its own, so the space that
        // would separate them from the attributes is dropped too.
        const gap: []const u8 = if (head.items.len == 0) "" else " ";
        try out.appendSlice(allocator, try std.fmt.allocPrint(allocator, "{s}:{{{s}{s}[{s}]}}", .{ name, parts, gap, attrs_text }));
    }
    return out.toOwnedSlice(allocator);
}

test "m2d style defaults and serialization" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const parsed = try stylesParser.parse(a, "e0:{m2d}");
    const resolved = (try resolveStyles(a, parsed.value.ok))[0];
    try testing.expectEqual(StyleType.m2d, resolved.styleValue.styleType.?);
    try testing.expectEqual(common.ColorName.black, resolved.styleValue.attributes.?.fillColor.?.value);
    try testing.expectEqual(@as(u8, 2), resolved.styleValue.attributes.?.fillNum.?.value);
    try testing.expectEqual(@as(u16, 0), resolved.styleValue.attributes.?.lineWidth.?.value);
    const debug_text = try serializeStyle(a, resolved);
    try testing.expectEqualStrings("e0:{m2d xy fixed last [mode:grid, line:[s:0, c: black, o: 100, e:none, j: none, d:none], fill:[c: black, n: 2], txt:none, legend:none]}", debug_text);
    const saved = try serializeStyleMinimal(a, "e0", resolved);
    try testing.expectEqualStrings("e0:{m2d}", saved);

    const custom = try stylesParser.parse(a, "e0:{m2d fill:[c: red, n: 3]}");
    const resolved_custom = (try resolveStyles(a, custom.value.ok))[0];
    try testing.expectEqual(common.ColorName.red, resolved_custom.styleValue.attributes.?.fillColor.?.value);
    try testing.expectEqual(@as(u8, 3), resolved_custom.styleValue.attributes.?.fillNum.?.value);
    const saved_custom = try serializeStyleMinimal(a, "e0", resolved_custom);
    try testing.expectEqualStrings("e0:{m2d fill:[c:red, n:3]}", saved_custom);
    try testing.expectEqual(@as(?bool, false), resolved_custom.styleValue.attributes.?.txtEnabled);

    const with_txt = try stylesParser.parse(a, "e0:{m2d txt:[c:white, s:12, o:80]}");
    const resolved_txt = (try resolveStyles(a, with_txt.value.ok))[0];
    try testing.expectEqual(@as(?bool, true), resolved_txt.styleValue.attributes.?.txtEnabled);
    try testing.expectEqual(common.ColorName.white, resolved_txt.styleValue.attributes.?.txtColor.?);
    try testing.expectEqual(@as(u16, 12), resolved_txt.styleValue.attributes.?.txtSize.?);
    try testing.expectEqual(@as(u8, 80), resolved_txt.styleValue.attributes.?.txtOpacity.?);
    try testing.expectEqualStrings("e0:{m2d txt:[c:white, s:12, o:80]}", try serializeStyleMinimal(a, "e0", resolved_txt));
    try testing.expectEqualStrings("e0:{m2d xy fixed last [mode:grid, line:[s:0, c: black, o: 100, e:none, j: none, d:none], fill:[c: black, n: 2], txt:[c: white, s: 12, f: default, o: 80], legend:none]}", try serializeStyle(a, resolved_txt));
}

test "serializeStyleMinimal saves a style that reads back the same" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // Every case here leans on something that a saved line can lose: a width in
    // units other than the default, a dashing pattern, an inherited base, a
    // coordinate system. A definition kept in a namespace outlives whatever it
    // was saved next to, so what comes back out of the parser has to mean what
    // went in, field for field.
    const cases = [_][]const u8{
        "e0:{vec2d xy fixed last}",
        "e0:{vec2d xy fixed last [l: 10]}",
        "e0:{vec2d xy fixed last [lG: 6]}",
        "e0:{vec2d xy fixed last [lL: 40]}",
        "e0:{vec2d xy fixed last [lO: 3]}",
        "e0:{vec2d xy fixed last [c: blue, o: 60]}",
        "e0:{vec2d xy fixed last [e: round, j: bevel]}",
        "e0:{vec2d polar fixed last [l: 10]}",
        "e0:{vec2d polar local all [l: 10]}",
        "e0:{vec2d xy fixed all [dG: [2, 3, 10] 5]}",
        "e0:{vec2d xy fixed last [dN: [4, 4] 0]}",
        "e0:{vec2d xy fixed last [dL: [1, 2] 3]}",
        "e0:{vec2d xy fixed last [d: [6, 2] 1]}",
        "e0:{vec2d xy fixed last [d: none]}",
        "e0:{pt2d xy fixed last [sh: square, s: 5, c: green, o: 70]}",
        "e0:{pt2d xy fixed last [sh: cross, s: 20]}",
        "e0:{poly2d}",
        "e0:{poly2d line:[l: 10, c: blue, o: 60, e: round, j: round, d: [2, 3] 5], fill:[c: red, o: 40], point:[sh: square, s: 8, c: green, o: 90]}",
        "e0:{poly2d polar origin all fill:[o: 0], point:[none]}",
        "e0:{poly2d [sh: square, s: 20]}",
        "e0:{poly2d line:[lO: 0, c: red]}",
        "e0:{poly2d line:none fill:none}",
        "e0:{poly2d point:[none, sh: square, s: 8, c: green]}",
        "e0:{m2d}",
        "e0:{m2d fill:[c: red, n: 3]}",
        "e0:{m2d fill:[n: 4]}",
        "e0:{m2d line:none}",
        "e0:{m2d line:[s: 1, c: red, o: 50]}",
        "e0:{m2d line:[lO: 1, c: red, o: 50]}",
        "e0:{m2d line:[l: 2, e: round, j: bevel, d: [2, 3] 5], fill:[c: blue, n: 3]}",
        "e0:{m2d txt:none}",
        "e0:{m2d txt:[c:black]}",
        "e0:{m2d txt:[c:white, s:12, o:80, f:default]}",
        "e0:{m2d line:[s:1, c:grey], fill:[c:steelblue, n:4], txt:[c:blue, s:14]}",
        "e0:{m2d legend:none}",
        "e0:{m2d legend:[dx:20, dy:16, o:right]}",
        "e0:{m2d legend:[dimx:30, dimy:12, o:down, min:-5.5, max:10.25, txt:[c:black, s:12], border:[w:1, c:grey], line:[s:1, c:white]]}",
        "e0:{m2d legend:[o:left, txt:none, line:none, border:none]}",
        "e0:{m2d legend:[line:[l:1, c:white], border:[w:2, c:grey]]}",
        "e0:{m2d legend:[line:[s:1], border:[w:2]]}",
        "e0:{m2d legend:[line:[lO:1], border:[w:0]]}",
        "e0:{m2d legend:[border:[c:grey]]}",
        "e0:{m2d legend:[o:right, txt:[c:black, s:12, o:left, opacity:80]]}",
        "e0:{m2d legend:[o:left, txt:[o:right]]}",
        "e0:{m2d legend:[o:down, txt:[o:up, opacity:60]]}",
        "e0:{m2d legend:[o:up, txt:[o:down], border:[w:12]]}",
        "e0:{m2d legend:[o:right, border:[s:15, w:1, c:grey]]}",
        "e0:{m2d legend:[border:[spacing:20]]}",
        "e0:{m2d mode:contour}",
        "e0:{m2d mode:grid, fill:[c:red, n:3]}",
        "e0:{m2d mode:contour, lines:[n:8, c:red, w:2]}",
        "e0:{m2d mode:contour, lines:[n:3, txt:[c:black, s:12, opacity:80]]}",
        "e0:{m2d mode:contour, lines:[n:3, txt:none]}",
        "e0:{m2d lines:[n:4]}",
        "e0:{m2d mode:contour, lines:[n:3, txt:[o:6, c:black, s:12]]}",
        "e0:{m2d mode:contour, lines:[txt:[o:6u]]}",
        "e0:{m2d mode:contour, lines:[txt:[o:3d]]}",
        "e0:{m2d mode:contour, lines:[txt:[o:[12u]]]}",
        "e0:{m2d mode:contour, lines:[txt:[o:[12u, 12d]]]}",
        "e0:{m2d mode:contour, lines:[n:3, c:red, w:2, fill:on]}",
    };

    for (cases) |case| {
        const parsed = try stylesParser.parse(a, case);
        const before = (try resolveStyles(a, parsed.value.ok))[0];

        const saved = try serializeStyleMinimal(a, "e0", before);
        const reparsed = try stylesParser.parse(a, saved);
        const after = (try resolveStyles(a, reparsed.value.ok))[0];

        testing.expectEqualDeep(before.styleValue, after.styleValue) catch |err| {
            std.debug.print("\nsaved from `{s}`\n  as `{s}`\n  before {any}\n  after  {any}\n", .{ case, saved, before.styleValue, after.styleValue });
            return err;
        };
    }
}

test "m2d legend border width, line s width and txt location" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const parsed = try stylesParser.parse(a, "e0:{m2d legend:[o:right, line:[s:2, c:white], border:[w:1, c:grey], txt:[o:left, s:12, opacity:75]]}");
    try testing.expect(parsed.value == .ok);
    const resolved = try resolveStyles(a, parsed.value.ok);
    const legend = resolved[0].styleValue.attributes.?.legend.?;
    try testing.expect(legend.enabled);
    try testing.expectEqual(LineWidthType{ .reference = .output, .value = 2 }, legend.line.?.lineWidth.?);
    try testing.expectEqual(LineWidthType{ .reference = .output, .value = 1 }, legend.border.?.lineWidth.?);
    try testing.expectEqual(LegendOrientation.left, legend.txt.?.location.?);
    try testing.expectEqual(@as(u8, 75), legend.txt.?.opacity.?);

    const debug_text = try serializeStyle(a, resolved[0]);
    try testing.expect(std.mem.indexOf(u8, debug_text, "line:[s:2,") != null);
    try testing.expect(std.mem.indexOf(u8, debug_text, "border:[w:1,") != null);
    try testing.expect(std.mem.indexOf(u8, debug_text, "lO:") == null);
    try testing.expect(std.mem.indexOf(u8, debug_text, "sp:") == null);
    try testing.expect(std.mem.indexOf(u8, debug_text, "o:left") != null);
    try testing.expect(std.mem.indexOf(u8, debug_text, "opacity:75") != null);

    const default_border_w = try stylesParser.parse(a, "e0:{m2d legend:[border:[c:grey]]}");
    const resolved_default_border = try resolveStyles(a, default_border_w.value.ok);
    const default_border_debug = try serializeStyle(a, resolved_default_border[0]);
    try testing.expect(std.mem.indexOf(u8, default_border_debug, "border:[w:1, c:grey,") != null);

    const bad_txt_loc = try stylesParser.parse(a, "e0:{m2d legend:[o:right, txt:[o:up]]}");
    try testing.expect(bad_txt_loc.value == .err or bad_txt_loc.index != "e0:{m2d legend:[o:right, txt:[o:up]]}".len);
}

test "m2d legend border spacing" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const parsed = try stylesParser.parse(a, "e0:{m2d legend:[o:right, border:[s:15, w:1, c:grey]]}");
    try testing.expect(parsed.value == .ok);
    const resolved = try resolveStyles(a, parsed.value.ok);
    const legend = resolved[0].styleValue.attributes.?.legend.?;
    try testing.expectEqual(@as(u16, 15), legend.border.?.spacing.?);
    try testing.expectEqual(LineWidthType{ .reference = .output, .value = 1 }, legend.border.?.lineWidth.?);
    const debug_text = try serializeStyle(a, resolved[0]);
    try testing.expect(std.mem.indexOf(u8, debug_text, "s:15") != null);
    try testing.expect(std.mem.indexOf(u8, debug_text, "border:[w:1,") != null);

    const alias = try stylesParser.parse(a, "e0:{m2d legend:[border:[spacing:20]]}");
    try testing.expect(alias.value == .ok);
    const alias_resolved = try resolveStyles(a, alias.value.ok);
    try testing.expectEqual(@as(u16, 20), alias_resolved[0].styleValue.attributes.?.legend.?.border.?.spacing.?);

    // `s` in legend `line` still means line thickness, not spacing.
    const line_s = try stylesParser.parse(a, "e0:{m2d legend:[line:[s:2], border:[s:15]]}");
    try testing.expect(line_s.value == .ok);
    const line_resolved = try resolveStyles(a, line_s.value.ok);
    const line_legend = line_resolved[0].styleValue.attributes.?.legend.?;
    try testing.expectEqual(LineWidthType{ .reference = .output, .value = 2 }, line_legend.line.?.lineWidth.?);
    try testing.expect(line_legend.line.?.spacing == null);
    try testing.expectEqual(@as(u16, 15), line_legend.border.?.spacing.?);
}

test "m2d mode attribute" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // Default is grid, also when written explicitly.
    const default_resolved = try resolveStyles(a, (try stylesParser.parse(a, "e0:{m2d}")).value.ok);
    try testing.expectEqual(M2dMode.grid, default_resolved[0].styleValue.attributes.?.mode.?);
    const grid_resolved = try resolveStyles(a, (try stylesParser.parse(a, "e0:{m2d mode:grid}")).value.ok);
    try testing.expectEqual(M2dMode.grid, grid_resolved[0].styleValue.attributes.?.mode.?);

    const contour_parsed = try stylesParser.parse(a, "e0:{m2d mode:contour}");
    try testing.expect(contour_parsed.value == .ok);
    const contour_resolved = try resolveStyles(a, contour_parsed.value.ok);
    try testing.expectEqual(M2dMode.contour, contour_resolved[0].styleValue.attributes.?.mode.?);
    const debug_text = try serializeStyle(a, contour_resolved[0]);
    try testing.expect(std.mem.indexOf(u8, debug_text, "mode:contour") != null);
    try testing.expectEqualStrings("e0:{m2d mode:contour}", try serializeStyleMinimal(a, "e0", contour_resolved[0]));

    const invalid = try stylesParser.parse(a, "e0:{m2d mode:bogus}");
    try testing.expect(invalid.value == .err or invalid.index != "e0:{m2d mode:bogus}".len);
}

test "m2d contour lines block" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // No `lines` block by default, and contour debug shows the defaults.
    const default_resolved = try resolveStyles(a, (try stylesParser.parse(a, "e0:{m2d}")).value.ok);
    try testing.expect(default_resolved[0].styleValue.attributes.?.lines == null);
    const contour_only = try resolveStyles(a, (try stylesParser.parse(a, "e0:{m2d mode:contour}")).value.ok);
    try testing.expect(contour_only[0].styleValue.attributes.?.lines == null);
    const contour_debug = try serializeStyle(a, contour_only[0]);
    try testing.expect(std.mem.indexOf(u8, contour_debug, "lines:[n:5, c:black, w:1, txt:none]") != null);
    const grid_debug = try serializeStyle(a, default_resolved[0]);
    try testing.expect(std.mem.indexOf(u8, grid_debug, "lines:[") == null);

    const parsed = try stylesParser.parse(a, "e0:{m2d mode:contour, lines:[n:8, c:red, w:2, txt:[c:black, s:12, opacity:80]]}");
    try testing.expect(parsed.value == .ok);
    const resolved = try resolveStyles(a, parsed.value.ok);
    const lines = resolved[0].styleValue.attributes.?.lines.?;
    try testing.expectEqual(@as(u8, 8), lines.n.?);
    try testing.expectEqual(common.ColorName.red, lines.color.?);
    try testing.expectEqual(@as(u16, 2), lines.width.?);
    try testing.expectEqual(common.ColorName.black, lines.txt.?.color.?);
    try testing.expectEqual(@as(u16, 12), lines.txt.?.size.?);
    try testing.expectEqual(@as(u8, 80), lines.txt.?.opacity.?);
    const debug_text = try serializeStyle(a, resolved[0]);
    try testing.expect(std.mem.indexOf(u8, debug_text, "lines:[n:8, c:red, w:2,") != null);
    try testing.expectEqualStrings("e0:{m2d mode:contour, lines:[n:8, c:red, w:2, txt:[c:black, s:12, opacity:80]]}", try serializeStyleMinimal(a, "e0", resolved[0]));

    // txt:none and n:0 validation.
    const no_txt = try resolveStyles(a, (try stylesParser.parse(a, "e0:{m2d mode:contour, lines:[n:3, txt:none]}")).value.ok);
    try testing.expectEqual(false, no_txt[0].styleValue.attributes.?.lines.?.txt.?.enabled.?);
    const zero_n = try stylesParser.parse(a, "e0:{m2d mode:contour, lines:[n:0]}");
    try testing.expect(zero_n.value == .err or zero_n.index != "e0:{m2d mode:contour, lines:[n:0]}".len);

    // Inheritance merges lines field by field.
    const inherited = try resolveStyles(a, (try stylesParser.parse(a, "e0:{m2d mode:contour, lines:[n:8, c:red]}, e1: e0 {lines:[w:3]}")).value.ok);
    const merged = inherited[1].styleValue.attributes.?.lines.?;
    try testing.expectEqual(@as(u8, 8), merged.n.?);
    try testing.expectEqual(common.ColorName.red, merged.color.?);
    try testing.expectEqual(@as(u16, 3), merged.width.?);
}

test "m2d contour lines fill attribute" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const default_resolved = try resolveStyles(a, (try stylesParser.parse(a, "e0:{m2d mode:contour}")).value.ok);
    try testing.expect(default_resolved[0].styleValue.attributes.?.lines == null);

    const on = try resolveStyles(a, (try stylesParser.parse(a, "e0:{m2d mode:contour, lines:[n:3, c:red, w:2, fill:on]}")).value.ok);
    const lines = on[0].styleValue.attributes.?.lines.?;
    try testing.expectEqual(ContourFill.on, lines.fill.?);
    const debug_text = try serializeStyle(a, on[0]);
    try testing.expect(std.mem.indexOf(u8, debug_text, "fill:on") != null);
    try testing.expectEqualStrings("e0:{m2d mode:contour, lines:[n:3, c:red, w:2, fill:on]}", try serializeStyleMinimal(a, "e0", on[0]));

    const off = try resolveStyles(a, (try stylesParser.parse(a, "e0:{m2d mode:contour, lines:[fill:none]}")).value.ok);
    try testing.expectEqual(ContourFill.none, off[0].styleValue.attributes.?.lines.?.fill.?);
    const bad = try stylesParser.parse(a, "e0:{m2d mode:contour, lines:[fill:bogus]");
    try testing.expect(bad.value == .err or bad.index != "e0:{m2d mode:contour, lines:[fill:bogus]".len);
}

test "m2d contour txt clock and label side" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const r1 = try resolveStyles(a, (try stylesParser.parse(a, "e0:{m2d mode:contour, lines:[n:3, txt:[o:6]]}")).value.ok);
    const t1 = r1[0].styleValue.attributes.?.lines.?.txt.?;
    try testing.expectEqual(@as(usize, 1), t1.clocks.?.len);
    try testing.expectEqual(ContourClock{ .hour = 6, .side = .up }, t1.clocks.?[0]);

    const r2 = try resolveStyles(a, (try stylesParser.parse(a, "e0:{m2d mode:contour, lines:[txt:[o:6u]]}")).value.ok);
    try testing.expectEqual(ContourClock{ .hour = 6, .side = .up }, r2[0].styleValue.attributes.?.lines.?.txt.?.clocks.?[0]);
    const dbg2 = try serializeStyle(a, r2[0]);
    try testing.expect(std.mem.indexOf(u8, dbg2, "o:6u") != null);
    try testing.expectEqualStrings("e0:{m2d mode:contour, lines:[txt:[o:6u]]}", try serializeStyleMinimal(a, "e0", r2[0]));

    const r3 = try resolveStyles(a, (try stylesParser.parse(a, "e0:{m2d mode:contour, lines:[txt:[o:3d]]}")).value.ok);
    try testing.expectEqual(ContourClock{ .hour = 3, .side = .down }, r3[0].styleValue.attributes.?.lines.?.txt.?.clocks.?[0]);
    try testing.expectEqualStrings("e0:{m2d mode:contour, lines:[txt:[o:3d]]}", try serializeStyleMinimal(a, "e0", r3[0]));

    const r4 = try resolveStyles(a, (try stylesParser.parse(a, "e0:{m2d mode:contour, lines:[txt:[c:black, s:12, opacity:80]]}")).value.ok);
    try testing.expectEqual(@as(u8, 80), r4[0].styleValue.attributes.?.lines.?.txt.?.opacity.?);
    try testing.expect(r4[0].styleValue.attributes.?.lines.?.txt.?.clocks == null);
    const dbg4 = try serializeStyle(a, r4[0]);
    try testing.expect(std.mem.indexOf(u8, dbg4, "o:12u") != null);

    const r5 = try resolveStyles(a, (try stylesParser.parse(a, "e0:{m2d mode:contour, lines:[txt:[o:[12u]]]}")).value.ok);
    try testing.expectEqualSlices(ContourClock, &.{.{ .hour = 12, .side = .up }}, r5[0].styleValue.attributes.?.lines.?.txt.?.clocks.?);
    try testing.expectEqualStrings("e0:{m2d mode:contour, lines:[txt:[o:12u]]}", try serializeStyleMinimal(a, "e0", r5[0]));

    const r6 = try resolveStyles(a, (try stylesParser.parse(a, "e0:{m2d mode:contour, lines:[txt:[o:[12u, 12d, 3]]]}")).value.ok);
    try testing.expectEqualSlices(ContourClock, &.{ .{ .hour = 12, .side = .up }, .{ .hour = 12, .side = .down }, .{ .hour = 3, .side = .up } }, r6[0].styleValue.attributes.?.lines.?.txt.?.clocks.?);
    try testing.expectEqualStrings("e0:{m2d mode:contour, lines:[txt:[o:[12u, 12d, 3u]]]}", try serializeStyleMinimal(a, "e0", r6[0]));
    const dbg6 = try serializeStyle(a, r6[0]);
    try testing.expect(std.mem.indexOf(u8, dbg6, "o:[12u, 12d, 3u]") != null);

    const bad_cases = [_][]const u8{
        "e0:{m2d mode:contour, lines:[txt:[o:0]]}",
        "e0:{m2d mode:contour, lines:[txt:[o:13]]}",
        "e0:{m2d mode:contour, lines:[txt:[o:6x]]}",
        "e0:{m2d mode:contour, lines:[txt:[o:6t]]}",
        "e0:{m2d mode:contour, lines:[txt:[o:6o]]}",
        "e0:{m2d mode:contour, lines:[txt:[o:[]]]}",
        "e0:{m2d mode:contour, lines:[txt:[o:[12u, 0]]]}",
        "e0:{m2d mode:contour, lines:[txt:[o:[13d]]]}",
        "e0:{m2d mode:contour, lines:[txt:[o:[12u, 6x]]]}",
        "e0:{m2d mode:contour, lines:[txt:[o:[12u]]]",
    };
    for (bad_cases) |bad| {
        const p = try stylesParser.parse(a, bad);
        try testing.expect(p.value == .err or p.index != bad.len);
    }
}

test "serializeStyleMinimal folds an inherited base into the saved line" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const parsed = try stylesParser.parse(a, "e0:{[l: 30, c: red]}, e1: e0{[c: blue]}, e2: e1{}");
    const resolved = try resolveStyles(a, parsed.value.ok);

    // The chain e2 -> e1 -> e0 has to come out as one line that names no base.
    const e1 = try serializeStyleMinimal(a, "e1", resolved[1]);
    try testing.expectEqualStrings("e1:{[l:30, c:blue]}", e1);
    const e2 = try serializeStyleMinimal(a, "e2", resolved[2]);
    try testing.expectEqualStrings("e2:{[l:30, c:blue]}", e2);
}

test "serializeStyleMinimal leaves every default out" {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const parsed = try stylesParser.parse(a, "e0:{vec2d xy fixed last}");
    const resolved = try resolveStyles(a, parsed.value.ok);
    try testing.expectEqualStrings("e0:{[]}", try serializeStyleMinimal(a, "e0", resolved[0]));

    // A point style keeps only what it set, and says so by naming its type.
    const points = try stylesParser.parse(a, "e0:{pt2d xy fixed last [sh: square]}");
    const point_resolved = try resolveStyles(a, points.value.ok);
    try testing.expectEqualStrings("e0:{pt2d [sh:square]}", try serializeStyleMinimal(a, "e0", point_resolved[0]));

    // Dashing the user turned off is not dashing, so it is left out with the
    // rest of the defaults rather than written out as `d: none`.
    const solid = try stylesParser.parse(a, "e0:{vec2d xy fixed last [d: none]}");
    const solid_resolved = try resolveStyles(a, solid.value.ok);
    try testing.expectEqualStrings("e0:{[]}", try serializeStyleMinimal(a, "e0", solid_resolved[0]));
}

/// Serializes a slice of resolved styles into a single comma-separated string.
pub fn serializeStyles(allocator: std.mem.Allocator, styles: []const Style) ![]const u8 {
    var parts = std.ArrayList([]const u8).empty;
    defer {
        for (parts.items) |p| allocator.free(p);
        parts.deinit(allocator);
    }

    for (styles, 0..) |style, i| {
        if (i > 0) try parts.append(allocator, try allocator.dupe(u8, ", "));
        const s = try serializeStyle(allocator, style);
        try parts.append(allocator, s);
    }

    return try std.mem.join(allocator, "", parts.items);
}
