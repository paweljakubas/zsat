const std = @import("std");
const common = @import("draw/common.zig");

/// Help text for `zsat draw vec2d --help`
pub const vec2d_help =
    \\Vector data is the primary input format for `zsat draw`.
    \\
    \\Input shape:
    \\  stdin delivers one or more data rows, separated by newlines.
    \\  Each row is a comma-separated list of vector elements enclosed in [[...]].
    \\
    \\  [[x1,y1], [x2,y2], ...]   -- multi-segment vector (one object)
    \\  [[x1,y1]], [[x2,y2]]       -- two independent vectors (gathered, same style)
    \\  [[x1,y1]]\n[[x2,y2]]      -- two separate data rows (different styles possible)
    \\
    \\Coordinate systems:
    \\  xy     -- values are (x, y) in Cartesian space
    \\  polar  -- values are (r, phi) where phi is in degrees or radians
    \\
    \\Vector elements in a single row compose sequentially:
    \\  the second element starts where the first ends, and so on.
    \\  This forms a polyline that is treated as a single object:
    \\  it adopts one style and undergoes transformations as a whole.
    \\
    \\Every vector must be anchored in space before it can be drawn.
    \\  Use `anchor POINT` in the --outputs expression to pin the vector.
    \\  See `zsat draw point --help` for how to specify POINT.
    \\
    \\Vectors can also be transformed (rotated, scaled, mirrored) before anchoring.
    \\  Use `&` to compose operations: `(op2 & op1) out` means op2(op1(out)).
    \\  See `zsat draw vec2d output --help` for the available operations.
    \\
    \\Examples:
    \\  echo '[[1,1]]' | zsat draw
    \\  echo '[[1,1],[-1,0]]' | zsat draw
    \\  printf '[[1,1]]\n[[0,1]]' | zsat draw -s 'e0:{vec2d}, e1:{[c:red]}' \\
    \\    -d '(v0,v1) -> (v0 -> e0, v1 -> e1)' \\
    \\    -o '(o0,o1) -> ((a {(0,0)}) o0, (a {(0,0)}) o1)'
;

/// Help text for `zsat draw vec2d style --help`
pub const vec2d_style_help =
    \\Style definition syntax:
    \\  eN:{TYPE ORIENTATION STEPS [ATTRIBUTES]}
    \\
    \\  eN     -- style key (e0, e1, ...) used for referencing in --datum
    \\  {...}  -- style body; all fields are optional and inherit from defaults
    \\
    \\Saved definitions from ~/.config/zsat/zsat.conf:
    \\  NS::NAME      -- use a single saved definition, e.g. sleek::e0
    \\  use NS        -- import every definition of NS, usable as e0, a0, ...
    \\  use NS as P   -- import every definition of NS under the prefix P, usable as P::e0, P::a0, ...
    \\
    \\Importing more than one namespace requires an alias for each of them:
    \\  use sleek1 as s1, use sleek2 as s2, s1::e0, s2::a0
    \\A single 'use NS' keeps the bare names (e0, a0, ...) available.
    \\
    \\Storing a definition back with --save NS::KEY:
    \\  zsat draw --save myns::e1 --styles 'e1:{vec2d xy fixed last [c:blue]}'
    \\  --save writes the definition of KEY given in --styles into namespace NS of
    \\  ~/.config/zsat/zsat.conf, where it can later be used as NS::KEY. The
    \\  namespace is created when it is not there yet. Storing a key that already
    \\  exists in that namespace fails, unless --overwrite is given.
    \\  A definition that inherits from another one, whether it was written in
    \\  --styles or came from a namespace, is saved with that inheritance folded
    \\  in, so the stored line names no base and keeps meaning the same thing
    \\  whatever it is loaded next to. Settings left at their default are left out
    \\  of the stored line and fall back to the built-in defaults.
    \\
    \\TYPE (default: vec2d):
    \\  vec2d  -- input is parsed as 2D vectors
    \\
    \\COORDINATE SYSTEM (default: xy):
    \\  xy     -- values are (x, y) Cartesian coordinates
    \\  polar  -- values are (r, phi) where phi is an angle
    \\
    \\ORIENTATION (default: fixed):
    \\  fixed   -- each segment is defined in global coordinates
    \\  origin  -- each segment's origin is the end of the previous segment
    \\  coord   -- like origin, but the x-axis also aligns with the previous segment
    \\
    \\STEPS (default: last):
    \\  last  -- plot only the final result after all transformations
    \\  all   -- plot every intermediate step of composed transformations
    \\
    \\ATTRIBUTES inside [...]:
    \\  l:N  -- line width in pixels (default: 10)
    \\  c:NAME  -- line color, any CSS color name (default: black)
    \\  o:N  -- line opacity, 0..100 (default: 100)
    \\  e:MODE  -- line ending: none | butt | round | square (default: none)
    \\  j:MODE  -- line join: none | miter | round | bevel (default: none)
    \\  d:[D1,O1,D2,O2,...] OFFSET  -- dashing pattern and offset in pixels
    \\
    \\Style inheritance:
    \\  e1: e0{[c: red]}     -- e1 copies e0, then overrides c to red
    \\  e2: e1{[d: [10,5] 0]}  -- e2 copies e1, then adds dashing
    \\
    \\Examples:
    \\  e0:{vec2d xy fixed last [l:15, c: aqua]}
    \\  e0:{vec2d polar origin all [l:5, c: red, d: [40,10] 0]}
;

