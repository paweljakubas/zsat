const std = @import("std");
const cmdtest = @import("cmdtest");
const zigimg = @import("zigimg");
const testing = std.testing;

const zsat_path = "zsat";

fn pngPixel(png: []const u8, x: u32, y: u32) !zigimg.color.Rgba32 {
    var img = try zigimg.Image.fromMemory(testing.allocator, png);
    defer img.deinit(testing.allocator);
    if (img.pixelFormat() != .rgba32) try img.convert(testing.allocator, .rgba32);
    return img.pixels.rgba32[y * img.width + x];
}

fn pngRegionHasBlueInk(png: []const u8, x0: u32, y0: u32, x1: u32, y1: u32) !bool {
    var img = try zigimg.Image.fromMemory(testing.allocator, png);
    defer img.deinit(testing.allocator);
    if (img.pixelFormat() != .rgba32) try img.convert(testing.allocator, .rgba32);
    var y = y0;
    while (y < y1) : (y += 1) {
        var x = x0;
        while (x < x1) : (x += 1) {
            const px = img.pixels.rgba32[y * img.width + x];
            if (px.b > 180 and px.r < 80 and px.g < 80) return true;
        }
    }
    return false;
}

fn pngRegionHasRedInk(png: []const u8, x0: u32, y0: u32, x1: u32, y1: u32) !bool {
    var img = try zigimg.Image.fromMemory(testing.allocator, png);
    defer img.deinit(testing.allocator);
    if (img.pixelFormat() != .rgba32) try img.convert(testing.allocator, .rgba32);
    var y = y0;
    while (y < y1 and y < img.height) : (y += 1) {
        var x = x0;
        while (x < x1 and x < img.width) : (x += 1) {
            const px = img.pixels.rgba32[y * img.width + x];
            if (px.r > 150 and px.g < 80 and px.b < 80) return true;
        }
    }
    return false;
}

fn pngRegionHasDarkInk(png: []const u8, x0: u32, y0: u32, x1: u32, y1: u32) !bool {
    var img = try zigimg.Image.fromMemory(testing.allocator, png);
    defer img.deinit(testing.allocator);
    if (img.pixelFormat() != .rgba32) try img.convert(testing.allocator, .rgba32);
    var y = y0;
    while (y < y1 and y < img.height) : (y += 1) {
        var x = x0;
        while (x < x1 and x < img.width) : (x += 1) {
            const px = img.pixels.rgba32[y * img.width + x];
            // 1px strokes at integer coordinates anti-alias to 50% coverage,
            // so a black line can show up as (128,128,128), and a 25% shade
            // line around (208,208,208). Pure red/pink and white are excluded.
            if (px.r < 220 and px.g < 220 and px.b < 220) return true;
        }
    }
    return false;
}

fn pngIsFrameGrey(px: zigimg.color.Rgba32) bool {
    const r: i32 = px.r;
    const g: i32 = px.g;
    const b: i32 = px.b;
    return @abs(r - g) <= 2 and @abs(g - b) <= 2 and r >= 120 and r <= 235;
}

fn pngRedInkInsideGreyFrame(png: []const u8) !bool {
    var img = try zigimg.Image.fromMemory(testing.allocator, png);
    defer img.deinit(testing.allocator);
    if (img.pixelFormat() != .rgba32) try img.convert(testing.allocator, .rgba32);
    const w: u32 = @intCast(img.width);
    const h: u32 = @intCast(img.height);
    var min_x: u32 = w;
    var min_y: u32 = h;
    var max_x: u32 = 0;
    var max_y: u32 = 0;
    var red_count: usize = 0;
    for (0..h) |y| {
        for (0..w) |x| {
            const px = img.pixels.rgba32[y * img.width + x];
            if (px.r > 150 and px.g < 80 and px.b < 80) {
                red_count += 1;
                min_x = @min(min_x, @as(u32, @intCast(x)));
                min_y = @min(min_y, @as(u32, @intCast(y)));
                max_x = @max(max_x, @as(u32, @intCast(x)));
                max_y = @max(max_y, @as(u32, @intCast(y)));
            }
        }
    }
    if (red_count == 0) return false;
    const mid_x = (min_x + max_x) / 2;
    const mid_y = (min_y + max_y) / 2;

    var top_found = false;
    var y: u32 = min_y -| 200;
    while (y < min_y -| 1) : (y += 1) {
        var ok = true;
        var x: u32 = mid_x -| 6;
        while (x < mid_x + 7) : (x += 1) {
            if (!pngIsFrameGrey(img.pixels.rgba32[y * img.width + x])) ok = false;
        }
        if (ok) top_found = true;
    }
    var bot_found = false;
    y = max_y + 2;
    while (y < @min(h, max_y + 201)) : (y += 1) {
        var ok = true;
        var x: u32 = mid_x -| 6;
        while (x < mid_x + 7) : (x += 1) {
            if (!pngIsFrameGrey(img.pixels.rgba32[y * img.width + x])) ok = false;
        }
        if (ok) bot_found = true;
    }
    var left_found = false;
    var x: u32 = min_x -| 200;
    while (x < min_x -| 1) : (x += 1) {
        var ok = true;
        y = mid_y -| 5;
        while (y < @min(h, mid_y + 6)) : (y += 1) {
            if (!pngIsFrameGrey(img.pixels.rgba32[y * img.width + x])) ok = false;
        }
        if (ok) left_found = true;
    }
    var right_found = false;
    x = max_x + 2;
    while (x < @min(w, max_x + 201)) : (x += 1) {
        var ok = true;
        y = mid_y -| 5;
        while (y < @min(h, mid_y + 6)) : (y += 1) {
            if (!pngIsFrameGrey(img.pixels.rgba32[y * img.width + x])) ok = false;
        }
        if (ok) right_found = true;
    }
    return top_found and bot_found and left_found and right_found;
}

const RedAxisSpans = struct { count: usize, centers: [32]u32 };

/// Projects red label pixels onto the legend's stack axis (y for vertical
/// legends, x for horizontal ones) and returns the centers of the separated
/// runs. Runs closer than 8 px are merged so multi-character labels count as
/// one, while distinct labels stay separate when boxes are big enough.
fn redInkSpansOnAxis(png: *const LoadedPng, vertical: bool) RedAxisSpans {
    const limit: usize = if (vertical) png.img.height else png.img.width;
    var occupied: [4096]bool = @splat(false);
    for (0..png.img.height) |y| {
        for (0..png.img.width) |x| {
            const px = png.at(@intCast(x), @intCast(y));
            if (px.r > 150 and px.g < 80 and px.b < 80) {
                const idx: usize = if (vertical) y else x;
                if (idx < occupied.len) occupied[idx] = true;
            }
        }
    }
    var spans: RedAxisSpans = .{ .count = 0, .centers = @splat(0) };
    var i: usize = 0;
    while (i < @min(limit, occupied.len)) {
        if (!occupied[i]) {
            i += 1;
            continue;
        }
        var run_end = i;
        var j = i + 1;
        while (j < @min(limit, occupied.len)) : (j += 1) {
            if (occupied[j]) {
                if (j - run_end > 8) break;
                run_end = j;
            }
        }
        if (spans.count < spans.centers.len) {
            spans.centers[spans.count] = @intCast((i + run_end) / 2);
            spans.count += 1;
        }
        i = run_end + 1;
    }
    return spans;
}

const LoadedPng = struct {
    img: zigimg.Image,
    raw: []u8,

    fn deinit(self: *LoadedPng) void {
        self.img.deinit(testing.allocator);
        testing.allocator.free(self.raw);
    }

    fn at(self: *const LoadedPng, x: u32, y: u32) zigimg.color.Rgba32 {
        return self.img.pixels.rgba32[y * self.img.width + x];
    }

    fn firstBlueAtRow(self: *const LoadedPng, y: u32) ?u32 {
        var x: u32 = 0;
        while (x < self.img.width) : (x += 1) {
            const px = self.at(x, y);
            if (px.b > 200 and px.r < 160 and px.g < 160) return x;
        }
        return null;
    }

    fn lastBlueAtRow(self: *const LoadedPng, y: u32) ?u32 {
        var x: u32 = @intCast(self.img.width);
        while (x > 0) {
            x -= 1;
            const px = self.at(x, y);
            if (px.b > 200 and px.r < 160 and px.g < 160) return x;
        }
        return null;
    }

    fn firstBlueAtCol(self: *const LoadedPng, x: u32) ?u32 {
        var y: u32 = 0;
        while (y < self.img.height) : (y += 1) {
            const px = self.at(x, y);
            if (px.b > 200 and px.r < 160 and px.g < 160) return y;
        }
        return null;
    }

    fn lastBlueAtCol(self: *const LoadedPng, x: u32) ?u32 {
        var y: u32 = @intCast(self.img.height);
        while (y > 0) {
            y -= 1;
            const px = self.at(x, y);
            if (px.b > 200 and px.r < 160 and px.g < 160) return y;
        }
        return null;
    }
};

fn loadPngFile(path: []const u8) !LoadedPng {
    const raw = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, path, testing.allocator, .limited(1 << 20));
    errdefer testing.allocator.free(raw);
    var img = try zigimg.Image.fromMemory(testing.allocator, raw);
    if (img.pixelFormat() != .rgba32) try img.convert(testing.allocator, .rgba32);
    return .{ .img = img, .raw = raw };
}

fn cleanupOutputFiles() void {
    var n: u32 = 0;
    while (true) : (n += 1) {
        const filename = std.fmt.allocPrint(std.heap.page_allocator, "output{d}.png", .{n}) catch break;
        defer std.heap.page_allocator.free(filename);
        std.Io.Dir.cwd().deleteFile(std.testing.io, filename) catch break;
    }
}

test "zsat version" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "version" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv });
    defer result.deinit();

    try testing.expect(std.mem.startsWith(u8, result.stdout, "0.5.0\n"));
    // Note: zli 5.1.1 appends a terminal cursor-show escape sequence (\x1b[?25h)
    // to stdout on command completion, so we no longer assert an exact length.
    try testing.expect(result.stdout.len > 8);
}

test "zsat draw" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[2,1.1]]" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw with invalid styles" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "invalid" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[2,1.1]]" });
    defer result.deinit();

    try testing.expect(std.mem.containsAtLeast(u8, result.stderr, 1, "failed to parse styles"));
}

test "zsat draw with malformed pt2d style attribute" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "e0:{pt2d [sh:triangle]}" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "{(1,1)}" });
    defer result.deinit();

    try testing.expect(std.mem.containsAtLeast(u8, result.stderr, 1, "failed to parse styles"));
}

test "zsat draw with malformed pt2d style size" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "e0:{pt2d [s:abc]}" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "{(1,1)}" });
    defer result.deinit();

    try testing.expect(std.mem.containsAtLeast(u8, result.stderr, 1, "failed to parse styles"));
}

test "zsat draw with pN style" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "p0:{pt2d [sh:square, s:15, c: grey]}", "--datum", "(pt) -> (pt -> p0)" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "{(1,1)}" });
    defer result.deinit();

    try testing.expectEqual(@as(u8, 0), result.code);
}

const test_config_content =
    \\- sleek
    \\e0:{vec2d xy fixed last [l:10, c: black, o: 100, e:none, j: none, d: none]}
    \\t0: {txt "txt" [c:red, s:20]}
    \\p0:{pt2d [sh:square, s:15, c: grey]}
    \\
    \\- namespace1
    \\e0:{vec2d xy fixed last [l:25, c: red, o: 100, e:none, j: none, d: none]}
    \\p1:{pt2d [sh:circle, s:30, c: blue]}
    \\
;

const TestConfig = struct {
    tmp: std.testing.TmpDir,
    home: []u8,
    env_map: std.process.Environ.Map,

    fn deinit(self: *TestConfig) void {
        self.env_map.deinit();
        std.testing.allocator.free(self.home);
        self.tmp.cleanup();
    }

    fn readContent(self: *TestConfig) ![]u8 {
        return self.tmp.dir.readFileAlloc(std.testing.io, ".config/zsat/zsat.conf", std.testing.allocator, .limited(1024 * 1024));
    }
};

fn writeTestConfig() !TestConfig {
    return writeTestConfigWith(test_config_content);
}

fn writeTestConfigWith(content: []const u8) !TestConfig {
    const io = std.testing.io;
    var tmp = std.testing.tmpDir(.{});
    errdefer tmp.cleanup();

    try tmp.dir.createDirPath(io, ".config/zsat");
    try tmp.dir.writeFile(io, .{ .sub_path = ".config/zsat/zsat.conf", .data = content });

    const home = try std.fmt.allocPrint(std.testing.allocator, ".zig-cache/tmp/{s}", .{tmp.sub_path});
    errdefer std.testing.allocator.free(home);

    var env_map: std.process.Environ.Map = .init(std.testing.allocator);
    errdefer env_map.deinit();
    try env_map.put("HOME", home);

    return .{ .tmp = tmp, .home = home, .env_map = env_map };
}

test "zsat draw with style from config namespace" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfig();
    defer fixture.deinit();

    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--debug", "--styles", "namespace1::e0" };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expectEqual(@as(u8, 0), result.code);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "c: red") != null);

    const p_argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--debug", "--styles", "namespace1::p1", "--datum", "(pt) -> (pt -> namespace1::p1)" };
    var p_result = try cmdtest.run(io, .{ .argv = p_argv, .stdin = "{(1,1)}", .env_map = &fixture.env_map });
    defer p_result.deinit();

    try testing.expectEqual(@as(u8, 0), p_result.code);
    try testing.expect(std.mem.indexOf(u8, p_result.stdout, "namespace1::p1:{pt2d") != null);
}

test "zsat draw keeps a qualified reference qualified unless it is aliased" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfig();
    defer fixture.deinit();

    // `namespace1::p1` is known by that name only: nothing is silently
    // imported under a bare `p1`.
    const bare_argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "namespace1::p1", "--datum", "(pt) -> (pt -> p1)" };
    var bare_result = try cmdtest.run(io, .{ .argv = bare_argv, .stdin = "{(1,1)}", .env_map = &fixture.env_map });
    defer bare_result.deinit();

    try testing.expect(bare_result.code != 0);
    try testing.expect(std.mem.indexOf(u8, bare_result.stderr, "Defined styles: namespace1::p1, e0.") != null);

    // An explicit alias gives the bare name: `p1: namespace1::p1`.
    const alias_argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "namespace1::p1, p1: namespace1::p1", "--datum", "(pt) -> (pt -> p1)" };
    var alias_result = try cmdtest.run(io, .{ .argv = alias_argv, .stdin = "{(1,1)}", .env_map = &fixture.env_map });
    defer alias_result.deinit();

    try testing.expectEqual(@as(u8, 0), alias_result.code);
}

test "zsat draw with multiple use namespace directives" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfig();
    defer fixture.deinit();

    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--debug", "--styles", "use sleek as s1, use namespace1 as s2, s1::e0, s2::e0", "--datum", "(vec) -> (vec -> s1::e0)" };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expectEqual(@as(u8, 0), result.code);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "s1::e0:{vec2d xy fixed last [l:10, c: black") != null);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "s2::e0:{vec2d xy fixed last [l:25, c: red") != null);
}

test "zsat draw with multiple use namespace directives requires alias" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfig();
    defer fixture.deinit();

    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "use sleek, use namespace1 as s2" };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expect(result.code != 0);
}

test "zsat draw with duplicate use alias" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfig();
    defer fixture.deinit();

    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "use sleek as s, use namespace1 as s" };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expect(result.code != 0);
}

test "zsat draw omitted datum ignores definitions merged in from the config" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfig();
    defer fixture.deinit();

    // The config brings in e0 and p0; the styles named here come first, and
    // only they take part in the association.
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--debug", "--styles", "e1:{vec2d [c:aqua]}, e2:{vec2d [c:red]}" };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[1,1]]\n[[0,1]]\n[[1,0]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expectEqual(@as(u8, 0), result.code);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "--datum '(vec, vec, vec) -> (vec -> e1, vec -> e2, vec -> e1)'") != null);
}

test "zsat draw with use namespace directive" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfig();
    defer fixture.deinit();

    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--debug", "--styles", "use namespace1" };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expectEqual(@as(u8, 0), result.code);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "--styles 'e0:{vec2d xy fixed last [l:25, c: red") != null);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "p1:{pt2d") != null);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "--datum '(vec) -> (vec -> e0)'") != null);
}

test "zsat draw debug expands default datum with multiple inputs" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--debug" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[1,1]]\n[[-1,1]]\n[[-1,-1]]" });
    defer result.deinit();

    try testing.expectEqual(@as(u8, 0), result.code);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "--datum '(vec, vec, vec) -> (vec -> e0, vec -> e0, vec -> e0)'") != null);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "--outputs '(out, out, out) -> ((anchor {(0.0,0.0)}) out, (anchor {(0.0,0.0)}) out, (anchor {(0.0,0.0)}) out)'") != null);
}

test "zsat draw rotates output ops when outputs are fewer than inputs" {
    const filenames = [_][]const u8{ "rot_a.png", "rot_b.png", "rot_c.png" };
    defer for (filenames) |f| std.Io.Dir.cwd().deleteFile(std.testing.io, f) catch {};

    const stdin_3 = "[[1,1]]\n[[-1,1]]\n[[-1,-1]]";
    const two_ops = "(out1,out2) -> ((anchor {(0,0)}) out1,(anchor {(100,100)}) out2)";

    // Three vectors, two ops: rows must use op0, op1, op0.
    var r1 = try cmdtest.run(std.testing.io, .{ .argv = &[_][]const u8{ zsat_path, "draw", "--out", "rot_a.png", "--outputs", two_ops }, .stdin = stdin_3 });
    defer r1.deinit();

    // The same rotation, spelled out explicitly with three outputs.
    var r2 = try cmdtest.run(std.testing.io, .{ .argv = &[_][]const u8{ zsat_path, "draw", "--out", "rot_b.png", "--outputs", "(out1,out2,out3) -> ((anchor {(0,0)}) out1,(anchor {(100,100)}) out2,(anchor {(0,0)}) out3)" }, .stdin = stdin_3 });
    defer r2.deinit();

    // Only two vectors: the picture a "drop" implementation would also produce.
    var r3 = try cmdtest.run(std.testing.io, .{ .argv = &[_][]const u8{ zsat_path, "draw", "--out", "rot_c.png", "--outputs", two_ops }, .stdin = "[[1,1]]\n[[-1,1]]" });
    defer r3.deinit();

    try testing.expectEqual(@as(u8, 0), r1.code);
    try testing.expectEqual(@as(u8, 0), r2.code);
    try testing.expectEqual(@as(u8, 0), r3.code);

    const a = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, "rot_a.png", std.testing.allocator, .limited(1 << 20));
    defer std.testing.allocator.free(a);
    const b = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, "rot_b.png", std.testing.allocator, .limited(1 << 20));
    defer std.testing.allocator.free(b);
    const c = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, "rot_c.png", std.testing.allocator, .limited(1 << 20));
    defer std.testing.allocator.free(c);

    // Rotation must reproduce the explicit spelling...
    try testing.expectEqualSlices(u8, a, b);
    // ...and must NOT drop the third vector.
    try testing.expect(!std.mem.eql(u8, a, c));
}

