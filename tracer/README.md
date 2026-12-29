# tracer

A path tracer that runs on the graphics processor: it renders scenes of spheres, planes, boxes
and models of triangles, made of matte, metal, glass, pictures and light, and writes the picture
as a PNG file.

![A gallery with the tracer's own pictures on the wall](pictures/gallery.png)

```bash
nv build --release                  # writes ./tracer
./tracer                            # the scene "spheres", 1280x720, 256 paths a point, as spheres.png
./tracer box --samples 1024         # a room lit by a lamp: more paths, less noise
./tracer gallery --denoise          # the noise that is left smoothed away
./tracer jewels --size 1920x1080 -o wall.png
./tracer --model teapot.obj         # a Wavefront OBJ file, in gold on a floor
./tracer knot --sky evening.png     # a PNG picture wrapped round the scene as its sky
./tracer --list                     # the scenes there are
```

| | |
|---|---|
| ![A field of spheres](pictures/spheres.png) | ![A knot of 7680 triangles under an evening sky](pictures/knot.png) |
| ![A lit room](pictures/box.png) | ![Glass and metal round a lamp](pictures/jewels.png) |

## How it works

A picture point is the mean of many *paths*: a ray leaves the eye, meets a surface, and goes on
in a direction the material chooses by chance, until it reaches a lamp or the sky. All of that
is one function, `radiance` in `src/trace.nv`, and the whole renderer is this expression in
`src/render.nv`:

```
[sum[y * width + x] + (∑ s ∈ [0, count[: radiance(shapes, materials, tree, lamps, texels, view, x, y, width, height, first + s))
 for y ∈ [0, height[ for x ∈ [0, width[ gpu]
```

`gpu` makes it a kernel: one thread of the graphics processor for each point. Where there is no
graphics processor (and with `NV_GPU=off`) the same code runs on all cores.

Four things keep the number of paths, and the work of each, down:

- **A tree of boxes.** `Tree` (built on the processor, `src/tree.nv`) sorts the shapes into
  boxes within boxes, and the kernel walks it without a stack: a ray is tried against the few
  shapes near it. The field of 166 spheres takes a fifth of the time it took without.
- **Looking at the lamps.** At a matte surface a path also looks straight at a lamp chosen by
  chance (`lampLight`), and a lamp it later runs into counts for less, each by its share of the
  chance (multiple importance sampling). A room with one small lamp is clean at a hundred paths
  a point where it took thousands.
- **Smooth triangles.** A model's triangles carry the directions its surface faces at their
  corners, so the knot above is 7680 flat pieces lit as one round tube.
- **A denoiser.** `Film.denoised()` is four more kernels: each point becomes a mean of the
  points around it that show the same surface (which way it faces, how far off, seen through
  glass and mirrors) in much the same light. The colours of the surfaces are taken out first,
  so the pictures on the gallery's wall stay sharp.

Measured on an Apple M2 Pro, 960 by 540, 256 paths a point (132 million paths):

| Scene | Shapes | Graphics processor | Ten cores (`NV_GPU=off`) |
|---|---:|---:|---:|
| `spheres` | 166 | 1.5 s | 6.6 s |
| `box` | 10 | 3.4 s | 14.5 s |
| `jewels` | 14 | 1.2 s | 6.0 s |
| `knot` | 7684 | 3.5 s | 9.7 s |
| `gallery` | 3856 | 18.9 s | 41.4 s |

A path costs more than it did before the lamps were looked at (a second ray at every matte
surface), and is worth far more: `box` at 64 paths is cleaner than it was at 4096.

## The parts

| Module | What it holds |
|---|---|
| `vec` | `Vec3` and `Color`, for describing a scene |
| `shapes` | the sealed classes `Shape` (`Sphere`, `Plane`, `Box`, `Triangle`, `Smooth`) and `Material` (`Matte`, `Checker`, `Metal`, `Glass`, `Frosted`, `Lamp`, `Pictured`) |
| `camera` | `Camera`: where the eye is, what it looks at, its lens |
| `picture` | `Picture`: points of light, from a PNG file or made by a rule |
| `mesh` | `Mesh`: triangles from a Wavefront OBJ file (`Mesh.readObj`) or wound into a knot (`Mesh.knot`) |
| `tree` | `Tree`: the boxes within boxes over the shapes |
| `scene` | `Scene`, and `pack`, which lays it out in `Buffer`s for the kernel |
| `trace` | the kernel: chance, where a ray meets a shape, the walk of the tree, what a material does, the lamps, `radiance`, and what the denoiser needs |
| `render` | `Renderer` (passes of a few paths a point) and `Film` (light into a picture, `denoised`) |
| `png` | `Png.encode` and `Png.decode`: rows under PNG's filters, compressed by `Zlib` of `std.archive` |
| `scenes` | the scenes by name, and `modelScene` |
| `options`, `main` | the command line |

A scene of your own:

```
let camera = Camera.build
    from = Vec3(0.0, 2.0, 6.0)
    at   = Vec3(0.0, 1.0, 0.0)
let scene = Scene(camera)
scene.add(Plane(Vec3(0.0, 0.0, 0.0), Vec3(0.0, 1.0, 0.0), Matte(Color.grey(0.5))))
scene.add(Sphere(Vec3(0.0, 1.0, 0.0), 1.0, Frosted(1.5, 0.2)))
scene.add(Sphere(Vec3(2.0, 4.0, 1.0), 0.5, Lamp(Color.grey(1.0), 20.0)))
let film = Renderer(1280, 720).render(scene, 256).denoised()
writeBytes("glass.png", Png.encode(film.width, film.height, film.picture()))
```

## What it does not do

- No window: the picture is a file. A live view waits for a library that can show one.
- Light that reaches a surface through glass or off a mirror (the bright spot under a glass
  ball) is still found only by chance, and is the noise that is left; the denoiser smooths it
  where it is faint and leaves specks where it is strong.
- The denoiser looks through the middle of the lens, so it is of no use with a wide `aperture`.
- The sky's picture is not aimed at: a small bright sun in one is noisy.
- A PNG file is read at eight bits a colour, without palette or interlacing. An OBJ file gives
  its points, normals and faces; its materials and texture places are passed over.
- No fog, no motion.
- The same scene gives the same file on every run on one machine, but not the same on the
  graphics processor as on the cores: `sin` and `cos` differ in the last digit between the two,
  and a path that glances off an edge then goes elsewhere. The pictures look alike.