/// Help text for `zsat draw vec2d output --help`
pub const vec2d_output_help =
    \\The --outputs expression defines how each data row is transformed and anchored.
    \\
    \\Syntax:
    \\  (out0, out1, ...) -> (EXPR0, EXPR1, ...)
    \\
    \\Each EXPR is a composition of operations applied right-to-left:
    \\  (op3 & op2 & op1) out   means   op3( op2( op1( out ) ) )
    \\
    \\Available operations:
    \\
    \\  anchor POINT      -- mandatory; pins the vector at the given point
    \\  rotate ANGLE around POINT  -- rotate counter-clockwise by ANGLE degrees
    \\  scale [SX,SY]     -- scale x and y components independently
    \\  mirror (LINE)     -- reflect across LINE
    \\  project TARGET    -- project onto a line or another output's direction
    \\  orthogonal TARGET -- orthogonal component relative to a line or output
    \\  center            -- replace the vector chain with the point at its center:
    \\                       for a single vector this is the middle of the vector;
    \\                       for a chain of vectors it is the centroid of the
    \\                       segment midpoints weighted by segment length
    \\
    \\Shorthand forms:
    \\  a   -- anchor
    \\  r   -- rotate
    \\  s   -- scale
    \\  m   -- mirror
    \\  p   -- project
    \\  o   -- orthogonal
    \\  c   -- center
    \\  s/sh -- shift (translate)
    \\
    \\ANGLE syntax:
    \\  90        -- 90 degrees
    \\  -45       -- negative 45 degrees (clockwise)
    \\  1r4p      -- pi/4  = 45 degrees
    \\  -1r6p     -- -pi/6 = -30 degrees
    \\  p         -- pi    = 180 degrees
    \\
    \\POINT syntax:  see `zsat draw point --help`
    \\LINE syntax:   see `zsat draw line --help`
    \\
    \\TARGET for project / orthogonal:
    \\  (LINE)            -- a line, e.g. (y=0) or (y=2x+1)
    \\  outN              -- reference to another output's direction
    \\  POINT             -- explicit point; produces a UNIT vector anchored there
    \\
    \\When TARGET is another output (e.g. `out2`):
    \\  - `p out2` projects the current vector onto out2's line
    \\  - `o out2` gives the orthogonal component; it starts where projection ends
    \\  - projection + orthogonal = original vector (as vectors)
    \\
    \\When TARGET is a POINT (e.g. `{(1,1)}` or `(beg out2)`):
    \\  - `p POINT` produces a unit vector parallel to the current output
    \\  - `o POINT` produces a unit vector 90 degrees CCW from the current output
    \\  - both are anchored at the resolved POINT
    \\
    \\Examples:
    \\  (out) -> (a {(0,0)}) out
    \\  (out) -> (r [90 a (0% self)] & a {(0,0)}) out
    \\  (out) -> (m (y=x) & a {(0,0)}) out
    \\  (out) -> (s [[2,1]] & a {(0,0)}) out
    \\  (out) -> (r [45 a (mid self)] & s [[1,2]] & a {(0,0)}) out
    \\  (out) -> (p out2 & a {(1,1)}) out        -- project onto out2's line
    \\  (out) -> (o out2 & a {(1,1)}) out        -- orthogonal to out2's direction
    \\  (out) -> (p (beg out2) & a {(1,1)}) out  -- unit vector anchored at out2's start
    \\  (out) -> (c) out                    -- collapse the chain to its center point
;

/// Help text for `zsat draw pt2d --help`
pub const pt2d_help =
    \\Points are an input format for `zsat draw`. Each point is drawn as a
    \\marker (circle or square) at its coordinates, using the point's style.
    \\
    \\Input shape:
    \\  stdin delivers one or more data rows, separated by newlines.
    \\  Each row is a comma-separated list of points enclosed in {...}.
    \\
    \\  {(x1,y1)}                  -- a single point
    \\  {(x1,y1), (x2,y2), ...}    -- multiple points (gathered, same style)
    \\  {(x1,y1)}\n{(x2,y2)}      -- two separate data rows (different styles possible)
    \\
    \\  {(1,1)}                    -- one point at (1,1)
    \\  {(0,0), (1,0), (0,1)}      -- three points in one row
    \\
    \\Coordinate systems:
    \\  xy     -- values are (x, y) in Cartesian space
    \\  polar  -- values are (r, phi) where phi is an angle
    \\
    \\Every point in a row shares the same style and is drawn as a marker.
    \\  See `zsat draw pt2d style --help` for the available attributes.
    \\
    \\Output:
    \\  Use the identity output `(pt) -> pt` to draw the raw input points.
    \\  Points can also be anchored, rotated, mirrored and projected before
    \\  drawing. See `zsat draw pt2d output --help` for the available operations.
    \\
    \\Examples:
    \\  printf '{(1,1)}' | zsat draw -s 'e0:{pt2d [sh:circle, s:10]}' -o '(pt) -> pt'
    \\  printf '{(0,0), (1,0), (0,1)}' | zsat draw \\
    \\    -s 'e0:{pt2d [sh:square, s:5, c: red]}' -o '(pt) -> pt'
;

/// Help text for `zsat draw pt2d style --help`
pub const pt2d_style_help =
    \\Style definition syntax:
    \\  eN:{pt2d COORDINATE-SYSTEM [ATTRIBUTES]}
    \\
    \\  eN     -- style key (e0, e1, ...) used for referencing in --datum
    \\  {...}  -- style body; all fields are optional and inherit from defaults
    \\
    \\Saved definitions from ~/.config/zsat/zsat.conf:
    \\  NS::NAME      -- use a single saved definition, e.g. sleek::p0
    \\  use NS        -- import every definition of NS, usable as e0, a0, ...
    \\  use NS as P   -- import every definition of NS under the prefix P, usable as P::e0, P::a0, ...
    \\
    \\Importing more than one namespace requires an alias for each of them:
    \\  use sleek1 as s1, use sleek2 as s2, s1::p0, s2::p0
    \\A single 'use NS' keeps the bare names (e0, a0, ...) available.
    \\
    \\Storing a definition back with --save NS::KEY:
    \\  zsat draw --save myns::p1 --styles 'p1:{pt2d [sh:circle, s:20, c:blue]}'
    \\  --save writes the definition of KEY given in --styles into namespace NS of
    \\  ~/.config/zsat/zsat.conf, where it can later be used as NS::KEY. The
    \\  namespace is created when it is not there yet. Storing a key that already
    \\  exists in that namespace fails, unless --overwrite is given.
    \\  A definition that inherits from another one, whether it was written in
    \\  --styles or came from a namespace, is saved with that inheritance folded
    \\  in, so the stored line names no base and keeps meaning the same thing
    \\  whatever it is loaded next to. Settings left at their default are left out
    \\  of the stored line and fall back to the built-in defaults.
    \\
    \\TYPE:
    \\  pt2d  -- input is parsed as 2D points and drawn as markers
    \\
    \\COORDINATE SYSTEM (default: xy):
    \\  xy     -- values are (x, y) Cartesian coordinates
    \\  polar  -- values are (r, phi) where phi is an angle
    \\
    \\ATTRIBUTES inside [...]:
    \\  sh:MODE  -- marker shape: circle | square (default: circle)
    \\  s:N      -- marker size in pixels; diameter for circles,
    \\              side length for squares (default: 10)
    \\  c:NAME   -- marker color, any CSS color name (default: black)
    \\  o:N      -- marker opacity, 0..100 (default: 100)
    \\
    \\Examples:
    \\  e0:{pt2d [sh:square, s:5]}
    \\  e0:{pt2d [sh:circle, s:8, c: red, o: 50]}
    \\  e0:{pt2d polar [sh:circle, s:8]}