test "zsat draw debug shows rotated outputs" {
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--debug", "--outputs", "(out1,out2) -> ((anchor {(0,0)}) out1,(anchor {(1,1)}) out2)" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[1,1]]\n[[-1,1]]\n[[-1,-1]]" });
    defer result.deinit();

    try testing.expectEqual(@as(u8, 0), result.code);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "--outputs '(out1, out2, out1) -> ((anchor {(0.0,0.0)}) out1, (anchor {(1.0,1.0)}) out2, (anchor {(0.0,0.0)}) out1)'") != null);
}

test "zsat draw with use namespace directive with alias" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfig();
    defer fixture.deinit();

    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--debug", "--styles", "use namespace1 as s, s::e0, s::p1", "--datum", "(vec) -> (vec -> s::e0)" };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expectEqual(@as(u8, 0), result.code);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "s::e0:{vec2d xy fixed last [l:25, c: red") != null);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "s::p1:{pt2d") != null);
}

test "zsat draw pulls in only the definitions an aliased import is asked for" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfig();
    defer fixture.deinit();

    // `s::t0` is referenced, so it comes in; `s::e0` is not, so it stays out.
    // Were the whole namespace pulled in, `s::e0` would shadow the `e0:` the
    // user defined here the moment the implicit datum reached for the first
    // named style.
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--debug", "--styles", "use sleek as s, s::t0, e0:{vec2d [c:aqua]}" };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expectEqual(@as(u8, 0), result.code);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "--styles 'e0:{vec2d xy fixed last [l:10, c: aqua") != null);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "t0: {txt") != null);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "s::e0") == null);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "s::p0") == null);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "--datum '(vec) -> (vec -> e0)'") != null);
}

test "zsat draw reaches a base under an alias without importing the namespace" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfig();
    defer fixture.deinit();

    // `p1` inherits from `s::p0`; the aliased import must supply that base even
    // though it brings in no other definition of `sleek`.
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--debug", "--styles", "use sleek as s, p1: s::p0{[s: 9]}", "--datum", "(pt) -> (pt -> p1)" };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "{(1,1)}", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expectEqual(@as(u8, 0), result.code);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "s::p0:{pt2d") != null);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "s::e0") == null);
}

test "zsat draw shows borders and axes expanded in --debug" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfigWith(all_kinds_config_content);
    defer fixture.deinit();

    // The border is used by the pane and the axes by --outputs, so --debug has
    // to spell all of them out, expanded, next to the styles rather than leave
    // the reader to infer them from the pane and output lines.
    const argv = &[_][]const u8{
        zsat_path,
        "draw",
        "--out",
        "/dev/null",
        "--debug",
        "--styles",
        "use all as s, s::b0, a0: s::a0{ticks:[pos:0,0.5]}, a1: a0{ticks:[pos:0.25]}, e0:{vec2d}",
        "--datum",
        "(vec) -> (vec -> e0)",
    };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expectEqual(@as(u8, 0), result.code);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "s::b0: {border [w:5") != null);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "s::a0: {") != null);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "a0: {ticks:[pos:0,0.5]}") != null);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "a1: {ticks:[pos:0.25]}") != null);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "s::e0") == null);
}

/// A namespace holding one definition of every kind, so that the alias can be
/// exercised for text, border and axis as well as for styles.
const all_kinds_config_content =
    \\- all
    \\e0:{vec2d}
    \\p0:{pt2d [sh:square, c: grey]}
    \\t0:{txt "aliased" [c:red]}
    \\a0:{axis}
    \\b0:{border [w:5]}
    \\
;

/// A namespace imported without an alias, so that its definitions keep their
/// bare names and a later one can redefine them.
const bare_import_config_content =
    \\- base
    \\e0:{vec2d [l:10, c: blue]}
    \\t0:{txt "imported"}
    \\a0:{axis line:[c:blue]}
    \\p0:{pt2d [sh:square, c: grey]}
    \\b0:{border [w:5]}
    \\
;

test "zsat draw reaches every kind through a namespace imported without an alias" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfigWith(bare_import_config_content);
    defer fixture.deinit();

    const argv = &[_][]const u8{
        zsat_path,
        "draw",
        "--out",
        "/dev/null",
        "--styles",
        "use base",
        "--datum",
        "(vec) -> (vec -> e0)",
        "--outputs",
        "(out) -> ((a {(0,0)}) out, (a {(0.5,0.5)}) t0)",
        "--panes",
        "p0:{size: 600x600, border: b0}",
    };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw lets a definition after an import override it" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfigWith(bare_import_config_content);
    defer fixture.deinit();

    const argv = &[_][]const u8{
        zsat_path,
        "draw",
        "--out",
        "/dev/null",
        "--debug",
        "--styles",
        "use base, e0:{vec2d [l:99, c: red]}, e1: e0{}",
        "--datum",
        "(vec) -> (vec -> e1)",
    };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    // `e1` inherits the redefinition that came before it, not the `e0` that
    // `use base` brought in.
    try testing.expectEqual(@as(u8, 0), result.code);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "e0:{vec2d xy fixed last [l:99, c: red") != null);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "e1:{vec2d xy fixed last [l:99, c: red") != null);
}

test "zsat draw names a definition an import already brought in" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfigWith(bare_import_config_content);
    defer fixture.deinit();

    // A bare key after `use ns` is not a new definition but a name for one the
    // import brought in, which is why it needs no body.
    const argv = &[_][]const u8{
        zsat_path,
        "draw",
        "--out",
        "/dev/null",
        "--styles",
        "use base, e0, t0, a0",
        "--datum",
        "(vec) -> (vec -> e0)",
        "--outputs",
        "(out) -> ((a {(0,0)}) out, (a {(0.5,0.5)}) t0)",
        "--panes",
        "p0:{size: 600x600, border: b0}",
    };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw says which definitions a bare key could have named" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfigWith(bare_import_config_content);
    defer fixture.deinit();

    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "use base, e5", "--outputs", "(out) -> (out)" };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expect(result.code != 0);
    try testing.expect(std.mem.indexOf(u8, result.stderr, "'e5' names no definition in --styles. Defined: e0, t0, a0, p0, b0.") != null);
}

test "zsat draw does not let a bare key reach an aliased definition" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfigWith(bare_import_config_content);
    defer fixture.deinit();

    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "use base as s, s::e0, e0", "--outputs", "(out) -> (out)" };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expect(result.code != 0);
    try testing.expect(std.mem.indexOf(u8, result.stderr, "'e0' names no definition in --styles. Defined: s::e0") != null);
}

test "zsat draw requires the prefix when a namespace is imported under an alias" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfigWith(bare_import_config_content);
    defer fixture.deinit();

    // Importing without an alias keeps the bare names; importing with one
    // moves them, so the bare name stops resolving.
    const argv = &[_][]const u8{
        zsat_path,
        "draw",
        "--out",
        "/dev/null",
        "--styles",
        "use base as s, s::e0, s::p0",
        "--datum",
        "(vec) -> (vec -> p0)",
    };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expect(result.code != 0);
    try testing.expect(std.mem.indexOf(u8, result.stderr, "--datum draws with style 'p0', which --styles does not define.") != null);
    try testing.expect(std.mem.indexOf(u8, result.stderr, "s::p0") != null);
}

test "zsat draw names a text and a border from an aliased namespace" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfigWith(all_kinds_config_content);
    defer fixture.deinit();

    const argv = &[_][]const u8{
        zsat_path,
        "draw",
        "--out",
        "/dev/null",
        "--styles",
        "use all as s, s::e0, s::t0, s::b0",
        "--datum",
        "(vec) -> (vec -> s::e0)",
        "--outputs",
        "(out) -> ((a {(0,0)}) out, (a {(0.5,0.5)}) s::t0)",
        "--panes",
        "p0:{size: 600x600, border: s::b0}",
    };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw names an axis from an aliased namespace" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfigWith(all_kinds_config_content);
    defer fixture.deinit();

    const argv = &[_][]const u8{
        zsat_path,
        "draw",
        "--out",
        "/dev/null",
        "--styles",
        "use all as s, s::e0, s::a0",
        "--datum",
        "(vec) -> (vec -> s::e0)",
        "--outputs",
        "(out) -> (out, ft {(0,-0.1)} {(1.1,-0.1)} s::a0)",
    };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw inherits an axis from an aliased namespace" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfigWith(all_kinds_config_content);
    defer fixture.deinit();

    const argv = &[_][]const u8{
        zsat_path,
        "draw",
        "--out",
        "/dev/null",
        "--styles",
        "use all as s, s::e0, s::a0, a1: s::a0{ticks:[pos:0,0.1,..,1.1]}",
        "--datum",
        "(vec) -> (vec -> s::e0)",
        "--outputs",
        "(out) -> (out, ft {(0,-0.1)} {(1.1,-0.1)} a1)",
    };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw inherits line and point styles from an aliased namespace" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfigWith(all_kinds_config_content);
    defer fixture.deinit();

    const argv = &[_][]const u8{
        zsat_path,
        "draw",
        "--out",
        "/dev/null",
        "--debug",
        "--styles",
        "use all as s, e1: s::e0{[c: red]}, p1: s::p0{[s: 4]}",
        "--datum",
        "(vec) -> (vec -> e1)",
    };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    // `e1` keeps the line width of its base and only overrides the colour,
    // `p1` keeps the shape and colour of its base and only overrides the size.
    try testing.expectEqual(@as(u8, 0), result.code);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "e1:{vec2d xy fixed last [l:10, c: red") != null);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "p1:{pt2d xy fixed last [sh:square, s:4, c: grey") != null);
}

test "zsat draw reports the collected name when a bare name is used through an alias" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfigWith(all_kinds_config_content);
    defer fixture.deinit();

    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "use all as s, s::b0", "--panes", "p0:{size: 600x600, border: b0}" };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expect(result.code != 0);
    try testing.expect(std.mem.indexOf(u8, result.stderr, "border 'b0' is not defined in --styles. Defined border: s::b0.") != null);
}

test "zsat draw reports the collected axis name when a bare name is used through an alias" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfigWith(all_kinds_config_content);
    defer fixture.deinit();

    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "use all as s, s::a0", "--outputs", "(out) -> (out, ft {(0,-0.1)} {(1.1,-0.1)} a0)" };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expect(result.code != 0);
    try testing.expect(std.mem.indexOf(u8, result.stderr, "axis 'a0' is not defined in --styles. Defined axis: s::a0.") != null);
}

test "zsat draw with use of unknown namespace" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfig();
    defer fixture.deinit();

    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "use missing_namespace" };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expect(result.code != 0);
    try testing.expect(std.mem.indexOf(u8, result.stderr, "namespace 'missing_namespace' was requested") != null);
    try testing.expect(std.mem.indexOf(u8, result.stderr, "Defined namespaces: sleek, namespace1.") != null);
}

test "zsat draw lists available namespaces on error" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfig();
    defer fixture.deinit();

    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "gone::e0" };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expect(result.code != 0);
    try testing.expect(std.mem.indexOf(u8, result.stderr, "namespace 'gone' was requested") != null);
    try testing.expect(std.mem.indexOf(u8, result.stderr, "Defined namespaces: sleek, namespace1.") != null);
}

test "zsat draw lists available keys on missing key error" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfig();
    defer fixture.deinit();

    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "namespace1::xyz" };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expect(result.code != 0);
    try testing.expect(std.mem.indexOf(u8, result.stderr, "key 'xyz' is not present in namespace 'namespace1'.") != null);
    try testing.expect(std.mem.indexOf(u8, result.stderr, "Defined keys: e0, p1.") != null);
}

test "zsat draw reports alias in missing key error" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfig();
    defer fixture.deinit();

    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "use sleek as s1, use namespace1 as s2, s2::nope" };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expect(result.code != 0);
    try testing.expect(std.mem.indexOf(u8, result.stderr, "key 'nope' is not present in namespace 'namespace1' (imported as 's2').") != null);
    try testing.expect(std.mem.indexOf(u8, result.stderr, "Defined keys: e0, p1.") != null);
}

test "zsat draw reports missing namespace before missing key" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfig();
    defer fixture.deinit();

    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "gone::xyz" };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expect(result.code != 0);
    try testing.expect(std.mem.indexOf(u8, result.stderr, "namespace 'gone' was requested") != null);
}

test "zsat draw saves a style into a new namespace" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfig();
    defer fixture.deinit();

    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--save", "myns::e5", "--styles", "e5:{vec2d xy fixed last [c: blue]}" };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expectEqual(@as(u8, 0), result.code);

    const content = try fixture.readContent();
    defer std.testing.allocator.free(content);
    try testing.expect(std.mem.indexOf(u8, content, "- myns\n") != null);
    // The colour is the only thing that is not a default, so it is the only
    // thing the saved line has to say.
    try testing.expect(std.mem.indexOf(u8, content, "e5:{[c:blue]}\n") != null);
    try testing.expect(std.mem.indexOf(u8, content, test_config_content) != null);

    const use_argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--debug", "--styles", "myns::e5" };
    var use_result = try cmdtest.run(io, .{ .argv = use_argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer use_result.deinit();

    try testing.expectEqual(@as(u8, 0), use_result.code);
    try testing.expect(std.mem.indexOf(u8, use_result.stdout, "c: blue") != null);
}

test "zsat draw saves an inherited style as a complete definition" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfig();
    defer fixture.deinit();

    // `e2` inherits through `e1` from `e0`, and the settings that only come
    // from a base have to travel with it: the namespace it lands in cannot
    // resolve `e0` or `e1`, so a saved line naming either would not load.
    const styles = "e0:{[l:30, c:red]}, e1: e0{[c:blue]}, e2: e1{}";
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--save", "myns::e2", "--styles", styles };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expectEqual(@as(u8, 0), result.code);

    const content = try fixture.readContent();
    defer std.testing.allocator.free(content);

    // The whole chain is folded into one line that names no base, and the
    // settings still at their default are left out.
    try testing.expect(std.mem.indexOf(u8, content, "e2:{[l:30, c:blue]}\n") != null);
    try testing.expect(std.mem.indexOf(u8, content, "e2: e1\n") == null);

    // Loaded on its own from the saved namespace, it draws what it did before.
    const use_argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--debug", "--styles", "myns::e2" };
    var use_result = try cmdtest.run(io, .{ .argv = use_argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer use_result.deinit();

    try testing.expectEqual(@as(u8, 0), use_result.code);
    try testing.expect(std.mem.indexOf(u8, use_result.stdout, "c: blue") != null);
    try testing.expect(std.mem.indexOf(u8, use_result.stdout, "l:30") != null);
}

test "zsat draw saves a style that came from another namespace" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    const config_with_style =
        \\- extra
        \\e3: e0 {[c: green]}
        \\
    ;
    var fixture = try writeTestConfigWith(config_with_style);
    defer fixture.deinit();

    // `e3` only exists as `x::e3` once the namespace is brought in, so the
    // saved line has to come from that definition rather than from whatever
    // else the key `e3` happens to name here.
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--save", "myns::e3", "--styles", "use extra as x" };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expectEqual(@as(u8, 0), result.code);

    const content = try fixture.readContent();
    defer std.testing.allocator.free(content);
    try testing.expect(std.mem.indexOf(u8, content, "e3:{[c:green]}\n") != null);
    try testing.expect(std.mem.indexOf(u8, content, "e3: e0\n") == null);
}

test "zsat draw saves a point style as a complete definition" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfig();
    defer fixture.deinit();

    const styles = "p0:{pt2d [sh:square, s:15, c: grey]}, p1: p0{[c:blue]}";
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--save", "myns::p1", "--styles", styles };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expectEqual(@as(u8, 0), result.code);

    const content = try fixture.readContent();
    defer std.testing.allocator.free(content);
    try testing.expect(std.mem.indexOf(u8, content, "p1:{pt2d [sh:square, s:15, c:blue]}\n") != null);
}

test "zsat draw refuses --overwrite without --save" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfig();
    defer fixture.deinit();

    // `--overwrite experimental::a1` reads as if the key were the flag's value.
    // It is not: --overwrite is a switch, and draw takes no bare arguments, so
    // the key used to be dropped without a word, --save stayed empty, and the
    // whole draw ran and stored nothing.
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "e5:{vec2d xy fixed last [c: blue]}", "--overwrite", "myns::e5" };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expect(result.code != 0);
    try testing.expect(std.mem.indexOf(u8, result.stderr, "--overwrite was given without --save") != null);
    try testing.expect(std.mem.indexOf(u8, result.stderr, "--save NS::KEY --overwrite") != null);

    // Nothing was written, not even a namespace.
    const content = try fixture.readContent();
    defer std.testing.allocator.free(content);
    try testing.expectEqualStrings(test_config_content, content);
}

test "zsat draw saves an inherited axis as a complete definition" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    const config_with_axis =
        \\- sleek
        \\a0: {axis line:[c:grey, o:80, s:5], ticks:[pos:0,0.25,0.5, style:[c:lightgrey, h:12]], values:[vals:0,0.25,0.5, style:[o:80, s:25]]}
        \\
    ;
    var fixture = try writeTestConfigWith(config_with_axis);
    defer fixture.deinit();

    // `a1` inherits from sleek's `a0`. Saving it as it stands would leave a
    // reference to `a0`, which nothing in the target namespace can resolve.
    const styles = "use sleek as s, a1: s::a0{ticks:[pos:0,0.25,0.5,0.75,1], values:[vals:0,0.25,0.5,0.75,1.0]}, a2: a1{ticks:[style:[f:below]], values:[style:[f:below, a:-90, e:start]]}";
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--save", "myns::a2", "--styles", styles };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expectEqual(@as(u8, 0), result.code);

    const content = try fixture.readContent();
    defer std.testing.allocator.free(content);

    // The whole chain, including the base that came from the config, is folded
    // in, and nothing refers to another definition any more.
    try testing.expect(std.mem.indexOf(u8, content, "a0{") == null);
    try testing.expect(std.mem.indexOf(u8, content, "a1{") == null);
    try testing.expect(std.mem.indexOf(u8, content, "s::") == null);
    try testing.expect(std.mem.indexOf(u8, content, "a2: {axis line:[c:grey, o:80, s:5], ticks:[pos:0,0.25,0.5,0.75,1, style:[c:lightgrey, h:12, f:below]], values:[vals:0,0.25,0.5,0.75,1, style:[o:80, s:25, f:below, a:-90, e:start]]}\n") != null);

    // Defaults are left out: no `c:black` for the value labels, and the
    // spacing of 2 that the default carries is not restated.
    try testing.expect(std.mem.indexOf(u8, content, "c:black") == null);
    try testing.expect(std.mem.indexOf(u8, content, "sp:2") == null);

    // The saved definition works on its own, from that namespace alone. Its
    // qualified name is what stayed the same in storage, so that is the name
    // to use here (an explicit alias would make it available bare too).
    const use_argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "myns::a2", "--outputs", "(out) -> (out, ft {(-0.1,0)} {(-0.1,1.1)} myns::a2)", "--panes", "p0:{size: 100x100}" };
    var use_result = try cmdtest.run(io, .{ .argv = use_argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer use_result.deinit();

    try testing.expectEqual(@as(u8, 0), use_result.code);
}

test "zsat draw saves an axis of only defaults as an empty body" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfig();
    defer fixture.deinit();

    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--save", "myns::a7", "--styles", "a7:{axis line:[c:black, o:100, s:2]}" };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expectEqual(@as(u8, 0), result.code);

    const content = try fixture.readContent();
    defer std.testing.allocator.free(content);
    // Every field was already the default, so the definition carries none.
    try testing.expect(std.mem.indexOf(u8, content, "a7: {}\n") != null);
}

