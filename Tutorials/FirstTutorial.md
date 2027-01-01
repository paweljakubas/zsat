# First **zsat** tutorial

**Table of Contents**
- [First try and how to explore the tool](#first-try-and-how-to-explore-the-tool)
- [Data shape to be plotted](#data-shape-to-be-plotted)
- [Defining styles](#defining-styles)
- [Multiple data](#multiple-data)
- [Datum transformation with straightforward composing](#datum-transformation-with-straightforward-composing)
- [Adding text](#adding-text)
- [Adding axis](#adding-axis)
- [Point2d data and its characteristic](#point2d-data-and-its-characteristic)
- [Polygon2d](#polygon2d)
- [Matrix2d](#matrix2d)
- [Matrix2d contour](#matrix2d-contour)
- [Persistent styles](#persistent-styles)
- [Combination opportunities](#combination-opportunities)
- [Exploring the tool through help](#exploring-the-tool-through-help)

## First try and how to explore the tool

Let's say we have a vector in the `xy` coordinate system, `[1,1]`, and want to plot it.
We can do it immediately by running:

```bash
echo '[[1,1]]' | zsat draw
```
![](fig1.png)

What you should see is a diagonal black line segment against a white background.
`zsat` interpreted the input as a vector, anchored it at `(0,0)`, chose the line color, and determined how it fits the figure — i.e., so that it almost completely fills the available space.
As `zsat` aims to be powerful and expressive, users might want a way to inspect these default settings and alter them.
This is exactly what the `--debug` optional argument offers — a peek at the exact settings used during the call.

```bash
echo '[[1,1]]' | zsat draw --debug
stdin:
[[1,1]]


--styles 'e0:{vec2d xy fixed last [l:10, c: black, o: 100, e:none, j: none, d:none]}, p0:{pt2d xy fixed last [sh:square, s:15, c: grey, o: 100]}, t0: {txt "txt" [c:red, s:20, f:default, o:100]}'
--datum '(vec) -> (vec -> e0)'
--outputs '(out) -> (anchor {(0,0)}) out'
--panes 'p0:{size: 600x600, border: none, background: {opacity: 100, color: white}}'
--frames '(out) -> out -> p0'
```
![](fig1.png)

There are many dimensions to master in the tool, and it is best to cover each aspect one by one.

**Pane definition**

`size` is expressed in pixels and is self explanatory.
By default, panes have no border. You can add one by inlining inside a pane border definition:

```bash
echo '[[1,1]]' | zsat draw -p 'p0:{size: 300x300, border: [w:20, c:red]}'
```

By default, background (not including border) is `background: [c:white, o:100]`.
Obviously, one can change it if there is a need - see below:

```bash
echo '[[1,1]]' | zsat draw -p 'p0:{size: 300x300, border: [w:20, c:red], background: [c:grey, o:90]}'
```


Or define a reusable border in `--styles` (`-s` could also be used) and reference it by name:

```bash
echo '[[1,1]]' | zsat draw -s 'b0: {border [w:20, c:red]}' -p 'p0:{size: 300x300, border: b0}'
```

The border width reduces the available drawing area: a 300-wide pane with a 20-pixel border leaves 260 pixels for the plot content. Border attributes support both full names and abbreviations:
- `width` / `w` — thickness in pixels
- `opacity` / `o` — opacity from 0 to 100
- `color` / `c` — any CSS color name

## Data shape to be plotted

We piped `[1,1]` to the input. But why the double brackets?
Because `zsat` handles two types of vector structures that need to be interpreted separately, and they are worth supporting and treating differently.
In general, `zsat` differentiates three cases for further processing and presentation:

**(a) Multi-segment vector**

A multi-segment vector is treated as one structure.
We already saw what `[[1,1]]` means — a vector from `(0,0)` to `(1,1)`.
`[[1,1], [-1,0]]` represents a two-segment vector where `[-1,0]` starts where `[1,1]` ends.
Hence, enclosing the vectors between `[` and `]` means composing them so that
a 2-segment vector from `(0,0)` through `(1,1)` to `(0,1)` is formed.
Let's see it:

```bash
echo '[[1,1],[-1,0]]' | zsat draw
```
![](fig2.png)

**(b) Gathered vectors**

If we write `[[1,1]], [[-1,0]]`, on the other hand, we have two vectors starting from `(0,0)`.
The first ends at `(1,1)`, the second at `(-1,0)`.
Gathering means all components will share the same style and, if processed, undergo the same transformation.

```bash
echo '[[1,1]],[[-1,0]]' | zsat draw
```
![](fig3.png)

**(c) Independent vectors**

Each vector structure is separated by a newline character (`\n`), meaning each one constitutes a separate entity that can have a different style and undergo different processing.

```bash
printf '[[1,1]]\n[[-1,0]]' | zsat draw
```
![](fig3.png)


In that case we have automatic replication of both datum and outputs arguments:

```bash
printf '[[1,1]]\n[[-1,0]]' | zsat draw --debug
stdin:
[[1,1]]
[[-1,0]]

--styles 'e0:{vec2d xy fixed last [l:10, c: black, o: 100, e:none, j: none, d:none]}, p0:{pt2d xy fixed last [sh:square, s:15, c: grey, o: 100]}, t0: {txt "txt" [c:red, s:20, f:default, o:100]}'
--datum '(vec, vec) -> (vec -> e0, vec -> e0)'
--outputs '(out, out) -> ((anchor {(0.0,0.0)}) out, (anchor {(0.0,0.0)}) out)'
--panes 'p0:{size: 600x600, border: none, background: {opacity: 100, color: white}}'
--frames '(out) -> out -> p0'
```

Thus we have two outputs in `--outputs` an it follows from the rotation that is applied with regards to inputs. So in case of two inputs, each input undergoes the same operation, anchoring at point `(0.0,0.0)`. The same for `--datum`, here both inputs are associated with the same style element, `e0`.

## Defining styles

The tool provides a default style for line, `e0`, point , `p0`, and text accessible via `t0`. When it comes to the line we have:

`e0:{vec2d xy fixed last [l:10, c: black, o: 100, e:none, j: none, d: none]}`.

Let's break down what each part means.

`e0` denotes that in other options this particular style is going to be refered by the `e0` key.
Once defined in the `styles` option, one can reuse the defined element by using `e0`.

What follows — `{...}` — is the definition body, i.e., the value associated with `e0`.
Here, many things happen and can be influenced.

First, `vec2d` indicates how data should be treated.
Here, stdin data is interpreted as 2D vector.
This means the input data conforms to the 2D vector shape described in the previous section.

`xy` denotes that data values — for example, `[1,2]` — should be interpreted in the XY coordinate system, and hence `x=1, y=2` there.
We also have a polar coordinate system available, which is invoked by writing `polar` rather than `xy`.
In that case `[1,30]` would be interpreted as `r=1, phi=30` degrees. More on that later.

`fixed` is the setting relevant only for n-segment vectors.
Here it denotes that each consecutive segment does not depend on its predecessor's location or orientation,
and its coordinate pair is expressed with regard to the global x and y axes.
This setting can be changed to either `origin` or `coord`, which both redefine the coordinate system
in which values are defined based on the previous segment, if present. More on that later.

`last` means that only the final image of the vector is plotted, which will become relevant when we introduce operations that, if composed with each other, create many intermediary images ending with the final one.
`last` denotes that we want only the final image to be plotted; `all` means the user wants all images — i.e., intermediary one(s) and the final — to be plotted. More on that later.

`[..]` is the vector styling setting:
- `l` means **line width**, expressed in pixels
- `c` means **line color**
- `o` means **line opacity**, where `0` is totally transparent and `100` is totally opaque
- `e` means **line ending**; besides the default `none`, the choices are `butt`, `round`, or `square`
- `j` stands for **line join** and is relevant for n-segment vectors; it describes how two segments are attached to each other. In addition to the default `none`, the choices are `miter`, `round`, and `bevel`
- `d` stands for **line dashing**, which is switched off by default, meaning a continuous line is used. If one wants to use it, the pattern is specified as `[dash1, off1, dash2, off2, ..]`, which means the width of the first dash, `dash1`, then empty space, specified by `off1`, and so on. After the pattern, the offset (in pixels) is provided: it tells how far from the start of the dashing pattern we should begin to plot. Every parameter is expressed in pixels. If the overall length of dashes and empty spaces within `[..]` is less than the vector to be covered, after covering the whole length of `[..]` the dashing pattern is continued until the whole length of the vector is covered. We will see examples soon.

Let's see some examples of vector styling.

```bash
echo '[[1,1]]' | zsat draw \
--styles 'e0{[l:15, c: aqua]}'
```
![](fig4.png)

We reused the default `e0` style and changed the line width to `15` and the line color to `aqua` leaving other settings intact.
Another example below.

```bash
echo '[[1,1]]' | zsat draw \
--styles 'e0{[l:15, c: aqua, o: 20]}'
```
![](fig5.png)

Now, two examples showing how dashing is defined.

```bash
echo '[[1,1]]' | zsat draw \
--styles 'e0{[l:15, c: aqua, d: [10,10] 0]}'
```
![](fig6.png)

```bash
echo '[[1,1]]' | zsat draw \
--styles 'e0{[l:15, c: aqua, d: [40,10] 0]}'
```
![](fig7.png)

The last value in the dashing definition is the `offset`. It offers given a dashing patter where we start via setting starting anchor.

```bash
echo '[[1,1]]' | zsat draw \
--styles 'e0{[l:15, c: aqua, d: [100,30] 0]}'
```
![](fig8.png)

```bash
echo '[[1,1]]' | zsat draw \
--styles 'e0{[l:15, c: aqua, d: [100,30] 65]}'
```
![](fig9.png)

Here, we we have dashing pattern that is 100 pixel lines and 30 pixel spacings and we are starting at 65 pixel counting from the beginning of the dashing pattern.

```bash
echo '[[1,1]]' | zsat draw \
--styles 'e0{[l:15, c: aqua, d: [100,30] 130]}'
```
![](fig10.png)

Here, we we have dashing pattern that is 100 pixel lines and 30 pixel spacings and we are starting at 130 pixel counting from the beginning of the dashing pattern.

In the first figure we start with `0` offset, meaning we start from the beginning of the pattern.
In the middle figure we start exactly in the middle of the pattern, as the pattern is `100+30=130` pixels long.
In the third figure we wrap around and start from the pattern's beginning again.
This means that specifying `d: [100,30] 0` and `d: [100,30] 130` is equivalent.

## Multiple data

As mentioned in the data section, objects that require different treatment must be provided in separate lines.

```bash
printf '[[1,1]]\n[[0,1]]' | zsat draw \
--styles 'e1: e0{[l:15, c: aqua]}, e2: e0{[l:5, c: red]}' \
--outputs '(out1, out2) -> ((anchor {(0,0)}) out1, (anchor {(0,0)}) out2)'
```
<img src="fig11.png" width="332" style="border: 2px solid grey;">

We could omit `--outputs` as this is what we would get from rotation default.

By separating vectors with `\n`, we indicate that they should be treated as separate data entities.
We also defined two styles: `e1` and `e2`, both based on the default style `e0`, setting only the fields we want to overwrite with new values.
We could also use `e1` to define `e2`: `e1: e0{[l:15, c: aqua]}, e2: e1{[d: [30,30] 5]}`.
Here, `e2` would have line width `15`, `aqua` color, and be dashed, in contrast to `e1`, which would be continuous.
Since no `--datum` was given, the styles are associated with the data in the order they were defined:
`[[1,1]]` takes `e1` and `[[0,1]]` takes `e2`.
With three data inputs and two styles the association wraps around, so the third one takes `e1` again:

```bash
printf '[[1,1]]\n[[0,1]]\n[[1,0]]' | zsat draw \
--styles 'e1: e0{[l:15, c: aqua]}, e2: e0{[l:5, c: red]}' \
--debug
```
```bash
--datum '(vec, vec, vec) -> (vec -> e1, vec -> e2, vec -> e1)'
```

Only the styles that render the data at hand take part in this, so point styles (`pt2d`) are never associated with vector inputs and line styles (`vec2d`) are never associated with point inputs.
Styles that no input picks up are simply unused.

`--datum` becomes necessary when the association is not the definition order — for instance when the same style is shared, or when the styles are named differently than the data:

```bash
printf '[[1,1]]\n[[0,1]]' | zsat draw --debug \
--styles 'e1: e0{[l:15, c: aqua]}, e2: e0{[l:5, c: red]}' \
--datum '(vec1, vec2) -> (vec1 -> e2, vec2 -> e2)'
```

`(vec1, vec2)` are handles (one could name them as they want) for data objects as they are delivered in stdin.
Using a tuple also conveys order, so `vec1` is the handle for `[[1,1]]` and `vec2` for `[[0,1]]`.
`vec1 -> e2` means the data object captured by `vec1` will have the `e2` style attached to it.
You do not have to use all defined styles — it is perfectly fine to define five but use only one.
Hence, using `--datum '(vec1, vec2) -> (vec1 -> e1, vec2 -> e1)'` or even `--datum '(vec1, vec2) -> (vec1 -> e0, vec2 -> e0)'` (if we also added `e0` or `e0: e0` in styles; otherwise `e0` is not exposed for later use) is perfectly fine, though superfluous.
Finally, we need to place each object in the pane space.
Vectors are abstract entities; to place them in concrete space we need to pin them there using `anchor POINT`.
Let's see how **POINT** could be defined in examples.

```bash
printf '[[1,1]]\n[[0,0.5],[0.5,0]]' | zsat draw \
-s 'e1: e0{[l:15, c: aqua]}, e2: e0{[l:5, c: red]}' \
-d '(vec1, vec2) -> (vec1 -> e1, vec2 -> e2)' \
-o '(out1, out2) -> ((anchor {(0,0)}) out1, (anchor {(0.5,0.5)}) out2)'
```
<img src="fig12.png" width="332" style="border: 2px solid grey;">

```bash
printf '[[1,1]]\n[[0,0.5],[0.5,0]]' | zsat draw \
-s 'e1: e0{[l:15, c: aqua]}, e2: e0{[l:5, c: red]}' \
-d '(vec1, vec2) -> (vec1 -> e1, vec2 -> e2)' \
-o '(out1, out2) -> ((anchor {(0,0)}) out1, (anchor (middle out1)) out2)'
```
<img src="fig13.png" width="332" style="border: 2px solid grey;">

```bash
printf '[[1,1]]\n[[0,0.5],[0.5,0]]' | zsat draw \
-s 'e1: e0{[l:15, c: aqua]}, e2: e0{[l:5, c: red]}' \
-d '(vec1, vec2) -> (vec1 -> e1, vec2 -> e2)' \
-o '(out1, out2) -> ((anchor {(0,0)}) out1, (anchor (25% out1)) out2)'
```
<img src="fig14.png" width="332" style="border: 2px solid grey;">

```bash
printf '[[1,1]]\n[[0,0.5],[0.5,0]]' | zsat draw \
-s 'e1: e0{[l:15, c: aqua]}, e2: e0{[l:5, c: red]}' \
-d '(vec1, vec2) -> (vec1 -> e1, vec2 -> e2)' \
-o '(out1, out2) -> ((anchor {(0,0)}) out1, (anchor (-25% out1)) out2)'
```
<img src="fig15.png" width="332" style="border: 2px solid grey;">

```bash
printf '[[1,1]]\n[[0,0.5],[0.5,0]]' | zsat draw \
-s 'e1: e0{[l:15, c: aqua]}, e2: e0{[l:5, c: red]}' \
-d '(vec1, vec2) -> (vec1 -> e1, vec2 -> e2)' \
-o '(out1, out2) -> ((anchor {(0,0)}) out1, (anchor (125% out1)) out2)'
```
<img src="fig16.png" width="332" style="border: 2px solid grey;">

A point can be specified explicitly as `{(x,y)}`, or implicitly by referring to another object using `beg`, `mid`, `end`, or `NUM%`.
The percentage counts from the beginning of the referenced object, where the full length equals 100%.
Use `self` to refer to the current object, or name other objects directly.
To be well-defined, we must also specify which part of the referenced object to point to:
hence `NUM%`, `beg`, `mid`, and `end`.
As shown below, we have moved the anchor of the red segments even further, and the framing has adjusted automatically.

```bash
printf '[[1,1]]\n[[0,0.5],[0.5,0]]' | zsat draw \
-s 'e1: e0{[l:15, c: aqua]}, e2: e0{[l:5, c: red]}' \
-d '(vec1, vec2) -> (vec1 -> e1, vec2 -> e2)' \
-o '(out1, out2) -> ((anchor {(0,0)}) out1, (anchor (300% out1)) out2)'
```
<img src="fig17.png" width="332" style="border: 2px solid grey;">

## Datum transformation with straightforward composing

Now let's focus on what can be done with data after it is read from stdin.
As we see above, we deal with vectors, and because of that we always need to pin them in space (through the `anchor` operation).
We do this in `--output`, where we first declare all data handles in a tuple `(out1, ...)` and then apply operations to each.
For vectors, anchoring is mandatory — it is the minimal required operation and default one.
Additional operations such as rotation, scaling, or mirroring can be composed on top of anchoring using `&`.
Composition here means plain successive application (think `.` in Haskell or `&` in J).
Thus, `(op2 & op1) out` is equivalent to `op2 (op1 out)`.
For simplicity, we start with a vector from `(0,0)` to `(1,1)` and use the `--debug` option to reveal the default settings.

```bash
printf '[[1,1]]' | zsat draw --debug \
-o '(out) -> (anchor {(0,0)}) out'
stdin:
[[1,1]]

--styles 'e0:{vec2d xy fixed last [l:10, c: black, o: 100, e:none, j: none, d:none]}, p0:{pt2d xy fixed last [sh:square, s:15, c: grey, o: 100]}, t0: {txt "txt" [c:red, s:20, f:default, o:100]}'
--datum '(vec) -> (vec -> e0)'
--outputs '(out) -> (anchor {(0,0)}) out'
--panes 'p0:{size: 600x600, border: none, background: {opacity: 100, color: white}}'
--frames '(out) -> out -> p0'
```
<img src="fig18.png" width="332" style="border: 2px solid grey;">

Now let's rotate the input vector 90 degrees counter-clockwise around its beginning.

```bash
printf '[[1,1]]' | zsat draw --debug \
-o '(out) -> ((rotate [90 a (0% self)]) & (anchor {(0,0)})) out'
stdin:
[[1,1]]

--styles 'e0:{vec2d xy fixed last [l:10, c: black, o: 100, e:none, j: none, d:none]}, p0:{pt2d xy fixed last [sh:square, s:15, c: grey, o: 100]}, t0: {txt "txt" [c:red, s:20, f:default, o:100]}'
--datum '(vec) -> (vec -> e0)'
--outputs '(out) -> ((rotate [90 a (0% self)]) & (anchor {(0,0)})) out'
--panes 'p0:{size: 600x600, border: none, background: {opacity: 100, color: white}}'
--frames '(out) -> out -> p0'
```
<img src="fig19.png" width="332" style="border: 2px solid grey;">

As we can see from the `--debug` output, `last` is used in the `e0` style definition, instructing the tool to plot only the final result of the transformation.
But we might also want to see the intermediate images also, so here, the result after `(anchor {(0,0)}`.
Note that if we combine three operations using `&`, as shown below:

```bash
(out) -> (op3 & op2 & op1) out
```

then we will have the following two intermediate and one final results:

```bash
(op1) out
(op2 & op1) out
(op3 & op2 & op1) out
```

Here are examples building on the above:

```bash
printf '[[1,1]]' | zsat draw --debug \
-s 'e0:{vec2d all}' \
-o '(out) -> ((rotate [90 a (0% self)]) & (anchor {(0,0)})) out'
stdin:
[[1,1]]

--styles 'e0:{vec2d xy fixed all [l:10, c: black, o: 100, e:none, j: none, d:none]}, p0:{pt2d xy fixed last [sh:square, s:15, c: grey, o: 100]}, t0: {txt "txt" [c:red, s:20, f:default, o:100]}'
--datum '(vec) -> (vec -> e0)'
--outputs '(out) -> ((rotate [90 a (0% self)]) & (anchor {(0,0)})) out'
--panes 'p0:{size: 600x600, border: none, background: {opacity: 100, color: white}}'
--frames '(out) -> out -> p0'
```
<img src="fig20.png" width="332" style="border: 2px solid grey;">

```bash
printf '[[1,1]]' | zsat draw --debug \
-s 'e0:{vec2d all}' \
-o '(out) -> ((r [-90 a (mid self)]) & (rotate [1r2p a (0% self)]) & (anchor {(0,0)})) out'
stdin:
[[1,1]]

--styles 'e0:{vec2d xy fixed all [l:10, c: black, o: 100, e:none, j: none, d:none]}, p0:{pt2d xy fixed last [sh:square, s:15, c: grey, o: 100]}, t0: {txt "txt" [c:red, s:20, f:default, o:100]}'
--datum '(vec) -> (vec -> e0)'
--outputs '(out) -> ((r [-90 a (mid self)]) & (rotate [1r2p a (0% self)]) & (anchor {(0,0)})) out'
--panes 'p0:{size: 600x600, border: none, background: {opacity: 100, color: white}}'
--frames '(out) -> out -> p0'
```
<img src="fig21.png" width="332" style="border: 2px solid grey;">

**Note on angles**

Angles can be expressed either in degrees or radians.
In the former case, angles are given in degrees with positive values following counter-clockwise movement.
In the latter case, they are given in radians using `p`.
For example, `180` degrees is equivalent to `p`, and `45` degrees to `1r4p`.
Here, `r` stands for ratio — notice the advantage of using `1r3p` instead of `0.3333p`.

Now let's use the `scale` transformation (abbreviated as `s`), which scales both components according to the given argument.

```bash
printf '[[1,1]]' | zsat draw \
-s 'e0:{vec2d all}' \
-o '(out) -> ((s [[1,3]]) & (a {(0,0)})) out'
```
<img src="fig22.png" width="332" style="border: 2px solid grey;">

```bash
printf '[[1,1]]' | zsat draw \
-s 'e0:{vec2d all}' \
-o '(out) -> ((s [[-1,3]]) & (a {(0,0)})) out'
```
<img src="fig23.png" width="332" style="border: 2px solid grey;">

As we can see, a negative value in `scale` reverses the direction of the corresponding component.
Values less than 1 shrink the component, while values greater than 1 elongate it.

**Mirror transformation**

The `mirror` transformation (abbreviated `m`) requires a line argument in the form `ay=bx+c` against which the vector is reflected.
Let's mirror the `[1,1]` vector first against `x=0.5` and then against `y=1`.

```bash
printf '[[1,1]]' | zsat draw \
-s 'e0:{vec2d all}' \
-o '(out) -> (m (x=0.5) & a {(0,0)}) out'
```
<img src="fig24.png" width="332" style="border: 2px solid grey;">

```bash
printf '[[1,1]]' | zsat draw \
-s 'e0:{vec2d all}' \
-o '(out) -> (m (y=1) & m (x=0.5) & a {(0,0)}) out'
```
<img src="fig25.png" width="332" style="border: 2px solid grey;">

Now, projection and orthogonal transformations. The target for these operations can be one of three things:

1. **A line** — the vector is projected onto (or decomposed orthogonally to) that line in space.
2. **Another output** — the vector is decomposed relative to the other output's direction. The projection is drawn on the other output's line; the orthogonal starts where the projection ends. Their vector sum equals the original.
3. **A point** — produces a unit vector anchored at that point. `p POINT` gives a unit vector parallel to the current output; `o POINT` gives a unit vector 90° counter-clockwise from it.

First, projection onto a line (shadow projection):

```bash
printf '[[1,1]]\n[[0,2]],[[2,0]]' | zsat draw  \
-s 'e0:{all [l:20]}, e1:{[l:5, c: aqua, d: [40,10] 0]}' \
-d '(vec0, vec1) -> (vec0 -> e0, vec1 -> e1)'  \
-o '(out0, out1) -> ((p (y=0) & a {(1,1)}) out0, (a {(0,0)}) out1)'
```
<img src="fig34.png" width="332" style="border: 2px solid grey;">

```bash
printf '[[1,1]]\n[[0,2]],[[2,0]]' | zsat draw  \
-s 'e0:{all [l:20]}, e1:{[l:5, c: aqua, d: [40,10] 0]}' \
-d '(vec0, vec1) -> (vec0 -> e0, vec1 -> e1)'  \
-o '(out0, out1) -> ((p (x=0) & a {(1,1)}) out0, (a {(0,0)}) out1)'
```
<img src="fig35.png" width="332" style="border: 2px solid grey;">

```bash
printf '[[1,1]]\n[[0,2]],[[2,0]]' | zsat draw  \
-s 'e0:{all [l:20]}, e1:{[l:5, c: aqua, d: [40,10] 0]}' \
-d '(vec0, vec1) -> (vec0 -> e0, vec1 -> e1)'  \
-o '(out0, out1) -> ((p (y=0.3*x) & a {(1,1)}) out0, (a {(0,0)}) out1)'
```
<img src="fig36.png" width="332" style="border: 2px solid grey;">

Unit vectors anchored at a point — parallel (`p`) and orthogonal (`o`) to the current output:

```bash
printf '[[1,1]]\n[[0,2]],[[2,0]]' | zsat draw  \
-s 'e0:{all [l:20]}, e1:{[l:5, c: aqua, d: [40,10] 0]}' \
-d '(vec0, vec1) -> (vec0 -> e0, vec1 -> e1)'  \
-o '(out0, out1) -> ((p {(1,0.8)} & a {(1,1)}) out0, (a {(0,0)}) out1)'
```
<img src="fig37.png" width="332" style="border: 2px solid grey;">

```bash
printf '[[1,1]]\n[[0,2]],[[2,0]]' | zsat draw  \
-s 'e0:{all [l:20]}, e1:{[l:5, c: aqua, d: [40,10] 0]}' \
-d '(vec0, vec1) -> (vec0 -> e0, vec1 -> e1)'  \
-o '(out0, out1) -> ((o {(1,0.8)} & a {(1,1)}) out0, (a {(0,0)}) out1)'
```
<img src="fig38.png" width="332" style="border: 2px solid grey;">

Decomposition relative to another output. Projection plus orthogonal equals the original vector:

```bash
printf '[[1,1]]\n[[0,2]],[[2.5,0]]\n[[2,0.5]]' | zsat draw \
-s 'e0:{all [l:20]}, e1:{[l:5, c: aqua, d: [40,10] 0]}, e2: {[l:30, c: grey, o: 50]}' \
-d '(vec0, vec1, vec2) -> (vec0 -> e0, vec1 -> e1, vec2 -> e2)' \
-o '(out0, out1, out2) -> ((o out2 & a {(1,1)}) out0, (a {(0,0)}) out1, (a {(0.5,0.5)}) out2)'
```
<img src="fig39.png" width="332" style="border: 2px solid grey;">

```bash
printf '[[1,1]]\n[[0,2]],[[2,0]]\n[[2,0.5]]' | zsat draw \
-s 'e0:{all [l:20]}, e1:{[l:5, c: aqua, d: [40,10] 0]}, e2: {[l:30, c: grey, o: 50]}' \
-d '(vec0, vec1, vec2) -> (vec0 -> e0, vec1 -> e1, vec2 -> e2)' \
-o '(out0, out1, out2) -> ((p out2 & a {(1,1)}) out0, (a {(0,0)}) out1, (a {(0.5,0.5)}) out2)'
```
<img src="fig40.png" width="332" style="border: 2px solid grey;">

Points can also be specified by reference to another output. Here `p (m out2)` produces a unit vector parallel to out0, anchored at the midpoint of out2:

```bash
printf '[[1,1]]\n[[0,2]],[[2,0]]\n[[2,0.5]]' | zsat draw \
-s 'e0:{all [l:20]}, e1:{[l:5, c: aqua, d: [40,10] 0]}, e2: {[l:30, c: grey, o: 50]}' \
-d '(vec0, vec1, vec2) -> (vec0 -> e0, vec1 -> e1, vec2 -> e2)' \
-o '(out0, out1, out2) -> ((p (m out2) & a {(1,1)}) out0, (a {(0,0)}) out1, (a {(0.5,0.5)}) out2)'
```
<img src="fig41.png" width="332" style="border: 2px solid grey;">


**Note on coordinate systems**

Until now we have implicitly used the **fixed** coordinate system, as it is the default setting.
So `(0,0)` is a fixed coordinate origin and the axes do not move throughout the operations.
If **origin** is used, the axes keep the same orientation, but the origin is moved to the end of the vector from the last step (for the first step, we start from `(0,0)`).
*origin* is ideal if we want to visualize or work with increments.

```bash
printf '[[1,0]]\n[[2,2]]' | zsat draw \
-s 'e0:{vec2d all}, e1:{[l:5, c: aqua, d: [40,10] 0]}' \
-d '(vec0, vec1) -> (vec0 -> e0, vec1 -> e1)' \
-o '(out0, out1) -> ((m (y=x) & a {(1,0)}) out0, (a {(0,0)}) out1)'
```
<img src="fig26.png" width="332" style="border: 2px solid grey;">

The dashed line illustrates where the mirror line `y=x` is located for the chosen coordinate system.

```bash
printf '[[1,0]]\n[[2,2]]' | zsat draw \
-s 'e0:{vec2d all origin}, e1:{[l:5, c: aqua, d: [40,10] 0]}' \
-d '(vec0, vec1) -> (vec0 -> e0, vec1 -> e1)' \
-o '(out0, out1) -> ((m (y=x) & a {(1,0)}) out0, (a {(1,0)}) out1)'
```
<img src="fig27.png" width="332" style="border: 2px solid grey;">

In `origin` mode (and `coord` mode in this context), after the first transformation the origin moves to `(1,0)`, so `y=x` is defined within this new coordinate system.
This means the mirrored vector is adjacent to the vector from the first step.
`coord` mode also moves the coordinate origin, as `origin` does, but additionally reorients the axes so that the x-axis aligns with the last step's vector direction.
Let's look at an example and discuss this mode.

```bash
printf '[[1,1]]\n[[2,2]]' | zsat draw \
-s 'e0:{vec2d all coord}, e1:{[l:5, c: aqua, d: [40,10] 0]}' \
-d '(vec0, vec1) -> (vec0 -> e0, vec1 -> e1)' \
-o '(out0, out1) -> ((a {(1,0)}) out0, (a {(0,0)}) out1)'
```
<img src="fig28.png" width="332" style="border: 2px solid grey;">

In the second transformation, if `coord` is switched on, the vector from the first transformation established the direction of the x-axis for the next coordinate system.
The origin of the new coordinate system is also shifted to global `(1,0)`.

Notice, that `y=x` in the new coordinate system is the vertical line passing through the new origin, against which the mirror operates.

```bash
printf '[[1,1]]\n[[0,2]]' | zsat draw \
-s 'e0:{vec2d all coord}, e1:{[l:5, c: aqua, d: [40,10] 0]}' \
-d '(vec0, vec1) -> (vec0 -> e0, vec1 -> e1)' \
-o '(out0, out1) -> ((m (y=x) & a {(1,0)}) out0, (a {(1,0)}) out1)'
```
<img src="fig29.png" width="332" style="border: 2px solid grey;">

**Note on coordinate types**

Until now we have used the default `xy` coordinate type, which represents the Euclidean coordinate system.
One can also use the `polar` type, where we use `(r, phi)` to determine position.
`phi` is the angle argument we already covered before.

```bash
printf '[[1,45]]' | zsat draw \
-s 'e0:{vec2d polar all coord}' \
-o '(out) -> (r [45 a (end self)] & a {(0,0)}) out'
```

<img src="fig30.png" width="332" style="border: 2px solid grey;">

The stdin input sets `(r, phi) = (1, 45°)`, and the next step rotates 45 degrees counter-clockwise around the end of the first step's result.

```bash
printf '[[1,45]]' | zsat draw \
-s 'e0:{vec2d polar all}' \
-o '(out) -> (r [-1r6p a (beg self)] & r [45 a (end self)] & a {(0,0)}) out'
```
<img src="fig31.png" width="332" style="border: 2px solid grey;">


**Multi-segment data**

We have seen how single, one-segment data is delivered (via newline-separated stdin) and handled independently.
If we want data to be treated as a single object where segments relate one to another, multi-segment vectors are the way to go.

```bash
printf '[[1,45], [1,10], [2,30]]' | zsat draw \
-s 'e0:{vec2d polar all}' \
-o '(out) -> (a {(0,0)}) out'
```
<img src="fig32.png" width="332" style="border: 2px solid grey;">

As we know it is the same as

```bash
printf '[[1,45], [1,10], [2,30]]' | zsat draw \
-s 'e0:{vec2d polar}'
```

The 3-segment vector is constructed so that the second segment starts where the first ends, and the third starts where the second ends.
The structure behaves as a whole: all segments assume the same style and undergo transformations in coherent fashion.
See the example below.

```bash
printf '[[1,45], [1,10], [2,30]]\n[[3.5,3.5]]' | zsat draw \
-s 'e0:{vec2d polar all}, e1:{[l:5, c: aqua, d: [40,10] 0]}' \
-d '(vec0, vec1) -> (vec0 -> e0, vec1 -> e1)' \
-o '(out0, out1) -> ((m (y=x) & a {(0,0)}) out0, (a {(0,0)}) out1)'
```
<img src="fig33.png" width="332" style="border: 2px solid grey;">

Data inputs are rotated with regards to styles, meaning the above could minimally and eqivalently be written as

```bash
printf '[[1,45], [1,10], [2,30]]\n[[3.5,3.5]]' | zsat draw \
-s 'e0:{vec2d polar all}, e1:{[l:5, c: aqua, d: [40,10] 0]}' \
-o '(out0, out1) -> ((m (y=x) & a {(0,0)}) out0, (a {(0,0)}) out1)'
```

as `--datum` maps data inputs along how styles goes.

## Adding text

Besides vectors, `zsat` can overlay text on the plot. Text is defined in `--styles` and then anchored in `--outputs`.

**Defining text**

Text definitions use the `txt` (or `t`) keyword:

```bash
echo '[[1,1]]' | zsat draw --debug \
-s 'e0:{vec2d}, t0: {txt "hello" [c:red, s:20]}' \
-o '(out) -> ((a {(0,0)}) out, (a {(0.5,0.5)}) t0)'
stdin:
[[1,1]]

--styles 'e0:{vec2d xy fixed last [l:10, c: black, o: 100, e:none, j: none, d:none]}, p0:{pt2d xy fixed last [sh:square, s:15, c: grey, o: 100]}, t0: {txt "hello" [c:red, s:20, f:default, o:100]}'
--datum '(vec) -> (vec -> e0)'
--outputs '(out) -> ((a {(0,0)}) out, (a {(0.5,0.5)}) t0)'
--panes 'p0:{size: 600x600, border: none, background: {opacity: 100, color: white}}'
--frames '(out) -> out -> p0'
```
<img src="fig42.png" width="332" style="border: 2px solid grey;">

Text attributes inside `[...]` support both full names and abbreviations:
- `color` / `c` — any CSS color name
- `size` / `s` — font size in pixels
- `font` / `f` — font name
- `opacity` / `o` — opacity from 0 to 100

Unspecified attributes inherit from defaults (`c: black`, `s: 16`, `f: default`, `o: 100`).
The inheritance property settings implies a minimal definition of text to have the following form: `t0: {txt "hello"}`.

**Positioning and rotating text**

Like for a vector a text must be anchored in `--outputs` to appear in the pane. This can be done explicitely via 'a' or by operation that contains intrinsically the pinning.
The defined text below undergoes rotating operation via `r` around the point `(0.5, 0.5)`.

```bash
echo '[[1,1]]' | zsat draw \
-s 'e0:{vec2d}, t0: {txt "hello" [c:red, s:20]}' \
-o '(out) -> ((a {(0,0)}) out, (r [45 a {(0.5,0.5)}]) t0)'
```
<img src="fig43.png" width="332" style="border: 2px solid grey;">

Here the text is implicitely anchored at the point `(0.5,0.5)` and rotated by 45 degrees counter-clockwise.
Meaning it is the same as if we compose two operations together:

```bash
echo '[[1,1]]' | ./zig-out/bin/zsat draw \
-s 'e0:{vec2d}, t0: {txt "hello" [c:red, s:20]}' \
-o '(out) -> ((a {(0,0)}) out, (r [45 a (self)] & a {(0.5,0.5)}) t0)'
```

Notice that when rotation is done against not itself then the rotation is done to the whole text with internal orientation intact.
Rotation around itself results in internal rotation. This behaviour is by design and is found intuitive by the author.

In general, one should not expect the composition to be commutative. Indeed, rotation followed by anchoring gives another result than
when the order of composition is flipped.

```bash
echo '[[1,1]]' | zsat draw \
-s 'e0:{vec2d}, t0: {txt "hello" [c:red, s:30]}' \
-o '(out) -> ((a {(0,0)}) out, (r [45 a {(0.5,0.5)}] & a {(0.8,0.8)}) t0)'
```
<img src="fig44.png" width="332" style="border: 2px solid grey;">

```bash
echo '[[1,1]]' | zsat draw \
-s 'e0:{vec2d}, t0: {txt "hello" [c:red, s:30]}' \
-o '(out) -> ((a {(0,0)}) out, (a {(0.8,0.8)} & r [45 a {(0.5,0.5)}]) t0)'
```
<img src="fig45.png" width="332" style="border: 2px solid grey;">


Text can also override its default or previously defined value inline in `--outputs` without redefining the style, just by referencing:

```bash
echo '[[1,1]]' | zsat draw \
-s 'e0:{vec2d}, t0: {txt "hello" [c:red, s:20]}' \
-o '(out) -> ((a {(0,0)}) out, (a {(0.5,0.5)}) t0{"world"})'
```
<img src="fig46.png" width="332" style="border: 2px solid grey;">

Here `t0{"world"}` **replaces** the defined `"hello"`. Prefixing the value with `+` is **appending** to it instead, which saves quoting the whole thing again:

```bash
echo '[[1,1]]' | zsat draw \
-s 'e0:{vec2d}, t0: {txt "hello" [c:red, s:20]}' \
-o '(out) -> ((a {(0,0)}) out, (a {(0.5,0.5)}) t0{+" world"})'
```
<img src="fig46a.png" width="332" style="border: 2px solid grey;">


The text plotted is `hello world`. An unquoted value works as well, so `t0{+!}` appends just `!`, and `t0{}` or `t0{+}` keep the defined value untouched.

`^` puts the value in front instead, which is what you reach for when the definition holds the part that stays put:

```bash
echo '[[1,1]]' | zsat draw \
-s 'e0:{vec2d}, t0: {txt "hello" [c:red, s:20]}' \
-o '(out) -> ((a {(0,0)}) out, (a {(0.5,0.5)}) t0{^"nice "})'
```
<img src="fig46b.png" width="332" style="border: 2px solid grey;">

The text plotted is `nice hello`. If both markers are used then the value wraps the definition, so `t0{^+"~"}` plots `~hello~`.
Spaces are fine around markers, so `t0{^ "nice "}` reads just as well.

So, for a `t0` defined as `hello`:

| `--outputs` | plots |
| --- | --- |
| `t0` | `hello` |
| `t0{"nice "}` | `nice ` (the trailing space is kept) |
| `t0{^"nice "}` | `nice hello` |
| `t0{+" there"}` | `hello there` |
| `t0{^+"~"}` | `~hello~` |

A text value can also be a template. Put as many `{}` holes in it as you like, before, after or between any amount of text, and fill them in from `--outputs` with a list of values:

```bash
echo '[[1,1]]' | zsat draw \
-s 'e0:{vec2d}, t0: {txt "{} and {} are the halves of {}" [c:red, s:20]}' \
-o '(out) -> ((a {(0,0)}) out, (a {(0.5,0.5)}) t0{{"this", "that", "it"}})'
```
<img src="fig46c.png" width="332" style="border: 2px solid grey;">


The text plotted is `this and that are the halves of it`. The values are quoted or not, whichever is more convenient, and they fill the holes left to right.
Their number has to match the number of holes, otherwise the pairing would only be a guess, so this is reported rather than guessed as an error:

```
Error: text object 't0' is defined with 3 '{}' hole(s) in --styles, but 2 value(s) were given in --outputs.
```

A `{` that does not open a hole is kept as it is, so `{ {} }` with `{"k"}` plots `{ k }`.
The holes are filled before `+` and `^` get a say, so `t0{+{"z"}}` for a t0 defined as `"{}!"` plots `z!`.

When plotting `this and that are the halves of it` we moved outside plot pane. For the time being we can "fix" it by using `\n`.
A value that is too wide for the pane can be split over several lines with `\n`, which is worth reaching for before reaching for a smaller `s` or anchor change:

```bash
echo '[[1,1]]' | zsat draw \
-s 'e0:{vec2d}, t0: {txt "{} and {} are \n the halves of {}" [c:red, s:20]}' \
-o '(out) -> ((a {(0,0)}) out, (a {(0.5,0.5)}) t0{{"this", "that", "it"}})'
```
<img src="fig46d.png" width="332" style="border: 2px solid grey;">

Each line is drawn below the one before it, `1.2 * s` apart, so this plots `this and that are` and then, under it, `the halves of it`.
A doubled backslash plots a `\n` text rather than breaking at it, so `t0: {txt "a \\n b"}` plots `a \n b`. Any other backslash is left as it is, which means `\t` stays those two characters
rather than becoming a tab of a width you did not pick.

A `"` of your own goes in as `\"`, which is the only way to hold the character that would otherwise end the value:

```bash
echo '[[1,1]]' | zsat draw \
-s 'e0:{vec2d}, t0: {txt "say \"hi\"" [c:red, s:20]}' \
-o '(out) -> ((a {(0,0)}) out, (a {(0.5,0.5)}) t0)'
```
<img src="fig46e.png" width="332" style="border: 2px solid grey;">


This plots `say "hi"`. A lone `"` still ends the value, and a backslash before the closing quote is an escape that opens the value rather than ending it, so both are reported as a parse error instead of quietly giving you something else.

To summarize, a backslash in a value always means something, and these are what it can mean:

| written | plotted |
| --- | --- |
| `\n` | a break, with the next line below |
| `\\` | a `\` |
| `\"` | a `"` |
| anything else, `\t` included | the two characters as written |

## Adding axis

In one of the previous examples we used additional `aqua` dashed lines as axes. See, below (naturally `-d` line could be omitted as it is a default setting)

```bash
printf '[[1,1]]\n[[0,2.5]],[[2.5,0]]\n[[2,0.5]]' | zsat draw \
-s 'e0:{all [l:20]}, e1:{[l:5, c: aqua, d: [40,10] 0]}, e2: {[l:30, c: grey, o: 50]}' \
-d '(vec0, vec1, vec2) -> (vec0 -> e0, vec1 -> e1, vec2 -> e2)' \
-o '(out0, out1, out2) -> ((p out2 & a {(1,1)}) out0, (a {(0,0)}) out1, (a {(0.5,0.5)}) out2)' \
-p 'p0:{size: 600x600, border: [w:25, c:lightgrey]}'
```
<img src="fig47.png" width="332" style="border: 2px solid grey;">

Naturally, it is highly unsatisfactory to have **axis** like that, though we might want to have some additional line using this technique.
We have `axis` object that we can refine in terms of styling (in `--style`) that is designed to help here. Let's jump immediately into an example and comment what happened afterwards.

```bash
printf '[[1,1]]\n[[2,0.5]]' | zsat draw \
-s 'e0:{all [l:20]}, e1: {[l:30, c: grey, o: 50]},
    a0: {axis line:[c:grey, o:80, s:5], ticks:[pos:0,0.5,..,3, style:[c:lightgrey, o:80, s:5, h:12, f:above]],values:[vals:0,1,2,3, style:[c:black, o:80, s:25, sp:4, f:above]]}' \
-d '(vec0, vec1) -> (vec0 -> e0, vec1 -> e1)' \
-o '(out0, out1) -> ((p out2 & a {(1,1)}) out0, (a {(0.5,0.5)}) out2, ft {(0,0)} {(3.2,0)} a0)' \
-p 'p0:{size: 600x600, border: [w:25, c:lightgrey]}'
```
<img src="fig48.png" width="332" style="border: 2px solid grey;">

**Note**: We are not using the `\` at the end of the e1: {...} line. It is sitting inside the single-quoted string, so bash passes it through literally rather than joining lines. The newline on its own is already accepted as separator whitespace.

So we have `a0` axis object defined within which one can define separately how axis line and ticks look like.
Independently we can pick what tick values to present and how to present them.
`line` attribute should not be surprise as it follows pattern already learned for vectors.
In `ticks` via `size` aka `s` we can determine the requested tick line width and height ('height' aka `h`).
Caller can also choose if the tick is presented above or below the line, the angle of tick values with regards to the tick line (counter clockwise movement represented by positive values) plus the most important what ticks to display.
In te above example we requested to display every tick from 0 and 3 with a step of 0.5. One can also be explicit and enumerate exactly which step to plot.
Equivalently, we could enumerate values: `0, 0.5, 1, 1.5, 2, 2.5, 3` so we chose the shortcut version above.
With regards to values, the pattern is very similar both with style and values. When defined, `a0` axis object is available in later steps,
where we can anchor it in the plot by using `fromTo` aka `ft` in outputs. Here we are just providing two points, start and finish ones.
Value labels are placed `spacing` away from the tick tip, and by default the middle of the label sits exactly on that offset, so a label grows in both directions and a long number reaches back across the axis line.
`edge` aka `e` picks which point of the label is placed on the offset instead: `center` (the default), `start` for the leading edge or `end` for the trailing one.
Pinning an edge keeps the distance from the axis line the same no matter how many digits the value has.

Now when `a0` is defined, we can reuse it - if we want the same style adopted of course, with only some attribute changes on top of `a0`.
Thanks to that the style characteristic stays the same as in the case of the horizontal axis.

```bash
printf '[[1,1]]\n[[2,0.5]]' | zsat draw \
-s 'e0:{all [l:20]}, e1: {[l:30, c: grey, o: 50]},
  a0: {axis line:[c:grey, o:80, s:5], ticks:[pos:0,0.5,..,3, style:[c:lightgrey, o:80, s:5, h:12, f:above]],values:[vals:0,1,2,3, style:[c:black, o:80, s:25, sp:4, f:above]]},
  a1: a0 {ticks:[style:[f:below]],values:[vals:1,2,3, style: [f:below]]}' \
-d '(vec0, vec1) -> (vec0 -> e0, vec1 -> e1)' \
-o '(out0, out1) -> ((p out2 & a {(1,1)}) out0, (a {(0.5,0.5)}) out2, ft {(0,0)} {(3.2,0)} a0, ft {(0,0)} {(0,3.2)} a1)' \
-p 'p0:{size: 600x600, border: [w:25, c:lightgrey]}'
```
<img src="fig49.png" width="332" style="border: 2px solid grey;">

The inheritance of `a1` from `a0` is embedded, it is enough to change one of the attribute and the rest will stay as in the parent. For example, we might not like how tick values of vertical axis are displayed (they are "lying" and we would like them to be orientated as in the horizontal axis). Then it is enough to do the following change:

```bash
printf '[[1,1]]\n[[2,0.5]]' | zsat draw \
-s 'e0:{all [l:20]}, e1: {[l:30, c: grey, o: 50]},
  a0: {axis line:[c:grey, o:80, s:5], ticks:[pos:0,0.5,..,3, style:[c:lightgrey, o:80, s:5, h:12, f:above]],values:[vals:1,2,3, style:[c:black, o:80, s:25, sp:4, f:above]]},
  a1: a0 {ticks:[style:[f:below]],values:[style: [f:below, a: -90]]}' \
-d '(vec0, vec1) -> (vec0 -> e0, vec1 -> e1)' \
-o '(out0, out1) -> ((p out2 & a {(1,1)}) out0, (a {(0.5,0.5)}) out2, ft {(0,0)} {(3.2,0)} a0, ft {(0,0)} {(0,3.2)} a1)' \
-p 'p0:{size: 600x600, border: [w:25, c:lightgrey]}'
```
<img src="fig50.png" width="332" style="border: 2px solid grey;">

## Point2d data and its characteristic

Point 2D object is also available and invoked from `pt2d` keyword.

```bash
printf '{(0,0), (1,0), (0,1), (1,1)}' | zsat draw  \
-s 'e0:{pt2d [sh:square, s:15, c: grey]}' \
-o '(pt) -> pt'
```
<img src="fig51.png" width="332" style="border: 2px solid grey;">

If two sets of points are provided on the input, one can use two point styles for each set:

```bash
printf '{(0,0), (1,0), (0,1), (1,1)}\n{(0.3,0.3),(0.5,0.5),(0.75,0.75)}' | zsat draw \
-s 'e0:{pt2d [sh:square, s:15, c: grey]}, e1:{pt2d [sh:circle, s:25, c:aqua]}' \
-o '(out1, out2) -> (out1, out2)'
```
<img src="fig52.png" width="332" style="border: 2px solid grey;">

Notice that both `-o '(pt) -> pt'` and `-o '(out1, out2) -> (out1, out2)'` are redundant as they represent default values for one and two point rows, respectively.
Again `--datum` is not needed: both styles are point styles, so the first set of points takes `e0` and the second one `e1`.

Points and vectors, obviously, can be plotted together:

```bash
printf '{(0,0), (1,0), (0,1), (1,1)}\n{(0.3,0.3),(0.5,0.5),(0.75,0.75)}\n[[1,0.75]]' | zsat draw \
-s 'e0:{pt2d [sh:square, s:15, c: grey]}, e1:{pt2d [sh:circle, s:25, c:aqua]},
    e2:{vec2d [l:5, c: black, d: [40,10] 0]}' \
-o '(out1, out2, out3) -> (out1, out2, a {(0,0)} out3)'
```
<img src="fig53.png" width="332" style="border: 2px solid grey;">

And transformations work for points and vectors can be part of that (notice that `all` is added to `e1` style and we mirrored `aqua` points against vector):

```bash
printf '{(0,0), (1,0), (0,1), (1,1)}\n{(0.3,0.3),(0.5,0.5),(0.75,0.75)}\n[[1,0.75]]' | zsat draw \
-s 'e0:{pt2d [sh:square, s:15, c: grey]}, e1:{pt2d all [sh:circle, s:25, c:aqua]}, e2:{vec2d [l:5, c: black, d: [40,10] 0]}' \
-o '(out1, out2, out3) -> (out1, (m out3) out2, a {(0,0)} out3)'
```
<img src="fig54.png" width="332" style="border: 2px solid grey;">

And here we project `aqua` points on the line:

```bash
printf '{(0,0), (1,0), (0,1), (1,1)}\n{(0.3,0.3),(0.5,0.5),(0.75,0.75)}\n[[1,0.75]]' | zsat draw \
-s 'e0:{pt2d [sh:square, s:15, c: grey]}, e1:{pt2d all [sh:circle, s:25, c:aqua]}, e2:{vec2d [l:5, c: black, d: [40,10] 0]}' \
-o '(out1, out2, out3) -> (out1, (p out3) out2, a {(0,0)} out3)'
```
<img src="fig55.png" width="332" style="border: 2px solid grey;">

It is reasonable to introduce `center` aka `c` operation for bunch of points (notice `(0.5, 0.5)` being the center here)

```bash
printf '{(0,0), (1,0), (0,1), (1,1)}\n{(0.3,0.3),(0.33,0.45),(0.75,0.75)}\n[[1,0.75]]' | zsat draw \
-s 'e0:{pt2d all [sh:square, s:15, c: grey]}, e1:{pt2d [sh:circle, s:25, c:aqua]}, e2:{vec2d [l:5, c: black, d: [40,10] 0]}' \
-o '(out1, out2, out3) -> (c out1, out2, a {(0,0)} out3)'
```
<img src="fig56.png" width="332" style="border: 2px solid grey;">

`anchor` aka `a` for point works in such a way that it shifts the centroid of the set of points (all points in the the set move by the vector the centroid moved)

```bash
printf '{(0,0), (1,0), (0,1), (1,1)}\n{(0.3,0.3),(0.33,0.45),(0.75,0.75)}\n[[1,0.75]]' | zsat draw \
-s 'e0:{pt2d [sh:square, s:15, c: grey]}, e1:{pt2d all [sh:circle, s:25, c:aqua]}, e2:{vec2d [l:5, c: black, d: [40,10] 0]}' \
-o '(out1, out2, out3) -> (out1, a {(0.75, 0.25)} out2, a {(0,0)} out3)'
```
<img src="fig57.png" width="332" style="border: 2px solid grey;">

`shift` aka `s` for point(s) works in such a way that it shifts the set of points by vector

```bash
printf '{(0,0), (1,0), (0,1), (1,1)}\n{(0.3,0.3),(0.33,0.45),(0.75,0.75)}\n[[1,0.75]]' | zsat draw \
-s 'e0:{pt2d [sh:square, s:15, c: grey]}, e1:{pt2d all [sh:circle, s:25, c:aqua]}, e2:{vec2d [l:5, c: black, d: [40,10] 0]}' \
-o '(out1, out2, out3) -> (out1, s [[0.25, -0.25]] out2, a {(0,0)} out3)'
```
<img src="fig58.png" width="332" style="border: 2px solid grey;">

## Polygon2d

Polygon 2D object is invoked from `poly2d` keyword and constructed from a sequence of points.

```bash
echo '[[{(0,0)},{(1,0)},{(1,1)}]]' | zsat draw -s 'e0:{poly2d}'
```

<img src="fig68.png" width="332" style="border: 2px solid grey;">

If in a given line array we have more than one sequence of points then separate polygons will be plotted sharing the same style.

```bash
echo '[[{(0,0)},{(1,0)},{(1,1)}],[{(0,0.5)},{(0.5,1)},{(0,1)}]]' | zsat draw -s 'e0:{poly2d}'
```

<img src="fig69.png" width="332" style="border: 2px solid grey;">

When one wants two distinct styles then this can be done as before

```bash
printf '[[{(0,0)},{(1,0)},{(1,1)}]]\n[[{(0,0.5)},{(0.5,1)},{(0,1)}]]\n' | zsat draw \
-s 'e0:{poly2d}, e1:{poly2d fill:[c:aqua,o:70], line:[l:4,o:70]}'
```
<img src="fig70.png" width="332" style="border: 2px solid grey;">

Now we can adopt transformations to selected objects

```bash
printf '[[{(0,0)},{(1,0)},{(1,1)}]]\n[[{(0,0.5)},{(0.5,1)},{(0,1)}]]\n' | zsat draw \
-s 'e0:{poly2d}, e1:{poly2d fill:[c:aqua,o:70], line:[l:2,o:70]}' \
-o '(pt,pt) -> (pt, (shift [[0.125,-0.125]]) pt)'
```
<img src="fig71.png" width="332" style="border: 2px solid grey;">

```bash
printf '[[{(0,0)},{(1,0)},{(1,1)}]]\n[[{(0,0.5)},{(0.5,1)},{(0,1)}]]\n' | zsat draw \
-s 'e0:{poly2d}, e1:{poly2d fill:[c:aqua,o:70], line:[l:2,o:70]}' \
-o '(pt,pt) -> (pt, (r [45 a (self)] & sh [[0.125,-0.125]]) pt)'
```
<img src="fig72.png" width="332" style="border: 2px solid grey;">

For example, the following five `(x, y)` vertices define a pentagon. Negative coordinates are written with `-` in zsat input:

```bash
echo '[[{(1,0)},{(0.309017,0.951057)},{(-0.809017,0.587785)},{(-0.809017,-0.587785)},{(0.309017,-0.951057)}]]' | zsat draw -s 'e0:{poly2d}'
```
<img src="fig73.png" width="332" style="border: 2px solid grey;">

A seven-vertex polygon can be written the same way, preserving the order of the `(x, y)` vertices:

```bash
echo '[[{(0.75,0.25)},{(-0.25,0.75)},{(-0.75,-0.25)},{(0.75,-0.25)},{(0.25,0.75)},{(-0.75,0.25)},{(-0.25,-0.75)}]]' | zsat draw -s 'e0:{poly2d}'
```
<img src="fig74.png" width="332" style="border: 2px solid grey;">

## Matrix2d

Matrix 2D object is invoked from `m2d` keyword. Its input gives the row count, the column count, a `$`, and the cell values in row-major order: `dimRow dimCol $ num1 num2 ...`. The whole plot surface is filled with `dimRow` by `dimCol` cells with optional border lines (off by default).

```bash
echo '3 4 $ 0 2 5 9 1 4 8 11 3 6 7 10' | zsat draw -s 'e0:{m2d fill:[c:steelblue, n:4]}'
```
<img src="fig75.png" width="332" style="border: 2px solid grey;">

The fill color `c` defaults to `black` and the shade count `n` defaults to `2` (minimum `2`). The values are split into `n` equal-width buckets between the minimum and maximum: the lowest bucket is transparent, the highest gets the full fill color, and intermediate buckets get evenly spaced opacity. Output transformations are not applied to matrix rows.

<u>`line:none` is the default</u>, so no cell borders are drawn unless a `line:[...]` block is given. Like axis `line`, `s` (or `size`) sets thickness in pixels, so `s:1` gives a 1-pixel border. <u>`txt:none` is the default</u>, so cell values are printed only when a `txt:[...]` block is given, using the same attributes as `txt` (`c:black, s:16` centers each value in its cell):

```bash
echo '3 4 $ 0 2 5 9 1 4 8 11 3 6 7 10' | zsat draw -s 'e0:{m2d fill:[c:steelblue, n:4], line:[s:1, c:grey], txt:[c:black, s:16]}'
```
<img src="fig76.png" width="332" style="border: 2px solid grey;">

<u>`legend:none` is the default</u>. A legend draws color boxes for the bucket shades, with optional min/max labels and an optional frame, outside the matrix plot: the matrix keeps the size given by the pane (`size` in `panes`) even when the legend size or border changes. In legend `line`, `s:` sets thickness in pixels; in `border`, `w:` (or `width`) sets border thickness in pixels (default `1` when `border` is given), `s:` (or `spacing`) sets the gap between the frame and the boxes/labels in pixels (default `4`), and the frame encloses both the boxes and the labels. In legend `txt`, `o` chooses on which side of the color boxes labels are plotted (`left` or `right` for a `left`/`right` legend, `up` or `down` for an `up`/`down` legend; default is the outer side), and `opacity` sets text opacity. When every bucket holds at most one distinct matrix value, one value is printed in the middle of each bucket (linearly spaced from `min` to `max`, so values `0, 1, 2` with 3 buckets give `0`, `1`, `2` in the three bucket middles). Otherwise the `n+1` bucket boundaries are labeled instead, with `min` at the bottom (vertical) or left (horizontal) border and `max` at the top or right border. Values are shown inside the legend border frame (when a border is drawn) whenever legend `txt` is enabled, even when matrix `txt` is on:

```bash
echo '3 4 $ 0 2 5 9 1 4 8 11 3 6 7 10' | zsat draw -s 'e0:{m2d fill:[c:steelblue, n:4], line:[s:1, c:grey], txt:[c:black, s:16], legend:[dx:20, dy:10, o:right, txt:[c:black, s:12, o:left], border:[w:1, c:grey]]}'
```
<img src="fig77.png" width="332" style="border: 2px solid grey;">

A larger example with a 10x15 matrix of random integers from `0` to `5` and `n:6` buckets: every bucket holds exactly one distinct value, so all six values are printed in the middles of the legend buckets (`5` at the top, `0` at the bottom):

```bash
echo '10 15 $ 5 5 1 2 1 5 3 1 5 5 4 0 5 0 4 3 1 4 0 5 0 4 2 5 3 5 1 5 3 3 2 4 4 0 5 0 2 4 3 3 4 3 0 4 3 0 1 4 5 5 2 0 5 4 5 3 2 4 3 5 4 5 4 2 1 3 3 1 2 0 5 2 1 5 1 4 5 0 0 1 4 4 3 4 1 5 2 2 1 4 0 2 1 2 3 4 3 2 3 4 0 5 1 4 0 4 1 0 5 4 1 5 0 3 1 1 5 2 1 0 5 0 0 5 3 5 2 0 1 4 0 4 3 3 1 2 4 3 1 1 2 5 3 3 3 5 1 1 4 5' \
  | zsat draw -s 'e0:{m2d fill:[c:steelblue, n:6], line:[s:1, c:grey], legend:[dx:30, dy:36, o:right, txt:[c:black, s:22], border:[w:1, c:grey]]}'
```
<img src="fig78.png" width="332" style="border: 2px solid grey;">

The same matrix with only `n:2` buckets holds several distinct values per bucket, so the `n+1 = 3` bucket boundaries are labeled instead: `0` at the bottom border, `2.5` at the border between the two boxes, and `5` at the top border. Here `border` `s:10` also gives a 10-pixel gap between the frame and its contents:

```bash
echo '10 15 $ 5 5 1 2 1 5 3 1 5 5 4 0 5 0 4 3 1 4 0 5 0 4 2 5 3 5 1 5 3 3 2 4 4 0 5 0 2 4 3 3 4 3 0 4 3 0 1 4 5 5 2 0 5 4 5 3 2 4 3 5 4 5 4 2 1 3 3 1 2 0 5 2 1 5 1 4 5 0 0 1 4 4 3 4 1 5 2 2 1 4 0 2 1 2 3 4 3 2 3 4 0 5 1 4 0 4 1 0 5 4 1 5 0 3 1 1 5 2 1 0 5 0 0 5 3 5 2 0 1 4 0 4 3 3 1 2 4 3 1 1 2 5 3 3 3 5 1 1 4 5' \
  | zsat draw -s 'e0:{m2d fill:[c:steelblue, n:2], line:[s:1, c:grey], legend:[dx:30, dy:36, o:right, txt:[c:black, s:22], border:[s:10, w:1, c:grey]]}'
```
<img src="fig79.png" width="332" style="border: 2px solid grey;">

## Matrix2d contour

<u>`mode:grid` is the default</u> and draws the shaded cells shown above. `mode:contour` instead draws contour lines through the cell values: each cell is sampled at its center, and every group of four neighboring samples is split into four triangles around their mean center (a saddle cell needs no preferred diagonal). Contour crossings are found by linear interpolation along the triangle edges, in the spirit of the [PDAS contour algorithm](https://www.pdas.com/conplot.html). The `lines` block selects the level count `n` (default `5`, minimum `1`), the line color `c` (default `black`), and the line width `w` in pixels (default `1`):

```bash
echo '4 4 $ 0 0 0 0 0 1 1 0 0 1 1 0 0 0 0 0' | zsat draw -s 'e0:{m2d mode:contour, lines:[n:3, c:red, w:2]}'
```

The three contour modes are selected by the `lines` attributes: `txt:[...]` for labeled one-color lines (mode 1), `txt:none` with `fill:none` for gradient lines (mode 2, default), and `fill:on` for shaded areas between contour lines (mode 3).

Mode 2 is the default: `txt:none` gives every level the exact grid shade formula (lowest level transparent, highest full color), plots no values, and puts a right legend next to the plot with one shade box per level and its exact value (here `0.25`, `0.5`, `0.75`). `legend:[...]` customizes it, and `legend:none` turns it off:

```bash
echo '4 4 $ 0 0 0 0 0 1 1 0 0 1 1 0 0 0 0 0' | zsat draw -s 'e0:{m2d mode:contour, lines:[n:3, c:red, w:2], legend:[txt:[c:black, s:12], border:[w:1, c:grey]]}'
```
<img src="fig80.png" width="332" style="border: 2px solid grey;">

Mode 1: with `txt` present, all lines are opaque `c`, the legend is suppressed, and one level value is printed per contour where a virtual clock line through the plot center crosses it. The default is `o:12u`, the vertical center line near 12 o'clock:

```bash
echo '4 4 $ 0 0 0 0 0 1 1 0 0 1 1 0 0 0 0 0' | zsat draw -s 'e0:{m2d mode:contour, lines:[n:3, c:red, w:2, txt:[c:black, s:16]]}'
```
<img src="fig81.png" width="332" style="border: 2px solid grey;">

`o` takes a clock hour from `1` to `12`: `12` and `6` give the vertical center line, `3` and `9` the horizontal one, and every other hour a diagonal line through the center:

```bash
echo '4 4 $ 0 0 0 0 0 1 1 0 0 1 1 0 0 0 0 0' | zsat draw -s 'e0:{m2d mode:contour, lines:[n:3, c:red, w:2, txt:[c:black, s:16, o:3]]}'
```
<img src="fig82.png" width="332" style="border: 2px solid grey;">

A suffix picks which of the clock line's crossings is labeled: `u` (default) picks the crossing near the clock number, `d` the one away from it. Opacity is set with `opacity:N` (the `o` attribute itself means the clock hour, not opacity):

```bash
echo '4 4 $ 0 0 0 0 0 1 1 0 0 1 1 0 0 0 0 0' | zsat draw -s 'e0:{m2d mode:contour, lines:[n:3, c:red, w:2, txt:[c:black, s:16, o:12d]]}'
```
<img src="fig83.png" width="332" style="border: 2px solid grey;">

Mode 3: `fill:on` shades the areas between contour levels with the `fill:[c:COLOR]` color (default black), using the same opacity ramp as the bands, while the contour lines use `lines.c` (default black). A right legend shows one box per band with the fill color; `legend:[...]` customizes it:

```bash
python3 -c "
import math
n=50
vals=[]
for i in range(n):
    y=3-6*i/(n-1)
    for j in range(n):
        x=-3+6*j/(n-1)
        g1=math.exp(-(x*x+y*y)/2)
        g2=math.exp(-((x-1)**2+(y-1)**2)/2)
        vals.append(g1+g2)
print(f'{n} {n} $ '+' '.join(f'{v:.4g}' for v in vals))
" | zsat draw -s 'e0:{m2d fill:[c:teal], mode:contour, lines:[n:8, w:1, fill:on]}' -p 'p0:{size: 600x600}'
```
<img src="fig84.png" width="332" style="border: 2px solid grey;">

This plots a 50x50 grid sampled from two 2D Gaussians (sigma = 1): one peak at the center and another shifted by sigma in the `[1,1]` direction.

The same field in mode 2, with gradient-colored contour lines and the default right legend:

```bash
python3 -c "
import math
n=50
vals=[]
for i in range(n):
    y=3-6*i/(n-1)
    for j in range(n):
        x=-3+6*j/(n-1)
        vals.append(math.exp(-(x*x+y*y)/2)+math.exp(-((x-1)**2+(y-1)**2)/2))
print(f'{n} {n} $ '+' '.join(f'{v:.4g}' for v in vals))
" | zsat draw -s 'e0:{m2d mode:contour, lines:[n:6, w:3, c: steelblue]}' -p 'p0:{size: 600x600}'
```
<img src="fig85.png" width="332" style="border: 2px solid grey;">

Mode 1 prints one level value on each contour where the clock line (default `12u`, the vertical center line) crosses it, using opaque lines and no legend:

```bash
python3 -c "
import math
n=50
vals=[]
for i in range(n):
    y=3-6*i/(n-1)
    for j in range(n):
        x=-3+6*j/(n-1)
        vals.append(math.exp(-(x*x+y*y)/2)+math.exp(-((x-1)**2+(y-1)**2)/2))
print(f'{n} {n} $ '+' '.join(f'{v:.4g}' for v in vals))
" | zsat draw -s 'e0:{m2d mode:contour, lines:[n:6, w:3, c: steelblue, txt:[c:black, s:16]]}' -p 'p0:{size: 600x600}'
```
<img src="fig86.png" width="332" style="border: 2px solid grey;">

The `o` clock line can be rotated and the `d` suffix picks the crossing away from that hour (here the 5 o'clock diagonal):

```bash
python3 -c "
import math
n=50
vals=[]
for i in range(n):
    y=3-6*i/(n-1)
    for j in range(n):
        x=-3+6*j/(n-1)
        vals.append(math.exp(-(x*x+y*y)/2)+math.exp(-((x-1)**2+(y-1)**2)/2))
print(f'{n} {n} $ '+' '.join(f'{v:.4g}' for v in vals))
" | zsat draw -s 'e0:{m2d mode:contour, lines:[n:5, w:2, c: black, txt:[c:black, s:16, o:5d]]}' -p 'p0:{size: 600x600}'
```
<img src="fig87.png" width="332" style="border: 2px solid grey;">

`o` can also be a bracketed list of clock selectors (`o:[CLOCK[u|d], ...]`, any count >= 1) cycled through the level labels in order, so consecutive contours can be labeled on alternating sides or directions. `o:[12u]` is the same as `o:12u`:

```bash
python3 -c "
import math
n=50
vals=[]
for i in range(n):
    y=3-6*i/(n-1)
    for j in range(n):
        x=-3+6*j/(n-1)
        vals.append(math.exp(-(x*x+y*y)/2)+math.exp(-((x-1)**2+(y-1)**2)/2))
print(f'{n} {n} $ '+' '.join(f'{v:.4g}' for v in vals))
" | zsat draw -s 'e0:{m2d mode:contour, lines:[n:6, w:2, c: black, txt:[c:black, s:16, o:[12u,12d]]]}' -p 'p0:{size: 600x600}'
```
<img src="fig88.png" width="332" style="border: 2px solid grey;">

The list can mix different clock lines too: here successive levels alternate between the 5 o'clock diagonal (`5u`) and the vertical 12 o'clock line (`12u`), repeating the pair across all five levels:

```bash
python3 -c "
import math
n=50
vals=[]
for i in range(n):
    y=3-6*i/(n-1)
    for j in range(n):
        x=-3+6*j/(n-1)
        vals.append(math.exp(-(x*x+y*y)/2)+math.exp(-((x-1)**2+(y-1)**2)/2))
print(f'{n} {n} $ '+' '.join(f'{v:.4g}' for v in vals))
" |  zsat draw  -s 'e0:{m2d mode:contour, lines:[n:5, w:2, c: black, txt:[c:black, s:16, o:[5u,12u]]]}' -p 'p0:{size: 600x600}'
```
<img src="fig89.png" width="332" style="border: 2px solid grey;">

## Persistent styles

When installing `zsat` for the first time one probably noticed that in te **$HOME/.config/** directory **zsat** directory along with **zsat.conf** file have been created.
The config file is

```bash
cat $HOME/.config/zsat/zsat.conf
- sleek
e0:{vec2d xy fixed last [l:10, c: black, o: 100, e:none, j: none, d: none]}
t0: {txt "txt" [c:red, s:20]}
a0: {axis line:[c:grey, o:80, s:5], ticks:[pos:0,0.5,..,3, style:[c:lightgrey, o:80, s:5, h:12, f:above]], values:[vals:0,1,2,3, style:[c:black, o:80, s:25, sp:4, f:above]]}
p0:{pt2d [sh:square, s:15, c: grey]}
b0: {border [w:25, c:lightgrey]}
```
and it contains some predefined styles defined as `key:value`, the same as we defined them above, and the definitions are gathered under namespace `sleek`.
One can use them without defining oneself them in `--styles`, also create their own ones and persist them for further reuse. As we can see it saves precious time and enable storing the styles the user founds especially universal, useful and worth repreating.

```bash
echo '[[1,1]]' | zsat draw \
-s 'use sleek, sleek::e0, sleek::a0' \
-o '(out) -> (out, ft {(0,-0.1)} {(1.1,-0.1)} a0)'
```
<img src="fig59.png" width="332" style="border: 2px solid grey;">

When using `use sleek` we import all keys from this namespace so it is equivalent to

```bash
echo '[[1,1]]' | zsat draw \
-s 'use sleek, e0, a0' \
-o '(out) -> (out, ft {(0,-0.1)} {(1.1,-0.1)} a0)'
```

Meaning we don't have to qualify them using namespace.

We reused axis and line style as they are defined in `zsat.conf`, but we can reuse them with finetuning plus we can replace using `sleek` namespace by adding shorter alias.

```bash
echo '[[1,1]]' | zsat draw \
-s 'use sleek as s, s::e0, s::b0, a1: s::a0{ticks:[pos:0,0.1,..,1.1],values:[vals:0,0.25,0.5,0.75,1.0]}' \
-o '(out) -> (out, ft {(0,-0.1)} {(1.1,-0.1)} a1)' \
-p 'p0:{size: 600x600, border: s::b0}'
```
<img src="fig60.png" width="332" style="border: 2px solid grey;">

`a1` is defined using `s::a0` and could be later used via `a1`. `s::b0` needs to be used later as it is (with namespace qualifier).
We can also redefine keys taken from persisted namespaces and use in further definitions, meaning shadowing works:

```bash
echo '[[1,1]]' | zsat draw \
-s 'use sleek as s, s::e0, s::b0, a0: s::a0{ticks:[pos:0,0.25,0.5, 0.75,1],values:[vals:0,0.25,0.5,0.75,1.0]},
    a1: a0{ticks:[style:[f:below]],values:[style: [f:below, a: -90, e:start]]}' \
-o '(out) -> (out, ft {(0,-0.1)} {(1.1,-0.1)} a0, ft {(-0.1,0)} {(-0.1,1.1)} a1)' \
-p 'p0:{size: 600x600, border: s::b0}'
```
<img src="fig61.png" width="332" style="border: 2px solid grey;">

`a1` rotates its values with `a: -90` so they read as in the horizontal axis, and `e:start` pins their leading edge on the offset.
Without it the labels stay centered on the offset, and because `a1` shows decimal values the longer ones — `0.25`, `0.5`, `0.75` — grow back across the axis line while the single digit `0` still clears it.
With `e:start` every label begins at the same distance from the line and extends away from it.
It is worth mentioning that `edge`, aka `e`, also takes `end` and `center`.

Now let's assume we are very fond of how the above axes look and want to keep them under a new namespace, `experimental`.
A definition can be written back to `~/.config/zsat/zsat.conf` with `--save NS::KEY`, taking the definition of `KEY` as `--styles` spelled it out:

```bash
echo '[[1,1]]' | zsat draw \
-s 'use sleek as s, s::e0, s::b0, a0: s::a0{ticks:[pos:0,0.25,0.5, 0.75,1],values:[vals:0,0.25,0.5,0.75,1.0]},
    a1: a0{ticks:[style:[f:below]],values:[style: [f:below, a: -90, e:start]]}' \
-o '(out) -> (out, ft {(0,-0.1)} {(1.1,-0.1)} a0, ft {(-0.1,0)} {(-0.1,1.1)} a1)' \
-p 'p0:{size: 600x600, border: s::b0}' \
--save experimental::a1
```

`a1` is built on `a0`, which is in turn built on `s::a0`, and a saved definition has to stand on its own: the namespace it lands in cannot resolve `a0` or `s::a0` on its own, so storing `a1: a0{...}` would write a reference that does not lead anywhere.
The inheritance is therefore folded in before the line is written, leaving the settings `a1` actually ended up with:

```bash
a1: {axis line:[c:grey, o:80, s:5], ticks:[pos:0,0.25,0.5,0.75,1, style:[c:lightgrey, o:80, s:5, h:12, f:below]], values:[vals:0,0.25,0.5,0.75,1, style:[o:80, s:25, sp:4, f:below, a:-90, e:start]]}
```
Please refer to zsat.conf and notice that the above line was added under `experimental` namespace.
This holds no matter where the definition came from — a base written inline, one inherited from a namespace, or a chain of either.
The stored axis can be used on its own, and draws exactly what the chain drew, without `a0` having to be redefined inline:

```bash
echo '[[1,1]]' | zsat draw \
-s 'use sleek as s, s::b0, a0: s::a0{ticks:[pos:0,0.25,0.5, 0.75,1],values:[vals:0,0.25,0.5,0.75,1.0]}, experimental::a1' \
-o '(out) -> (out, ft {(0,-0.1)} {(1.1,-0.1)} a0, ft {(-0.1,0)} {(-0.1,1.1)} experimental::a1)' \
-p 'p0:{size: 600x600, border: s::b0}'
```

We could also import more than one style. The following gives the same result as the above:

```bash
echo '[[1,1]]' | zsat draw \
> -s 'use sleek as s, use experimental as ex,s::b0, a0: s::a0{ticks:[pos:0,0.25,0.5, 0.75,1],values:[vals:0,0.25,0.5,0.75,1.0]}, a1: ex::a1' \
> -o '(out) -> (out, ft {(0,-0.1)} {(1.1,-0.1)} a0, ft {(-0.1,0)} {(-0.1,1.1)} a1)' \
> -p 'p0:{size: 600x600, border: s::b0}'
```

A qualified reference keeps its namespace: `experimental::a1` is known by exactly that name, the same way `--styles` knows `s::b0` only as `s::b0`. Nothing is silently imported under a bare `a1`. That is why the output above names `experimental::a1` outright, and it is also how saving stays consistent: a stored definition is always re-usable under the full `namespace::key` it was stored under.
To use an axis under a shorter, bare name, spell out the renaming explicitly, just as for any other inheritance — list the reference and give the alias its own line:

```bash
zsat draw -s 'experimental::a1, a1: experimental::a1' -o '(out) -> (out, ft {(0,-0.1)} {(1.1,-0.1)} a1)'
```

The same holds for styles: `sleek::e0` is collected as `sleek::e0` (never as a bare `e0` on its own), while `use sleek` imports the keys bare because that is what the import is for.

Settings that are still at their default are left out of the stored line and fall back to the built-in defaults, so it says only what it needs to: in the line above, the value positions, the label sizes and the `a: -90` rotation are all kept, while the parts left out never needed writing in the first place.
Storing a key that is already in that namespace fails unless `--overwrite` is given:

```bash
echo '[[1,1]]' | zsat draw \
-s 'use sleek as s, s::e0, s::b0, a0: s::a0{ticks:[pos:0,0.25,0.5, 0.75,1],values:[vals:0,0.25,0.5,0.75,1.0]},
    a1: a0{ticks:[style:[f:below]],values:[style: [f:below, a: -90, e:start]]}' \
-o '(out) -> (out, ft {(0,-0.1)} {(1.1,-0.1)} a0, ft {(-0.1,0)} {(-0.1,1.1)} a1)' \
-p 'p0:{size: 600x600, border: s::b0}' \
--save experimental::a1

Error: key 'a1' is already defined in namespace 'experimental' of ~/.config/zsat/zsat.conf. Use --overwrite to replace it.
```

As suggested one can use `--save experimental::a1 --overwrite` to overwirte the config.

## Combination opportunities

There are basic combinators that are especially powerful and useful with plotting. They are inspired by `J` language and the
train and hooks that enable building more complex things from simpler ones.

We already used `&` in `--outputs` that is just consequitive application.
There was also `,` operator that we used implicitely and enables plotting left and right argument together.
Now let's delve into **hook** combiner which has the following definition:

```math
(combinator op) obj := obj combinator (op obj)
```

The first slot is a combinator that joins the two results. The comma `,` is such a combinator and it is equivalent to `with` (use it if it feels more convenient):
it plots the two arguments together, so a hook with a comma shows an element **and** a transformed copy of it.

For instance, to plot `out` together with its rotation by 90 degrees around the beginning of the element:

```bash
echo '[[1,1]]' | zsat draw \
-s 'use sleek as s, s::e0, s::b0, a0: s::a0{ticks:[pos:-1,-0.75,-0.5,-0.25,0,0.25,0.5,0.75,1, style:[f:above]],values:[style:[f:below], vals:-1.0,-0.5,0,0.5,1.0]},
    a1: a0{ticks:[style:[f:below], pos:0,0.25,0.5,0.75,1],values:[style:[f:below, a:-90, e:start], vals:0.25,0.5,0.75,1.0]}' \
-o '(out) -> ( ( , (rotate [90 a (0% self)])) out, ft {(-1.1,0)} {(1.1,0)} a0, ft {(0,0)} {(0,1.1)} a1)'
-p 'p0:{size: 600x600, border: s::b0}'
```
<img src="fig62.png" width="332" style="border: 2px solid grey;">

This produces a picture with both the original vector (the element itself) and the rotated vector (the operation's result).

The **train** combiner is the three-slot version and joins the results of its left and right tines:

```math
(leftOp midOp rightOp) obj := (leftOp obj) midOp (rightOp obj)
```

The middle slot is a combinator just like in the hook, so the comma works there too.
Here the left tine is a rotation, the middle is the comma, and the right tine is a scaling — so we draw
the rotated element together with its scaled copy:

```bash
echo '[[1,1]]' | zsat draw \
-s 'use sleek as s, s::e0, s::b0, a0: s::a0{ticks:[pos:-1,-0.75,-0.5,-0.25,0,0.25,0.5,0.75,1, style:[f:above]],values:[style:[f:below], vals:-1.0,-0.5,0,0.5,1.0]},
    a1: a0{ticks:[style:[f:below], pos:0,0.25,0.5,0.75,1],values:[style:[f:below, a:-90, e:start], vals:0.25,0.5,0.75,1.0]}'\
-o '(out) -> ( (scale [[1,0.5]] , (rotate [90 a (0% self)])) out, ft {(-1.1,0)} {(1.1,0)} a0, ft {(0,0)} {(0,1.1)} a1)' \
-p 'p0:{size: 600x600, border: s::b0}'
```
<img src="fig63.png" width="332" style="border: 2px solid grey;">

Notice that a plain train can be used for duplication of the object like below that anchors one copy and leaves the other as it is:

```bash
echo '[[1,1]]' | zsat draw \
-s 'use sleek as s, s::e0, s::b0, a0: s::a0{ticks:[pos:-1,-0.75,-0.5,-0.25,0,0.25,0.5,0.75,1, style:[f:above]],values:[style:[f:below], vals:-1.0,-0.5,0,0.5,1.0]},
    a1: a0{ticks:[style:[f:below], pos:0,0.25,0.5,0.75,1],values:[style:[f:below, a:-90, e:start], vals:0.25,0.5,0.75,1.0]}'\
-o '(out) -> ( (anchor {(-1,0)} with anchor {(0,0)}) out, ft {(-1.1,0)} {(1.1,0)} a0, ft {(0,0)} {(0,1.1)} a1)' \
-p 'p0:{size: 600x600, border: s::b0}'
```
<img src="fig64.png" width="332" style="border: 2px solid grey;">

Tines can also be parenthesized composites, so both hooks and trains nest.
A train whose right tine is a hook, drawing the rotated element, the anchored element, and the element itself:

```bash
echo '[[1,1]]' | zsat draw \
-s 'use sleek as s, s::e0, s::b0, a0: s::a0{ticks:[pos:-1,-0.75,-0.5,-0.25,0,0.25,0.5,0.75,1, style:[f:above]],values:[style:[f:below], vals:-1.0,-0.5,0,0.5,1.0]},
    a1: a0{ticks:[style:[f:below], pos:0,0.25,0.5,0.75,1],values:[style:[f:below, a:-90, e:start], vals:0.25,0.5,0.75,1.0]}'\
-o '(out) -> ( (rotate [90 a (0% self)] with (, (anchor {(-1,0)}))) out, ft {(-1.1,0)} {(1.1,0)} a0, ft {(0,0)} {(0,1.1)} a1)'\
-p 'p0:{size: 600x600, border: s::b0}'
```
<img src="fig65.png" width="332" style="border: 2px solid grey;">

The last operator we discuss here in this tutorial is `power` operator, `^:NUM` which applies the function it succeeds `NUM`times.

```bash
echo '[[0,0.5]]' | zsat draw \
-s 'use sleek as s, s::b0, e0:{vec2d xy fixed all [l:10, c:black, o:100]},
    a0: s::a0{ticks:[pos:-0.5,-0.25,0,0.25,0.5, style:[f:above]],values:[style:[f:below], vals:-0.5,-0.25,0,0.25,0.5]},
    a1: a0{ticks:[style:[f:below], pos:0,0.25,0.5,0.75,1],values:[style:[f:below, a:-90, e:start], vals:0.25,0.5,0.75,1.0]}'\
-o '(out) -> ( ( (r [36 a {(0,0.5)}])^:3 & a {(0, 0.5)} ) out, ft {(-0.6,0)} {(0.6,0)} a0, ft {(0,0)} {(0,1.1)} a1)' \
-p 'p0:{size: 600x600, border: s::b0}'
```

<img src="fig66.png" width="332" style="border: 2px solid grey;">

This is the same as below, but more concise

```bash
echo '[[0,0.5]]' | zsat draw \
-s 'use sleek as s, s::b0, e0:{vec2d xy fixed all [l:10, c:black, o:100]},
    a0: s::a0{ticks:[pos:-0.5,-0.25,0,0.25,0.5, style:[f:above]],values:[style:[f:below], vals:-0.5,-0.25,0,0.25,0.5]},
    a1: a0{ticks:[style:[f:below], pos:0,0.25,0.5,0.75,1],values:[style:[f:below, a:-90, e:start], vals:0.25,0.5,0.75,1.0]}'\
-o '(out) -> (  (r [36 a {(0,0.5)}] & r [36 a {(0,0.5)}] & r [36 a {(0,0.5)}] & a {(0, 0.5)} ) out, ft {(-0.6,0)} {(0.6,0)} a0, ft {(0,0)} {(0,1.1)} a1)' \
-p 'p0:{size: 600x600, border: s::b0}'
```

`power` can be used inside `hook`/`train`/`&`/`,`.

## Exploring the tool through help

`zsat` provides built-in documentation through subcommands. Instead of remembering every detail, you can query the tool directly.

The high level information, aka an entry point to dive deeper, is the following

```bash
zsat draw objects --help
```

Now you can dive deeper in any topic you are interested in.

One that might be of interest is `color`.

<img src="fig67.png" width="332" style="border: 2px solid grey;">