;

/// Help text for `zsat draw pt2d output --help`
pub const pt2d_output_help =
    \\The --outputs expression defines how each point row is transformed and anchored.
    \\
    \\Syntax:
    \\  (pt0, pt1, ...) -> (EXPR0, EXPR1, ...)
    \\
    \\Each EXPR is a composition of operations applied right-to-left:
    \\  (op3 & op2 & op1) pt   means   op3( op2( op1( pt ) ) )
    \\
    \\Available operations for points:
    \\
    \\  anchor POINT      -- move the point set so its centroid lands on POINT:
    \\                       a single point moves exactly onto POINT, multiple
    \\                       points all shift by the same (POINT - centroid) vector
    \\  rotate ANGLE around POINT  -- rotate counter-clockwise by ANGLE degrees
    \\  mirror (LINE)     -- reflect the point(s) across LINE
    \\  project TARGET    -- project the point(s) onto a line or direction
    \\  center            -- replace the point(s) with their centroid (average position)
    \\
    \\Operations that do NOT make sense for points and are rejected:
    \\  scale SX,SY       -- a point carries no magnitude to scale
    \\  orthogonal TARGET -- a point carries no direction for an orthogonal component
    \\
    \\Shorthand forms:
    \\  a   -- anchor
    \\  r   -- rotate
    \\  m   -- mirror
    \\  p   -- project
    \\  c   -- center
    \\  s/sh -- shift (translate)
    \\
    \\ANGLE syntax:
    \\  90        -- 90 degrees
    \\  -45       -- negative 45 degrees (clockwise)
    \\  1r4p      -- pi/4  = 45 degrees
    \\  -1r6p     -- -pi/6 = -30 degrees
    \\  p         -- pi    = 180 degrees
    \\
    \\POINT syntax:  see `zsat draw point --help`
    \\LINE syntax:   see `zsat draw line --help`
    \\
    \\TARGET for project:
    \\  (LINE)            -- a line, e.g. (y=0) or (y=2x+1)
    \\  outN              -- reference to another output's direction
    \\
    \\Examples:
    \\  (pt) -> pt                          -- draw raw input points
    \\  (pt) -> (a {(0,0)}) pt              -- shift points so centroid lands on (0,0)
    \\  (pt) -> (r [90 a (0% self)] & a {(0,0)}) pt  -- rotate 90 degrees
    \\  (pt) -> (m (y=x) & a {(0,0)}) pt    -- mirror across y=x
    \\  (pt) -> (p (y=0) & a {(0,0)}) pt    -- project onto the line y=0
    \\  (pt) -> (c) pt                      -- collapse all points to their centroid
;

/// Help text for `zsat draw poly2d --help`
pub const poly2d_help =
    \\Polygons are an input format for `zsat draw`. A polygon is drawn as a
    \\filled and/or stroked closed shape, optionally with a marker on every
    \\vertex, using the polygon's style.
    \\
    \\Input shape:
    \\  stdin delivers one or more data rows, separated by newlines.
    \\  Each row is a comma-separated list of polygons enclosed in [...].
    \\  Each polygon is a comma-separated list of point groups in {...}.
    \\
    \\  [[{(x1,y1)},{(x2,y2)},...]]         -- one polygon (one ring)
    \\  [[pts1],[pts2],...]                  -- several polygons in one row
    \\
    \\  A point group may itself list several points, which are flattened into
    \\  the ring in the order written:
    \\  [[{(0,0),(1,0)},{(1,1)}]]            -- ring (0,0),(1,0),(1,1)
    \\
    \\  [[{(0,0)},{(1,0)},{(1,1)}]]          -- a triangle
    \\  [[{(0,0)},{(1,0)},{(1,1)},{(0,1)}]]  -- a square
    \\  [[ptsA],[ptsB]]                      -- two polygons, one style
    \\
    \\  The ring is always closed; repeating the first point at the end is
    \\  allowed. Repeated vertices still contribute to centroid calculations.
    \\
    \\Coordinate systems:
    \\  xy     -- values are (x, y) in Cartesian space
    \\  polar  -- values are (r, phi) where phi is an angle in degrees;
    \\            vertices are converted to Cartesian before output transforms
    \\
    \\Every polygon in a row shares the same style. A style has three independent
    \\aspects: `line` (outline), `fill` (interior) and `point` (vertex markers).
    \\  See `zsat draw poly2d style --help` for the available attributes.
    \\
    \\Output:
    \\  Use the identity output `(pt) -> pt` to draw the raw input polygons.
    \\  Polygon rows are point-like, so they follow the point output rules.
    \\  See `zsat draw poly2d output --help` for the available operations.
    \\
    \\Examples:
    \\  printf '[[{(0,0)},{(1,0)},{(1,1)}]]' | zsat draw \\
    \\    -s 'e0:{poly2d fill:[c:red]}' -o '(pt) -> pt'
    \\  printf '[[{(0,0)},{(1,0)},{(1,1)},{(0,1)}]]' | zsat draw \\
    \\    -s 'e0:{poly2d line:[c:black], fill:[c:grey, o:50], point:[s:8, c:blue]}' \\
    \\    -o '(pt) -> pt'
;