test "zsat draw appends to a text value with + in outputs" {
    const filenames = [_][]const u8{ "text_append.png", "text_replace.png", "text_direct.png" };
    defer for (filenames) |f| std.Io.Dir.cwd().deleteFile(std.testing.io, f) catch {};

    const io = std.testing.io;
    const stdin_data = "[[1,1]]";
    const styles = "e0:{vec2d}, t0: {txt \"hello\" [c:red, s:20]}";

    var appended = try cmdtest.run(io, .{ .argv = &[_][]const u8{ zsat_path, "draw", "--out", "text_append.png", "--styles", styles, "--outputs", "(out) -> ((a {(0,0)}) out, (a {(0.5,0.5)}) t0{+\" world\"})" }, .stdin = stdin_data });
    defer appended.deinit();

    var replaced = try cmdtest.run(io, .{ .argv = &[_][]const u8{ zsat_path, "draw", "--out", "text_replace.png", "--styles", styles, "--outputs", "(out) -> ((a {(0,0)}) out, (a {(0.5,0.5)}) t0{\" world\"})" }, .stdin = stdin_data });
    defer replaced.deinit();

    var direct = try cmdtest.run(io, .{ .argv = &[_][]const u8{ zsat_path, "draw", "--out", "text_direct.png", "--styles", "e0:{vec2d}, t0: {txt \"hello world\" [c:red, s:20]}", "--outputs", "(out) -> ((a {(0,0)}) out, (a {(0.5,0.5)}) t0)" }, .stdin = stdin_data });
    defer direct.deinit();

    try testing.expectEqual(@as(u8, 0), appended.code);
    try testing.expectEqual(@as(u8, 0), replaced.code);
    try testing.expectEqual(@as(u8, 0), direct.code);

    const a = try std.Io.Dir.cwd().readFileAlloc(io, "text_append.png", std.testing.allocator, .limited(1 << 20));
    defer std.testing.allocator.free(a);
    const r = try std.Io.Dir.cwd().readFileAlloc(io, "text_replace.png", std.testing.allocator, .limited(1 << 20));
    defer std.testing.allocator.free(r);
    const d = try std.Io.Dir.cwd().readFileAlloc(io, "text_direct.png", std.testing.allocator, .limited(1 << 20));
    defer std.testing.allocator.free(d);

    // "+" keeps what t0 was defined as, no "+" replaces it.
    try testing.expectEqualSlices(u8, d, a);
    try testing.expect(!std.mem.eql(u8, r, a));
}

test "zsat draw prepends to a text value with ^ in outputs" {
    const filenames = [_][]const u8{ "text_prepend.png", "text_prepend_replace.png", "text_prepend_direct.png" };
    defer for (filenames) |f| std.Io.Dir.cwd().deleteFile(std.testing.io, f) catch {};

    const io = std.testing.io;
    const stdin_data = "[[1,1]]";
    const styles = "e0:{vec2d}, t0: {txt \"hello\" [c:red, s:20]}";

    var prepended = try cmdtest.run(io, .{ .argv = &[_][]const u8{ zsat_path, "draw", "--out", "text_prepend.png", "--styles", styles, "--outputs", "(out) -> ((a {(0,0)}) out, (a {(0.5,0.5)}) t0{^\"nice \"})" }, .stdin = stdin_data });
    defer prepended.deinit();

    var replaced = try cmdtest.run(io, .{ .argv = &[_][]const u8{ zsat_path, "draw", "--out", "text_prepend_replace.png", "--styles", styles, "--outputs", "(out) -> ((a {(0,0)}) out, (a {(0.5,0.5)}) t0{\"nice \"})" }, .stdin = stdin_data });
    defer replaced.deinit();

    var direct = try cmdtest.run(io, .{ .argv = &[_][]const u8{ zsat_path, "draw", "--out", "text_prepend_direct.png", "--styles", "e0:{vec2d}, t0: {txt \"nice hello\" [c:red, s:20]}", "--outputs", "(out) -> ((a {(0,0)}) out, (a {(0.5,0.5)}) t0)" }, .stdin = stdin_data });
    defer direct.deinit();

    try testing.expectEqual(@as(u8, 0), prepended.code);
    try testing.expectEqual(@as(u8, 0), replaced.code);
    try testing.expectEqual(@as(u8, 0), direct.code);

    const p = try std.Io.Dir.cwd().readFileAlloc(io, "text_prepend.png", std.testing.allocator, .limited(1 << 20));
    defer std.testing.allocator.free(p);
    const r = try std.Io.Dir.cwd().readFileAlloc(io, "text_prepend_replace.png", std.testing.allocator, .limited(1 << 20));
    defer std.testing.allocator.free(r);
    const d = try std.Io.Dir.cwd().readFileAlloc(io, "text_prepend_direct.png", std.testing.allocator, .limited(1 << 20));
    defer std.testing.allocator.free(d);

    // "^" keeps what t0 was defined as and puts the value in front of it, no
    // marker replaces it.
    try testing.expectEqualSlices(u8, d, p);
    try testing.expect(!std.mem.eql(u8, r, p));
}

test "zsat draw fills the {} holes of a text value from outputs" {
    const filenames = [_][]const u8{ "text_holes.png", "text_literal.png" };
    defer for (filenames) |f| std.Io.Dir.cwd().deleteFile(std.testing.io, f) catch {};

    const io = std.testing.io;

    var filled = try cmdtest.run(io, .{ .argv = &[_][]const u8{ zsat_path, "draw", "--out", "text_holes.png", "--styles", "e0:{vec2d}, t0:{txt \"{} - {}\" [c:red, s:20]}", "--outputs", "(out) -> ((a {(0,0)}) out, (a {(0.5,0.5)}) t0{{\"1\", \"2\"}})" }, .stdin = "[[1,1]]" });
    defer filled.deinit();

    // The same text written out in full, holes and all.
    var literal = try cmdtest.run(io, .{ .argv = &[_][]const u8{ zsat_path, "draw", "--out", "text_literal.png", "--styles", "e0:{vec2d}, t0:{txt \"1 - 2\" [c:red, s:20]}", "--outputs", "(out) -> ((a {(0,0)}) out, (a {(0.5,0.5)}) t0)" }, .stdin = "[[1,1]]" });
    defer literal.deinit();

    try testing.expectEqual(@as(u8, 0), filled.code);
    try testing.expectEqual(@as(u8, 0), literal.code);

    const a = try std.Io.Dir.cwd().readFileAlloc(io, "text_holes.png", std.testing.allocator, .limited(1 << 20));
    defer std.testing.allocator.free(a);
    const b = try std.Io.Dir.cwd().readFileAlloc(io, "text_literal.png", std.testing.allocator, .limited(1 << 20));
    defer std.testing.allocator.free(b);

    try testing.expectEqualSlices(u8, b, a);
}

test "zsat draw breaks a text value into lines on \n" {
    const filenames = [_][]const u8{ "text_lines.png", "text_one_line.png", "text_literal_n.png" };
    defer for (filenames) |f| std.Io.Dir.cwd().deleteFile(std.testing.io, f) catch {};

    const io = std.testing.io;
    const stdin_data = "[[1,1]]";
    const outputs = "(out) -> ((a {(0,0)}) out, (a {(0.5,0.5)}) t0)";

    var lines = try cmdtest.run(io, .{ .argv = &[_][]const u8{ zsat_path, "draw", "--out", "text_lines.png", "--styles", "e0:{vec2d}, t0:{txt \"one\\ntwo\" [c:red, s:20]}", "--outputs", outputs }, .stdin = stdin_data });
    defer lines.deinit();

    // The same two words without the break, to tell the two apart.
    var one_line = try cmdtest.run(io, .{ .argv = &[_][]const u8{ zsat_path, "draw", "--out", "text_one_line.png", "--styles", "e0:{vec2d}, t0:{txt \"onetwo\" [c:red, s:20]}", "--outputs", outputs }, .stdin = stdin_data });
    defer one_line.deinit();

    // A doubled backslash plots a `\n` of its own, on one line.
    var literal = try cmdtest.run(io, .{ .argv = &[_][]const u8{ zsat_path, "draw", "--out", "text_literal_n.png", "--styles", "e0:{vec2d}, t0:{txt \"a\\\\nb\" [c:red, s:20]}", "--outputs", outputs }, .stdin = stdin_data });
    defer literal.deinit();

    try testing.expectEqual(@as(u8, 0), lines.code);
    try testing.expectEqual(@as(u8, 0), one_line.code);
    try testing.expectEqual(@as(u8, 0), literal.code);

    const a = try std.Io.Dir.cwd().readFileAlloc(io, "text_lines.png", std.testing.allocator, .limited(1 << 20));
    defer std.testing.allocator.free(a);
    const b = try std.Io.Dir.cwd().readFileAlloc(io, "text_one_line.png", std.testing.allocator, .limited(1 << 20));
    defer std.testing.allocator.free(b);
    const c = try std.Io.Dir.cwd().readFileAlloc(io, "text_literal_n.png", std.testing.allocator, .limited(1 << 20));
    defer std.testing.allocator.free(c);

    // A break moves the second line below the first, so this is not the one
    // line rendering, and a literal `\n` is text rather than a break.
    try testing.expect(!std.mem.eql(u8, b, a));
    try testing.expect(!std.mem.eql(u8, c, a));

    // Two lines of "one"/"two" against the literal "\n" of the third, which is
    // one line, so the first is taller than it.
    try testing.expect(!std.mem.eql(u8, c, b));
}

test "zsat draw lets a text value hold a quote of its own" {
    const filenames = [_][]const u8{ "text_quote.png", "text_quote_other.png" };
    defer for (filenames) |f| std.Io.Dir.cwd().deleteFile(std.testing.io, f) catch {};

    const io = std.testing.io;
    const stdin_data = "[[1,1]]";
    const outputs = "(out) -> ((a {(0,0)}) out, (a {(0.5,0.5)}) t0)";

    var quoted = try cmdtest.run(io, .{ .argv = &[_][]const u8{ zsat_path, "draw", "--out", "text_quote.png", "--styles", "e0:{vec2d}, t0:{txt \"say \\\"hi\\\"\" [c:red, s:20]}", "--outputs", outputs }, .stdin = stdin_data });
    defer quoted.deinit();

    // The same words without the quotes, to tell the two apart.
    var plain = try cmdtest.run(io, .{ .argv = &[_][]const u8{ zsat_path, "draw", "--out", "text_quote_other.png", "--styles", "e0:{vec2d}, t0:{txt \"say hi\" [c:red, s:20]}", "--outputs", outputs }, .stdin = stdin_data });
    defer plain.deinit();

    try testing.expectEqual(@as(u8, 0), quoted.code);
    try testing.expectEqual(@as(u8, 0), plain.code);

    const a = try std.Io.Dir.cwd().readFileAlloc(io, "text_quote.png", std.testing.allocator, .limited(1 << 20));
    defer std.testing.allocator.free(a);
    const b = try std.Io.Dir.cwd().readFileAlloc(io, "text_quote_other.png", std.testing.allocator, .limited(1 << 20));
    defer std.testing.allocator.free(b);

    // The quotes are drawn, so this is wider than the same words without them.
    try testing.expect(!std.mem.eql(u8, b, a));
}

test "zsat draw rejects a lone quote or trailing backslash in a text value" {
    defer cleanupOutputFiles();

    // A backslash before the closing quote is an escape, so it opens the value
    // rather than ending it, and a bare `"` leaves the value short of the rest.
    for ([_][]const u8{
        "e0:{vec2d}, t0:{txt \"say hi\\\" [c:red]}",
        "e0:{vec2d}, t0:{txt \"say hi\"\" [c:red]}",
    }) |styles| {
        const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", styles, "--outputs", "(out) -> ((a {(0,0)}) out, (a {(0.5,0.5)}) t0)" };
        var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[1,1]]" });
        defer result.deinit();

        try testing.expect(result.code != 0);
        try testing.expect(std.mem.containsAtLeast(u8, result.stderr, 1, "failed to parse styles"));
    }
}

test "zsat draw rejects a number of text values not matching the {} holes" {
    defer cleanupOutputFiles();
    const styles = "e0:{vec2d}, t0:{txt \"{} - {}\" [c:red, s:20]}";

    for ([_][]const u8{ "t0{{\"1\"}}", "t0{{\"1\", \"2\", \"3\"}}" }) |given| {
        const outputs = try std.fmt.allocPrint(std.testing.allocator, "(out) -> ((a {{(0,0)}}) out, (a {{(0.5,0.5)}}) {s})", .{given});
        defer std.testing.allocator.free(outputs);

        var argv = [_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", styles, "--outputs", outputs };
        var result = try cmdtest.run(std.testing.io, .{ .argv = &argv, .stdin = "[[1,1]]" });
        defer result.deinit();

        try testing.expect(result.code != 0);
        try testing.expect(std.mem.indexOf(u8, result.stderr, "'t0' is defined with 2 '{}' hole(s)") != null);
    }

    // A value for a definition that has no holes to fill is just as much a
    // mismatch as the other way round.
    const outputs = try std.fmt.allocPrint(std.testing.allocator, "(out) -> ((a {{(0,0)}}) out, (a {{(0.5,0.5)}}) {s})", .{"t0{{\"1\"}}"});
    defer std.testing.allocator.free(outputs);

    var argv = [_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "e0:{vec2d}, t0:{txt \"plain\" [c:red, s:20]}", "--outputs", outputs };
    var result = try cmdtest.run(std.testing.io, .{ .argv = &argv, .stdin = "[[1,1]]" });
    defer result.deinit();

    try testing.expect(result.code != 0);
    try testing.expect(std.mem.indexOf(u8, result.stderr, "'t0' is defined with 0 '{}' hole(s)") != null);
}

test "zsat draw rejects a malformed list of text values" {
    defer cleanupOutputFiles();
    const styles = "e0:{vec2d}, t0:{txt \"{} - {}\" [c:red, s:20]}";

    for ([_][]const u8{ "t0{{}}", "t0{{\"1\",}}", "t0{{,}}" }) |given| {
        const outputs = try std.fmt.allocPrint(std.testing.allocator, "(out) -> ((a {{(0,0)}}) out, (a {{(0.5,0.5)}}) {s})", .{given});
        defer std.testing.allocator.free(outputs);

        var argv = [_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", styles, "--outputs", outputs };
        var result = try cmdtest.run(std.testing.io, .{ .argv = &argv, .stdin = "[[1,1]]" });
        defer result.deinit();

        try testing.expect(result.code != 0);
    }
}

test "zsat draw saves a style into an existing namespace" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfig();
    defer fixture.deinit();

    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--save", "namespace1::t5", "--styles", "t5: {txt \"hi\" [c:green, s:12]}" };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expectEqual(@as(u8, 0), result.code);

    const content = try fixture.readContent();
    defer std.testing.allocator.free(content);
    try testing.expect(std.mem.indexOf(u8, content, "t5: {txt \"hi\" [c:green, s:12]}") != null);
    try testing.expectEqual(@as(usize, 1), std.mem.count(u8, content, "- namespace1"));
    try testing.expectEqual(@as(usize, 1), std.mem.count(u8, content, "- sleek"));
    try testing.expect(std.mem.indexOf(u8, content, "e0:{vec2d xy fixed last [l:25, c: red") != null);
}

test "zsat draw refuses to save over an existing key" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfig();
    defer fixture.deinit();

    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--save", "namespace1::e0", "--styles", "e0:{vec2d xy fixed last [c: blue]}" };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expect(result.code != 0);
    try testing.expect(std.mem.indexOf(u8, result.stderr, "key 'e0' is already defined in namespace 'namespace1'") != null);
    try testing.expect(std.mem.indexOf(u8, result.stderr, "Use --overwrite to replace it") != null);

    const content = try fixture.readContent();
    defer std.testing.allocator.free(content);
    try testing.expectEqualStrings(test_config_content, content);
}

test "zsat draw overwrites a saved key with --overwrite" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfig();
    defer fixture.deinit();

    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--save", "namespace1::e0", "--overwrite", "--styles", "e0:{vec2d xy fixed last [c: blue]}" };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expectEqual(@as(u8, 0), result.code);

    const content = try fixture.readContent();
    defer std.testing.allocator.free(content);
    try testing.expectEqual(@as(usize, 1), std.mem.count(u8, content, "e0:{[c:blue]}"));
    try testing.expect(std.mem.indexOf(u8, content, "c: red") == null);
    try testing.expect(std.mem.indexOf(u8, content, "- namespace1") != null);
    try testing.expect(std.mem.indexOf(u8, content, "p1:{pt2d [sh:circle, s:30, c: blue]}") != null);
}

test "zsat draw refuses to save a key missing from --styles" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfig();
    defer fixture.deinit();

    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--save", "myns::e9", "--styles", "e5:{vec2d xy fixed last [c: blue]}" };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expect(result.code != 0);
    try testing.expect(std.mem.indexOf(u8, result.stderr, "store 'e9' in namespace 'myns'") != null);
    try testing.expect(std.mem.indexOf(u8, result.stderr, "not defined in --styles") != null);

    const content = try fixture.readContent();
    defer std.testing.allocator.free(content);
    try testing.expectEqualStrings(test_config_content, content);
}

test "zsat draw rejects a malformed --save target" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfig();
    defer fixture.deinit();

    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--save", "myns", "--styles", "e5:{vec2d xy fixed last [c: blue]}" };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expect(result.code != 0);
    try testing.expect(std.mem.indexOf(u8, result.stderr, "--save expects a 'NS::KEY' target") != null);
}

test "zsat draw saves into a config file that does not exist yet" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const home = try std.fmt.allocPrint(std.testing.allocator, ".zig-cache/tmp/{s}", .{&tmp.sub_path});
    defer std.testing.allocator.free(home);
    var env_map: std.process.Environ.Map = .init(std.testing.allocator);
    defer env_map.deinit();
    try env_map.put("HOME", home);

    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--save", "fresh::e0", "--styles", "e0:{vec2d xy fixed last [c: blue]}" };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &env_map });
    defer result.deinit();

    try testing.expectEqual(@as(u8, 0), result.code);

    const content = try tmp.dir.readFileAlloc(io, ".config/zsat/zsat.conf", std.testing.allocator, .limited(1024 * 1024));
    defer std.testing.allocator.free(content);
    try testing.expectEqualStrings("- fresh\ne0:{[c:blue]}\n", content);
}

test "zsat draw reports missing config file" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "gone::e0" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[2,1.1]]" });
    defer result.deinit();

    try testing.expect(result.code != 0);
    try testing.expect(std.mem.indexOf(u8, result.stderr, "zsat.conf does not exist") != null);
}

