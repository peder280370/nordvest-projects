# tracer

A path tracer that runs on the graphics processor: it renders scenes of spheres, planes and
boxes, made of matte, metal, glass and light, and writes the picture as a PNG file.

![A field of spheres](pictures/spheres.png)

```bash
nv build --release           # writes ./tracer
./tracer                     # the scene "spheres", 1280x720, 256 paths a point, as spheres.png
./tracer box --samples 2048  # a room lit by a lamp: more paths, less noise
./tracer jewels --size 1920x1080 -o wall.png
./tracer --list              # the scenes there are
```

| | |
|---|---|
| ![A lit room](pictures/box.png) | ![Glass and metal round a lamp](pictures/jewels.png) |

## How it works

A picture point is the mean of many *paths*: a ray leaves the eye, meets a surface, and goes on
in a direction the material chooses by chance, until it reaches a lamp or the sky. All of that
is one function, `radiance` in `src/trace.nv`, and the whole renderer is this expression in
`src/render.nv`:

```
[sum[y * width + x] + (∑ s ∈ [0, count[: radiance(shapes, materials, view, x, y, width, height, first + s))
 for y ∈ [0, height[ for x ∈ [0, width[ gpu]
```

`gpu` makes it a kernel: one thread of the graphics processor for each point. Where there is no
graphics processor (and with `NV_GPU=off`) the same code runs on all cores.

Measured on an Apple M2 Pro, 960 by 540, 256 paths a point (132 million paths):

| Scene | Shapes | Graphics processor | Ten cores (`NV_GPU=off`) |
|---|---:|---:|---:|
| `spheres` | 166 | 2.5 s | 31.9 s |
| `box` | 10 | 1.1 s | 8.1 s |
| `jewels` | 14 | 0.4 s | 4.4 s |

## The parts

| Module | What it holds |
|---|---|
| `vec` | `Vec3` and `Color`, for describing a scene |
| `shapes` | the sealed classes `Shape` (`Sphere`, `Plane`, `Box`) and `Material` (`Matte`, `Checker`, `Metal`, `Glass`, `Lamp`) |
| `camera` | `Camera`: where the eye is, what it looks at, its lens |
| `scene` | `Scene`, and `pack`, which lays it out in `Buffer`s for the kernel |
| `trace` | the kernel: chance, where a ray meets a shape, what a material does, `radiance` |
| `render` | `Renderer` (passes of a few paths a point) and `Film` (light into a picture) |
| `png` | `Png.encode`: rows under PNG's filters, compressed with `flate` |
| `scenes` | the scenes by name |
| `options`, `main` | the command line |

A scene of your own:

```
let camera = Camera.build
    from = Vec3(0.0, 2.0, 6.0)
    at   = Vec3(0.0, 1.0, 0.0)
let scene = Scene(camera)
scene.add(Plane(Vec3(0.0, 0.0, 0.0), Vec3(0.0, 1.0, 0.0), Matte(Color.grey(0.5))))
scene.add(Sphere(Vec3(0.0, 1.0, 0.0), 1.0, Glass(1.5)))
let film = Renderer(1280, 720).render(scene, 256)
writeBytes("glass.png", Png.encode(film.width, film.height, film.picture()))
```

## What it does not do

- Every ray is tried against every shape: there is no tree of boxes, so a scene of thousands of
  shapes is slow. No triangles, so no models from files.
- A lamp is found only by a path that happens to reach it. Small lamps in a dark scene need
  thousands of paths a point; sampling the lamps directly would need far fewer.
- No textures other than the checker, no fog, no motion.
- The same scene gives the same file on every run on one machine, but not the same on the
  graphics processor as on the cores: `sin` and `cos` differ in the last digit between the two,
  and a path that glances off an edge then goes elsewhere. The pictures look alike.