/// Help text for `zsat draw poly2d style --help`
pub const poly2d_style_help =
    \\Style definition syntax:
    \\  eN:{poly2d COORDINATE-SYSTEM ORIENTATION STEPS BLOCKS}
    \\
    \\  eN     -- style key (e0, e1, ...) used for referencing in --datum
    \\  {...}  -- style body; all fields are optional and inherit from defaults
    \\
    \\Saved definitions from ~/.config/zsat/zsat.conf:
    \\  NS::NAME      -- use a single saved definition, e.g. sleek::e0
    \\  use NS        -- import every definition of NS, usable as e0, a0, ...
    \\  use NS as P   -- import every definition of NS under the prefix P
    \\
    \\Storing a definition back with --save NS::KEY:
    \\  zsat draw --save myns::e1 --styles 'e1:{poly2d fill:[c:red]}'
    \\  See `zsat draw pt2d style --help` for the full rules of --save,
    \\  --overwrite and inheritance; they are the same for polygons.
    \\
    \\TYPE:
    \\  poly2d  -- input is parsed as 2D polygons and drawn as filled/stroked
    \\             closed shapes with optional vertex markers
    \\
    \\COORDINATE SYSTEM (default: xy):
    \\  xy     -- values are (x, y) Cartesian coordinates
    \\  polar  -- values are (r, phi) where phi is an angle in degrees;
    \\            vertices are converted to Cartesian before output transforms
    \\
    \\ORIENTATION (default: fixed):
    \\  fixed | origin | coord
    \\         -- transformation frame; pure polygon anchors translate the
    \\            complete shape so its vertex-average centroid hits the target
    \\
    \\STEPS (default: last):
    \\  last   -- draw only the final polygon state
    \\  all    -- draw every retained polygon state, including intermediates
    \\
    \\BLOCKS (comma-separated, each optional):
    \\  line:[...]  -- the outline (stroke). Omitting the block uses the default
    \\                 black outline; write line:none to draw no outline.
    \\  fill:[...]  -- the interior. Fill is ON by default; write fill:none
    \\                 (or o:0) to draw no interior.
    \\  point:[...] -- a marker on every vertex. Off by default; write the
    \\                 block to turn the markers on, or point:none to turn
    \\                 markers off while keeping their shape/size.
    \\
    \\LINE attributes inside line:[...] (same as vec2d):
    \\  l:N      -- outline width in normalized units; use lO:N for output
    \\              pixels (default: lO:10)
    \\  c:NAME   -- outline color, any CSS color name (default: black)
    \\  o:N      -- outline opacity, 0..100 (default: 100)
    \\  e:MODE   -- line cap: butt | round | square (default: butt)
    \\  j:MODE   -- line join: miter | round | bevel (default: miter)
    \\  d:PATTERN-- dash pattern, e.g. d:[2, 3] 5 (default: none)
    \\
    \\FILL attributes inside fill:[...]:
    \\  c:NAME   -- fill color, any CSS color name (default: grey)
    \\  o:N      -- fill opacity, 0..100 (default: 75)
    \\
    \\POINT attributes inside point:[...] (same as pt2d):
    \\  sh:MODE  -- marker shape: circle | square (default: circle)
    \\  s:N      -- marker size in pixels; diameter for circles,
    \\              side length for squares (default: 10)
    \\  c:NAME   -- marker color (default: the outline color)
    \\  o:N      -- marker opacity, 0..100 (default: the outline opacity)
    \\
    \\DEFAULTS:
    \\  outline: black, 10 px, opacity 100
    \\  fill:    grey, opacity 75
    \\  point:   none (markers off)
    \\
    \\Examples:
    \\  e0:{poly2d}                                  -- grey filled, black outline
    \\  e0:{poly2d fill:[c:red, o:50]}
    \\  e0:{poly2d line:none, fill:[c:blue]}         -- filled, no outline
    \\  e0:{poly2d fill:none, line:[c:black], point:[sh:square, s:8, c:blue]}
    \\  e0:{poly2d polar fill:[c:green], point:[sh:circle, s:5]}
;

/// Help text for `zsat draw poly2d output --help`
pub const poly2d_output_help =
    \\The --outputs expression defines how each polygon row is transformed and
    \\anchored. Polygon rows are point-like: every ring vertex is treated as a
    \\point, so the point output rules apply, applied to all vertices at once.
    \\
    \\Syntax:
    \\  (pt0, pt1, ...) -> (EXPR0, EXPR1, ...)
    \\
    \\Each EXPR is a composition of operations applied right-to-left:
    \\  (op3 & op2 & op1) pt   means   op3( op2( op1( pt ) ) )
    \\
    \\Available operations for polygons:
    \\
    \\  anchor POINT      -- move the polygon so its centroid lands on POINT
    \\  shift VECTOR      -- translate every vertex by VECTOR
    \\  rotate ANGLE around POINT  -- rotate counter-clockwise by ANGLE degrees
    \\  mirror (LINE)     -- reflect the polygon across LINE
    \\  project TARGET    -- project every vertex onto TARGET; the resulting
    \\                       ring may be degenerate
    \\  center            -- replace the polygon with its centroid
    \\
    \\Operations that do NOT make sense for polygons and are rejected:
    \\  scale SX,SY       -- a point carries no magnitude to scale
    \\  orthogonal TARGET -- a point carries no direction for an orthogonal component
    \\
    \\Shorthand forms:
    \\  a   -- anchor
    \\  r   -- rotate
    \\  m   -- mirror
    \\  p   -- project
    \\  c   -- center
    \\  s/sh-- shift (translate)
    \\
    \\ANGLE syntax:
    \\  90        -- 90 degrees
    \\  -45       -- negative 45 degrees (clockwise)
    \\  1r4p      -- pi/4  = 45 degrees
    \\  p         -- pi    = 180 degrees
    \\
    \\POINT syntax:  see `zsat draw point --help`
    \\LINE syntax:   see `zsat draw line --help`
    \\
    \\Examples:
    \\  (pt) -> pt                          -- draw raw input polygons
    \\  (pt) -> (a {(0,0)}) pt              -- shift so the centroid lands on (0,0)
    \\  (pt) -> (r [90 a (0% self)] & a {(0,0)}) pt  -- rotate 90 degrees
    \\  (pt) -> (m (y=x) & a {(0,0)}) pt    -- mirror across y=x
    \\  (pt) -> (p (y=0)) pt                -- project all vertices onto y=0
;