test "zsat draw with use of unknown namespace among several" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfig();
    defer fixture.deinit();

    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "use sleek as s1, use missing_namespace as s2" };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expect(result.code != 0);
    try testing.expect(std.mem.indexOf(u8, result.stderr, "namespace") != null);
}

test "zsat draw with unknown alias reference" {
    defer cleanupOutputFiles();
    const io = std.testing.io;
    var fixture = try writeTestConfig();
    defer fixture.deinit();

    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "use sleek as s1, unknown_alias::e0" };
    var result = try cmdtest.run(io, .{ .argv = argv, .stdin = "[[2,1.1]]", .env_map = &fixture.env_map });
    defer result.deinit();

    try testing.expect(result.code != 0);
    try testing.expect(std.mem.indexOf(u8, result.stderr, "namespace") != null);
}

test "zsat draw with unknown config namespace" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "missing_namespace::e0" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[2,1.1]]" });
    defer result.deinit();

    try testing.expect(std.mem.indexOf(u8, result.stderr, "namespace") != null);
}

test "zsat draw with invalid stdin" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "invalid" });
    defer result.deinit();

    try testing.expect(std.mem.containsAtLeast(u8, result.stderr, 1, "failed to parse input data"));
}

test "zsat draw with invalid datum" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--datum", "invalid" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[2,1.1]]" });
    defer result.deinit();

    try testing.expect(std.mem.containsAtLeast(u8, result.stderr, 1, "failed to parse datum mapping"));
}

test "zsat draw with invalid styles and datum" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "invalid", "--datum", "invalid" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[2,1.1]]" });
    defer result.deinit();

    try testing.expect(std.mem.containsAtLeast(u8, result.stderr, 1, "failed to parse styles"));
}

test "zsat draw with style missing vec2d" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "e0:{[l:10]}", "--datum", "(vec) -> (vec -> e0)" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[2,1.1]]" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
}

test "zsat draw with style reference" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "e0: e0{[l:15, c: red]}", "--datum", "(vec) -> (vec -> e0)" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[2,1.1]]" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
}

test "zsat draw with style copy" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "e1: e0", "--datum", "(vec) -> (vec -> e1)" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[2,1.1]]" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
}

test "zsat draw with multiline styles" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "e0:{vec2d},\n  e1:{vec2d polar}" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[2,1.1]]" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw with two styles" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "e0:{vec2d}, e8:{vec2d polar}", "--datum", "(vec) -> (vec -> e0)" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[2,1.1]]" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw rotates datum mappings with fewer inputs" {
    const filenames = [_][]const u8{ "datum_a.png", "datum_b.png", "datum_c.png" };
    defer for (filenames) |f| std.Io.Dir.cwd().deleteFile(std.testing.io, f) catch {};

    const stdin_3 = "[[1,1]]\n[[-1,1]]\n[[-1,-1]]";
    const styles = "e0:{vec2d}, e1:{vec2d [c:red]}";
    const two_mappings = "(a, b) -> (a -> e0, b -> e1)";

    // Three vectors, two mappings: rows must use e0, e1, e0.
    var r1 = try cmdtest.run(std.testing.io, .{ .argv = &[_][]const u8{ zsat_path, "draw", "--out", "datum_a.png", "--styles", styles, "--datum", two_mappings }, .stdin = stdin_3 });
    defer r1.deinit();

    // The same rotation, spelled out explicitly with three mappings.
    var r2 = try cmdtest.run(std.testing.io, .{ .argv = &[_][]const u8{ zsat_path, "draw", "--out", "datum_b.png", "--styles", styles, "--datum", "(a, b, a) -> (a -> e0, b -> e1, a -> e0)" }, .stdin = stdin_3 });
    defer r2.deinit();

    // Only two vectors: the picture an "arity error / drop" approach would also produce.
    var r3 = try cmdtest.run(std.testing.io, .{ .argv = &[_][]const u8{ zsat_path, "draw", "--out", "datum_c.png", "--styles", styles, "--datum", two_mappings }, .stdin = "[[1,1]]\n[[-1,1]]" });
    defer r3.deinit();

    try testing.expectEqual(@as(u8, 0), r1.code);
    try testing.expectEqual(@as(u8, 0), r2.code);
    try testing.expectEqual(@as(u8, 0), r3.code);

    const a = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, "datum_a.png", std.testing.allocator, .limited(1 << 20));
    defer std.testing.allocator.free(a);
    const b = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, "datum_b.png", std.testing.allocator, .limited(1 << 20));
    defer std.testing.allocator.free(b);
    const c = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, "datum_c.png", std.testing.allocator, .limited(1 << 20));
    defer std.testing.allocator.free(c);

    // Rotation must reproduce the explicit spelling...
    try testing.expectEqualSlices(u8, a, b);
    // ...and must NOT drop the third vector.
    try testing.expect(!std.mem.eql(u8, a, c));
}

test "zsat draw associates inputs with styles in order when datum is omitted" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--debug", "--styles", "e0:{vec2d}, e1:{vec2d [c:red]}" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[1,1]]\n[[0,1]]" });
    defer result.deinit();

    try testing.expectEqual(@as(u8, 0), result.code);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "--datum '(vec, vec) -> (vec -> e0, vec -> e1)'") != null);
}

test "zsat draw rotates the omitted datum over more inputs than styles" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--debug", "--styles", "e0:{vec2d}, e1:{vec2d [c:red]}" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[1,1]]\n[[-1,1]]\n[[-1,-1]]" });
    defer result.deinit();

    try testing.expectEqual(@as(u8, 0), result.code);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "--datum '(vec, vec, vec) -> (vec -> e0, vec -> e1, vec -> e0)'") != null);
}

test "zsat draw omitted datum renders the same as the spelled out rotation" {
    const filenames = [_][]const u8{ "implicit_a.png", "implicit_b.png" };
    defer for (filenames) |f| std.Io.Dir.cwd().deleteFile(std.testing.io, f) catch {};

    const stdin_3 = "[[1,1]]\n[[-1,1]]\n[[-1,-1]]";
    const styles = "e0:{vec2d}, e1:{vec2d [c:red]}";

    var r1 = try cmdtest.run(std.testing.io, .{ .argv = &[_][]const u8{ zsat_path, "draw", "--out", "implicit_a.png", "--styles", styles }, .stdin = stdin_3 });
    defer r1.deinit();

    var r2 = try cmdtest.run(std.testing.io, .{ .argv = &[_][]const u8{ zsat_path, "draw", "--out", "implicit_b.png", "--styles", styles, "--datum", "(v0, v1, v2) -> (v0 -> e0, v1 -> e1, v2 -> e0)" }, .stdin = stdin_3 });
    defer r2.deinit();

    try testing.expectEqual(@as(u8, 0), r1.code);
    try testing.expectEqual(@as(u8, 0), r2.code);

    const a = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, "implicit_a.png", std.testing.allocator, .limited(1 << 20));
    defer std.testing.allocator.free(a);
    const b = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, "implicit_b.png", std.testing.allocator, .limited(1 << 20));
    defer std.testing.allocator.free(b);

    try testing.expectEqualSlices(u8, a, b);
}

test "zsat draw explicit datum overrides the implicit association" {
    const filenames = [_][]const u8{ "explicit_a.png", "explicit_b.png" };
    defer for (filenames) |f| std.Io.Dir.cwd().deleteFile(std.testing.io, f) catch {};

    const styles = "e0:{vec2d}, e1:{vec2d [c:red]}";
    const stdin_2 = "[[1,1]]\n[[0,1]]";

    var r1 = try cmdtest.run(std.testing.io, .{ .argv = &[_][]const u8{ zsat_path, "draw", "--out", "explicit_a.png", "--styles", styles }, .stdin = stdin_2 });
    defer r1.deinit();

    // Reversing the association must not be silently ignored.
    var r2 = try cmdtest.run(std.testing.io, .{ .argv = &[_][]const u8{ zsat_path, "draw", "--out", "explicit_b.png", "--styles", styles, "--datum", "(v0, v1) -> (v0 -> e1, v1 -> e0)" }, .stdin = stdin_2 });
    defer r2.deinit();

    try testing.expectEqual(@as(u8, 0), r1.code);
    try testing.expectEqual(@as(u8, 0), r2.code);

    const a = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, "explicit_a.png", std.testing.allocator, .limited(1 << 20));
    defer std.testing.allocator.free(a);
    const b = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, "explicit_b.png", std.testing.allocator, .limited(1 << 20));
    defer std.testing.allocator.free(b);

    try testing.expect(!std.mem.eql(u8, a, b));
}

test "zsat draw omitted datum only associates styles matching the data shape" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--debug", "--styles", "p0:{pt2d [sh:circle, s:20, c: aqua]}, e0:{vec2d [l:5, c: black]}" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "{(0,0)}\n[[1,0]]\n{(1,1)}" });
    defer result.deinit();

    try testing.expectEqual(@as(u8, 0), result.code);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "--datum '(vec, vec, vec) -> (vec -> p0, vec -> e0, vec -> p0)'") != null);
}

test "zsat draw with invalid element in mapping" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "e0:{vec2d}", "--datum", "(vec) -> (vec -> e5)" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[2,1.1]]" });
    defer result.deinit();

    try testing.expect(std.mem.containsAtLeast(u8, result.stderr, 1, "--datum draws with style 'e5', which --styles does not define."));
    try testing.expect(std.mem.containsAtLeast(u8, result.stderr, 1, "Defined styles: e0, p0."));
}

test "zsat draw with invalid data in mapping" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--datum", "(vec) -> (other -> e0)" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[2,1.1]]" });
    defer result.deinit();

    try testing.expect(std.mem.containsAtLeast(u8, result.stderr, 1, "invalid data type in the datum mapping"));
}

test "zsat draw with two panes" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--panes", "p0:{view:{(0,0), (100, 100)}}, p1:{view:{(0,0), (50, 50)}}" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[2,1.1]]" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw with invalid panes" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--panes", "invalid" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[2,1.1]]" });
    defer result.deinit();

    try testing.expect(std.mem.containsAtLeast(u8, result.stderr, 1, "failed to parse panes"));
}

test "zsat draw with styles, datum and panes" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "e0:{vec2d}", "--datum", "(vec) -> (vec -> e0)", "--panes", "p0:{view:{(0,0), (100, 100)}}" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[2,1.1]]" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw with two styles, two panes" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "e0:{vec2d}, e1:{vec2d}", "--datum", "(vec) -> (vec -> e0)", "--panes", "p0:{view:{(0,0), (100, 100)}}, p1:{view:{(0,0), (50, 50)}}" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[2,1.1]]" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw with frames" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--frames", "(out) -> out -> p0" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[2,1.1]]" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw with invalid frames" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--frames", "invalid" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[2,1.1]]" });
    defer result.deinit();

    try testing.expect(std.mem.containsAtLeast(u8, result.stderr, 1, "failed to parse frames"));
}

test "zsat draw with invalid pane in frames" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--frames", "(out) -> out -> p5" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[2,1.1]]" });
    defer result.deinit();

    try testing.expect(std.mem.containsAtLeast(u8, result.stderr, 1, "invalid pane was referenced"));
}

test "zsat draw with styles, datum, panes and frames" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--styles", "e0:{vec2d}", "--datum", "(vec) -> (vec -> e0)", "--panes", "p0:{view:{(0,0), (100, 100)}}", "--frames", "(out) -> out -> p0" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[2,1.1]]" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw with debug" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--debug" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[2,1.1]]" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "stdin:"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "--styles"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "--datum"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "--panes"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "--frames"));
}

test "zsat draw with debug and custom options" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--debug", "--styles", "e0:{vec2d}", "--datum", "(vec) -> (vec -> e0)", "--panes", "p0:{view:{(0,0), (100, 100)}}", "--frames", "(out) -> out -> p0" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[2,1.1]]" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "stdin:"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "--styles 'e0:{vec2d xy fixed last [l:10, c: black, o: 100, e:none, j: none, d:none]}, p0:{pt2d"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "f:default, o:100]}'\n"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "--datum '(vec) -> (vec -> e0)'"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "--panes 'p0:{size: 600x600, border: none, background: {opacity: 100, color: white}}'"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "--frames '(out) -> out -> p0'"));
}

test "zsat draw with debug and background" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--debug", "--styles", "e0:{vec2d}", "--datum", "(vec) -> (vec -> e0)", "--panes", "p0:{background: [c:lightyellow, o:50], border: [w:10, c:red]}", "--frames", "(out) -> out -> p0" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[2,1.1]]" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "--panes 'p0:{size: 600x600, border: {width: 10, opacity: 100, color: red}, background: {opacity: 50, color: lightyellow}}'"));

    const back_argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--debug", "--styles", "e0:{vec2d}", "--datum", "(vec) -> (vec -> e0)", "--panes", "p0:{back: [c:black, o:10]}", "--frames", "(out) -> out -> p0" };
    var back_result = try cmdtest.run(std.testing.io, .{ .argv = back_argv, .stdin = "[[2,1.1]]" });
    defer back_result.deinit();

    try testing.expectEqual(@as(u8, 0), back_result.code);
    try testing.expect(std.mem.containsAtLeast(u8, back_result.stdout, 1, "background: {opacity: 10, color: black}"));
}

test "zsat draw -h output" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "-h" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);

    // Hint pointing users to the richer objects help
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "To explore help more try: zsat draw objects --help"));

    // Usage line and flags are listed
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "Usage: zsat draw [options]"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "--styles"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "the first data input is associated with the firstly defined style"));
}

test "zsat draw vec2d --help" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "vec2d", "--help" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "Vector data is the primary input format"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "multi-segment vector"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "Coordinate systems:"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "xy"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "polar"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "anchor POINT"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "vec2d output --help"));
}

test "zsat draw vec2d style --help" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "vec2d", "style", "--help" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "Style definition syntax"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "fixed"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "origin"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "coord"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "last"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "all"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "l:"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "c:"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "d:"));
}

test "zsat draw vec2d output --help" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "vec2d", "output", "--help" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "anchor POINT"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "rotate"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "scale"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "mirror"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "1r4p"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "-1r6p"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "point --help"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "line --help"));
}

test "zsat draw point --help" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "point", "--help" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "Explicit point"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "{(X, Y)}"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "beg self"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "mid self"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "end self"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "25% self"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "beg out0"));
}

test "zsat draw pt2d --help" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "pt2d", "--help" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "Points are an input format"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "{(1,1)}"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "{(0,0), (1,0), (0,1)}"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "xy"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "polar"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "(pt) -> pt"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "pt2d style --help"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "pt2d output --help"));
}

test "zsat draw pt2d output --help" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "pt2d", "output", "--help" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "anchor POINT"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "rotate"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "mirror"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "project"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "scale"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "orthogonal"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "1r4p"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "-1r6p"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "point --help"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "line --help"));
}

test "zsat draw pt2d style --help" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "pt2d", "style", "--help" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "Style definition syntax"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "pt2d"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "xy"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "polar"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "sh:"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "s:"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "circle"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "square"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "c:"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "o:"));
}

test "zsat draw poly2d --help" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "poly2d", "--help" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "Polygons are an input format"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "[[{(0,0)},{(1,0)},{(1,1)}]]"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "xy"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "polar"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "(pt) -> pt"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "poly2d style --help"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "poly2d output --help"));
}

test "zsat draw poly2d style --help" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "poly2d", "style", "--help" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "Style definition syntax"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "line:"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "fill:"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "point:"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "grey"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "circle"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "square"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "angle in degrees"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "before output transforms"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "ORIENTATION"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "STEPS"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "fixed | origin | coord"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "lO:N"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "line:none"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "miter"));
    // Style help documents the effective contract.
}

test "zsat draw poly2d output --help" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "poly2d", "output", "--help" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "anchor POINT"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "rotate"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "mirror"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "shift VECTOR"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "project TARGET"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "(p (y=0))"));
    try testing.expect(std.mem.indexOf(u8, result.stdout, "a polygon has no single direction") == null);
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "scale"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "orthogonal"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "rows are point-like"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "point --help"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "line --help"));
    // Projection is supported; scale and orthogonal remain rejected.
}

test "zsat draw m2d --help" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "m2d", "--help" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "dimRow dimCol $"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "optional border line"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "fillNum"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "minimum and maximum"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "m2d style --help"));
    // Matrix help documents input grammar and bucket shading.
}

test "zsat draw m2d style --help" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "m2d", "style", "--help" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "fill:[c:COLOR, n:SHADE-COUNT]"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "black"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "minimum 2"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "line:[...]"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "line:none"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "txt:[c:COLOR, s:SIZE"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "txt:none"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "legend:["));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "legend:none"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "left|right|up|down"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "w:N"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "s:N"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "opacity:N"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "mode:grid|contour"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "lines:[n:N, c:COLOR, w:PIXELS, txt:[...], fill:none|on]"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "o:CLOCK"));
    // Matrix style help documents fill, cell border line, value text, legend, and defaults.
}

test "zsat draw objects --help lists m2d" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "objects", "--help" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "zsat draw m2d --help"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "zsat draw m2d style --help"));
}

test "zsat draw m2d implicit datum and debug" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--debug" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "2 2 $ 0 1 2 3" });
    defer result.deinit();

    try testing.expectEqual(@as(u8, 0), result.code);
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "2 2 $ 0 1 2 3"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "e0:{m2d xy fixed last [mode:grid, line:[s:0, c: black, o: 100, e:none, j: none, d:none], fill:[c: black, n: 2], txt:none, legend:none]}"));
}

test "zsat draw m2d explicit style bypasses outputs" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{
        zsat_path, "draw",                         "--out", "/dev/null",                "--debug",
        "-s",      "e0:{m2d fill:[c: red, n: 3]}", "-o",    "(pt) -> (sh [[1,-1]]) pt",
    };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "2 2 $ 0 1 2 3" });
    defer result.deinit();

    try testing.expectEqual(@as(u8, 0), result.code);
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "e0:{m2d xy fixed last [mode:grid, line:[s:0, c: black, o: 100, e:none, j: none, d:none], fill:[c: red, n: 3], txt:none, legend:none]}"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "(sh [[1,-1]])"));
}

test "zsat draw m2d rejects wrong cell count" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "1 2 $ 0" });
    defer result.deinit();

    try testing.expect(result.code != 0);
}

test "zsat draw m2d renders full surface shade buckets" {
    const filename = "m2d_buckets.png";
    defer std.Io.Dir.cwd().deleteFile(std.testing.io, filename) catch {};
    var result = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filename, "-s", "e0:{m2d fill:[c:red, n:3]}" },
        .stdin = "1 3 $ 0 5 10",
    });
    defer result.deinit();
    try testing.expectEqual(@as(u8, 0), result.code);

    const png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, filename, testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(png);

    try testing.expectEqual(zigimg.color.Rgba32{ .r = 255, .g = 255, .b = 255, .a = 255 }, try pngPixel(png, 100, 300));
    try testing.expectEqual(zigimg.color.Rgba32{ .r = 255, .g = 128, .b = 128, .a = 255 }, try pngPixel(png, 300, 300));
    try testing.expectEqual(zigimg.color.Rgba32{ .r = 255, .g = 0, .b = 0, .a = 255 }, try pngPixel(png, 500, 300));
    try testing.expectEqual(zigimg.color.Rgba32{ .r = 255, .g = 128, .b = 128, .a = 255 }, try pngPixel(png, 300, 20));
    try testing.expectEqual(zigimg.color.Rgba32{ .r = 255, .g = 128, .b = 128, .a = 255 }, try pngPixel(png, 300, 579));
    try testing.expectEqual(zigimg.color.Rgba32{ .r = 255, .g = 0, .b = 0, .a = 255 }, try pngPixel(png, 579, 300));
}