/// Help text for `zsat draw point --help`
pub const point_help =
    \\Points are used inside transformations (rotate, anchor, scale) to specify
    \\locations in space. A point can be given explicitly or by reference.
    \\
    \\Explicit point:
    \\  {(X, Y)}     -- absolute coordinates, e.g. {(0,0)} or {(1.5, -2)}
    \\
    \\Self-reference (referring to the object being transformed):
    \\  (beg self)       -- beginning of the current polyline
    \\  (mid self)       -- midpoint of the current polyline
    \\  (end self)       -- end of the current polyline
    \\  (0% self)        -- same as beg
    \\  (50% self)       -- same as mid
    \\  (100% self)      -- same as end
    \\  (-25% self)      -- 25% before the beginning
    \\  (125% self)      -- 25% past the end
    \\
    \\Cross-reference (referring to another output):
    \\  (beg out0)       -- beginning of output out0
    \\  (mid out1)       -- midpoint of output out1
    \\  (25% out0)       -- quarter-way along out0
    \\
    \\The `self` keyword refers to the result of the immediately preceding
    \\operation in the composition chain. `beg`, `mid`, and `end` are aliases
    \\for 0%, 50%, and 100% respectively.
    \\
    \\Examples:
    \\  rotate [90 a (0% self)]     -- rotate around the start of the vector
    \\  rotate [45 a (mid self)]    -- rotate around its midpoint
    \\  anchor (end out0)           -- anchor at the end of another output
;

/// Help text for `zsat draw line --help`
pub const line_help =
    \\Lines are used as the axis of reflection in the `mirror` transformation.
    \\
    \\Syntax:
    \\  (y = MX + B)    -- general line with slope M and intercept B
    \\  (y = C)         -- horizontal line
    \\  (x = C)         -- vertical line
    \\
    \\Special convenient forms:
    \\  (y = x)         -- diagonal through the origin (slope 1)
    \\  (y = -x)        -- diagonal through the origin (slope -1)
    \\  (x = 0)         -- the y-axis
    \\  (y = 0)         -- the x-axis
    \\
    \\The line is interpreted in the current coordinate system. In `fixed`
    \\mode this is the global system; in `origin` or `coord` mode it is
    \\the local system attached to the end of the previous step.
    \\
    \\Examples:
    \\  m (y = x)               -- mirror across the line y = x
    \\  m (x = 0.5)             -- mirror across the vertical line x = 0.5
    \\  m (y = 1) & m (x = 0.5) -- two successive mirrors
;

/// Help text for `zsat draw color --help`
pub const color_help =
    \\Colors are specified by name in the `c` (color) attribute.
    \\
    \\Any standard CSS color name is accepted (148 names in total).
    \\Common choices include:
    \\
    \\  black, white, grey, silver
    \\  red, green, blue, yellow, cyan, magenta
    \\  orange, purple, brown, pink
    \\  aqua, teal, navy, lime, olive
    \\  coral, salmon, tomato, gold
    \\  lightblue, lightgreen, lightgrey, lightcoral
    \\  darkred, darkgreen, darkblue, darkgrey
    \\  aliceblue, antiquewhite, azure, beige, bisque
    \\
    \\Inspect a specific color, showing a swatch next to its name:
    \\  zsat draw color red --help
    \\  zsat draw color rebeccapurple --help
    \\
    \\List every color beginning with a letter, one swatch per name:
    \\  zsat draw color c --help
    \\  zsat draw color d --help
    \\
    \\Examples:
    \\  c: black
    \\  c: aqua
    \\  c: lightcoral
    \\  c: rebeccapurple
;

/// Help text for `zsat draw border --help`
pub const border_help =
    \\Borders can be added to panes to frame the drawing area.
    \\
    \\Defining borders in --styles (reusable):
    \\  bN: {border [ATTR1, ATTR2, ...]}
    \\  bN: {border}               -- use all defaults
    \\
    \\Namespaces (reusable definitions in ~/.config/zsat/zsat.conf):
    \\  use NS        -- import every definition of NS, usable as b0, ...
    \\  use NS as P   -- import under the prefix P, usable as P::b0, ...
    \\  With more than one namespace, alias every one of them.
    \\
    \\Attributes (defaults: w=10, c=black, o=100):
    \\  width:N  or  w:N   -- border thickness in pixels
    \\  opacity:N  or  o:N -- opacity from 0 to 100
    \\  color:NAME  or  c:NAME -- any CSS color name
    \\
    \\Using borders in --panes:
    \\  border: bN               -- reference a named border defined in --styles
    \\  border: NS::bN           -- the same, from a stored namespace
    \\  border: [ATTR1, ...]     -- inline border definition
    \\
    \\When a border is present, the plot elements are inset by the border
    \\width so they do not overlap the frame. For example, a 600-wide pane
    \\with a border width of 30 leaves 540 pixels for the plot content.
    \\
    \\Examples:
    \\  --styles 'b0: {border [w:30, c:red]}' --panes 'p0:{size: 600x600, border: b0}'
    \\  --panes 'p0:{size: 600x600, border: [w:20, c:blue]}'
    \\  --styles 'b1: {border}' --panes 'p1:{border: b1}'
;

/// Help text for `zsat draw background --help`
pub const background_help =
    \\A background is the color behind a pane's plot elements. It fills the
    \\whole drawing area; a pane border, when present, is drawn on top of it and
    \\is not part of the background. When no background is given, the pane is
    \\white, as before.
    \\
    \\Using the background in --panes:
    \\  background: [ATTR1, ...]     -- inline background definition
    \\  back: [ATTR1, ...]           -- same, shorthand
    \\
    \\Attributes (defaults: c=white, o=100):
    \\  color:NAME  or  c:NAME -- any CSS color name
    \\  opacity:N  or  o:N -- opacity from 0 to 100
    \\
    \\Examples:
    \\  --panes 'p0:{size: 600x600, background: [c:lightyellow]}'
    \\  --panes 'p0:{size: 600x600, border: [w:20, c:blue], back: [c:black, o:10]}'
;

/// Help text for `zsat draw axis --help`
pub const axis_help =
    \\Axes are reference lines that can carry ticks and value labels.
    \\They are defined in --styles and drawn in --outputs between two points.
    \\
    \\Defining axes in --styles (reusable):
    \\  aN: {axis line:[ATTR1, ...], ticks:[...], values:[...]}
    \\  aN: {axis line:[ATTR1, ...]}     -- only the line
    \\  aN: {axis}                       -- use all defaults
    \\
    \\LINE attributes (defaults: s=2, c=black, o=100):
    \\  size:N  or  s:N      -- line thickness in pixels
    \\  color:NAME  or  c:NAME -- any CSS color name
    \\  opacity:N  or  o:N   -- opacity from 0 to 100
    \\
    \\TICKS attributes:
    \\  pos:LIST  or  p:LIST -- positions along the axis where ticks are drawn
    \\  style:[ATTR1, ...]   -- tick styling (see below)
    \\
    \\VALUES attributes:
    \\  vals:LIST  or  v:LIST -- values labeled along the axis
    \\  style:[ATTR1, ...]    -- label styling (see below)
    \\
    \\LIST syntax (for pos and vals):
    \\  2, 4, 6, 8          -- explicit positions
    \\  2, 4, .., 10        -- range; step is the difference of the first two values
    \\  10, 8, .., 2        -- descending range
    \\
    \\TICK STYLE attributes (defaults: s=1, c=black, o=100, h=5, f=above):
    \\  size:N  or  s:N      -- tick line width in pixels
    \\  height:N  or  h:N    -- tick length in pixels
    \\  form:MODE  or  f:MODE -- above | middle | below | dot | square
    \\  color:NAME  or  c:NAME
    \\  opacity:N  or  o:N
    \\
    \\VALUE STYLE attributes (defaults: s=12, c=black, o=100, sp=2, f=above,
    \\a=0, al=center):
    \\  size:N  or  s:N      -- font size in pixels
    \\  font:PATH            -- font file; "default" uses the built-in font
    \\  spacing:N  or  sp:N  -- gap between the tick and its label in pixels
    \\  form:MODE  or  f:MODE -- above | middle | below | dot | square
    \\  angle:ANGLE  or  a:ANGLE -- rotation of the label counter-clockwise
    \\                         from the axis direction; 0 = the label reads
    \\                         along the axis (horizontal text on a horizontal
    \\                         axis). ANGLE uses the same syntax as rotate:
    \\                         90, -45, 1r4p (=pi/4), p (=pi), etc.
    \\  edge:MODE  or  e:MODE   -- which point of the label sits on the
    \\                         offset: center | start | end
    \\                         (one-letter forms: c, s, e)
    \\  color:NAME  or  c:NAME
    \\  opacity:N  or  o:N
    \\
    \\Value labels are always placed beyond the tick tip, on the side the tick
    \\points to (form above/below), offset by the spacing -- regardless of
    \\whether the axis is horizontal, tilted, or vertical.
    \\
    \\The edge mode picks which point of the label lands on that offset, and it
    \\matters because labels differ in width. With e=center the middle of the
    \\label sits on the offset, so the label grows both ways and a long value
    \\reaches back across the axis line. With e=start the leading edge sits on
    \\the offset and the label extends away from the axis; with e=end the
    \\trailing edge sits on it and the label extends back toward the axis. Pin
    \\an edge to keep the distance from the axis line constant regardless of how
    \\many digits the value has:
    \\
    \\  values:[style:[f:below, a:-90, e:start]]  -- labels grow away from
    \\                                              a vertical axis
    \\  values:[style:[f:above, e:end]]            -- right-aligned columns
    \\
    \\start and end name the label's reading direction, which rotates with the
    \\angle, so e:start is not necessarily the leftmost edge on screen.
    \\
    \\The form direction is relative to the axis direction from the FROM point
    \\to the TO point: above lies to the left of the direction, below to the right.
    \\
    \\NAMESPACES (reusable definitions in ~/.config/zsat/zsat.conf):
    \\  use NS        -- import every definition of NS, usable as a0, e0, ...
    \\  use NS as P   -- import every definition of NS under the prefix P,
    \\                   usable as P::a0, P::e0, ...
    \\
    \\A single 'use NS' keeps the bare names (a0, e0) available.
    \\A key may also be named directly after the import, which names a
    \\definition the import already brought in:  use NS, a0, e0.
    \\
    \\With more than one namespace, alias every one of them:
    \\  use sleek1 as s1, use sleek2 as s2, s1::a0, s2::a0
    \\
    \\Storing a definition back with --save NS::KEY:
    \\  zsat draw --save myns::a1 --styles 'a1:{axis}'
    \\  --save writes the definition of KEY given in --styles into namespace NS of
    \\  ~/.config/zsat/zsat.conf, where it can later be used as NS::KEY. The
    \\  namespace is created when it is not there yet. Storing a key that already
    \\  exists in that namespace fails, unless --overwrite is given.
    \\  A definition that inherits from another one, whether it was written in
    \\  --styles or came from a namespace, is saved with that inheritance folded
    \\  in, so the stored line names no base and keeps meaning the same thing
    \\  whatever it is loaded next to. Settings left at their default are left out
    \\  of the stored line and fall back to the built-in defaults.
    \\
    \\Axis inheritance (style update rules):
    \\  aN: aM {ATTRIBUTES}  -- axis aN copies axis aM, then overrides the given
    \\                         line/ticks/values attributes. Sections not
    \\                         mentioned (and fields not written) are inherited.
    \\  a0: a1 {values:[vals:1,2,3]}  -- reuse a1's line and ticks, relabel values
    \\  The base aM must be defined before aN in --styles; referencing an
    \\  undefined base is an error.
    \\
    \\Drawing axes in --outputs:
    \\  ft {FROM} {TO} aN      -- draw axis aN between the two points
    \\  fromTo {FROM} {TO} aN  -- long form
    \\  POINTS are given as {(X, Y)} pairs; see `zsat draw point --help`.
    \\  The referenced aN must be defined in --styles.
    \\
    \\Examples:
    \\  --styles 'a0: {axis line:[c:black, s:2], ticks:[pos:0,1,..,2], values:[vals:0,1,..,2]}'
    \\  --outputs '(out) -> ((a {(0,0)}) out, ft {(0,0)} {(2,0)} a0)'
    \\  --styles 'a1: {a line:[c:grey, o:50]}'
    \\  --styles 'a1: {a line:[c:grey, o:50]}, a0: a1 {values:[vals:1,2,3]}'
;