test "zsat draw m2d line none matches default" {
    const filenames = [_][]const u8{ "m2d_line_default.png", "m2d_line_none.png" };
    defer for (filenames) |f| std.Io.Dir.cwd().deleteFile(std.testing.io, f) catch {};
    const stdin = "2 2 $ 0 5 10 15";

    var default = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[0], "-s", "e0:{m2d fill:[c:red, n:3]}" },
        .stdin = stdin,
    });
    defer default.deinit();
    try testing.expectEqual(@as(u8, 0), default.code);

    var none = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[1], "-s", "e0:{m2d line:none fill:[c:red, n:3]}" },
        .stdin = stdin,
    });
    defer none.deinit();
    try testing.expectEqual(@as(u8, 0), none.code);

    const default_png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, filenames[0], testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(default_png);
    const none_png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, filenames[1], testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(none_png);

    try testing.expectEqualSlices(u8, default_png, none_png);
    try testing.expectEqual(zigimg.color.Rgba32{ .r = 255, .g = 128, .b = 128, .a = 255 }, try pngPixel(none_png, 300, 150));
}

test "zsat draw m2d line draws cell borders" {
    const filename = "m2d_line_borders.png";
    defer std.Io.Dir.cwd().deleteFile(std.testing.io, filename) catch {};
    var result = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filename, "-s", "e0:{m2d fill:[c:red, n:3], line:[s:2, c:blue]}" },
        .stdin = "2 2 $ 0 5 10 15",
    });
    defer result.deinit();
    try testing.expectEqual(@as(u8, 0), result.code);

    const png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, filename, testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(png);

    const blue = zigimg.color.Rgba32{ .r = 0, .g = 0, .b = 255, .a = 255 };
    try testing.expectEqual(blue, try pngPixel(png, 300, 300));
    try testing.expectEqual(blue, try pngPixel(png, 20, 150));
    try testing.expectEqual(blue, try pngPixel(png, 580, 450));
    try testing.expectEqual(zigimg.color.Rgba32{ .r = 255, .g = 255, .b = 255, .a = 255 }, try pngPixel(png, 150, 150));
    try testing.expectEqual(zigimg.color.Rgba32{ .r = 255, .g = 128, .b = 128, .a = 255 }, try pngPixel(png, 450, 150));
    try testing.expectEqual(zigimg.color.Rgba32{ .r = 255, .g = 0, .b = 0, .a = 255 }, try pngPixel(png, 150, 450));
    try testing.expectEqual(zigimg.color.Rgba32{ .r = 255, .g = 0, .b = 0, .a = 255 }, try pngPixel(png, 450, 450));
}

test "zsat draw m2d txt prints centered cell values" {
    const filenames = [_][]const u8{ "m2d_txt_none.png", "m2d_txt_values.png" };
    defer for (filenames) |f| std.Io.Dir.cwd().deleteFile(std.testing.io, f) catch {};
    const stdin = "2 2 $ 0 5 10 15";

    var baseline = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[0], "-s", "e0:{m2d txt:none}" },
        .stdin = stdin,
    });
    defer baseline.deinit();
    try testing.expectEqual(@as(u8, 0), baseline.code);

    var with_txt = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[1], "-s", "e0:{m2d txt:[c:blue, s:24]}" },
        .stdin = stdin,
    });
    defer with_txt.deinit();
    try testing.expectEqual(@as(u8, 0), with_txt.code);

    const baseline_png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, filenames[0], testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(baseline_png);
    const with_txt_png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, filenames[1], testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(with_txt_png);

    try testing.expect(!try pngRegionHasBlueInk(baseline_png, 110, 110, 190, 190));
    try testing.expect(try pngRegionHasBlueInk(with_txt_png, 110, 110, 190, 190));
    try testing.expect(try pngRegionHasBlueInk(with_txt_png, 410, 110, 490, 190));
    try testing.expect(try pngRegionHasBlueInk(with_txt_png, 110, 410, 190, 490));
    try testing.expect(try pngRegionHasBlueInk(with_txt_png, 410, 410, 490, 490));
}

test "zsat draw m2d output transforms are bypassed" {
    const filenames = [_][]const u8{ "m2d_bypass_base.png", "m2d_bypass_transformed.png" };
    defer for (filenames) |f| std.Io.Dir.cwd().deleteFile(std.testing.io, f) catch {};
    const style = "e0:{m2d fill:[c:red, n:3]}";
    const stdin = "2 2 $ 0 5 10 15";

    var base = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[0], "-s", style },
        .stdin = stdin,
    });
    defer base.deinit();
    try testing.expectEqual(@as(u8, 0), base.code);

    var transformed = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[1], "-s", style, "-o", "(pt) -> (sh [[1,-1]]) pt" },
        .stdin = stdin,
    });
    defer transformed.deinit();
    try testing.expectEqual(@as(u8, 0), transformed.code);

    const base_png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, filenames[0], testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(base_png);
    const transformed_png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, filenames[1], testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(transformed_png);

    try testing.expectEqualSlices(u8, base_png, transformed_png);
    try testing.expectEqual(zigimg.color.Rgba32{ .r = 255, .g = 255, .b = 255, .a = 255 }, try pngPixel(base_png, 150, 150));
    try testing.expectEqual(zigimg.color.Rgba32{ .r = 255, .g = 128, .b = 128, .a = 255 }, try pngPixel(base_png, 450, 150));
    try testing.expectEqual(zigimg.color.Rgba32{ .r = 255, .g = 0, .b = 0, .a = 255 }, try pngPixel(base_png, 150, 450));
    try testing.expectEqual(zigimg.color.Rgba32{ .r = 255, .g = 0, .b = 0, .a = 255 }, try pngPixel(base_png, 450, 450));
}

test "zsat draw m2d tutorial example matches figure" {
    const filename = "m2d_tutorial.png";
    defer std.Io.Dir.cwd().deleteFile(std.testing.io, filename) catch {};
    var result = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filename, "-s", "e0:{m2d fill:[c:steelblue, n:4]}" },
        .stdin = "3 4 $ 0 2 5 9 1 4 8 11 3 6 7 10",
    });
    defer result.deinit();
    try testing.expectEqual(@as(u8, 0), result.code);

    const actual_png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, filename, testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(actual_png);
    const expected_png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, "Tutorials/fig75.png", testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(expected_png);

    try testing.expectEqualSlices(u8, expected_png, actual_png);
}

test "zsat draw m2d legend debug and render" {
    const filenames = [_][]const u8{ "m2d_legend_none.png", "m2d_legend_inner_txt.png", "m2d_legend_outer_txt.png" };
    defer for (filenames) |f| std.Io.Dir.cwd().deleteFile(std.testing.io, f) catch {};
    const stdin = "2 2 $ 0 5 10 15";

    var no_legend = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[0], "--debug", "-s", "e0:{m2d fill:[c:steelblue, n:4], legend:none}" },
        .stdin = stdin,
    });
    defer no_legend.deinit();
    try testing.expectEqual(@as(u8, 0), no_legend.code);
    try testing.expect(std.mem.containsAtLeast(u8, no_legend.stdout, 1, "legend:none"));

    var with_legend = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[1], "--debug", "-s", "e0:{m2d fill:[c:steelblue, n:4], txt:[c:black, s:16], legend:[dx:20, dy:10, o:right, txt:[c:red, s:12, o:left, opacity:90], line:[s:1, c:black], border:[w:1, c:grey]]}" },
        .stdin = stdin,
    });
    defer with_legend.deinit();
    try testing.expectEqual(@as(u8, 0), with_legend.code);
    try testing.expect(std.mem.containsAtLeast(u8, with_legend.stdout, 1, "legend:["));
    try testing.expect(std.mem.containsAtLeast(u8, with_legend.stdout, 1, "o:right"));
    try testing.expect(std.mem.containsAtLeast(u8, with_legend.stdout, 1, "o:left"));
    try testing.expect(std.mem.containsAtLeast(u8, with_legend.stdout, 1, "line:[s:1,"));
    try testing.expect(std.mem.containsAtLeast(u8, with_legend.stdout, 1, "border:[w:1,"));
    try testing.expect(std.mem.indexOf(u8, with_legend.stdout, "lO:") == null);

    var outer_legend = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[2], "-s", "e0:{m2d fill:[c:steelblue, n:4], txt:[c:black, s:16], legend:[dx:20, dy:10, o:right, txt:[c:red, s:12, o:right], border:[w:1, c:grey]]}" },
        .stdin = stdin,
    });
    defer outer_legend.deinit();
    try testing.expectEqual(@as(u8, 0), outer_legend.code);

    const a_png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, filenames[0], testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(a_png);
    const b_png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, filenames[1], testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(b_png);
    const c_png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, filenames[2], testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(c_png);
    try testing.expect(!std.mem.eql(u8, a_png, b_png));
    try testing.expect(!std.mem.eql(u8, b_png, c_png));

    // Legend bucket values are drawn inside the legend border frame even with
    // matrix txt on and without explicit min/max; `o:left` puts them to the left
    // of the boxes and `o:right` to the right of the boxes.
    try testing.expect(try pngRegionHasRedInk(b_png, 594, 276, 610, 322));
    try testing.expect(!try pngRegionHasRedInk(b_png, 581, 240, 589, 360));
    try testing.expect(try pngRedInkInsideGreyFrame(b_png));
    try testing.expect(try pngRegionHasRedInk(c_png, 618, 276, 633, 322));
    try testing.expect(!try pngRegionHasRedInk(c_png, 639, 240, 660, 360));
    try testing.expect(try pngRedInkInsideGreyFrame(c_png));
}

test "zsat draw m2d legend bucket middle and boundary values" {
    // Each case names the expected label centers relative to the matrix
    // center along the legend's stack axis. Middle mode: one value in the
    // middle of each bucket (min at bottom/left, max at top/right).
    // Boundary mode: values on the n+1 bucket borders.
    const cases = [_]struct {
        name: []const u8,
        stdin: []const u8,
        legend_body: []const u8,
        vertical: bool,
        expected: []const i32,
    }{
        .{
            .name = "mid_v",
            .stdin = "1 3 $ 0 1 2",
            .legend_body = "dx:20, dy:30, o:right, txt:[c:red, s:12], border:[w:1, c:grey]",
            .vertical = true,
            .expected = &[_]i32{ -30, 0, 30 },
        },
        .{
            .name = "bnd_v",
            .stdin = "1 4 $ 0 1 2 3",
            .legend_body = "dx:20, dy:30, o:right, txt:[c:red, s:12], border:[w:1, c:grey]",
            .vertical = true,
            .expected = &[_]i32{ -45, -15, 15, 45 },
        },
        .{
            .name = "mid_h",
            .stdin = "1 3 $ 0 1 2",
            .legend_body = "dx:40, dy:20, o:up, txt:[c:red, s:12], border:[w:1, c:grey]",
            .vertical = false,
            .expected = &[_]i32{ -40, 0, 40 },
        },
        .{
            .name = "bnd_h",
            .stdin = "2 2 $ 0 5 10 15",
            .legend_body = "dx:60, dy:20, o:down, txt:[c:red, s:12], border:[w:1, c:grey]",
            .vertical = false,
            .expected = &[_]i32{ -90, -30, 30, 90 },
        },
    };
    for (cases) |c| {
        const file = try std.fmt.allocPrint(testing.allocator, "m2d_leg_values_{s}.png", .{c.name});
        defer testing.allocator.free(file);
        defer std.Io.Dir.cwd().deleteFile(std.testing.io, file) catch {};
        const style = try std.fmt.allocPrint(testing.allocator, "e0:{{m2d fill:[c:steelblue, n:3], line:[s:1, c:blue], legend:[{s}]}}", .{c.legend_body});
        defer testing.allocator.free(style);
        var result = try cmdtest.run(std.testing.io, .{
            .argv = &[_][]const u8{ zsat_path, "draw", "--out", file, "-s", style },
            .stdin = c.stdin,
        });
        defer result.deinit();
        try testing.expectEqual(@as(u8, 0), result.code);

        var png = try loadPngFile(file);
        defer png.deinit();
        // Matrix center from the blue matrix border lines.
        const mid: i32 = if (c.vertical)
            @intCast((png.firstBlueAtCol(300).? + png.lastBlueAtCol(300).?) / 2)
        else
            @intCast((png.firstBlueAtRow(300).? + png.lastBlueAtRow(300).?) / 2);
        const spans = redInkSpansOnAxis(&png, c.vertical);
        try testing.expectEqual(c.expected.len, spans.count);
        for (c.expected, 0..) |offset, k| {
            const center: i32 = @intCast(spans.centers[k]);
            try testing.expect(@abs(center - (mid + offset)) <= 4);
        }
        try testing.expect(try pngRedInkInsideGreyFrame(png.raw));
    }
}

fn firstNonWhiteAtRow(png: *const LoadedPng, y: u32, x0: u32) ?u32 {
    var x = x0;
    while (x < png.img.width) : (x += 1) {
        const px = png.at(x, y);
        if (px.r < 245 or px.g < 245 or px.b < 245) return x;
    }
    return null;
}

test "zsat draw m2d legend border spacing" {
    const filenames = [_][]const u8{ "m2d_leg_space_base.png", "m2d_leg_space_big.png" };
    defer for (filenames) |f| std.Io.Dir.cwd().deleteFile(std.testing.io, f) catch {};
    const stdin = "1 3 $ 0 1 2";
    const base = "e0:{m2d fill:[c:steelblue, n:3], line:[s:1, c:blue], legend:[dx:20, dy:30, o:right, txt:[c:red, s:12], border:[w:1, c:grey]]}";
    const big = "e0:{m2d fill:[c:steelblue, n:3], line:[s:1, c:blue], legend:[dx:20, dy:30, o:right, txt:[c:red, s:12], border:[s:30, w:1, c:grey]]}";

    var r_base = try cmdtest.run(std.testing.io, .{ .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[0], "-s", base }, .stdin = stdin });
    defer r_base.deinit();
    try testing.expectEqual(@as(u8, 0), r_base.code);
    var r_big = try cmdtest.run(std.testing.io, .{ .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[1], "--debug", "-s", big }, .stdin = stdin });
    defer r_big.deinit();
    try testing.expectEqual(@as(u8, 0), r_big.code);
    try testing.expect(std.mem.containsAtLeast(u8, r_big.stdout, 1, "s:30"));

    var base_png = try loadPngFile(filenames[0]);
    defer base_png.deinit();
    var big_png = try loadPngFile(filenames[1]);
    defer big_png.deinit();

    // Larger spacing grows the canvas on the legend side but not the matrix.
    try testing.expect(big_png.img.width >= base_png.img.width + 40);
    var y: u32 = 20;
    while (y < 580) : (y += 5) {
        var x: u32 = 20;
        while (x < 580) : (x += 5) {
            try testing.expectEqual(base_png.at(x, y), big_png.at(x, y));
        }
    }

    // The frame's matrix-side border stays in place while the boxes move
    // away from it by the extra spacing.
    try testing.expect(pngIsFrameGrey(base_png.at(590, 300)) or pngIsFrameGrey(base_png.at(591, 300)));
    try testing.expect(pngIsFrameGrey(big_png.at(590, 300)) or pngIsFrameGrey(big_png.at(591, 300)));
    const base_box_x = firstNonWhiteAtRow(&base_png, 300, 593).?;
    const big_box_x = firstNonWhiteAtRow(&big_png, 300, 593).?;
    try testing.expect(big_box_x >= base_box_x + 20);
    try testing.expect(try pngRedInkInsideGreyFrame(big_png.raw));
}

test "zsat draw m2d legend values are inside border for all orientations" {
    const cases = [_]struct { name: []const u8, legend_body: []const u8, has_border: bool }{
        .{ .name = "l_default", .legend_body = "o:left, txt:[c:red, s:12], border:[w:2, c:grey]", .has_border = true },
        .{ .name = "l_inner", .legend_body = "o:left, txt:[c:red, s:12, o:right], border:[w:2, c:grey]", .has_border = true },
        .{ .name = "r_default", .legend_body = "o:right, txt:[c:red, s:12], border:[w:2, c:grey]", .has_border = true },
        .{ .name = "r_inner", .legend_body = "o:right, txt:[c:red, s:12, o:left], border:[w:2, c:grey]", .has_border = true },
        .{ .name = "u_default", .legend_body = "o:up, txt:[c:red, s:12], border:[w:2, c:grey]", .has_border = true },
        .{ .name = "u_inner", .legend_body = "o:up, txt:[c:red, s:12, o:down], border:[w:2, c:grey]", .has_border = true },
        .{ .name = "d_default", .legend_body = "o:down, txt:[c:red, s:12], border:[w:2, c:grey]", .has_border = true },
        .{ .name = "d_inner", .legend_body = "o:down, txt:[c:red, s:12, o:up], border:[w:2, c:grey]", .has_border = true },
        .{ .name = "r_tall_txt", .legend_body = "o:right, txt:[c:red, s:24], border:[w:2, c:grey]", .has_border = true },
        .{ .name = "r_no_border", .legend_body = "o:right, txt:[c:red, s:12]", .has_border = false },
    };
    for (cases) |c| {
        const file = try std.fmt.allocPrint(testing.allocator, "m2d_leg_in_border_{s}.png", .{c.name});
        defer testing.allocator.free(file);
        defer std.Io.Dir.cwd().deleteFile(std.testing.io, file) catch {};
        const style = try std.fmt.allocPrint(testing.allocator, "e0:{{m2d fill:[c:steelblue, n:4], legend:[dx:20, dy:6, {s}]}}", .{c.legend_body});
        defer testing.allocator.free(style);
        var result = try cmdtest.run(std.testing.io, .{
            .argv = &[_][]const u8{ zsat_path, "draw", "--out", file, "-s", style },
            .stdin = "2 2 $ 0 5 10 15",
        });
        defer result.deinit();
        try testing.expectEqual(@as(u8, 0), result.code);

        const png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, file, testing.allocator, .limited(1 << 20));
        defer testing.allocator.free(png);
        try testing.expect(try pngRegionHasRedInk(png, 0, 0, 1000, 1000));
        try testing.expectEqual(c.has_border, try pngRedInkInsideGreyFrame(png));
    }
}

test "zsat draw m2d legend keeps matrix plot size constant" {
    const filenames = [_][]const u8{
        "m2d_fixed_base.png",
        "m2d_fixed_r_small.png",
        "m2d_fixed_r_big.png",
        "m2d_fixed_left.png",
        "m2d_fixed_up.png",
        "m2d_fixed_p800_base.png",
        "m2d_fixed_p800_leg.png",
    };
    defer for (filenames) |f| std.Io.Dir.cwd().deleteFile(std.testing.io, f) catch {};
    const stdin = "2 2 $ 0 5 10 15";
    const base_style = "e0:{m2d fill:[c:red, n:3], line:[s:1, c:blue]}";
    const base_prefix = "e0:{m2d fill:[c:red, n:3], line:[s:1, c:blue], ";

    var r_small_style: [256]u8 = undefined;
    const r_small_s = try std.fmt.bufPrint(&r_small_style, "{s}legend:[dx:20, dy:10, o:right, border:[w:1, c:grey], txt:[c:black, s:12]]}}", .{base_prefix});
    var r_big_style: [256]u8 = undefined;
    const r_big_s = try std.fmt.bufPrint(&r_big_style, "{s}legend:[dx:60, dy:30, o:right, border:[w:5, c:grey], txt:[c:black, s:20, o:right]]}}", .{base_prefix});
    var left_style: [256]u8 = undefined;
    const left_s = try std.fmt.bufPrint(&left_style, "{s}legend:[dx:40, dy:20, o:left, border:[w:2, c:grey], txt:[c:black, s:14]]}}", .{base_prefix});
    var up_style: [256]u8 = undefined;
    const up_s = try std.fmt.bufPrint(&up_style, "{s}legend:[dx:30, dy:20, o:up, border:[w:2, c:grey], txt:[c:black, s:14]]}}", .{base_prefix});
    const p800_leg_s = "e0:{m2d fill:[c:red, n:3], line:[s:1, c:blue], legend:[dx:80, dy:20, o:right, border:[w:4, c:grey], txt:[c:black, s:16]]}";

    const runs = [_]struct { file: []const u8, style: []const u8, pane: bool }{
        .{ .file = filenames[0], .style = base_style, .pane = false },
        .{ .file = filenames[1], .style = r_small_s, .pane = false },
        .{ .file = filenames[2], .style = r_big_s, .pane = false },
        .{ .file = filenames[3], .style = left_s, .pane = false },
        .{ .file = filenames[4], .style = up_s, .pane = false },
        .{ .file = filenames[5], .style = base_style, .pane = true },
        .{ .file = filenames[6], .style = p800_leg_s, .pane = true },
    };
    for (runs) |r| {
        var result = if (r.pane)
            try cmdtest.run(std.testing.io, .{ .argv = &[_][]const u8{ zsat_path, "draw", "--out", r.file, "-s", r.style, "-p", "p0:{size: 800x500}" }, .stdin = stdin })
        else
            try cmdtest.run(std.testing.io, .{ .argv = &[_][]const u8{ zsat_path, "draw", "--out", r.file, "-s", r.style }, .stdin = stdin });
        defer result.deinit();
        try testing.expectEqual(@as(u8, 0), result.code);
    }

    var base = try loadPngFile(filenames[0]);
    defer base.deinit();
    var r_small = try loadPngFile(filenames[1]);
    defer r_small.deinit();
    var r_big = try loadPngFile(filenames[2]);
    defer r_big.deinit();
    var left = try loadPngFile(filenames[3]);
    defer left.deinit();
    var up = try loadPngFile(filenames[4]);
    defer up.deinit();
    var p800_base = try loadPngFile(filenames[5]);
    defer p800_base.deinit();
    var p800_leg = try loadPngFile(filenames[6]);
    defer p800_leg.deinit();

    // Canvas grows outside the pane on the legend side instead of shrinking matrix.
    try testing.expectEqual(@as(usize, 600), base.img.width);
    try testing.expectEqual(@as(usize, 600), base.img.height);
    try testing.expectEqual(@as(usize, 600), r_small.img.height);
    try testing.expectEqual(@as(usize, 600), r_big.img.height);
    try testing.expect(r_small.img.width > 600);
    try testing.expect(r_big.img.width > r_small.img.width);
    try testing.expectEqual(@as(usize, 600), left.img.height);
    try testing.expect(left.img.width > 600);
    try testing.expectEqual(@as(usize, 600), up.img.width);
    try testing.expect(up.img.height > 600);

    // Right-side legend: matrix pixels in [20, 580] match legend:none exactly.
    var y: u32 = 20;
    while (y < 580) : (y += 5) {
        var x: u32 = 20;
        while (x < 580) : (x += 5) {
            try testing.expectEqual(base.at(x, y), r_small.at(x, y));
            try testing.expectEqual(base.at(x, y), r_big.at(x, y));
        }
    }
    const white = zigimg.color.Rgba32{ .r = 255, .g = 255, .b = 255, .a = 255 };
    try testing.expectEqual(white, r_small.at(585, 500));
    try testing.expectEqual(white, r_big.at(585, 500));

    // Left- and up-side legends shift matrix on the larger canvas but keep its size.
    const base_x0 = base.firstBlueAtRow(150).?;
    const base_x1 = base.lastBlueAtRow(150).?;
    const base_y0 = base.firstBlueAtCol(150).?;
    const base_y1 = base.lastBlueAtCol(150).?;
    try testing.expect(base_x1 - base_x0 >= 559 and base_x1 - base_x0 <= 561);
    try testing.expect(base_y1 - base_y0 >= 559 and base_y1 - base_y0 <= 561);
    try testing.expectEqual(base_x1 - base_x0, left.lastBlueAtRow(150).? - left.firstBlueAtRow(150).?);
    try testing.expectEqual(base_x1 - base_x0, up.lastBlueAtRow(150).? - up.firstBlueAtRow(150).?);
    try testing.expectEqual(base_y1 - base_y0, left.lastBlueAtCol(150).? - left.firstBlueAtCol(150).?);
    try testing.expectEqual(base_y1 - base_y0, up.lastBlueAtCol(150).? - up.firstBlueAtCol(150).?);

    // Explicit pane size: matrix matches the 800x500 pane without legend.
    try testing.expectEqual(@as(usize, 800), p800_base.img.width);
    try testing.expectEqual(@as(usize, 500), p800_base.img.height);
    try testing.expectEqual(@as(usize, 500), p800_leg.img.height);
    try testing.expect(p800_leg.img.width > 800);
    var py: u32 = 20;
    while (py < 480) : (py += 3) {
        var px: u32 = 20;
        while (px < 780) : (px += 3) {
            try testing.expectEqual(p800_base.at(px, py), p800_leg.at(px, py));
        }
    }
}

test "zsat draw m2d contour ramp and levels" {
    const filenames = [_][]const u8{ "m2d_contour_ramp.png", "m2d_contour_levels.png", "m2d_contour_flat.png", "m2d_contour_default.png", "m2d_contour_legend.png" };
    defer for (filenames) |f| std.Io.Dir.cwd().deleteFile(std.testing.io, f) catch {};

    var ramp = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[0], "-s", "e0:{m2d mode:contour, lines:[n:1, c:red, w:2]}" },
        .stdin = "2 2 $ 0 1 0 1",
    });
    defer ramp.deinit();
    try testing.expectEqual(@as(u8, 0), ramp.code);

    var multi = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[1], "-s", "e0:{m2d mode:contour, lines:[n:3, c:red, w:2]}" },
        .stdin = "2 2 $ 0 2 0 2",
    });
    defer multi.deinit();
    try testing.expectEqual(@as(u8, 0), multi.code);

    var flat = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[2], "-s", "e0:{m2d mode:contour, lines:[n:3, c:red]}" },
        .stdin = "2 2 $ 3 3 3 3",
    });
    defer flat.deinit();
    try testing.expectEqual(@as(u8, 0), flat.code);

    var defaults = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[3], "-s", "e0:{m2d mode:contour}" },
        .stdin = "2 2 $ 0 1 0 1",
    });
    defer defaults.deinit();
    try testing.expectEqual(@as(u8, 0), defaults.code);

    var with_legend = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[4], "-s", "e0:{m2d mode:contour, lines:[n:1, c:red, w:2], legend:[txt:[c:black, s:12], border:[w:1, c:grey]]}" },
        .stdin = "2 2 $ 0 1 0 1",
    });
    defer with_legend.deinit();
    try testing.expectEqual(@as(u8, 0), with_legend.code);

    var ramp_png = try loadPngFile(filenames[0]);
    defer ramp_png.deinit();
    var multi_png = try loadPngFile(filenames[1]);
    defer multi_png.deinit();
    var flat_png = try loadPngFile(filenames[2]);
    defer flat_png.deinit();
    var default_png = try loadPngFile(filenames[3]);
    defer default_png.deinit();
    var legend_png = try loadPngFile(filenames[4]);
    defer legend_png.deinit();
    const white = zigimg.color.Rgba32{ .r = 255, .g = 255, .b = 255, .a = 255 };

    // One level of a horizontal ramp is a vertical line x = 1 in data space,
    // i.e. px = 20 + 280 = 300, spanning py 160..440 on the 600x600 pane.
    try testing.expect(try pngRegionHasRedInk(ramp_png.raw, 298, 160, 303, 441));
    try testing.expect(!try pngRegionHasRedInk(ramp_png.raw, 20, 20, 290, 580));
    try testing.expect(!try pngRegionHasRedInk(ramp_png.raw, 310, 20, 580, 580));
    try testing.expect(!try pngRegionHasRedInk(ramp_png.raw, 298, 20, 303, 150));
    try testing.expect(!try pngRegionHasRedInk(ramp_png.raw, 298, 450, 303, 580));
    try testing.expectEqual(white, ramp_png.at(100, 300));

    // Three levels at values 0.5, 1.0, 1.5 give vertical lines at px 230,
    // 300, 370 with txt:none shades: lowest invisible, middle pink, top red.
    const pink = zigimg.color.Rgba32{ .r = 255, .g = 128, .b = 128, .a = 255 };
    try testing.expect(!try pngRegionHasRedInk(multi_png.raw, 228, 200, 232, 400));
    try testing.expectEqual(white, multi_png.at(230, 300));
    try testing.expectEqual(pink, multi_png.at(300, 300));
    try testing.expect(try pngRegionHasRedInk(multi_png.raw, 368, 200, 372, 400));
    try testing.expect(!try pngRegionHasRedInk(multi_png.raw, 158, 200, 162, 400));
    try testing.expect(!try pngRegionHasRedInk(multi_png.raw, 438, 200, 442, 400));

    // A constant field has no contour lines at all.
    try testing.expect(!try pngRegionHasRedInk(flat_png.raw, 0, 0, 600, 600));
    try testing.expectEqual(white, flat_png.at(300, 300));

    // Default `lines` (n:5, black, w:1) shades the five vertical lines with
    // the grid formula: first invisible, then 25%, 50%, 75%, 100% black.
    try testing.expectEqual(white, default_png.at(207, 300));
    try testing.expect(try pngRegionHasDarkInk(default_png.raw, 251, 200, 255, 400));
    try testing.expect(try pngRegionHasDarkInk(default_png.raw, 298, 200, 302, 400));
    try testing.expect(try pngRegionHasDarkInk(default_png.raw, 345, 200, 349, 400));
    try testing.expect(try pngRegionHasDarkInk(default_png.raw, 391, 200, 395, 400));
    try testing.expectEqual(white, default_png.at(100, 300));

    // With txt:none the level legend is used (one shade box per level), so
    // the canvas grows on the legend side. The contour still renders.
    try testing.expect(legend_png.img.width > 600);
    try testing.expectEqual(@as(usize, 600), legend_png.img.height);
    try testing.expect(try pngRegionHasRedInk(legend_png.raw, 298, 160, 302, 441));

    // With on-line labels the legend is suppressed instead.
    const lbl_leg_file = "m2d_contour_leglbl.png";
    defer std.Io.Dir.cwd().deleteFile(std.testing.io, lbl_leg_file) catch {};
    var lbl_leg = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", lbl_leg_file, "-s", "e0:{m2d mode:contour, lines:[n:1, c:red, w:2, txt:[c:black, s:16]], legend:[txt:[c:black, s:12], border:[w:1, c:grey]]}" },
        .stdin = "2 2 $ 0 1 0 1",
    });
    defer lbl_leg.deinit();
    try testing.expectEqual(@as(u8, 0), lbl_leg.code);
    var lbl_leg_png = try loadPngFile(lbl_leg_file);
    defer lbl_leg_png.deinit();
    try testing.expectEqual(@as(usize, 600), lbl_leg_png.img.width);
    try testing.expectEqual(@as(usize, 600), lbl_leg_png.img.height);
    try testing.expect(try pngRegionHasDarkInk(lbl_leg_png.raw, 306, 222, 332, 238));
}

test "zsat draw m2d contour level labels" {
    const filenames = [_][]const u8{ "m2d_contour_lbl.png", "m2d_contour_nolbl.png", "m2d_contour_lbl3.png", "m2d_contour_lbl_blue.png", "m2d_contour_lbl_none.png" };
    defer for (filenames) |f| std.Io.Dir.cwd().deleteFile(std.testing.io, f) catch {};

    var labeled = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[0], "-s", "e0:{m2d mode:contour, lines:[n:1, c:red, w:2, txt:[c:black, s:16]]}" },
        .stdin = "2 2 $ 0 1 0 1",
    });
    defer labeled.deinit();
    try testing.expectEqual(@as(u8, 0), labeled.code);

    var unlabeled = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[1], "-s", "e0:{m2d mode:contour, lines:[n:1, c:red, w:2]}" },
        .stdin = "2 2 $ 0 1 0 1",
    });
    defer unlabeled.deinit();
    try testing.expectEqual(@as(u8, 0), unlabeled.code);

    var multi = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[2], "-s", "e0:{m2d mode:contour, lines:[n:3, c:red, w:2, txt:[c:black, s:16]]}" },
        .stdin = "2 2 $ 0 2 0 2",
    });
    defer multi.deinit();
    try testing.expectEqual(@as(u8, 0), multi.code);

    var blue = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[3], "-s", "e0:{m2d mode:contour, lines:[n:1, c:red, w:2, txt:[c:blue, s:16]]}" },
        .stdin = "2 2 $ 0 1 0 1",
    });
    defer blue.deinit();
    try testing.expectEqual(@as(u8, 0), blue.code);

    var txt_none = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[4], "-s", "e0:{m2d mode:contour, lines:[n:1, c:red, w:2, txt:none]}" },
        .stdin = "2 2 $ 0 1 0 1",
    });
    defer txt_none.deinit();
    try testing.expectEqual(@as(u8, 0), txt_none.code);

    var lbl_png = try loadPngFile(filenames[0]);
    defer lbl_png.deinit();
    var nolbl_png = try loadPngFile(filenames[1]);
    defer nolbl_png.deinit();
    var multi_png = try loadPngFile(filenames[2]);
    defer multi_png.deinit();
    var blue_png = try loadPngFile(filenames[3]);
    defer blue_png.deinit();
    var none_png = try loadPngFile(filenames[4]);
    defer none_png.deinit();

    // Level 0.5: the longest segment is the vertical line x = 300 from
    // (300,160) to (300,300), so "0.5" is centered 18px to its right at
    // (318, 230). txt is off by default and with txt:none.
    try testing.expect(try pngRegionHasDarkInk(lbl_png.raw, 306, 222, 332, 238));
    try testing.expect(try pngRegionHasRedInk(lbl_png.raw, 298, 160, 303, 300));
    try testing.expect(!try pngRegionHasDarkInk(nolbl_png.raw, 305, 20, 580, 580));
    try testing.expect(!try pngRegionHasDarkInk(none_png.raw, 305, 20, 580, 580));

    // With the default o:12 (vertical center clock line), only the level
    // whose contour lies on that line gets a label; the parallel contours
    // at x = 0.75 and x = 1.25 have no crossing and stay unlabeled.
    try testing.expect(try pngRegionHasDarkInk(multi_png.raw, 306, 222, 332, 238));
    try testing.expect(!try pngRegionHasDarkInk(multi_png.raw, 236, 292, 260, 308));
    try testing.expect(!try pngRegionHasDarkInk(multi_png.raw, 376, 292, 402, 308));

    // Label color attributes are honored (blue text, no dark ink there).
    try testing.expect(try pngRegionHasBlueInk(blue_png.raw, 306, 222, 332, 238));
    try testing.expect(!try pngRegionHasDarkInk(blue_png.raw, 306, 222, 332, 238));
}

test "zsat draw m2d contour shades and level legend" {
    const filenames = [_][]const u8{ "m2d_contour_shades.png", "m2d_contour_shade1.png", "m2d_contour_leg.png" };
    defer for (filenames) |f| std.Io.Dir.cwd().deleteFile(std.testing.io, f) catch {};

    var shades = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[0], "-s", "e0:{m2d mode:contour, lines:[n:3, c:red, w:2]}" },
        .stdin = "2 2 $ 0 2 0 2",
    });
    defer shades.deinit();
    try testing.expectEqual(@as(u8, 0), shades.code);

    var single = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[1], "-s", "e0:{m2d mode:contour, lines:[n:1, c:red, w:2]}" },
        .stdin = "2 2 $ 0 1 0 1",
    });
    defer single.deinit();
    try testing.expectEqual(@as(u8, 0), single.code);

    var leg = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[2], "-s", "e0:{m2d mode:contour, lines:[n:3, c:red, w:2], legend:[txt:[c:black, s:12], border:[w:1, c:grey]]}" },
        .stdin = "2 2 $ 0 2 0 2",
    });
    defer leg.deinit();
    try testing.expectEqual(@as(u8, 0), leg.code);

    var a_png = try loadPngFile(filenames[0]);
    defer a_png.deinit();
    var b_png = try loadPngFile(filenames[1]);
    defer b_png.deinit();
    var c_png = try loadPngFile(filenames[2]);
    defer c_png.deinit();
    const white = zigimg.color.Rgba32{ .r = 255, .g = 255, .b = 255, .a = 255 };
    const pink = zigimg.color.Rgba32{ .r = 255, .g = 128, .b = 128, .a = 255 };
    const red = zigimg.color.Rgba32{ .r = 255, .g = 0, .b = 0, .a = 255 };

    // txt:none shades follow the exact grid formula: level 0.5 invisible,
    // level 1.0 at 50% (pink), level 1.5 full red. n:1 is fully opaque.
    try testing.expect(!try pngRegionHasRedInk(a_png.raw, 228, 200, 232, 400));
    try testing.expectEqual(white, a_png.at(230, 300));
    try testing.expectEqual(pink, a_png.at(300, 300));
    try testing.expect(try pngRegionHasRedInk(a_png.raw, 368, 200, 372, 400));
    try testing.expect(try pngRegionHasRedInk(b_png.raw, 298, 160, 303, 441));

    // The contour level legend has one box per level with the exact value.
    try testing.expect(c_png.img.width > 600);
    try testing.expectEqual(@as(usize, 600), c_png.img.height);
    try testing.expectEqual(red, c_png.at(600, 284));
    try testing.expectEqual(pink, c_png.at(600, 300));
    try testing.expectEqual(white, c_png.at(600, 316));
    try testing.expect(try pngRegionHasDarkInk(c_png.raw, 618, 278, 645, 291));
    try testing.expect(try pngRegionHasDarkInk(c_png.raw, 618, 294, 645, 307));
    try testing.expect(try pngRegionHasDarkInk(c_png.raw, 618, 310, 645, 323));

    // The matrix is unchanged by the legend.
    var y: u32 = 20;
    while (y < 580) : (y += 5) {
        var x: u32 = 20;
        while (x < 580) : (x += 5) {
            try testing.expectEqual(a_png.at(x, y), c_png.at(x, y));
        }
    }
}