/// Help text for `zsat draw angle --help`
pub const angle_help =
    \\Angles are used in transformations like `rotate` and in polar coordinates.
    \\They can be expressed in degrees, in radians, or as fractions of pi.
    \\
    \\Degrees (default):
    \\  90        -- 90 degrees counter-clockwise
    \\  -45       -- 45 degrees clockwise
    \\  180       -- half turn
    \\
    \\Radians using `p` for pi:
    \\  p         -- pi radians = 180 degrees
    \\  2p        -- 2*pi radians = 360 degrees
    \\  -1r2p     -- -pi/2 = -90 degrees
    \\  1r4p      -- pi/4 = 45 degrees
    \\  -1r6p     -- -pi/6 = -30 degrees
    \\
    \\Fraction syntax:
    \\  NUMrDENp  -- means (NUM/DEN) * pi
    \\  The `r` stands for ratio. This avoids writing decimals like 0.3333.
    \\
    \\Examples:
    \\  rotate [90 a (0% self)]           -- rotate 90 degrees
    \\  rotate [1r4p a (mid self)]        -- rotate 45 degrees (pi/4)
    \\  rotate [-1r6p a (end self)]       -- rotate -30 degrees (-pi/6)
    \\  r [2p a (beg self)]               -- full 360-degree rotation
;

/// Help text for `zsat draw m2d --help`
pub const m2d_help =
    \\Matrix2d grid: numeric matrix rendered over the whole plot surface.
    \\
    \\INPUT:
    \\  dimRow dimCol $ num1 num2 ... numRow*Col
    \\
    \\  dimRow and dimCol are positive integers; exactly dimRow * dimCol
    \\  whitespace-separated numbers follow the `$` delimiter. Integers and
    \\  decimal or scientific floats are accepted, including negative values.
    \\  Entries fill the matrix row by row, from top to bottom.
    \\
    \\The surface of m x n pixels is divided into dimRow by dimCol rectangles,
    \\each m/dimRow by n/dimCol pixels, with an optional border line (off by default),
    \\optional cell value text (off by default), and an optional legend.
    \\
    \\SHADES:
    \\  The minimum and maximum values split the range into `fillNum` equal
    \\  buckets. The highest bucket gets full fill color, the lowest gets
    \\  opacity 0, and intermediate buckets get evenly spaced opacity.
    \\
    \\CONTOUR:
    \\  `mode:contour` draws contour lines through cell values instead of shaded
    \\  cells: `lines:[n:N, c:COLOR, w:PIXELS]` sets level count (default 5),
    \\  color (default black), and width (default 1). The `lines` attributes
    \\  select one of three modes:
\\  1. `txt:[...]` -- one-color lines with one level value per contour
\\     placed where the clock line through the plot center crosses it
\\     (default `o:12u`, vertical center line near 12 o'clock). `o:CLOCKu`
\\     picks the crossing near the clock number, `o:CLOCKd` the one away
\\     from it. `o:[CLOCKu, CLOCKd, ...]` cycles through a list of selectors
\\     for successive level labels. No legend.
    \\  2. `txt:none` (default) -- lines shaded with the grid opacity gradient
    \\     from transparent to full `c`, no values, and a right legend showing
    \\     one box per level with its exact value.
    \\  3. `fill:on` -- areas between levels shaded with `fill:[c:COLOR]`
    \\     (default black), opaque contour lines in `c` (default black), and a
    \\     right legend showing one box per band between levels.
    \\  `legend:[...]` overrides the default right legend in modes 2 and 3;
    \\  `legend:none` turns it off.
    \\
    \\Example:
    \\  printf '2 3 $ 0 1 2 3 4 5\n' | zsat draw -s 'e0:{m2d}' -p 'p0:{size: 600x600}'
    \\
    \\See `zsat draw m2d style --help` for style attributes.
    \\Output transformations are not applied to matrix rows.
;

/// Help text for `zsat draw m2d style --help`
pub const m2d_style_help =
    \\Matrix2d style: `eN:{m2d [mode:grid|contour, line:[s:L, c:COLOR, o:OPACITY, e:CAP, j:JOIN, d:DASH], fill:[c:COLOR, n:SHADE-COUNT], txt:[c:COLOR, s:SIZE, o:OPACITY, f:FONT], lines:[n:N, c:COLOR, w:PIXELS, txt:[...], fill:none|on], legend:[dx:N, dy:N, o:DIR, min:V, max:V, txt:[...], line:[...], border:[...]]]}`
    \\
    \\  mode:grid|contour -- how the matrix is drawn: grid shades the cells
    \\                         (default), contour draws contour lines through
    \\                         the cell values (cell-center samples, four
    \\                         triangles per cell with a mean center).
    \\  fill:[c:COLOR, n:N] -- fill color (default black) and number of
    \\                         buckets (default 2, minimum 2)
    \\  line:[...]          -- border line around every cell, with the same
    \\                         attributes as poly2d `line`, plus s:N (or
    \\                         size:N) for thickness in pixels
    \\  line:none           -- no cell border (default)
    \\  txt:[...]           -- print each cell's value in the cell center,
    \\                         with the same attributes as `txt` (defaults:
    \\                         color black, size 16, opacity 100, font default)
    \\  txt:none            -- no cell value text (default)
    \\  lines:[...]         -- contour lines (mode:contour): n level count
    \\                         (default 5, minimum 1), c line color (default
    \\                         black), w line width in pixels (default 1),
    \\                         fill:none|on (default none). The attributes
    \\                         select one of three modes: txt:[...] gives
    \\                         one-color labeled lines (mode 1); txt:none with
    \\                         fill:none gives gradient lines and a right
    \\                         legend (mode 2, default); fill:on shades the
    \\                         areas between levels with fill:[c:COLOR] and
    \\                         draws opaque lines in c, plus a right legend
    \\                         (mode 3).
\\  lines txt           -- txt:[c:COLOR, s:SIZE, f:FONT, opacity:N, o:CLOCKu|d]
\\                         default txt:none. With txt present, one value
\\                         per level is printed where the virtual clock
\\                         line through the plot center crosses its contour
\\                         (default o:12u). o takes a clock hour 1-12:
\\                         12/6 vertical, 3/9 horizontal, others diagonal
\\                         through the center. Suffix u picks the crossing
\\                         near the clock number, suffix d the one away
\\                         from it. o:[12u, 12d] (or any count >= 1) cycles
\\                         through selectors for successive level labels;
\\                         o:[12u] is the same as o:12u. Opacity is set with
\\                         opacity:N (not o). With txt present the legend is
\\                         suppressed.
    \\                         With txt:none and fill:on the areas use the
    \\                         fill:[c:COLOR] shade ramp and the legend shows
    \\                         one box per band; otherwise the lines use the
    \\                         grid shade formula and the legend shows one box
    \\                         per level with its exact value.
    \\  legend:[...]        -- color boxes showing bucket shades, drawn outside
    \\                         the matrix plot (matrix keeps pane size).
    \\                         dx/dy box size (default 20x16), o orientation
    \\                         left|right|up|down (default right); the box count
    \\                         is fill n in grid mode, the level count in
    \\                         contour gradient mode, or one plus the level
    \\                         count in contour fill mode. min/max label the end
    \\                         boxes (default matrix range). line:[s:N, ...]
    \\                         outlines each box (s thickness in pixels,
    \\                         default matrix line). border:[w:N, s:N, ...]
    \\                         frames the whole legend (boxes and labels):
    \\                         w or width is the frame thickness in pixels
    \\                         (default 1 when border is given; w:0 or
    \\                         border:none turns it off), and s or spacing
    \\                         is the gap between the frame and its contents
    \\                         in pixels (default 4).
    \\  legend txt          -- txt:[c:COLOR, s:SIZE, f:FONT, o:LOC, opacity:N]
    \\                         prints bucket values inside the legend border
    \\                         frame when enabled, also when matrix txt is on.
    \\                         When every bucket holds at most one distinct
    \\                         matrix value, one value is printed in the middle
    \\                         of each bucket (n values from min to max).
    \\                         Otherwise the n+1 bucket boundaries are labeled
    \\                         (min at bottom/left, max at top/right).
    \\                         o sets label side relative to the boxes:
    \\                         left|right for a left|right legend, up|down for
    \\                         an up|down legend (default: outer side).
    \\  legend:none         -- no legend (default in grid mode and contour
    \\                         labels mode; contour gradient and fill modes
    \\                         show a right legend by default)
    \\
    \\Defaults: fill color black, 2 shades, no cell border, txt:none, legend:none, mode:grid.
;

/// Help text for `zsat draw objects --help`
pub const objects_help =
    \\The `draw` command works with geometric objects and concepts.
    \\Use the commands below to explore each topic in detail.
    \\
    \\  zsat draw vec2d --help
    \\       2D vector data format, input shapes, coordinate systems
    \\  zsat draw vec2d style --help
    \\       Style attributes: coordinate system, orientation, steps, line properties
    \\  zsat draw vec2d output --help
    \\       Output transformations: anchor, rotate, scale, mirror, center
    \\  zsat draw pt2d --help
    \\       Point input format, markers, and style attributes
    \\  zsat draw pt2d style --help
    \\       Point style attributes: shape, size, color, opacity
    \\  zsat draw poly2d --help
    \\       Polygon input format, rings, and coordinate systems
    \\  zsat draw poly2d style --help
    \\       Polygon fill, outline, vertex markers, orientation, and steps
    \\  zsat draw poly2d output --help
    \\       Polygon transformations: anchor, shift, rotate, mirror, project, center
    \\  zsat draw m2d --help
    \\       Matrix2d input format, grid cells, and shade buckets
    \\  zsat draw m2d style --help
    \\       Matrix2d fill color and shade count
    \\  zsat draw point --help
    \\       How to define points: explicit coordinates or references
    \\  zsat draw line --help
    \\       How to define lines for the mirror transformation
    \\  zsat draw angle --help
    \\       How to represent angles: degrees, radians, and fractions of pi
    \\  zsat draw color --help
    \\       Available color names for line color
    \\  zsat draw border --help
    \\       How to define pane borders: width, opacity, and color
    \\  zsat draw background --help
    \\       How to define the pane background: color and opacity
    \\  zsat draw axis --help
    \\       How to define axes: line, ticks, and value labels
;

/// Print help text directly (used as execFn for doc-only subcommands).
pub fn printHelpExec(ctx: @import("zli").CommandContext) !void {
    if (ctx.command.cmd_options.help) |help| {
        try ctx.writer.print("{s}\n", .{help});
    }
    try ctx.writer.flush();
}

/// Renders the interactive color reference.
///
/// `selector` is either:
///   - null: print the general `color_help` text,
///   - a single letter: list every color name beginning with that letter,
///   - a full color name: print a single swatch next to the name.
///
/// When `ansi` is true a filled, truecolor block is emitted as the swatch;
/// otherwise the RGB value is printed in a plain-text form.
pub fn renderColorReference(selector: ?[]const u8, ansi: bool, writer: anytype) !void {
    const sel = selector orelse {
        try writer.print("{s}\n", .{color_help});
        return;
    };

    if (sel.len == 1 and std.ascii.isAlphabetic(sel[0])) {
        const letter = std.ascii.toLower(sel[0]);
        try writer.print("Colors beginning with '{c}':\n\n", .{letter});
        var found = false;
        inline for (std.meta.tags(common.ColorName)) |c| {
            const name = @tagName(c);
            if (name[0] == letter) {
                try printSwatch(name, c, ansi, writer);
                found = true;
            }
        }
        if (!found) try writer.print("  (none)\n", .{});
        return;
    }

    if (std.meta.stringToEnum(common.ColorName, sel)) |c| {
        try printSwatch(sel, c, ansi, writer);
        return;
    }

    try writer.print("Unknown color: '{s}'.\n\n{s}\n", .{ sel, color_help });
}

fn printSwatch(name: []const u8, c: common.ColorName, ansi: bool, writer: anytype) !void {
    const rgb = common.colorNameToRGB(c);
    if (ansi) {
        try writer.print("  \x1b[48;2;{d};{d};{d}m      \x1b[0m  {s}\n", .{ rgb.r, rgb.g, rgb.b, name });
    } else {
        try writer.print("  [#{x:0>2}{x:0>2}{x:0>2}]  {s}\n", .{ rgb.r, rgb.g, rgb.b, name });
    }
}