test "zsat draw m2d contour clock labels" {
    const cases = [_]struct {
        file: []const u8,
        stdin: []const u8,
        style: []const u8,
        dark: []const [4]u32,
    }{
        .{
            .file = "m2d_clock_o3.png",
            .stdin = "2 2 $ 0 2 0 2",
            .style = "e0:{m2d mode:contour, lines:[n:3, c:red, w:2, txt:[c:black, s:16, o:3]]}",
            .dark = &[_][4]u32{ .{ 218, 274, 242, 290 }, .{ 288, 274, 312, 290 }, .{ 358, 274, 382, 290 } },
        },
        .{
            .file = "m2d_clock_o6.png",
            .stdin = "2 2 $ 0 1 0 1",
            .style = "e0:{m2d mode:contour, lines:[n:1, c:red, w:2, txt:[c:black, s:16, o:6]]}",
            .dark = &[_][4]u32{.{ 306, 222, 332, 238 }},
        },
        .{
            .file = "m2d_clock_o12.png",
            .stdin = "2 2 $ 0 1 0 1",
            .style = "e0:{m2d mode:contour, lines:[n:1, c:red, w:2, txt:[c:black, s:16, o:12]]}",
            .dark = &[_][4]u32{.{ 306, 222, 332, 238 }},
        },
        .{
            .file = "m2d_clock_o9.png",
            .stdin = "2 2 $ 0 2 0 2",
            .style = "e0:{m2d mode:contour, lines:[n:3, c:red, w:2, txt:[c:black, s:16, o:9]]}",
            .dark = &[_][4]u32{ .{ 218, 274, 242, 290 }, .{ 288, 274, 312, 290 }, .{ 358, 274, 382, 290 } },
        },
        .{
            .file = "m2d_clock_o2.png",
            .stdin = "2 2 $ 0 1 0 1",
            .style = "e0:{m2d mode:contour, lines:[n:1, c:red, w:2, txt:[c:black, s:16, o:2]]}",
            .dark = &[_][4]u32{.{ 276, 274, 306, 296 }},
        },
    };
    for (cases) |c| {
        defer std.Io.Dir.cwd().deleteFile(std.testing.io, c.file) catch {};
        var result = try cmdtest.run(std.testing.io, .{
            .argv = &[_][]const u8{ zsat_path, "draw", "--out", c.file, "-s", c.style },
            .stdin = c.stdin,
        });
        defer result.deinit();
        try testing.expectEqual(@as(u8, 0), result.code);
        var png = try loadPngFile(c.file);
        defer png.deinit();
        for (c.dark) |r| {
            try testing.expect(try pngRegionHasDarkInk(png.raw, r[0], r[1], r[2], r[3]));
        }
    }
}

fn darkInkBBox(png: *const LoadedPng, x0: u32, y0: u32, x1: u32, y1: u32) ?[4]u32 {
    var min_x: u32 = x1;
    var min_y: u32 = y1;
    var max_x: u32 = x0;
    var max_y: u32 = y0;
    var found = false;
    var y = y0;
    while (y < y1 and y < png.img.height) : (y += 1) {
        var x = x0;
        while (x < x1 and x < png.img.width) : (x += 1) {
            const px = png.at(x, y);
            if (px.r < 220 and px.g < 220 and px.b < 220) {
                found = true;
                min_x = @min(min_x, x);
                min_y = @min(min_y, y);
                max_x = @max(max_x, x);
                max_y = @max(max_y, y);
            }
        }
    }
    if (!found) return null;
    return .{ min_x, min_y, max_x, max_y };
}

test "zsat draw m2d contour up and down clock labels" {
    // A single peak in a 3x3 matrix makes one closed contour crossing the
    // clock line twice. `u` labels the crossing near the clock number, `d`
    // the one away from it, with just one value per contour level.
    const cases = [_]struct {
        file: []const u8,
        clock: []const u8,
        region: [4]u32,
    }{
        .{ .file = "m2d_side_12u.png", .clock = "o:12u", .region = .{ 300, 190, 340, 225 } },
        .{ .file = "m2d_side_12d.png", .clock = "o:12d", .region = .{ 300, 375, 340, 410 } },
        .{ .file = "m2d_side_3u.png", .clock = "o:3u", .region = .{ 375, 270, 415, 295 } },
        .{ .file = "m2d_side_3d.png", .clock = "o:3d", .region = .{ 185, 270, 225, 295 } },
    };
    defer for (cases) |c| std.Io.Dir.cwd().deleteFile(std.testing.io, c.file) catch {};
    for (cases) |c| {
        const style = try std.fmt.allocPrint(std.heap.page_allocator, "e0:{{m2d mode:contour, lines:[n:1, c:red, w:2, txt:[c:black, s:16, {s}]]}}", .{c.clock});
        defer std.heap.page_allocator.free(style);
        var result = try cmdtest.run(std.testing.io, .{
            .argv = &[_][]const u8{ zsat_path, "draw", "--out", c.file, "-s", style },
            .stdin = "3 3 $ 0 0 0 0 1 0 0 0 0",
        });
        defer result.deinit();
        try testing.expectEqual(@as(u8, 0), result.code);
        var png = try loadPngFile(c.file);
        defer png.deinit();
        try testing.expect(darkInkBBox(&png, c.region[0], c.region[1], c.region[2], c.region[3]) != null);
    }

    // Only one label is drawn per contour: for the 12u case the opposite
    // crossing near the bottom has no label.
    var u_png = try loadPngFile("m2d_side_12u.png");
    defer u_png.deinit();
    try testing.expect(darkInkBBox(&u_png, 300, 375, 340, 410) == null);
}

test "zsat draw m2d contour clock label list cycles across levels" {
    const cases = [_]struct {
        file: []const u8,
        clock: []const u8,
        n: u8,
        expect_top: bool,
        expect_bottom: bool,
        expect_right: bool,
    }{
        .{ .file = "m2d_clock_list_2.png", .clock = "o:[12u, 12d]", .n = 2, .expect_top = true, .expect_bottom = true, .expect_right = false },
        .{ .file = "m2d_clock_list_1.png", .clock = "o:[12u]", .n = 2, .expect_top = true, .expect_bottom = false, .expect_right = false },
        .{ .file = "m2d_clock_list_3.png", .clock = "o:[12u, 12d, 3u]", .n = 3, .expect_top = true, .expect_bottom = true, .expect_right = true },
    };
    defer for (cases) |c| std.Io.Dir.cwd().deleteFile(std.testing.io, c.file) catch {};
    for (cases) |c| {
        const style = try std.fmt.allocPrint(std.heap.page_allocator, "e0:{{m2d mode:contour, lines:[n:{d}, c:red, w:2, txt:[c:black, s:16, {s}]]}}", .{ c.n, c.clock });
        defer std.heap.page_allocator.free(style);
        var result = try cmdtest.run(std.testing.io, .{
            .argv = &[_][]const u8{ zsat_path, "draw", "--out", c.file, "-s", style },
            .stdin = "3 3 $ 0 0 0 0 1 0 0 0 0",
        });
        defer result.deinit();
        try testing.expectEqual(@as(u8, 0), result.code);
        var png = try loadPngFile(c.file);
        defer png.deinit();
        try testing.expectEqual(c.expect_top, darkInkBBox(&png, 290, 165, 340, 250) != null);
        try testing.expectEqual(c.expect_bottom, darkInkBBox(&png, 290, 350, 340, 440) != null);
        try testing.expectEqual(c.expect_right, darkInkBBox(&png, 360, 265, 415, 295) != null);
    }
}

test "zsat draw m2d contour default right legends and filled bands" {
    const gradient_file = "m2d_default_gradient_legend.png";
    const bands_file = "m2d_default_bands_legend.png";
    const noleg_file = "m2d_default_noleg_legend.png";
    defer for ([_][]const u8{ gradient_file, bands_file, noleg_file }) |f| std.Io.Dir.cwd().deleteFile(std.testing.io, f) catch {};

    var grad = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", gradient_file, "-s", "e0:{m2d mode:contour, lines:[n:3, c:red, w:2]}" },
        .stdin = "2 2 $ 0 2 0 2",
    });
    defer grad.deinit();
    try testing.expectEqual(@as(u8, 0), grad.code);

    var bands = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", bands_file, "-s", "e0:{m2d fill:[c:steelblue], mode:contour, lines:[n:3, w:2, fill:on]}" },
        .stdin = "2 2 $ 0 2 0 2",
    });
    defer bands.deinit();
    try testing.expectEqual(@as(u8, 0), bands.code);

    var noleg = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", noleg_file, "-s", "e0:{m2d fill:[c:steelblue], mode:contour, lines:[n:3, w:2, fill:on], legend:none}" },
        .stdin = "2 2 $ 0 2 0 2",
    });
    defer noleg.deinit();
    try testing.expectEqual(@as(u8, 0), noleg.code);

    var grad_png = try loadPngFile(gradient_file);
    defer grad_png.deinit();
    var bands_png = try loadPngFile(bands_file);
    defer bands_png.deinit();
    var noleg_png = try loadPngFile(noleg_file);
    defer noleg_png.deinit();
    const white = zigimg.color.Rgba32{ .r = 255, .g = 255, .b = 255, .a = 255 };
    const pink = zigimg.color.Rgba32{ .r = 255, .g = 128, .b = 128, .a = 255 };
    const red = zigimg.color.Rgba32{ .r = 255, .g = 0, .b = 0, .a = 255 };
    const steelblue = zigimg.color.Rgba32{ .r = 70, .g = 130, .b = 180, .a = 255 };
    const mid_blue = zigimg.color.Rgba32{ .r = 133, .g = 172, .b = 205, .a = 255 };
    const pale_blue = zigimg.color.Rgba32{ .r = 194, .g = 213, .b = 230, .a = 255 };

    // Both modes get a right legend by default: gradient shows one box per
    // level with the exact level values; bands shows one box per band.
    try testing.expect(grad_png.img.width > 600);
    try testing.expectEqual(white, grad_png.at(600, 260));
    try testing.expectEqual(pink, grad_png.at(600, 300));
    try testing.expectEqual(red, grad_png.at(600, 284));
    try testing.expect(try pngRegionHasDarkInk(grad_png.raw, 618, 274, 650, 325));

    try testing.expect(bands_png.img.width > 600);
    try testing.expectEqual(white, bands_png.at(600, 260));
    try testing.expectEqual(steelblue, bands_png.at(600, 276));
    try testing.expectEqual(mid_blue, bands_png.at(600, 292));
    try testing.expectEqual(pale_blue, bands_png.at(600, 308));
    try testing.expect(try pngRegionHasDarkInk(bands_png.raw, 618, 258, 650, 325));

    // Filled bands use the fill color while contour lines stay black.
    try testing.expect(try pngRegionHasDarkInk(bands_png.raw, 298, 200, 303, 400));
    try testing.expect(try pngRegionHasDarkInk(bands_png.raw, 368, 200, 373, 400));
    try testing.expectEqual(steelblue, bands_png.at(450, 300));
    try testing.expectEqual(white, bands_png.at(100, 300));

    // legend:none still suppresses the default legend.
    try testing.expectEqual(@as(usize, 600), noleg_png.img.width);
    try testing.expectEqual(steelblue, noleg_png.at(450, 300));
}

test "zsat draw with poly2d style" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-s", "e0:{poly2d fill:[c:red, o:50]}", "-o", "(pt) -> pt" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[{(0,0)},{(1,0)},{(1,1)}]]" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw poly2d full style blocks" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-s", "e0:{poly2d line:[c:black, e:round, j:round], fill:[c:grey, o:50], point:[sh:square, s:8, c:blue]}", "-o", "(pt) -> pt" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[{(0,0)},{(1,0)},{(1,1)},{(0,1)}]]" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw poly2d multi-ring row" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-s", "e0:{poly2d fill:[c:green]}", "-o", "(pt) -> pt" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[{(0,0)},{(1,0)},{(1,1)}],[{(2,2)},{(3,2)},{(3,3)}]]" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw poly2d anchor transform" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-s", "e0:{poly2d fill:[c:red]}", "-o", "(pt) -> (anchor {(1,2)}) pt" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[{(0,0)},{(1,0)},{(1,1)}]]" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw poly2d center renders only the centroid" {
    const filenames = [_][]const u8{ "poly_center.png", "poly_center_identity.png", "poly_center_expected.png" };
    defer for (filenames) |f| std.Io.Dir.cwd().deleteFile(std.testing.io, f) catch {};

    const triangle = "[[{(0,0)},{(2,0)},{(0,2)}]]";
    const style = "e0:{poly2d line:none, fill:none, point:[sh:circle, s:12, c:red]}";
    var centered = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[0], "-s", style, "-o", "(pt) -> (c) pt" },
        .stdin = triangle,
    });
    defer centered.deinit();
    var identity = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[1], "-s", style, "-o", "(pt) -> pt" },
        .stdin = triangle,
    });
    defer identity.deinit();
    var expected = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[2], "-s", style, "-o", "(pt) -> pt" },
        .stdin = "[[{(0.6666666666666667,0.6666666666666667)}]]",
    });
    defer expected.deinit();

    try testing.expectEqual(@as(u8, 0), centered.code);
    try testing.expectEqual(@as(u8, 0), identity.code);
    try testing.expectEqual(@as(u8, 0), expected.code);

    const centered_png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, filenames[0], testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(centered_png);
    const identity_png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, filenames[1], testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(identity_png);
    const expected_png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, filenames[2], testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(expected_png);

    try testing.expectEqualSlices(u8, expected_png, centered_png);
    try testing.expect(!std.mem.eql(u8, identity_png, centered_png));
    // Only the centroid marker remains.
}

test "zsat draw poly2d all renders every polygon step" {
    const filenames = [_][]const u8{ "poly_all.png", "poly_all_expected.png", "poly_all_last.png" };
    defer for (filenames) |f| std.Io.Dir.cwd().deleteFile(std.testing.io, f) catch {};

    const triangle = "[[{(0,0)},{(2,0)},{(0,2)}]]";
    const shifted_rows = "[[{(0,0)},{(2,0)},{(0,2)}]]\n[[{(2,1)},{(4,1)},{(2,3)}]]";
    const all_style = "e0:{poly2d all line:none, fill:[c:red, o:100]}";
    const last_style = "e0:{poly2d last line:none, fill:[c:red, o:100]}";
    var all = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[0], "-s", all_style, "-o", "(pt) -> (sh [[2,1]]) pt" },
        .stdin = triangle,
    });
    defer all.deinit();
    var expected = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[1], "-s", last_style, "-o", "(pt,pt) -> (pt,pt)" },
        .stdin = shifted_rows,
    });
    defer expected.deinit();
    var last = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[2], "-s", last_style, "-o", "(pt) -> (sh [[2,1]]) pt" },
        .stdin = triangle,
    });
    defer last.deinit();

    try testing.expectEqual(@as(u8, 0), all.code);
    try testing.expectEqual(@as(u8, 0), expected.code);
    try testing.expectEqual(@as(u8, 0), last.code);

    const all_png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, filenames[0], testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(all_png);
    const expected_png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, filenames[1], testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(expected_png);
    const last_png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, filenames[2], testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(last_png);

    try testing.expectEqualSlices(u8, expected_png, all_png);
    try testing.expect(!std.mem.eql(u8, last_png, all_png));
    // Original and shifted fills both appear.
}

test "zsat draw poly2d miter renders and serializes canonically" {
    const filename = "poly_miter.png";
    defer std.Io.Dir.cwd().deleteFile(std.testing.io, filename) catch {};
    var result = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filename, "--debug", "-s", "e0:{poly2d line:[lO:4, j:miter]}" },
        .stdin = "[[{(0,0)},{(2,0)},{(0,2)}]]",
    });
    defer result.deinit();
    try testing.expectEqual(@as(u8, 0), result.code);
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "j: miter"));

    const png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, filename, testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(png);
    try testing.expect(png.len > 0);

    var legacy = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-s", "e0:{poly2d line:[j:mitter]}" },
        .stdin = "[[{(0,0)},{(1,0)},{(1,1)}]]",
    });
    defer legacy.deinit();
    try testing.expectEqual(@as(u8, 0), legacy.code);
    // Canonical spelling renders; legacy spelling remains valid.
}

test "zsat draw poly2d project matches explicit projected vertices" {
    const filenames = [_][]const u8{ "poly_project.png", "poly_project_expected.png" };
    defer for (filenames) |f| std.Io.Dir.cwd().deleteFile(std.testing.io, f) catch {};
    const style = "e0:{poly2d line:[lO:4, c:black], fill:[c:red]}";

    var projected = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[0], "-s", style, "-o", "(pt) -> (p (y=0)) pt" },
        .stdin = "[[{(0,0)},{(2,0)},{(0,2)}]]",
    });
    defer projected.deinit();
    var expected = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[1], "-s", style, "-o", "(pt) -> pt" },
        .stdin = "[[{(0,0)},{(2,0)},{(0,0)}]]",
    });
    defer expected.deinit();

    try testing.expectEqual(@as(u8, 0), projected.code);
    try testing.expectEqual(@as(u8, 0), expected.code);
    const projected_png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, filenames[0], testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(projected_png);
    const expected_png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, filenames[1], testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(expected_png);

    try testing.expectEqualSlices(u8, expected_png, projected_png);
    // Vertex projection matches explicit degenerate geometry.
}

test "zsat draw poly2d scale and orthogonal diagnostics name polygons" {
    const operations = [_][]const u8{ "(pt) -> (scale [[2,3]]) pt", "(pt) -> (orthogonal (y=0)) pt" };
    for (operations) |operation| {
        var result = try cmdtest.run(std.testing.io, .{
            .argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-s", "e0:{poly2d}", "-o", operation },
            .stdin = "[[{(0,0)},{(1,0)},{(1,1)}]]",
        });
        defer result.deinit();

        try testing.expectEqual(std.process.Child.Term{ .exited = 1 }, result.term);
        try testing.expect(std.mem.containsAtLeast(u8, result.stderr, 1, "pt2d/poly2d"));
    }
    // Rejected operations identify both point-like types.
}

test "zsat draw poly2d polar transforms match Cartesian geometry" {
    const filenames = [_][]const u8{ "poly_polar_transform.png", "poly_xy_transform.png" };
    defer for (filenames) |f| std.Io.Dir.cwd().deleteFile(std.testing.io, f) catch {};
    const operations = [_][]const u8{
        "(pt) -> pt",
        "(pt) -> (sh [[1,0]]) pt",
        "(pt) -> (a {(1,1)}) pt",
        "(pt) -> (r [90 a {(0,0)}]) pt",
        "(pt) -> (m (y=x)) pt",
        "(pt) -> (p (y=0)) pt",
        "(pt) -> (c) pt",
    };

    for (operations) |operation| {
        var polar = try cmdtest.run(std.testing.io, .{
            .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[0], "-s", "e0:{poly2d polar line:[lO:2], fill:[c:red, o:50], point:[sh:square, s:6, c:blue]}", "-o", operation },
            .stdin = "[[{(2,0)},{(2,90)},{(0,0)}]]",
        });
        defer polar.deinit();
        var cartesian = try cmdtest.run(std.testing.io, .{
            .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[1], "-s", "e0:{poly2d xy line:[lO:2], fill:[c:red, o:50], point:[sh:square, s:6, c:blue]}", "-o", operation },
            .stdin = "[[{(2,0)},{(0,2)},{(0,0)}]]",
        });
        defer cartesian.deinit();

        try testing.expectEqual(@as(u8, 0), polar.code);
        try testing.expectEqual(@as(u8, 0), cartesian.code);
        const polar_png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, filenames[0], testing.allocator, .limited(1 << 20));
        defer testing.allocator.free(polar_png);
        const cartesian_png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, filenames[1], testing.allocator, .limited(1 << 20));
        defer testing.allocator.free(cartesian_png);

        try testing.expectEqualSlices(u8, cartesian_png, polar_png);
    }
    // All polar transforms render like their Cartesian equivalents.
}

test "zsat draw poly2d polar" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-s", "e0:{poly2d polar fill:[c:blue]}", "-o", "(pt) -> pt" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[{(1,0)},{(1,90)},{(0,0)}]]" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw poly2d multi-ring matches separate rows" {
    const filenames = [_][]const u8{ "poly_rings.png", "poly_rows.png" };
    defer for (filenames) |f| std.Io.Dir.cwd().deleteFile(std.testing.io, f) catch {};

    const combined = "[[{(0,0)},{(2,0)},{(0,2)}],[{(3,1)},{(4,1)},{(4,2)},{(3,2)}]]";
    const separated = "[[{(0,0)},{(2,0)},{(0,2)}]]\n[[{(3,1)},{(4,1)},{(4,2)},{(3,2)}]]";
    const style = "e0:{poly2d line:[lO:2, c:black], fill:[c:red, o:50], point:[sh:square, s:6, c:blue]}";
    var rings = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[0], "-s", style },
        .stdin = combined,
    });
    defer rings.deinit();
    var rows = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[1], "-s", style },
        .stdin = separated,
    });
    defer rows.deinit();

    try testing.expectEqual(@as(u8, 0), rings.code);
    try testing.expectEqual(@as(u8, 0), rows.code);
    const rings_png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, filenames[0], testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(rings_png);
    const rows_png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, filenames[1], testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(rows_png);

    try testing.expectEqualSlices(u8, rows_png, rings_png);
    // Shared-style rings match separate rows.
}

test "zsat draw poly2d polar matches equivalent Cartesian polygon" {
    const filenames = [_][]const u8{ "poly_polar.png", "poly_xy.png" };
    defer for (filenames) |f| std.Io.Dir.cwd().deleteFile(std.testing.io, f) catch {};

    var polar = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[0], "-s", "e0:{poly2d polar line:[lO:2], fill:[c:red], point:[sh:square, s:6, c:blue]}" },
        .stdin = "[[{(2,0)},{(2,90)},{(0,0)}]]",
    });
    defer polar.deinit();
    var cartesian = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[1], "-s", "e0:{poly2d xy line:[lO:2], fill:[c:red], point:[sh:square, s:6, c:blue]}" },
        .stdin = "[[{(2,0)},{(0,2)},{(0,0)}]]",
    });
    defer cartesian.deinit();

    try testing.expectEqual(@as(u8, 0), polar.code);
    try testing.expectEqual(@as(u8, 0), cartesian.code);
    const polar_png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, filenames[0], testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(polar_png);
    const cartesian_png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, filenames[1], testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(cartesian_png);

    try testing.expectEqualSlices(u8, cartesian_png, polar_png);
    // Polar and Cartesian projections coincide.
}

test "zsat draw poly2d pentagon tutorial example matches figure" {
    const filename = "poly_pentagon_tutorial.png";
    defer std.Io.Dir.cwd().deleteFile(std.testing.io, filename) catch {};
    var result = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filename, "-s", "e0:{poly2d}" },
        .stdin = "[[{(1,0)},{(0.309017,0.951057)},{(-0.809017,0.587785)},{(-0.809017,-0.587785)},{(0.309017,-0.951057)}]]",
    });
    defer result.deinit();
    try testing.expectEqual(@as(u8, 0), result.code);

    const actual_png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, filename, testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(actual_png);
    const expected_png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, "Tutorials/fig73.png", testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(expected_png);

    try testing.expectEqualSlices(u8, expected_png, actual_png);
    // Pentagon command reproduces its tutorial figure.
}

test "zsat draw poly2d seven-vertex tutorial example matches figure" {
    const filename = "poly_seven_vertex_tutorial.png";
    defer std.Io.Dir.cwd().deleteFile(std.testing.io, filename) catch {};
    var result = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filename, "-s", "e0:{poly2d}" },
        .stdin = "[[{(0.75,0.25)},{(-0.25,0.75)},{(-0.75,-0.25)},{(0.75,-0.25)},{(0.25,0.75)},{(-0.75,0.25)},{(-0.25,-0.75)}]]",
    });
    defer result.deinit();
    try testing.expectEqual(@as(u8, 0), result.code);

    const actual_png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, filename, testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(actual_png);
    const expected_png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, "Tutorials/fig74.png", testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(expected_png);

    try testing.expectEqualSlices(u8, expected_png, actual_png);
    // Seven-vertex command reproduces its tutorial figure.
}

test "zsat draw poly2d debug shows serialized style" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--debug", "-s", "e0:{poly2d fill:[c:red, o:50], point:[sh:square, s:8]}" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[{(0,0)},{(1,0)},{(1,1)}]]" });
    defer result.deinit();

    try testing.expectEqual(@as(u8, 0), result.code);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "poly2d xy fixed last [line:[") != null);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "fill:[c: red, o: 50]") != null);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "point:[sh:square, s:8") != null);
}

test "zsat draw poly2d implicit datum routes polygon rows" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "--debug", "-s", "p0:{pt2d [sh:circle, s:10]}, e0:{poly2d fill:[c:red]}, e1:{vec2d}" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "{(0,0)}\n[[{(0,0)},{(1,0)}]]\n[[1,1]]" });
    defer result.deinit();

    try testing.expectEqual(@as(u8, 0), result.code);
    try testing.expect(std.mem.indexOf(u8, result.stdout, "poly2d") != null);
}

test "zsat draw poly2d multiple groups match combined rings" {
    const filenames = [_][]const u8{ "poly_groups.png", "poly_groups_expected.png" };
    defer for (filenames) |f| std.Io.Dir.cwd().deleteFile(std.testing.io, f) catch {};
    const grouped = "[[{(0,0)},{(2,0)},{(0,2)}]],[[{(3,1)},{(4,1)},{(4,2)}]]";
    const combined = "[[{(0,0)},{(2,0)},{(0,2)}],[{(3,1)},{(4,1)},{(4,2)}]]";
    const style = "e0:{poly2d line:[lO:2], fill:[c:red, o:50], point:[sh:square, s:6, c:blue]}";

    var groups = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[0], "-s", style, "-o", "(pt) -> (sh [[1,-1]]) pt" },
        .stdin = grouped,
    });
    defer groups.deinit();
    var expected = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filenames[1], "-s", style, "-o", "(pt) -> (sh [[1,-1]]) pt" },
        .stdin = combined,
    });
    defer expected.deinit();

    try testing.expectEqual(@as(u8, 0), groups.code);
    try testing.expectEqual(@as(u8, 0), expected.code);
    const groups_png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, filenames[0], testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(groups_png);
    const expected_png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, filenames[1], testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(expected_png);

    try testing.expectEqualSlices(u8, expected_png, groups_png);
    // Multiple groups transform exactly like combined rings.
}

test "zsat draw poly2d mixed rows fail without raw fallback" {
    const filename = "poly_mixed.png";
    defer std.Io.Dir.cwd().deleteFile(std.testing.io, filename) catch {};
    var result = try cmdtest.run(std.testing.io, .{
        .argv = &[_][]const u8{ zsat_path, "draw", "--out", filename, "-s", "e0:{poly2d}" },
        .stdin = "[[{(0,0)},{(1,0)},{(1,1)}]],[[1,1]]",
    });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 1 }, result.term);
    try testing.expect(std.mem.containsAtLeast(u8, result.stderr, 1, "only polygon groups"));
    // Mixed polygon and non-polygon rows fail explicitly.
}

test "zsat draw poly2d rejects invalid opacity without panic" {
    const filename = "poly_invalid_opacity.png";
    defer std.Io.Dir.cwd().deleteFile(std.testing.io, filename) catch {};
    const invalid_styles = [_][]const u8{
        "e0:{poly2d [o:101]}",
        "e0:{poly2d line:[o:101]}",
        "e0:{poly2d fill:[o:101]}",
        "e0:{poly2d point:[o:101]}",
        "e0:{poly2d line:[o:255]}",
        "e0:{poly2d fill:[o:255]}",
        "e0:{poly2d point:[o:255]}",
        "e0:{poly2d line:[o:-1]}",
        "e0:{poly2d fill:[o:256]}",
        "e0:{poly2d point:[o:999999]}",
    };

    for (invalid_styles) |style| {
        var result = try cmdtest.run(std.testing.io, .{
            .argv = &[_][]const u8{ zsat_path, "draw", "--out", filename, "-s", style },
            .stdin = "[[{(0,0)},{(1,0)},{(1,1)}]]",
        });
        defer result.deinit();

        try testing.expectEqual(std.process.Child.Term{ .exited = 1 }, result.term);
        try testing.expectEqual(@as(u8, 1), result.code);
        try testing.expect(std.mem.containsAtLeast(u8, result.stderr, 1, "failed to parse styles"));
        try testing.expect(std.mem.indexOf(u8, result.stderr, "panic") == null);
    }
    // Invalid percentages fail cleanly before rendering.
}

test "zsat draw poly2d accepts opacity endpoints during rendering" {
    const filenames = [_][]const u8{ "poly_opacity_zero.png", "poly_opacity_hundred.png" };
    defer for (filenames) |f| std.Io.Dir.cwd().deleteFile(std.testing.io, f) catch {};
    const styles = [_][]const u8{
        "e0:{poly2d line:[o:0], fill:[o:100], point:[o:0]}",
        "e0:{poly2d line:[o:100], fill:[o:0], point:[o:100]}",
    };

    for (styles, filenames) |style, filename| {
        var result = try cmdtest.run(std.testing.io, .{
            .argv = &[_][]const u8{ zsat_path, "draw", "--out", filename, "-s", style },
            .stdin = "[[{(0,0)},{(1,0)},{(1,1)}]]",
        });
        defer result.deinit();
        try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
        try testing.expectEqual(@as(u8, 0), result.code);

        const png = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, filename, testing.allocator, .limited(1 << 20));
        defer testing.allocator.free(png);
        try testing.expect(png.len > 0);
    }
    // Zero and one hundred render successfully.
}

test "zsat draw with malformed poly2d fill color" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-s", "e0:{poly2d fill:[c:notacolor]}", "-o", "(pt) -> pt" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[{(0,0)},{(1,0)},{(1,1)}]]" });
    defer result.deinit();

    try testing.expect(std.mem.containsAtLeast(u8, result.stderr, 1, "failed to parse styles"));
}

test "zsat draw with malformed poly2d point size" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-s", "e0:{poly2d point:[s:abc]}", "-o", "(pt) -> pt" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[{(0,0)},{(1,0)},{(1,1)}]]" });
    defer result.deinit();

    try testing.expect(std.mem.containsAtLeast(u8, result.stderr, 1, "failed to parse styles"));
}

test "zsat draw with pt2d style" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-s", "e0:{pt2d [sh:circle, s:10]}", "-o", "(pt) -> pt" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "{(1,1)}" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw pt2d square multi-point" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-s", "e0:{pt2d [sh:square, s:5, c: red]}", "-o", "(pt) -> pt" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "{(0,0), (1,0), (0,1)}" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw pt2d polar" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-s", "e0:{pt2d polar [sh:circle, s:8]}", "-o", "(pt) -> pt" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "{(2,45)}" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw pt2d multiple rows" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-s", "e0:{pt2d}", "-o", "(pt) -> pt" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "{(1,1)}\n{(2,2)}" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw pt2d anchor works" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-s", "e0:{pt2d [sh:circle, s:10]}", "-o", "(pt) -> (anchor {(1,2)}) pt" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "{(0,0), (1,0)}" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw pt2d anchor multi point works" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-s", "e0:{pt2d [sh:circle, s:10]}", "-o", "(pt) -> (anchor {(1,2)}) pt" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "{(0,0), (2,0), (1,3)}" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw pt2d anchor single point works" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-s", "e0:{pt2d [sh:circle, s:10]}", "-o", "(pt) -> (anchor {(1,2)}) pt" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "{(5,5)}" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw pt2d anchor compose with rotate works" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-s", "e0:{pt2d [sh:circle, s:10]}", "-o", "(pt) -> (anchor {(1,2)} & rotate [90 a {(-0,0)}]) pt" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "{(0,0), (2,0), (1,3)}" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw hook comma draws the rotated output with the original" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-o", "(, (rotate [90 a (0% self)])) out" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[1,1]]" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw hook comma works with explicit outputs arrow" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-o", "(out) -> (, (rotate [90 a (0% self)])) out" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[1,1]]" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw train with draws both tine results" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-o", "(anchor {(2,0)} with anchor {(1,0)}) out" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[1,1]]" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw train comma middle draws rotate with scale" {
    defer cleanupOutputFiles();
    // (rotate [90 a (0% self)] , scale [[2,3]]) out
    // = the element rotated by 90 degrees together with the element scaled by (2,3).
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-o", "(rotate [90 a (0% self)] , scale [[2,3]]) out" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[1,1]]" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw train supports a hook as a tine" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-o", "(rotate [90 a (0% self)] with (, (anchor {(2,0)}))) out" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[1,1]]" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw train nested inside a train" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-o", "((anchor {(2,0)} with anchor {(0,0)}) with (anchor {(1,0)} with anchor {(0,0)})) out" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[1,1]]" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw rejects the removed on combinator" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-o", "(anchor {(1,0)} on anchor {(2,0)}) out" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[1,1]]" });
    defer result.deinit();

    try testing.expect(std.mem.containsAtLeast(u8, result.stderr, 1, "failed to parse outputs"));
}

test "zsat draw pt2d pure anchor with identity sibling works" {
    // out1's identity op triggers Phase 2 for all pairs; out2's pure anchor must
    // still translate its point set so its centroid lands on the anchor.
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{
        zsat_path, "draw",                                                                       "--out", "/dev/null",
        "-s",      "e0:{pt2d [sh:circle, s:10]}, e1:{pt2d [sh:square, s:10]}, e2:{vec2d [l:5]}", "-d",    "(pt0, pt1, vec0) -> (pt0 -> e0, pt1 -> e1, vec0 -> e2)",
        "-o",      "(out1, out2, out3) -> (out1, a {(0.75, 0.25)} out2, a {(0,0)} out3)",
    };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "{(0,0), (1,1)}\n{(0.3,0.3),(0.33,0.45),(0.75,0.75)}\n[[1,0.75]]" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw pt2d rotate works" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-s", "e0:{pt2d [sh:circle, s:10]}", "-o", "(pt) -> (rotate [90 a {(-0,0)}]) pt" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "{(0,0), (1,0)}" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw pt2d mirror works" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-s", "e0:{pt2d [sh:circle, s:10]}", "-o", "(pt) -> (mirror (x=1)) pt" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "{(0,0), (1,0)}" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw pt2d project works" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-s", "e0:{pt2d [sh:circle, s:10]}", "-o", "(pt) -> (project (y=0)) pt" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "{(0,0), (1,0)}" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw pt2d scale rejected" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-s", "e0:{pt2d [sh:circle, s:10]}", "-o", "(pt) -> (scale [[2,3]]) pt" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "{(0,0), (1,0)}" });
    defer result.deinit();

    try testing.expect(std.mem.containsAtLeast(u8, result.stderr, 1, "scale"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stderr, 1, "point"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stderr, 1, "pt2d"));
}

test "zsat draw pt2d orthogonal rejected" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-s", "e0:{pt2d [sh:circle, s:10]}", "-o", "(pt) -> (orthogonal (y=0)) pt" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "{(0,0), (1,0)}" });
    defer result.deinit();

    try testing.expect(std.mem.containsAtLeast(u8, result.stderr, 1, "orthogonal"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stderr, 1, "point"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stderr, 1, "pt2d"));
}

test "zsat draw pt2d center works" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-s", "e0:{pt2d [sh:circle, s:10]}", "-o", "(pt) -> (center) pt" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "{(0,0), (2,0)}" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw pt2d center shorthand works" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-s", "e0:{pt2d [sh:circle, s:10]}", "-o", "(pt) -> (c) pt" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "{(0,0), (2,0)}" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw vec2d center works" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-s", "e0:{vec2d [l:5]}", "-o", "(out) -> (center) out" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[1,1]]" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw vec2d center shorthand works" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-s", "e0:{vec2d [l:5]}", "-o", "(out) -> (c) out" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[1,1]]" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw pt2d scale works for vec2d" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "--out", "/dev/null", "-s", "e0:{vec2d [l:5]}", "-o", "(out) -> (scale [[2,3]]) out" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv, .stdin = "[[1,1]]" });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expectEqual(@as(u8, 0), result.code);
}

test "zsat draw line --help" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "line", "--help" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "mirror"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "y = x"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "x = C"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "y = C"));
}

test "zsat draw color --help" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "color", "--help" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "CSS color name"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "c:"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "black"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "aqua"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "zsat draw color red --help"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "zsat draw color c --help"));
}

test "zsat draw color NAME --help" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "color", "red", "--help" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "red"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "ff0000"));
}

test "zsat draw color LETTER --help" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "color", "c", "--help" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "Colors beginning with 'c'"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "cadetblue"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "crimson"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "cyan"));
    try testing.expect(!std.mem.containsAtLeast(u8, result.stdout, 1, "darkred"));
}

test "zsat draw objects --help" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "objects", "--help" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "vec2d"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "pt2d"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "point"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "line"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "angle"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "color"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "background"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "zsat draw vec2d --help"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "zsat draw pt2d --help"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "poly2d"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "zsat draw poly2d --help"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "zsat draw poly2d style --help"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "zsat draw poly2d output --help"));
    // Objects overview includes every polygon topic.
}

test "zsat draw background --help" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "background", "--help" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "background"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "back"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "c:NAME"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "o:N"));
}

test "zsat draw angle --help" {
    defer cleanupOutputFiles();
    const argv = &[_][]const u8{ zsat_path, "draw", "angle", "--help" };
    var result = try cmdtest.run(std.testing.io, .{ .argv = argv });
    defer result.deinit();

    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "degrees"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "radians"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "1r4p"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "-1r6p"));
    try testing.expect(std.mem.containsAtLeast(u8, result.stdout, 1, "pi"));
}
